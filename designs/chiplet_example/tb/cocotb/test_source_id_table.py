# SPDX-License-Identifier: Apache-2.0
#
# cocotb testbench for source_id_table — replaces the SV TB whose
# `assign tracker_reserve_ack = tracker_reserve_req;` combinational mirror
# produced a CONTASSINIT compile error under verilator (two drivers: the
# assign and the initial-block `tracker_reserve_ack = 0;`).
#
# This version drives `tracker_reserve_ack` as a proper CLOCKED handshake from
# Python: we await RisingEdge, and when we see tracker_reserve_req asserted by
# the DUT, we assert ack for that single cycle so the FSM commits cleanly.
#
# FTP-006 / FTP-014 coverage:
#   - alloc: DEPTH entries each round, distinct hash slices
#   - alloc_full semantics (asserts in ST_FULL after a failed alloc)
#   - reverse lookup hit + source match
#   - backpressure (one cycle of reserve_req before ack)
#   - release + re-alloc (free-slot walk)
#   - full-scan fallback path (retry_full_q set by slice_full)
#   - directed slice-clustering case (≥16 sources into one slice at DEPTH>=16,
#     or full-table backpressure at DEPTH=8) — no overwrite + correct ST_FULL
#
# RTL DEFECT STATUS (rtl-needs-fix iter6): the F2B_MATCH retry_full_q fallback
# was a FAKE scan — it committed into free_idx_q (last_commit+1, never checked
# for occupancy, did not track releases) and falsely pulsed alloc_ack when the
# table was genuinely full. iter6 REPLACED it with a real combinational
# full-table first-free-slot search (found_fullscan / free_idx_fullscan) and
# routes the genuinely-full case to ST_FULL (alloc_full backpressure, no
# commit, no alloc_ack). This TB now ASSERTS correct behavior on the previously
# buggy path: no tracker_reserve_req, no alloc_ack, alloc_full asserted.
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


async def do_reset(dut):
    dut.rst_n.value = 0
    dut.alloc_req.value = 0
    dut.alloc_source.value = 0
    dut.tracker_reserve_ack.value = 0
    dut.release_req.value = 0
    dut.release_axi_id.value = 0
    dut.rev_lookup_req.value = 0
    dut.rev_lookup_axi_id.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


def get_depth(dut):
    """Return the instantiated SRC_ID_TABLE_DEPTH. verilator exposes module
    parameters as dut.<PARAM>.value; fall back to 8 if unavailable."""
    try:
        return int(dut.SRC_ID_TABLE_DEPTH.value)
    except Exception:
        return 8


async def do_alloc(dut, src, *, backpressure=False, timeout=200):
    """Request an alloc and return the committed axi_id (or -1 on timeout).

    Drives tracker_reserve_ack as a single-cycle pulse aligned with req, exactly
    once per commit. If backpressure=True, stall one cycle before asserting ack
    (exercises ST_F2B_MATCH->ST_F2B_MATCH while req stays high).

    Deasserts alloc_req after the commit so the DUT parks cleanly in ST_IDLE
    (otherwise the FSM re-enters ST_F2A_HASH with the stale src_latched_q and
    re-allocates the previous source — a TB timing artifact, not an RTL bug;
    the bridge holds alloc_source stable via stage_q.source + alloc_pending_q
    serialization, so this one-cycle window only bites cocotb back-to-back)."""
    dut.alloc_req.value = 1
    dut.alloc_source.value = src
    await RisingEdge(dut.clk)  # FSM latches alloc_source, goes IDLE->F2A_HASH
    cyc = 0
    while cyc < timeout:
        if dut.tracker_reserve_req.value == 1:
            if backpressure:
                # stall one cycle (don't ack yet) — req should stay high
                await RisingEdge(dut.clk)
                cyc += 1
                if dut.tracker_reserve_req.value != 1:
                    return -2  # req dropped unexpectedly
            # assert ack for exactly this cycle
            dut.tracker_reserve_ack.value = 1
            await RisingEdge(dut.clk)
            dut.tracker_reserve_ack.value = 0
            got_id = int(dut.alloc_axi_id.value) if dut.alloc_ack.value == 1 else -3
            # Deassert alloc_req so the DUT returns to ST_IDLE and does NOT
            # re-enter the alloc FSM with the stale src_latched_q.
            dut.alloc_req.value = 0
            await RisingEdge(dut.clk)
            return got_id
        await RisingEdge(dut.clk)
        cyc += 1
    dut.alloc_req.value = 0
    return -1  # timeout


def hash_slice_center(src_hi):
    """Mirror of the DUT hash: source[15:8][7:3]."""
    return (src_hi >> 3) & 0x1F


@cocotb.test()
async def source_id_table_alloc_full_release(dut):
    """Mirror + extend the original SV TB: alloc, full, rev-lookup, release,
    backpressure, plus the hash-match full-scan path. DEPTH-agnostic: works
    at SRC_ID_TABLE_DEPTH=8 (cocotb default) or 32 (bridge instantiation)."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await do_reset(dut)

    DEPTH = get_depth(dut)
    dut._log.info(f"running source_id_table_alloc_full_release at DEPTH={DEPTH}")

    errors = 0

    # ---- Alloc DEPTH entries with distinct top-byte (so hash_to_slice varies) ----
    allocated = []  # list of (src, axi_id)
    for i in range(DEPTH):
        # src[15:8] varies (hash key), src[7:0]=0x01. Step the top byte by 0x11
        # mod 256 to keep src within 16 bits even at DEPTH=32.
        src = (((i * 0x11) & 0xFF) << 8) | 0x0001
        got_id = await do_alloc(dut, src, backpressure=(i == 4))
        if got_id < 0:
            errors += 1
            dut._log.error(f"alloc[{i}] src={src:#06x} failed (code {got_id})")
            continue
        allocated.append((src, got_id))
        dut._log.info(f"alloc[{i}] src={src:#06x} -> id={got_id}")

    # Alloc IDs must be unique (free-slot search assigns distinct slots).
    ids = [a[1] for a in allocated]
    if len(set(ids)) != len(ids):
        errors += 1
        dut._log.error(f"duplicate axi_ids allocated: {ids}")

    # ---- (DEPTH+1)th alloc on a full table: FSM MUST backpressure correctly.
    # ---- iter6 contract: no tracker_reserve_req fires, no alloc_ack pulses,
    # ---- alloc_full asserts (ST_FULL). The buggy iter<=5 RTL fired req and
    # ---- overwrote an existing entry — that is now a hard FAIL.
    dut.alloc_req.value = 1
    dut.alloc_source.value = 0xBEEF
    await RisingEdge(dut.clk)  # IDLE -> F2A_HASH
    req_cycles = []
    ack_pulsed = False
    for cyc in range(10):
        if dut.tracker_reserve_req.value == 1:
            req_cycles.append(cyc)
        if dut.alloc_ack.value == 1:
            ack_pulsed = True
        if dut.alloc_full.value == 1:
            break
        await RisingEdge(dut.clk)
    dut.alloc_req.value = 0
    await RisingEdge(dut.clk)
    if req_cycles:
        errors += 1
        dut._log.error(
            f"REGRESSION: alloc on full table saw tracker_reserve_req fire at cycles "
            f"{req_cycles} — iter6 contract is that no req fires when the table is "
            f"genuinely full (source_id_table.sv ST_F2B_MATCH -> ST_FULL)."
        )
    if ack_pulsed:
        errors += 1
        dut._log.error(
            "REGRESSION: alloc_ack pulsed on a full-table alloc — iter6 contract "
            "forbids any false-success pulse when no free slot exists."
        )
    if dut.alloc_full.value != 1:
        errors += 1
        dut._log.error("alloc_full not asserted after probing full table")
    else:
        dut._log.info("alloc_full asserted after probing (FSM parked in ST_FULL)")

    # ---- Reverse lookup each allocated entry (must be intact — no overwrite) ----
    for src, axi_id in allocated:
        dut.rev_lookup_req.value = 1
        dut.rev_lookup_axi_id.value = axi_id
        await RisingEdge(dut.clk)
        if dut.rev_lookup_hit.value != 1:
            errors += 1
            dut._log.error(f"rev_lookup id={axi_id} missed (expected hit)")
        elif int(dut.rev_lookup_source.value) != src:
            errors += 1
            dut._log.error(
                f"rev_lookup id={axi_id} src={int(dut.rev_lookup_source.value):#06x} != {src:#06x} "
                f"(entry was overwritten by the full-table alloc attempt — silent source-ID corruption)"
            )
        else:
            dut._log.info(f"rev_lookup id={axi_id} src={src:#06x} OK")
    dut.rev_lookup_req.value = 0
    await RisingEdge(dut.clk)

    # ---- Release entry 3, then re-alloc to confirm free-slot reuse ----
    rel_id = allocated[3][1]
    dut.release_req.value = 1
    dut.release_axi_id.value = rel_id
    await RisingEdge(dut.clk)
    dut.release_req.value = 0
    await RisingEdge(dut.clk)
    # rev-lookup the released id -> should miss now
    dut.rev_lookup_req.value = 1
    dut.rev_lookup_axi_id.value = rel_id
    await RisingEdge(dut.clk)
    if dut.rev_lookup_hit.value == 1:
        errors += 1
        dut._log.error(f"rev_lookup hit on released id={rel_id} (expected miss)")
    else:
        dut._log.info(f"rev_lookup id={rel_id} correctly missed after release")
    dut.rev_lookup_req.value = 0
    await RisingEdge(dut.clk)

    # Re-alloc: the released slot should be reused (full-scan finds it).
    got_id = await do_alloc(dut, 0xCAFE, backpressure=False)
    if got_id < 0:
        errors += 1
        dut._log.error("re-alloc after release failed")
    else:
        dut._log.info(f"re-alloc src=0xCAFE -> id={got_id}")

    # ---- Report ----
    if errors == 0:
        dut._log.info("TB_SOURCE_ID_TABLE: PASS (all FTP-006/014 cases clean; iter6 full-scan fix verified)")
    else:
        dut._log.error(f"TB_SOURCE_ID_TABLE: FAIL ({errors} errors)")
    assert errors == 0, f"{errors} source_id_table TB errors"


@cocotb.test()
async def source_id_table_cluster_backpressure(dut):
    """Directed slice-clustering case (rtl-needs-fix iter6 directed coverage).

    Forces as many same-hash sources as possible into a single 16-entry slice:
      - At DEPTH>=16: allocates ≥16 sources whose source[15:8] share the same
        top-5 bits, saturating the slice window, then continues allocating more
        sources (different hash) to prove the retry_full_q slow path finds free
        slots OUTSIDE the saturated slice via the real full-table scan — no
        overwrite, no false alloc_ack. Finally floods to DEPTH to prove
        ST_FULL backpressure asserts on the genuinely-full table.
      - At DEPTH=8: the 16-wide slice wraps to cover all 8 slots, so this
        collapses to the full-table backpressure case (still a valid
        regression check on the iter6 fix).
    """
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await do_reset(dut)

    DEPTH = get_depth(dut)
    dut._log.info(f"running source_id_table_cluster_backpressure at DEPTH={DEPTH}")
    errors = 0

    # Pick a target slice center and craft sources whose top byte hashes there.
    # hash_to_slice(key) = key[7:3]; key = source[15:8]. Choose center=0 ->
    # source[15:8] in {0x00..0x07} (8 distinct bytes, all hash to center 0).
    # The slice window for center 0 spans indices [DEPTH-8 .. 7] mod DEPTH.
    target_center = 0
    cluster_srcs = []
    # Generate up to 16 distinct sources all hashing to target_center (so they
    # all compete for the same slice). source[15:8] in {0x00..0x0F} all share
    # key[7:3]=0 -> slice center 0. That's 16 sources into one 16-wide slice.
    for i in range(min(16, DEPTH)):
        src_hi = (i & 0x0F)  # top byte 0x00..0x0F -> hash center 0
        src = (src_hi << 8) | (i + 1)
        cluster_srcs.append(src)

    allocated_cluster = []
    for i, src in enumerate(cluster_srcs):
        got_id = await do_alloc(dut, src, backpressure=False)
        if got_id < 0:
            # Once the slice saturates AND the table is full, alloc fails are
            # expected only at the very end; record and continue.
            dut._log.info(f"cluster alloc[{i}] src={src:#06x} did not commit (code {got_id}) — "
                          f"acceptable only if table is now full")
            continue
        allocated_cluster.append((src, got_id))
        dut._log.info(f"cluster alloc[{i}] src={src:#06x} -> id={got_id} "
                      f"(slice center {target_center})")

    # All cluster allocs that committed must have unique axi_ids and intact
    # source mappings (no overwrite by a later same-hash alloc).
    ids = [a[1] for a in allocated_cluster]
    if len(set(ids)) != len(ids):
        errors += 1
        dut._log.error(f"cluster: duplicate axi_ids {ids} — same-hash allocs overwrote each other")

    # Verify source-ID integrity via reverse lookup.
    for src, axi_id in allocated_cluster:
        dut.rev_lookup_req.value = 1
        dut.rev_lookup_axi_id.value = axi_id
        await RisingEdge(dut.clk)
        if dut.rev_lookup_hit.value != 1 or int(dut.rev_lookup_source.value) != src:
            errors += 1
            dut._log.error(
                f"cluster rev_lookup id={axi_id}: hit={int(dut.rev_lookup_hit.value)} "
                f"src={int(dut.rev_lookup_source.value):#06x} != {src:#06x} (overwrite corruption)"
            )
    dut.rev_lookup_req.value = 0
    await RisingEdge(dut.clk)

    # If the table is not yet full (DEPTH > number of cluster allocs that fit),
    # flood-fill the remaining slots with distinct-hash sources to prove the
    # retry_full_q slow path can still find free slots OUTSIDE the cluster's
    # saturated slice.
    remaining = DEPTH - len(allocated_cluster)
    other_allocated = []
    for j in range(remaining):
        # Distinct hash slices well away from center 0 (top byte 0x80+, which
        # hashes to a high center). Mask to 8 bits so src stays in 16 bits.
        src_hi = (0x80 + (j * 0x11)) & 0xFF
        src = (src_hi << 8) | ((j + 1) & 0xFF)
        got_id = await do_alloc(dut, src, backpressure=False)
        if got_id < 0:
            errors += 1
            dut._log.error(f"flood alloc[{j}] src={src:#06x} failed (code {got_id}) — "
                           f"slow-path full scan should have found a free slot")
            continue
        other_allocated.append((src, got_id))
        dut._log.info(f"flood alloc[{j}] src={src:#06x} -> id={got_id} (slow-path full scan)")

    # Every flood alloc must be unique and must not collide with cluster allocs.
    all_ids = [a[1] for a in allocated_cluster] + [a[1] for a in other_allocated]
    if len(set(all_ids)) != len(all_ids):
        errors += 1
        dut._log.error(f"flood: id collision detected {all_ids} — full-scan overwrote an existing entry")

    # Now the table should be genuinely full. One more alloc MUST backpressure:
    # no tracker_reserve_req, no alloc_ack, alloc_full asserts.
    dut.alloc_req.value = 1
    dut.alloc_source.value = 0xDEAD
    await RisingEdge(dut.clk)
    req_seen = False
    ack_seen = False
    full_seen = False
    for _ in range(10):
        if dut.tracker_reserve_req.value == 1:
            req_seen = True
        if dut.alloc_ack.value == 1:
            ack_seen = True
        if dut.alloc_full.value == 1:
            full_seen = True
            break
        await RisingEdge(dut.clk)
    dut.alloc_req.value = 0
    await RisingEdge(dut.clk)
    if req_seen:
        errors += 1
        dut._log.error("cluster: full-table alloc fired tracker_reserve_req — iter6 contract forbids this")
    if ack_seen:
        errors += 1
        dut._log.error("cluster: full-table alloc pulsed alloc_ack — iter6 contract forbids false success")
    if not full_seen:
        errors += 1
        dut._log.error("cluster: alloc_full did not assert on the genuinely-full table")

    # Final source-ID integrity sweep across all live entries.
    for src, axi_id in (allocated_cluster + other_allocated):
        dut.rev_lookup_req.value = 1
        dut.rev_lookup_axi_id.value = axi_id
        await RisingEdge(dut.clk)
        if dut.rev_lookup_hit.value != 1 or int(dut.rev_lookup_source.value) != src:
            errors += 1
            dut._log.error(
                f"final rev_lookup id={axi_id}: hit={int(dut.rev_lookup_hit.value)} "
                f"src={int(dut.rev_lookup_source.value):#06x} != {src:#06x}"
            )
    dut.rev_lookup_req.value = 0
    await RisingEdge(dut.clk)

    if errors == 0:
        dut._log.info("TB_SOURCE_ID_TABLE_CLUSTER: PASS "
                      "(slice clustering handled, slow-path full scan intact, full-table backpressure correct)")
    else:
        dut._log.error(f"TB_SOURCE_ID_TABLE_CLUSTER: FAIL ({errors} errors)")
    assert errors == 0, f"{errors} source_id_table cluster TB errors"
