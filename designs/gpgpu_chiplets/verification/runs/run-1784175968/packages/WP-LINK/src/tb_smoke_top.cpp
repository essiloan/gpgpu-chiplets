// =============================================================================
// tb_smoke_top.cpp — WP-LINK Verilator C++ harness (smoke: lifecycle FSM test)
// Package:   WP-LINK
// verif_candidate_id: VER-C-7B25057F1306
// run_tag:           run-1784175968
// =============================================================================
// Drives clk + rst_n from C++ side.
// rst_n: deasserted (0) for first 8 half-cycles, then asserted (1).
// Captures BB_TEST_BEGIN/BB_CHECK/BB_TEST_END from stdout passthrough.
// =============================================================================
#include "Vtb_m11_lifecycle_fsm.h"
#include "verilated.h"
#include <stdio.h>
#include <stdint.h>

// Max half-cycles (10000 half-cycles = 5000 full cycles; SV watchdog fires first)
static const uint64_t MAX_HALF_CYCLES = 12000ULL;

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    Vtb_m11_lifecycle_fsm* top = new Vtb_m11_lifecycle_fsm;

    // Initialize inputs
    top->clk   = 0;
    top->rst_n = 0;

    uint64_t hcycle = 0;

    while (!Verilated::gotFinish() && hcycle < MAX_HALF_CYCLES) {
        // Toggle clock
        top->clk = (hcycle & 1) ? 0 : 1;

        // Deassert reset after 8 half-cycles
        if (hcycle >= 8) {
            top->rst_n = 1;
        }

        top->eval();
        hcycle++;
    }

    bool finished = Verilated::gotFinish();
    top->final();
    delete top;

    if (!finished) {
        fprintf(stderr, "TIMEOUT: simulation did not finish within %llu half-cycles\n",
                (unsigned long long)MAX_HALF_CYCLES);
        printf("BB_CHECK name=cpp_timeout status=fail count=1\n");
        printf("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=0\n");
        return 1;
    }
    return 0;
}
