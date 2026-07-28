// =============================================================================
// tb_sys_helpers.h  —  shared declarations for WP-SYS C++ harness
// Design: gpgpu_chiplets  |  Package: WP-SYS
// run_tag: run-1784907886   rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
// Profile: system-gpgpu-no-uvm  |  Backend: Verilator 5.050 (--timing, -fcoroutines)
//
// VB-11 LINK FIX (vs run-1784900000 / VB-10 carry-over):
//   The C30 stale compile FAILED AT LINK TIME (ld "undefined reference to
//   bb_begin/bb_check/bb_end/bb_progress/boot_to_rst_deasserted"). Root cause:
//   tb_sys_main.cpp declared the helpers `static` (internal linkage) while
//   e2e_tests.cpp declared them `extern`. The C30 VB-10 note mis-attributed
//   the failure to "compile-budget exceeded" — the real rc=2 was a LINK error,
//   not a wall-time timeout (the stale job_result shows started/ended within
//   ~7.5 s and compile_status=pass / elaboration_status=pass). This header is
//   the clean fix: ONE declaration site, included by both .cpp files, with
//   NON-static definitions in tb_sys_main.cpp. No more extern/static mismatch.
//
// This is TB-only source under the WP-SYS package write-scope. No RTL edit.
// =============================================================================
#ifndef TB_SYS_HELPERS_H
#define TB_SYS_HELPERS_H

#include "Vtb_sys_harness.h"
#include <cstdint>

// Marker helpers (evidence-model.md §5). Definitions live in tb_sys_main.cpp.
void bb_begin(const char* test_id, const char* seed = "none");
void bb_progress(const char* stage, uint64_t sim_time_ns);
void bb_check(const char* name, bool ok, int count = 1, const char* detail = "");
void bb_end(bool pass, int errors, int warnings, uint64_t sim_time_fs);

// Clock / wait helpers (Verilator --timing: step-by-step, no #delays).
void tick_all(Vtb_sys_harness* dut);
void wait_cycles(Vtb_sys_harness* dut, int n);

// Boot-progress helper: bounded cold-boot, emits BB_PROGRESS at each milestone,
// returns true iff rst_sys_n_o deasserted within wdog_cycles. Never $finish.
bool boot_to_rst_deasserted(Vtb_sys_harness* dut, int wdog_cycles);

// AXI4-Lite CSR accessors (packed io_host_req_bits layout — see tb_sys_main.cpp).
void axil_write(Vtb_sys_harness* dut, uint32_t addr, uint32_t data);
uint32_t axil_read(Vtb_sys_harness* dut, uint32_t addr);

// Global sim-time counters (defined in tb_sys_main.cpp).
extern uint64_t g_sim_time_fs;
uint64_t g_sim_time_ns();
extern uint64_t g_clk_sys_cycle;

#endif  // TB_SYS_HELPERS_H
