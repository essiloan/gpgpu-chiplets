// Minimal C++ main for verilator 5.050 --timing TBs.
// Uses the VerilatedContext + top->eval() pattern from the verilator examples.
// The SV initial blocks (clock gen + test) run as coroutines under the
// --timing scheduler; eval() advances time and runs ready coroutines until
// $finish sets gotFinish().
//
// Per-TB build: this file is COPIED and the include line edited per TB, OR
// TOP_CLASS is passed via -DTOP_CLASS=Vtb_xxx (token) and stringized.
#include "verilated.h"
#include "verilated_timing.h"
#include <memory>

// TOP_CLASS passed as -DTOP_CLASS=Vtb_xxx (token, not quoted). Stringize to
// form the header name "Vtb_xxx.h" and the class name Vtb_xxx.
#define XSTR(s) STR(s)
#define STR(s) #s
#define TOP_HEADER XSTR(TOP_CLASS.h)

#include TOP_HEADER

int main(int argc, char** argv) {
    VerilatedContext* ctxp = new VerilatedContext;
    ctxp->commandArgs(argc, argv);
    std::unique_ptr<TOP_CLASS> topp = std::make_unique<TOP_CLASS>(ctxp);
    // With --timing, eval() drives the coroutine scheduler AND advances time.
    // SV `always #5 clk = ~clk` plus `@(posedge clk)` are serviced internally.
    // The loop exits when any SV block calls $finish (sets gotFinish).
    while (!ctxp->gotFinish()) {
        topp->eval();
    }
    topp->final();
    return 0;
}
