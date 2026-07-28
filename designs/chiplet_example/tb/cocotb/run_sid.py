#!/usr/bin/env .venv/bin/python
# SPDX-License-Identifier: Apache-2.0
#
# Runner for the source_id_table cocotb TB. Replaces the SV TB whose
# combinational `assign tracker_reserve_ack = tracker_reserve_req;` mirror
# caused a verilator CONTASSINIT compile error (two drivers: the assign plus
# the initial-block write). Drives ack as a clocked handshake from Python.
import os
import sys
from cocotb_tools.runner import get_runner

ROOT = "/home/s8/Babel"
DUT = f"{ROOT}/designs/chiplet/rtl/memory_d2d_bridge/source_id_table.sv"
COV = f"{ROOT}/designs/chiplet/sim_results/coverage_tb_source_id_table_cocotb.dat"

_WNOS = ["-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM",
         "-Wno-UNUSED", "-Wno-CASEINCOMPLETE", "-Wno-UNDRIVEN", "-Wno-PINMISSING",
         "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME", "-Wno-EOFNEWLINE",
         "-Wno-TIMESCALEMOD", "-Wno-MULTITOP"]


def main():
    # iter6: default DEPTH=32 matches the bridge instantiation and exercises the
        # real slow-path full scan (16 sources into one slice + flood-fill the
        # rest). Override via env BB_SID_DEPTH=8 to run the legacy DEPTH=8 case.
    depth = int(os.environ.get("BB_SID_DEPTH", "32"))
    build = f"{ROOT}/designs/chiplet/sim_results/cocotb_sid_d{depth}"
    os.makedirs(build, exist_ok=True)
    r = get_runner("verilator")
    r.build(
        hdl_toplevel="source_id_table",
        verilog_sources=[DUT],
        build_dir=build,
        always=True,
        timescale=("1ns", "1ps"),
        build_args=["--coverage", "--coverage-line", "--coverage-toggle",
                    "--coverage-user"] + _WNOS,
        parameters={
            "SOURCE_WIDTH": 16,
            "AXI_ID_WIDTH": 8,
            "SRC_ID_TABLE_DEPTH": depth,
        },
    )
    cov = COV.replace(".dat", f"_d{depth}.dat")
    r.test(
        hdl_toplevel="source_id_table",
        hdl_toplevel_lang="verilog",
        test_module="test_source_id_table",
        test_dir=build,
        plusargs=[f"+verilator+coverage+file+{cov}"],
    )


if __name__ == "__main__":
    main()
