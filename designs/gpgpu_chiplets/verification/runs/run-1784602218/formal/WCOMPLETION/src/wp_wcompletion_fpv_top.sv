// wp_dram_fpv_abs_top.sv -- FPV harness top for P-DRAM on the CONTROL-EQUIVALENT
// STORAGE-DATA ABSTRACTION (run-1784211569 abstraction round).
//
// Identical to ../wp_dram_fpv_top.sv EXCEPT M15 is the verification-owned abstract model
// dram_stack_blackbox_abs (storage data content removed; read payload = free symbolic
// inputs abs_rdata_free / abs_rcheck_free). M14 is the sealed normalized controller,
// byte-identical. Both must-prove properties + covers are carried unchanged.
//
// Soundness of proving here instead of on concrete: the storage-data cut is a conservative
// over-approximation (COI report ../coi/coi_report.md; miter ../miter/ proves control
// projection equivalence). abs_rdata_free/abs_rcheck_free are UNCONSTRAINED primary inputs
// => M14's ecc_ue_q / ue_count_global_q may take any reachable value (no restriction).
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

  // ---- ABSTRACTION CUTPOINT: free symbolic read payload ----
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

  // ABSTRACT M15 (storage-data-content cut; control preserved bit-identical)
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

  // FSM encoding constants (must match RTL-C-0009)
  localparam ST_RESET=3'b000, ST_INIT=3'b001, ST_READY=3'b010, ST_DEGRADED=3'b011, ST_FAILED=3'b100;
  localparam BS_RESET=3'b000, BS_INIT=3'b001, BS_READY=3'b010, BS_QUIESCED=3'b011, BS_DEGRADED=3'b100, BS_FAILED=3'b101;
  localparam [5:0] REFRESH_DEBT_THRESH = 6'd32;
  localparam [7:0] UE_CASCADE_THRESH   = 8'h10;


  // =========================================================================
  // RTL-C-0018 WRITE SELF-COMPLETION formal properties (WCOMPLETION partition).
  // Target: M14 dram_stack_controller write B-response now sourced from the
  // per-write commit counter (w_due_valid), NOT tsv_rvalid (real M15 never
  // acks OP_WRITE). All refer to u_m14 internal signals hierarchically.
  //   w_due_valid / w_due_idx : due-write priority encoder (w_complete_c)
  //   lat_cnt_q/lat_valid_q/lat_rd_q/lat_slot_q[0:63] : commit-latency table
  //   b_fifo_cnt_q (0..8), wr_pending_count_q (0..8)
  // B_FIFO_DEPTH=8, WRITE_COMMIT_LAT=20.
  // =========================================================================

  // Reconstructed B-FIFO enqueue-accept enable (mirrors lat_lifecycle w_enq_accepted).
  wire w_enq_ok = (u_m14.b_fifo_cnt_q < 4'd8) ||
                  (axi_bready && (u_m14.b_fifo_cnt_q > 4'd0));

  // ---- PROP1 write-completion-source -------------------------------------
  // A B write-enqueue event (b_write == w_due_valid) occurs ONLY when a write
  // lat entry's counter has expired: exists a valid, non-read entry at w_due_idx
  // with lat_cnt==0. (b_write is never sourced from tsv_rvalid.)
  P1_WRITE_COMPLETION_SOURCE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.w_due_valid |->
      ( u_m14.lat_valid_q[u_m14.w_due_idx]
        && !u_m14.lat_rd_q[u_m14.w_due_idx]
        && (u_m14.lat_cnt_q[u_m14.w_due_idx] == 8'h0) )
  ) else $error("P1 b_write not from an expired write lat entry");

  // ---- PROP3 commit-boundary (safety half) -------------------------------
  // No write B enqueue before its counter reaches 0.
  P3_COMMIT_BOUNDARY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_m14.w_due_valid |-> (u_m14.lat_cnt_q[u_m14.w_due_idx] == 8'h0)
  ) else $error("P3 due write enqueued with lat_cnt>0 (boundary violated)");

  // ---- PROP3 enabled-progress (liveness content, safety-encoded) ---------
  // A due write that is enqueue-eligible (room in B-FIFO) IS enqueued: its lat
  // entry is cleared the next cycle (no starvation once room exists).
  P3_ENABLED_PROGRESS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.w_due_valid && w_enq_ok) |=>
      !u_m14.lat_valid_q[$past(u_m14.w_due_idx)]
  ) else $error("P3 due+eligible write not enqueued/cleared next cycle");

  // ---- PROP4 credit conservation -----------------------------------------
  P4_CREDIT_CONSERVATION: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.b_fifo_cnt_q <= u_m14.wr_pending_count_q) &&
    (u_m14.wr_pending_count_q <= 4'd8)
  ) else $error("P4 credit invariant b_fifo<=wr_pending<=8 broken");

  // ---- COVER-MW2 decision: foreign tsv_rvalid vs a live PENDING write ------
  // Reachable state where tsv_rvalid arrives with tsv_rtag[5:0] indexing a
  // currently-pending (valid && !rd && cnt>0) WRITE entry. Paired safety assert
  // decides reachability non-vacuously.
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

  // ---- COVER-MW4 decision: due write while B-FIFO full ---------------------
  A_NO_MW4_DUEFULL: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    !( u_m14.w_due_valid && (u_m14.b_fifo_cnt_q == 4'd8) )
  ) else $error("MW4 window REACHABLE: due write with B-FIFO full");
  COVER_MW4_DUEFULL: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    ( u_m14.w_due_valid && (u_m14.b_fifo_cnt_q == 4'd8) )
  );

  // =========================================================================
  // Per-index (k=0..63) write-entry properties. LAT_FIFO_DEPTH=64.
  // =========================================================================
  genvar k;
  generate
    for (k = 0; k < 64; k++) begin : g_wprop
      wire disp_k = tsv_cmd_valid && tsv_cmd_ready && (tsv_cmd_tag[5:0] == k[5:0]);
      wire due_acc_k = u_m14.w_due_valid && (u_m14.w_due_idx == k[$clog2(64)-1:0]) && w_enq_ok;

      // PROP2 tsv_rvalid-cannot-complete-write
      P2_TSVRVALID_NO_WRITE_CLEAR: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && !due_acc_k)
          |=> u_m14.lat_valid_q[k]
      ) else $error("P2 write lat entry cleared without accepted due-enqueue (k=%0d)", k);

      // PROP5 no-due-lost
      P5_NO_DUE_LOST: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k]==8'h0) && !due_acc_k)
          |=> u_m14.lat_valid_q[k]
      ) else $error("P5 due write cleared without B enqueue (k=%0d)", k);

      // PROP6 exactly-one / no double
      P6_NO_DOUBLE_ENQUEUE: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        due_acc_k |=>
          !(u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k]==8'h0))
      ) else $error("P6 write entry re-enqueued after clear (k=%0d)", k);

      // PROP7a counter monotonic decrement
      P7_DECR: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        (u_m14.lat_valid_q[k] && !u_m14.lat_rd_q[k] && (u_m14.lat_cnt_q[k] > 8'h0) && !disp_k)
          |=> (u_m14.lat_cnt_q[k] == $past(u_m14.lat_cnt_q[k]) - 8'h1)
      ) else $error("P7 active write cnt did not decrement by 1 (k=%0d)", k);

      // PROP7b saturate at 0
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

endmodule
`default_nettype wire
