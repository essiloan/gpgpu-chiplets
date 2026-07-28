// SPDX-License-Identifier: Apache-2.0
// WP-SYS E2E marker + identity package. Contains ONLY pure tasks/functions
// (no module-level procedural, no clocks, no DUT). Each E2E TB imports this
// package and owns its own clock gens + DUT instance.
`timescale 1ns/1ps
package sys_e2e_pkg;

  // Identity / binding constants
  localparam string RUN_TAG       = "run-1784833792";
  localparam string PACKAGE_ID    = "WP-SYS";
  localparam string CANDIDATE_ID  = "VER-8fee41319e6f15591622";
  localparam string RTL_CANDIDATE = "RTL-C-0030";

  // Marker protocol (evidence-model.md §5). Never bare $display for verdict.
  task emit_begin(input string test_id, input string seed);
    $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s run_tag=%0s package_id=%0s",
             test_id, seed, CANDIDATE_ID, RUN_TAG, PACKAGE_ID);
  endtask

  task emit_check(input string name, input string status, input integer count);
    $display("BB_CHECK name=%0s status=%0s count=%0d", name, status, count);
  endtask

  // errors==0 ⇒ verdict PASS
  task emit_end(input string verdict, input integer errors,
                input integer warnings, input integer sim_time_fs);
    $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
             verdict, errors, warnings, sim_time_fs);
  endtask

endpackage
