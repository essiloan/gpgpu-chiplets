---
title: "M14 dram_stack_controller — Verification"
module_id: M14
status: complete
revision: "mas-v6-g3-fix-round-c3b-2026-07-12-thermal-cumulative-l2-residency-rc11"
---

# M14 dram_stack_controller — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m14_32ctx_no_starvation_1 | RR + bounded FP: no context starves | REQ-M14-F02 |
| assert_m14_ecc_correctable_logged_2 | single-bit ECC corrected + logged; ecc_status slice = 01 (CE) | REQ-M14-F03 (SYS-062) |
| assert_m14_ecc_uncorrectable_fault_3 | double-bit ECC raises first-fault + poison; ecc_status slice = 10 (UCE) | REQ-M14-F03 |
| assert_m14_refresh_bounded_4 | per-bank refresh ≤ 7.8 µs interval | REQ-M14-F02 (SYS-030) |
| assert_m14_thermal_throttle_5 | throttle level transitions at 85/95 °C thresholds; 5 dies × 8-bit signed. **Round C2 (RVC-08): the previously-overloaded `THROTTLE_L2_FATAL` state is split into `THROTTLE_L2_ACTIVE` (recoverable; `thermal_throttle_o=level 2`, `thermal_fatal_o=0`) and `THERMAL_FATAL_LATCHED` (latched; `thermal_fatal_o=1`); the level-transition contract (85→warn, 95→throttle, persist>10k cyc→fatal) still holds, now with two disjoint states.** | REQ-M14-F05 |
| assert_m14_reset_drains_32ctx_6 | reset drains all 32 contexts or timeout-poisons | REQ-M14-F04 (SYS-015) |
| assert_m14_bisr_reload_on_init_7 | mem_init triggers BISR + repair | REQ-M14-F06 (SYS-058) |
| assert_m14_dram_init_done_monotonic_8 | dram_init_done_o sticky after first assert | REQ-M14-F06 |
| assert_m14_dram_init_fail_path_9 | BIST_FAIL reachable; latches fail_code + first_fault; only POR clears | REQ-M14-F06 |
| assert_m14_wr_addr_canonical_10 | addr[47:30] != 0 → first_fault + abort; no alias | REQ-M14-F07 (SYS-024) |
| assert_m14_wr_wbeats_progress_11 | W-beats progress guaranteed or AW dropped + first_fault (no stuck W) | REQ-M14-F07 |
| assert_m14_wr_cmd_progress_12 | TSV write cmd accepted within window or first_fault | REQ-M14-F07 |
| assert_m14_wr_completion_by_tag_13 | AXI B emitted only after wr_rsp_valid with matching wr_rsp_tag (no speculation) | REQ-M14-F07 (SYS-024) |
| assert_m14_wr_poison_propagates_14 | wr_rsp_poison or wr_rsp_code==SLVERR → AXI B SLVERR + first_fault | REQ-M14-F03/F07 |
| assert_m14_wr_b_only_after_wr_rsp_15 | no edge from AW_ACCEPT/W_BEATS/WR_ISSUE to B_EMIT in write_completion FSM | REQ-M14-F07 |
| assert_m14_ecc_encode_16 | SECDED encode produces 9 check bits per 128-bit slice | REQ-M14-F03 |
| assert_m14_wr_rsp_timeout_17 | wr_rsp_timeout (4096c) raises first_fault; no fabricated B | REQ-M14-F07 |
| assert_m14_ecc_status_width_18 | ecc_status is 16 bits; 8 slices × 2 bits encoding {clean,CE,UCE,reserved} | REQ-M14-F03 (H-03) |
| assert_m14_thermal_width_19 | thermal is 40 bits; 5 dies × 8-bit signed Celsius; die map matches manifest | REQ-M14-F05 (M-01) |
| assert_m14_dram_init_entry_1 | dram_init FSM enters BISR on por_n deassert + clk_mem alive | REQ-M14-F06 |
| **assert_m14_awready_low_at_8w_full_20** | **RVB-01: when w_pending_count==8 (all W contexts occupied), s_axi_awready==0; no 9th AW is accepted until a W context frees (next B_EMIT)** | **REQ-M14-F08** |
| **assert_m14_no_completion_lost_21** | **RVB-01: every accepted AW (s_axi_awvalid & s_axi_awready at capture) eventually produces exactly one AXI B beat (by tag); no accepted AW is silently dropped, duplicated, or left without a B response within WR_RSP_TIMEOUT_CYCLES (or first_fault raised)** | **REQ-M14-F08** |
| **assert_m14_tag_b_one_to_one_22** | **RVB-01: wr_rsp_tag ↔ AXI BID one-to-one: each accepted AW has exactly one assigned cmd_tag, receives exactly one matching wr_rsp, and emits exactly one AXI B with BID=tag; no tag reuse while in-flight** | **REQ-M14-F08** |
| **assert_m14_8w_backpressure_deadlock_free_23** | **RVB-01: under sustained 9th-AW pressure (M10 issuing AW continuously while w_pending_count==8), every W context drains within WR_RSP_TIMEOUT_CYCLES; w_pending_count returns below 8 in bounded time; s_axi_awready eventually re-asserts (no permanent stall)** | **REQ-M14-F08** |
| **assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24** | **RVC-08**: the two post-split thermal states are observable via disjoint output combinations: in `THROTTLE_L2_ACTIVE` (recoverable throttle, entered at max_die_temp>=95 °C) the FSM drives `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`, and it can transition to WARN_L1 on max_die_temp<85 °C sustained 100_000 cycles (recovery — latch never asserted). In `THERMAL_FATAL_LATCHED` (entered after >THERMAL_FATAL_PERSIST_CYCLES=10_000 cycles of persistent >=95 °C while in THROTTLE_L2_ACTIVE) the FSM drives `thermal_fatal_o=1` (latched), and no temperature recovery (max_die_temp<85 °C) clears the latch — only cold-POR clears it. The two states are therefore functionally and observably distinct (no overloaded single state). | **REQ-M14-F05 (M-01, RVC-08)** |
| **assert_m14_thermal_oscillation_reaches_fatal_25** | **RC-11 (Round C3B)**: a workload that oscillates `max_die_temp` between 94 °C and 96 °C indefinitely (with period < 10_000 cycles, so the Round C2 consecutive-persist counter resets on each THROTTLE_L2_ACTIVE→WARN_L1 exit and never trips the secondary trigger) EVENTUALLY latches `THERMAL_FATAL_LATCHED` via the PRIMARY cumulative-residency trigger — `l2_residency_accum_q` accumulates each cycle in `THROTTLE_L2_ACTIVE`, does NOT reset on the WARN_L1 excursion, and reaches `THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` cumulative cycles in L2. At budget-reached, `thermal_fatal_o` latches to 1 (cold-POR only clear). The test verifies (a) `l2_residency_accum_q` is non-decreasing across THROTTLE_L2_ACTIVE→WARN_L1 edges during the oscillation; (b) `l2_residency_accum_q` only clears on a 100_000-cycle sustained < 85 °C recovery window with no THROTTLE_L2_ACTIVE entry during the window; (c) the oscillation reaches FATAL via the cumulative trigger even though the consecutive-persist counter keeps resetting. | **REQ-M14-F05 (M-01, RC-11)** |
| **assert_m14_first_fault_payload_hold_until_ack_26** | **C3G H-01.A**: while `first_fault_valid_o` is high, the payload bundle `{first_fault_code_o, first_fault_reqid_o, first_fault_addr_o, first_fault_syndrome_o}` AND `first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until the M05 aggregator/CDC-05 mailbox ack (`first_fault_ack_i`); at most one un-ACKed event outstanding; a second distinct fault is held off until the current one is consumed. Verifies the DRAM_ADDR_CANONICALITY code emitted is `0x37` (NOT the retired `0x30`), and that a canonicality violation drives `first_fault_code_o==0x37`, `first_fault_reqid_o==offending AXI ID`, `first_fault_addr_o==raw addr[47:0]`. | **REQ-M14-F09 (C3G H-01.A)** |
| **assert_m14_first_fault_event_epoch_stamped_at_capture** | **C3H F-03**: on the fault-detection cycle first_fault_event_epoch_o == current_epoch_i sampled that cycle, and is not updated while first_fault_valid_o is high (atomic, no back-fill) | REQ-M14-F09 |

## 2. Coverage points
- sch_32ctx FSM × 32 contexts.
- open_row_cache hit/miss.
- ECC encode/check across 8 slices + all single/double-bit error patterns.
- dram_init FSM (POR/BISR/REPAIR_APPLY/BIST_FAIL/READY) — cover the FAIL path explicitly.
- write_completion FSM × 8 W-contexts — cover wr_rsp_code ∈ {OKAY, EXOKAY, SLVERR, DECERR} and the wr_rsp_timeout path.
- thermal FSM — cover NORMAL↔WARN_L1, WARN_L1↔THROTTLE_L2_ACTIVE, THROTTLE_L2_ACTIVE↔WARN_L1 (recovery), THROTTLE_L2_ACTIVE→THERMAL_FATAL_LATCHED (persistent), and THERMAL_FATAL_LATCHED cold-POR clear (Round C2 — RVC-08: split replaces the prior overloaded THROTTLE_L2_FATAL). **Round C3B (RC-11): also cover `l2_residency_accum_q` accumulation across THROTTLE_L2_ACTIVE→WARN_L1 edges (non-reset on oscillation), the cumulative-budget trigger (PRIMARY), the sustained-cool recovery-window clear of `l2_residency_accum_q`, and BOTH fatal triggers firing independently (consecutive-persist alone; cumulative-residency alone)**.
- ecc_status slice encoding coverage: each slice visited in {00, 01, 10} states.
- thermal die coverage: each of 5 dies independently driven past 85 °C and 95 °C.

## 3. Directed tests
- `m14_row_hit_miss`: random access pattern → verify hit latency ~4c, miss ~48c.
- `m14_ecc_single_bit`: inject single-bit error → verify correction + log; ecc_status slice = 01.
- `m14_ecc_double_bit`: inject double-bit error → verify first-fault + rpoison; ecc_status slice = 10.
- `m14_refresh_under_load`: drive continuous traffic → verify refresh non-blocking.
- `m14_thermal_throttle`: simulate each die past 85/95 °C → verify warn / throttle / fatal + hysteresis.
- `m14_thermal_throttle_then_persistent_fatal` (Round C2 — RVC-08): (1) drive max_die_temp from 70 °C to 96 °C → expect WARN_L1 then `THROTTLE_L2_ACTIVE` with `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`. (2) Hold at 96 °C for 5_000 cycles (< 10_000) → expect to STAY in `THROTTLE_L2_ACTIVE` (no fatal latch yet). (3) Drop to 70 °C and hold 100_000 cycles → expect transition to WARN_L1 with `thermal_fatal_o` STILL 0 (recovery succeeded, latch never asserted). (4) Re-heat to 96 °C, re-enter `THROTTLE_L2_ACTIVE`, then hold at 96 °C for 10_001 cycles (> THERMAL_FATAL_PERSIST_CYCLES) → expect transition to `THERMAL_FATAL_LATCHED` with `thermal_fatal_o=1` AND `thermal_throttle_o=level 2`. (5) Drop to 70 °C and hold 200_000 cycles → expect `thermal_fatal_o` STAYS 1 (temperature recovery does NOT clear the latch). (6) Pulse `por_n_i=0` → expect `thermal_fatal_o` clears and the FSM re-enters NORMAL on the next boot. (assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24; also exercises assert_m14_thermal_throttle_5.)
- `m14_thermal_oscillation_cumulative_residency_fatal` (Round C3B — RC-11): (1) drive max_die_temp to oscillate 94 °C → 96 °C with period = 5_000 cycles (well under the 10_000-cycle consecutive-persist window), so each THROTTLE_L2_ACTIVE excursion exits to WARN_L1 before the secondary consecutive-persist trigger can fire. (2) Verify `l2_residency_accum_q` increments during each THROTTLE_L2_ACTIVE visit and does NOT reset on the THROTTLE_L2_ACTIVE→WARN_L1 edge (probe the internal counter). (3) Continue oscillating until `l2_residency_accum_q >= THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` cumulative cycles in L2 → verify transition to `THERMAL_FATAL_LATCHED` with `thermal_fatal_o=1` even though the consecutive-persist counter never tripped. (4) Drop to 70 °C and hold 200_000 cycles → `thermal_fatal_o` STAYS 1 (latched). (5) Separately drive a fresh boot, oscillate briefly to accumulate ~50_000 cycles in L2, then drop to 70 °C and hold 100_000 CONTINUOUS cycles with NO THROTTLE_L2_ACTIVE entry during the window → verify `l2_residency_accum_q` clears to 0 (the sustained-cool recovery window is the ONLY non-POR clear condition); then resume oscillation and verify the counter re-accumulates from 0. (assert_m14_thermal_oscillation_reaches_fatal_25; also exercises assert_m14_thermal_throttle_5.)
- `m14_dram_init_bist_fail`: force an unrecoverable BISR row → verify BIST_FAIL latch + first_fault + dram_init_done_o stays 0.
- `m14_write_completion_okay`: issue AW+W → verify AXI B emitted only after matching wr_rsp_tag (OKAY).
- `m14_write_completion_uce`: inject UCE on write → verify wr_rsp_poison → AXI B SLVERR + first_fault.
- `m14_write_completion_timeout`: drop wr_rsp_valid → verify WR_RSP_TIMEOUT_CYCLES → first_fault, NO fabricated B.
- `m14_addr_canonicality_violation`: drive non-zero addr[47:30] → verify first_fault + transaction abort; verify `first_fault_code_o==0x37` DRAM_ADDR_CANONICALITY (**C3G H-01.A**, NOT the retired `0x30`), `first_fault_reqid_o==offending AXI ID`, `first_fault_addr_o==raw addr[47:0]`, and payload held stable until ack.
- **`m14_8w_full_backpressure_and_9th_aw_stall`** (RVB-01): drive 8 concurrent AW+W bursts to fill all 8 W contexts (w_pending_count==8); verify `s_axi_awready==0` asserted and held; drive a 9th AW (M10 issuing) → verify it stalls at M14 (s_axi_awready stays 0); let one in-flight write complete (wr_rsp → B_EMIT) → verify w_pending_count decrements to 7 and `s_axi_awready` re-asserts within 1 cycle, accepting the 9th AW. Verify no completion lost across the 8→7→8 transition (exactly 9 B beats total for 9 accepted AWs; each BID one-to-one with the assigned tag).

## 4. Formal targets
- Prove RR + bounded FP no-starvation.
- Prove SECDED single-correction / double-detection (CBB-level proof reused).
- Prove write_completion FSM: no reachable edge to B_EMIT except via WR_WAIT_RSP on matching wr_rsp_tag (no speculative B).
- Prove address-canonicality: addr[47:30] != 0 ⇒ first_fault within bounded cycles.
- **RVB-01**: Prove `w_pending_count ≤ 8` invariant (no 9th-AW acceptance).
- **RVB-01**: Prove `s_axi_awready == 0` whenever `w_pending_count == 8`.
- **RVB-01**: Prove deadlock-freedom: under any fair scheduling, `w_pending_count` returns below 8 within `8 × WR_RSP_TIMEOUT_CYCLES` (bounded liveness).
- **RVB-01**: Prove tag one-to-one: every accepted AW has exactly one eventual AXI B (by tag); no lost / duplicated completions.
- **RVC-08**: Prove `THROTTLE_L2_ACTIVE` and `THERMAL_FATAL_LATCHED` are disjoint: in THROTTLE_L2_ACTIVE `thermal_fatal_o==0` always, and THERMAL_FATAL_LATCHED is reachable only via the persist-duration arc from THROTTLE_L2_ACTIVE; prove `thermal_fatal_o` once asserted is cleared only by cold-POR (inductive over THERMAL_FATAL_LATCHED hold arc).
- **RC-11 (Round C3B)**: Prove `l2_residency_accum_q` is non-decreasing across THROTTLE_L2_ACTIVE→WARN_L1 transitions (it does NOT reset on the recovery edge — only on cold-POR or the sustained-cool 100_000-cycle window). Prove THERMAL_FATAL_LATCHED is reachable under ANY fair oscillation workload that spends ≥ `THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` cumulative cycles in THROTTLE_L2_ACTIVE without a 100_000-cycle sustained-cool clear window in between (i.e. the consecutive-persist counter resetting is NOT sufficient to avoid fatal). Prove the cumulative counter clearing condition is EXACTLY: (cold-POR) OR (100_000 continuous cycles with `max_die_temp < 85 °C` AND no THROTTLE_L2_ACTIVE entry during the window) — no other condition clears it.
