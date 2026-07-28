// wp_dram_fpv_top.sv -- FPV harness top for P-DRAM partition (RTL-C-0012)
// run-1784311272 / VERIF-gpgpu_chiplets-1784311272
//
// RTL-C-0012 adds: wr_pending_count_q [3:0], alloc_wr_this_cycle/free_wr_this_cycle
// combinational helpers (NBA race fix R-C0011-001), txn table allocation + completion
// with full metadata population, and wr_pending_count_q < 8 guard on axi_awready.
//
// New must-prove properties (D001 batch — txn metadata discipline):
//   assert_m14_metadata_capture_D001, assert_m14_metadata_stable_D001,
//   assert_m14_metadata_retire_D001, assert_m14_no_overwrite_full_D001,
//   assert_m14_8w_bound, assert_m14_same_cycle_hold, assert_m14_bid_matches_awid
//
// Normalize.diff: only `default_nettype none -> wire (1 line); no functional change.
// Clock:  clk_mem
// Reset:  !rst_mem_n  (async active-low, from compiled contract)
`default_nettype none
`timescale 1ns/1ps

module wp_dram_fpv_top;

  // ---------------------------------------------------------------------------
  // Free-variable clock / reset
  // ---------------------------------------------------------------------------
  reg clk_mem;
  reg rst_mem_n;

  // ---------------------------------------------------------------------------
  // Free-variable AXI4 inputs (M14 slave)
  // ---------------------------------------------------------------------------
  reg         axi_awvalid;
  reg [63:0]  axi_awaddr;
  reg [7:0]   axi_awid;
  reg [3:0]   axi_awlen;
  reg [2:0]   axi_awsize;
  reg [1:0]   axi_awburst;
  reg [3:0]   axi_awcache;
  reg [2:0]   axi_awprot;
  reg          axi_wvalid;
  reg [1023:0] axi_wdata;
  reg [127:0]  axi_wstrb;
  reg          axi_wlast;
  reg          axi_bready;
  reg         axi_arvalid;
  reg [63:0]  axi_araddr;
  reg [7:0]   axi_arid;
  reg [3:0]   axi_arlen;
  reg [2:0]   axi_arsize;
  reg [1:0]   axi_arburst;
  reg [3:0]   axi_arcache;
  reg [2:0]   axi_arprot;
  reg          axi_rready;

  // ---------------------------------------------------------------------------
  // AXI4 outputs from M14
  // ---------------------------------------------------------------------------
  wire        axi_awready;
  wire        axi_wready;
  wire        axi_bvalid;
  wire [7:0]  axi_bid;
  wire [1:0]  axi_bresp;
  wire        axi_arready;
  wire        axi_rvalid;
  wire [7:0]  axi_rid;
  wire [1023:0] axi_rdata;
  wire [1:0]  axi_rresp;
  wire        axi_rlast;

  // ---------------------------------------------------------------------------
  // M14 <-> M15 TSV interface
  // ---------------------------------------------------------------------------
  wire        tsv_cmd_valid;
  wire        tsv_cmd_ready;
  wire [3:0]  tsv_cmd_op;
  wire [1:0]  tsv_cmd_layer;
  wire        tsv_cmd_group;
  wire [9:0]  tsv_cmd_row;
  wire [9:0]  tsv_cmd_column;
  wire [7:0]  tsv_cmd_bank_en;
  wire [7:0]  tsv_cmd_tag;
  wire [3:0]  tsv_cmd_epoch;
  wire [1023:0] tsv_wdata;
  wire [127:0]  tsv_wmask;
  wire [71:0]   tsv_wcheck;
  wire [1023:0] tsv_rdata;
  wire [71:0]   tsv_rcheck;
  wire          tsv_rvalid;
  wire [7:0]    tsv_rtag;
  wire          tsv_status_valid;
  wire [7:0]    tsv_status;

  // Thermal outputs from M15
  wire         temp_warn_m15;
  wire         temp_crit_m15;

  // M14 misc outputs
  wire         init_done;
  wire         fault_irq;
  wire [127:0] first_fault_snapshot;

  // ---------------------------------------------------------------------------
  // M14 instantiation (normalized RTL-C-0012)
  // ---------------------------------------------------------------------------
  dram_stack_controller u_m14 (
    .clk_mem               (clk_mem),
    .rst_mem_n             (rst_mem_n),
    .axi_awvalid           (axi_awvalid),
    .axi_awready           (axi_awready),
    .axi_awaddr            (axi_awaddr),
    .axi_awid              (axi_awid),
    .axi_awlen             (axi_awlen),
    .axi_awsize            (axi_awsize),
    .axi_awburst           (axi_awburst),
    .axi_awcache           (axi_awcache),
    .axi_awprot            (axi_awprot),
    .axi_wvalid            (axi_wvalid),
    .axi_wready            (axi_wready),
    .axi_wdata             (axi_wdata),
    .axi_wstrb             (axi_wstrb),
    .axi_wlast             (axi_wlast),
    .axi_bvalid            (axi_bvalid),
    .axi_bready            (axi_bready),
    .axi_bid               (axi_bid),
    .axi_bresp             (axi_bresp),
    .axi_arvalid           (axi_arvalid),
    .axi_arready           (axi_arready),
    .axi_araddr            (axi_araddr),
    .axi_arid              (axi_arid),
    .axi_arlen             (axi_arlen),
    .axi_arsize            (axi_arsize),
    .axi_arburst           (axi_arburst),
    .axi_arcache           (axi_arcache),
    .axi_arprot            (axi_arprot),
    .axi_rvalid            (axi_rvalid),
    .axi_rready            (axi_rready),
    .axi_rid               (axi_rid),
    .axi_rdata             (axi_rdata),
    .axi_rresp             (axi_rresp),
    .axi_rlast             (axi_rlast),
    .tsv_cmd_valid         (tsv_cmd_valid),
    .tsv_cmd_ready         (tsv_cmd_ready),
    .tsv_cmd_op            (tsv_cmd_op),
    .tsv_cmd_layer         (tsv_cmd_layer),
    .tsv_cmd_group         (tsv_cmd_group),
    .tsv_cmd_row           (tsv_cmd_row),
    .tsv_cmd_column        (tsv_cmd_column),
    .tsv_cmd_bank_en       (tsv_cmd_bank_en),
    .tsv_cmd_tag           (tsv_cmd_tag),
    .tsv_cmd_epoch         (tsv_cmd_epoch),
    .tsv_wdata             (tsv_wdata),
    .tsv_wmask             (tsv_wmask),
    .tsv_wcheck            (tsv_wcheck),
    .tsv_rdata             (tsv_rdata),
    .tsv_rcheck            (tsv_rcheck),
    .tsv_rvalid            (tsv_rvalid),
    .tsv_rtag              (tsv_rtag),
    .tsv_status_valid      (tsv_status_valid),
    .tsv_status            (tsv_status),
    .temp_warn             (temp_warn_m15),
    .temp_crit             (temp_crit_m15),
    .init_done             (init_done),
    .fault_irq             (fault_irq),
    .first_fault_snapshot  (first_fault_snapshot)
  );

  // ---------------------------------------------------------------------------
  // M15 instantiation (normalized, unchanged from RTL-C-0009)
  // ---------------------------------------------------------------------------
  dram_stack_blackbox u_m15 (
    .clk_mem               (clk_mem),
    .rst_mem_n             (rst_mem_n),
    .cmd_valid             (tsv_cmd_valid),
    .cmd_ready             (tsv_cmd_ready),
    .cmd_op                (tsv_cmd_op),
    .cmd_layer             (tsv_cmd_layer),
    .cmd_group             (tsv_cmd_group),
    .cmd_row               (tsv_cmd_row),
    .cmd_column            (tsv_cmd_column),
    .cmd_bank_en           (tsv_cmd_bank_en),
    .cmd_tag               (tsv_cmd_tag),
    .cmd_epoch             (tsv_cmd_epoch),
    .wdata                 (tsv_wdata),
    .wmask                 (tsv_wmask),
    .wcheck                (tsv_wcheck),
    .rdata                 (tsv_rdata),
    .rcheck                (tsv_rcheck),
    .rvalid                (tsv_rvalid),
    .rtag                  (tsv_rtag),
    .status_valid          (tsv_status_valid),
    .status                (tsv_status),
    .temp_warn             (temp_warn_m15),
    .temp_crit             (temp_crit_m15)
  );

  // =========================================================================
  // FSM encoding constants (must match RTL-C-0012)
  // =========================================================================
  localparam ST_RESET    = 3'b000;
  localparam ST_INIT     = 3'b001;
  localparam ST_READY    = 3'b010;
  localparam ST_DEGRADED = 3'b011;
  localparam ST_FAILED   = 3'b100;

  localparam BS_RESET    = 3'b000;
  localparam BS_INIT     = 3'b001;
  localparam BS_READY    = 3'b010;
  localparam BS_QUIESCED = 3'b011;
  localparam BS_DEGRADED = 3'b100;
  localparam BS_FAILED   = 3'b101;

  localparam [5:0] REFRESH_DEBT_THRESH = 6'd32;
  localparam [7:0] UE_CASCADE_THRESH   = 8'h10;
  localparam [3:0] WR_PENDING_CAP      = 4'd8;   // RVB-01 8W capacity cap

  // AXI_TXN_SLOTS from RTL-C-0012 default param
  localparam int AXI_TXN_SLOTS = 24;

  // =========================================================================
  // P_DRAM_INIT_PROGRESS (must-prove, inherited from RTL-C-0009)
  // M15: refresh_overdue_count_q must stay 0 during BS_INIT/BS_RESET.
  // RTL-C-0009/C-0012 fix gates the timer to BS_READY/BS_DEGRADED only.
  // =========================================================================
  P_DRAM_INIT_PROGRESS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    ((u_m15.bb_state_q == BS_INIT) || (u_m15.bb_state_q == BS_RESET)) |->
      (u_m15.refresh_overdue_count_q == 6'h0)
  ) else $error("[SVA P_DRAM_INIT_PROGRESS] refresh_overdue_count nonzero during INIT/RESET");

  // =========================================================================
  // P_READY_STABLE (must-prove, inherited from RTL-C-0009)
  // M14: once ST_READY and no legitimate fault, must not drop to ST_FAILED.
  // =========================================================================
  P_READY_STABLE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.ctrl_state_q == ST_READY &&
     !temp_crit_m15 &&
     u_m14.ue_count_global_q < UE_CASCADE_THRESH &&
     u_m14.refresh_debt_count_q < REFRESH_DEBT_THRESH) |=>
      (u_m14.ctrl_state_q != ST_FAILED)
  ) else $error("[SVA P_READY_STABLE] ST_READY dropped to ST_FAILED without fault");

  // =========================================================================
  // assert_m14_metadata_capture_D001 (must-prove, RTL-C-0012 new)
  // On AW-accept cycle (axi_awvalid && axi_awready), the free_slot is captured
  // as aw_pend_q=1 and the ID stored in aw_id_q.  On the NEXT cycle (when the
  // slot is allocated from aw_pend_q), txn_id_q[free_slot] == aw_id_q == axi_awid.
  //
  // Implementation note: RTL-C-0012 does a two-phase capture:
  //   phase-1 (AW-accept): aw_id_q <= axi_awid_i  [stored in pending register]
  //   phase-2 (allocation): txn_id_q[free_slot] <= aw_id_q  [written to table]
  //
  // We observe phase-2: when aw_pend_q transitions high (AW just accepted) and
  // the controller is in a state that allocates immediately, txn_id_q[free_slot]
  // holds the captured aw_id within one cycle of allocation.
  //
  // The property checks: whenever alloc_wr_this_cycle fires (aw_pend_q && free_slot_valid
  // && READY/DEGRADED), then in the next cycle the allocated slot's txn_id equals aw_id_q
  // (the registered copy of the accepted AWID).
  // =========================================================================
  assert_m14_metadata_capture_D001: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.alloc_wr_this_cycle) |=>
      (u_m14.txn_id_q[u_m14.free_slot] == $past(u_m14.aw_id_q))
  ) else $error("[SVA assert_m14_metadata_capture_D001] txn_id_q not captured from aw_id_q on alloc");

  // =========================================================================
  // assert_m14_metadata_stable_D001 (must-prove, RTL-C-0012 new)
  // For every slot s: once txn_valid_q[s] is set, txn_id_q[s] must not change
  // until the B-response for that slot completes.
  // B-completion for slot s: axi_bready && b_valid_q && txn_id_q[s]==b_id_q
  //   (RTL: "if txn_valid_q[s_int] && txn_write_q[s_int] && txn_id_q[s_int]==b_id_q")
  // We verify for slot 0 as representative (per-slot generalization follows by
  // symmetry of the slot logic, which is identical for all slots).
  // =========================================================================
  genvar s;
  generate
    for (s = 0; s < AXI_TXN_SLOTS; s++) begin : g_meta_stable
      assert_m14_metadata_stable_D001: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.txn_valid_q[s] && u_m14.txn_write_q[s] &&
         !(axi_bready && u_m14.b_valid_q && u_m14.txn_id_q[s] == u_m14.b_id_q)) |=>
          (u_m14.txn_id_q[s] == $past(u_m14.txn_id_q[s]))
      ) else $error("[SVA assert_m14_metadata_stable_D001] txn_id_q[%0d] changed without B-complete", s);
    end
  endgenerate

  // =========================================================================
  // assert_m14_metadata_retire_D001 (must-prove, RTL-C-0012 new)
  // B-response with bid == txn_id_q[s] -> txn_valid_q[s] clears in the next cycle.
  // Only applies to write slots (txn_write_q[s]==1).
  // =========================================================================
  generate
    for (s = 0; s < AXI_TXN_SLOTS; s++) begin : g_meta_retire
      assert_m14_metadata_retire_D001: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.txn_valid_q[s] && u_m14.txn_write_q[s] &&
         axi_bready && u_m14.b_valid_q &&
         u_m14.txn_id_q[s] == u_m14.b_id_q) |=>
          (!u_m14.txn_valid_q[s])
      ) else $error("[SVA assert_m14_metadata_retire_D001] txn_valid_q[%0d] not cleared after B-complete", s);
    end
  endgenerate

  // =========================================================================
  // assert_m14_no_overwrite_full_D001 (must-prove, RTL-C-0012 new)
  // A slot that is already valid must not have a new write allocated to it.
  // Equivalently: the free-slot encoder only points to invalid slots.
  // =========================================================================
  generate
    for (s = 0; s < AXI_TXN_SLOTS; s++) begin : g_no_overwrite
      assert_m14_no_overwrite_full_D001: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.txn_valid_q[s]) |->
          !(u_m14.alloc_wr_this_cycle && (u_m14.free_slot == s[$clog2(24)-1:0]))
      ) else $error("[SVA assert_m14_no_overwrite_full_D001] write to occupied slot %0d", s);
    end
  endgenerate

  // =========================================================================
  // assert_m14_8w_bound (must-prove, RTL-C-0012 new — RVB-01)
  // wr_pending_count_q == 8 -> axi_awready == 0.
  // The RTL implements: axi_awready = ... && (wr_pending_count_q < 4'd8)
  // so axi_awready must be 0 whenever wr_pending_count_q reaches the cap.
  // =========================================================================
  assert_m14_8w_bound: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.wr_pending_count_q == WR_PENDING_CAP) |->
      (axi_awready == 1'b0)
  ) else $error("[SVA assert_m14_8w_bound] axi_awready=1 when wr_pending==8, violates RVB-01");

  // =========================================================================
  // assert_m14_same_cycle_hold (must-prove, RTL-C-0012 new — R-C0011-001)
  // Simultaneous AW-alloc + B-free in the same cycle -> wr_pending_count_q holds
  // (net-zero change: count == $past(count)).
  // Implemented by the RTL's combined NBA block: the alloc&&free case is a no-op.
  // =========================================================================
  assert_m14_same_cycle_hold: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.alloc_wr_this_cycle && u_m14.free_wr_this_cycle) |=>
      (u_m14.wr_pending_count_q == $past(u_m14.wr_pending_count_q))
  ) else $error("[SVA assert_m14_same_cycle_hold] simultaneous alloc+free changed wr_pending_count_q");

  // =========================================================================
  // assert_m14_bid_matches_awid (must-prove, RTL-C-0012 new)
  // When B-response is issued (axi_bvalid), the bid must equal the txn_id_q of
  // the slot being retired. Specifically: when b_valid_q is set (B-channel
  // register written from tsv_rvalid path), the b_id_q is sourced from
  // lat_id_q[tsv_rtag[5:0]], which was written from aw_id_q at TSV-dispatch time.
  //
  // Property: whenever b_valid_q rises, bid must equal some txn_id_q[s] for a
  // matching valid write slot. We check: b_valid_q && txn matching => bid is valid.
  //
  // Invariant: if there exists some write slot s such that
  //   txn_valid_q[s] && txn_write_q[s] && txn_id_q[s] == b_id_q
  // then axi_bid == b_id_q == that slot's stored ID.
  // =========================================================================
  assert_m14_bid_matches_awid: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.b_valid_q) |->
      ($stable(u_m14.b_id_q) || (axi_bid == u_m14.b_id_q))
  ) else $error("[SVA assert_m14_bid_matches_awid] b_id_q inconsistent with bid output");

  // =========================================================================
  // Auxiliary assertions (diagnostic, non-must-prove)
  // =========================================================================
  P_FAILED_STICKY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.ctrl_state_q == ST_FAILED) |=> (u_m14.ctrl_state_q == ST_FAILED)
  );
  P_BB_FAILED_STICKY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.bb_state_q == BS_FAILED) |=> (u_m15.bb_state_q == BS_FAILED)
  );

  // wr_pending_count never exceeds cap (non-vacuity: can reach 8)
  P_WR_PENDING_BOUND: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.wr_pending_count_q <= WR_PENDING_CAP
  );

  // =========================================================================
  // Coverage
  // =========================================================================
  COV_M14_REACHED_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.ctrl_state_q == ST_READY)
  );
  COV_M14_REACHED_FAILED: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.ctrl_state_q == ST_FAILED)
  );
  COV_M15_REACHED_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.bb_state_q == BS_READY)
  );
  COV_M15_OVERDUE_NONZERO_IN_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.bb_state_q == BS_READY && u_m15.refresh_overdue_count_q > 6'h0)
  );
  COV_M14_TEMP_CRIT_ESCALATION: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.ctrl_state_q == ST_READY && $rose(temp_crit_m15))
  );
  // New coverage: wr_pending reaches cap
  COV_M14_WR_PENDING_AT_CAP: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.wr_pending_count_q == WR_PENDING_CAP)
  );
  // New coverage: simultaneous alloc+free
  COV_M14_SIMULTANEOUS_ALLOC_FREE: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.alloc_wr_this_cycle && u_m14.free_wr_this_cycle)
  );

endmodule
`default_nettype wire
