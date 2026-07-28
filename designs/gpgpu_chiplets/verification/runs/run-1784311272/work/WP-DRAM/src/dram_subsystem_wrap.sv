// dram_subsystem_wrap.sv
// WP-DRAM verification wrapper — connects M14 dram_stack_controller to
// M15 dram_stack_blackbox and exposes internal observation probes.
//
// Updated for RTL-C-0012 — adds RTL-C-0012 probe outputs:
//   wr_pending_count_out   : exposes wr_pending_count_q for OBL-8W-a/b
//   txn_valid_any_out      : OR-reduction of txn_valid_q[] for OBL-D001a
//   txn_id_slot0_out       : txn_id_q[0] for slot-capture check OBL-D001a
//   txn_len_slot0_out      : txn_len_q[0] for slot-capture check OBL-D001b
//   txn_valid_slot0_out    : txn_valid_q[0] for slot-retire check OBL-D001d
//
// verif_candidate_id : RTL-C-0012
// rtl_candidate_id   : RTL-C-0012
// run_tag            : run-1784311272
// package_id         : WP-DRAM

`default_nettype none

module dram_subsystem_wrap (
    input  logic        clk_mem,
    input  logic        rst_mem_n,

    input  logic        axi_awvalid,
    output logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic [7:0]  axi_awid,
    input  logic [3:0]  axi_awlen,
    input  logic [2:0]  axi_awsize,
    input  logic [1:0]  axi_awburst,
    input  logic [3:0]  axi_awcache,
    input  logic [2:0]  axi_awprot,

    input  logic          axi_wvalid,
    output logic          axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,

    output logic       axi_bvalid,
    input  logic       axi_bready,
    output logic [7:0] axi_bid,
    output logic [1:0] axi_bresp,

    input  logic        axi_arvalid,
    output logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic [7:0]  axi_arid,
    input  logic [3:0]  axi_arlen,
    input  logic [2:0]  axi_arsize,
    input  logic [1:0]  axi_arburst,
    input  logic [3:0]  axi_arcache,
    input  logic [2:0]  axi_arprot,

    output logic          axi_rvalid,
    input  logic          axi_rready,
    output logic [7:0]   axi_rid,
    output logic [1023:0] axi_rdata,
    output logic [1:0]   axi_rresp,
    output logic          axi_rlast,

    output logic          init_done,
    output logic          fault_irq,
    output logic [127:0]  first_fault_snapshot,

    input  logic        starve_refresh,

    // ---- Original observation probes ----
    output logic [7:0]  bb_status,
    output logic [2:0]  ctrl_state_out,
    output logic [2:0]  bb_state_out,
    output logic [5:0]  refresh_debt_out,
    output logic [5:0]  bb_overdue_out,
    output logic [11:0] scrub_timer_out,
    output logic [5:0]  bb_block_out,
    output logic        tsv_cmd_valid,
    output logic [3:0]  tsv_cmd_op,

    // ---- RTL-C-0012 new probes ----
    // wr_pending_count_q (4-bit): gating signal for 8W backpressure (OBL-8W-a/b)
    output logic [3:0]  wr_pending_count_out,
    // txn_valid_q reduction: any slot occupied (OBL-D001a: verifies capture fires)
    output logic        txn_valid_any_out,
    // Slot 0 capture probes (OBL-D001a/b): id/len of slot 0 on first allocation
    output logic [7:0]  txn_id_slot0_out,
    output logic [3:0]  txn_len_slot0_out,
    output logic        txn_valid_slot0_out
);

    logic        tsv_cmd_valid_w;
    logic        tsv_cmd_ready_w;
    logic [3:0]  tsv_cmd_op_w;
    logic [1:0]  tsv_cmd_layer_w;
    logic        tsv_cmd_group_w;
    logic [9:0]  tsv_cmd_row_w;
    logic [9:0]  tsv_cmd_column_w;
    logic [7:0]  tsv_cmd_bank_en_w;
    logic [7:0]  tsv_cmd_tag_w;
    logic [3:0]  tsv_cmd_epoch_w;
    logic [1023:0] tsv_wdata_w;
    logic [127:0]  tsv_wmask_w;
    logic [71:0]   tsv_wcheck_w;

    logic [1023:0] tsv_rdata_w;
    logic [71:0]   tsv_rcheck_w;
    logic          tsv_rvalid_w;
    logic [7:0]    tsv_rtag_w;
    logic          tsv_status_valid_w;
    logic [7:0]    tsv_status_w;

    logic          temp_warn_w;
    logic          temp_crit_w;

    assign tsv_cmd_ready_w = starve_refresh ? 1'b0 : tsv_cmd_ready_internal;
    logic tsv_cmd_ready_internal;

    dram_stack_controller #(
        .STACK_COUNT          (1),
        .DATA_DIE_COUNT       (4),
        .BANKS_PER_DIE        (16),
        .TOTAL_BANKS          (64),
        .ROWS_PER_BANK        (1024),
        .COLUMNS_PER_ROW      (1024),
        .USER_PAYLOAD_BITS    (1024),
        .ECC_CHECK_BITS       (72),
        .AXI_TXN_SLOTS        (24),
        .DPA_WIDTH_BITS       (30),
        .READ_ROW_HIT_LAT     (24),
        .READ_ROW_MISS_LAT    (48),
        .WRITE_COMMIT_LAT     (20),
        .DIR_TURNAROUND       (4),
        .REFRESH_DEADLINE_CYC (3900),
        .REFRESH_BLOCK_CYC    (32),
        .SCRUB_ISSUE_INTERVAL (4096),
        .REFRESH_DEBT_THRESH  (32),
        .QUEUE_AGE_THRESH     (200)
    ) u_ctrl (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        .axi_awvalid          (axi_awvalid),
        .axi_awready          (axi_awready),
        .axi_awaddr           (axi_awaddr),
        .axi_awid             (axi_awid),
        .axi_awlen            (axi_awlen),
        .axi_awsize           (axi_awsize),
        .axi_awburst          (axi_awburst),
        .axi_awcache          (axi_awcache),
        .axi_awprot           (axi_awprot),
        .axi_wvalid           (axi_wvalid),
        .axi_wready           (axi_wready),
        .axi_wdata            (axi_wdata),
        .axi_wstrb            (axi_wstrb),
        .axi_wlast            (axi_wlast),
        .axi_bvalid           (axi_bvalid),
        .axi_bready           (axi_bready),
        .axi_bid              (axi_bid),
        .axi_bresp            (axi_bresp),
        .axi_arvalid          (axi_arvalid),
        .axi_arready          (axi_arready),
        .axi_araddr           (axi_araddr),
        .axi_arid             (axi_arid),
        .axi_arlen            (axi_arlen),
        .axi_arsize           (axi_arsize),
        .axi_arburst          (axi_arburst),
        .axi_arcache          (axi_arcache),
        .axi_arprot           (axi_arprot),
        .axi_rvalid           (axi_rvalid),
        .axi_rready           (axi_rready),
        .axi_rid              (axi_rid),
        .axi_rdata            (axi_rdata),
        .axi_rresp            (axi_rresp),
        .axi_rlast            (axi_rlast),
        .tsv_cmd_valid        (tsv_cmd_valid_w),
        .tsv_cmd_ready        (tsv_cmd_ready_w),
        .tsv_cmd_op           (tsv_cmd_op_w),
        .tsv_cmd_layer        (tsv_cmd_layer_w),
        .tsv_cmd_group        (tsv_cmd_group_w),
        .tsv_cmd_row          (tsv_cmd_row_w),
        .tsv_cmd_column       (tsv_cmd_column_w),
        .tsv_cmd_bank_en      (tsv_cmd_bank_en_w),
        .tsv_cmd_tag          (tsv_cmd_tag_w),
        .tsv_cmd_epoch        (tsv_cmd_epoch_w),
        .tsv_wdata            (tsv_wdata_w),
        .tsv_wmask            (tsv_wmask_w),
        .tsv_wcheck           (tsv_wcheck_w),
        .tsv_rdata            (tsv_rdata_w),
        .tsv_rcheck           (tsv_rcheck_w),
        .tsv_rvalid           (tsv_rvalid_w),
        .tsv_rtag             (tsv_rtag_w),
        .tsv_status_valid     (tsv_status_valid_w),
        .tsv_status           (tsv_status_w),
        .temp_warn            (temp_warn_w),
        .temp_crit            (temp_crit_w),
        .init_done            (init_done),
        .fault_irq            (fault_irq),
        .first_fault_snapshot (first_fault_snapshot)
    );

    dram_stack_blackbox #(
        .DATA_DIE_COUNT       (4),
        .BANK_GROUPS_PER_DIE  (2),
        .BANKS_PER_GROUP      (8),
        .TOTAL_BANKS          (64),
        .ROWS_PER_BANK        (1024),
        .COLUMNS_PER_ROW      (1024),
        .USER_PAYLOAD_BITS    (1024),
        .BYTE_MASK_BITS       (128),
        .ECC_CHECK_BITS       (72),
        .READ_ROW_HIT_LAT     (24),
        .READ_ROW_MISS_LAT    (48),
        .WRITE_COMMIT_LAT     (20),
        .DIR_TURNAROUND_LAT   (4),
        .REFRESH_BLOCK_CYC    (32),
        .REFRESH_DEADLINE     (3900),
        .SPARSE_DEPTH         (256)
    ) u_bb (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        .cmd_valid            (tsv_cmd_valid_w),
        .cmd_ready            (tsv_cmd_ready_internal),
        .cmd_op               (tsv_cmd_op_w),
        .cmd_layer            (tsv_cmd_layer_w),
        .cmd_group            (tsv_cmd_group_w),
        .cmd_row              (tsv_cmd_row_w),
        .cmd_column           (tsv_cmd_column_w),
        .cmd_bank_en          (tsv_cmd_bank_en_w),
        .cmd_tag              (tsv_cmd_tag_w),
        .cmd_epoch            (tsv_cmd_epoch_w),
        .wdata                (tsv_wdata_w),
        .wmask                (tsv_wmask_w),
        .wcheck               (tsv_wcheck_w),
        .rdata                (tsv_rdata_w),
        .rcheck               (tsv_rcheck_w),
        .rvalid               (tsv_rvalid_w),
        .rtag                 (tsv_rtag_w),
        .status_valid         (tsv_status_valid_w),
        .status               (tsv_status_w),
        .temp_warn            (temp_warn_w),
        .temp_crit            (temp_crit_w)
    );

    // ---- Original probes ----
    assign bb_status        = u_bb.status_q;
    assign ctrl_state_out   = u_ctrl.ctrl_state_q;
    assign bb_state_out     = u_bb.bb_state_q;
    assign refresh_debt_out = u_ctrl.refresh_debt_count_q;
    assign bb_overdue_out   = u_bb.refresh_overdue_count_q;
    assign scrub_timer_out  = u_ctrl.scrub_timer_q;
    assign bb_block_out     = u_bb.refresh_block_q;
    assign tsv_cmd_valid    = tsv_cmd_valid_w;
    assign tsv_cmd_op       = tsv_cmd_op_w;

    // ---- RTL-C-0012 new probes ----
    assign wr_pending_count_out = u_ctrl.wr_pending_count_q;
    // All 24 slots (AXI_TXN_SLOTS=24) — priority encoder allocates slot 23 first
    assign txn_valid_any_out    = |{u_ctrl.txn_valid_q[0],  u_ctrl.txn_valid_q[1],
                                    u_ctrl.txn_valid_q[2],  u_ctrl.txn_valid_q[3],
                                    u_ctrl.txn_valid_q[4],  u_ctrl.txn_valid_q[5],
                                    u_ctrl.txn_valid_q[6],  u_ctrl.txn_valid_q[7],
                                    u_ctrl.txn_valid_q[8],  u_ctrl.txn_valid_q[9],
                                    u_ctrl.txn_valid_q[10], u_ctrl.txn_valid_q[11],
                                    u_ctrl.txn_valid_q[12], u_ctrl.txn_valid_q[13],
                                    u_ctrl.txn_valid_q[14], u_ctrl.txn_valid_q[15],
                                    u_ctrl.txn_valid_q[16], u_ctrl.txn_valid_q[17],
                                    u_ctrl.txn_valid_q[18], u_ctrl.txn_valid_q[19],
                                    u_ctrl.txn_valid_q[20], u_ctrl.txn_valid_q[21],
                                    u_ctrl.txn_valid_q[22], u_ctrl.txn_valid_q[23]};
    assign txn_id_slot0_out     = u_ctrl.txn_id_q[0];
    assign txn_len_slot0_out    = u_ctrl.txn_len_q[0];
    assign txn_valid_slot0_out  = u_ctrl.txn_valid_q[0];

endmodule

`default_nettype wire
