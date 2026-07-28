// clk_pkg.sv — WP-CLK shared parameters
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
`default_nettype none
`timescale 1ns/1ps

package clk_pkg;
  // Clock periods (fs — timescale 1ns/1ps => 1 fs = 1e-15 s)
  // 500 MHz => T = 2 ns = 2000 ps
  parameter int CLK_PERIOD_PS   = 2000;   // 500 MHz, all four domains
  parameter int REF_CLK_PERIOD_PS = 40000; // 25 MHz reference clock

  // Reset sequencer parameters (from clock_reset_manager.sv)
  parameter int SETTLE_CYCLES   = 210;    // > 200 settle count + margin

  // CDC drain timeout (CDC-02/CDC-03; from clock_reset_crossing_matrix.yaml)
  parameter int DRAIN_TIMEOUT   = 1088;

  // Watchdog: all tests must finish within this many clk_sys cycles
  parameter int WATCHDOG_CYCLES = 5000;

  // Candidate / run identifiers (string constants for markers)
  // NOTE: used in $sformatf inside tasks — declared as strings
  localparam string CANDIDATE_ID = "VER-C-7B25057F1306";
  localparam string PACKAGE_ID   = "WP-CLK";
  localparam string RUN_TAG      = "run-1784175968";

endpackage
`default_nettype wire
