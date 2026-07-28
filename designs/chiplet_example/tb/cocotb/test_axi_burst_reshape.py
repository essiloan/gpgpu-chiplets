# SPDX-License-Identifier: Apache-2.0
#
# cocotb testbench for axi_burst_reshape — replaces the SV TB whose `g<50`/
# `g<100` guard loops bailed without printing PASS/FAIL when the handshake
# didn't complete within the limit. This version drives both the write FSM
# (8x128b -> 1x1024b) and read FSM (1x1024b -> 8x128b) to completion with
# bounded timeouts that always emit a real verdict.
#
# FTP-027 / FTP-032 coverage:
#   - Write direction: bridge AW + 8 W beats -> VIP AW (len=0,size=7) +
#     VIP W (1024b) -> VIP B -> bridge B
#   - Read direction: bridge AR -> VIP AR (len=0,size=7) -> VIP R (1024b) ->
#     bridge 8x R beats with r_last on beat 7
#   - Burst contract checks: VIP aw_len==0, aw_size==7, ar_len==0, ar_size==7
#   - Decoded address pass-through (decoded_aw_addr_in / decoded_ar_addr_in)
#   - W beat reassembly correctness (8x128b -> 1024b, byte-strb 16b*8 -> 128b)
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

MASK128 = (1 << 128) - 1
MASK1024 = (1 << 1024) - 1


async def do_reset(dut):
    dut.rst_n.value = 0
    # bridge side
    dut.b_aw_valid.value = 0
    dut.b_aw_addr.value = 0
    dut.b_aw_id.value = 0
    dut.b_aw_burst.value = 0
    dut.b_w_valid.value = 0
    dut.b_w_data.value = 0
    dut.b_w_strb.value = 0
    dut.b_w_last.value = 0
    dut.b_b_ready.value = 1
    dut.b_ar_valid.value = 0
    dut.b_ar_addr.value = 0
    dut.b_ar_id.value = 0
    dut.b_ar_burst.value = 0
    dut.b_r_ready.value = 1
    # VIP side (we model the VIP as immediately ready + drive B/R when asked)
    dut.v_aw_ready.value = 1
    dut.v_w_ready.value = 1
    dut.v_b_valid.value = 0
    dut.v_b_resp.value = 0
    dut.v_b_id.value = 0
    dut.v_ar_ready.value = 1
    dut.v_r_valid.value = 0
    dut.v_r_data.value = 0
    dut.v_r_resp.value = 0
    dut.v_r_last.value = 0
    dut.v_r_id.value = 0
    dut.decoded_aw_addr_in.value = 0
    dut.decoded_ar_addr_in.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def await_handshake(dut, valid_sig, ready_sig, *, drive_ready=True, timeout=100):
    """Wait for valid && ready handshake, or timeout. Returns True on handshake."""
    for _ in range(timeout):
        if drive_ready:
            ready_sig.value = 1
        if valid_sig.value == 1 and ready_sig.value == 1:
            return True
        await RisingEdge(dut.clk)
    return False


async def do_write_burst(dut, aw_addr, aw_id, aw_burst, decoded_aw, beats):
    """Drive one 8-beat write burst through the bridge side and model the VIP.

    Returns (errors, info_dict)."""
    errors = []
    info = {}

    dut.decoded_aw_addr_in.value = decoded_aw
    # Bridge AW
    dut.b_aw_valid.value = 1
    dut.b_aw_addr.value = aw_addr
    dut.b_aw_id.value = aw_id
    dut.b_aw_burst.value = aw_burst
    # AW handshake
    got = await await_handshake(dut, dut.b_aw_valid, dut.b_aw_ready, drive_ready=False)
    if not got:
        errors.append("b_aw handshake timeout")
        dut.b_aw_valid.value = 0
        return errors, info
    await RisingEdge(dut.clk)
    dut.b_aw_valid.value = 0

    # Bridge W beats (8 beats, last on beat 7). AXI driver pattern: drive data,
    # hold until the rising edge where both valid && ready are sampled, then
    # advance. Cocotb non-timing mode samples at the clock edge; we must keep
    # b_w_data stable across that edge.
    dut.b_w_valid.value = 1
    for i in range(8):
        dut.b_w_data.value = beats[i]
        dut.b_w_strb.value = 0xFFFF
        dut.b_w_last.value = 1 if i == 7 else 0
        # Wait for the handshake edge (valid && ready both high at a posedge).
        handshake_done = False
        for _ in range(100):
            await RisingEdge(dut.clk)
            # After this edge: if at the edge just before, valid && ready were
            # both high, the DUT has now consumed this beat. Cocotb reads
            # settle within the edge; we sample readiness here.
            if dut.b_w_ready.value == 1 and dut.b_w_valid.value == 1:
                # Confirm by checking wbeat advanced / state moved; the safest
                # approach: this beat was consumed on the edge we just passed.
                handshake_done = True
                break
        if not handshake_done:
            errors.append(f"b_w beat {i} handshake timeout")
            break
    dut.b_w_valid.value = 0

    # VIP should assert v_aw_valid (len=0, size=7, addr=decoded_aw)
    vaw_ok = await await_handshake(dut, dut.v_aw_valid, dut.v_aw_ready, drive_ready=True)
    if not vaw_ok:
        errors.append("v_aw never valid")
    else:
        v_aw_len = int(dut.v_aw_len.value)
        v_aw_size = int(dut.v_aw_size.value)
        v_aw_addr = int(dut.v_aw_addr.value)
        v_aw_id = int(dut.v_aw_id.value)
        info["v_aw"] = {"len": v_aw_len, "size": v_aw_size, "addr": v_aw_addr, "id": v_aw_id}
        if v_aw_len != 0:
            errors.append(f"v_aw_len={v_aw_len} != 0 (CON-02 burst contract)")
        if v_aw_size != 7:
            errors.append(f"v_aw_size={v_aw_size} != 7 (CON-02 burst contract)")
        if v_aw_addr != decoded_aw:
            errors.append(f"v_aw_addr={v_aw_addr:#x} != decoded_aw={decoded_aw:#x}")
        await RisingEdge(dut.clk)

    # VIP W (1x1024b)
    expected_1024 = 0
    for i in range(8):
        expected_1024 |= (beats[i] & MASK128) << (128 * i)
    vw_ok = await await_handshake(dut, dut.v_w_valid, dut.v_w_ready, drive_ready=True)
    if not vw_ok:
        errors.append("v_w never valid")
    else:
        v_w_data = int(dut.v_w_data.value)
        v_w_strb = int(dut.v_w_strb.value)
        info["v_w"] = {"data_top32": (v_w_data >> 992) & 0xFFFFFFFF, "strb_top16": (v_w_strb >> 112) & 0xFFFF}
        if v_w_data != expected_1024:
            errors.append("v_w_data mismatch (8x128b reassembly)")
            for dbg_i in range(8):
                act_slice = (v_w_data >> (128 * dbg_i)) & MASK128
                exp_slice = (expected_1024 >> (128 * dbg_i)) & MASK128
                if act_slice != exp_slice:
                    errors.append(
                        f"  w beat {dbg_i}: exp={exp_slice:032x} act={act_slice:032x}"
                    )
        # strb: each 16b beat-strb maps to a 128b strb slot; full 0xFFFF*8 -> 128'hFF..FF
        expected_strb = (1 << 128) - 1
        if v_w_strb != expected_strb:
            errors.append(f"v_w_strb={v_w_strb:#x} != expected all-ones")
        await RisingEdge(dut.clk)

    # VIP B -> bridge B
    dut.v_b_valid.value = 1
    dut.v_b_id.value = aw_id
    dut.v_b_resp.value = 0  # OKAY
    # wait for b_b_ready (DUT sets v_b_ready=1 always, then b_b_valid pulses)
    for _ in range(50):
        if dut.b_b_valid.value == 1 and dut.b_b_ready.value == 1:
            break
        await RisingEdge(dut.clk)
    if dut.b_b_valid.value != 1:
        errors.append("b_b_valid never pulsed after VIP B")
    else:
        b_b_id = int(dut.b_b_id.value)
        if b_b_id != aw_id:
            errors.append(f"b_b_id={b_b_id} != aw_id={aw_id}")
    await RisingEdge(dut.clk)
    dut.v_b_valid.value = 0

    return errors, info


async def do_read_burst(dut, ar_addr, ar_id, ar_burst, decoded_ar, vip_r_data_1024):
    """Drive one read burst through the bridge AR path; model VIP returning 1x1024b.

    Returns (errors, beats_seen)."""
    errors = []
    info = {}

    dut.decoded_ar_addr_in.value = decoded_ar
    dut.b_ar_valid.value = 1
    dut.b_ar_addr.value = ar_addr
    dut.b_ar_id.value = ar_id
    dut.b_ar_burst.value = ar_burst
    bar_ok = await await_handshake(dut, dut.b_ar_valid, dut.b_ar_ready, drive_ready=False)
    if not bar_ok:
        errors.append("b_ar handshake timeout")
        dut.b_ar_valid.value = 0
        return errors, info
    await RisingEdge(dut.clk)
    dut.b_ar_valid.value = 0

    # VIP AR (len=0, size=7)
    var_ok = await await_handshake(dut, dut.v_ar_valid, dut.v_ar_ready, drive_ready=True)
    if not var_ok:
        errors.append("v_ar never valid")
    else:
        v_ar_len = int(dut.v_ar_len.value)
        v_ar_size = int(dut.v_ar_size.value)
        v_ar_addr = int(dut.v_ar_addr.value)
        v_ar_id = int(dut.v_ar_id.value)
        info["v_ar"] = {"len": v_ar_len, "size": v_ar_size, "addr": v_ar_addr, "id": v_ar_id}
        if v_ar_len != 0:
            errors.append(f"v_ar_len={v_ar_len} != 0")
        if v_ar_size != 7:
            errors.append(f"v_ar_size={v_ar_size} != 7")
        if v_ar_addr != decoded_ar:
            errors.append(f"v_ar_addr={v_ar_addr:#x} != decoded_ar={decoded_ar:#x}")
        await RisingEdge(dut.clk)

    # VIP returns 1x1024b single beat
    dut.v_r_valid.value = 1
    dut.v_r_data.value = vip_r_data_1024
    dut.v_r_last.value = 1
    dut.v_r_id.value = ar_id
    dut.v_r_resp.value = 0
    # wait for v_r_ready && v_r_valid
    for _ in range(50):
        if dut.v_r_valid.value == 1 and dut.v_r_ready.value == 1:
            break
        await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.v_r_valid.value = 0

    # Bridge emits 8x128b
    beats_seen = []
    for _ in range(100):
        if dut.b_r_valid.value == 1 and dut.b_r_ready.value == 1:
            beats_seen.append(int(dut.b_r_data.value))
            if dut.b_r_last.value == 1:
                # this is beat 7
                if len(beats_seen) != 8:
                    errors.append(f"r_last on beat {len(beats_seen)} (expected 8)")
                break
        await RisingEdge(dut.clk)

    if len(beats_seen) != 8:
        errors.append(f"only saw {len(beats_seen)} read beats (expected 8)")
    else:
        # check reassembly: each 128b slice of the 1024b VIP R must match
        for i in range(8):
            exp = (vip_r_data_1024 >> (128 * i)) & MASK128
            if beats_seen[i] != exp:
                errors.append(f"r beat {i} data mismatch")
                break
    return errors, info


@cocotb.test()
async def axi_burst_reshape_write_read(dut):
    """Drive the write FSM (8 beats -> 1x1024b) and read FSM (1x1024b -> 8 beats)
    to completion with bounded timeouts that always print PASS/FAIL."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await do_reset(dut)

    errors = []

    # ---- WRITE burst 1 ----
    beats1 = [(0xAAAA_0000_0000_0000_0000_0000_0000_0000 + i) for i in range(8)]
    err1, info1 = await do_write_burst(
        dut, aw_addr=0x0000_0000_DEAD, aw_id=0x5A, aw_burst=0b01,
        decoded_aw=0x0ABC_DEF0, beats=beats1
    )
    errors.extend(err1)
    if not err1:
        dut._log.info(f"WRITE1 OK: VIP AW={info1.get('v_aw')}, VIP W={info1.get('v_w')}")
    else:
        for e in err1:
            dut._log.error(f"WRITE1: {e}")

    # ---- WRITE burst 2 (different pattern, exercises wbuf reassembly) ----
    beats2 = [((0xBEEF << 112) | (i << 8) | 0xF7) for i in range(8)]
    err2, info2 = await do_write_burst(
        dut, aw_addr=0x0000_0000_CAFE, aw_id=0x3C, aw_burst=0b01,
        decoded_aw=0x0123_4567, beats=beats2
    )
    errors.extend(err2)
    if not err2:
        dut._log.info(f"WRITE2 OK: VIP AW={info2.get('v_aw')}")
    else:
        for e in err2:
            dut._log.error(f"WRITE2: {e}")

    # ---- READ burst 1 ----
    vip_r = 0
    for i in range(8):
        vip_r |= (0xBEEF_0000_0000_0000_0000_0000_0000_0001 + i) << (128 * i)
    err3, info3 = await do_read_burst(
        dut, ar_addr=0x0000_0000_BEEF, ar_id=0x3C, ar_burst=0b01,
        decoded_ar=0x0123_4567, vip_r_data_1024=vip_r
    )
    errors.extend(err3)
    if not err3:
        dut._log.info(f"READ1 OK: VIP AR={info3.get('v_ar')}, 8 beats reassembled")
    else:
        for e in err3:
            dut._log.error(f"READ1: {e}")

    # ---- READ burst 2 (zero data — exercises toggle on rbuf) ----
    err4, _ = await do_read_burst(
        dut, ar_addr=0x0000_0000_0000, ar_id=0x5A, ar_burst=0b01,
        decoded_ar=0x0000_0000, vip_r_data_1024=0
    )
    errors.extend(err4)
    if not err4:
        dut._log.info("READ2 OK: zero-data 1024b -> 8x zero beats")
    else:
        for e in err4:
            dut._log.error(f"READ2: {e}")

    if errors:
        dut._log.error(f"TB_AXI_BURST_RESHAPE: FAIL ({len(errors)} errors)")
    else:
        dut._log.info("TB_AXI_BURST_RESHAPE: PASS (2 write + 2 read bursts, all handshakes clean)")
    assert not errors, f"{len(errors)} axi_burst_reshape errors"
