// wp_wcequiv_fpv_top.sv -- C0019 vs C0020 sequential-equivalence miter for the W/B/R
// FIFO update logic (gate 3, RTL-C-0020).
//
// Method: instantiate two M14 dram_stack_controller variants (C0019, C0020) with the
// SAME inputs (clk, rst, all AXI4 slave inputs, tsv_cmd_ready, temp_*, the abstract
// M15 free-symbolic read payload). Prove that the FIFO state arrays + counters +
// observable AXI response-channel outputs match at every cycle post-reset:
//
//   W: w_fifo_slot_q[0..7], w_fifo_cnt_q
//   B: b_fifo_slot_q[0..7], b_fifo_id_q[0..7], b_fifo_resp_q[0..7], b_fifo_cnt_q
//   R: r_fifo_slot_q[0..23], r_fifo_id_q[0..23], r_fifo_data_q[0..23],
//      r_fifo_resp_q[0..23], r_fifo_cnt_q
//   Observable AXI responses: axi_bvalid/bid/bresp, axi_rvalid/rid/rdata/rresp/rlast,
//     axi_awready, axi_wready, axi_arready.
//   TSV command channel: tsv_cmd_valid, tsv_cmd_op/layer/group/row/column/bank_en/tag/
//     epoch, tsv_wdata/wmask/wcheck (these are produced from the same dispatch FSM,
//     which is unaffected by the FIFO shift-loop restructure).
//
// Both instances share the SAME M15 abstraction (b6e64603, unchanged) — the m15 is a
// single instance whose tsv_*-driven responses feed both M14s (M15 does not depend on
// M14 state, so the loop closes correctly).
//
// The equivalence holds IFF the C0020 phase-A/B split is semantically identical to the
// C0019 single-loop form across empty/one/full/simultaneous-enq-deq/backpressure/
// head-stability stimulus. A counterexample is a distinguishing trace where the two
// FIFO state arrays diverge post-reset.
`default_nettype wire
`timescale 1ns/1ps

module wp_wcequiv_fpv_top;

  reg clk_mem;
  reg rst_mem_n;

  reg         axi_awvalid; reg [63:0] axi_awaddr; reg [7:0] axi_awid;
  reg [3:0]   axi_awlen;   reg [2:0]  axi_awsize; reg [1:0] axi_awburst;
  reg [3:0]   axi_awcache; reg [2:0]  axi_awprot;
  reg         axi_wvalid;  reg [1023:0] axi_wdata; reg [127:0] axi_wstrb;
  reg         axi_wlast;
  reg         axi_bready;
  reg         axi_arvalid; reg [63:0] axi_araddr; reg [7:0] axi_arid;
  reg [3:0]   axi_arlen;   reg [2:0]  axi_arsize; reg [1:0] axi_arburst;
  reg [3:0]   axi_arcache; reg [2:0]  axi_arprot;
  reg         axi_rready;

  reg  [1023:0] abs_rdata_free;
  reg  [71:0]   abs_rcheck_free;
  reg           tsv_cmd_ready_in;
  reg           temp_warn_m15_in;
  reg           temp_crit_m15_in;

  // C0019 instance outputs
  wire        axi_awready_a; wire        axi_wready_a;
  wire        axi_bvalid_a;  wire [7:0]  axi_bid_a;  wire [1:0] axi_bresp_a;
  wire        axi_arready_a; wire        axi_rvalid_a;
  wire [7:0]  axi_rid_a;     wire [1023:0] axi_rdata_a; wire [1:0] axi_rresp_a;
  wire        axi_rlast_a;
  wire        tsv_cmd_valid_a; wire [3:0] tsv_cmd_op_a; wire [1:0] tsv_cmd_layer_a;
  wire        tsv_cmd_group_a; wire [9:0] tsv_cmd_row_a; wire [9:0] tsv_cmd_column_a;
  wire [7:0]  tsv_cmd_bank_en_a; wire [7:0] tsv_cmd_tag_a; wire [3:0] tsv_cmd_epoch_a;
  wire [1023:0] tsv_wdata_a; wire [127:0] tsv_wmask_a; wire [71:0] tsv_wcheck_a;

  // C0020 instance outputs
  wire        axi_awready_b; wire        axi_wready_b;
  wire        axi_bvalid_b;  wire [7:0]  axi_bid_b;  wire [1:0] axi_bresp_b;
  wire        axi_arready_b; wire        axi_rvalid_b;
  wire [7:0]  axi_rid_b;     wire [1023:0] axi_rdata_b; wire [1:0] axi_rresp_b;
  wire        axi_rlast_b;
  wire        tsv_cmd_valid_b; wire [3:0] tsv_cmd_op_b; wire [1:0] tsv_cmd_layer_b;
  wire        tsv_cmd_group_b; wire [9:0] tsv_cmd_row_b; wire [9:0] tsv_cmd_column_b;
  wire [7:0]  tsv_cmd_bank_en_b; wire [7:0] tsv_cmd_tag_b; wire [3:0] tsv_cmd_epoch_b;
  wire [1023:0] tsv_wdata_b; wire [127:0] tsv_wmask_b; wire [71:0] tsv_wcheck_b;

  // Shared M15 outputs (drives both M14s identically)
  wire [1023:0] tsv_rdata_m15;
  wire [71:0]   tsv_rcheck_m15;
  wire          tsv_rvalid_m15;
  wire [7:0]    tsv_rtag_m15;
  wire          tsv_status_valid_m15;
  wire [7:0]    tsv_status_m15;

  // C0019 instance (M14 variant A)
  dram_stack_controller_c0019 u_a (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready_a), .axi_awaddr(axi_awaddr),
    .axi_awid(axi_awid), .axi_awlen(axi_awlen), .axi_awsize(axi_awsize),
    .axi_awburst(axi_awburst), .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready_a), .axi_wdata(axi_wdata),
    .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_bvalid(axi_bvalid_a), .axi_bready(axi_bready), .axi_bid(axi_bid_a), .axi_bresp(axi_bresp_a),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready_a), .axi_araddr(axi_araddr),
    .axi_arid(axi_arid), .axi_arlen(axi_arlen), .axi_arsize(axi_arsize),
    .axi_arburst(axi_arburst), .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_rvalid(axi_rvalid_a), .axi_rready(axi_rready), .axi_rid(axi_rid_a),
    .axi_rdata(axi_rdata_a), .axi_rresp(axi_rresp_a), .axi_rlast(axi_rlast_a),
    .tsv_cmd_valid(tsv_cmd_valid_a), .tsv_cmd_ready(tsv_cmd_ready_in), .tsv_cmd_op(tsv_cmd_op_a),
    .tsv_cmd_layer(tsv_cmd_layer_a), .tsv_cmd_group(tsv_cmd_group_a), .tsv_cmd_row(tsv_cmd_row_a),
    .tsv_cmd_column(tsv_cmd_column_a), .tsv_cmd_bank_en(tsv_cmd_bank_en_a), .tsv_cmd_tag(tsv_cmd_tag_a),
    .tsv_cmd_epoch(tsv_cmd_epoch_a), .tsv_wdata(tsv_wdata_a), .tsv_wmask(tsv_wmask_a),
    .tsv_wcheck(tsv_wcheck_a), .tsv_rdata(tsv_rdata_m15), .tsv_rcheck(tsv_rcheck_m15),
    .tsv_rvalid(tsv_rvalid_m15), .tsv_rtag(tsv_rtag_m15), .tsv_status_valid(tsv_status_valid_m15),
    .tsv_status(tsv_status_m15), .temp_warn(temp_warn_m15_in), .temp_crit(temp_crit_m15_in),
    .init_done(), .fault_irq(), .first_fault_snapshot()
  );

  // C0020 instance (M14 variant B)
  dram_stack_controller_c0020 u_b (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready_b), .axi_awaddr(axi_awaddr),
    .axi_awid(axi_awid), .axi_awlen(axi_awlen), .axi_awsize(axi_awsize),
    .axi_awburst(axi_awburst), .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready_b), .axi_wdata(axi_wdata),
    .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_bvalid(axi_bvalid_b), .axi_bready(axi_bready), .axi_bid(axi_bid_b), .axi_bresp(axi_bresp_b),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready_b), .axi_araddr(axi_araddr),
    .axi_arid(axi_arid), .axi_arlen(axi_arlen), .axi_arsize(axi_arsize),
    .axi_arburst(axi_arburst), .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_rvalid(axi_rvalid_b), .axi_rready(axi_rready), .axi_rid(axi_rid_b),
    .axi_rdata(axi_rdata_b), .axi_rresp(axi_rresp_b), .axi_rlast(axi_rlast_b),
    .tsv_cmd_valid(tsv_cmd_valid_b), .tsv_cmd_ready(tsv_cmd_ready_in), .tsv_cmd_op(tsv_cmd_op_b),
    .tsv_cmd_layer(tsv_cmd_layer_b), .tsv_cmd_group(tsv_cmd_group_b), .tsv_cmd_row(tsv_cmd_row_b),
    .tsv_cmd_column(tsv_cmd_column_b), .tsv_cmd_bank_en(tsv_cmd_bank_en_b), .tsv_cmd_tag(tsv_cmd_tag_b),
    .tsv_cmd_epoch(tsv_cmd_epoch_b), .tsv_wdata(tsv_wdata_b), .tsv_wmask(tsv_wmask_b),
    .tsv_wcheck(tsv_wcheck_b), .tsv_rdata(tsv_rdata_m15), .tsv_rcheck(tsv_rcheck_m15),
    .tsv_rvalid(tsv_rvalid_m15), .tsv_rtag(tsv_rtag_m15), .tsv_status_valid(tsv_status_valid_m15),
    .tsv_status(tsv_status_m15), .temp_warn(temp_warn_m15_in), .temp_crit(temp_crit_m15_in),
    .init_done(), .fault_irq(), .first_fault_snapshot()
  );

  // Single shared M15 abstraction — drives both M14s' tsv_rdata/rcheck/rvalid/rtag.
  // We must wire its command-side INPUT from one of the M14s to avoid contention;
  // since the equivalence class we care about is "both M14s produce identical TSV
  // commands", we drive the M15 from M14-A. Any TSV response from M15 is then shared
  // back into both M14s. M14-B's tsv_cmd_* outputs are witnessed in the miter but
  // not consumed by M15 (they should equal A's by the property).
  dram_stack_blackbox_abs u_m15 (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .cmd_valid(tsv_cmd_valid_a), .cmd_ready(tsv_cmd_ready_in), .cmd_op(tsv_cmd_op_a),
    .cmd_layer(tsv_cmd_layer_a), .cmd_group(tsv_cmd_group_a), .cmd_row(tsv_cmd_row_a),
    .cmd_column(tsv_cmd_column_a), .cmd_bank_en(tsv_cmd_bank_en_a), .cmd_tag(tsv_cmd_tag_a),
    .cmd_epoch(tsv_cmd_epoch_a), .wdata(tsv_wdata_a), .wmask(tsv_wmask_a), .wcheck(tsv_wcheck_a),
    .rdata(tsv_rdata_m15), .rcheck(tsv_rcheck_m15), .rvalid(tsv_rvalid_m15), .rtag(tsv_rtag_m15),
    .status_valid(tsv_status_valid_m15), .status(tsv_status_m15),
    .temp_warn(temp_warn_m15_in), .temp_crit(temp_crit_m15_in),
    .abs_rdata_free(abs_rdata_free), .abs_rcheck_free(abs_rcheck_free)
  );

  // =====================================================================
  // C0019 vs C0020 EQUIVALENCE LEMMAS — the FIFO state arrays + counters +
  // observable response-channel outputs must match at every cycle post-reset.
  // =====================================================================
  // W-FIFO state
  genvar k;
  generate
    for (k = 0; k < 8; k++) begin : g_w_eq
      EQ_W_SLOT: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.w_fifo_slot_q[k] == u_b.w_fifo_slot_q[k]
      ) else $error("EQ_W_SLOT[%0d] diverged", k);
    end
  endgenerate
  EQ_W_CNT: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_a.w_fifo_cnt_q == u_b.w_fifo_cnt_q
  ) else $error("EQ_W_CNT diverged");

  // B-FIFO state (B_FIFO_DEPTH=8 default; M5 variant depth=1 — k<8 covers both)
  generate
    for (k = 0; k < 8; k++) begin : g_b_eq
      EQ_B_SLOT: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.b_fifo_slot_q[k] == u_b.b_fifo_slot_q[k]
      ) else $error("EQ_B_SLOT[%0d] diverged", k);
      EQ_B_ID: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.b_fifo_id_q[k] == u_b.b_fifo_id_q[k]
      ) else $error("EQ_B_ID[%0d] diverged", k);
      EQ_B_RESP: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.b_fifo_resp_q[k] == u_b.b_fifo_resp_q[k]
      ) else $error("EQ_B_RESP[%0d] diverged", k);
    end
  endgenerate
  EQ_B_CNT: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_a.b_fifo_cnt_q == u_b.b_fifo_cnt_q
  ) else $error("EQ_B_CNT diverged");

  // R-FIFO state (R_FIFO_DEPTH=AXI_TXN_SLOTS=24)
  generate
    for (k = 0; k < 24; k++) begin : g_r_eq
      EQ_R_SLOT: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.r_fifo_slot_q[k] == u_b.r_fifo_slot_q[k]
      ) else $error("EQ_R_SLOT[%0d] diverged", k);
      EQ_R_ID: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.r_fifo_id_q[k] == u_b.r_fifo_id_q[k]
      ) else $error("EQ_R_ID[%0d] diverged", k);
      EQ_R_DATA: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.r_fifo_data_q[k] == u_b.r_fifo_data_q[k]
      ) else $error("EQ_R_DATA[%0d] diverged", k);
      EQ_R_RESP: assert property (
        @(posedge clk_mem) disable iff (!rst_mem_n)
        u_a.r_fifo_resp_q[k] == u_b.r_fifo_resp_q[k]
      ) else $error("EQ_R_RESP[%0d] diverged", k);
    end
  endgenerate
  EQ_R_CNT: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    u_a.r_fifo_cnt_q == u_b.r_fifo_cnt_q
  ) else $error("EQ_R_CNT diverged");

  // Observable AXI response-channel outputs (these are what the host sees).
  EQ_BVALID:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_bvalid_a  == axi_bvalid_b);
  EQ_BID:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_bid_a     == axi_bid_b);
  EQ_BRESP:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_bresp_a   == axi_bresp_b);
  EQ_RVALID:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_rvalid_a  == axi_rvalid_b);
  EQ_RID:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_rid_a     == axi_rid_b);
  EQ_RDATA:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_rdata_a   == axi_rdata_b);
  EQ_RRESP:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_rresp_a   == axi_rresp_b);
  EQ_RLAST:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_rlast_a   == axi_rlast_b);
  EQ_AWREADY: assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_awready_a == axi_awready_b);
  EQ_WREADY:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_wready_a  == axi_wready_b);
  EQ_ARREADY: assert property (@(posedge clk_mem) disable iff (!rst_mem_n) axi_arready_a == axi_arready_b);

  // TSV command channel equivalence (these witness that the dispatch FSM is also
  // unaffected — they will hold trivially because the FIFO restructure is local to
  // the b_fifo_upd / r_fifo_upd / w_fifo_upd blocks).
  EQ_TSV_VALID:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_valid_a   == tsv_cmd_valid_b);
  EQ_TSV_OP:      assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_op_a      == tsv_cmd_op_b);
  EQ_TSV_LAYER:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_layer_a   == tsv_cmd_layer_b);
  EQ_TSV_GROUP:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_group_a   == tsv_cmd_group_b);
  EQ_TSV_ROW:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_row_a     == tsv_cmd_row_b);
  EQ_TSV_COLUMN:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_column_a  == tsv_cmd_column_b);
  EQ_TSV_BANK_EN: assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_bank_en_a == tsv_cmd_bank_en_b);
  EQ_TSV_TAG:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_tag_a     == tsv_cmd_tag_b);
  EQ_TSV_EPOCH:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_cmd_epoch_a   == tsv_cmd_epoch_b);
  EQ_TSV_WDATA:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_wdata_a       == tsv_wdata_b);
  EQ_TSV_WMASK:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_wmask_a       == tsv_wmask_b);
  EQ_TSV_WCHECK:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) tsv_wcheck_a      == tsv_wcheck_b);

  // Coverage of the distinguishing cases (empty/one/full/simultaneous push+pop/
  // backpressure) — these are the stimulus the miter explores; we cover them to
  // confirm non-vacuity of the equivalence lemmas.
  COV_W_SIMUL_PUSH_POP: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (axi_awvalid && axi_awready_b) && (axi_wvalid && axi_wready_b) && axi_wlast);
  COV_B_SIMUL_PUSH_POP: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    u_b.w_due_valid && axi_bready && (u_b.b_fifo_cnt_q > '0));
  COV_R_SIMUL_PUSH_POP: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    tsv_rvalid_m15 && axi_rready && (u_b.r_fifo_cnt_q > '0));
  COV_B_FULL: cover property (@(posedge clk_mem) disable iff (!rst_mem_n) (u_b.b_fifo_cnt_q == 4'd8));
  COV_R_FULL: cover property (@(posedge clk_mem) disable iff (!rst_mem_n) (u_b.r_fifo_cnt_q == 5'd24));
  COV_W_FULL: cover property (@(posedge clk_mem) disable iff (!rst_mem_n) (u_b.w_fifo_cnt_q == 3'd8));

endmodule
`default_nettype wire
