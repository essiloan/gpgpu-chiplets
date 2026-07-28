// =============================================================================
// bb_marker.svh — BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker helpers.
// WP-LINK package (system-gpgpu-no-uvm profile, Verilator --timing primary).
// Evidence-model §5: NEVER rely on bare $display for verdict.
// =============================================================================
#ifndef BB_MARKER_SVH
#define BB_MARKER_SVH

// Counters maintained across the test (module-static in the $unit).
`ifndef BB_MARKER_COUNTERS
`define BB_MARKER_COUNTERS
  integer bb_check_pass  = 0;
  integer bb_check_fail  = 0;
  integer bb_check_warn  = 0;
  integer bb_error_total = 0;
`endif

// BB_TEST_BEGIN — open a test (emits test_id + seed + candidate binding).
task automatic bb_test_begin(input string test_id,
                              input string seed,
                              input string candidate,
                              input string run_tag,
                              input string package_id);
  $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s run_tag=%0s package=%0s ts=%0t",
           test_id, seed, candidate, run_tag, package_id, $realtime);
endtask

// BB_CHECK — record one check outcome (status ∈ pass|fail|warn).
task automatic bb_check(input string name,
                        input string status,
                        input integer count);
  $display("BB_CHECK name=%0s status=%0s count=%0d ts=%0t", name, status, count, $realtime);
  if (status == "pass") bb_check_pass = bb_check_pass + 1;
  else if (status == "warn") bb_check_warn = bb_check_warn + 1;
  else begin
    bb_check_fail = bb_check_fail + 1;
    bb_error_total = bb_error_total + 1;
  end
endtask

// BB_TEST_END — close the test with the final verdict (fail-closed).
task automatic bb_test_end(input string verdict);
  $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0t",
           verdict, bb_error_total, bb_check_warn, $realtime);
endtask

// Reset counters at start of each test body.
task automatic bb_marker_reset;
  bb_check_pass  = 0;
  bb_check_fail  = 0;
  bb_check_warn  = 0;
  bb_error_total = 0;
endtask

`endif
