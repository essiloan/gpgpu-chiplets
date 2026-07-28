// =============================================================================
// tb_wp_dram_pkg.sv  (VB-02 corrected)
// WP-DRAM testbench support package — marker protocol, types, scoreboard helpers.
// Design: gpgpu_chiplets | profile: system-gpgpu-no-uvm (Verilator-primary)
// run_tag: run-1784845705 | rtl_candidate_id: RTL-C-0030 (d-8478cb3714cf2f8552f952ca)
// verif_candidate_id: VER-8fee41319e6f15591622
//
// VB-02 FIX (supersedes the run-1784833792 version, sha256
// 25c5714374ed48caabe6ebc3b8f409bf872780993cc6e8c8f0b2b700d0a79206):
//   The previous bb_test_end() unconditionally called $finish on verdict=="PASS"
//   (line 42 of the prior file). Because the directed suite runs all 7 tests in
//   a single initial block, T_COLD_BOOT's first bb_test_end({"PASS",...}) killed
//   the simulator at ~8us and the remaining 6 declared tests
//   (T_WRITE_DISPATCH, T_READ_BACK, T_BID_RID_CONSERVE, T_REFRESH_NO_STARVE,
//    T_LAT_NO_ALIAS, T_RANDOM_TRAFFIC) NEVER EXECUTED.
//
//   Correction principle (evidence-model.md §5): the per-test marker RECORDS,
//   it never STEERS. Only the SUITE TERMINATOR (bb_suite_end) may end simulation.
//   bb_test_end now emits BB_TEST_END and returns; it never calls $finish/$fatal.
//   The top-level orchestrator (tb_wp_dram.sv) accumulates per-test verdicts and
//   invokes bb_suite_end exactly once at suite completion; bb_suite_end emits a
//   final BB_TEST_END (suite verdict) and the single $finish/$fatal.
//
// No UVM (ADR-009). Directed + scoreboard + SVA only. Every checker emits the
// BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker protocol — never a bare $display
// verdict. Random tests carry a recorded seed; directed tests a stable test_id.
// Finite watchdog on every test (enforced in the orchestrator + a global 5ms
// sim-time watchdog in tb_wp_dram.sv).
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
    // orchestrator's initial block proceed to the next test. If a checker wants
    // to abort mid-test on a hard fault it must call $fatal explicitly itself
    // (none do in WP-DRAM — they record a FAIL verdict and let the suite
    // continue so subsequent tests still execute and contribute coverage).
    task automatic bb_test_end(input string verdict,    // "PASS" | "FAIL"
                               input integer errors,
                               input integer warnings,
                               input longint sim_time_fs);
        $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
                 verdict, errors, warnings, sim_time_fs);
        // Intentionally no $finish / $fatal here. See VB-02 FIX note above.
    endtask

    // BB_PROGRESS stage=<s> t=<ns>  — non-verdict boot-phase progress marker.
    // Purpose: if a future cold-boot regression hangs, the log shows exactly
    // which stage was last entered (e.g. "rst_deassert", "wait_init_done",
    // "init_done_observed"). This is a DIAGNOSTIC marker, NOT a verdict; it
    // must never be parsed as BB_TEST_BEGIN/CHECK/END and it does NOT close a
    // test. A real boot hang remains a real boot hang (route: rtl-needs-fix);
    // this marker just tells you WHERE it hung.
    task automatic bb_progress(input string stage,
                               input longint sim_time_fs);
        $display("BB_PROGRESS stage=%0s t=%0d", stage, sim_time_fs);
    endtask

    // bb_suite_end — the SUITE TERMINATOR. The ONLY task in this package that
    // may end simulation. Called exactly once by the top-level orchestrator
    // after every declared test has either completed or been declared skipped.
    // Emits the final BB_TEST_END (suite verdict) then a single $finish.
    //
    // VB-02 / parser-alignment note: $finish (NOT $fatal) on BOTH verdicts.
    // Rationale: parse_verilator.py::_completion marks a run untrustworthy
    // (valid=False) if sim_rc != 0 OR if the log contains "Assertion failed /
    // Aborted". The verdict itself comes from the BB_TEST_END verdict=FAIL
    // marker (_verdict, case-insensitive), NOT from the process rc. So a
    // legitimate suite-FAIL must still exit rc=0 with verdict=FAIL markers —
    // that is a trustworthy "fail" (coverage writes, parser honors the
    // marker). Using $fatal here would make every suite-FAIL look like a
    // crash and discard the coverage + verdict. $finish lets the Verilator
    // __main loop write coverage (coveragep()->write()) before exit.
    // suite_verdict MUST be the OR of all per-test verdicts (FAIL if ANY
    // test's BB_TEST_END was verdict=fail).
    task automatic bb_suite_end(input string suite_verdict, // "PASS" | "FAIL"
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
        bit        is_write;   // 1=write, 0=read
        bit [7:0]  axi_id;
        bit [64:0] axi_addr;   // 65-bit to avoid sign-extension on compose_pa
        bit [1023:0] wdata;
        bit [127:0]  wstrb;
    } ref_txn_t;

    // Per-AXI-ID expected-write ledger (used for read-back comparison).
    // Keyed on {layer,group,row,col} -> data.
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
        // dpa[6:0] = bank/byte slice — all-zero for the bijection probe (no
        // two distinct {row,col,layer,group} tuples may alias to the same PA).
        return {34'h0, dpa};
    endfunction

endpackage
`default_nettype wire
