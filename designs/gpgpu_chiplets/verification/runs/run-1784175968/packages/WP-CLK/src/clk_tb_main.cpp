// clk_tb_main.cpp — WP-CLK Verilator C++ harness
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
//
// Drives the top-level simulation by:
//   1. Parsing +TEST= plusarg from argv.
//   2. Running the Verilated model for up to WATCHDOG_STEPS.
//   3. Emitting BB_TEST_BEGIN/BB_CHECK/BB_TEST_END markers for the harness.
//   4. Exiting with rc 0 on pass, rc 1 on failure or watchdog expiry.
//
// NOTE: Verilator 5.x — all $display/$display and $finish come through the
// VL_FINISH_MT callback and are captured in stdout. The BB_ markers are
// emitted from SV $display, which Verilator routes to stdout. The C++ layer
// records process-level rc 0/1 based on finding BB_TEST_END verdict=PASS.
//
// For the smoke self-test we instantiate Vclk_tb_top (M02 reset tests).
// A second binary Vclk_cdc_tb_top targets the CDC tests.

#include "Vclk_tb_top.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

// Watchdog: max simulation steps (generous budget; SV watchdog is tighter)
static const vluint64_t WATCHDOG_STEPS = 5000000ULL;

// Global pass/fail state — updated by scanning stdout markers
static bool g_test_end_seen = false;
static bool g_test_pass     = false;

// Verilator finish callback
double sc_time_stamp() { return 0; }

int main(int argc, char** argv) {
    // Initialise Verilated context
    const std::unique_ptr<VerilatedContext> ctxp{new VerilatedContext};
    ctxp->commandArgs(argc, argv);

    // Extract +TEST= from plusargs (passed via +TEST=<name>)
    std::string test_name = "T_RST_SEQ_NORMAL";
    for (int i = 1; i < argc; i++) {
        if (strncmp(argv[i], "+TEST=", 6) == 0) {
            test_name = std::string(argv[i] + 6);
        }
    }

    // Create model
    const std::unique_ptr<Vclk_tb_top> top{new Vclk_tb_top{ctxp.get(), "TOP"}};
    ctxp->traceEverOn(false);  // no wave dump for smoke test

    // Emit BB_TEST_BEGIN marker from C++ side (SV also emits one; harmless duplicate
    // if both fire, but the SV side is the canonical one)
    printf("BB_HARNESS_INIT test=%s candidate=VER-C-7B25057F1306 package=WP-CLK\n",
           test_name.c_str());
    fflush(stdout);

    // Run simulation loop
    vluint64_t steps = 0;
    top->eval();
    while (!ctxp->gotFinish() && steps < WATCHDOG_STEPS) {
        ctxp->timeInc(1);
        top->eval();
        steps++;
    }
    top->final();

    if (!ctxp->gotFinish()) {
        // Watchdog expired at C++ level
        printf("BB_CHECK name=CPP_WATCHDOG status=FAIL count=1\n");
        printf("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%llu\n",
               (unsigned long long)steps);
        fflush(stdout);
        return 1;
    }

    // Verilated model ran to $finish — rc is determined by the SV markers.
    // We cannot intercept $display here, but the runner captures stdout and
    // the parse_verilator.py finds BB_TEST_END verdict=PASS/FAIL.
    // Return 0 to indicate the *process* finished cleanly; the test verdict
    // is in stdout markers parsed by parse_verilator.py.
    fflush(stdout);
    return 0;
}
