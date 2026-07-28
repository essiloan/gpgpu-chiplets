#!/usr/bin/env .venv/bin/python
# SPDX-License-Identifier: Apache-2.0
#
# Runner for the axi_burst_reshape cocotb TB. Replaces the SV TB whose
# `g<50`/`g<100` guard loops bailed without printing PASS/FAIL when the
# 5-state write FSM + 4-state read FSM handshake loops didn't complete in time.
import os
from cocotb_tools.runner import get_runner

ROOT = "/home/s8/Babel"
DUT = f"{ROOT}/designs/chiplet/rtl/memory_proxy_model/axi_burst_reshape.sv"
BUILD = f"{ROOT}/designs/chiplet/sim_results/cocotb_abr"
COV = f"{ROOT}/designs/chiplet/sim_results/coverage_tb_axi_burst_reshape_cocotb.dat"

_WNOS = ["-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM",
         "-Wno-UNUSED", "-Wno-CASEINCOMPLETE", "-Wno-UNDRIVEN", "-Wno-PINMISSING",
         "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME", "-Wno-EOFNEWLINE",
         "-Wno-TIMESCALEMOD", "-Wno-MULTITOP"]


def main():
    os.makedirs(BUILD, exist_ok=True)
    r = get_runner("verilator")
    r.build(
        hdl_toplevel="axi_burst_reshape",
        verilog_sources=[DUT],
        build_dir=BUILD,
        always=True,
        timescale=("1ns", "1ps"),
        build_args=["--coverage", "--coverage-line", "--coverage-toggle",
                    "--coverage-user"] + _WNOS,
    )
    r.test(
        hdl_toplevel="axi_burst_reshape",
        hdl_toplevel_lang="verilog",
        test_module="test_axi_burst_reshape",
        test_dir=BUILD,
        plusargs=[f"+verilator+coverage+file+{COV}"],
    )


if __name__ == "__main__":
    main()
