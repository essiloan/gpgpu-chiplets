// SPDX-License-Identifier: Apache-2.0
// wp_ctrl_markers.svh — reusable marker-protocol emitter + score accumulator.
// Every checker instance uses exactly this API so no checker relies on bare $display
// for its verdict (MACHINE_VERDICT policy). The verdict is *computed* from the
// accumulated PASS/FAIL counts, never asserted a priori.
//
// Single-instance singleton: call mk_markers() once at TB start to bind the
// sim-time + counter state. Output is on the test monitor channel so the harness
// can parse it.

`ifndef WP_CTRL_MARKERS_SVH
`define WP_CTRL_MARKERS_SVH

// Singleton state (module-scoped, so checkers share one accumulator)
integer wp_errors;
integer wp_warnings;
integer wp_sim_start_fs;

// Begin a test. seed is 0 for directed tests (which carry stable test_id).
task automatic wp_test_begin(input string test_id,
                              input int unsigned seed,
                              input string candidate,
                              input string run_tag,
                              input string package_id);
  wp_errors   = 0;
  wp_warnings = 0;
  wp_sim_start_fs = 0;
  $display("BB_TEST_BEGIN test_id=%0s seed=%0d candidate=%0s run_tag=%0s package=%0s",
           test_id, seed, candidate, run_tag, package_id);
endtask

// Record one atomic check. status must be "PASS" or "FAIL".
task automatic wp_check(input string name, input string status, input int unsigned count);
  if (status != "PASS" && status != "FAIL") begin
    $display("BB_CHECK name=%0s status=FAIL count=%0d (invalid status arg)", name, count);
    wp_errors = wp_errors + 1;
    return;
  end
  $display("BB_CHECK name=%0s status=%0s count=%0d", name, status, count);
  if (status == "FAIL") wp_errors = wp_errors + 1;
endtask

// Record a warning (does not fail the test).
task automatic wp_warn(input string msg);
  $display("BB_WARN msg=%0s", msg);
  wp_warnings = wp_warnings + 1;
endtask

// End a test and emit the machine-verdict line.
// verdict = (errors==0) ? PASS : FAIL.  NEVER asserts PASS when errors>0.
task automatic wp_test_end(input longint sim_time_fs_now);
  string verdict;
  if (wp_errors == 0) verdict = "PASS";
  else                verdict = "FAIL";
  $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
           verdict, wp_errors, wp_warnings, sim_time_fs_now);
endtask

`endif
