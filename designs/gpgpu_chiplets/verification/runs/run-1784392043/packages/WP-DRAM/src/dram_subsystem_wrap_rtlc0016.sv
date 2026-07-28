// =============================================================================
// dram_subsystem_wrap_rtlc0016.sv
// WP-DRAM integration wrapper — REAL M14 (dram_stack_controller, RTL-C-0016) +
// M15 (dram_stack_blackbox) integration for the RTL-C-0016 closure package.
//
// This wrapper is the ONLY structural DUT boundary for WP-DRAM:
//   * instantiates dram_stack_controller (M14, product RTL-C-0016) directly;
//   * instantiates dram_stack_blackbox   (M15 behavioral) directly;
//   * TSV wires both ends together so writes dispatched by M14 reach a real M15
//     (the autonomous refresh/scrub/thermal traffic source that must NOT surface
//      as host B/R — AUTONOMOUS_RESPONSE_ISOLATION);
//   * exposes white-box probes (txn_valid_q / txn_disp_q / txn_wdata_q /
//     txn_wready_q / lat_valid_q / tag_q / lat_id_q / lat_slot_q / w_fifo_*) as
//     EVIDENCE-ONLY observation taps — they are NEVER the sole oracle. The
//     oracles are AXI scoreboard + TSV transaction conservation monitors driven
//     by the public port-level handshakes (axi_* and tsv_*).
//
// Mutation injection: the four RTL-C-0016 negative mutations are carried as
// `define toggles MUTATION_M1_AWPEND_GATE / MUTATION_M2_NO_LATVALID_GATE /
// MUTATION_M3_NO_DISP_GUARD / MUTATION_M4_ACCEPT_TIME_TAG, expected to be supplied
// via +define+ at compile time on the M14 source. This wrapper does not alter M14;
// the runner passes the defines through.
//
// verif_candidate_id : RTL-C-0016-WP-DRAM
// rtl_candidate_id   : RTL-C-0016
// run_tag            : run-1784392043
// package_id         : WP-DRAM
// =============================================================================

`default_nettype none

module dram_subsystem_wrap_rtlc0016 #(
    parameter int unsigned AXI_TXN_SLOTS_P = 24,
    parameter int unsigned W_FIFO_DEPTH_P  = 8
) (
    input  logic        clk_mem,
    input  logic        rst_mem_n,

    // ---------------- AXI4 slave (host) — write address channel ----------------
    input  logic        axi_awvalid,
    output logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic [7:0]  axi_awid,
    input  logic [3:0]  axi_awlen,
    input  logic [2:0]  axi_awsize,
    input  logic [1:0]  axi_awburst,
    input  logic [3:0]  axi_awcache,
    input  logic [2:0]  axi_awprot,

    // ---------------- AXI4 slave — write data channel --------------------------
    input  logic          axi_wvalid,
    output logic          axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,

    // ---------------- AXI4 slave — write response channel ---------------------
    output logic       axi_bvalid,
    input  logic       axi_bready,
    output logic [7:0] axi_bid,
    output logic [1:0] axi_bresp,

    // ---------------- AXI4 slave — read address channel -----------------------
    input  logic        axi_arvalid,
    output logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic [7:0]  axi_arid,
    input  logic [3:0]  axi_arlen,
    input  logic [2:0]  axi_arsize,
    input  logic [1:0]  axi_arburst,
    input  logic [3:0]  axi_arcache,
    input  logic [2:0]  axi_arprot,

    // ---------------- AXI4 slave — read data channel --------------------------
    output logic          axi_rvalid,
    input  logic          axi_rready,
    output logic [7:0]    axi_rid,
    output logic [1023:0] axi_rdata,
    output logic [1:0]    axi_rresp,
    output logic          axi_rlast,

    // ---------------- M14 misc outputs -----------------------------------------
    output logic          init_done,
    output logic          fault_irq,
    output logic [127:0]  first_fault_snapshot,

    // ---------------- TSV fault-injection knobs --------------------------------
    // When 1, the M14 tsv_cmd_ready observe line is held low — emulates a stuck/
    // unresponsive TSV/M15 to drive the "permanent ready-low" watchdog test.
    input  logic        starve_tsv_ready,

    // ---------------- Public TSV evidence taps (real M14->M15 handshakes) ------
    output logic        tsv_cmd_valid_obs,
    output logic        tsv_cmd_ready_obs,
    output logic [3:0]  tsv_cmd_op_obs,
    output logic [1:0]  tsv_cmd_layer_obs,
    output logic        tsv_cmd_group_obs,
    output logic [9:0]  tsv_cmd_row_obs,
    output logic [9:0]  tsv_cmd_col_obs,
    output logic [7:0]  tsv_cmd_bank_en_obs,
    output logic [7:0]  tsv_cmd_tag_obs,
    output logic [3:0]  tsv_cmd_epoch_obs,
    output logic        tsv_rvalid_obs,
    output logic [7:0]  tsv_rtag_obs,

    // ---------------- FSM / status taps ----------------------------------------
    output logic [2:0]  ctrl_state_obs,
    output logic [7:0]  bb_status_obs,
    output logic [2:0]  bb_state_obs,
    output logic [3:0]  wr_pending_count_obs,
    output logic [5:0]  refresh_debt_obs,
    output logic [5:0]  bb_overdue_obs,
    output logic [5:0]  bb_block_obs,

    // ---------------- RTL-C-0016 white-box EVIDENCE-ONLY probes ----------------
    // NOTE: These taps expose internal M14 state. They are evidence used by the
    // scoreboard cross-checks; they are NEVER the sole oracle. The oracles are
    // (a) the host AXI scoreboard (BID/RID/conservation) and (b) the TSV command
    // conservation monitor at the public port boundary.
    output logic [4:0]  txn_valid_vec_obs,    // sample slots 0,1,2,3 + slot 23
    output logic [4:0]  txn_write_vec_obs,
    output logic [4:0]  txn_disp_vec_obs,
    output logic [4:0]  txn_wready_vec_obs,
    output logic [7:0]  txn_id_slot0_obs,
    output logic [7:0]  txn_id_slot23_obs,
    output logic [127:0] txn_wdata_slot0_obs,
    output logic [127:0] txn_wstrb_slot0_obs,
    output logic [2:0]  w_fifo_cnt_obs,       // [2:0] of w_fifo_cnt_q (depth 8)
    output logic [7:0]  tag_q_obs,
    output logic [3:0]  epoch_q_obs,
    output logic [7:0]  lat_valid_mask_obs,   // lat_valid_q[7:0] (8 of 64 entries)
    output logic [7:0]  lat_id_tag0_obs,
    output logic [7:0]  lat_id_tag1_obs,
    output logic        lat_rd_tag0_obs,
    output logic        lat_rd_tag1_obs,
    output logic [4:0]  lat_slot_tag0_obs,
    output logic [4:0]  lat_slot_tag1_obs,

    // ---------------- RTL-C-0016 full-array evidence taps (REQUIRES --public-flat-rw) --
    // These carry the FULL per-slot arrays so the TB's fire monitor can count write/
    // read dispatches by observing the design's TRUE per-slot dispatch flags, NOT the
    // registered TSV output port (which has a 1-cycle NBA skew vs the tsv_cmd_valid_q
    // NBA-set inside M14 — see monitor comment in the TB). The TB counts a dispatch
    // exactly once per txn_disp_q[k] 0->1 rising transition.
    output logic [23:0] txn_disp_full_obs,     // txn_disp_q[0..23] of M14
    output logic [23:0] txn_write_full_obs,    // txn_write_q[0..23] of M14
    output logic [23:0] txn_valid_full_obs,    // txn_valid_q[0..23] of M14
    output logic        tsv_cmd_valid_q_obs,   // M14 internal tsv_cmd_valid_q
    output logic [3:0]  tsv_cmd_op_q_obs,      // M14 internal tsv_cmd_op_q
    output logic        tsv_cmd_ready_internal_obs  // M15 internal cmd_ready (pre-starve)
);

    // -------------------------------------------------------------------------
    // TSV interconnect between M14 and M15
    // -------------------------------------------------------------------------
    logic        tsv_cmd_valid_w;
    logic        tsv_cmd_ready_internal;     // from M15
    logic        tsv_cmd_ready_to_m14;       // after starve gate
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

    // RTL-C-0016: starve the M14 view of tsv_cmd_ready to drive the watchdog
    // "permanent ready-low" negative. M15 still produces its own cmd_ready; we
    // only mask what M14 sees, so the controller's per-slot dispatch logic can
    // be exercised under TSV backpressure.
    assign tsv_cmd_ready_to_m14 = starve_tsv_ready ? 1'b0 : tsv_cmd_ready_internal;

    // -------------------------------------------------------------------------
    // M14 — dram_stack_controller (RTL-C-0016, sealed; do not edit here)
    // -------------------------------------------------------------------------
    dram_stack_controller #(
        .STACK_COUNT          (1),
        .DATA_DIE_COUNT       (4),
        .BANKS_PER_DIE        (16),
        .TOTAL_BANKS          (64),
        .ROWS_PER_BANK        (1024),
        .COLUMNS_PER_ROW      (1024),
        .USER_PAYLOAD_BITS    (1024),
        .ECC_CHECK_BITS       (72),
        .AXI_TXN_SLOTS        (AXI_TXN_SLOTS_P),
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
        .tsv_cmd_ready        (tsv_cmd_ready_to_m14),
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

    // -------------------------------------------------------------------------
    // M15 — dram_stack_blackbox (behavioral; produces autonomous refresh/scrub/
    // thermal traffic that MUST NOT surface as host B/R per AUTONOMOUS_RESPONSE
    // ISOLATION). Not edited — frozen 1 GiB geometry preserved.
    // -------------------------------------------------------------------------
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

    // -------------------------------------------------------------------------
    // Public TSV evidence assignments
    // -------------------------------------------------------------------------
    assign tsv_cmd_valid_obs    = tsv_cmd_valid_w;
    assign tsv_cmd_ready_obs    = tsv_cmd_ready_to_m14;
    assign tsv_cmd_op_obs       = tsv_cmd_op_w;
    assign tsv_cmd_layer_obs    = tsv_cmd_layer_w;
    assign tsv_cmd_group_obs    = tsv_cmd_group_w;
    assign tsv_cmd_row_obs      = tsv_cmd_row_w;
    assign tsv_cmd_col_obs      = tsv_cmd_column_w;
    assign tsv_cmd_bank_en_obs  = tsv_cmd_bank_en_w;
    assign tsv_cmd_tag_obs      = tsv_cmd_tag_w;
    assign tsv_cmd_epoch_obs    = tsv_cmd_epoch_w;
    assign tsv_rvalid_obs       = tsv_rvalid_w;
    assign tsv_rtag_obs         = tsv_rtag_w;

    // -------------------------------------------------------------------------
    // FSM / status taps
    // -------------------------------------------------------------------------
    assign ctrl_state_obs       = u_ctrl.ctrl_state_q;
    assign bb_status_obs        = u_bb.status_q;
    assign bb_state_obs         = u_bb.bb_state_q;
    assign wr_pending_count_obs = u_ctrl.wr_pending_count_q;
    assign refresh_debt_obs     = u_ctrl.refresh_debt_count_q;
    assign bb_overdue_obs       = u_bb.refresh_overdue_count_q;
    assign bb_block_obs         = u_bb.refresh_block_q;

    // -------------------------------------------------------------------------
    // RTL-C-0016 white-box evidence taps (slots 0,1,2,3,23 sample + tag0/tag1
    // lat entries). EVIDENCE-ONLY — never the sole oracle. Wide buses are
    // sliced to keep the TB port list tractable.
    // -------------------------------------------------------------------------
    assign txn_valid_vec_obs[0]   = u_ctrl.txn_valid_q[0];
    assign txn_valid_vec_obs[1]   = u_ctrl.txn_valid_q[1];
    assign txn_valid_vec_obs[2]   = u_ctrl.txn_valid_q[2];
    assign txn_valid_vec_obs[3]   = u_ctrl.txn_valid_q[3];
    assign txn_valid_vec_obs[4]   = u_ctrl.txn_valid_q[23];

    assign txn_write_vec_obs[0]   = u_ctrl.txn_write_q[0];
    assign txn_write_vec_obs[1]   = u_ctrl.txn_write_q[1];
    assign txn_write_vec_obs[2]   = u_ctrl.txn_write_q[2];
    assign txn_write_vec_obs[3]   = u_ctrl.txn_write_q[3];
    assign txn_write_vec_obs[4]   = u_ctrl.txn_write_q[23];

    assign txn_disp_vec_obs[0]    = u_ctrl.txn_disp_q[0];
    assign txn_disp_vec_obs[1]    = u_ctrl.txn_disp_q[1];
    assign txn_disp_vec_obs[2]    = u_ctrl.txn_disp_q[2];
    assign txn_disp_vec_obs[3]    = u_ctrl.txn_disp_q[3];
    assign txn_disp_vec_obs[4]    = u_ctrl.txn_disp_q[23];

    assign txn_wready_vec_obs[0]  = u_ctrl.txn_wready_q[0];
    assign txn_wready_vec_obs[1]  = u_ctrl.txn_wready_q[1];
    assign txn_wready_vec_obs[2]  = u_ctrl.txn_wready_q[2];
    assign txn_wready_vec_obs[3]  = u_ctrl.txn_wready_q[3];
    assign txn_wready_vec_obs[4]  = u_ctrl.txn_wready_q[23];

    assign txn_id_slot0_obs       = u_ctrl.txn_id_q[0];
    assign txn_id_slot23_obs      = u_ctrl.txn_id_q[23];

    // Sample low 128 bits of slot-0 write payload+strobe (sufficient for WSTRB/
    // data conservation witness at the byte granularity the testbench writes).
    assign txn_wdata_slot0_obs    = u_ctrl.txn_wdata_q[0][127:0];
    assign txn_wstrb_slot0_obs    = u_ctrl.txn_wstrb_q[0][127:0];

    assign w_fifo_cnt_obs         = u_ctrl.w_fifo_cnt_q[2:0];
    assign tag_q_obs              = u_ctrl.tag_q;
    assign epoch_q_obs            = u_ctrl.epoch_q;

    assign lat_valid_mask_obs     = {u_ctrl.lat_valid_q[7], u_ctrl.lat_valid_q[6],
                                      u_ctrl.lat_valid_q[5], u_ctrl.lat_valid_q[4],
                                      u_ctrl.lat_valid_q[3], u_ctrl.lat_valid_q[2],
                                      u_ctrl.lat_valid_q[1], u_ctrl.lat_valid_q[0]};
    assign lat_id_tag0_obs        = u_ctrl.lat_id_q[0];
    assign lat_id_tag1_obs        = u_ctrl.lat_id_q[1];
    assign lat_rd_tag0_obs        = u_ctrl.lat_rd_q[0];
    assign lat_rd_tag1_obs        = u_ctrl.lat_rd_q[1];
    assign lat_slot_tag0_obs      = u_ctrl.lat_slot_q[0][4:0];
    assign lat_slot_tag1_obs      = u_ctrl.lat_slot_q[1][4:0];

    // -------------------------------------------------------------------------
    // RTL-C-0016 full-array evidence (REQUIRES --public-flat-rw at compile time).
    // These drive the corrected TSV fire monitor in the TB (the prior version that
    // sampled only the registered tsv_cmd_valid_w/tsv_cmd_op_w output ports had a
    // 1-cycle NBA skew vs M14's internal tsv_cmd_valid_q NBA-set, causing the
    // BB_CHECK aw==tsv_write_fire FALSE-FAIL in T1_SMOKE).
    // -------------------------------------------------------------------------
    genvar gi;
    generate
        for (gi = 0; gi < 24; gi = gi + 1) begin : g_full_probe
            assign txn_disp_full_obs[gi]  = u_ctrl.txn_disp_q[gi];
            assign txn_write_full_obs[gi] = u_ctrl.txn_write_q[gi];
            assign txn_valid_full_obs[gi] = u_ctrl.txn_valid_q[gi];
        end
    endgenerate
    assign tsv_cmd_valid_q_obs         = u_ctrl.tsv_cmd_valid_q;
    assign tsv_cmd_op_q_obs            = u_ctrl.tsv_cmd_op_q;
    assign tsv_cmd_ready_internal_obs  = tsv_cmd_ready_internal;

endmodule

`default_nettype wire
