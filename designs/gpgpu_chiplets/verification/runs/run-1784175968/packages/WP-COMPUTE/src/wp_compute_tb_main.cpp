// wp_compute_tb_main.cpp -- Verilator C++ top for WP-COMPUTE testbench
// --timing mode: contextp->timeInc(1) advances the scheduler so #delay events fire.
// The SV TB drives all clocks via 'always #1'; this harness just steps time.
// Hard ceiling: MAX_SIM_TICKS prevents infinite hang regardless of TB state.
// BB_TEST_BEGIN/BB_CHECK/BB_TEST_END markers emitted by SV $display -> stdout.
#include "verilated.h"
#include "Vwp_compute_tb_top.h"
#include <cstdio>
#include <cstdlib>

// Hard ceiling: 9 tests × ~300 cycles × 2000 ps/cycle (1ns/1ps timescale) = ~5.4M ps.
// Use 50,000,000 ps (50 µs sim time) — large safety margin, terminates well under 1s.
static const uint64_t MAX_SIM_TICKS = 50000000ULL;

int main(int argc, char** argv) {
    VerilatedContext* const contextp = new VerilatedContext;
    contextp->commandArgs(argc, argv);
    // Randomization for $urandom inside the SV TB
    contextp->randReset(0);

    Vwp_compute_tb_top* const top = new Vwp_compute_tb_top{contextp};

    uint64_t tick = 0;
    while (!contextp->gotFinish() && tick < MAX_SIM_TICKS) {
        // Advance one time unit (1 ps at 1ns/1ps timescale).
        // Verilator's --timing scheduler fires all #delay events whose
        // target time <= contextp->time() after timeInc().
        contextp->timeInc(1);
        top->eval();
        tick++;
    }

    // Write coverage data if compiled with --coverage
#if VM_COVERAGE
    contextp->coveragep()->write(
        "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/work/coverage.dat");
#endif

    top->final();
    delete top;
    delete contextp;

    if (tick >= MAX_SIM_TICKS) {
        // Hard ceiling hit: emit fail marker so the runner sees a structured verdict
        printf("BB_CHECK name=hard_watchdog status=fail count=1\n");
        printf("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%llu\n",
               (unsigned long long)tick);
        fflush(stdout);
        return 1;
    }
    return 0;
}
