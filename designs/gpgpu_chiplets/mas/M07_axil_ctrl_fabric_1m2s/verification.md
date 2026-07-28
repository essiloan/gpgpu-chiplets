---
title: "M07 axil_ctrl_fabric_1m2s — Verification"
module_id: M07
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06-c3i-f03-epoch-input"
---

# M07 axil_ctrl_fabric_1m2s — Verification

> **Round C3A (2026-07-12, RB-01)**: the decode-key assertion is updated.
> > The prior `assert_m07_addr_decode_correct_1` text referenced `addr[31:24]`.
> > That text is WITHDRAWN; the assertion now references `addr[15:12]`
> > (assert_m07_decode_exhaustive_addr15_12). The withdrawn ID is preserved in
> > §1.1 below for audit continuity.

> **Round C3C (2026-07-12, H-02)**: decode is now full — `addr[31:16]==0x4000`
> prefix + `addr[15:12]` window.
> > The Round C3A `assert_m07_decode_exhaustive_addr15_12` proved only the
> > pure-`addr[15:12]` slice, which was under-decoded; aliased across 64 KiB
> > strides and out-of-aperture — H-02 Round C3C. It is subsumed by the
> > prefix-qualified assertions added in §1 (`assert_m07_full_prefix_qualified`,
> > `assert_m07_no_alias_single_owner`, `assert_m07_upper_pa_zero_or_decerr`,
> > `assert_m07_aw_latched_indep_w`).

## 1. Assertion IDs (current)

| ID | Assertion | REQ |
|---|---|---|
| assert_m07_full_prefix_qualified | `addr[31:16]!=16'h4000` → M07-local DECERR (2'b11), no slave-select, no side effect, first-fault raised (prefix qualification is mandatory before any window decode) | REQ-M07-F01, REQ-M07-F03 |
| assert_m07_upper_pa_zero_or_decerr | `pa[63:32]!=0` → DECERR + first-fault (guarded at M06 ingress; M07 defensively never accepts a silently-truncated high-PA transaction) | REQ-M07-F03 |
| assert_m07_no_alias_single_owner | each of the enumerated PAs (evaluated for AW and AR independently) routes to exactly ONE expected owner / DECERR — no alias, no double-select. C3C 10-case set (0x40000000→M05, 0x40001000→M08, 0x40002000/3000/4000→M05, 0x40005000→DECERR_unmapped, 0x00001000→DECERR_prefix, 0x40011000→DECERR_prefix, 0xDEAD1000→DECERR_prefix, 0x1_40001000→DECERR_pa_hi at M06) EXTENDED Round C3D with 0xFFFF_FFFF_4000_1000→DECERR_pa_hi at M06 and JTAG-zero-extended 0x0000_0000_4000_1000→M08 (pa[63:32]==0 guaranteed). See MAS §2 structured no-alias proof (5 dimensions). | REQ-M07-F01, REQ-M07-F03 |
| assert_m07_aw_latched_indep_w | AW address is latched and the write is decoded/committed on the correlated (independent) W beat; decode does NOT assume same-cycle AW/W arrival | REQ-M07-F01 |
| assert_m07_decode_exhaustive_addr15_12 (was assert_m07_addr_decode_correct_1) | within a qualified prefix, `addr[15:12]` routes to correct slave: 0x1→s0(M08), {0x0,0x2,0x3,0x4}→s1(M05), {0x5..0xF}→unmapped. No hole, no double-select across all 16 values. (Now gated by prefix — see assert_m07_full_prefix_qualified.) | REQ-M07-F01 |
| assert_m07_unmapped_returns_decerr | qualified-prefix `addr[15:12]∈{0x5..0xF}` OR prefix-mismatch → s0_valid=0 AND s1_valid=0 AND BRESP/RRESP=2'b11 (DECERR) to master | REQ-M07-F02 |
| assert_m07_addr31_24_not_a_decode_input | no path in M07 reads `addr[31:24]` as a standalone decode key (the live prefix key is the full `addr[31:16]`; withdrawn `addr[31:24]`-only decode is physically absent) | REQ-M07-F01 |
| assert_m07_single_outstanding_per_slave_2 | each slave sees ≤1 outstanding W and ≤1 outstanding R | REQ-M07-F01 |
| assert_m07_watchdog_bounded_3 | response or watchdog timeout within 256 cycles (per-slave `watchdog_count_q[8:0]` 9-bit, fires on `>= WATCHDOG_TIMEOUT (9'd256)`) | REQ-M07-F02 |
| assert_m07_watchdog_no_wrap | **F-06 Round C3H** — the per-slave `watchdog_count_q[8:0]` never wraps: once it reaches `WATCHDOG_TIMEOUT (9'd256)` it saturates/holds (never rolls over to 0 or continues past 256). Guarantees the timeout compare cannot be skipped by a counter wrap. 9-bit counter: `2^9=512>256`. | REQ-M07-F02 |
| assert_m07_watchdog_fires_at_256 | **F-06 Round C3H** — in ACTIVE with no slave response, when `watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256)` the FSM transitions ACTIVE→TIMEOUT_FAULT, emits DECERR (2'b11) to the master, and raises first-fault (`0x67 CTRL_FABRIC_WATCHDOG`). Proves the timeout is REACHABLE — closing the dead-escape class bug where an 8-bit `[7:0]` counter (max 255) can never equal the power-of-two threshold 256. | REQ-M07-F02 |
| assert_m07_timeout_emits_decerr_4 | timeout emits DECERR + first-fault, never silent | REQ-M07-F02 |
| assert_m07_decouple_idles_clean_5 | decouple_i on a slave quiesces that slave without dropping in-flight | REQ-M07-F01 |
| assert_m07_doorbell_bresp_owner_is_m08 | when qualified prefix AND addr[15:12]==0x1 routed to s0 (M08), the BRESP returned to the master equals M08's BRESP output — M07 does not override or generate a BRESP for a routed DOORBELL | REQ-M07-F01 |
| assert_m07_first_fault_payload_hold_until_ack | **C3G H-01.A** — while `m07_first_fault_valid_o` is high, the payload bundle `{m07_first_fault_code_o, m07_first_fault_reqid_o, m07_first_fault_addr_o, m07_first_fault_syndrome_o}` is held STABLE (bit-frozen) from assert until the LEG_CTRL sub-aggregator ack; at most one un-ACKed event outstanding; a second distinct watchdog timeout is held off until the current one is consumed. Verifies a `watchdog_timeout_o` event drives `m07_first_fault_code_o==0x67`, `m07_first_fault_reqid_o==0xF7` (or the timed-out AXI ID 0x00–0x17), `m07_first_fault_syndrome_o[.]==offending slave id`. | REQ-M07-F04 (C3G H-01.A) |
| assert_m07_first_fault_event_epoch_stamped_at_capture | **C3I F-03** — on the fault-detection cycle (per-slave watchdog timeout) `m07_first_fault_event_epoch_o == current_epoch_i` sampled that cycle (clk_sys system-epoch basis), and it is held STABLE (not updated) while `m07_first_fault_valid_o` is high until `m07_first_fault_ack_i` (atomic, no back-fill). Confirms `current_epoch_i` is a real M07 input port sourced from the M02 epoch bus. | REQ-M07-F04 (C3I F-03) |

## 1.1 Withdrawn assertion IDs (audit trail, RB-01 Round C3A)
- `assert_m07_addr_decode_correct_1` (text read "addr[31:24] routes to correct
  slave") — WITHDRAWN. Replaced by `assert_m07_decode_exhaustive_addr15_12`
  above. The old ID number `_1` is preserved in the new ID's alias to keep the
  audit chain intact.

## 2. Coverage points: prefix qualify (`addr[31:16]==0x4000` hit vs miss); `addr[15:12]`-decode toggle (cover all 16 values under a qualified prefix); watchdog FSM; watchdog counter boundary (`watchdog_count_q` at 255, ==256, and held/saturated ≥256 — prove reachability of the fire point and no-wrap); decouple idle; unmapped-DECERR path (cover at least one value in 0x5..0xF); prefix-mismatch DECERR path; PA-high (`pa[63:32]!=0`) DECERR path; AW/W independent-arrival correlation (AW-before-W and W-before-AW skew).
## 3. Directed tests
- `m07_slave0_access`: write/read launch_shadow_window via slave 0 (M08) → expect BRESP/RRESP OK on a legal DOORBELL, SLVERR on a descriptor_complete=false doorbell.
- `m07_slave1_access`: read id_capability / status via slave 1 (M05) → expect OK.
- `m07_unmapped_decerr`: issue a write to qualified-prefix `addr[15:12]==0x7` → expect DECERR (2'b11), no slave-valid, no side effect.
- `m07_watchdog_timeout`: stall slave → expect DECERR at 256 cycles + first-fault. **(F-06 Round C3H)** Run the counter to the exact boundary: stall a slave and hold no response, confirm `watchdog_count_q` counts 0→256 and the FSM fires ACTIVE→TIMEOUT_FAULT at `>= 9'd256` (NOT that it silently never fires — regression guard on the closed 8-bit dead-escape). Then hold the stall well past 256 → confirm `watchdog_count_q` saturates/holds at 256 and does not wrap (assert_m07_watchdog_no_wrap / assert_m07_watchdog_fires_at_256).
- `m07_decouple_slave1`: decouple M05 → expect idle_o + no drop.
- `m07_h02_alias_enumeration` (H-02 Round C3C + EXTENDED Round C3D, directed; run for AW and AR independently): enumerate the frozen alias PAs and check each routes to exactly its expected owner/DECERR:
  - `0x4000_0000` → M05 (s1, id_capability)
  - `0x4000_1000` → M08 (s0, launch_shadow)
  - `0x4000_2000` → M05 (s1, completion_fault)
  - `0x4000_3000` → M05 (s1, status)
  - `0x4000_4000` → M05 (s1, ras_perf)
  - `0x4000_5000` → DECERR (unmapped window `0x5`)
  - `0x0000_1000` → DECERR (prefix mismatch)
  - `0x4001_1000` → DECERR (prefix mismatch)
  - `0xDEAD_1000` → DECERR (prefix mismatch)
  - `0x1_4000_1000` → DECERR (pa[63:32]!=0, PA-high guard at M06 — never reaches M07)
  - `0xFFFF_FFFF_4000_1000` → DECERR (pa[63:32]=0xFFFF_FFFF, PA-high guard at M06 — never reaches M07) **[C3D]**
  - JTAG zero-extended `{32'h0, 0x4000_1000}` = `0x0000_0000_4000_1000` → M08 (s0); pa[63:32]==0 guaranteed by M16, never hits PA-high DECERR **[C3D]**
- `m07_aw_w_skew`: drive AW and W with variable skew (AW leading, W leading) → confirm decode uses the latched AW and correlates the independent W (assert_m07_aw_latched_indep_w).

## 4. Formal targets: prove watchdog bounded AND reachable (the per-slave `watchdog_count_q[8:0]` reaches `WATCHDOG_TIMEOUT (9'd256)` and fires ACTIVE→TIMEOUT_FAULT via `>=`; prove no-wrap/saturation so the fire point cannot be skipped — F-06 Round C3H); prove 1M×2S invariant; prove full decode is prefix-qualified (`addr[31:16]==0x4000` mandatory) THEN `addr[15:12]`-exhaustive + mutually exclusive; prove prefix-mismatch → DECERR; prove `pa[63:32]!=0` → DECERR; prove unmapped→DECERR; prove no alias (single owner per PA) across the enumerated set; prove AW-latch / independent-W correlation.
