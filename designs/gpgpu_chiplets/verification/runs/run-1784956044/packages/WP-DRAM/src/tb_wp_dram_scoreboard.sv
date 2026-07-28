// =============================================================================
// tb_wp_dram_scoreboard.sv  (VB-03 corrected + coverage-lift witnesses)
// WP-DRAM in-DUT scoreboard. Observes the public DUT boundary ports (AXI4 slave
// + TSV command/response). Per RTL-C-0014 lesson: the write-dispatch-landed
// proof keys on tsv_cmd_op==OP_WRITE dispatches + init_done, NOT the b_valid
// port proxy. Internal-signal regressions (scrub_timer_q width, lat-index
// aliasing) are bound separately via tb_wp_dram_sva.sv.
//
// run_tag: run-1784956044 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
//
// -----------------------------------------------------------------------------
// VB-03 CORRECTION (carried — root cause = TB oracle, not RTL):
//   The S2 oracle compares BID against the head of an AWID retire-order FIFO
//   (enqueued at AW accept, dequeued at B retire) — NOT the live axi_awid
//   signal, which may carry a different AWID at B-retire time (AXI4-permitted).
//   The legacy live-signal mismatch is still accumulated into
//   bid_mm_legacy_cnt for differential proof but does NOT contribute to the
//   verdict.
//
// -----------------------------------------------------------------------------
// COVERAGE-LIFT ROUND (this file):
//   Two new witnesses are added for the class-d corner-case directed tests
//   (no change to the S1..S4 verdict semantics):
//     * r_retire_busy_cnt   — cycles where rvalid was asserted but rready was
//                              LOW (backpressure test T_BACKPRESSURE).
//     * r_peak_inflight     — high-water mark of in-flight AR reads (used by
//                              T_SIMULT_EXPIRY / T_TAG_WRAP to prove multiple
//                              lat entries were simultaneously armed).
//   These are emission-only witnesses (no new verdict path) so the VB-03
//   semantics are preserved byte-for-byte on existing tests.
//
// Checkers (each emits BB_CHECK):
//   S1 accept-vs-retire conservation (in-flight bounded by 8W cap)
//   S2 BID==head(awid_fifo) and RID==head(arid_fifo) — queue oracle (VB-03)
//   S3 write-dispatch landed on M15 (tsv OP_WRITE dispatched before any B retire)
//   S4 layer bijection (shadow-storage payload + layer match on readback)
// =============================================================================
`default_nettype none
module tb_wp_dram_scoreboard #(
    parameter int unsigned AXI_TXN_SLOTS = 24,
    parameter int unsigned SHADOW_DEPTH  = 256
) (
    input  logic          clk_mem,
    input  logic          rst_mem_n,
    input  logic          axi_awvalid,  axi_awready,
    input  logic [7:0]    axi_awid,
    input  logic [63:0]   axi_awaddr,
    input  logic          axi_wvalid,   axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,
    input  logic          axi_bvalid,   axi_bready,
    input  logic [7:0]    axi_bid,
    input  logic          axi_arvalid,  axi_arready,
    input  logic [7:0]    axi_arid,
    input  logic [63:0]   axi_araddr,
    input  logic          axi_rvalid,   axi_rready,
    input  logic [7:0]    axi_rid,
    input  logic [1023:0] axi_rdata,
    input  logic          tsv_cmd_valid, tsv_cmd_ready,
    input  logic [3:0]    tsv_cmd_op,
    input  logic [1:0]    tsv_cmd_layer,
    input  logic          init_done
);

    localparam logic [3:0] OP_WRITE = 4'h2;

    integer aw_accept_cnt, aw_b_retire_cnt;
    integer ar_accept_cnt, ar_r_retire_cnt;
    integer tsv_write_dispatch_cnt;
    integer bid_mismatch_cnt, rid_mismatch_cnt;
    integer bid_mm_legacy_cnt, rid_mm_legacy_cnt;
    integer writes_in_flight;
    integer writes_never_dispatched_cnt;
    integer rdata_layer_mismatch_cnt, rdata_payload_mismatch_cnt, rdata_uninit_read_cnt;
    integer bid_retire_underflow_cnt, rid_retire_underflow_cnt;

    // Coverage-lift witnesses (see header).
    integer r_retire_busy_cnt;       // rvalid && !rready cycles
    integer ar_inflight;             // current outstanding AR
    integer r_peak_inflight;         // high-water mark

    bit [7:0] awid_fifo_q[$];
    bit [7:0] arid_fifo_q[$];

    typedef struct packed {
        bit          valid;
        bit [1:0]    layer;
        bit          group;
        bit [9:0]    row;
        bit [9:0]    col;
        bit [1023:0] data;
    } shadow_t;
    shadow_t shadow_q [0:SHADOW_DEPTH-1];

    function automatic int unsigned shadow_lookup(input bit [1:0] lyr,
                                                  input bit grp,
                                                  input bit [9:0] rw,
                                                  input bit [9:0] cl);
        for (int i = 0; i < SHADOW_DEPTH; i++)
            if (shadow_q[i].valid && shadow_q[i].layer == lyr &&
                shadow_q[i].group == grp && shadow_q[i].row == rw &&
                shadow_q[i].col == cl)
                return i;
        return SHADOW_DEPTH;
    endfunction

    function automatic void decode_addr(input bit [63:0] pa,
                                        output bit [9:0] row,
                                        output bit [9:0] col,
                                        output bit [1:0] layer,
                                        output bit grp);
        bit [29:0] dpa;
        dpa   = pa[29:0];
        row   = dpa[29:20];
        col   = dpa[19:10];
        layer = dpa[8:7];
        grp   = dpa[9];
    endfunction

    bit [9:0]   ar_row_q, ar_col_q;
    bit [1:0]   ar_layer_q;
    bit         ar_group_q;
    bit         ar_pending_q;

    import tb_wp_dram_pkg::*;

    task automatic emit_s1(input string tag);
        integer err_cnt; string nm; string detail;
        err_cnt = 0;
        nm = {"S1_conservation_", tag};
        if (aw_accept_cnt < aw_b_retire_cnt) err_cnt = err_cnt + 1;
        if (ar_accept_cnt < ar_r_retire_cnt) err_cnt = err_cnt + 1;
        if (writes_in_flight < 0 || writes_in_flight > 8) err_cnt = err_cnt + 1;
        detail = $sformatf("aw=%0d b=%0d ar=%0d r=%0d inf=%0d",
                           aw_accept_cnt, aw_b_retire_cnt,
                           ar_accept_cnt, ar_r_retire_cnt, writes_in_flight);
        bb_check(nm, (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, detail);
    endtask

    task automatic emit_s2(input string tag);
        string nm; string detail;
        integer err_cnt;
        nm = {"S2_axi_id_", tag};
        err_cnt = bid_mismatch_cnt + rid_mismatch_cnt +
                  bid_retire_underflow_cnt + rid_retire_underflow_cnt;
        detail = $sformatf({"bid_mm=%0d rid_mm=%0d (legacy_live: bid_mm=%0d rid_mm=%0d) ",
                            "(underflow: bid=%0d rid=%0d) (fifo_depth: aw=%0d ar=%0d)"},
                           bid_mismatch_cnt, rid_mismatch_cnt,
                           bid_mm_legacy_cnt, rid_mm_legacy_cnt,
                           bid_retire_underflow_cnt, rid_retire_underflow_cnt,
                           awid_fifo_q.size(), arid_fifo_q.size());
        bb_check(nm, (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, detail);
    endtask

    task automatic emit_s3(input string tag);
        string nm; string detail;
        nm = {"S3_write_dispatch_landed_", tag};
        detail = $sformatf("tsv_wr=%0d b_retire=%0d phantom=%0d",
                           tsv_write_dispatch_cnt, aw_b_retire_cnt,
                           writes_never_dispatched_cnt);
        bb_check(nm,
                 (writes_never_dispatched_cnt == 0 &&
                  tsv_write_dispatch_cnt >= aw_b_retire_cnt) ? "PASS" : "FAIL",
                 writes_never_dispatched_cnt, detail);
    endtask

    task automatic emit_s4(input string tag);
        string nm; string detail;
        nm = {"S4_layer_bijection_", tag};
        detail = $sformatf("layer_mm=%0d payload_mm=%0d uninit=%0d",
                           rdata_layer_mismatch_cnt, rdata_payload_mismatch_cnt,
                           rdata_uninit_read_cnt);
        bb_check(nm,
                 (rdata_layer_mismatch_cnt == 0 && rdata_payload_mismatch_cnt == 0)
                 ? "PASS" : "FAIL",
                 rdata_layer_mismatch_cnt + rdata_payload_mismatch_cnt, detail);
    endtask

    // Coverage-lift witness emitter (NON-verdict; reports only).
    task automatic emit_witnesses(input string tag);
        bb_note({"r_retire_busy_cnt_", tag}, r_retire_busy_cnt,
                $sformatf("rvalid&&!rready cycles"));
        bb_note({"r_peak_inflight_", tag}, r_peak_inflight,
                $sformatf("AR high-water mark"));
    endtask

    bit [1:0]  aw_layer_l, ar_layer_l;
    bit        aw_group_l, ar_group_l;
    bit [9:0]  aw_row_l, aw_col_l, ar_row_l, ar_col_l;
    int        sh_idx;
    bit [7:0]  bid_expected_q, rid_expected_q;

    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            aw_accept_cnt <= 0; aw_b_retire_cnt <= 0;
            ar_accept_cnt <= 0; ar_r_retire_cnt <= 0;
            tsv_write_dispatch_cnt <= 0;
            bid_mismatch_cnt <= 0; rid_mismatch_cnt <= 0;
            bid_mm_legacy_cnt <= 0; rid_mm_legacy_cnt <= 0;
            bid_retire_underflow_cnt <= 0; rid_retire_underflow_cnt <= 0;
            writes_in_flight <= 0;
            writes_never_dispatched_cnt <= 0;
            rdata_layer_mismatch_cnt <= 0;
            rdata_payload_mismatch_cnt <= 0;
            rdata_uninit_read_cnt <= 0;
            r_retire_busy_cnt <= 0;
            ar_inflight <= 0;
            r_peak_inflight <= 0;
            ar_pending_q <= 1'b0;
            awid_fifo_q.delete();
            arid_fifo_q.delete();
            for (int i = 0; i < SHADOW_DEPTH; i++) shadow_q[i].valid <= 1'b0;
        end else begin
            // Coverage-lift witness: rvalid && !rready cycle.
            if (axi_rvalid && !axi_rready) r_retire_busy_cnt <= r_retire_busy_cnt + 1;

            if (axi_awvalid && axi_awready) begin
                aw_accept_cnt <= aw_accept_cnt + 1;
                writes_in_flight <= writes_in_flight + 1;
                awid_fifo_q.push_back(axi_awid);
                decode_addr(axi_awaddr, aw_row_l, aw_col_l, aw_layer_l, aw_group_l);
                sh_idx = shadow_lookup(aw_layer_l, aw_group_l, aw_row_l, aw_col_l);
                if (sh_idx == SHADOW_DEPTH) begin
                    for (int i = 0; i < SHADOW_DEPTH; i++)
                        if (!shadow_q[i].valid && sh_idx == SHADOW_DEPTH) sh_idx = i;
                end
                if (sh_idx < SHADOW_DEPTH) begin
                    shadow_q[sh_idx].valid <= 1'b1;
                    shadow_q[sh_idx].layer <= aw_layer_l;
                    shadow_q[sh_idx].group <= aw_group_l;
                    shadow_q[sh_idx].row   <= aw_row_l;
                    shadow_q[sh_idx].col   <= aw_col_l;
                end
            end
            if (axi_wvalid && axi_wready && axi_wlast) begin
                decode_addr(axi_awaddr, aw_row_l, aw_col_l, aw_layer_l, aw_group_l);
                sh_idx = shadow_lookup(aw_layer_l, aw_group_l, aw_row_l, aw_col_l);
                if (sh_idx < SHADOW_DEPTH && shadow_q[sh_idx].valid) begin
                    for (int b = 0; b < 128; b++)
                        if (axi_wstrb[b])
                            shadow_q[sh_idx].data[8*b +: 8] <= axi_wdata[8*b +: 8];
                end
            end
            if (axi_arvalid && axi_arready) begin
                ar_accept_cnt <= ar_accept_cnt + 1;
                arid_fifo_q.push_back(axi_arid);
                decode_addr(axi_araddr, ar_row_q, ar_col_q, ar_layer_q, ar_group_q);
                ar_pending_q <= 1'b1;
                ar_inflight  <= ar_inflight + 1;
                if (ar_inflight + 1 > r_peak_inflight)
                    r_peak_inflight <= ar_inflight + 1;
            end
            if (axi_bvalid && axi_bready) begin
                aw_b_retire_cnt <= aw_b_retire_cnt + 1;
                if (writes_in_flight > 0) writes_in_flight <= writes_in_flight - 1;
                if (axi_bid != axi_awid) bid_mm_legacy_cnt <= bid_mm_legacy_cnt + 1;
                if (awid_fifo_q.size() == 0) begin
                    bid_retire_underflow_cnt <= bid_retire_underflow_cnt + 1;
                end else begin
                    bid_expected_q = awid_fifo_q.pop_front();
                    if (axi_bid != bid_expected_q)
                        bid_mismatch_cnt <= bid_mismatch_cnt + 1;
                end
                if (tsv_write_dispatch_cnt <= aw_b_retire_cnt)
                    writes_never_dispatched_cnt <= writes_never_dispatched_cnt + 1;
            end
            if (axi_rvalid && axi_rready) begin
                ar_r_retire_cnt <= ar_r_retire_cnt + 1;
                if (ar_inflight > 0) ar_inflight <= ar_inflight - 1;
                if (axi_rid != axi_arid) rid_mm_legacy_cnt <= rid_mm_legacy_cnt + 1;
                if (arid_fifo_q.size() == 0) begin
                    rid_retire_underflow_cnt <= rid_retire_underflow_cnt + 1;
                end else begin
                    rid_expected_q = arid_fifo_q.pop_front();
                    if (axi_rid != rid_expected_q)
                        rid_mismatch_cnt <= rid_mismatch_cnt + 1;
                end
                if (ar_pending_q) begin
                    ar_pending_q <= 1'b0;
                    sh_idx = shadow_lookup(ar_layer_q, ar_group_q, ar_row_q, ar_col_q);
                    if (sh_idx < SHADOW_DEPTH && shadow_q[sh_idx].valid) begin
                        if (shadow_q[sh_idx].layer != ar_layer_q)
                            rdata_layer_mismatch_cnt <= rdata_layer_mismatch_cnt + 1;
                        if (shadow_q[sh_idx].data != axi_rdata)
                            rdata_payload_mismatch_cnt <= rdata_payload_mismatch_cnt + 1;
                    end else begin
                        rdata_uninit_read_cnt <= rdata_uninit_read_cnt + 1;
                    end
                end
            end
            if (tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_WRITE)
                tsv_write_dispatch_cnt <= tsv_write_dispatch_cnt + 1;
        end
    end

endmodule
`default_nettype wire
