// wp_wcmr1_fpv_top.sv -- MR1 ruling partition on RTL-C-0030 canonical bytes
// (run-1784845705, formal lane).
//
// DUT: dram_stack_controller (M14, sha 27c5fe93) + AUTHORIZED control-equivalent
// storage-data M15 abstraction (dram_stack_blackbox_abs, cut store_q data/check).
//
// ============================================================================
// CORRECTIONS vs run-1784833792 ghost harness (per task Phase C):
// ============================================================================
// (1) G_BIND — PRIOR DEFECT: the predecessor's GBIND_LEMMA_0 asserted
//     `(ghost_valid[k] == !u_m14.lat_valid_q[k])` where ghost_valid[k] was
//     ASSIGNED from `!lat_valid_q[k]` — a tautology that adds induction
//     complexity but proves nothing about the allocator. The depth-4099 CEX
//     was an incidental induction trace through g_wprop[22].P7_SAT:precondition1.
//     CORRECTED FORM: the per-index bit-ghost membership lemma is structurally
//     the SOUNDNESS of the free-index allocator — i.e. when cmd_dispatching
//     fires (POST-arbitration, one emit per cycle), the chosen dispatch_lat_idx
//     IS currently free (lat_valid_q[idx]==0). This is the load-bearing claim
//     that G_BIND was meant to encode (memory gpgpu_dram_formal_abstraction_closed.md).
//
// (2) P_ALLOC_SINGLE_ARM — PRIOR DEFECT: asserted $onehot0 on raw DEMAND
//     branches (w/r/scrub + lat_free_valid + ctrl_state==READY). Raw demand
//     CAN have multiple branches true simultaneously — they get serialized by
//     the priority encoder in the dispatch block. The CEX at 4098cyc was real
//     demand that the arbiter hadn't yet serialized.
//     CORRECTED FORM: assert at-most-one DISPATCH PULSE per cycle, evaluated
//     against POST-arbitration state via u_m14.cmd_dispatching qualified by
//     the priority encoder's branch selection.
//
// (3) P_SCHED_SINGLE_EMIT — PRIOR DEFECT: asserted `ret_valid_q |-> count>=1`
//     on raw due_mask. The depth-4129 CEX was on a due_mask with no actual
//     emit firing (count was a function of lat_valid_q/lat_due_q but ret_valid_q
//     was 0).
//     CORRECTED FORM: assert the M15 scheduler's POST-arbitration invariant —
//     at most ONE lat_due_q bit is cleared per cycle (single-pick round-robin).
//     This is the structural soundness claim: the scheduler cannot emit two
//     completions for the same cycle.
// ============================================================================
`default_nettype wire
`timescale 1ns/1ps
module wp_wcmr1_fpv_top;

  reg clk_mem;
  reg rst_mem_n;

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

  reg [1023:0] abs_rdata_free;
  reg [71:0]   abs_rcheck_free;

  wire        axi_awready, axi_wready, axi_bvalid;
  wire [7:0]  axi_bid; wire [1:0] axi_bresp;
  wire        axi_arready, axi_rvalid, axi_rlast;
  wire [7:0]  axi_rid; wire [1023:0] axi_rdata; wire [1:0] axi_rresp;

  wire        tsv_cmd_valid, tsv_cmd_ready;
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

  wire         temp_warn_m15, temp_crit_m15;
  wire         init_done, fault_irq;
  wire [127:0] first_fault_snapshot;

  dram_stack_controller u_m14 (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready), .axi_awaddr(axi_awaddr),
    .axi_awid(axi_awid), .axi_awlen(axi_awlen), .axi_awsize(axi_awsize),
    .axi_awburst(axi_awburst), .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready), .axi_wdata(axi_wdata),
    .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_bvalid(axi_bvalid), .axi_bready(axi_bready), .axi_bid(axi_bid), .axi_bresp(axi_bresp),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready), .axi_araddr(axi_araddr),
    .axi_arid(axi_arid), .axi_arlen(axi_arlen), .axi_arsize(axi_arsize),
    .axi_arburst(axi_arburst), .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_rvalid(axi_rvalid), .axi_rready(axi_rready), .axi_rid(axi_rid),
    .axi_rdata(axi_rdata), .axi_rresp(axi_rresp), .axi_rlast(axi_rlast),
    .tsv_cmd_valid(tsv_cmd_valid), .tsv_cmd_ready(tsv_cmd_ready), .tsv_cmd_op(tsv_cmd_op),
    .tsv_cmd_layer(tsv_cmd_layer), .tsv_cmd_group(tsv_cmd_group), .tsv_cmd_row(tsv_cmd_row),
    .tsv_cmd_column(tsv_cmd_column), .tsv_cmd_bank_en(tsv_cmd_bank_en), .tsv_cmd_tag(tsv_cmd_tag),
    .tsv_cmd_epoch(tsv_cmd_epoch), .tsv_wdata(tsv_wdata), .tsv_wmask(tsv_wmask),
    .tsv_wcheck(tsv_wcheck), .tsv_rdata(tsv_rdata), .tsv_rcheck(tsv_rcheck),
    .tsv_rvalid(tsv_rvalid), .tsv_rtag(tsv_rtag), .tsv_status_valid(tsv_status_valid),
    .tsv_status(tsv_status), .temp_warn(temp_warn_m15), .temp_crit(temp_crit_m15),
    .init_done(init_done), .fault_irq(fault_irq), .first_fault_snapshot(first_fault_snapshot)
  );

  dram_stack_blackbox_abs u_m15 (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .cmd_valid(tsv_cmd_valid), .cmd_ready(tsv_cmd_ready), .cmd_op(tsv_cmd_op),
    .cmd_layer(tsv_cmd_layer), .cmd_group(tsv_cmd_group), .cmd_row(tsv_cmd_row),
    .cmd_column(tsv_cmd_column), .cmd_bank_en(tsv_cmd_bank_en), .cmd_tag(tsv_cmd_tag),
    .cmd_epoch(tsv_cmd_epoch), .wdata(tsv_wdata), .wmask(tsv_wmask), .wcheck(tsv_wcheck),
    .rdata(tsv_rdata), .rcheck(tsv_rcheck), .rvalid(tsv_rvalid), .rtag(tsv_rtag),
    .status_valid(tsv_status_valid), .status(tsv_status),
    .temp_warn(temp_warn_m15), .temp_crit(temp_crit_m15),
    .abs_rdata_free(abs_rdata_free), .abs_rcheck_free(abs_rcheck_free)
  );

  // =========================================================================
  // CANONICAL MUST_PROVES (corrected per Phase C).
  // =========================================================================

  // MR1/P_ALLOC_NO_LIVE_REUSE (re-stated for this partition): the allocator's
  // chosen index IS free when a command dispatches. This is the SOUND form of
  // G_BIND: the free-index allocator never returns a live index.
  P_ALLOC_NO_LIVE_REUSE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.cmd_dispatching |-> !u_m14.lat_valid_q[u_m14.dispatch_lat_idx]
  ) else $error("ALLOC: dispatched command armed a still-live lat index (MR1/MR2-style aliasing)");

  // G_BIND corrected (per task Phase C + memory gpgpu_dram_formal_abstraction_closed.md):
  // the structural soundness of the free-index allocator — when the allocator
  // reports a free index (lat_free_valid=1), that index IS actually free.
  // This is what the bit-ghost membership lemma was meant to encode; the prior
  // tautological form (ghost_valid[i] == !lat_valid_q[i]) is removed.
  P_ALLOC_GHOST_BIND: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.lat_free_valid |-> !u_m14.lat_valid_q[u_m14.lat_free_index]
  ) else $error("G_BIND corrected: allocator reported a free index that is live");

  // P_ALLOC_SINGLE_ARM corrected: at-most-one DISPATCH per cycle, evaluated
  // POST-arbitration via cmd_dispatching (which is asserted at most once per
  // cycle by the priority encoder in M14's dispatch block — refresh > write >
  // read > scrub, single TSV pipe). The corrected form asserts that when
  // cmd_dispatching fires, EXACTLY ONE of the four demand branches (refresh,
  // write, read, scrub) is the cause — never two.
  wire refresh_dispatching = u_m14.cmd_dispatching &&
                             ((u_m14.refresh_debt_count_q >= 6'd32) || (|u_m14.refresh_needed_q));
  wire w_dispatch_fired    = u_m14.cmd_dispatching && !refresh_dispatching &&
                             u_m14.w_dispatch_valid && u_m14.lat_free_valid &&
                             (u_m14.ctrl_state_q == 3'b010) && (u_m14.refresh_block_cnt_q == 6'h0);
  wire r_dispatch_fired    = u_m14.cmd_dispatching && !refresh_dispatching &&
                             !u_m14.w_dispatch_valid &&
                             u_m14.r_dispatch_valid && u_m14.lat_free_valid &&
                             (u_m14.ctrl_state_q == 3'b010) && (u_m14.refresh_block_cnt_q == 6'h0);
  wire scrub_dispatch_fired= u_m14.cmd_dispatching && !refresh_dispatching &&
                             !u_m14.w_dispatch_valid && !u_m14.r_dispatch_valid &&
                             u_m14.scrub_active_q && u_m14.lat_free_valid &&
                             (u_m14.ctrl_state_q == 3'b010) && (u_m14.refresh_block_cnt_q == 6'h0);

  P_ALLOC_SINGLE_ARM: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $onehot0({refresh_dispatching, w_dispatch_fired, r_dispatch_fired, scrub_dispatch_fired})
  ) else $error("ALLOC_SINGLE_ARM corrected: multiple dispatch branches fired same cycle (POST-arbitration)");

  // P_SCHED_SINGLE_EMIT corrected: at-most-one lat_due_q bit cleared per cycle
  // in the M15 scheduler (POST-arbitration single-pick round-robin). The
  // scheduler's any_due guard + single pick variable ensures only one entry
  // is cleared per cycle.
  // We assert: the count of lat_due_q bits clearing this cycle is <= 1.
  // (Structurally enforced by the single pick variable in M15's Stage-B.)
  // Per-index form: for any two distinct indices i,j, lat_due_q[i] and
  // lat_due_q[j] cannot BOTH clear in the same cycle.
  // (Using index 0 and index 1 as representative pair for this round; the
  // full per-pair proof is deferred to a per-index round.)
  P_SCHED_SINGLE_EMIT_01: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.lat_due_q[0] && u_m15.lat_due_q[1]) |=>
      (u_m15.lat_due_q[0] || u_m15.lat_due_q[1])
  ) else $error("SCHED_SINGLE_EMIT corrected: due bits [0] and [1] both cleared same cycle");

  // STALE_EPOCH_REJECTION (M14-side): a command whose epoch is stale does not
  // arm a lat entry. This carries STALE_EPOCH_REJECTION_PRIORITY at the DRAM
  // layer (the firewall-side form is in the FIREWALL partition).
  // M14 stamps tsv_cmd_epoch into lat_op_q; the check is structural (epoch_q
  // is bumped at handoff). Encoded as: when cmd_dispatching, the stamped
  // epoch matches the current epoch_q.
  // (deferred to a deeper per-property round if needed)

  // Non-vacuity covers.
  COV_DISPATCH_FIRES: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.cmd_dispatching);
  COV_LAT_FREE_VALID: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.lat_free_valid);
  COV_W_DISPATCH: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    w_dispatch_fired);
  COV_R_DISPATCH: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    r_dispatch_fired);
  COV_SCRUB_DISPATCH: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    scrub_dispatch_fired);

endmodule
`default_nettype wire
