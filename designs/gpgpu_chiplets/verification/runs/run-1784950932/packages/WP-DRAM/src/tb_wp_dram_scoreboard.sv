// =============================================================================
// tb_wp_dram_scoreboard.sv  (VB-03 corrected — FINDING-WP-DRAM-VB02-01 triage)
// WP-DRAM in-DUT scoreboard. Observes the public DUT boundary ports (AXI4 slave
// + TSV command/response). Per RTL-C-0014 lesson: the write-dispatch-landed proof
// keys on tsv_cmd_op==OP_WRITE dispatches + init_done, NOT the b_valid port proxy.
// Internal-signal regressions (scrub_timer_q width, lat-index aliasing) are bound
// separately via tb_wp_dram_sva_bind.sv (uses Verilator --public-flat-rw on the
// already-public flat hierarchy, read-only).
//
// -----------------------------------------------------------------------------
// VB-03 CORRECTION (FINDING-WP-DRAM-VB02-01, root cause = TB oracle, not RTL):
//   The previous S2 oracle compared `axi_bid != axi_awid` at the cycle of B retire.
//   But `axi_awid` is the LIVE bus signal — after do_write() completes, axi_awid
//   is NOT reset and no longer corresponds to the transaction being retired.
//   AXI4 explicitly permits the bus to carry a different AWID at B-retire time.
//   M14 uses a true FIFO discipline (b_fifo_id_q[i] <= b_fifo_id_q[i+1] on pop at
//   dram_stack_controller.sv:1042-1044) — BID returned is the ID of the OLDEST
//   queued write, which is in-order retire. RTL is correct.
//
//   Corrected oracle (this file): maintain `awid_fifo_q` (a queue of AWIDs enqueued
//   at AW accept, dequeued at B retire) and compare BID against the popped FIFO
//   head — NOT against the live axi_awid signal. Symmetric for ARID/RID. The
//   conservation invariant (aw_b_retire_cnt and awid_fifo_q.size() move together)
//   is preserved and explicitly checked.
//
//   For differential proof, the legacy live-signal mismatch is still ACCUMULATED
//   into bid_mm_legacy_cnt / rid_mm_legacy_cnt and emitted in the S2 detail string,
//   but does NOT contribute to the verdict. This shows the OLD oracle would have
//   flagged the same traffic while the NEW oracle clears it — proving the bug was
//   in the oracle, not the RTL.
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

    // TSV opcodes (mirror M14 localparams — these are part of the public contract
    // documented in the M14 header, not internal state).
    localparam logic [3:0] OP_WRITE = 4'h2;

    integer aw_accept_cnt, aw_b_retire_cnt;
    integer ar_accept_cnt, ar_r_retire_cnt;
    integer tsv_write_dispatch_cnt;
    integer bid_mismatch_cnt, rid_mismatch_cnt;        // VB-03: queue-oracle (verdict-driver)
    integer bid_mm_legacy_cnt, rid_mm_legacy_cnt;      // VB-03: legacy live-signal (differential proof only)
    integer writes_in_flight;
    integer writes_never_dispatched_cnt;
    integer rdata_layer_mismatch_cnt, rdata_payload_mismatch_cnt, rdata_uninit_read_cnt;
    // VB-03: conservation invariant witnesses — retire attempted on an empty FIFO.
    integer bid_retire_underflow_cnt, rid_retire_underflow_cnt;

    // -------------------------------------------------------------------------
    // VB-03: AWID / ARID retire-order FIFOs.
    // Enqueued at AW/AR accept, dequeued at B/R retire. Verilator supports
    // SystemVerilog queues ($) for push_front/pop_front when --timing is enabled.
    // Bounded-depth by construction (cannot exceed AXI_TXN_SLOTS outstanding) so
    // no unbounded growth; the underflow counters witness any conservation break.
    // -------------------------------------------------------------------------
    bit [7:0] awid_fifo_q[$];
    bit [7:0] arid_fifo_q[$];

    // Shadow storage (per-address-map-tuple). Single-write-tagged so the bijection
    // test can prove no cross-layer corruption.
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

    // last accepted AR for the single-outstanding directed read-back path.
    bit [9:0]   ar_row_q, ar_col_q;
    bit [1:0]   ar_layer_q;
    bit         ar_group_q;
    bit         ar_pending_q;

    // ---------------------------------------------------------------------
    // BB_CHECK emit helpers — the TB calls these after traffic settles.
    // ---------------------------------------------------------------------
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
        // VB-03: the verdict is driven by the QUEUE oracle (bid_mismatch_cnt /
        // rid_mismatch_cnt). The legacy live-signal counts (bid_mm_legacy_cnt /
        // rid_mm_legacy_cnt) are reported in the detail string for differential
        // proof but do NOT contribute to the verdict. The underflow counts
        // witness conservation breaks (retire on empty FIFO).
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
        // RTL-C-0014 lesson: every B retire MUST have a preceding OP_WRITE
        // dispatch. Phantom-B (b retire with no tsv write) = the exact false-
        // positive the RTL-C-0014 TB produced by counting b_valid oscillation.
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

    // ---------------------------------------------------------------------
    // Continuous monitor
    // ---------------------------------------------------------------------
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
            ar_pending_q <= 1'b0;
            awid_fifo_q.delete();
            arid_fifo_q.delete();
            for (int i = 0; i < SHADOW_DEPTH; i++) shadow_q[i].valid <= 1'b0;
        end else begin
            // AW accept — enqueue AWID into the retire-order FIFO.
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
            // W data capture (apply WSTRB byte-merge into the matching shadow
            // slot, keyed on the most-recent AW's decoded address).
            if (axi_wvalid && axi_wready && axi_wlast) begin
                decode_addr(axi_awaddr, aw_row_l, aw_col_l, aw_layer_l, aw_group_l);
                sh_idx = shadow_lookup(aw_layer_l, aw_group_l, aw_row_l, aw_col_l);
                if (sh_idx < SHADOW_DEPTH && shadow_q[sh_idx].valid) begin
                    for (int b = 0; b < 128; b++)
                        if (axi_wstrb[b])
                            shadow_q[sh_idx].data[8*b +: 8] <= axi_wdata[8*b +: 8];
                end
            end
            // AR accept — enqueue ARID into the retire-order FIFO; latch decoded
            // address for the next R retire's shadow bijection check.
            if (axi_arvalid && axi_arready) begin
                ar_accept_cnt <= ar_accept_cnt + 1;
                arid_fifo_q.push_back(axi_arid);
                decode_addr(axi_araddr, ar_row_q, ar_col_q, ar_layer_q, ar_group_q);
                ar_pending_q <= 1'b1;
            end
            // B retire — VB-03: dequeue the FIFO head and compare BID against it.
            // The legacy live-signal comparison (axi_bid != axi_awid) is kept as
            // bid_mm_legacy_cnt for differential proof only (NOT verdict-driving).
            if (axi_bvalid && axi_bready) begin
                aw_b_retire_cnt <= aw_b_retire_cnt + 1;
                if (writes_in_flight > 0) writes_in_flight <= writes_in_flight - 1;
                // Legacy live-signal comparison (differential proof only).
                if (axi_bid != axi_awid) bid_mm_legacy_cnt <= bid_mm_legacy_cnt + 1;
                // VB-03 queue oracle — the verdict-driving comparison.
                if (awid_fifo_q.size() == 0) begin
                    // Conservation break: retire observed with no enqueued AWID.
                    // This would indicate a real RTL defect (phantom B).
                    bid_retire_underflow_cnt <= bid_retire_underflow_cnt + 1;
                end else begin
                    bid_expected_q = awid_fifo_q.pop_front();
                    if (axi_bid != bid_expected_q)
                        bid_mismatch_cnt <= bid_mismatch_cnt + 1;
                end
                // S3: phantom-B detector. At the cycle of a B retire, the count
                // of observed OP_WRITE dispatches must already cover this retire.
                if (tsv_write_dispatch_cnt <= aw_b_retire_cnt)
                    writes_never_dispatched_cnt <= writes_never_dispatched_cnt + 1;
            end
            // R retire — VB-03: dequeue the FIFO head and compare RID against it.
            if (axi_rvalid && axi_rready) begin
                ar_r_retire_cnt <= ar_r_retire_cnt + 1;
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
            // TSV dispatch witness (S3): count real OP_WRITE dispatches to M15.
            if (tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_WRITE)
                tsv_write_dispatch_cnt <= tsv_write_dispatch_cnt + 1;
        end
    end

endmodule
`default_nettype wire
