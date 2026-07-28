# SPDX-License-Identifier: Apache-2.0
#
# cocotb testbench for memory_d2d_bridge at the REAL OUTSTANDING_CAP=32.
# Replaces the SV TB whose AXI-R `initial`-loop driver raced under verilator
# --timing (FTP-058 collected 0 D beats) and which ran at CAP=8 (so the
# 32-outstanding REQ was never actually exercised).
#
# Clean coroutine AXI slave (no event-control race): AW/W always ready, B after
# AW, AR always ready, R returns BEAT_PER_LINE beats per accepted AR with a
# proper valid/ready handshake. Decisive experiment for FTP-058/009.
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly

CAP = 32
TIMEOUT = 30
BEAT_PER_LINE = 8


class AxiSlave:
    """Clean AXI slave: instant AW/W/AR ready; B after AW; R = 8 beats/AR."""

    def __init__(self, dut):
        self.dut = dut
        self.ar_q = []
        self.aw_q = []
        self.r_stall = False  # FTP-009: stall R to force a timeout

    async def run(self):
        d = self.dut
        d.axi_aw_ready.value = 1
        d.axi_w_ready.value = 1
        d.axi_ar_ready.value = 1
        cocotb.start_soon(self._collect())
        cocotb.start_soon(self._emit_b())
        cocotb.start_soon(self._emit_r())

    async def _collect(self):
        d = self.dut
        while True:
            await RisingEdge(d.core_clk)
            if d.reset_n.value != 1:
                continue
            if d.axi_ar_valid.value == 1 and d.axi_ar_ready.value == 1:
                self.ar_q.append(int(d.axi_ar_id.value))
            if d.axi_aw_valid.value == 1 and d.axi_aw_ready.value == 1:
                self.aw_q.append(int(d.axi_aw_id.value))

    async def _emit_b(self):
        d = self.dut
        d.axi_b_valid.value = 0
        d.axi_b_resp.value = 0
        d.axi_b_id.value = 0
        while True:
            await RisingEdge(d.core_clk)
            if d.reset_n.value != 1:
                continue
            if self.aw_q:
                d.axi_b_valid.value = 1
                d.axi_b_id.value = self.aw_q[0]
                d.axi_b_resp.value = 0
                # hold until b_ready handshake
                while True:
                    await RisingEdge(d.core_clk)
                    if d.axi_b_ready.value == 1:
                        break
                d.axi_b_valid.value = 0
                self.aw_q.pop(0)

    async def _emit_r(self):
        d = self.dut
        d.axi_r_valid.value = 0
        while True:
            await RisingEdge(d.core_clk)
            if d.reset_n.value != 1:
                continue
            if self.r_stall:
                continue
            if not self.ar_q:
                continue
            ar_id = self.ar_q.pop(0)
            for b in range(BEAT_PER_LINE):
                d.axi_r_valid.value = 1
                d.axi_r_id.value = ar_id
                d.axi_r_data.value = b
                d.axi_r_resp.value = 0
                d.axi_r_last.value = 1 if b == BEAT_PER_LINE - 1 else 0
                while True:
                    await RisingEdge(d.core_clk)
                    if d.axi_r_ready.value == 1:
                        break
            d.axi_r_valid.value = 0


async def reset(dut):
    d = dut
    d.reset_n.value = 0
    d.csr_req_valid.value = 0
    d.csr_req_wr.value = 0
    d.csr_req_addr.value = 0
    d.csr_req_wdata.value = 0
    d.link_state_ready.value = 1
    d.remote_presence_loss.value = 0
    d.proxy_mem_ecc_fatal.value = 0
    d.tl_a_valid.value = 0
    d.tl_a_opcode.value = 0
    d.tl_a_size.value = 0
    d.tl_a_source.value = 0
    d.tl_a_address.value = 0
    d.tl_a_mask.value = 0
    d.tl_a_data.value = 0
    d.tl_a_param.value = 0
    d.tl_a_spike_info_pc.value = 0
    d.tl_a_spike_info_vaddr.value = 0
    d.tl_d_ready.value = 1
    d.axi_b_valid.value = 0
    d.axi_b_resp.value = 0
    d.axi_b_id.value = 0
    d.axi_r_valid.value = 0
    d.axi_r_data.value = 0
    d.axi_r_resp.value = 0
    d.axi_r_last.value = 0
    d.axi_r_id.value = 0
    for _ in range(3):
        await RisingEdge(d.core_clk)
    d.reset_n.value = 1
    await RisingEdge(d.core_clk)


async def csr_wr(dut, addr, data):
    d = dut
    d.csr_req_valid.value = 1
    d.csr_req_wr.value = 1
    d.csr_req_addr.value = addr
    d.csr_req_wdata.value = data
    # two-cycle CSR pulse (mirrors SV TB)
    await RisingEdge(d.core_clk)
    await RisingEdge(d.core_clk)
    d.csr_req_valid.value = 0
    d.csr_req_wr.value = 0


async def send_a(dut, op, src, addr, sz, pc, vaddr):
    """Drive one TileLink A request; return after a_ready handshake."""
    d = dut
    d.tl_a_valid.value = 1
    d.tl_a_opcode.value = op
    d.tl_a_size.value = sz
    d.tl_a_source.value = src
    d.tl_a_address.value = addr
    d.tl_a_mask.value = (1 << 128) - 1 if op == 4 else 0
    d.tl_a_data.value = 0xDEADBEEFDEADBEEFDEADBEEFDEADBEEFDEADBEEFDEADBEEFDEADBEEFDEADBEEF & ((1 << 1024) - 1)
    d.tl_a_param.value = 0
    d.tl_a_spike_info_pc.value = pc
    d.tl_a_spike_info_vaddr.value = vaddr
    cyc = 0
    while True:
        await RisingEdge(d.core_clk)
        if d.tl_a_ready.value == 1:
            break
        cyc += 1
        if cyc > 3000:
            dut._log.error(f"send_a HANG: src={src:#x} tl_a_ready=0 for >3000cyc; "
                           f"link_state_ready={int(d.link_state_ready.value)} "
                           f"axi_ar_valid={int(d.axi_ar_valid.value)} "
                           f"tl_d_valid={int(d.tl_d_valid.value)}")
            break
    d.tl_a_valid.value = 0


@cocotb.test()
async def bridge_cap32_ftp010_013_058_009_056(dut):
    """CAP=32: 32-outstanding, 33rd-backpressure, D-beat return, timeout poison, window-violation."""
    cocotb.start_soon(Clock(dut.core_clk, 10, unit="ns").start())
    slave = AxiSlave(dut)
    cocotb.start_soon(slave.run())

    stats = {"a_acc": 0, "ar_acc": 0, "r_acc": 0, "d_acc": 0, "r_rdy": 0, "ar_v": 0}

    async def monitor():
        while True:
            await RisingEdge(dut.core_clk)
            await ReadOnly()
            if dut.reset_n.value != 1:
                continue
            if dut.tl_a_valid.value == 1 and dut.tl_a_ready.value == 1:
                stats["a_acc"] += 1
            if dut.axi_ar_valid.value == 1:
                stats["ar_v"] += 1
            if dut.axi_ar_valid.value == 1 and dut.axi_ar_ready.value == 1:
                stats["ar_acc"] += 1
            if dut.axi_r_valid.value == 1 and dut.axi_r_ready.value == 1:
                stats["r_acc"] += 1
            if dut.axi_r_ready.value == 1:
                stats["r_rdy"] += 1
            if dut.tl_d_valid.value == 1 and dut.tl_d_ready.value == 1:
                stats["d_acc"] += 1

    cocotb.start_soon(monitor())
    await reset(dut)

    # Window: base=0, limit=0xFFFFFFFF (all in-window); TIMEOUT=30
    await csr_wr(dut, 0x00000, 0x00000000)
    await csr_wr(dut, 0x00004, 0x00000000)
    await csr_wr(dut, 0x00008, 0xFFFFFFFF)
    await csr_wr(dut, 0x00014, TIMEOUT)

    dut._log.info(f"after setup: tl_a_ready={int(dut.tl_a_ready.value)} "
                  f"link_state_ready={int(dut.link_state_ready.value)} "
                  f"reset_n={int(dut.reset_n.value)}")

    errors = []

    # ---- FTP-010: issue CAP=32 outstanding reads ----
    for i in range(CAP):
        await send_a(dut, 0, (i * 0x100 + 1) & 0xFFFF, (i * 0x1000) & 0xFFFFFFFF, 4,
                     0xCAFE0000 + i, 0xBEEF0000 + i)

    # ---- FTP-013: 33rd (CAP+1) request must see tl_a_ready deasserted ----
    d = dut
    d.tl_a_valid.value = 1
    d.tl_a_opcode.value = 0
    d.tl_a_size.value = 4
    d.tl_a_source.value = 0xFFFF
    d.tl_a_address.value = 0x0000CAFE
    d.tl_a_mask.value = 0
    d.tl_a_data.value = 0
    d.tl_a_param.value = 0
    not_ready = 0
    for _ in range(5):
        await RisingEdge(d.core_clk)
        if d.tl_a_ready.value == 0:
            not_ready += 1
    d.tl_a_valid.value = 0
    if not_ready == 0:
        errors.append("FTP-013: tl_a_ready never deasserted on CAP+1-th req")
    else:
        dut._log.info(f"PASS FTP-013: tl_a_ready deasserted (cycs={not_ready})")

    # ---- FTP-058: collect CAP=32 D beats (the decisive check) ----
    collected = 0
    guard = 0
    d.tl_d_ready.value = 1
    while collected < CAP and guard < 3000:
        await RisingEdge(d.core_clk)
        if d.tl_d_valid.value == 1 and d.tl_d_ready.value == 1:
            collected += 1
        guard += 1
    if collected < CAP:
        errors.append(f"FTP-058: collected {collected} D beats, expected {CAP}")
    else:
        dut._log.info(f"PASS FTP-058: collected {collected} D beats")

    # ---- FTP-009: timeout poison (stall R, issue 1 read, expect poison D beat) ----
    slave.r_stall = True
    await send_a(dut, 0, 0x7BEE, 0x0000DEAD, 4, 0xCAFE0009, 0xBEEF0009)
    got_poison = False
    guard = 0
    while guard < (TIMEOUT * 4 + 80) and not got_poison:
        await RisingEdge(d.core_clk)
        if d.tl_d_valid.value == 1 and d.tl_d_ready.value == 1 and d.tl_d_param.value[0] == 1:
            got_poison = True
            if int(d.tl_d_source.value) != 0x7BEE:
                errors.append(f"FTP-060: poison src={int(d.tl_d_source.value):x} != 7BEE")
            else:
                dut._log.info("PASS FTP-060: poison src match")
        guard += 1
    if not got_poison:
        errors.append("FTP-009: no timeout poison D beat")
    else:
        dut._log.info("PASS FTP-009: timeout poison emitted")
    slave.r_stall = False
    # drain any stragglers so the tracker settles
    for _ in range(20):
        await RisingEdge(d.core_clk)

    # ---- FTP-056: window violation -> poison ----
    await csr_wr(dut, 0x00008, 0x00001000)  # WIN_LIMIT=0x1000
    await send_a(dut, 0, 0xA1A1, 0x00002000, 4, 0x00000001, 0x00000002)  # out-of-window
    got_vio = False
    guard = 0
    while guard < 60 and not got_vio:
        await RisingEdge(d.core_clk)
        if (d.tl_d_valid.value == 1 and d.tl_d_ready.value == 1
                and d.tl_d_param.value[0] == 1 and int(d.tl_d_source.value) == 0xA1A1):
            got_vio = True
        guard += 1
    if not got_vio:
        errors.append("FTP-056: no window-violation poison")
    else:
        dut._log.info("PASS FTP-056: window-violation poison emitted")

    dut._log.info(f"STATS: A_accepted={stats['a_acc']} AR_valid_cyc={stats['ar_v']} "
                  f"AR_accepted={stats['ar_acc']} R_accepted={stats['r_acc']} "
                  f"R_ready_cyc={stats['r_rdy']} D_emitted={stats['d_acc']}")
    assert not errors, "BRIDGE FAILURES:\n  " + "\n  ".join(errors)
    dut._log.info(f"BRIDGE CAP=32: ALL PASS (FTP-010/013/058/009/056)")
