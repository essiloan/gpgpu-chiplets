---
title: "M17 dft_scan_mbist_controller — FSM"
module_id: M17
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-scan-abort-vs-mbist-fail-split"
---

# M17 dft_scan_mbist_controller — FSM

## 1. FSMs

| FSM | Owner | States (Round B) | Notes |
|---|---|---|---|
| scan_controller FSM | scan top | IDLE / SHIFT / CAPTURE / UNLOAD / **ABORT_EXIT** (Round B) | scan-abort path (clean exit, NO FAIL status) |
| occ FSM | per clock domain | FUNC / SHIFT / CAPTURE | OCC isolation (unchanged) |
| mbist FSM | mbist_engine | IDLE / MARCH_C / RUN / COMPARE / STATUS / **MBIST_FAIL_FATAL** (Round B) | MBIST-FAIL path (March-C mismatch → latched FAIL + terminal/FATAL) |

Round B splits the previously-ambiguous "error" arc into **two disjoint paths**:
- **(a) scan-abort** — operator/test-initiated abort (`scan_abort_i`) while SHIFT/CAPTURE; clean exit to a defined state (`ABORT_EXIT` then IDLE); does NOT set FAIL status and does NOT raise a fault to M05. This is the user-controlled abort.
- **(b) MBIST-FAIL** — March-C mismatch detected in COMPARE; latches `mbist_status_o[FAIL]=1` + fault address into M05 first-fault, then enters `MBIST_FAIL_FATAL` (terminal; warm/sw reset does NOT clear; ONLY cold-POR or a new `mbist_start_i` re-arm clears — see §5).

These two paths share NO state. They are independent FSMs. The previously-blank "STATUS fail" arc is replaced by the explicit MBIST_FAIL_FATAL sink.

## 2. scan_controller transition table (per partition; Round B — adds ABORT_EXIT)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | test_mode_i && scan_enable_i | SHIFT | start shift; scan_in_i → chain |
| SHIFT | scan_enable_i deassert + occ_capture_i | CAPTURE | at-speed capture on functional clk |
| CAPTURE | scan_enable_i reassert | SHIFT | shift out captured response |
| SHIFT | all bits unloaded | IDLE | partition complete |
| SHIFT \| CAPTURE | **scan_abort_i** asserted (Round B) | ABORT_EXIT | drain current shift word to a byte boundary; deassert internal scan_enable to chain; do NOT write any FAIL/fault status |
| ABORT_EXIT | abort_drain_count_q==0 (Round B; C3L G-C3L-5 down-counter terminal) | IDLE | clean exit; re-arm; ready for next pattern |

**scan-abort semantics (Round B):**
- **Entry action** (SHIFT\|CAPTURE → ABORT_EXIT): stop clocking scan_in_i to the chain at the next byte boundary; lower internal `shift_active` to the chain; latch `abort_recorded_q=1` (status-only — visible in scan_status_o, NOT a FAIL/fault).
- **Exit action** (ABORT_EXIT → IDLE): deassert `shift_active`; clear `abort_recorded_q`; ready for next pattern.
- **Guard**: `scan_abort_i` is honored ONLY in SHIFT or CAPTURE (the active-shift states). In IDLE or UNLOAD it is ignored (already idle / already draining). `scan_abort_i` in MBIST run-states does NOT affect mbist FSM (the two FSMs are disjoint).
- **Timeout**: `ABORT_DRAIN_CYCLES = 4` (scan_clk cycles) — at most one byte boundary wait at 8-bit compressed width. Bounded by construction. **C3L G-C3L-5**: `abort_drain_count_q[2:0]` is a DOWN counter (reload=ABORT_DRAIN_CYCLES=4 on ABORT_EXIT entry, decrement-on-stay per datapath §7); its terminal fires at `==0` (representable/reachable for a 3-bit down counter), NOT at `==ABORT_DRAIN_CYCLES`. The ABORT_EXIT→IDLE exit condition above is therefore `abort_drain_count_q==0`.
- **Recovery**: full — scan-abort returns to IDLE and accepts a new pattern. NO cold-POR needed; NO fault raised; NO FAIL status set.
- **Terminal behavior**: NONE — scan-abort is explicitly NON-terminal. It is the clean-exit path.

## 3. mbist transition table (Round B — splits STATUS into STATUS(pass) / MBIST_FAIL_FATAL)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | mbist_start_i | MARCH_C | start March-C on target SRAM |
| MARCH_C | march step done | MARCH_C (next step) | apply next march element |
| MARCH_C | all steps done | RUN | run readback |
| RUN | readback complete | COMPARE | compare against expected |
| COMPARE | compare done AND mismatch==0 | STATUS | set mbist_status_o[PASS]=1; mbist_done_o=1 |
| COMPARE | compare done AND mismatch!=0 (Round B) | MBIST_FAIL_FATAL | latch `mbist_status_o[FAIL]=1`; latch `mbist_fail_addr_o` of first mismatching word; raise first-fault to M05 cause=M17_MBIST_FAIL with fault addr; assert `mbist_fail_fatal_o` |
| STATUS | status read via M05 | IDLE | re-arm (PASS path only) |
| MBIST_FAIL_FATAL | any except cold-POR or new mbist_start_i | MBIST_FAIL_FATAL | terminal — latched FAIL held; fault addr held; mbist_done_o=1 (with FAIL=1) |
| MBIST_FAIL_FATAL | por_ni==0 (cold-POR) | IDLE | clear FAIL latch, fault addr, mbist_fail_fatal_o |
| MBIST_FAIL_FATAL | mbist_start_i re-asserted (operator re-arm) | MARCH_C | operator explicitly re-arms a new March-C run; previous FAIL latch cleared at MARCH_C entry (audit-logged to M05) |

**MBIST-FAIL semantics (Round B):**
- **Entry action** (COMPARE → MBIST_FAIL_FATAL): latch FAIL + fault addr (first-fault semantics — only the FIRST mismatching address is kept; subsequent mismatches do not overwrite); raise first-fault to M05; assert `mbist_fail_fatal_o`.
- **Exit action**: cold-POR clears all FAIL state; OR operator re-arm via `mbist_start_i` clears-and-restarts (audit-logged).
- **Guard**: MBIST_FAIL_FATAL is reachable ONLY from COMPARE (March-C mismatch). It is NOT reachable from scan-abort path and NOT from IDLE.
- **Timeout**: NONE needed — MBIST_FAIL_FATAL is a terminal sink by design (the failure is latched and awaiting operator/field decision; there is no "wait" that needs bounding).
- **Recovery**: cold-POR (full) OR operator re-arm via `mbist_start_i` (clears latch, starts new run, audit-logged to M05). Warm/sw reset does NOT clear it.
- **Terminal behavior**: holds FAIL + fault addr stable; `mbist_done_o=1` so the host sees a "done with FAIL" completion; functional logic is NOT affected (DFT network isolation per SYS-073).

## 4. Invariants (Round B)
- test_reset_n scopes ONLY DFT network; functional logic unaffected.
- Scan partitions do not include frozen GPU core interior or DRAM storage.
- OCC isolates functional clocks during shift; at-speed capture only.
- **scan-abort path and MBIST-FAIL path are disjoint** — no state, signal, or transition is shared. `scan_abort_i` cannot cause MBIST_FAIL_FATAL; March-C mismatch cannot cause ABORT_EXIT.
- **scan-abort NEVER raises a fault or sets FAIL status** (it is operator-initiated clean exit). `mbist_status_o[FAIL]` can be set ONLY by the COMPARE-mismatch arc.
- **MBIST_FAIL_FATAL is reachable ONLY from COMPARE**; cold-POR or operator `mbist_start_i` re-arm are the SOLE exits; warm/sw reset does NOT clear it.
- **First-fault address**: only the FIRST mismatching word address is captured; later mismatches in the same March-C run do NOT overwrite it.

## 5. Per-arc REQ / assertion / directed-test mapping (Round B)

| Arc | REQ | Assertion ID | Directed test |
|---|---|---|---|
| SHIFT\|CAPTURE → ABORT_EXIT → IDLE (scan-abort) | REQ-M17-F06 | assert_m17_scan_abort_clean_exit_7 | m17_scan_abort_clean_exit |
| scan-abort does NOT set FAIL/fault | REQ-M17-F06 | assert_m17_scan_abort_no_fail_status_8 | m17_scan_abort_no_fail_status |
| COMPARE mismatch → MBIST_FAIL_FATAL | REQ-M17-F07 | assert_m17_mbist_fail_latched_9 | m17_mbist_detect_fault (extended) |
| MBIST_FAIL_FATAL terminal (warm reset holds) | REQ-M17-F07 | assert_m17_mbist_fail_fatal_warm_reset_holds_10 | m17_mbist_fail_fatal_warm_reset_holds |
| MBIST_FAIL_FATAL cleared by cold-POR | REQ-M17-F07 | assert_m17_mbist_fail_fatal_cold_por_clears_11 | m17_mbist_fail_fatal_cold_por_clears |
| MBIST_FAIL_FATAL re-armed by mbist_start_i (audit) | REQ-M17-F07 | assert_m17_mbist_fail_rearm_audited_12 | m17_mbist_fail_rearm_audited |
| scan_abort_i ignored in MBIST FSM | REQ-M17-F06/F07 | assert_m17_scan_abort_mbist_disjoint_13 | m17_scan_abort_ignored_in_mbist |
| MBIST-FAIL first-fault addr is FIRST mismatch only | REQ-M17-F07 | assert_m17_mbist_fail_first_addr_only_14 | m17_mbist_fail_first_addr_only |
