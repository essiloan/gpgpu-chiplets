---
title: "GPGPU Chiplets — G3 Directed Fix Round C1 (fabric/CDC semantic closure)"
type: spec-fix-report
scope: G3_fabric_cdc_only
design: gpgpu_chiplets
created: 2026-07-12T03:14:43Z
prior_review: "spec_review_g3_recursive_post_round_b_20260712-022211Z.md (9 CRITICAL / 10 HIGH / 13 MEDIUM / 6 LOW)"
c1_in_scope: [RVA-01..RVA-12, RVC-01, RVC-02, RVB-01, RVG-02]
c1_resolved: all in-scope + RVDr-01/02 (regression-caught)
ready_for_rtl_claimed: false
handoff_opened: false
residual_ledger_written: false
rtl_modified: false
claude_harness_modified: false
---

# G3 Directed Fix Round C1 — fabric/CDC semantic closure

> Directed fix round, fabric/CDC scope only. NO RTL, NO synthesis, NO bb-spec-review, NO `.claude/**`, NO ready-for-rtl.
> 3 parallel fix domains (A M10 fairness/formal · B M10 AXI protocol · C M09/M12/M14 drain+capacity) + 1 reconciliation pass + main-agent integration + Domain-D read-only regression.

## 0. Verdict

- **All in-scope findings RESOLVED**: RVA-01..RVA-12 (M10 fairness + AXI AW/W + fatal enum), RVC-01/02 (M09/M12 drain), RVB-01 (M14 8W capacity), RVG-02 (stale residual archived), + RVDr-01/02 (mas.json hollow-closure, regression-caught-and-fixed).
- **The post-Round-B review's 9 CRITICALs that were in C1 scope are closed.** The remaining HIGHs (RVD-01/02 RDL, RVB-02 HIPI dedup, RVC-03/04 M11 coupling) are NOT in C1 scope → **deferred to Round C2**.
- Machine layer GREEN (freshness ok=true/0 drift; schema OK; 18×6 complete; frozen rtl zero diff; RDL 170/170). Markdown surface byte-consistent on the canonical enum + orphan-W withdrawal.
- **`ready-for-rtl` NOT claimed.** Stop at G3 user gate.

## 1. Closure matrix

| Finding | Sev | Closure (old → new) | Evidence |
|---|---|---|---|
| **RVA-01** | CRIT→closed | "bounded-service proven at spec altitude" in 6 locations → stripped; every property now "TARGET; formal proof OBLIGATION OI-M10-ARB-BSV-01, NOT yet proven" | M10 MAS/FSM/verif/tasks + 2 SYS docs; grep-verified no non-negated "proven" |
| **RVA-02** | CRIT→closed | SVA semantically wrong/vacuous → rewritten with `assume` blocks (VALID-stable, registered grant, scoreboard-cap), ghost `awar_opp_cnt` counter (increments only on eligible-grant-opportunities), non-vacuous antecedent `(eligible_opp && waiter_eligible) \|-> eventually[0:BOUND] granted` | M10 verification §5.3 |
| **RVA-03** | CRIT→closed | Bound asserted-not-derivable → structural ≤15-line derivation: EQUAL-vs-HIGH = Q_HIGH+1 = 5; same-class RR = 2; independent of wall-clock cycles. `EQ_MAX_RIVAL_PER_AGE_CYCLE` + redundant formula deleted | M10 MAS §5.4 |
| **RVA-04** | CRIT→closed | 24576 sequential-drain + refill race → eliminated: bound is in **eligible-grant-opportunities** (slot-full cycles don't count); **next free slot reserved for the forced winner** (HIGH cannot refill) | M10 MAS §5; `assert_m10_slot_reservation_for_forced_winner_29` |
| **RVA-05** | CRIT→closed | Q_HIGH re-arm ambiguous → frozen: re-arm ONLY on the forced-grant handshake | `assert_m10_quota_rearm_only_on_forced_grant_30` |
| **RVA-06** | CRIT→closed | Orphan-W fabricated BID (collided with real ID pools) → **orphan-W path WITHDRAWN entirely**. M10 never generates B without accepted AW, never fabricates/reserves a BID. Pure invariant `assert_m10_no_b_without_aw_context_14b` retained | M10 FSM §7 (withdrawn), §10.4; reconciliation Decision 2 |
| **RVA-07** | CRIT→closed | W-gate 8-cycle orphan terminal DEADLOCKS under saturation (8 < spec's own 24583) → 8-cycle terminal + W_GATE_ORPHAN_THRESHOLD WITHDRAWN; W-before-AW = registered WREADY backpressure + `aw_boost_req[N]` AW priority-boost (progress path). Master abandonment handled by M09/M12 drain (RVC-01/02) | M10 FSM §10.3, datapath §7.1 |
| **RVA-08** | HIGH→closed | WREADY comb-loop risk → `WREADY_N` is a registered output (SYS-055); `assert_m10_wready_n_registered_28` | M10 FSM §10.2, datapath §7.1 |
| **RVA-09** | HIGH→closed | w_gate comb/FSM dual definition → single registered form (pure function of scoreboard state); GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED FSM removed | M10 FSM §10.1, datapath §7.1 |
| **RVA-10** | HIGH→closed | WLAST-stall vs per-slot timeout double-synth → per-slot `frozen` latch (scoreboard 25→26b); first terminal latches + FREEZES all other watchdogs; `assert_m10_timeout_count_freezes_on_synth_27` | M10 FSM §3.1/§5/§8, datapath §8 |
| **RVA-11** | HIGH→closed | `fabric_fatal_o[3]` shared bitmap → mutex `fabric_fatal_cause_o[2:0]` 5-value enum (NONE/SECURITY/PROTOCOL/TIMEOUT/RESERVED), no bit reuse; cause→enum mapping consistent across all 9 M10+fabric files | reconciliation Decision 1; `assert_m10_fatal_cause_enum_mutex_29` |
| **RVA-12** | MED→closed | W_GATE_ORPHAN_THRESHOLD derived from unproven W_max_awar → moot (threshold withdrawn with RVA-07) | — |
| **RVC-01** | CRIT→closed | M09 reset_epoch_handoff DRAIN unbounded → EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL; `M09_DrainTimeoutCycles = 32×58+4 = 1860` (derived, not copied from M13's 32); timeout→poison+stale-drop→EPOCH_FATAL (cold-POR-only) | M09 FSM §2; REQ-M09-F05; `assert_m09_drain_timeout_fatal_1860_12` |
| **RVC-02** | CRIT→closed | M12 same → `M12_DrainTimeoutCycles = 128×58+4 = 7428` (4× M09, deepest FIFO); REQ-M12-F04; `assert_m12_drain_timeout_fatal_7428_12` | M12 FSM §2 |
| **RVB-01** | HIGH→closed | M14 pending-tag depth=8 vs 24 concurrent AW → frozen capacity contract: `awready=0` at 8W-full (legal AXI backpressure, no 9th AW); bounded drain (8×4096=32768 cyc); wr_rsp_tag↔AXI BID one-to-one | M14 MAS §2/§3, FSM §3/§6; REQ-M14-F08; `assert_m14_awready_low_at_8w_full_20`, `_no_completion_lost_21`, `_tag_b_one_to_one_22`, `_8w_backpressure_deadlock_free_23` |
| **RVG-02** | MED→closed | Stale `.handoff/spec_review_residual.md` (claimed hollow PASS) → archived to `closed/spec_review_residual_20260712_superseded.md` + close-log entry; active `.handoff` now clean | `.handoff/closed/`, `handoff_log.jsonl` |
| **RVDr-01** | CRIT→closed | mas.json carried withdrawn Round-B M10 keys (24583/AGE_MAX/8-cycle-orphan/cbb_aging_override/GATE_* FSM) as LIVE siblings of round_a/round_c1 → **tombstoned** under `withdrawn_round_b_2026_07_12_superseded_by_round_c1` (provenance-only); 0 live round_b keys at M10 top level | mas.json M10 module (regression-caught by Domain D, fixed by main agent) |
| **RVDr-02** | MED→closed | `params_added_round_b` (AGE_MAX/W_max_awar/24576/24583/8) → inside the same tombstone | mas.json (with RVDr-01) |
| **RVDr-03** | LOW→deferred | Two "no-B-without-AW" assertion IDs not cross-referenced between verification.md and FSM.md → Round C2 traceability nicety | — |

## 2. Cross-domain reconciliation (adjudicated by main agent)

Domains A and B diverged on 2 points; main agent adjudicated + a reconciliation pass applied the canonical decisions across all 9 M10+fabric files:
- **Enum**: canonical 5-value `fabric_fatal_cause_o[2:0]` (NONE/SECURITY/PROTOCOL/TIMEOUT/RESERVED) with decode/firewall/stale-epoch/late-real/B-without-AW → PROTOCOL; service-timeout/WLAST-stall → TIMEOUT; firewall-2'b11 → SECURITY. (A's 5-value-but-folded-decode-to-NONE + B's 6-value both collapsed to this.)
- **Orphan-W**: B's literal withdrawal wins. M10 has no orphan-W path; abandonment handled by M09/M12 drain.

## 3. Modified files

- M10: `mas/M10_axi_mem_fabric_2m1s/{MAS,FSM,datapath,verification,tasks}.md`
- SYS fabric: `arch_spec/SYS/{dual_axi_fabric_contract,axi_channel_ownership_and_burst_contract,memory_ownership_and_firewall_contract,minimal_address_firewall_contract}.md`
- M09/M12: `mas/M09_gpgpu_mem_cdc_bridge/{6}.md`, `mas/M12_hipi_mem_cdc_bridge/{6}.md`
- M14: `mas/M14_dram_stack_controller/{6}.md`
- CDC: `arch_spec/SYS/clock_reset_crossing_matrix.yaml`, `arch_spec/SYS/dram_stack_controller_contract.md`
- Integration: `mas/mas.json` (round_c1 fields + round_b tombstone + hash refresh), `mas/mas.md` (M10 row + Round C1 note), `arch_spec/SYS/{open_item_ledger,ppa_budget}.yaml`
- RVG-02: `.handoff/spec_review_residual.md` → `.handoff/closed/...`; `.handoff/handoff_log.jsonl`

## 4. Machine verification (real results)

```
$ $BB_CAD_PYTHON /tmp/babel_round_c1_integrate.py + tombstone fix   # self-hash ef6703df…
$ $BB_CAD_PYTHON .claude/skills/bb-mas/scripts/verify_mas_outputs.py --mas-path mas/mas.json
  → ok=true, checked=124, drift=[], missing=[]
$ git diff --stat designs/gpgpu_chiplets/rtl/gpgpu designs/gpgpu_chiplets/rtl/dram → (empty)
```
- mas.json M10: 0 live round_b keys at top level; tombstone present; `g3_round_c1_2026_07_12` active; `withdrawn_in_round_c1[]` lists the 8 withdrawn concepts.
- Markdown: every active 24583/AGE_MAX/W_GATE_ORPHAN_THRESHOLD/fabric_fatal_o[3] occurrence is inside a `>` blockquote withdrawn/collapse note (verified live by Domain D); no non-negated "proven".
- Enum byte-identical 5-value across M10 MAS §1/§6 + FSM §11 + datapath §9 + verification + tasks + all 4 SYS docs.
- M09/M12 drain: EPOCH_FATAL present; DrainTimeoutCycles 1860/7428 derived (formula in FSM §2.2).
- M14 8W: W_PENDING_TABLE_DEPTH=8; awready=0 at 8W-full; tag↔B one-to-one.
- Round A regression: 25b sideband (126/1178/35/126/1060), TSV 2342, pin 2645, HIPI seq/dedup, 46-port GPU, RDL reset= — all intact (C1 was fabric/CDC-only).

## 5. Remaining findings (NOT in C1 scope → Round C2)

| ID | Sev | defect |
|---|---|---|
| **RVD-01** | HIGH | descriptor↔RDL offset/name mismatch (15 conflicting CSR slots + 6 missing csr_names) → breaks `gpgpu_cmd_csr_adapter` |
| **RVD-02** | HIGH | RDL pulse outputs `doorbell_commit_req`/`first_fault_clear_req` commented-out, not field definitions |
| **RVB-02** | HIGH | HIPI dedup cache eviction race (query-vs-evict priority undefined) |
| **RVC-03** | HIGH | M11 LINK_DOWN recovery arc "if not recovered" vacuous/omitted |
| **RVC-04** | HIGH | M11 arq→link coupling signal undefined (`assert_m11_arq_retry_semantics_9` unprovable) |
| RVB-03/04/05/06 | MED/LOW | dedup cache capacity derivation; seq wrap invariant; **CRC9 init/reflect/final-xor UNFROZEN** (RVB-05 — 100% CRC fail risk); link_epoch bump |
| RVC-05..08 | MED | M18 FPP "SOLE exit" wording; M11 LINK_DOWN bound unquantified; M02 order-blocked no local terminal; M14 thermal-latched conflation |
| RVC-09/10 | LOW | M18 0-data frame; M15 refresh-collision trigger wording |
| RVD-03..08 | MED/LOW | IRQ equation source ambiguity; DECERR/SLVERR encoding contradiction; PPA block-count 8-vs-9; traceability by_domain miscount; CSR width inflation |
| RVDr-03 | LOW | two "no-B-without-AW" assertions not cross-referenced |

## 6. Constraints honored
NO RTL · NO synthesis · NO bb-spec-review · NO residual ledger · NO handoff open/close (only the stale-residual archive, RVG-02) · **NO `.claude/**` modification** · NO ready-for-rtl. Frozen `rtl/gpgpu/**`+`rtl/dram/**` zero git diff. The formal M10 proof stays an honest OBLIGATION (OI-M10-ARB-BSV-01), not proven.

## 7. Stop point
**G3 user gate.** C1 closed the fabric/CDC surface (all 9 in-scope CRITICALs + coupled HIGHs + RVG-02 + the regression-caught mas.json hollow-closure). The RDL/CSR (RVD), HIPI-dedup/CRC (RVB-02..06), and FSM-tail (RVC-03..10) findings remain for **Round C2**. A fresh strict spec-review after C2 is a separate round requiring user authorization.
