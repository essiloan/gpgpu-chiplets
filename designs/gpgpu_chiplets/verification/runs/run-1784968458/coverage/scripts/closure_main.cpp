// closure_main.cpp -- generic C++ harness for LANE A closure scenarios.
// Hooks the Verilator-emitted TB top module, ticks the sim until $finish,
// then writes coverage.dat via VerilatedCov::write.
//
// Build: verilator --cc --exe <this file> -Mdir <obj> --top <TB> ...
// The TB top is assumed to expose no inputs (self-contained stimulus in SV).
//
// Coverage output path: ./coverage.dat (relative to CWD when binary runs).
// Override via +coverage_out=<path> plusarg.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include "verilated.h"
#include "verilated_cov.h"

// TB top class name: V<TB_NAME> -- the driver sets -DTB_CLASS=V<name>.
#ifndef TB_CLASS
#define TB_CLASS Vtb
#endif
#define TB_CLASS_STR XSTR(TB_CLASS)
#define XSTR(s) STR(s)
#define STR(s) #s

#include TB_CLASS_STR_H
// We rely on the Verilator-generated header being found via -I.

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    // Allow a long runtime; closure scenarios use the SV-side watchdog.
    Verilated::randReset(2);

    TB_CLASS* tb = new TB_CLASS;

    // Find optional coverage output path.
    std::string cov_path = "coverage.dat";
    for (int i = 1; i < argc; i++) {
        std::string arg = argv[i];
        const std::string prefix = "+coverage_out=";
        if (arg.rfind(prefix, 0) == 0) {
            cov_path = arg.substr(prefix.size());
        }
    }

    // The TB is self-contained: it generates clocks + stimulus in SV.
    // We just tick until the sim ends (the SV $finish stops us).
    while (!Verilated::gotFinish()) {
        tb->eval();
        // Allow time to advance for --timing mode.
        Verilated::timeStep();
    }

    // Flush coverage.
    VerilatedCov::write(cov_path.c_str());
    fflush(stdout);

    delete tb;
    return 0;
}
