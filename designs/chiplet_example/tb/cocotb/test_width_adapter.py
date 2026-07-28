# SPDX-License-Identifier: Apache-2.0
#
# cocotb testbench for width_adapter_1024_128 — replaces the SV TB that raced
# under verilator --timing. Drives the DUT with the canonical verilator --binary
# (NON-timing) backend via cocotb, which has well-defined edge semantics (no
# @(posedge)/#1 sampling race). FTP-008: 1024b -> 8x128b + 128b mask -> 8x16b strb.
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge

MASK128 = (1 << 128) - 1


def _rep(val, width, times):
    out = 0
    for i in range(times):
        out |= val << (width * i)
    return out


async def do_reset(dut):
    dut.rst_n.value = 0
    dut.wr_start.value = 0
    dut.wr_data_1024.value = 0
    dut.wr_mask_128.value = 0
    dut.w_ready_i.value = 1
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def do_burst(dut, data, mask, stall):
    """One 1024b->8x128b burst; check each beat's data/strb/last.

    Stall mode drops w_ready_i on every 4th cycle of a FREE-RUNNING counter
    (unlike the SV TB's `beats % 3 != 0` which deadlocked at beats==3).
    """
    errors = 0
    dut.wr_data_1024.value = data
    dut.wr_mask_128.value = mask
    dut.w_ready_i.value = 1
    dut.wr_start.value = 1
    await RisingEdge(dut.clk)          # DUT latches wr_start / data / mask
    dut.wr_start.value = 0
    beats = 0
    cyc = 0
    while beats < 8 and cyc < 200:
        dut.w_ready_i.value = 0 if (stall and (cyc % 4 == 0)) else 1
        await RisingEdge(dut.clk)
        cyc += 1
        if dut.w_valid_o.value == 1 and dut.w_ready_i.value == 1:
            exp_data = (data >> (128 * beats)) & MASK128
            exp_strb = (mask >> (16 * beats)) & 0xFFFF
            if int(dut.w_data_o.value) != exp_data:
                errors += 1
                dut._log.error(f"beat {beats} data {int(dut.w_data_o.value):x} != {exp_data:x}")
            if int(dut.w_strb_o.value) != exp_strb:
                errors += 1
                dut._log.error(f"beat {beats} strb {int(dut.w_strb_o.value):x} != {exp_strb:x}")
            exp_last = 1 if beats == 7 else 0
            if int(dut.w_last_o.value) != exp_last:
                errors += 1
                dut._log.error(f"beat {beats} last {int(dut.w_last_o.value)} != {exp_last}")
            beats += 1
    if beats != 8:
        errors += 1
        dut._log.error(f"burst incomplete: beats={beats} after {cyc} cyc")
    else:
        dut._log.info(f"burst OK: 8 beats (stall={stall})")
    return errors


@cocotb.test()
async def width_adapter_3patterns(dut):
    """Mirror the original SV TB: all-ones, zero-mask, alternating-mask+stall."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    await do_reset(dut)
    p2 = _rep(int("AAAABBBBCCCCDDDDEEEEFFFF00001111", 16), 128, 8)
    p3 = _rep(int("0123456789ABCDEFFEDCBA9876543210", 16), 128, 8)
    errs = 0
    errs += await do_burst(dut, (1 << 1024) - 1, (1 << 128) - 1, stall=False)
    errs += await do_burst(dut, p2, 0, stall=False)
    errs += await do_burst(dut, p3, _rep(0xA5A5, 16, 8), stall=True)
    assert errs == 0, f"{errs} width_adapter errors"
