#!/usr/bin/env .venv/bin/python
# SPDX-License-Identifier: Apache-2.0
# Runner: memory_d2d_bridge cocotb TB at the real OUTSTANDING_CAP=32.
import os
from cocotb_tools.runner import get_runner

ROOT = "/home/s8/Babel"
R = f"{ROOT}/designs/chiplet/rtl/memory_d2d_bridge"
SOURCES = [
    f"{R}/bridge_pkg.sv",
    f"{R}/addr_window_remap.sv",
    f"{R}/width_adapter_1024_128.sv",
    f"{R}/source_id_table.sv",
    f"{R}/outstanding_tracker.sv",
    f"{R}/bridge_error_mapper.sv",
    f"{R}/bridge_csr_block.sv",
    f"{R}/memory_d2d_bridge.sv",
]
BUILD = f"{ROOT}/designs/chiplet/sim_results/cocotb_bridge_cap32"
COV = f"{ROOT}/designs/chiplet/sim_results/coverage_tb_memory_d2d_bridge_cocotb.dat"

_WNOS = ["-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM",
         "-Wno-UNUSED", "-Wno-CASEINCOMPLETE", "-Wno-UNDRIVEN", "-Wno-PINMISSING",
         "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME", "-Wno-EOFNEWLINE",
         "-Wno-TIMESCALEMOD", "-Wno-MULTITOP"]


def main():
    os.makedirs(BUILD, exist_ok=True)
    r = get_runner("verilator")
    r.build(
        hdl_toplevel="memory_d2d_bridge",
        sources=SOURCES,
        build_dir=BUILD,
        always=False,
        timescale=("1ns", "1ps"),
        parameters={
            "SOURCE_WIDTH": 16, "AXI_ID_WIDTH": 8, "AXI_DATA_WIDTH": 128,
            "AXI_ADDR_WIDTH": 48, "BEAT_PER_LINE": 8,
            "SRC_ID_TABLE_DEPTH": 32, "OUTSTANDING_CAP": 32, "ARQ_DEPTH": 32,
            "TIMEOUT_CYCLES_DEFAULT": 30,
        },
        build_args=["--coverage", "--coverage-line", "--coverage-toggle",
                    "--coverage-user"] + _WNOS,
    )
    r.test(
        hdl_toplevel="memory_d2d_bridge",
        hdl_toplevel_lang="verilog",
        test_module="test_memory_d2d_bridge",
        test_dir=BUILD,
        plusargs=[f"+verilator+coverage+file+{COV}"],
    )


if __name__ == "__main__":
    main()
