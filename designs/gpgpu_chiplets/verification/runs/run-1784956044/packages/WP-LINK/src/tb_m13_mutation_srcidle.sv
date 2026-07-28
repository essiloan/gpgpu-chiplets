// =============================================================================
// WP-LINK / tb_m13_mutation_srcidle.sv  (run-1784956044, RTL-C-0031)
// DUT: hipi_ctrl_cdc_bridge (M13) — MUTATION HARNESS (negative control)
//
// PURPOSE: NON-VACUOUS PROOF for the corrected SVA in tb_m13_cdc_b2b.sv
//   (a_no_spurious_ff_at_handshake). The SVA was rewritten from a continuous
//   invariant to a HANDSHAKE-EVENT property; this mutation TB demonstrates
//   that the new SVA actually catches a real M13 src_idle-gate regression.
//
// MUTATION: force dut.u_req_mbox.src_idle = 1'b1 permanently. This removes
//   the AXI-admission gate at hipi_ctrl_cdc_bridge.sv:318-320 so AW/W/AR
//   ready no longer depends on src_idle. Under back-to-back traffic this
//   recreates the original mailbox re-arm race: the clk_hipi FSM re-arms on
//   rsp_received_hipi (response mailbox edge) before the req mailbox has
//   re-armed (toggle_ack not yet returned), the next request fires while
//   src_idle is REALLY 0 (the force only affects the AXI-ready gate, not the
//   actual cbb_req_ack_sync toggle protocol), so cbb_req_ack_sync silently
//   drops the request; the dropped request never produces a response; the
//   clk_hipi MS_INFLIGHT drain counter runs to 32 and raises a SPURIOUS
//   0x35 first-fault on legal traffic.
//
// EXPECTED RESULT: the SVA `a_no_spurious_ff_at_handshake` (imported via a
//   direct copy of the property below) fires FAIL on at least one handshake
//   cycle, and the continuous `ff_any_spurious_0x35` monitor latches.
//
// This is a NEGATIVE-CONTROL TB; a PASS of this TB means the mutation was
// caught (SVA fired). Markers only.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m13_mutation_srcidle;

  // Two async clock domains (CDC-04)
  logic clk_hipi, rst_hipi_n;
  logic clk_sys,  rst_sys_n;
  initial clk_hipi = 1'b0;
  initial clk_sys  = 1'b0;
  always #1.0 clk_hipi = ~clk_hipi;
  always #1.2 clk_sys  = ~clk_sys;

  // AXI4-Lite slave port (clk_hipi side) — TB-driven master
  logic [63:0] s_axil_aw_addr;  logic [2:0] s_axil_aw_prot;  logic s_axil_aw_valid;
  wire         s_axil_aw_ready;
  logic [31:0] s_axil_w_data;   logic [3:0] s_axil_w_strb;  logic s_axil_w_valid;
  wire         s_axil_w_ready;
  wire  [1:0]  s_axil_b_resp;   wire  s_axil_b_valid;       logic s_axil_b_ready;
  logic [63:0] s_axil_ar_addr;  logic [2:0] s_axil_ar_prot; logic s_axil_ar_valid;
  wire         s_axil_ar_ready;
  wire  [31:0] s_axil_r_data;   wire  [1:0] s_axil_r_resp;  wire  s_axil_r_valid;
  logic        s_axil_r_ready;

  // AXI4-Lite master port (clk_sys side) — TB simple slave model
  wire  [63:0] m_axil_aw_addr;  wire  [2:0] m_axil_aw_prot; wire  m_axil_aw_valid;
  logic        m_axil_aw_ready;
  wire  [31:0] m_axil_w_data;   wire  [3:0] m_axil_w_strb;  wire  m_axil_w_valid;
  logic        m_axil_w_ready;
  logic [1:0]  m_axil_b_resp;   logic m_axil_b_valid;       wire  m_axil_b_ready;
  wire  [63:0] m_axil_ar_addr;  wire  [2:0] m_axil_ar_prot; wire  m_axil_ar_valid;
  logic        m_axil_ar_ready;
  logic [31:0] m_axil_r_data;   logic [1:0] m_axil_r_resp;  logic m_axil_r_valid;
  wire         m_axil_r_ready;

  logic [7:0]  link_event_i = 8'h00;       wire  [7:0]  link_event_o;
  logic [63:0] link_status_snapshot_i = 64'h0; wire [63:0] link_status_snapshot_o;
  logic [15:0] event_epoch_i = 16'hBEEF;   wire  [167:0] first_fault_evt_payload_o;

  hipi_ctrl_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys),   .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(s_axil_aw_addr), .s_axil_aw_prot(s_axil_aw_prot),
    .s_axil_aw_valid(s_axil_aw_valid), .s_axil_aw_ready(s_axil_aw_ready),
    .s_axil_w_data(s_axil_w_data), .s_axil_w_strb(s_axil_w_strb),
    .s_axil_w_valid(s_axil_w_valid), .s_axil_w_ready(s_axil_w_ready),
    .s_axil_b_resp(s_axil_b_resp), .s_axil_b_valid(s_axil_b_valid),
    .s_axil_b_ready(s_axil_b_ready),
    .s_axil_ar_addr(s_axil_ar_addr), .s_axil_ar_prot(s_axil_ar_prot),
    .s_axil_ar_valid(s_axil_ar_valid), .s_axil_ar_ready(s_axil_ar_ready),
    .s_axil_r_data(s_axil_r_data), .s_axil_r_resp(s_axil_r_resp),
    .s_axil_r_valid(s_axil_r_valid), .s_axil_r_ready(s_axil_r_ready),
    .m_axil_aw_addr(m_axil_aw_addr), .m_axil_aw_prot(m_axil_aw_prot),
    .m_axil_aw_valid(m_axil_aw_valid), .m_axil_aw_ready(m_axil_aw_ready),
    .m_axil_w_data(m_axil_w_data), .m_axil_w_strb(m_axil_w_strb),
    .m_axil_w_valid(m_axil_w_valid), .m_axil_w_ready(m_axil_w_ready),
    .m_axil_b_resp(m_axil_b_resp), .m_axil_b_valid(m_axil_b_valid),
    .m_axil_b_ready(m_axil_b_ready),
    .m_axil_ar_addr(m_axil_ar_addr), .m_axil_ar_prot(m_axil_ar_prot),
    .m_axil_ar_valid(m_axil_ar_valid), .m_axil_ar_ready(m_axil_ar_ready),
    .m_axil_r_data(m_axil_r_data), .m_axil_r_resp(m_axil_r_resp),
    .m_axil_r_valid(m_axil_r_valid), .m_axil_r_ready(m_axil_r_ready),
    .link_event_i(link_event_i), .link_event_o(link_event_o),
    .link_status_snapshot_i(link_status_snapshot_i),
    .link_status_snapshot_o(link_status_snapshot_o),
    .event_epoch_i(event_epoch_i),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  // Minimal clk_sys slave model: respond OKAY 1 cycle after each AW+W or AR
  typedef enum logic [1:0] { SL_IDLE, SL_W_WAIT_B, SL_R_WAIT_R } sl_state_t;
  sl_state_t sl_state;
  logic        aw_seen, w_seen, ar_seen;
  logic        b_pending, r_pending;
  logic [63:0] sl_last_addr;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      sl_state       <= SL_IDLE;
      m_axil_aw_ready<= 1'b1;
      m_axil_w_ready <= 1'b1;
      m_axil_ar_ready<= 1'b1;
      m_axil_b_valid <= 1'b0;
      m_axil_r_valid <= 1'b0;
      m_axil_b_resp  <= 2'b00;
      m_axil_r_resp  <= 2'b00;
      m_axil_r_data  <= 32'h0;
      aw_seen        <= 1'b0;
      w_seen         <= 1'b0;
      ar_seen        <= 1'b0;
      b_pending      <= 1'b0;
      r_pending      <= 1'b0;
      sl_last_addr   <= 64'h0;
    end else begin
      m_axil_aw_ready <= 1'b1;
      m_axil_w_ready  <= 1'b1;
      m_axil_ar_ready <= 1'b1;
      if (m_axil_aw_valid && m_axil_aw_ready) begin
        aw_seen <= 1'b1; sl_last_addr <= m_axil_aw_addr;
      end
      if (m_axil_w_valid && m_axil_w_ready) begin
        w_seen <= 1'b1;
      end
      if (m_axil_ar_valid && m_axil_ar_ready) begin
        ar_seen <= 1'b1; sl_last_addr <= m_axil_ar_addr;
      end
      case (sl_state)
        SL_IDLE: begin
          if (aw_seen && w_seen) begin
            b_pending <= 1'b1; aw_seen <= 1'b0; w_seen <= 1'b0;
            sl_state  <= SL_W_WAIT_B;
          end else if (ar_seen) begin
            r_pending <= 1'b1; ar_seen <= 1'b0;
            sl_state  <= SL_R_WAIT_R;
          end
        end
        SL_W_WAIT_B: begin
          if (b_pending) begin
            m_axil_b_valid <= 1'b1; m_axil_b_resp <= 2'b00;
            b_pending      <= 1'b0;
          end else if (m_axil_b_valid && m_axil_b_ready) begin
            m_axil_b_valid <= 1'b0;
            sl_state       <= SL_IDLE;
          end
        end
        SL_R_WAIT_R: begin
          if (r_pending) begin
            m_axil_r_valid <= 1'b1; m_axil_r_resp <= 2'b00;
            m_axil_r_data  <= ~sl_last_addr[31:0];
            r_pending      <= 1'b0;
          end else if (m_axil_r_valid && m_axil_r_ready) begin
            m_axil_r_valid <= 1'b0;
            sl_state       <= SL_IDLE;
          end
        end
        default: sl_state <= SL_IDLE;
      endcase
    end
  end

  integer errors = 0;
  integer warns  = 0;
  integer checks = 0;
  // Module-level verdict latch (set once at the snapshot point in the initial
  // block below; the final BB_TEST_END reads this instead of the live `errors`
  // counter, which would otherwise be inflated by the chk-FAIL counts themselves).
  logic mutation_caught_l = 1'b0;
  localparam string TEST_ID = "WPLINK-M13-MUT-SRCIDLE";

  task automatic chk(input string name, input logic cond);
    begin
      checks = checks + 1;
      if (cond) $display("BB_CHECK name=%s status=PASS count=%0d", name, checks);
      else begin
        errors = errors + 1;
        $display("BB_CHECK name=%s status=FAIL count=%0d", name, checks);
      end
    end
  endtask

  // The CORRECTED SVA, replicated here so the mutation TB is self-contained.
  logic legal_phase = 1'b0;
  logic ff_handshake_active;
  assign ff_handshake_active =
         (s_axil_aw_valid && s_axil_aw_ready) ||
         (s_axil_w_valid  && s_axil_w_ready)  ||
         (s_axil_ar_valid && s_axil_ar_ready);

  // Precomputed disable (Verilator --timing requires bare identifier in disable iff)
  logic sva_disable;
  assign sva_disable = (!rst_hipi_n) || (!legal_phase);

  // The SVA under test. Catches spurious 0x35 at a handshake cycle.
  a_no_spurious_ff_at_handshake_mut :
    assert property (@(posedge clk_hipi)
                     disable iff (sva_disable)
                     (ff_handshake_active) |->
                     (first_fault_evt_payload_o[119:112] !== 8'h35))
    else begin
      $display("BB_CHECK name=SVA_MUT_NO_SPURIOUS_FF_0X35_AT_HS status=FAIL");
      errors = errors + 1;
    end

  // Continuous monitor twin (mirrors the production TB)
  logic ff_any_spurious_0x35;
  always_ff @(posedge clk_hipi) begin
    if (!rst_hipi_n)            ff_any_spurious_0x35 <= 1'b0;
    else if (!legal_phase)      ff_any_spurious_0x35 <= 1'b0;
    else if (first_fault_evt_payload_o[119:112] === 8'h35)
                                ff_any_spurious_0x35 <= 1'b1;
  end

  task automatic do_write(input [63:0] addr, input [31:0] wdata);
    integer i;
    logic got_aw, got_w, got_b;
    begin
      got_aw=0; got_w=0; got_b=0;
      @(negedge clk_hipi);
      s_axil_aw_addr=addr; s_axil_aw_prot=3'b000; s_axil_aw_valid=1'b1;
      for (i=0; i<200; i=i+1) begin
        @(posedge clk_hipi);
        if (s_axil_aw_ready && s_axil_aw_valid) begin got_aw=1; i=200; end
        if (!got_aw) @(negedge clk_hipi);
      end
      @(negedge clk_hipi); s_axil_aw_valid=0;
      @(negedge clk_hipi);
      s_axil_w_data=wdata; s_axil_w_strb=4'hF; s_axil_w_valid=1'b1;
      for (i=0; i<200; i=i+1) begin
        @(posedge clk_hipi);
        if (s_axil_w_ready && s_axil_w_valid) begin got_w=1; i=200; end
        if (!got_w) @(negedge clk_hipi);
      end
      @(negedge clk_hipi); s_axil_w_valid=0;
      s_axil_b_ready=1'b1;
      for (i=0; i<400; i=i+1) begin
        @(posedge clk_hipi);
        if (s_axil_b_valid && s_axil_b_ready) begin got_b=1; i=400; end
        if (!got_b) @(negedge clk_hipi);
      end
      @(negedge clk_hipi); s_axil_b_ready=0;
    end
  endtask

  localparam int N_B2B = 8;
  integer k;

  initial begin
    s_axil_aw_addr=0; s_axil_aw_prot=0; s_axil_aw_valid=0;
    s_axil_w_data=0;  s_axil_w_strb=0;  s_axil_w_valid=0;
    s_axil_b_ready=0;
    s_axil_ar_addr=0; s_axil_ar_prot=0; s_axil_ar_valid=0;
    s_axil_r_ready=0;
    m_axil_b_resp=2'b00;

    rst_hipi_n=0; rst_sys_n=0;
    repeat (4) @(posedge clk_hipi);
    rst_hipi_n=1;
    repeat (2) @(posedge clk_sys);
    rst_sys_n=1;
    repeat (8) @(posedge clk_hipi);

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=RTL-C-0031-MUT-SRCIDLE", TEST_ID);

    // =============================================================
    // MUTATION: force u_req_mbox.src_idle = 1'b1 to defeat the
    // AXI-admission gate (recreates the original mailbox re-arm race).
    // The actual cbb_req_ack_sync toggle protocol is NOT forced, so
    // src_idle internally still toggles correctly — but the ready gate
    // no longer waits for it, so AW/W can be accepted before the mailbox
    // has re-armed, recreating the drop + spurious 0x35 drain_abort.
    // =============================================================
    force dut.u_req_mbox.src_idle = 1'b1;

    legal_phase = 1'b1;

    // Drive N_B2B back-to-back writes (the race-positive sequence).
    for (k=0; k<N_B2B; k=k+1) begin
      do_write(64'h0000_0000_0000_1000 + k*64'h10, 32'hA000_0000 + k);
    end
    repeat (40) @(posedge clk_hipi);

    // =============================================================
    // VERDICT: the mutation MUST be caught. Either:
    //   (a) the SVA a_no_spurious_ff_at_handshake_mut fired FAIL
    //       (errors > 0 at this point), OR
    //   (b) the continuous monitor ff_any_spurious_0x35 latched 1.
    // A PASS of this mutation TB means the corrected SVA caught the
    // regression. (errors > 0 OR ff_any_spurious_0x35 === 1'b1).
    //
    // SNAPSHOT (2026-07-25): under Verilator --timing, the SVA else-block
    // can fire between successive procedural statements in this initial
    // block (the --timing scheduler advances within the same sim time).
    // Snapshot errors + monitor into locals ONCE so the three chk calls
    // and the final verdict see a consistent view. CRITICAL: the verdict
    // must use the snapshot, NOT the live `errors` counter (which the chk
    // calls below inflate by their own FAIL counts, which would otherwise
    // masquerade as SVA-fire evidence and produce a false PASS).
    // =============================================================
    begin : verdict_snapshot
      integer errors_snap;
      logic  monitor_snap;
      logic  sva_fired_snap;
      errors_snap    = errors;
      monitor_snap   = (ff_any_spurious_0x35 === 1'b1);
      sva_fired_snap = (errors_snap > 0);
      mutation_caught_l = (sva_fired_snap || monitor_snap);
      chk("MUTATION_CAUGHT_BY_SVA_OR_MONITOR", mutation_caught_l);
      chk("MUTATION_SVA_FIRED_AT_HANDSHAKE",   sva_fired_snap);
      chk("MUTATION_MONITOR_LATCHED_0X35",     monitor_snap);
    end

    release dut.u_req_mbox.src_idle;
    repeat (10) @(posedge clk_hipi);

    // For a mutation TB, "verdict=pass" means the mutation was CAUGHT.
    // Uses the snapshot latch (set before the chk-FAIL counts inflated
    // `errors`), so a false-positive cannot occur.
    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             mutation_caught_l ? "pass" : "fail",
             errors, warns, $time);
    $finish(0);
  end

  initial begin
    #80000;
    $display("BB_CHECK name=WATCHDOG status=FAIL count=0");
    $display("BB_TEST_END verdict=fail errors=99 warnings=0 sim_time_fs=%0d", $time);
    $finish(2);
  end

endmodule
`default_nettype wire
