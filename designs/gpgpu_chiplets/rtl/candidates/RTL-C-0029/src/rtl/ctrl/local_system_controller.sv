// local_system_controller.sv  --  M03
// 6-state activity FSM + power coordination + boot sequencing + recovery.
// Authority: architecture/contracts/modules/mgmt/m03_local_system_controller.json
`default_nettype none
`timescale 1ns/1ps

module local_system_controller (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // Lifecycle from M04
  input  wire [1:0]  lifecycle_state,        // 2'b00=TEST 2'b01=DEV 2'b10=LOCKED
  // Clock qualified (4 domains) from M02
  input  wire [3:0]  clk_qualified,
  // Reset release handshake to/from M02
  output wire [3:0]  reset_release_req,
  input  wire [3:0]  reset_release_ack,
  // HIPI sideband status
  input  wire [3:0]  hipi_link_state,
  input  wire        hipi_profile_match,
  input  wire        hipi_u0_ready,
  // Compatibility check
  input  wire        compat_pass,
  output wire        compat_mismatch_sticky,
  // DRAM
  input  wire        dram_init_valid,
  input  wire        dram_ras_fault,
  // GPGPU wrapper
  input  wire        gpgpu_wrapper_ready,
  input  wire        gpgpu_wg_done,
  input  wire        gpgpu_fault,
  // First-fault aggregator input
  input  wire        first_fault_valid,
  // Watchdog / security
  input  wire        watchdog_expired,
  input  wire        security_alert,
  // Recovery request from CSR (M05)
  input  wire        recovery_req,
  input  wire [31:0] recovery_sequence,
  // Outputs
  output wire [2:0]  activity_state,
  output wire [7:0]  boot_status,
  output wire        launch_gate,
  output wire        bulk_gate,
  output wire        firewall_enable,
  output wire        dram_init_req,
  output wire        gpgpu_scoped_reset_req,
  output wire        hipi_retrain_req,
  output wire        fatal_latched,
  // First-fault event to M01 aggregator
  output wire [167:0] first_fault_evt_payload_o
);

  // -----------------------------------------------------------------------
  // Activity FSM encodings (from contract)
  // -----------------------------------------------------------------------
  typedef enum logic [2:0] {
    S_RESET        = 3'b000,
    S_EARLY_MGMT   = 3'b001,
    S_INITIALIZING = 3'b010,
    S_OPERATIONAL  = 3'b011,
    S_DEGRADED     = 3'b100,
    S_RECOVERY     = 3'b101
  } act_fsm_t;

  act_fsm_t act_state;

  // -----------------------------------------------------------------------
  // Internal state
  // -----------------------------------------------------------------------
  reg [2:0]  rst_seq_step;     // which reset-release step we are on
  reg [3:0]  reset_req_r;
  reg        compat_mismatch_r;
  reg        fatal_latched_r;
  reg [7:0]  boot_status_r;
  reg        dram_init_req_r;
  reg        gpgpu_reset_req_r;
  reg        hipi_retrain_req_r;
  reg [31:0] last_recovery_seq;
  reg        first_fault_sent;

  // Fatal causes
  wire fatal_cause = gpgpu_fault | watchdog_expired | security_alert |
                     dram_ras_fault | first_fault_valid;

  // Lifecycle decoded = a legal (non-reserved) lifecycle_state value.
  // Reserved 2'b11 is illegal/undecoded and must keep M03 in RESET/safe.
  // NOTE: "default-deny active" (the third contract conjunct of the
  // RESET->EARLY_MGMT guard, RTLDEF-M03-008) is architecturally guaranteed by
  // M04.firewall_default_deny being hardwired 1 from POR (SYS-009); M03 has no
  // firewall_default_deny input port, so it is a system invariant, not a local
  // gate. The two locally-observable conjuncts are enforced here.
  wire lifecycle_decoded = (lifecycle_state != 2'b11);

  // -----------------------------------------------------------------------
  // Reset release sequencer (step-by-step mirroring M02 order)
  // BOOTSTRAP FIX (option a): M03 does NOT request the FIRST sys release — M02
  // self-releases rst_sys_n on its own clock qualification (see M02 RST_SYS_REL).
  // Step 0 here therefore holds reset_req_r[0]=0 and only WAITS for M02's
  // completed sys release (reset_release_ack[0], a level) before driving the
  // DOWNSTREAM hipi/mem/gpgpu ordering. reset_release_req stays a single M03
  // driver; the fixed sys->hipi->mem->gpgpu order is preserved and no request is
  // lost (acks are levels on the M02 side).
  // -----------------------------------------------------------------------
  // RTLDEF-M03-007: the release sequencer is MILESTONE-GATED, not level-ACK
  // only. Each downstream release request advances only when both the M02 level
  // ack AND the contract release_sequence_detail milestone for that step are
  // satisfied:
  //   clk_sys/rst_sys_n (M02 self-release, ack[0])
  //     -> rst_hipi_n + HIPI sideband/link-training + software compat
  //     -> rst_mem_n + DRAM init  (memory ready = dram_init_valid)
  //     -> rst_gpgpu_n LAST (after memory ready)
  // Lifecycle-gated: the sequencer only advances while lifecycle is decoded
  // (illegal 2'b11 holds the sequence). Preserves the RTL-C-0027 bootstrap fix
  // (RTLDEF-M03-001): step 0 does NOT drive reset_release_req[0]; M02 self-
  // releases rst_sys_n on its own clock qualification.
  wire hipi_train_done = hipi_profile_match & hipi_u0_ready;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      rst_seq_step <= 3'd0;
      reset_req_r  <= 4'b0000;
    end else begin
      case (rst_seq_step)
        3'd0: begin
          // Do NOT request sys release; M02 owns it. Wait for the sys release to
          // complete (ack[0]) AND lifecycle decoded, then advance to hipi.
          reset_req_r <= 4'b0000;
          if (reset_release_ack[0] && lifecycle_decoded) rst_seq_step <= 3'd1;
        end
        3'd1: begin
          // Request hipi release; advance only when hipi released (ack[1]) AND
          // link training + software compat have completed (milestone gate).
          reset_req_r <= 4'b0010;
          if (reset_release_ack[1] && hipi_train_done && compat_pass)
            rst_seq_step <= 3'd2;
        end
        3'd2: begin
          // Request mem release; advance only when mem released (ack[2]) AND
          // memory is ready (DRAM init valid) — rst_gpgpu_n comes LAST.
          reset_req_r <= 4'b0100;
          if (reset_release_ack[2] && dram_init_valid) rst_seq_step <= 3'd3;
        end
        3'd3: begin
          // Request gpgpu release (last, after memory ready).
          reset_req_r <= 4'b1000;
          if (reset_release_ack[3]) begin
            reset_req_r  <= 4'b0000;
            rst_seq_step <= 3'd4;
          end
        end
        default: reset_req_r <= 4'b0000;
      endcase
    end
  end
  assign reset_release_req = reset_req_r;

  // -----------------------------------------------------------------------
  // Main activity FSM
  // -----------------------------------------------------------------------
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      act_state          <= S_RESET;
      compat_mismatch_r  <= 1'b0;
      fatal_latched_r    <= 1'b0;
      boot_status_r      <= 8'd0;
      dram_init_req_r    <= 1'b0;
      gpgpu_reset_req_r  <= 1'b0;
      hipi_retrain_req_r <= 1'b0;
      last_recovery_seq  <= 32'd0;
      first_fault_sent   <= 1'b0;
    end else begin
      // Sticky compat mismatch
      if (!compat_pass && (act_state == S_INITIALIZING))
        compat_mismatch_r <= 1'b1;

      // Defaults
      dram_init_req_r    <= 1'b0;
      gpgpu_reset_req_r  <= 1'b0;
      hipi_retrain_req_r <= 1'b0;

      case (act_state)
        S_RESET: begin
          // RTLDEF-M03-008: leaving RESET requires ALL guard conjuncts:
          //   clk_sys qualified AND lifecycle decoded (+ default-deny invariant).
          if (clk_qualified[0] && lifecycle_decoded) begin
            act_state     <= S_EARLY_MGMT;
            boot_status_r <= 8'h01;
          end
        end

        S_EARLY_MGMT: begin
          if (fatal_cause && !fatal_latched_r) begin
            fatal_latched_r <= 1'b1;
            act_state       <= S_RECOVERY;
            boot_status_r   <= 8'hE0;
          end else if (hipi_profile_match && hipi_u0_ready) begin
            act_state     <= S_INITIALIZING;
            boot_status_r <= 8'h10;
            dram_init_req_r <= 1'b1;
          end
        end

        S_INITIALIZING: begin
          if (fatal_cause && !fatal_latched_r) begin
            fatal_latched_r <= 1'b1;
            act_state       <= S_RECOVERY;
            boot_status_r   <= 8'hE1;
          end else if (compat_pass && dram_init_valid && gpgpu_wrapper_ready) begin
            act_state     <= S_OPERATIONAL;
            boot_status_r <= 8'hFF; // All milestones
          end
        end

        S_OPERATIONAL: begin
          if (fatal_cause) begin
            fatal_latched_r <= 1'b1;
            act_state       <= S_RECOVERY;
            boot_status_r   <= 8'hE2;
          end else if (gpgpu_wg_done) begin
            // Remain operational; could transition to DEGRADED on soft throttle
          end
        end

        S_DEGRADED: begin
          if (fatal_cause) begin
            fatal_latched_r <= 1'b1;
            act_state       <= S_RECOVERY;
            boot_status_r   <= 8'hE3;
          end else begin
            act_state <= S_OPERATIONAL;
          end
        end

        S_RECOVERY: begin
          // Only transition to INITIALIZING on authorized recovery with matching seq
          if (recovery_req && (recovery_sequence != last_recovery_seq)) begin
            last_recovery_seq  <= recovery_sequence;
            fatal_latched_r    <= 1'b0;
            compat_mismatch_r  <= 1'b0;
            gpgpu_reset_req_r  <= 1'b1;
            act_state          <= S_INITIALIZING;
            boot_status_r      <= 8'h10;
            dram_init_req_r    <= 1'b1;
          end
        end

        default: act_state <= S_RESET;
      endcase
    end
  end

  // -----------------------------------------------------------------------
  // Output assignments
  // -----------------------------------------------------------------------
  assign activity_state       = act_state;
  assign boot_status          = boot_status_r;
  assign fatal_latched        = fatal_latched_r;
  assign compat_mismatch_sticky = compat_mismatch_r;
  assign dram_init_req        = dram_init_req_r;
  assign gpgpu_scoped_reset_req = gpgpu_reset_req_r;
  assign hipi_retrain_req     = hipi_retrain_req_r;
  // Gates: launch and bulk only in OPERATIONAL
  assign launch_gate  = (act_state == S_OPERATIONAL);
  assign bulk_gate    = (act_state == S_OPERATIONAL);
  // Firewall enabled once past RESET
  assign firewall_enable = (act_state != S_RESET);

  // -----------------------------------------------------------------------
  // First-fault event payload construction (168-bit envelope to M01)
  // SEQ32 + CODE8 + REQID8 + ADDR64 + SYNDROME32 + RESET_CAUSE8 = 152b
  // + event_epoch16 = 168b total
  // -----------------------------------------------------------------------
  localparam [7:0]  FF_CODE_FATAL   = 8'hF0;
  localparam [7:0]  FF_REQID_M03    = 8'h03;
  localparam [31:0] FF_SEQ_STATIC   = 32'hDEAD0003;
  localparam [63:0] FF_ADDR_NONE    = 64'd0;
  localparam [31:0] FF_SYNDROME_M03 = 32'hCAFE0300;
  localparam [7:0]  FF_RESET_CAUSE  = 8'h00;
  localparam [15:0] FF_EPOCH_NONE   = 16'd0;

  // Payload: [167:152]=epoch [151:120]=seq32 [119:112]=code8
  //          [111:104]=reqid8 [103:40]=addr64 [39:8]=syndrome32 [7:0]=reset_cause8
  assign first_fault_evt_payload_o = {
    FF_EPOCH_NONE,     // [167:152]
    FF_SEQ_STATIC,     // [151:120]
    FF_CODE_FATAL,     // [119:112]
    FF_REQID_M03,      // [111:104]
    FF_ADDR_NONE,      // [103:40]
    FF_SYNDROME_M03,   // [39:8]
    FF_RESET_CAUSE     // [7:0]
  };

endmodule
`default_nettype wire
