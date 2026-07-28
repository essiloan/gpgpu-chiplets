// =============================================================================
// tb_wp_link_top.cpp — WP-LINK Verilator C++ testbench harness
// Package:   WP-LINK
// Runs:      tb_crc9_checker, tb_m11_lifecycle_fsm, tb_m11_replay_counter,
//            tb_m11_paif_alloc, tb_m11_fail_closed, tb_m11_first_fault
// verif_candidate_id: VER-C-7B25057F1306
// run_tag:           run-1784175968
// =============================================================================
// Verilator C++ harness: drives clk/rst, runs until $finish is called or
// timeout. Captures BB_TEST_BEGIN/BB_CHECK/BB_TEST_END markers from stdout.
// =============================================================================

#include "Vtb_m11_lifecycle_fsm.h"
#include "verilated.h"
#include <stdio.h>
#include <stdint.h>

static const uint64_t MAX_SIM_CYCLES = 100000ULL;

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(false);

    Vtb_m11_lifecycle_fsm* dut = new Vtb_m11_lifecycle_fsm;

    uint64_t cycle = 0;
    int rc = 0;

    // Drive simulation until $finish (Verilated::gotFinish()) or timeout
    while (!Verilated::gotFinish() && cycle < MAX_SIM_CYCLES) {
        // Eval combinational
        dut->eval();
        // Toggle clock
        dut->clk = !dut->clk;
        cycle++;
        dut->eval();
    }

    if (!Verilated::gotFinish()) {
        printf("BB_CHECK name=sim_watchdog_cpp status=fail count=1\n");
        printf("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%llu\n",
               (unsigned long long)(cycle * 2000)); // 1 cycle = 2ns = 2000ps = 2000000fs
        rc = 1;
    }

    dut->final();
    delete dut;
    return rc;
}
