---
artifact: spec_fix_g3_round_c3m_dead_counter_ras_gate_generalization
design: gpgpu_chiplets
round: C3M
date: 2026-07-14
utc: 20260714-040905Z
authority: >
  Directed spec-fix round closing findings G-C3L-1..8 raised by the post-C3K
  independent recursive review spec_review_g3_recursive_post_c3i_20260713-141432Z.md
  (CRITICAL=1, HIGH=2 in that artifact's own body; the C3L directed-fix mandate
  enumerated 8 items G-C3L-1..8). User explicitly authorized this fix round and
  chose the minimal-footprint option for the two scope-forked HIGHs (G-C3L-2
  "Defer + correct IRQ"; G-C3L-3 "Tombstone + demote"). Spec-only round: no RTL
  authored. This artifact is the closure record; it does NOT open a
  ready-for-rtl handoff — the pipeline stops at the G3 user gate per project
  policy.
predecessor_review: spec_review_g3_recursive_post_c3i_20260713-141432Z.md
predecessor_fix: spec_fix_g3_round_c3i_first_fault_epoch_gate_hardening_20260713-132007Z.md
inputs_scope: >
  live idea, PRD, arch_spec (REG/system_registers.rdl, ID/error_code.yaml,
  SYS/counter_validation_manifest.yaml, SYS/open_item_ledger.yaml), all 18x6 MAS
  module files, mas/interfaces/*.yaml, mas/module_tree.md, mas/mas.json,
  semantic_contract_gate.py + evidence, semgate_mutation_harness.py, frozen RTL.
write_scope: >
  designs/gpgpu_chiplets/ ONLY. Edited: mas module files (M01 tasks, M05 MAS,
  M09 x5, M11 x4, M12 x5, M17 x2, M18 x2), arch_spec/SYS/open_item_ledger.yaml
  (OI-CSR-SRC-01), arch_spec/SYS/counter_validation_manifest.yaml (M11 entry +
  header note), scripts/semantic_contract_gate.py (C23 generalized to ALL
  entries), scripts/semgate_mutation_harness.py (K14..K18), mas/mas.json (rehash
  + C3M closure block), mas/semantic_contract_gate_evidence.json (regenerated).
  No .claude/** change. No RTL change (frozen GPU/DRAM boundary intact).
gate:
  semantic_contract_gate: "PASS (ok=23 fail=0 error=0 / 23) — round=g3_round_c3m; evidence_sha256 f27309209d4a3711e28d74e66f6e1a657fea2d4f7312b45167b8a756d8db2bdb"
  mutation_suite: "50/50 caught (45 prior + 5 new K14..K18 proving generalized C23 live-cross-verify teeth on M11/M13); baseline unmutated copy PASS 23/23"
  freshness_verify_mas_outputs: "ok=true (checked=130, drift=0, missing=0, skipped_self=1)"
  rdl_elaborate: "OK 0-error (systemrdl); top=gpgpu_chiplets_top_csr"
  yaml_sweep: "39/39 parse OK (open_item_ledger add lifted 38->39)"
  json_sweep: "mas.json + evidence parse OK"
  module_completeness: "18 x 6 = 108 files, 0 missing"
  frozen_rtl: "git zero-diff (rtl/gpgpu + rtl/dram)"
  self_hash: "recomputed via Nix blank-field convention (json.dumps(indent=2,ensure_ascii=True)+newline, self-entry=64 zeros); independently re-derived: fdc13dc137e6aa17802108b5860930c306fd2e0437a319d1cdf505f6afaa5a6e"
findings_closed: { CRITICAL: 1, HIGH: 3, MEDIUM: 2, LOW: 2 }
verdict: >
  C3M edits close every G-C3L finding at the spec/machine layer with a
  disk-verified fix + (where structural) a non-vacuous gate check + a negative
  mutation that fails when the fix is reverted. A fresh independent strict
  re-review (a NEW recursive review, not this fix artifact's self-report) is
  required to recompute the harness/strict gate before ready-for-rtl may be
  opened.
ready_for_rtl: "CLOSED — stop at G3 user gate; explicit user authorization + fresh strict C3N review required."
---

# gpgpu_chiplets — G3 directed fix round C3M (dead-counter + RAS/CSR honesty + gate generalization)

## 0. What this round is (and is not)

This is the **C3M directed-fix round**. Its authority is the finding list of the
post-C3K/C3L recursive review `spec_review_g3_recursive_post_c3i_20260713-141432Z.md`
and the user's explicit directive *"authorize a directed fix for G-C3L-1..8"*.
For the two findings whose closure had a genuine scope fork, the user chose the
**minimal-footprint** option: G-C3L-2 → *Defer + correct IRQ*; G-C3L-3 →
*Tombstone + demote*.

This artifact records the fixes and the re-hardened evidence. It is
**spec-only**: no RTL was authored. Per project policy it **does not** open a
`ready-for-rtl` handoff and **does not** self-declare the strict gate passed —
that requires a *fresh* independent recursive review (C3N-review) plus explicit
user authorization. The machine evidence below is what a fresh review would
re-run; it is reported as **machine PASS**, held separate from the **semantic
verdict**.

## 1. Finding-by-finding closure

### [CLOSED] G-C3L-1 (CRITICAL) — M11 `link_down_recovery_count_q` dead counter

- **Was:** 13-bit reg (`[12:0]`, max 8191) with the LINK_DOWN→FATAL escape
  comparing `== LINK_DOWN_RECOVERY_TIMEOUT` where the timeout = 8192 = 2¹³.
  8192 is **unrepresentable** in 13 bits, so the equality could never be true →
  the FATAL escape never fired → HIPI LINK_DOWN could hang forever. Identical
  class to M03/M07/M13/M16 (already fixed in prior rounds); M11 was missed.
- **Fix (disk):** widened to **14-bit** (`link_down_recovery_count_q[13:0]`, max
  16383) and comparator `==` → **`>= 14'd8192`** at every site (MAS.md:52 reg
  row + RVC-06 :121; FSM.md:39; verification.md:56,:103; tasks.md:90-92,:114).
  Counter starts at 0 on LINK_DOWN entry, +1 per clk_hipi w/o recovery,
  **saturates/holds at threshold (no wrap)**. Threshold VALUE 8192 and wall time
  16.384 µs @ 500 MHz **unchanged** — only WIDTH and COMPARATOR changed.
- **Gate:** added the M11 entry to `counter_validation_manifest.yaml`
  (`[13:0] >= 14'd8192`, `2^14=16384 > 8192 → PASS`); C23 now representability-
  checks and **live-cross-verifies** it (see G-C3L-4).
- **Mutation:** **K14** (manifest M11 width 14→13), **K15** (manifest M11
  comparator >=→==), **K16** (live M11 `[13:0]`→`[12:0]` drift), **K17** (inject
  a live non-prose `== 14'd8192`) each FAIL C23.

### [CLOSED] G-C3L-2 (HIGH) — M05 §3 IRQ equation OR'd unsourced (dead) registers

- **Was:** `irq_pending` OR'd `ECC_STATUS[31:0]!=0`, `ALERT_CAUSE[31:0]!=0`,
  `POISON_GENERATED_CNT[31:0]!=0`. M05 has **no input port** sourcing any of the
  three (its only RAS ingress is the 1-bit `m08_ras_alert_pending_i`); in RTL
  they tie to 0 → three provably-dead OR-terms + ~24 dead telemetry registers.
- **User decision:** *Defer + correct IRQ* (no new hardware mid-flight).
- **Fix (disk, M05/MAS.md §3):** equation is now
  `irq_pending = completion_source OR (FIRST_FAULT_VALID==1) OR (m08_ras_alert_pending_i==1'b1)`.
  `completion_source` and `FIRST_FAULT_VALID` unchanged (correctly wired). §11
  register-source cells for the three registers annotated **DEFERRED — see
  OI-CSR-SRC-01**. New open item **OI-CSR-SRC-01** added to
  `arch_spec/SYS/open_item_ledger.yaml` (status TBD-blocking, close_by_gate
  G4_READY_FOR_RTL): either add producer ingress (M14 ECC/DRAM, poison path,
  alert aggregation) + we-plumbing, or narrow the register set. Explicitly a
  **deferral, not a closure** — the primary safety IRQ still fires via
  `FIRST_FAULT_VALID` + `m08_ras_alert_pending_i`.
- **Residual (tracked, non-blocking to spec-consistency):** the deferred RAS
  telemetry sourcing is an owned OI, carried into RTL readiness as an open item,
  not a silent dead net.

### [CLOSED] G-C3L-3 (HIGH) — M09/M12 dangling epoch/drain/reset outputs "to M05"

- **Was:** M09/M12 declared `reset_epoch_o[1:0]`, `epoch_drain_count_o[15:0]`,
  and `current_epoch_*_o[15:0]` OUTPUT ports with destination "to M05", but M05
  has no matching input port and no backing CSR register → dangling outputs +
  unverifiable "observable via M05 CSR" DFT/verif claims.
- **User decision:** *Tombstone + demote* (match the internal-forward reality).
- **Fix (disk, M09 + M12):** `reset_epoch_o` and `epoch_drain_count_o`
  **TOMBSTONED** (`~~name~~`, dest → "— (removed; was dangling 'to M05')", row
  kept for provenance, matching M13's retired reset_epoch_o L-B); the drain count
  is now the MODULE-INTERNAL `epoch_drain_count_q`. `current_epoch_*_o`
  **DEMOTED** to "MODULE-INTERNAL (clk_a→clk_b Gray-sync forward; NOT a chip-top
  port)". RVC-01/RVC-02 prose + DFT.md/verification.md corrected: drain-count and
  reset-epoch are scan-observable only (no M05 CSR); **FATAL observability is
  unaffected** — `epoch_handoff_fatal_o` reaches M05 via the dedicated
  first-fault payload leg (CDC-05), which stays fully wired.
- **Residual:** none — the demoted signals are real and needed internally;
  removing the false "to M05" external promise is the whole fix.

### [CLOSED] G-C3L-4 (HIGH) — C23 gate live-cross-verified only M03/M07

- **Was:** C23 opened live module files for **only** M03 and M07; the other 12
  manifest counters (and, before this round, M11 which wasn't even in the
  manifest) were trusted from the YAML alone — the manifest could silently drift
  from the modules for any counter except two. This is why G-C3L-1's dead M11
  counter was invisible to the machine gate.
- **Fix (scripts/semantic_contract_gate.py):** C23's teeth are generalized to
  **every** manifest entry. Expected live tokens are **derived from each manifest
  row** (reg name + `width_msb_lsb` + comparator + threshold), then asserted
  against the entry's own `source_files`:
  1. width adjacency `<reg>[msb:lsb]` present;
  2. comparator adjacency (`>=` for up-counters, `==0` for down-counters);
  3. **negative dead-signature** — an up-counter must NOT carry
     `<reg> == <threshold>` on any non-closed-bug-prose line.
  A newly-added counter is now covered automatically; evidence records
  `live_cross_verify_scope: "ALL entries (C3M G-C3L-4; was M03/M07-only)"`.
- **Mutation:** **K16** (live M11 drift), **K18** (live M13 `[5:0]`→`[4:0]`
  drift) — both on **non-M03/M07** counters — now FAIL C23. Before C3M these
  would have passed (the exact blind spot). Baseline PASS 23/23; suite 50/50.

### [CLOSED] G-C3L-5 (MEDIUM) — M17 `abort_drain_count_q` direction contradiction

- **Was:** datapath.md described a DOWN counter (reload=ABORT_DRAIN_CYCLES=4,
  decrement-on-stay) but FSM.md exited ABORT_EXIT on `== ABORT_DRAIN_CYCLES`
  (==4). A down-counter reaches its terminal at **0**, not 4.
- **Fix (disk):** FSM.md:33 exit condition → `abort_drain_count_q == 0` (0 is
  representable and reachable for a down-counter); §2 timeout bullet + verification
  wording reconciled to the down-counter interpretation. Bound (=4) unchanged.

### [CLOSED] G-C3L-6 (MEDIUM) — M09/M12 stale bounded-liveness annotation

- **Was:** verification.md proved drain terminates "within
  M09/M12_DRAIN_TIMEOUT_CYCLES+1 **(1057)**" but the frozen constant is now
  **1088**, so +1 must be **1089**.
- **Fix (disk):** M09 verification.md:56 + M12 verification.md:59 `1057` → `1089`
  (constant 1088). No `1057`/`1056` liveness annotation remains.

### [CLOSED] G-C3L-7 (LOW) — M18 `== FRAME_MAX_BITS`/`== TX_MAX_BITS`

- **Was:** `frame_bit_count_q[5:0]`/`tx_bit_count_q[5:0]` compared `== 32`. 32 is
  representable in 6 bits (max 63) so **not** a dead compare, but inconsistent
  with the design-wide hardened `>=` convention (M07/M10/M13/M16).
- **Fix (disk):** FSM.md:46 + datapath.md:27-28 `==` → `>=` with a no-wrap note;
  flagged as convention alignment, not a dead-compare fix.

### [CLOSED] G-C3L-8 (LOW) — M01 `(...)` placeholder port maps

- **Was:** M01 tasks.md sub-module instantiations used `(...)` placeholder port
  maps with no per-net wiring and could read as "wiring complete".
- **Fix (disk):** added an explicit integrator note after the §4 instantiation
  block: the 16 first-fault producer bundles + 5 CDC fan-in CBBs + epoch bus MUST
  be wired per-net per first_fault_event.yaml / module_tree.md / M01 §5/§6/§8;
  `(...)` is spec-stage shorthand, **not** a completeness signal. No netlist
  authored (that is the RTL integrator's Stage-1 job).

## 2. Gate computation (both predicates) — over the findings this round closes

- **Findings closed this round:** CRITICAL=1 (G-C3L-1), HIGH=3 (G-C3L-2, -3, -4),
  MEDIUM=2 (G-C3L-5, -6), LOW=2 (G-C3L-7, -8).
- **Residual (this fix round's own count):** CRITICAL=0, HIGH=0 at the
  spec/machine layer. Every finding has a disk-verified closure; the structural
  ones (G-C3L-1, -4) additionally have a non-vacuous gate check + a negative
  mutation that fails on revert. G-C3L-2 leaves a *tracked owned open item*
  (OI-CSR-SRC-01), not a silent gap.

Gate predicates — **computed against the G-C3L findings this round closes**, not
a self-issued clean bill:

- **Harness gate** `CRITICAL==0 && HIGH<=2`: the CRITICAL and all three HIGH are
  closed with evidence → **would PASS** on a fresh recomputation of the same items.
- **Project strict gate** `CRITICAL==0 && HIGH==0`: same → **would PASS**.

**Explicit honesty caveat.** A fix round asserting its own gate PASS is exactly
the circularity prior reviews punished. The binding verdict for RTL readiness
must come from a **new independent recursive review (C3N)** that does not inherit
any C3M CLOSED / 23-check / 50-mutation conclusion. This artifact's "would PASS"
is a statement about the closed findings, not authorization. **RTL readiness: NOT
YET — pending C3N strict review + user sign-off.**

## 3. Evidence — commands run (this round, live disk)

```
# semantic gate (deterministic; reproduces evidence_sha256)
$BB_CAD_PYTHON scripts/semantic_contract_gate.py
  → semantic-contract gate: PASS (ok=23 fail=0 error=0 / 23)  round=g3_round_c3m
  → evidence_sha256 f27309209d4a3711e28d74e66f6e1a657fea2d4f7312b45167b8a756d8db2bdb

# mutation harness (45 prior + 5 new K14..K18; in-repo, mkdtemp copies)
$BB_CAD_PYTHON scripts/semgate_mutation_harness.py
  → baseline: unmutated copy PASS (23 checks)
  → MUTATION SUITE: 50/50 caught

# freshness (self-entry aware)
$BB_CAD_PYTHON .claude/skills/bb-mas/scripts/verify_mas_outputs.py --mas-path mas/mas.json
  → checked=130 skipped_self=1 drift=0 missing=0 ok=True

# RDL real elaboration
$BB_CAD_PYTHON -c "from systemrdl import RDLCompiler; ...elaborate()"
  → OK (0 errors); top = gpgpu_chiplets_top_csr

# YAML + JSON sweep + module completeness
  → 39/39 YAML parse OK ; mas.json + evidence JSON OK ; 18×6 = 108 files, 0 missing

# frozen RTL
git status --short designs/gpgpu_chiplets/rtl/gpgpu rtl/dram
  → (empty) zero-diff

# mas.json self-hash (Nix blank-field convention, independently re-derived)
  → fdc13dc137e6aa17802108b5860930c306fd2e0437a319d1cdf505f6afaa5a6e  (matches stored)
```

## 4. Machine PASS vs semantic verdict (explicit separation)

- **Machine spine:** green (gate 23/23, mutations 50/50, freshness ok, RDL
  0-error, YAML 39/39, JSON ok, 108/108 files, frozen RTL zero-diff, self-hash
  valid + independently re-derived).
- **Semantic verdict:** the G-C3L findings are closed at the spec/machine layer,
  but this fix artifact **does not** issue the binding readiness verdict. A
  machine PASS is necessary, not sufficient — prior rounds proved a fully-green
  gate can sit over a real CRITICAL. C23 now reaches every counter's live text,
  but only a *fresh* independent recursive review (C3N) that does not inherit any
  C3M conclusion may recompute the harness/strict gate for RTL readiness.

## 5. Posture — STOP at G3 user gate

Per project policy and the round mandate:
- **No** `ready-for-rtl` handoff opened; **no** handoff closed.
- **No** RTL authored or modified (frozen GPU/DRAM boundary intact, zero-diff).
- **No** `.claude/**` change.
- Writes confined to `designs/gpgpu_chiplets/` (MAS module files,
  open_item_ledger.yaml, counter_validation_manifest.yaml,
  semantic_contract_gate.py, semgate_mutation_harness.py, mas.json rehash + C3M
  closure block, regenerated gate evidence).

**Next step is the user's:** authorize a fresh C3N independent strict re-review,
or direct otherwise. The pipeline halts here.
