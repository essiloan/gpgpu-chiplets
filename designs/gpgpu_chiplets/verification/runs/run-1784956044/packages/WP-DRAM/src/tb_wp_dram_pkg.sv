// =============================================================================
// tb_wp_dram_pkg.sv  (VB-03 corrected + coverage-lift round)
// WP-DRAM testbench support package — marker protocol, types, scoreboard helpers.
// Design: gpgpu_chiplets | profile: system-gpgpu-no-uvm (Verilator-primary)
// run_tag: run-1784956044 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
// verif_candidate_id: VER-c31r3-run-1784956044
//
// VB-02 FIX (carried from run-1784845705): bb_test_end() RECORDS ONLY — it
// never calls $finish/$fatal. Only the SUITE TERMINATOR (bb_suite_end) may end
// simulation, called exactly once by the top-level orchestrator after every
// declared test has completed. See evidence-model.md §5.
//
// VB-03 (carried): queue-oracle helpers for BID/RID conservation (FIFO head
// compare, not live-signal compare).
//
// COVERAGE-LIFT ROUND (this file): no semantic change to the marker protocol;
// only the CAND binding string is updated for the new run, and a small helper
// `bb_note` is added for non-verdict diagnostic lines used by the new class-d
// directed tests (simultaneous-expiry etc.). bb_note is NOT a verdict marker.
//
// No UVM (ADR-009). Directed + scoreboard + SVA only. Every checker emits the
// BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker protocol — never a bare
// $display verdict. Random tests carry a recorded seed; directed tests a
// stable test_id. Finite watchdog on every test (enforced in the orchestrator
// + a global 5ms sim-time watchdog in tb_wp_dram.sv).
// =============================================================================
`default_nettype none
package tb_wp_dram_pkg;

    // -------------------------------------------------------------------------
    // Marker protocol — machine verdict. Any verdict derived from these only.
    // CRLF-tolerant, single-line, parseable by parse_verilator.py.
    // -------------------------------------------------------------------------

    // BB_TEST_BEGIN test_id=<id> seed=<seed> candidate=<cand>
    task automatic bb_test_begin(input string test_id,
                                 input string seed,
                                 input string candidate);
        $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s",
                 test_id, seed, candidate);
    endtask

    // BB_CHECK name=<n> status=<PASS|FAIL|WARN> count=<c> detail=<d>
    task automatic bb_check(input string name,
                            input string status,   // "PASS" | "FAIL" | "WARN"
                            input integer count,
                            input string detail);
        $display("BB_CHECK name=%0s status=%0s count=%0d detail=%0s",
                 name, status, count, detail);
    endtask

    // BB_TEST_END verdict=<PASS|FAIL> errors=<e> warnings=<w> sim_time_fs=<t>
    //
    // VB-02: RECORD ONLY. Does NOT call $finish or $fatal. Returning lets the
    // orchestrator's initial block proceed to the next test.
    task automatic bb_test_end(input string verdict,    // "PASS" | "FAIL"
                               input integer errors,
                               input integer warnings,
                               input longint sim_time_fs);
        $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
                 verdict, errors, warnings, sim_time_fs);
    endtask

    // BB_PROGRESS stage=<s> t=<ns>  — non-verdict boot-phase progress marker.
    // DIAGNOSTIC marker, NOT a verdict; must never be parsed as
    // BB_TEST_BEGIN/CHECK/END and it does NOT close a test.
    task automatic bb_progress(input string stage,
                               input longint sim_time_fs);
        $display("BB_PROGRESS stage=%0s t=%0d", stage, sim_time_fs);
    endtask

    // bb_note — NON-VERDICTION diagnostic line used by the new class-d directed
    // tests (e.g. reporting observed simultaneous-expiry counts). Prefixed
    // BB_NOTE so parsers cannot confuse it with a verdict marker.
    task automatic bb_note(input string key,
                           input integer value,
                           input string detail);
        $display("BB_NOTE key=%0s value=%0d detail=%0s", key, value, detail);
    endtask

    // bb_suite_end — the SUITE TERMINATOR. The ONLY task that may end
    // simulation. Called exactly once by the top-level orchestrator after
    // every declared test has either completed or been declared skipped.
    // Emits the final BB_TEST_END (suite verdict) then a single $finish.
    // VB-02 / parser-alignment: $finish (NOT $fatal) on BOTH verdicts so a
    // legitimate suite-FAIL still exits rc=0 with verdict=FAIL markers
    // (trustworthy fail — coverage writes, parser honors the marker).
    task automatic bb_suite_end(input string suite_verdict,
                                input integer total_errors,
                                input integer total_warnings,
                                input integer tests_passed,
                                input integer tests_failed,
                                input longint sim_time_fs);
        $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
                 suite_verdict, total_errors, total_warnings, sim_time_fs);
        $display("BB_SUITE_SUMMARY verdict=%0s tests_passed=%0d tests_failed=%0d",
                 suite_verdict, tests_passed, tests_failed);
        $finish;   // single exit site, both verdicts (see note above)
    endtask

    // -------------------------------------------------------------------------
    // Address-map constants (must match M14 decode_dpa).
    //   dpa[3:0]=byte_slice, [6:4]=bank_in_group, [8:7]=layer, [9]=group,
    //   [19:10]=column, [29:20]=row. sys_pa[29:0] = DPA (1 GiB).
    // -------------------------------------------------------------------------
    localparam int unsigned DPA_W       = 30;
    localparam int unsigned ROW_W       = 10;
    localparam int unsigned COL_W       = 10;
    localparam int unsigned LAYER_W     = 2;
    localparam int unsigned NUM_LAYERS  = 4;

    // Reference-model transaction record.
    typedef struct packed {
        bit        valid;
        bit        is_write;
        bit [7:0]  axi_id;
        bit [64:0] axi_addr;   // 65-bit to avoid sign-extension on compose_pa
        bit [1023:0] wdata;
        bit [127:0]  wstrb;
    } ref_txn_t;

    // Per-AXI-ID expected-write ledger (used for read-back comparison).
    typedef struct packed {
        bit                 written;
        bit [1:0]           layer;
        bit                 group;
        bit [ROW_W-1:0]     row;
        bit [COL_W-1:0]     col;
        bit [1023:0]        data;
    } mem_cell_t;

    // Decompose a system physical address into the address-map fields.
    function automatic void decode_dpa(input bit [63:0] sys_pa,
                                       output bit [ROW_W-1:0] row,
                                       output bit [COL_W-1:0] col,
                                       output bit [LAYER_W-1:0] layer,
                                       output bit group);
        bit [DPA_W-1:0] dpa;
        dpa   = sys_pa[DPA_W-1:0];
        row   = dpa[29:20];
        col   = dpa[19:10];
        layer = dpa[8:7];
        group = dpa[9];
    endfunction

    // Compose a sys_pa from address-map fields (bijection probe helper).
    function automatic bit [63:0] compose_pa(input bit [ROW_W-1:0] row,
                                             input bit [COL_W-1:0] col,
                                             input bit [LAYER_W-1:0] layer,
                                             input bit group);
        bit [DPA_W-1:0] dpa;
        dpa = '0;
        dpa[29:20] = row;
        dpa[19:10] = col;
        dpa[9]     = group;
        dpa[8:7]   = layer;
        return {34'h0, dpa};
    endfunction

endpackage
`default_nettype wire
