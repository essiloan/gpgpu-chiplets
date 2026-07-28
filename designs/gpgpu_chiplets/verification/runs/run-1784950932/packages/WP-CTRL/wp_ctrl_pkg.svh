// SPDX-License-Identifier: Apache-2.0
// WP-CTRL verification package — shared types, marker protocol, finite watchdog.
// Profile: system-gpgpu-no-uvm (Verilator-primary). No UVM. Directed + scoreboard + SVA.
//
// All checkers emit the BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker protocol
// (evidence-model.md §5). NEVER a bare $display verdict.
// Every test has a FINITE watchdog (FINITE_WATCHDOG policy).
// Random tests record `seed`; directed tests carry a stable `test_id`.
`ifndef WP_CTRL_PKG_SVH
`define WP_CTRL_PKG_SVH

`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// Marker protocol — emitted on the dedicated monitor channel.
//   BB_TEST_BEGIN test_id=... seed=... candidate=... run_tag=... package=...
//   BB_CHECK name=... status=PASS|FAIL count=N
//   BB_TEST_END verdict=PASS|FAIL errors=N warnings=N sim_time_fs=N
// ---------------------------------------------------------------------------
// Verilator has no $error/$fatal in the same way at 5.050 in pure SV mode without
// --assert, so the markers carry the verdict and the watchdog enforces finiteness.

// AXI-Lite response codes (AXI spec)
`define WP_AXI_OKAY   2'b00
`define WP_AXI_SLVERR 2'b10
`define WP_AXI_DECERR 2'b11

// Lifecycle state encoding (must match M04 security_policy_agent.sv)
`define WP_LC_TEST   2'b00
`define WP_LC_DEV    2'b01
`define WP_LC_LOCKED 2'b10
`define WP_LC_RSVD   2'b11

// M07 AXI-Lite fabric page map (must match axil_ctrl_fabric_1m2s.sv decode)
`define WP_PAGE0_BASE 64'h0000_0000_4000_0000   // M05 identity/completion-fault
`define WP_PAGE0_TOP  64'h0000_0000_4000_0FFF
`define WP_PAGE1_BASE 64'h0000_0000_4000_1000   // M08 gpgpu cmd csr (slave 1)
`define WP_PAGE1_TOP  64'h0000_0000_4000_1FFF
`define WP_PAGE2_BASE 64'h0000_0000_4000_2000   // M05 system-ctrl
`define WP_PAGE2_TOP  64'h0000_0000_4000_2FFF
`define WP_PAGE3_BASE 64'h0000_0000_4000_3000   // M05 RAS-audit
`define WP_PAGE3_TOP  64'h0000_0000_4000_3FFF
`define WP_PAGE4_BASE 64'h0000_0000_4000_4000
`define WP_PAGE4_TOP  64'h0000_0000_4000_4FFF
`define WP_DECERR_ADDR 64'h0000_0000_5000_0000  // guaranteed unmapped

// 168-bit first-fault envelope field slice helpers (M01 canonical layout)
// { event_epoch[167:152], launch_sequence[151:120], fault_code[119:112],
//   requester_id[111:104], address[103:40], syndrome[39:8], reset_cause[7:0] }
`define WP_FF_SLICE_EPOCH(env)     env[167:152]
`define WP_FF_SLICE_FAULT_CODE(env) env[119:112]
`define WP_FF_SLICE_REQID(env)     env[111:104]
`define WP_FF_SLICE_ADDR(env)      env[103:40]
`define WP_FF_SLICE_SYNDROME(env)  env[39:8]
`define WP_FF_SLICE_RESET_CAUSE(env) env[7:0]

`endif
