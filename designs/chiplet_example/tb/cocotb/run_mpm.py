#!/usr/bin/env .venv/bin/python
# SPDX-License-Identifier: Apache-2.0
#
# Runner for the memory_proxy_model integration cocotb TB. Drives the
# integrator glue end-to-end: CSR config -> AXI5 write (8x128b) ->
# addr_decode -> reshape -> DRAM_AXI_VIP -> reshape -> AXI5 read return.
#
# memory_chiplet_top itself wraps hipi_endpoint_memory (72-lane HIPI link layer
# with full link training) which is intractable to drive from a directed cocotb
# TB without re-implementing the HIPI protocol. Instead, memory_proxy_model is
# the highest integrator reachable via its AXI5 slave port + CSR interface; this
# exercises proxy_csr_block + addr_decode_48to28 + axi_burst_reshape + the
# frozen DRAM_AXI_VIP all wired together (the "memory-side integrator GLUE").
# Documented as NOT covered: hipi_endpoint_memory (HIPI flit path), the
# memory_chiplet_top glue between endpoint and proxy.
import os
from cocotb_tools.runner import get_runner

ROOT = "/home/s8/Babel"
SRCS = [
    f"{ROOT}/designs/chiplet/rtl/memory_proxy_model/proxy_csr_block.sv",
    f"{ROOT}/designs/chiplet/rtl/memory_proxy_model/addr_decode_48to28.sv",
    f"{ROOT}/designs/chiplet/rtl/memory_proxy_model/axi_burst_reshape.sv",
    # NOTE: frozen rtl/dram/DRAM_AXI_VIP.sv has a verilator 5.050 codegen bug
    # (`transaction_t wr_txn = '0;` struct reset emits `wr_txn = 0U;` -> C++
    # type error). Frozen VIP is read-only; this TB-side stub has the IDENTICAL
    # port list and a minimal functional model so memory_proxy_model's glue is
    # exercised. The frozen VIP itself was covered by its own tb_DRAM_AXI_VIP.sv
    # under iverilog, outside this verilator scope.
    f"{ROOT}/designs/chiplet/tb/cocotb/dram_axi_vip_stub.sv",
    f"{ROOT}/designs/chiplet/rtl/memory_proxy_model/memory_proxy_model.sv",
]
BUILD = f"{ROOT}/designs/chiplet/sim_results/cocotb_mpm"
COV = f"{ROOT}/designs/chiplet/sim_results/coverage_tb_memory_proxy_model_cocotb.dat"

_WNOS = ["-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM",
         "-Wno-UNUSED", "-Wno-CASEINCOMPLETE", "-Wno-UNDRIVEN", "-Wno-PINMISSING",
         "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME", "-Wno-EOFNEWLINE",
         "-Wno-TIMESCALEMOD", "-Wno-MULTITOP", "-Wno-MULTIDRIVEN"]


def main():
    os.makedirs(BUILD, exist_ok=True)
    r = get_runner("verilator")
    r.build(
        hdl_toplevel="memory_proxy_model",
        verilog_sources=SRCS,
        build_dir=BUILD,
        always=True,
        timescale=("1ns", "1ps"),
        build_args=["--coverage", "--coverage-line", "--coverage-toggle",
                    "--coverage-user"] + _WNOS,
    )
    r.test(
        hdl_toplevel="memory_proxy_model",
        hdl_toplevel_lang="verilog",
        test_module="test_memory_proxy_model",
        test_dir=BUILD,
        plusargs=[f"+verilator+coverage+file+{COV}"],
    )


if __name__ == "__main__":
    main()
