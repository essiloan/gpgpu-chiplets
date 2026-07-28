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

module wp_wc_ghost_top;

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



  // ============ GHOST-COUNTER conservation (LANE R1, no dual-$countones) ============
  // g_out = # writes accepted but not yet enqueued into b_fifo (pre-dispatch + active-lat).
  // Events (exact RTL): A = aw-accept ; E = w_enq_accepted ; F = B-handshake pop.
  wire A_acc = axi_awvalid && axi_awready;
  wire F_pop = axi_bready && (u_m14.b_fifo_cnt_q > 4'd0);
  wire E_enq = u_m14.w_due_valid && ((u_m14.b_fifo_cnt_q < 4'd8) || F_pop);

  logic [4:0] g_out;   // 0..8 needs 4 bits; 5 for headroom
  always_ff @(posedge clk_mem or negedge rst_mem_n) begin
    if (!rst_mem_n) g_out <= 5'd0;
    else            g_out <= g_out + (A_acc ? 5'd1 : 5'd0) - (E_enq ? 5'd1 : 5'd0);
  end

  // AUX_ARITH: proven-on-paper exact conservation, no countones -> should be 1-step inductive.
  AUX_ARITH: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (g_out + u_m14.b_fifo_cnt_q) == u_m14.wr_pending_count_q);

  // P4 via AUX_ARITH + g_out>=0 (5-bit unsigned can't be <0; the real content is g_out<=8
  // and no underflow -> assert g_out never wraps high, i.e. stays <=8).
  G_OUT_LE8: assert property (@(posedge clk_mem) disable iff (!rst_mem_n) g_out <= 5'd8);
  P4_CREDIT_CONSERVATION: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m14.b_fifo_cnt_q <= u_m14.wr_pending_count_q) && (u_m14.wr_pending_count_q <= 4'd8));

  // BINDING (the single remaining 64-bit countones): g_out == #(active write lat) + #(pre).
  // If this proves, A_NO_MW4 follows (w_due => active>=1 => g_out>=1 => wr_pending>b_fifo).
  localparam int NS=24, NL=64;
  logic [NS-1:0] pre_wr_vec; logic [NL-1:0] wr_lat_vec; integer gi;
  always_comb begin
    pre_wr_vec='0;
    for (gi=0; gi<NS; gi++) pre_wr_vec[gi]=u_m14.txn_valid_q[gi]&&u_m14.txn_write_q[gi]&&!u_m14.txn_disp_q[gi];
    wr_lat_vec='0;
    for (gi=0; gi<NL; gi++) wr_lat_vec[gi]=u_m14.lat_valid_q[gi]&&!u_m14.lat_rd_q[gi];
  end
  wire [7:0] n_pre=$countones(pre_wr_vec), n_wr_lat=$countones(wr_lat_vec);
  G_BIND: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
    g_out == (n_pre + n_wr_lat));

  // A_NO_MW4 (target): closes from AUX_ARITH + G_BIND + L1.
  A_NO_MW4_DUEFULL: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
    !( u_m14.w_due_valid && (u_m14.b_fifo_cnt_q == 4'd8) ));

endmodule
`default_nettype wire
