#!/usr/bin/env .venv/bin/python
# SPDX-License-Identifier: Apache-2.0
#
# Runner for the width_adapter cocotb spike: proves cocotb + verilator
# --binary (NON-timing) + --coverage end-to-end, and writes a mergeable
# coverage.dat (via cocotb's verilator shim VerilatedCov::write).
import os
from cocotb_tools.runner import get_runner

ROOT = "/home/s8/Babel"
DUT = f"{ROOT}/designs/chiplet/rtl/memory_d2d_bridge/width_adapter_1024_128.sv"
BUILD = f"{ROOT}/designs/chiplet/sim_results/cocotb_wa"
COV = f"{ROOT}/designs/chiplet/sim_results/coverage_tb_width_adapter_cocotb.dat"

_WNOS = ["-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM",
         "-Wno-UNUSED", "-Wno-CASEINCOMPLETE", "-Wno-UNDRIVEN", "-Wno-PINMISSING",
         "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME", "-Wno-EOFNEWLINE",
         "-Wno-TIMESCALEMOD", "-Wno-MULTITOP"]


def main():
    os.makedirs(BUILD, exist_ok=True)
    r = get_runner("verilator")
    r.build(
        hdl_toplevel="width_adapter_1024_128",
        verilog_sources=[DUT],
        build_dir=BUILD,
        always=True,
        timescale=("1ns", "1ps"),
        build_args=["--coverage", "--coverage-line", "--coverage-toggle",
                    "--coverage-user"] + _WNOS,
    )
    r.test(
        hdl_toplevel="width_adapter_1024_128",
        hdl_toplevel_lang="verilog",
        test_module="test_width_adapter",
        test_dir=BUILD,
        plusargs=[f"+verilator+coverage+file+{COV}"],
    )


if __name__ == "__main__":
    main()
