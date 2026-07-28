// clock_reset_manager.sv  --  M02
// Distributes clock-domain reset trees; does NOT generate PLLs.
// Authority: architecture/contracts/modules/mgmt/m02_clock_reset_manager.json
// CLKPLAN_F0_500: 4 primary 500 MHz clock inputs (clk_sys, clk_gpgpu, clk_mem, clk_hipi)
// supplied externally; M02 owns reset sequencing, epoch broadcast, and health status.
//
// First-fault producer (LEG_CLK, fault codes 0x64/0x65/0x6B):
//   - 0x64 CLOCK_LOSS         common-mode clock / heartbeat loss
//   - 0x65 PLL_NEVER_LOCK     cold-boot PLL lock-by-deadline timeout
//   - 0x6B RESET_SEQ_ORDER    release-seq order-blocked / alive-unrecoverable /
//                             fault raised during drain
//   Producer envelope (168-bit) is sent one-way to the M01 first-fault aggregator
//   (which instantiates u_ff_sync_clk for CDC); M02 holds the payload until ack.
`default_nettype none
`timescale 1ns/1ps

module clock_reset_manager (
  // ----- Primary clock inputs (four domain roots) -----
  input  wire        clk_sys,             // 500 MHz sys domain
  input  wire        clk_gpgpu,           // 500 MHz gpgpu domain
  input  wire        clk_mem,             // 500 MHz mem domain
  input  wire        clk_hipi,            // 500 MHz hipi domain
  // ----- Ancillary reference clock -----
  input  wire        ref_clk,             // 25 MHz; health monitor source
  // ----- PLL lock feedback (external PLLs, one per root) -----
  input  wire        pll_lock_i,          // common-mode PLL lock; 0 until locked
  // ----- POR input -----
  input  wire        por_n,               // async active-low POR
  // ----- Per-domain resets (async assert / local-clock sync release) -----
  output wire        rst_sys_n,
  output wire        rst_gpgpu_n,
  output wire        rst_mem_n,
  output wire        rst_hipi_n,
  // ----- Clock qualified status -----
  output wire        clk_sys_qualified,
  output wire        clk_gpgpu_qualified,
  output wire        clk_mem_qualified,
  output wire        clk_hipi_qualified,
  // ----- Epoch broadcast -----
  output wire [15:0] epoch_broadcast,
  output wire        epoch_broadcast_valid,
  // ----- Reset release request/ack (with M03) -----
  input  wire [3:0]  reset_release_req,   // [0]=sys [1]=hipi [2]=mem [3]=gpgpu
  output wire [3:0]  reset_release_ack,
  // ----- Misc status -----
  output wire [7:0]  reset_cause,
  output wire [3:0]  clock_health_status, // per-root qualified/stable
  // ----- Reset cause tap (canonical M02 name for the M01 aggregator) -----
  output wire [7:0]  m02_reset_cause_o,
  // ----- First-fault producer leg (LEG_CLK) -> M01 aggregator -----
  output logic        m02_first_fault_valid_o,
  output logic [7:0]  m02_first_fault_code_o,
  output logic [7:0]  m02_first_fault_reqid_o,
  output logic [63:0] m02_first_fault_addr_o,
  output logic [31:0] m02_first_fault_syndrome_o,
  output logic [15:0] m02_first_fault_event_epoch_o,
  input  wire         m02_first_fault_ack_i
);

  // -----------------------------------------------------------------------
  // Internal reset state (held asserted until release sequencing completes)
  // -----------------------------------------------------------------------
  // Synchronised POR into clk_sys domain (3-stage)
  reg [2:0] por_sync_sys;
  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) por_sync_sys <= 3'b000;
    else        por_sync_sys <= {por_sync_sys[1:0], 1'b1};
  end
  wire por_sync_sys_n = por_sync_sys[2];

  // -----------------------------------------------------------------------
  // Clock-health monitor: count ref_clk edges seen within a clk_sys window.
  // For the behavioral model we simply qualify after a fixed settle count.
  // -----------------------------------------------------------------------
  reg [7:0]  settle_cnt_sys;
  reg [7:0]  settle_cnt_gpgpu;
  reg [7:0]  settle_cnt_mem;
  reg [7:0]  settle_cnt_hipi;
  reg        qual_sys_r,  qual_gpgpu_r, qual_mem_r,  qual_hipi_r;

  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) begin settle_cnt_sys  <= 8'd0; qual_sys_r   <= 1'b0; end
    else if (settle_cnt_sys  < 8'd200) settle_cnt_sys  <= settle_cnt_sys  + 8'd1;
    else                               qual_sys_r   <= 1'b1;
  end
  always_ff @(posedge clk_gpgpu or negedge por_n) begin
    if (!por_n) begin settle_cnt_gpgpu <= 8'd0; qual_gpgpu_r <= 1'b0; end
    else if (settle_cnt_gpgpu < 8'd200) settle_cnt_gpgpu <= settle_cnt_gpgpu + 8'd1;
    else                                qual_gpgpu_r <= 1'b1;
  end
  always_ff @(posedge clk_mem or negedge por_n) begin
    if (!por_n) begin settle_cnt_mem   <= 8'd0; qual_mem_r   <= 1'b0; end
    else if (settle_cnt_mem   < 8'd200) settle_cnt_mem   <= settle_cnt_mem   + 8'd1;
    else                                qual_mem_r   <= 1'b1;
  end
  always_ff @(posedge clk_hipi or negedge por_n) begin
    if (!por_n) begin settle_cnt_hipi  <= 8'd0; qual_hipi_r  <= 1'b0; end
    else if (settle_cnt_hipi  < 8'd200) settle_cnt_hipi  <= settle_cnt_hipi  + 8'd1;
    else                                qual_hipi_r  <= 1'b1;
  end

  // Synchronise qualified flags into clk_sys domain (2-FF)
  reg [1:0] qual_gpgpu_sync, qual_mem_sync, qual_hipi_sync;
  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) begin
      qual_gpgpu_sync <= 2'b00;
      qual_mem_sync   <= 2'b00;
      qual_hipi_sync  <= 2'b00;
    end else begin
      qual_gpgpu_sync <= {qual_gpgpu_sync[0], qual_gpgpu_r};
      qual_mem_sync   <= {qual_mem_sync[0],   qual_mem_r};
      qual_hipi_sync  <= {qual_hipi_sync[0],  qual_hipi_r};
    end
  end

  assign clk_sys_qualified   = qual_sys_r;
  assign clk_gpgpu_qualified = qual_gpgpu_sync[1];
  assign clk_mem_qualified   = qual_mem_sync[1];
  assign clk_hipi_qualified  = qual_hipi_sync[1];
  assign clock_health_status = {qual_hipi_sync[1], qual_mem_sync[1],
                                 qual_gpgpu_sync[1], qual_sys_r};

  // -----------------------------------------------------------------------
  // Boot FSM (clk_sys domain) -- tracks cold-boot PLL lock-by-deadline.
  // PLL_LOCK_DEADLINE is expressed in clk_sys cycles; if pll_lock_i has not
  // asserted by the time the deadline elapses in BOOT_WAIT_PLL, the
  // first-fault producer triggers 0x65 PLL_NEVER_LOCK.
  // -----------------------------------------------------------------------
  localparam int unsigned PLL_LOCK_DEADLINE = 32'd500_000; // 1 ms @ 500 MHz
  typedef enum logic [1:0] {
    BOOT_POR         = 2'b00,
    BOOT_WAIT_PLL    = 2'b01,
    BOOT_PLL_LOCKED  = 2'b10,
    BOOT_FAULT       = 2'b11
  } boot_state_t;

  boot_state_t boot_state;
  logic [31:0] boot_count;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      boot_state <= BOOT_POR;
      boot_count <= 32'd0;
    end else begin
      case (boot_state)
        BOOT_POR: begin
          boot_count <= 32'd0;
          if (por_sync_sys_n && qual_sys_r)
            boot_state <= BOOT_WAIT_PLL;
        end
        BOOT_WAIT_PLL: begin
          if (pll_lock_i) begin
            boot_state <= BOOT_PLL_LOCKED;
          end else if (boot_count >= PLL_LOCK_DEADLINE) begin
            boot_state <= BOOT_FAULT;
          end else begin
            boot_count <= boot_count + 32'd1;
          end
        end
        BOOT_PLL_LOCKED: begin
          // Stay locked; clear counter. Re-entry to BOOT_WAIT_PLL only via POR.
          boot_count <= 32'd0;
        end
        BOOT_FAULT: begin
          // Latched; recovery via POR only. Aggregator records the fault once.
          boot_count <= 32'd0;
        end
        default: boot_state <= BOOT_POR;
      endcase
    end
  end

  // -----------------------------------------------------------------------
  // Reset release sequencer (clk_sys domain)
  // Release order: sys -> hipi -> mem -> gpgpu
  // Each stage: wait for clock-qualified AND predecessor stable AND
  //             release_req from M03.
  //
  // RST_BLOCKED captures order-blocked / alive-unrecoverable / fault-during-
  // drain: a stage that has its release_req asserted but its clock-qualified
  // flag never arrives (health-loss mid-sequence) or that observes a peer
  // clock-health drop after the release window opened is diverted to
  // RST_BLOCKED, which raises 0x6B RESET_SEQ_ORDER_BLOCKED.
  // -----------------------------------------------------------------------
  // State machine
  typedef enum logic [2:0] {
    RST_IDLE      = 3'b000,
    RST_SYS_REL   = 3'b001,
    RST_HIPI_REL  = 3'b010,
    RST_MEM_REL   = 3'b011,
    RST_GPGPU_REL = 3'b100,
    RST_ALL_DONE  = 3'b101,
    RST_BLOCKED   = 3'b110
  } rst_seq_t;

  rst_seq_t rst_seq_state;

  // Internal reset-released flags (registered, set once per epoch)
  reg rst_sys_released, rst_hipi_released, rst_mem_released, rst_gpgpu_released;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      rst_seq_state    <= RST_IDLE;
      rst_sys_released  <= 1'b0;
      rst_hipi_released <= 1'b0;
      rst_mem_released  <= 1'b0;
      rst_gpgpu_released<= 1'b0;
    end else begin
      case (rst_seq_state)
        RST_IDLE: begin
          if (qual_sys_r)
            rst_seq_state <= RST_SYS_REL;
        end
        RST_SYS_REL: begin
          // BOOTSTRAP FIX (option a): M02 self-releases the sys reset on its OWN
          // clock qualification (qual_sys_r already embeds the settle-count hold
          // and gates against a pre-qualification release), WITHOUT waiting for
          // M03's reset_release_req[0]. This breaks the cold-boot release cycle:
          // M03 is held in rst_sys_n reset and can never assert req[0] first, so
          // an M03-gated sys release deadlocks. M03's reset_release_req now drives
          // only the DOWNSTREAM hipi/mem/gpgpu ordering; reset_release_ack[0] is a
          // level (rst_sys_released) so M03 observes the completed sys release and
          // proceeds in order. Async-assert / sync-release and ordering unchanged.
          if (qual_sys_r) begin
            rst_sys_released  <= 1'b1;
            rst_seq_state     <= RST_HIPI_REL;
          end
        end
        RST_HIPI_REL: begin
          // Order-blocked: req asserted but hipi health lost mid-window, or
          // upstream sys health dropped after the release window opened.
          if (reset_release_req[1] && !qual_hipi_sync[1]) begin
            rst_seq_state <= RST_BLOCKED;
          end else if (reset_release_req[1] && qual_hipi_sync[1]) begin
            rst_hipi_released <= 1'b1;
            rst_seq_state     <= RST_MEM_REL;
          end else if (!qual_sys_r) begin
            rst_seq_state <= RST_BLOCKED;
          end
        end
        RST_MEM_REL: begin
          if (reset_release_req[2] && !qual_mem_sync[1]) begin
            rst_seq_state <= RST_BLOCKED;
          end else if (reset_release_req[2] && qual_mem_sync[1]) begin
            rst_mem_released  <= 1'b1;
            rst_seq_state     <= RST_GPGPU_REL;
          end else if (!qual_sys_r) begin
            rst_seq_state <= RST_BLOCKED;
          end
        end
        RST_GPGPU_REL: begin
          if (reset_release_req[3] && !qual_gpgpu_sync[1]) begin
            rst_seq_state <= RST_BLOCKED;
          end else if (reset_release_req[3] && qual_gpgpu_sync[1]) begin
            rst_gpgpu_released<= 1'b1;
            rst_seq_state     <= RST_ALL_DONE;
          end else if (!qual_sys_r) begin
            rst_seq_state <= RST_BLOCKED;
          end
        end
        RST_ALL_DONE: begin
          // Stable; the epoch already advanced at the sys-release milestone.
          // A health-loss event during drain re-opens the window as BLOCKED.
          if (!qual_sys_r || !qual_hipi_sync[1] ||
              !qual_mem_sync[1] || !qual_gpgpu_sync[1])
            rst_seq_state <= RST_BLOCKED;
        end
        RST_BLOCKED: begin
          // Latched; recovery via POR only. Aggregator records 0x6B once.
        end
        default: rst_seq_state <= RST_IDLE;
      endcase
    end
  end

  // reset_release_ack is a LEVEL (not a one-shot pulse): each bit stays asserted
  // once its domain has been released. M03 wakes several clk_sys cycles AFTER the
  // sys release (it is behind the rst_sys_n 2FF sync), so a pulsed ack[0] would be
  // missed and re-deadlock the downstream handshake. A level ack guarantees M03
  // observes each completed release and advances the fixed sys->hipi->mem->gpgpu
  // order with no request/ack loss. Single-driver on reset_release_req (M03) and
  // the ordering gate (req[d] && qual) are both preserved.
  assign reset_release_ack = {rst_gpgpu_released, rst_mem_released,
                              rst_hipi_released, rst_sys_released};

  // -----------------------------------------------------------------------
  // Per-domain reset synchronisers (async assert, sync release)
  // rst_Xn is asserted when por_n=0 or domain not yet released.
  // -----------------------------------------------------------------------
  // clk_sys reset (2-stage sync; source = por_sync_sys_n & rst_sys_released)
  wire   sys_rst_src   = por_sync_sys_n & rst_sys_released;
  reg [1:0] rst_sys_sync;
  always_ff @(posedge clk_sys or negedge sys_rst_src) begin
    if (!sys_rst_src) rst_sys_sync <= 2'b00;
    else              rst_sys_sync <= {rst_sys_sync[0], 1'b1};
  end
  assign rst_sys_n = rst_sys_sync[1];

  // clk_hipi reset
  wire   hipi_rst_src  = por_n & rst_hipi_released;
  reg [1:0] rst_hipi_sync;
  always_ff @(posedge clk_hipi or negedge hipi_rst_src) begin
    if (!hipi_rst_src) rst_hipi_sync <= 2'b00;
    else               rst_hipi_sync <= {rst_hipi_sync[0], 1'b1};
  end
  assign rst_hipi_n = rst_hipi_sync[1];

  // clk_mem reset
  wire   mem_rst_src   = por_n & rst_mem_released;
  reg [1:0] rst_mem_sync;
  always_ff @(posedge clk_mem or negedge mem_rst_src) begin
    if (!mem_rst_src) rst_mem_sync <= 2'b00;
    else              rst_mem_sync <= {rst_mem_sync[0], 1'b1};
  end
  assign rst_mem_n = rst_mem_sync[1];

  // clk_gpgpu reset
  wire   gpgpu_rst_src = por_n & rst_gpgpu_released;
  reg [1:0] rst_gpgpu_sync;
  always_ff @(posedge clk_gpgpu or negedge gpgpu_rst_src) begin
    if (!gpgpu_rst_src) rst_gpgpu_sync <= 2'b00;
    else                rst_gpgpu_sync <= {rst_gpgpu_sync[0], 1'b1};
  end
  assign rst_gpgpu_n = rst_gpgpu_sync[1];

  // -----------------------------------------------------------------------
  // Epoch counter  (16-bit, monotonic)
  // Contract (M02 MAS.md §7 / FSM.md §6): reset value 16'h0001 on cold POR
  // (epoch 0x0000 reserved "uninitialized"); increments EXACTLY ONCE per
  // cold-POR boot, at the cycle clk_sys first reaches StateRun (i.e. when M02's
  // own sequencer releases the sys reset -> rst_sys_released). First cold boot
  // therefore advances 0x0001 -> 0x0002. Never increments on warm/fault or
  // per-domain reset. M02 is the SINGLE system-epoch owner.
  // -----------------------------------------------------------------------
  reg [15:0] epoch_cnt;
  reg        epoch_valid_r;
  reg        epoch_inc_done;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      epoch_cnt      <= 16'h0001;   // cold-POR re-arm value (0x0000 = uninitialized)
      epoch_valid_r  <= 1'b0;
      epoch_inc_done <= 1'b0;
    end else begin
      epoch_valid_r  <= 1'b0;   // MUTANT me1: pulse-clear reintroduced
      // One-shot advance aligned to clk_sys first reaching StateRun (sys release).
      if (rst_sys_released && !epoch_inc_done) begin
        epoch_cnt      <= epoch_cnt + 16'd1;  // first cold boot: 0x0001 -> 0x0002
        epoch_valid_r  <= 1'b1;
        epoch_inc_done <= 1'b1;
      end
      // Re-arm on POR (handled by reset above); warm/fault/per-domain reset does
      // NOT clear epoch_inc_done, so no non-cold-POR path re-increments.
    end
  end

  assign epoch_broadcast       = epoch_cnt;
  assign epoch_broadcast_valid = epoch_valid_r;

  // -----------------------------------------------------------------------
  // Reset cause (static encoding; extended coverage possible via OI-CLK-002)
  // -----------------------------------------------------------------------
  assign reset_cause      = {7'b0, ~por_n}; // bit 0: POR active
  assign m02_reset_cause_o = reset_cause;   // canonical M02 name for M01 aggregator

  // -----------------------------------------------------------------------
  // First-fault producer (LEG_CLK) -> M01 aggregator
  //
  // Fault codes owned by M02 (per producer_legs[M02]):
  //   0x64 CLOCK_LOSS           !clock_health_status[0]  (heartbeat / sys clock lost)
  //   0x65 PLL_NEVER_LOCK       boot FSM reached BOOT_FAULT via PLL_LOCK_DEADLINE
  //   0x6B RESET_SEQ_ORDER      rst_seq_state == RST_BLOCKED
  //
  // Requester IDs:
  //   0xF0 for 0x64 / 0x65  (clock_loss domain)
  //   0xFA for 0x6B          (reset_sequencer domain)
  //
  // Priority if multiple triggers fire on the same cycle: CLOCK_LOSS > PLL_NEVER_LOCK
  // > RESET_SEQ_ORDER. The hold-until-ack FSM drops subsequent triggers while
  // ff_pending_q is asserted; the M01 aggregator is the single sticky record owner,
  // so a second fault that lands while the first is still pending is captured by
  // M01's own conservation logic, not by re-arming this producer.
  // -----------------------------------------------------------------------
  localparam logic [7:0] FF_CODE_CLOCK_LOSS     = 8'h64;
  localparam logic [7:0] FF_CODE_PLL_NEVER_LOCK = 8'h65;
  localparam logic [7:0] FF_CODE_RESET_SEQ      = 8'h6B;
  localparam logic [7:0] FF_REQID_CLOCK_LOSS    = 8'hF0;
  localparam logic [7:0] FF_REQID_RESET_SEQ     = 8'hFA;

  // leg_id for syndrome: M02 is the sole LEG_CLK producer -> 3'b001.
  localparam logic [2:0] FF_LEG_ID_CLK = 3'b001;

  // Trigger sources (clk_sys domain, level-encoded).
  logic clock_loss_d;
  logic pll_never_lock_d;
  logic reset_seq_order_blocked_d;
  logic ff_trigger;

  assign clock_loss_d             = ~clock_health_status[0]; // sys heartbeat lost
  assign pll_never_lock_d         = (boot_state == BOOT_FAULT);
  assign reset_seq_order_blocked_d = (rst_seq_state == RST_BLOCKED);

  // Priority encoder -> code / reqid / syndrome.
  logic [7:0]  ff_code_sel;
  logic [7:0]  ff_reqid_sel;
  logic [31:0] ff_syndrome_sel;

  always_comb begin
    ff_code_sel     = FF_CODE_RESET_SEQ;
    ff_reqid_sel    = FF_REQID_RESET_SEQ;
    ff_syndrome_sel = 32'h0;
    if (clock_loss_d) begin
      ff_code_sel  = FF_CODE_CLOCK_LOSS;
      ff_reqid_sel = FF_REQID_CLOCK_LOSS;
    end else if (pll_never_lock_d) begin
      ff_code_sel  = FF_CODE_PLL_NEVER_LOCK;
      ff_reqid_sel = FF_REQID_CLOCK_LOSS;
    end
    // Syndrome (informational snapshot at trigger time):
    //   [31:28] clock_health_status[3:0]
    //   [27:24] boot_state[3:0]
    //   [23]    pll_lock_i
    //   [22:7]  reserved (16'b0)
    //   [6:4]   leg_id (LEG_CLK = 3'b001)
    //   [3:1]   reserved
    //   [0]     1'b0
    ff_syndrome_sel = {clock_health_status[3:0], {2'b0, boot_state}, pll_lock_i,
                       16'h0, FF_LEG_ID_CLK, 3'b000, 1'b0};
  end

  assign ff_trigger = clock_loss_d | pll_never_lock_d | reset_seq_order_blocked_d;

  // Hold-until-ack register (168-bit canonical envelope).
  //   [167:152] event_epoch   (self-stamped from M02 epoch_cnt)
  //   [151:120] launch_sequence (M01 fills live from M08; 0 here)
  //   [119:112] fault_code
  //   [111:104] requester_id
  //   [103:40]  address (0 for non-txn faults)
  //   [39:8]    syndrome
  //   [7:0]     reset_cause (M01 fills live from m02_reset_cause_o; 0 here)
  logic        ff_pending_q;
  logic [167:0] ff_payload_q;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      ff_pending_q <= 1'b0;
      ff_payload_q <= 168'h0;
    end else if (ff_pending_q && m02_first_fault_ack_i) begin
      ff_pending_q <= 1'b0;
      // payload retained until next trigger (informational only; aggregator
      // has already copied it).
    end else if (!ff_pending_q && ff_trigger) begin
      ff_pending_q <= 1'b1;
      ff_payload_q <= {
        epoch_cnt,        // [167:152] event_epoch (self-stamped)
        32'h0,            // [151:120] launch_sequence (M01 fills live)
        ff_code_sel,      // [119:112] fault_code
        ff_reqid_sel,     // [111:104] requester_id
        64'h0,            // [103:40]  address (non-txn)
        ff_syndrome_sel,  // [39:8]    syndrome
        8'h0              // [7:0]     reset_cause (M01 fills live)
      };
    end
  end

  // Split the 168-bit payload into the per-field producer ports that
  // match producer_legs[M02].ports.
  assign m02_first_fault_valid_o        = ff_pending_q;
  assign m02_first_fault_event_epoch_o  = ff_payload_q[167:152];
  // launch_sequence [151:120] is not exposed (M01 fills live); retained in payload only.
  assign m02_first_fault_code_o         = ff_payload_q[119:112];
  assign m02_first_fault_reqid_o        = ff_payload_q[111:104];
  assign m02_first_fault_addr_o         = ff_payload_q[103:40];
  assign m02_first_fault_syndrome_o     = ff_payload_q[39:8];

endmodule
`default_nettype wire
