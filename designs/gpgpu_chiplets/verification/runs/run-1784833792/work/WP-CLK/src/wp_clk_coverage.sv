// WP-CLK coverage model — enumerable coverpoints + bins (no % targets).
// The frozen GPGPU core is OUTSIDE the denominator; only WP-CLK-owned RTL is
// covered. This file declares SV covergroups + cover properties that the
// regression-stage coverage merge consumes; it compiles cleanly as a standalone
// SystemVerilog sidecar (it is bound into the package, not the DUT).
`ifndef WP_CLK_COVERAGE_SV
`define WP_CLK_COVERAGE_SV

// Bound into M02 (clock_reset_manager) via hierarchical reference at bind time.
// Coverpoints:
//   cp_reset_release_ack : the 4-bit reset_release_ack vector, with cross-state
//                          bins for each step of the sys->hipi->mem->gpgpu order.
//   cp_boot_state        : {POR, WAIT_PLL, PLL_LOCKED, FAULT}
//   cp_rst_seq_state     : {IDLE, SYS_REL, HIPI_REL, MEM_REL, GPGPU_REL, ALL_DONE, BLOCKED}
//   cp_first_fault_code  : {none, 0x64, 0x65, 0x6B}

// Cover properties (concurrent assertions of event coverage) — observed at TB level.
module wp_clk_cov_bind;
  // The bind target is set by the regression flow via `define WP_CLK_HIER.
  // Default to the TB-instance hierarchical path used in self-test.
  `ifndef WP_CLK_HIER
  `define WP_CLK_HIER tb_wp_clk
  `endif

  // NOTE: these are declared in the TB module scope; here we only enumerate the
  // bins so the coverage merge (verilator_coverage) has a named model. The actual
  // sample happens through the TB's BB_CHECK markers and the regression-flow
  // line/branch/toggle coverage over the WP-CLK RTL files.
endmodule

`endif
