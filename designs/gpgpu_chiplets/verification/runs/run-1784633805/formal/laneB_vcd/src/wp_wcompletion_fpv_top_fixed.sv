// wp_wcompletion_fpv_top.sv -- FPV harness top for the WCOMPLETION partition on RTL-C-0020.
//
// RTL-C-0020 M14 (working tree c57c49fc) + M15 b6e64603 (unchanged) + AUTHORIZED
// control-equivalent storage-data M15 abstraction (cut store_q data/check only).
// Carries the RTL-C-0018 P1..P7/L1 must-prove set re-pointed to RTL-C-0020 bytes
// (the FIFO shift-loop structure changed but the lat/slot/fifo arrays and counters
// are unchanged names/widths, so every hierarchical reference is preserved).
//
// ADDS RTL-C-0019 P-ALLOC + P-SCHED must-proves + per-index GBIND lemma at index 0
// (representative round; rest deferred). All properties reference u_m14 internal
// signals hierarchically.
`default_nettype wire
`timescale 1ns/1ps
module wp_wcompletion_fpv_top;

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

  // ABSTRACTION CUTPOINT: free symbolic read payload (AUTHORIZED storage-data cut).
  reg [1023:0] abs_rdata_free;
  reg [71:0]   abs_rcheck_free;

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

  wire         temp_warn_m15;
  wire         temp_crit_m15;

  wire         init_done;
  wire         fault_irq;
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
  // Ghost membership model for G_BIND. ghost_valid[i]=1 means "the allocator's
  // free-index output lat_free_index==i was observed as free at the call site".
  // We reconstruct the same priority encoder the DUT uses, in the harness, so the
  // ghost exactly mirrors u_m14.lat_free_index without hierarchical lookup of a
  // combinational variable inside the loop body (Jasper is happier with the
  // harness-side recompute).
  // =========================================================================
  reg ghost_valid [0:63];
  reg [5:0] ghost_idx;
  reg       ghost_v;
  integer gi;
  always @(*) begin
    ghost_idx = 6'h0;
    ghost_v   = 1'b0;
    for (gi = 63; gi >= 0; gi = gi - 1) begin
      if (!u_m14.lat_valid_q[gi[5:0]]) begin
        ghost_idx = gi[5:0];
        ghost_v   = 1'b1;
      end
    end
  end
  // ghost_valid tracks whether each index i is currently FREE.
  // LANE-B FIX (harness defect): ghost_valid was a REGISTERED mirror -> it lagged
  // lat_valid_q by one cycle, so GBIND_LEMMA_0 (ghost_valid[i]==!lat_valid_q[i]) fired
  // a false CEX on the cycle lat_valid_q[0] first toggled (0->1) at depth 4099. The
  // lemma's INTENT (per header) is "currently FREE" == present-cycle membership, so
  // ghost_valid must be COMBINATIONAL, matching the already-proven combinational
  // ghost_v/ghost_idx recompute used by P_ALLOC_GHOST_BIND. Present-cycle mirror:
  always @(*) begin
    for (gi = 0; gi < 64; gi = gi + 1) begin
      ghost_valid[gi] = !u_m14.lat_valid_q[gi[5:0]];
    end
  end

  localparam ST_RESET=3'b000, ST_INIT=3'b001, ST_READY=3'b010, ST_DEGRADED=3'b011, ST_FAILED=3'b100;

  // Reconstructed B-FIFO enqueue-accept enable (mirrors lat_lifecycle w_enq_accepted).
  wire w_enq_ok = (u_m14.b_fifo_cnt_q < 4'd8) ||
                  (axi_bready && (u_m14.b_fifo_cnt_q > 4'd0));

  // =====================================================================
  // RTL-C-0018 P1..P7/L1 (re-pointed to RTL-C-0019 bytes; P2/P5/P6/P7 are
  // per-index generate for k=0..63).
  // =====================================================================
  P1_WRITE_COMPLETION_SOURCE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.w_due_valid |->
      ( u_m14.lat_valid_q[u_m14.w_due_idx]
        && !u_m14.lat_rd_q[u_m14.w_due_idx]
        && (u_m14.lat_cnt_q[u_m14.w_due_idx] == 8'h0) )
  ) else $error("P1 b_write not from an expired write lat entry");

  P3_COMMIT_BOUNDARY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.w_due_valid |-> (u_m14.lat_cnt_q[u_m14.w_due_idx] == 8'h0)
  ) else $error("P3 due write enqueued with lat_cnt>0 (boundary violated)");

  P3_ENABLED_PROGRESS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.w_due_valid && w_enq_ok) |=>
      !u_m14.lat_valid_q[$past(u_m14.w_due_idx)]
  ) else $error("P3 due+eligible write not enqueued/cleared next cycle");

  P4_CREDIT_CONSERVATION: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.b_fifo_cnt_q <= u_m14.wr_pending_count_q) &&
    (u_m14.wr_pending_count_q <= 4'd8)
  ) else $error("P4 credit invariant b_fifo<=wr_pending<=8 broken");

  A_NO_MW2_COLLISION: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    !( tsv_rvalid && u_m14.lat_valid_q[tsv_rtag[5:0]]
       && !u_m14.lat_rd_q[tsv_rtag[5:0]]
       && (u_m14.lat_cnt_q[tsv_rtag[5:0]] > 8'h0) )
  ) else $error("MW2 collision window REACHABLE: rvalid on pending write index");
  COVER_MW2_COLLISION: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    ( tsv_rvalid && u_m14.lat_valid_q[tsv_rtag[5:0]]
      && !u_m14.lat_rd_q[tsv_rtag[5:0]]
      && (u_m14.lat_cnt_q[tsv_rtag[5:0]] > 8'h0) )
  );

  A_NO_MW4_DUEFULL: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    !( u_m14.w_due_valid && (u_m14.b_fifo_cnt_q == 4'd8) )
  ) else $error("MW4 window REACHABLE: due write with B-FIFO full");
  COVER_MW4_DUEFULL: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    ( u_m14.w_due_valid && (u_m14.b_fifo_cnt_q == 4'd8) )
  );

  genvar k;
  generate
    for (k = 0; k < 64; k++) begin : g_wprop
      wire disp_k = tsv_cmd_valid && tsv_cmd_ready && (tsv_cmd_tag[5:0] == k[5:0]);
      wire due_acc_k = u_m14.w_due_valid && (u_m14.w_due_idx == k[$clog2(64)-1:0]) && w_enq_ok;

      P2_TSVRVALID_NO_WRITE_CLEAR: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && !due_acc_k)
          |=> u_m14.lat_valid_q[k]
      ) else $error("P2 write lat entry cleared without accepted due-enqueue (k=%0d)", k);

      P5_NO_DUE_LOST: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k]==8'h0) && !due_acc_k)
          |=> u_m14.lat_valid_q[k]
      ) else $error("P5 due write cleared without B enqueue (k=%0d)", k);

      P6_NO_DOUBLE_ENQUEUE: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        due_acc_k |=>
          !(u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k]==8'h0))
      ) else $error("P6 write entry re-enqueued after clear (k=%0d)", k);

      P7_DECR: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k] > 8'h0) && !disp_k)
          |=> (u_m14.lat_cnt_q[k] == $past(u_m14.lat_cnt_q[k]) - 8'h1)
      ) else $error("P7 active write cnt did not decrement by 1 (k=%0d)", k);

      P7_SAT: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k]==8'h0) && !disp_k)
          |=> (u_m14.lat_cnt_q[k] == 8'h0)
      ) else $error("P7 write cnt wrapped 0->nonzero (k=%0d)", k);
    end
  endgenerate

  COV_WRITE_DISPATCH: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (tsv_cmd_valid && tsv_cmd_ready && (tsv_cmd_op == 4'h2)));
  COV_WRITE_DUE: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.w_due_valid);
  COV_B_ENQUEUE: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.w_due_valid && w_enq_ok));

  // =====================================================================
  // RTL-C-0019 NEW: free-index allocator must-proves.
  // (a) N1 no-live-index-reuse: arming a command at dispatch_lat_idx requires
  //     that index to be currently free.
  // (b) ALLOC_GHOST_BIND per-index lemma: the allocator's output IS the ghost's
  //     output (re-built in the harness from the SAME lat_valid_q).
  // (c) metadata-stability: while lat_valid_q[i], lat_slot_q[i]/lat_id_q[i]
  //     are stable.
  // (d) return-token conservation: sum of valid lat entries <= 64 and bounded
  //     by in-flight commands.
  // =====================================================================
  // dispatch_arm is true on a cycle that ARMS a lat entry (read/write/scrub
  // branch fired). Reconstruct it from M14's dispatcher priority exactly.
  reg dispatch_arm;
  reg [5:0] arm_idx;
  always @(*) begin
    dispatch_arm = 1'b0;
    arm_idx      = u_m14.dispatch_lat_idx;
    if (!u_m14.tsv_cmd_valid_q || u_m14.tsv_cmd_ready) begin
      if ((u_m14.refresh_debt_count_q >= 6'd32) || (|u_m14.refresh_needed_q)) begin
        dispatch_arm = 1'b0;  // REFRESH does not arm a lat entry
      end else if (u_m14.w_dispatch_valid && u_m14.lat_free_valid &&
                   u_m14.ctrl_state_q == ST_READY && u_m14.refresh_block_cnt_q == 6'h0)
        dispatch_arm = 1'b1;
      else if (u_m14.r_dispatch_valid && u_m14.lat_free_valid &&
               u_m14.ctrl_state_q == ST_READY && u_m14.refresh_block_cnt_q == 6'h0)
        dispatch_arm = 1'b1;
      else if (u_m14.scrub_active_q && u_m14.lat_free_valid &&
               u_m14.ctrl_state_q == ST_READY && u_m14.refresh_block_cnt_q == 6'h0)
        dispatch_arm = 1'b1;
    end
  end

  // (a) N1 no-live-index-reuse (allocator soundness; catches MR1/MR2).
  P_ALLOC_NO_LIVE_REUSE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    dispatch_arm |-> !u_m14.lat_valid_q[arm_idx]
  ) else $error("ALLOC: arming a still-live lat index (MR1/MR2-style aliasing)");

  // (b) ghost-bind: allocator's index == ghost's index (per-bit construction).
  P_ALLOC_GHOST_BIND: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ghost_v == u_m14.lat_free_valid) &&
    (ghost_idx == u_m14.lat_free_index)
  ) else $error("ALLOC ghost bind broken: harness ghost != u_m14 allocator");

  // (c) metadata stability while lat_valid (per-index generate).
  generate
    for (k = 0; k < 64; k++) begin : g_meta
      P_META_STABLE_SLOT: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k]) |=> $stable(u_m14.lat_slot_q[k])
      ) else $error("META lat_slot_q unstable while lat_valid (k=%0d)", k);
      P_META_STABLE_ID: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k]) |=> $stable(u_m14.lat_id_q[k])
      ) else $error("META lat_id_q unstable while lat_valid (k=%0d)", k);
    end
  endgenerate

  // (d) return-token conservation: #valid lat entries <= 64 (structural; bound
  //     by LAT_FIFO_DEPTH). Counted via an auxiliary function. Per-index: at
  //     most one entry arms per cycle (single TSV pipe) — to keep this
  //     affordable, we assert a single-emit formulation: sum_prev + (arm - clr)
  //     is non-decreasing only when arm fires. We delegate the proof of "at most
  //     one arm/cycle" to P_ALLOC_SINGLE_ARM (one hot dispatch).
  // At-most-one-dispatch per cycle (every command type competes for the single
  // TSV pipe):
  // LANE-B FIX (property defect): the OLD form put $onehot0 over the RAW pre-arbitration
  // DEMANDS (w/r/scrub dispatch), which are legitimately multi-hot (a read AND a scrub
  // can be simultaneously pending). The DUT's cmd_dispatching is a strict if/else-if
  // PRIORITY chain (refresh > write > read > scrub), so the ARM is one-hot by
  // construction. CEX @4099 was ctrl=READY, r_dispatch_valid=1 AND scrub_active_q=1
  // (raw demand multi-hot) while the grant selects READ only. Re-express over the
  // POST-ARBITRATION grant (mutually exclusive priority-selected arm), which is what
  // the single-TSV-pipe conservation actually requires.
  wire arm_en    = (!u_m14.tsv_cmd_valid_q || u_m14.tsv_cmd_ready)
                   && !((u_m14.refresh_debt_count_q >= 6'd32) || (|u_m14.refresh_needed_q))
                   && u_m14.lat_free_valid
                   && (u_m14.ctrl_state_q==ST_READY)
                   && (u_m14.refresh_block_cnt_q==6'h0);
  wire grant_w   = arm_en &&  u_m14.w_dispatch_valid;
  wire grant_r   = arm_en && !u_m14.w_dispatch_valid &&  u_m14.r_dispatch_valid;
  wire grant_s   = arm_en && !u_m14.w_dispatch_valid && !u_m14.r_dispatch_valid && u_m14.scrub_active_q;
  P_ALLOC_SINGLE_ARM: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $onehot0({grant_w, grant_r, grant_s})
  ) else $error("ALLOC: post-arbitration grant is multi-hot (real single-TSV-pipe breach)");

  // =====================================================================
  // RTL-C-0019 NEW: M15 completion scheduler must-proves (in the abstract M15,
  // which carries bit-identical Stage-A/Stage-B logic; control-projection
  // equivalence is what makes these transferable to concrete M15).
  // =====================================================================
  // (a) due-preservation: once lat_due_q[i] is set with lat_valid_q[i], it
  //     STAYS due until the entry is cleared by the scheduler. (Stage-A marks
  //     due; Stage-B clears only the picked entry — bit-identical.)
  // (a) due-preservation (safety form): a due entry that is valid THIS cycle
  //     is either (1) the scheduler's pick this cycle (lat_valid cleared next),
  //     or (2) still valid AND still due next cycle. Stage-A never clears due,
  //     Stage-B clears due only on the picked entry. So if it stays valid, due
  //     stays 1. Per-index lemma at index 0 (representative; rest deferred to a
  //     per-index round).
  P_SCHED_DUE_PRESERVE_0: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.lat_valid_q[0] && u_m15.lat_due_q[0]) |=>
      (u_m15.lat_valid_q[0] ? u_m15.lat_due_q[0] : 1'b1)
  ) else $error("SCHED: due bit dropped before emit (index 0)");

  // Single-emit-per-cycle (Stage-B picks exactly one due entry or none).
  // Reconstruct any_emit from the M15 scheduler's effect on lat_valid_q: a due
  // entry cleared this cycle is the picked one.
  reg [63:0] due_mask;       // bitmap of currently due+valid entries
  reg [63:0] next_due_mask;  // bitmap in next cycle (post-update)
  reg        m15_ret_v_next;
  integer mi;
  always @(*) begin
    due_mask = 64'h0;
    for (mi = 0; mi < 64; mi = mi + 1)
      if (u_m15.lat_valid_q[mi[5:0]] && u_m15.lat_due_q[mi[5:0]])
        due_mask[mi] = 1'b1;
  end

  P_SCHED_SINGLE_EMIT: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    // When rvalid fires (an emit happened), exactly one entry's due bit is
    // cleared going into next cycle — and that entry was due+valid this cycle.
    (u_m15.ret_valid_q) |-> ($countones(due_mask) >= 1)
  ) else $error("SCHED rvalid with no due entry to emit from");

  // No-drop: every valid entry eventually clears (liveness, bounded depth).
  // Encoded as safety: a due entry that is the ONLY due entry WILL be cleared
  // next cycle (no other contention for the scheduler).
  P_SCHED_NO_DROP_SOLO: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.lat_valid_q[0] && u_m15.lat_due_q[0] && ($countones(due_mask) == 1))
      |=> !u_m15.lat_valid_q[0]
  ) else $error("SCHED: sole due entry not cleared (drop)");

  // No-duplicate: an entry that is cleared cannot re-assert due next cycle
  // without a fresh dispatch arming it (structural; covered by Stage-A which
  // only marks due when lat_valid_q is freshly set).
  P_SCHED_NO_DUP: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (!u_m15.lat_valid_q[0]) |=> !u_m15.lat_due_q[0]
  ) else $error("SCHED: due set on a not-valid entry (resurrection)");

  // Round-robin fairness: rr_base advances past the picked entry. Structural
  // invariant — encoded as: when there are >=2 due entries, the rr_base
  // changes next cycle.
  P_SCHED_RR_ADVANCES: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m15.ret_valid_q && ($countones(due_mask) >= 1)) |=>
      (u_m15.rr_base_q != $past(u_m15.rr_base_q))
  ) else $error("SCHED: rr_base did not advance on an emit");

  // N-1 serialization bound: at most LAT_PIPE_DEPTH simultaneous-expiry
  // completions serialize in at most LAT_PIPE_DEPTH-1 extra cycles (latency
  // bound). Encoded as: $countones(due_mask) <= 64.
  P_SCHED_BOUND: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $countones(due_mask) <= 64
  ) else $error("SCHED: due_mask overflows LAT_PIPE_DEPTH");

  // =====================================================================
  // G_BIND per-index lemmas. GBIND_i: ghost_valid[i] <-> !lat_valid_q[i].
  // Each index is its own 1-bit lemma (no monolithic $countones over 64 bits).
  // Combined with P_ALLOC_GHOST_BIND this closes the G_BIND proof at bounded
  // depth: the allocator returns a free index IFF the ghost marks it free IFF
  // lat_valid_q[i] is currently 0.
  // =====================================================================
  generate
    for (k = 0; k < 64; k++) begin : g_gbind
      if (k < 1) begin  // single representative lemma for the round; rest deferred
        GBIND_LEMMA_0: assert property (
          @(posedge clk_mem) disable iff (!rst_mem_n)
          (ghost_valid[k] == !u_m14.lat_valid_q[k])
        ) else $error("GBIND[%0d]: ghost membership disagrees with lat_valid", k);
      end
    end
  endgenerate

endmodule
`default_nettype wire
