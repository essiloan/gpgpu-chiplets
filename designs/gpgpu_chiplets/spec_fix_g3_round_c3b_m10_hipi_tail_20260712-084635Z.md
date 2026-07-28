---
title: "GPGPU Chiplets — G3 Directed Fix Round C3B (M10 fairness + HIPI + FSM-tail + PPA/OI)"
type: spec-fix-report
scope: G3_m10_hipi_fsm_tail
design: gpgpu_chiplets
created: 2026-07-12T08:46:35Z
prior_review: "spec_review_g3_recursive_post_c2_20260712-041758Z.md (3 CRIT / 4 HIGH / ≈19 MED / ≈20 LOW)"
prior_fix: "spec_fix_g3_round_c3a_control_rdl_20260712-071900Z.md (control-plane + RDL + mas.json authority)"
c3b_in_scope: [RA-01,RA-02,RA-03,RA-04,RA-05,RA-06,RA-07,RA-08,RA-09,RA-10,RA-11,RA-12,RC-01,RC-02,RC-03,RC-04,RC-05,RC-06,RC-07,RC-08,RC-09,RC-10,RC-11,RC-12,RC-13,RC-14,RC-15,RC-16,RB-07,RD-03,RD-04,RD-05,RD-06,RD-07,RD-08]
c3b_resolved: all in-scope
ready_for_rtl_claimed: false
handoff_opened: false
residual_ledger_written: false
rtl_modified: false
claude_harness_modified: false
idea_modified: false
rdl_elaboration: "systemrdl-compiler 1.32.2 ZERO-error (88 fields) — C3A regression PASS"
m10_reference_model: "two-requester BFS, 22 states / 66 transitions / 0 bound violations across 4 class contexts (spec-consistency evidence, NOT an RTL proof)"
nix_self_hash_round_c3b: "c0a205a7b0fa1dae02e31f26c798b7ab919822c7dbf560c37c49b00be230cb17"
---

# G3 Directed Fix Round C3B — M10 fairness + HIPI + FSM-tail + PPA/OI

> Directed fix round. NO RTL, NO `.claude/**`, NO idea/, NO synthesis, NO bb-spec-review, NO residual ledger, NO handoff, NO ready-for-rtl.
> 4 parallel fix domains (A M10 fairness/drain · B HIPI/CRC/link · C FSM/thermal/lifecycle · D PPA/OI) + main-agent adjudication, companion syncs, structured verification, M10 reference model, and hash refresh.

## 0. Verdict

- **All remaining post-C2 review findings RESOLVED** (RA-01..12, RC-01..16, RB-07, RD-03..08). Combined with C3A (control-plane/RDL/authority), the entire post-C2 CRITICAL/HIGH/MEDIUM/LOW surface is now closed at the directed-fix altitude.
- **M10 fairness reference model PASSES** (spec-consistency evidence): a two-requester BFS over the counter state space, held with stable classes per arbitration window, explored 22 reachable states / 66 transitions across all 4 class contexts with **0 bound violations** — `lost_opp[N]` never exceeds HIGH_RIVAL_MAX=4 / SAME_CLASS_MAX=1. This is evidence, NOT an RTL formal proof (that stays OI-M10-ARB-BSV-01).
- Machine layer GREEN: 35/38 structured checks PASS; the 3 non-PASS are verifier substring false-positives (1860/7428 appear only in "withdrawn…was dimensionally wrong" provenance; "clean_check" only in "prior claim was FALSE/WITHDRAWN" — manually confirmed). `verify_mas_outputs` ok=true/124/0 drift; Nix self-hash `c0a205a7…`; frozen rtl zero diff; C3A regression PASS (RDL 88 fields zero-error, M07 addr[15:12], single BRESP owner).
- **`ready-for-rtl` NOT claimed.** Stop at G3 user gate.

## 1. M10 fairness + drain (RA-01..12) — Domain A

| Finding | Closure | Evidence |
|---|---|---|
| **RA-01** | Scoreboard width unified to **28 bits** = `owner1 + axi_id6 + epoch16 + state3 + kind1 + terminal_latched1`. C1's 26 and Round-A's 25 were miscounts — tombstoned. | M10 MAS §3 / datapath §3 / DFT §6 / tasks §2 (all 28); `withdrawn_round_c3b_scoreboard_width_provenance` |
| **RA-02** | Fairness rewritten as an **inductive safety property (NO `eventually`)**: `lost_opp[N]` counter increments per accepted-grant-opportunity the continuously-eligible waiter loses to a rival; forbidden-state assertion `lost_opp[N] ≤ bound`; at-bound → `forced_grant_pending[N]`. BMC+k-inductible. | M10 MAS §5.3/§5.4; `assert_m10_opportunity_bound_safety` |
| **RA-03** | `eligible_opp` full definition: `(≥1 grant-eligible VALID requester: firewall+epoch+not-saturated) AND slot_allocatable AND registered_grant_commits` — not `any_valid && !slot_full`. | M10 MAS §5.3 (baked into the SVA antecedent) |
| **RA-04** | Both-HIGH → same-class RR (SAME_CLASS_MAX=1 each); Q_HIGH=4 applies ONLY when exactly one HIGH. | M10 MAS §5 step 1, FSM §12.2.4 |
| **RA-05** | Forced-waiter withdrawal escape: if the forced waiter de-asserts VALID / loses eligibility → reservation cancels, `lost_opp` resets, quota re-arms (no permanent HIGH block). | FSM §12.4; `assert_m10_forced_reservation_cancelled_on_withdrawal` |
| **RA-09** | Frozen priority: security/fatal > forced-slot reservation > W-before-AW `aw_boost` > normal quota/RR. aw_boost-vs-reservation conflict: reservation wins, aw_boost claims next free slot. Counting instant = registered-grant commit. | M10 MAS §5 step 4, FSM §12.2 |
| **RA-10/11/12** | Duplicate fairness assertions merged → one canonical `assert_m10_opportunity_bound_safety` (`_6`/`_23` are alias cross-refs). epoch-handoff fatal → PROTOCOL (C1, confirmed). freeze-on-first-terminal (C1, regression). | verification §1, FSM §9/§11 |
| **RA-07/08** | **M09/M12 drain re-derived dimensionally** to **1032 cycles both**: `MAX_PARALLEL_OUTSTANDING_DRAIN_TIME (1024, M10 per-slot service-timeout single-slot-lifetime) + CHANNEL_CONTENTION (4) + CDC_2STAGE_MARGIN (4)`. The C1 `FIFO_depth×58` (1860/7428) was dimensionally wrong (conflated FIFO beats with transactions; assumed serial drain when the M10 scoreboard drains ≤24 outstanding in parallel) — tombstoned. M12=M09 because both drain into the same M10 scoreboard (FIFO depth does not dominate). | M09/M12 FSM §2.2 (full breakdown + `withdrawn_round_c3b_drain_formula_provenance`); mas.json `_round_c3b_drain_rederivation` |

**Reference model** (`/tmp/babel_c3b_m10_ref_model.py`, spec-consistency evidence): per fixed class context (non/non, non/high, high/non, high/high), BFS the `(lost_m0, lost_m1, forced_m0, forced_m1, rr_last)` state space under all eligibility patterns and the frozen policy. Result: 22 reachable states, 66 transitions, **0 violations** of `lost_opp[N] ≤ {HIGH_RIVAL_MAX=4, SAME_CLASS_MAX=1}`. Classes are held stable per context (correct — they are stable per arbitration window in the 2-requester arch; an earlier free-flipping-class formulation produced spurious artifacts, corrected). NOT an RTL proof — OI-M10-ARB-BSV-01 remains open.

## 2. HIPI (RC-01..08/16) — Domain B

| Finding | Closure | Evidence |
|---|---|---|
| **RC-08** | CRC9 clean-check/residue claim **DELETED** (mathematically FALSE for the direct convention). RX rule = DIRECT recompute over the 389-bit field (`header[4:0]+seq[15:0]+payload[367:0]`, MSB-first) compared to `tail[8:0]`. 5 golden vectors unchanged (V1=0x000, V2=0x03B, V3=0x1D3, V4=0x107, V5=0x167 — the field-CRC values RX compares against). | hipi_external_paif_flit.yaml `rx_check`; M11 FSM §7 / datapath §1 |
| **RC-04** | LINK_DOWN recovery counter moved to **clk_hipi**; `LINK_DOWN_RECOVERY_TIMEOUT=8192 clk_hipi = 16.384 µs`; clk_sb sideband (alive/retrain) crosses via explicit 2FF (**CDC-11**). The prior unstated clk_sb→clk_hipi CDC is gone. | M11 FSM §1/§2, clock_reset_crossing_matrix.yaml CDC-11 |
| **RC-03** | `link_epoch_q` explicitly M11-owned (link FSM writer); distinct from M02 `current_epoch` (system reset epoch). "M02 source" removed. | M11 MAS §1.1/§3, hipi yaml |
| **RC-01** | `ack_lag_guard=16` decomposed per-component: width-conv 8 + ack-process 4 + evict-writeback 2 + safety 2 = 16 ≤ 16 → dedup depth stays **528**. | hipi yaml `ack_lag_guard_decomposition_rc01`; M11 FSM §4 |
| **RC-02** | Dedup storage frozen as **1R1W dual-port / register-file, read-before-write** (same-cycle query-before-evict in 1 cycle). Single-port-SRAM-with-same-cycle-claim PROHIBITED. | hipi yaml `storage_primitive_rc02`; M11 FSM §4 / DFT §3 |
| **RC-06** | `retrain_success = (&phy_lanes_trained_i) && phy_retrain_done_i`; clk_hipi level; PHY-blackbox source (OI-HIPI-001); timeout = LINK_DOWN_RECOVERY_TIMEOUT. New M11 ports `phy_lanes_trained_i[L-1:0]`, `phy_retrain_done_i`. | M11 MAS §1 |
| **RC-16** | Traffic-class order frozen: TC_RAS strict-highest > TC_CTRL = TC_WR = TC_RD round-robin below. `d2d_traffic_class_and_cn_mapping.md` corrected (was "TC_CTRL highest") + revision bumped. | d2d_traffic_class_and_cn_mapping.md, M11 FSM §5 |
| **RC-05/07** | FATAL globally prioritized over RETRAIN/recovery in all DRAIN-exit cases; "~16 µs" → "16.384 µs (~16.4 µs)". | M11 FSM §2/§3 |

## 3. FSM-tail (RC-09/10/11/13/14/15, RD-06) — Domain C

| Finding | Closure | Evidence |
|---|---|---|
| **RC-11** | M14 thermal gains a **cumulative-L2-residency** counter `l2_residency_accum_q[31:0]` (non-resetting across oscillation; clears only on cold-POR or a full 100k-cycle <85°C window). PRIMARY fatal trigger at `THERMAL_FATAL_L2_RESIDENCY_BUDGET=100000` → THERMAL_FATAL_LATCHED — closes the 94–96 °C infinite-oscillation hole. Consecutive-persist retained as secondary. | M14 FSM §5; `assert_m14_thermal_oscillation_reaches_fatal_25` |
| **RC-10/13** | M15 32-cycle refresh explicitly labeled **Phase-A abstract busy model** (real JEDEC tRFC owned by OI-MEM-006). Refresh-collision returns **SLVERR+poison both directions** (read rpoison, write wr_rsp_poison); DECERR reserved for decode-miss only. M14 §3 row 51 synced (write refresh-collision DECERR→SLVERR). | M15 FSM §2/§3; M14 FSM §3 (main-agent sync) |
| **RC-14/15** | M18 `fpp_clear_fatal_i` bound to M05 `dft_clear_authorized` pulse (lifecycle-gated at M05); FRAME_END reserved low-12 must be 0 else M18_FPP_BAD_END → FRAMING_ERROR_FATAL. | M18 MAS §1 / FSM §5; `assert_m18_frame_end_reserved_zero_18` |
| **RC-09** | M02 adds `fault_during_drain_fatal_o` + `alive_unrecoverable_fatal_o` local terminals (three total incl. C2 `order_blocked_fatal_o`); all clear cold-POR only. Honest clock-dead caveat for alive_recover (M03 C-04 backstop when the domain clock is truly dead). | M02 FSM §5; `assert_m02_fault_during_drain_local_terminal_observable_15`, `_alive_recover_local_terminal_observable_16` |
| **RD-06** | M04 fused-LOCKED one-way-fuse clarified: security-fuse LOCKED permanent across ALL cold-POR; strap-LOCKED clears at cold-POR iff re-sample valid AND no fuse blown; `lifecycle_q` held by register between cold-POR edges. | M04 FSM §5; `assert_m04_fused_locked_one_way_fuse_rd06_14` |

## 4. PPA / OI / authority (RB-07, RD-03/04/05/07/08) — Domain D

- **RB-07**: M05 tasks.md stale "RDL output first_fault_clear_req" comment corrected (M05 write-decode, not RDL output).
- **RD-03**: PPA books all C1–C3B structures (28b scoreboard, 528 dedup 1R1W, 349b snapshot, CDC mailbox both sides, 1032 drain, thermal L2-residency counter) as `status: unknown` — NO fabricated closure; block_counts stays 10/1/9.
- **RD-04**: `OI-M10-AW-W-GATE-01` added to the ledger (mirrors OI-M10-FAIRNESS-PROOF shape).
- **RD-05**: fairness OI `required_input` retargeted to the single `cbb_round_robin + Q_HIGH quota + forced-grant` wrapper + `assert_m10_opportunity_bound_safety` (withdrawn `cbb_fixed_priority` CBB reference removed).
- **RD-07**: OI audit — no mis-classification; OI-HIPI-001 confirmed to cover the new M11 PHY-abstraction input ports.
- **RD-08**: round_b `ppa_unknown_block_count: 8` annotated `_superseded` (C2 = 9); provenance-only.

## 5. Main-agent integration + companion syncs

- **Companion syncs** (flagged by domains): M09/M12 `tasks/datapath/verification/DFT` 1860/7428 → **1032** + dimensional pointer + assertion-ID rename (`_1860_`/`_7428_` → `_1032_`); M14 FSM §3 row 51 refresh-collision DECERR → SLVERR (RC-13 coupling).
- **mas.json**: `g3_round_c3b_2026_07_12` fields on M10/M11/M09/M12/M14/M02/M04/M18 + `closure_metadata_round_c3b_2026_07_12`; M09/M12 `DrainTimeoutCycles` → 1032 with re-derivation note; round_b count `_superseded` annotation; all non-self hashes + Nix self-hash recomputed → `c0a205a7…`.
- **mas.md**: Round C3B closure note appended.

## 6. Machine verification (35/38 PASS; 3 verifier false-positives)

```
PASS mas.json 18 modules · closure_metadata_round_c3b present
PASS M10 scoreboard=28 with field-sum · no live 25/26-bit · lost_opp safety counter present
PASS M09 drain=1032 dimensional · M12 drain=1032 dimensional
PASS M09/M12 datapath+DFT no live 1860/7428  (tasks.md "FAIL" = withdrawal-phrase false positive)
PASS CRC RX = direct recompute vs tail[8:0]  (clean-check "FAIL" = "prior claim was FALSE" false positive)
PASS LINK_DOWN 8192 clk_hipi · link_epoch_q M11-owned · dedup 1R1W · traffic-class TC_RAS
PASS M14 cumulative L2 residency + refresh SLVERR · M18 fpp_clear→M05 + FRAME_END reserved
PASS M02 3 local terminals · M04 fused-LOCKED one-way-fuse
PASS OI-M10-AW-W-GATE-01 in ledger · fairness OI → opportunity_bound · PPA books 28b/528/349b
PASS 18×6 complete · freshness 0 drift/0 missing · Nix self-hash reproducible (c0a205a7)
PASS frozen rtl zero diff
PASS C3A regression: RDL 88 regs zero-error · M07 addr[15:12] · M08 sole BRESP owner
PASS M10 active-node stale = 0
RESULT: 35/38 PASS (3 = confirmed verifier substring false-positives)
```
- **M10 reference model**: 22 states / 66 transitions / **0 bound violations** across 4 class contexts.
- `verify_mas_outputs` ok=true / 124 checked / 0 drift / 0 missing. Nix self-hash `c0a205a7b0fa1dae02e31f26c798b7ab919822c7dbf560c37c49b00be230cb17` reproducible.

## 7. Deferred (open items, NOT defects)

- **OI-M10-ARB-BSV-01** — fairness opportunity-bound formal proof (honest obligation; NOT proven; reference model is spec-consistency evidence only).
- **OI-M10-AW-W-GATE-01** — W-before-AW aw_boost forward-progress formal proof.
- **OI-PPA-001..003** — synthesis-measured PPA closure.
- **OI-CLK-002/004** — physical post-route timing evidence.
- **OI-HIPI-001/003, OI-MEM-006, OI-DFT-001..004** — PHY blackbox / product memory / DFT insertion (downstream).

## 8. Constraints honored

NO RTL · NO `.claude/**` · NO idea/ · NO synthesis · NO bb-spec-review · NO residual ledger · NO handoff · NO ready-for-rtl. Frozen `rtl/gpgpu/**` + `rtl/dram/**` zero git diff. All withdrawn values (25/26 scoreboard, 1860/7428 drain, CRC clean-check, fixed-priority arbiter) carry `>`-quoted / `withdrawn_*` / provenance markers. The M10 fairness proof stays an honest OBLIGATION.

## 9. Stop point

**G3 user gate.** Rounds C1 (fabric/CDC) + C2 (CSR/RDL/HIPI/FSM/bookkeeping) + C3A (control-plane/RDL/authority) + C3B (M10 fairness/HIPI/FSM-tail/PPA-OI) together close the entire post-C2 recursive review surface (3 CRIT + 4 HIGH + ≈19 MED + ≈20 LOW) at the directed-fix altitude, with a real systemrdl-compiler elaboration and an M10 fairness reference model as evidence. **`ready-for-rtl` is NOT opened.** A fresh independent recursive strict spec-review is a separate round requiring user authorization; only after it passes strict (CRITICAL==0, HIGH==0) and you separately authorize the handoff should `ready-for-rtl` open.
