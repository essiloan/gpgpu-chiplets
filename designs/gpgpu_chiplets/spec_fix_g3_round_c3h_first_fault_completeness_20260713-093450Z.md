---
title: "gpgpu_chiplets — G3 directed fix round C3H (first-fault datapath completeness)"
round: g3_round_c3h
date_utc: 2026-07-13T09:34:50Z
finding_authority: "spec_review_g3_recursive_post_c3g_20260713-044145Z.md (CRITICAL=1, HIGH=6, MEDIUM=4, LOW=3)"
scope: "Close the post-C3G strict-review findings: F-01 (CRITICAL — first-fault datapath not instantiable / aggregator home has no ported surface), F-02..F-07 (HIGH — sized carrier, per-producer epoch, coverage-bounded gate, dual-domain split, M07 watchdog width, M11 independent escape), F-08..F-11 (MEDIUM — M05 retired 4-leg residue, reset_cause/launch_sequence fault-atomicity, multi-producer leg merge home, M02 datapath PLL prose parity), F-12..F-14 (LOW — M02 ==/>= parity, mas.json round-a provenance, CBB inventory). Spec/MAS/RDL/design-owned-gate writable this round by explicit user authorization."
authority: "Explicit user authorization for a directed C3H fix round following the post-C3G independent strict re-review. Spec-writable (NOT read-only). No bb-spec-review run this round; no global readiness verdict issued here."
orchestration: "bba-architect 4 non-overlapping workers (A: producer ports + dual-side split + snapshot; B: M01/M05 aggregator home + connection matrix; C: semantic gate rewrite + mutation suite; D: M02/M07 FSM tail + governance residue). Main agent exclusively owns mas.json, mas.md, module_tree cross-arbitration, CDC matrix reconciliation, hash recompute, and final independent verification."
machine_state:
  yaml_parse: "43/43 OK"
  json_parse: "13/13 OK"
  rdl_elaborate: "OK; 8 FIRST_FAULT we-registers (parent-keyed: VALID + SEQ + CODE + REQID + ADDR_LO + ADDR_HI + SYNDROME + RESET_CAUSE)"
  semantic_contract_gate: "PASS (ok=14 fail=0 error=0 / 14)"
  gate_negative_mutation_suite: "20/20 caught; unmutated baseline PASS (non-vacuous)"
  freshness_non_self_drift: 0
  freshness_checked: 129
  freshness_missing: 0
  mas_json_self_hash: "6a0c23c028c730c08715779885be85f9e3f0521ce6e1ff393ec5ac104debb9e1 (Nix blank-field; recompute MATCH — stable fixed point, incl. regenerated deterministic gate evidence)"
  frozen_blackbox_rtl: "rtl/gpgpu/** + rtl/dram/** byte-identical (staged-add only, no working-tree modification)"
  six_file_completeness: "18/18 module dirs × {MAS,FSM,datapath,tasks,verification,DFT} — 0 missing"
gates:
  harness_gate: "N/A this round (directed fix round, not a review) — deferred to the follow-on independent re-review"
  strict_zero_high_gate: "deferred to the follow-on independent re-review"
verdict: FIX-ROUND-COMPLETE-PENDING-INDEPENDENT-REREVIEW
ready_for_rtl: NOT-OPENED
---

# gpgpu_chiplets — G3 directed fix round C3H (first-fault datapath completeness)

Directed fix round closing the 14 findings (1 CRITICAL, 6 HIGH, 4 MEDIUM, 3 LOW) raised by the
post-C3G independent strict spec-review (`spec_review_g3_recursive_post_c3g_20260713-044145Z.md`).
The review's root-cause synthesis was that C3G specified first-fault completion at the **YAML + RDL
contract layer** and the semantic gate validated exactly that layer — but never crossed to the
**module-port layer**, so a datapath that is not instantiable shipped green. C3H closes the port
layer, splits the dual-domain producers, gives the aggregator a real ported home, makes the gate a
correctness-core (not coverage-bounded) check, and cleans the governance tail.

Every fix was applied to the live spec by four non-overlapping workers, then **independently
machine-verified by the main agent** (parse sweeps, real SystemRDL elaboration, gate + a
negative-mutation suite proving non-vacuity, full freshness + Nix self-hash recompute to a stable
fixed point, frozen-RTL byte-identity, 18×6 completeness). This round is **spec-writable by explicit
authorization**; `ready-for-rtl` remains **NOT opened** and the flow stays at the G3 user gate
pending a fresh independent re-review.

## 0. What changed (change index)

Tracked spec/contract files touched this round (M01–M18 six-file dirs + shared machine contracts +
the design-owned gate + mas.json). Frozen black-box RTL untouched.

| Area | Files | Finding(s) closed |
|---|---|---|
| Aggregator ported home (relocated M05→M01) | `mas/M01_gpgpu_chiplet_top/MAS.md` (§5 aggregator home + full 14-producer connection matrix), `mas/module_tree.md` (M01 `m01_first_fault_aggregator` helper, per-source-domain sub-merges, 5 named 168b fan-in CBBs), `mas/interfaces/first_fault_event.yaml` (`aggregator.owner_module: M01`, `implementation_home.helper_block`) | F-01 (CRITICAL), F-10 |
| 168-bit sized carrier | `mas/module_tree.md` (5 fan-in `cbb_req_ack_sync #(DataWidth=168)`), gate `EXPECT_CDC_DATA_WIDTH=168` + C13 | F-02 |
| Per-producer event_epoch | all 14 producer MAS.md (`m<NN>_first_fault_event_epoch_o[15:0]`, stamped in the producer's own domain at capture) | F-03 |
| Semantic gate → correctness-core | `scripts/semantic_contract_gate.py` (reads each producer's MAS/tasks port table + module_tree; per-payload-field width anchors; RDL we-set equality; carrier width; aggregator home; dual-domain per-leg bundle+domain+ack), 14 checks | F-04 |
| Dual-domain split | `mas/M09_*/MAS.md` (`_gpgpu_o`→LEG_GPGPU + `_mem_o`→LEG_MEM; M09 removed from LEG_HIPI), `mas/M12_*/MAS.md` (`_hipi_o`→LEG_HIPI + `_mem_o`→LEG_MEM), `arch_spec/ID/error_code.yaml` (0x35 leg map + disambiguator) | F-05 |
| M07 watchdog width/`>=`/no-wrap | `mas/M07_axil_ctrl_fabric_1m2s/{FSM,datapath,tasks,verification,DFT,MAS}.md` (`watchdog_count_q[8:0]` 9-bit, `>= 9'd256`, no-wrap + fires-at-256 asserts) | F-06 |
| M11 independent escape | `mas/M11_hipi_endpoint/{MAS,tasks,verification}.md` (dedicated 168b `u_ff_cdc_hipi`, NOT the M13 120/51 ctrl mailbox; escape bounded under M13 EPOCH_DRAIN/EPOCH_FATAL) | F-07 |
| M05 producer-set + tiebreak | `mas/M05_system_csr/MAS.md` (§1/§5/§11.3.2 → 14-producer/7-leg set, 7-way leg tiebreak), `mas/M04_*/MAS.md` | F-08 |
| reset_cause/launch_sequence atomicity | `mas/interfaces/first_fault_event.yaml` (`reset_cause_note` + `fill_ownership.fault_atomic` flags), `mas/M05_system_csr/MAS.md` (§11.3 bit-map row) | F-09 |
| M02 PLL prose parity + counter `>=` | `mas/M02_clock_reset_manager/{datapath,FSM,tasks}.md` (c3g ladder in datapath.md; `order_wait_count_q[6:0] >= 7'd64`, `recover_retry_count_q[1:0] >= 2'd3`, no-wrap asserts) | F-11, F-12 |
| Governance residue | `mas/mas.json` (M05 round-a `_status` provenance marker; `crc9_golden_vectors_active` carried), `mas/module_tree.md` (CBB inventory M01 ×5 fan-in row; `m05_first_fault_log_o` true prior width) | F-13, F-14 |

mas.json freshness fully recomputed: 65 output + 1 input non-self hashes rehashed to disk state (incl.
the regenerated deterministic `semantic_contract_gate_evidence.json`), Nix blank-field self-hash
recomputed to `6a0c23c0…b9e1`; final non-self drift = 0 (129 checked, 0 missing), self-hash recompute
MATCH (stable fixed point).

## 1. F-01 (CRITICAL) — first-fault datapath now instantiable: aggregator has a real ported home

**Defect (post-C3G):** the aggregator was declared INSIDE M05 (`m05_first_fault_aggregator`), but
M05's external port table exposed **zero** `m##_first_fault_*_i` inputs — only the single
post-arbitration `first_fault_evt_payload_i[151:0]`, driven from an *internal* wire. Meanwhile 13
producers declared real first-fault OUTPUT bundles "to M05 fault aggregator" with no matching sink.
An RTL agent instantiating `system_csr u_m05(...)` had nowhere to land the 13–14 producer outputs;
the FIRST_FAULT_* CSRs were again sourced only by an internal payload with no external producer path
— the H-01 "dead RAS telemetry" defect moved one hierarchy level inward.

**Closure (review option (b) — relocate the home to a ported level):** the aggregator was
**RELOCATED to M01 top integration** as `m01_first_fault_aggregator` (`module_tree.md` M01 helpers;
`first_fault_event.yaml: aggregator.owner_module: M01`, `implementation_home.helper_block:
m01_first_fault_aggregator`). M01 already instantiates every module, so it has REAL input ports for
every producer bundle — **zero dangling**. `mas/M01_gpgpu_chiplet_top/MAS.md` §5 carries the full
14-producer **connection matrix** (producer bundle → aggregator leg → source domain → per-leg ack →
CDC primitive), including the F-05 dual-domain split rows. M05 keeps ONLY the single post-arbitration
152-bit mailbox and remains the CSR sticky-record owner. The aggregator does the clk_sys
priority-select + event_epoch check + 168→152 strip and drives M05's `first_fault_evt_*` mailbox.

**Machine evidence:** `owner_module == M01`; M01 MAS §5 matrix binds all 14 producers (M02, M04, M06,
M07, M08, M09×2, M10, M11, M12×2, M13, M14, M16, M17, M18) each to a real ack + CDC primitive; gate
C9 walks each producer's MAS/tasks port table for the active output rows (see F-04); zero dangling.

## 2. F-02 (HIGH) — 168-bit envelope now has a sized carrier

**Defect:** the 168-bit per-leg transport was a YAML scalar; the 5 named fan-in CBBs declared no
`DataWidth`, and the only concrete `cbb_req_ack_sync` widths on disk were M13's 120/51 — no instance
was dimensioned to carry 168 bits, so the epoch was silently dropped at an unspecified point.

**Closure:** all 5 named fan-in CBB instances in M01 (`u_ff_cdc_gpgpu`, `u_ff_cdc_mem`,
`u_ff_cdc_hipi`, `u_ff_cdc_dft`, `u_ff_sync_clk`) are now `cbb_req_ack_sync #(DataWidth=168,
SyncStages=2)` (`module_tree.md` aggregator spec line + reused-CBB inventory row). The 168→152 strip
(drop `event_epoch[167:152]`) happens in the aggregator ONLY after the epoch check passes. The gate
defines `EXPECT_CDC_DATA_WIDTH=168` and C13 asserts the carriers realize 168 bits (mutation M5:
168→152 is caught).

## 3. F-03 (HIGH) — per-producer event_epoch source on every producer

**Defect:** `first_fault_event.yaml` required every producer to stamp `event_epoch[167:152]`, but an
epoch-bearing output existed only on a few CDC bridges; M04/M06/M07/M10/M13/M14/M16/M17/M18 declared
a `{valid,code,reqid,addr,syndrome}` bundle with no epoch port, so the stale-epoch-drop compare had
no defined input for those legs.

**Closure:** every one of the 14 producers now declares `m<NN>_first_fault_event_epoch_o[15:0]`,
stamped from ITS OWN domain `current_epoch` ATOMICALLY at fault detection (not back-filled). Verified
by port-row grep across all 14 producer MAS.md (each has ≥1 epoch port row). The aggregator compares
each leg's `event_epoch` to the live clk_sys `current_epoch` and drops a stale (cross-reset-boundary)
event with a bounded ack before any CSR write.

## 4. F-04 (HIGH) — semantic gate is now correctness-core, not coverage-bounded

**Defect:** the gate opened only M06/MAS, M05/tasks, M05/datapath, the M13 dir, and the two YAMLs —
it NEVER opened the 14 producer port tables or `module_tree.md`. C9 checked only that the YAML leg
dict had 5 port KEYS; the payload check was sum-only; `EXPECT_FIRST_FAULT_WE_COUNT` was a dead
constant. Seven real semantic regressions passed green (a producer could lose/misname a port, the
aggregator could vanish, the transport width could regress, a payload field could be mis-sized, a
sticky-fault CSR field could be dropped — all invisibly). This is why C3G shipped green over F-01/F-02.

**Closure:** the gate was rewritten to cross into the module-port layer (14 checks total):
- **C9** globs each producer's `MAS.md`+`tasks.md` and asserts every `producer_legs[].ports[*]` value
  is a real **active Markdown port-table row** of that exact name in the owning module (catches a
  deleted port M2, a corrupted/garbage port name X2).
- **RDL we-set equality**: the FIRST_FAULT we-register set must equal `sourced ∪ {VALID}` in both
  directions; the walk hard-fails if it finds 0 (anti-vacuity); `EXPECT_FIRST_FAULT_WE_COUNT=8` is
  now referenced (catches a dropped RDL we-register X5, a spurious one M9).
- **Per-payload-field width anchors** (as C8 does for addr/prot): syndrome=32, reset_cause=8, etc.
  (catches a field-swap X3 that keeps the 152 sum).
- **C13** reads `module_tree.md`: aggregator helper line exists + carries 168b + the 5 named fan-in
  instances (catches a deleted aggregator M6, a carrier width regression M5).
- **Dual-domain cross-check**: a producer joining N legs must have a distinct bundle + domain + ack
  per leg.

**Machine evidence:** unmutated baseline PASS (14 checks, non-vacuous); the `/tmp`
`BB_SEMGATE_DESIGN_ROOT` negative-mutation suite is **20/20 caught** — including the seven the C3G
gate MISSED (M2, M5, M6, X1, X2, X3, X5). A gate check that can only pass is worse than no check;
every check is now negative-tested.

## 5. F-05 (HIGH) — M09/M12 dual-domain first-fault split into two physical bundles

**Defect:** M09 and M12 were listed in BOTH LEG_MEM and LEG_HIPI but had exactly ONE valid bit + one
payload bundle; M09 has no clk_hipi domain at all; there was no physical M09/M12→M13 port and no
per-side ack, so `assert_m09_first_fault_payload_hold_until_ack` was unbindable and a simultaneous
both-sides fatal lost one event.

**Closure:** each bridge now presents TWO independent per-domain bundles, each driven by its own
side's FSM, each with its own valid/payload/`event_epoch`/ack:
- **M09** → `m09_first_fault_*_gpgpu_o` (clk_gpgpu → **LEG_GPGPU**, ack `m09_first_fault_ack_gpgpu_i`)
  + `m09_first_fault_*_mem_o` (clk_mem → **LEG_MEM** via CDC-05, ack `m09_first_fault_ack_mem_i`).
  M09 is **removed from LEG_HIPI** (it has no clk_hipi domain) — now LEG_GPGPU + LEG_MEM.
- **M12** → `m12_first_fault_*_hipi_o` (clk_hipi → **LEG_HIPI** via the dedicated `u_ff_cdc_hipi`, NOT
  the M13 data mailbox) + `m12_first_fault_*_mem_o` (clk_mem → **LEG_MEM** via CDC-05).
- `arch_spec/ID/error_code.yaml` 0x35 leg map updated to `[LEG_GPGPU, LEG_MEM, LEG_HIPI, LEG_CTRL]`
  with a `disambiguator` documenting the M09/M12 side-fold. Cross-authority C10 PASS (the impl
  `first_fault_event.yaml` and expected `error_code.yaml` agree, two separate files).
- "NO scalar bundle spans two domains" stated on both bridges; each side stamps its own
  `current_epoch_<side>_i`.

## 6. F-06 (HIGH) — M07 per-slave watchdog width / `>=` / no-wrap

**Defect:** `M07 FSM.md` fired on `watchdog_count==256` with no declared width and exact `==`; 256 is
a power of two, so a natural `[7:0]` counter (max 255) can NEVER equal 256 → the per-slave AXI-Lite
response watchdog never fires → a stuck M05/M08 slave hangs the ctrl fabric silently and the M07
first-fault leg (`0x67 CTRL_FABRIC_WATCHDOG`) is dead. Exactly the `count[N:0]==THRESHOLD` class fixed
for M10/M13/M16 but left behind for M07.

**Closure:** `watchdog_count_q[8:0]` (9-bit, `2^9=512>256`) declared in all six M07 files; the compare
is `>= WATCHDOG_TIMEOUT (9'd256)` (FSM.md §state-table + datapath + tasks); saturating/no-wrap; new
`assert_m07_watchdog_no_wrap` + `assert_m07_watchdog_fires_at_256` (reachability). Revision stamped
`c3h-...-f06`.

## 7. F-07 (HIGH) — M11 (and M12 hipi side) independent first-fault escape

**Defect:** M11 (and the M09/M12 hipi side) routed the first-fault payload "through the existing M13
ctrl req/ack CDC path", but that path is strictly single-outstanding and enters
EPOCH_DRAIN/EPOCH_FATAL on fault — exactly the state correlated with the faults the leg exists to
report → the escape was not independent, not bounded under its own fault, and could self-lock.

**Closure:** the M11 first-fault payload rides a **dedicated 168-bit `u_ff_cdc_hipi` cbb_req_ack_sync
(clk_hipi→clk_sys), NOT the M13 120/51 control mailbox** — bounded even when M13 is
busy/EPOCH_DRAIN/EPOCH_FATAL; new `assert_m11_first_fault_escape_independent_of_ctrl_mailbox`. The
M12 hipi side (F-05) shares the same dedicated crossing. The bare 1-bit `first_fault_o`/`sticky_event`
strobe is retained only as a local event flag; the record travels on the dedicated bundled crossing.


## 8. F-08 (MEDIUM) — M05 retired 4-leg producer-set residue

**Defect:** M05 MAS/§11.3 still described a 4-producer set (`M04 > M14 > M08 > M02` order) from the
C3F seed, contradicting the C3G/C3H 14-producer/7-leg set — an RTL agent reading M05 would wire the
wrong (incomplete) arbitration.

**Closure:** M05 MAS.md §1/§5/§11.3.2 rewritten to the 14-producer set across the 7 aggregator legs;
the tiebreak is now the **7-way FROZEN leg order** `LEG_SEC > LEG_MEM > LEG_GPGPU > LEG_HIPI >
LEG_CTRL > LEG_CLK > LEG_DFT`, explicitly REPLACING the retired 4-producer order (§11.3.2 carries the
"REPLACES the retired 4-leg order" note). M05 §1/§5 both state the aggregation lives in M01 and M05
latches ONE post-arbitration payload (does not merge raw legs itself).

## 9. F-09 (MEDIUM) — reset_cause / launch_sequence fault-atomicity honestly scoped

**Defect:** `first_fault_event.yaml` called FIRST_FAULT_RESET_CAUSE a "STICKY SNAPSHOT latched at
capture", but `fill_ownership` said the aggregator "stamps the current M02 reset_cause at capture"
and launch_sequence "at fault time" from live M02/M08 values — for a CDC-latent cross-domain fault
those clk_sys-live values at aggregation time are NOT the producer's fault-instant values, so the
"snapshot" claim was false for exactly the cross-reset case the RAS record exists to diagnose.

**Closure (review option (b) — document the honest semantic):** `reset_cause_note` + `fill_ownership`
now state explicitly that **reset_cause[7:0] and launch_sequence[31:0] are NOT producer-fault-atomic**
(`fault_atomic: false`) — they are best-effort-live at AGGREGATION time; only the 4 producer-sourced
fields {fault_code, requester_id, address, syndrome} + `event_epoch[15:0]` are frozen atomically in
the producer domain (`event_epoch` carries `fault_atomic: true`). Consumers needing the fault-instant
epoch read `event_epoch` (producer-atomic), documented in both the YAML and the M05 §11.3 bit-map row.
No false atomicity claim remains.

## 10. F-10 (MEDIUM) — multi-producer leg source-domain merge home

**Defect:** LEG_MEM (4 producers) and LEG_HIPI (3 producers) fan multiple producers into one CDC
crossing, but no module owned the in-domain N→1 merge and no ports existed for it.

**Closure:** `module_tree.md` M01 aggregator declares **per-source-domain N→1 priority-merge
sub-aggregators (one per leg's source domain) BEFORE the CDC crossing**, with real producer input
ports for all 14 (enumerated) and the M01 MAS §5/§8 port table as the concrete home;
`first_fault_event.yaml` marks each of the 7 aggregator legs as a same-domain priority-merge
sub-aggregator in M01.

## 11. F-11 / F-12 (LOW) — M02 PLL prose parity + `==`→`>=` counter guards

**F-11:** `mas/M02_clock_reset_manager/datapath.md` PLL prose is now the full C3G mutually-exclusive
COMPLETE priority ladder (P1 `locked_ref_sync` at any count incl. ==130 → lock-wins-at-exact-deadline;
P2 `locked==0 ∧ count>=130` → FATAL; P3 count++), identical to FSM.md §8 — the pre-C3G
`(locked==1 ∧ count>=130)` undefined hole is closed in the prose too.

**F-12:** the two M02-owned sequencer-extension counters use explicit width + `>=` + no-wrap:
`order_wait_count_q[d][6:0]` fires on `>= ReleaseOrderTimeoutCycles (7'd64)`,
`recover_retry_count_q[d][1:0]` fires on `>= AliveRecoverMaxRetries (2'd3)`; new
`assert_m02_order_wait_count_no_wrap` + `assert_m02_recover_retry_count_no_wrap`. (The
`drain_count_q`/`hold_count_q` `==` compares live inside the frozen reused
`cbb_reset_domain_controller` and are explicitly out of M02's edit scope — disclosed, not changed.)

## 12. F-13 / F-14 (LOW) — governance residue

**F-13:** `mas/mas.json` M05 `g3_round_a_2026_07_12` block gained a `_status` provenance marker: its
`irq_driver_equation` + `ports_added` naming `m08_first_fault_valid_i` are PROVENANCE-ONLY round-a
history (SUPERSEDED by C3A CSR-name form + C3F H-01 port retirement), NOT a live port contract — an
RTL grep for `m08_first_fault_valid_i` as an active M05 input = 0.

**F-14:** `module_tree.md` reused-CBB inventory row now lists M01 (×5 first-fault leg CDC fan-in,
DataWidth=168, the 5 named instances) + M13 (×2, 120/51); the `m05_first_fault_log_o` note records
the true prior width (64) and the intentional 36-bit lossy-summary redefinition.

## 13. Constraints honored

- Frozen black-box RTL (`rtl/gpgpu/**`, `rtl/dram/**`) **byte-identical** (git-verified: staged-add
  only, no working-tree modification).
- No `.claude/**` change (no gpgpu-specific harness edits). No handoff opened/closed. `ready-for-rtl`
  **NOT opened**.
- mas.json freshness + Nix self-hash fully recomputed and self-consistent (non-self drift 0 / 129
  checked / 0 missing; self-hash recompute MATCH — stable fixed point).
- All Python via `BB_CAD_PYTHON` (.venv). No `rm` (hook-safe; `mktemp` for gate evidence).
- Main agent independently reproduced every verification (parse, RDL elaboration, gate, mutation
  suite, freshness, frozen-RTL, 18×6) rather than trusting worker self-reports.

## 14. Residual / disclosed-not-closed

- **M10 fairness** remains a **G4 JasperGold open obligation** (OI ledger) — NOT claimed proven this
  round; no formal proof was run and none is asserted.
- **F-09 semantic** is closed by *honest documentation* (option (b)): reset_cause/launch_sequence are
  best-effort-live, not fault-atomic. If a future round wants fault-atomic reset_cause/launch_sequence,
  that requires per-producer sampling ports (a larger change) — deliberately NOT taken this round.
- **F-12** `drain_count_q`/`hold_count_q` `==` compares inside the frozen `cbb_reset_domain_controller`
  are disclosed as out-of-scope (frozen CBB internals), not changed.

## 15. Stop point

C3H fix work is complete and machine-green (14/14 gate, 20/20 mutation suite, 0 freshness drift,
stable self-hash fixed point, RDL 8 we-registers, frozen RTL byte-identical, 18×6 complete). Per the
standing spec-review-iteration policy, the correct next step is a **fresh independent recursive strict
re-review** (a new reviewer that inherits none of this round's CLOSED claims and re-derives from disk)
to confirm the fixes hold and introduced no regressions, then compute the harness gate
(`crit==0 && high<=2`) and the project strict gate (`crit==0 && high==0`). No review is auto-started
and `ready-for-rtl` stays closed — awaiting explicit user authorization for the re-review.
