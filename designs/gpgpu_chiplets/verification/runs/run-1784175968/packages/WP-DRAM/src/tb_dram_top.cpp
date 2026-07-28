// =============================================================================
// tb_dram_top.cpp — Verilator C++ harness for WP-DRAM
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM
//
// Drives the Verilator-compiled tb_dram_top simulation binary.
// Passes through all $display markers (BB_TEST_BEGIN/BB_CHECK/BB_TEST_END).
// Captures rc: the simulation $finish call exits with 0 on pass; $fatal exits non-zero.
//
// Build cmd (via rtl_job_runner):
//   verilator --cc --binary --trace -sv -Wall -Wno-STMTDLY -Wno-INITIALDLY
//             --top-module tb_dram_top -f file_list.f -o Vtb_dram_top
//   make -C obj_dir -f Vtb_dram_top.mk
// Run cmd:
//   ./obj_dir/Vtb_dram_top
// =============================================================================

#include "Vtb_dram_top.h"
#include "verilated.h"
#include <memory>
#include <cstdlib>
#include <cstdio>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    // Allow sim time to be bounded by the SV watchdog (WATCHDOG_CYCLES)
    // Hard fallback: 200M ticks = 100M clk cycles = 200ms @500MHz
    Verilated::traceEverOn(false);

    auto top = std::make_unique<Vtb_dram_top>();

    // Initialize
    top->clk_mem   = 0;
    top->rst_mem_n = 0;
    top->eval();

    vluint64_t sim_time = 0;
    const vluint64_t MAX_SIM_TIME = 200000000ULL;

    while (!Verilated::gotFinish() && sim_time < MAX_SIM_TIME) {
        // Toggle clock every half-period (1 time unit)
        top->clk_mem ^= 1;
        top->eval();
        sim_time++;
    }

    if (sim_time >= MAX_SIM_TIME) {
        fprintf(stderr, "BB_CHECK name=CPP_HARNESS_TIMEOUT status=FAIL count=1\n");
        fprintf(stderr, "BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%llu\n",
                (unsigned long long)sim_time);
        top->final();
        return 1;
    }

    top->final();
    return 0;
}
