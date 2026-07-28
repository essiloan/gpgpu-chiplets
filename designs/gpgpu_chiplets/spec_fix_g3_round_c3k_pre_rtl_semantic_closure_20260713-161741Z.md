---
artifact: spec_fix_g3_round_c3k_pre_rtl_semantic_closure
design: gpgpu_chiplets
round: C3K
date: 2026-07-13
utc: 20260713-161741Z
authority: >
  Directed spec/MAS/gate-writable fix round closing the findings raised by
  spec_review_g3_recursive_post_c3i_20260713-141432Z.md (the C3J review:
  CRITICAL=1, HIGH=2, MEDIUM=2, LOW=3; verdict STRICT-FAIL-AND-HARNESS-FAIL).
  Spec-only round: no RTL authored, no bb-spec-review run, no handoff opened or
  closed, no self-declared readiness. This artifact is the closure record; per
  project policy it STOPS at the G3 user gate and does NOT open a ready-for-rtl
  handoff.
finding_authority: spec_review_g3_recursive_post_c3i_20260713-141432Z.md
predecessor_review: spec_review_g3_recursive_post_c3i_20260713-141432Z.md   # C3J
predecessor_fix:    spec_fix_g3_round_c3i_first_fault_epoch_gate_hardening_20260713-132007Z.md
inputs_scope: >
  live C3J review artifact, M01/M02/M03/M05 MAS, all 14 current_epoch consumers,
  arch_spec/ID/error_code.yaml + requester_id_map.yaml, arch_spec/REG/system_registers.rdl,
  mas/interfaces/first_fault_event.yaml, cbb/rtl/cdc/cbb_req_ack_sync.sv,
  scripts/semantic_contract_gate.py + semgate_mutation_harness.py, mas/module_tree.md,
  mas/mas.json, frozen RTL.
write_scope: >
  designs/gpgpu_chiplets/ ONLY. Edited: mas/M03 six-file set (MAS/FSM/datapath/tasks/
  verification; DFT unchanged — no counter content), mas/M05_system_csr/MAS.md (§12/§13
  demoted to derived views), arch_spec/ID/error_code.yaml (fault_code_partition block),
  arch_spec/ID/requester_id_map.yaml (0xF0-0xFB sole owner), epoch-source cells in
  M08/M09/M11/M12 MAS (M05->M02), M02 MAS §7 fan-out (8->14 consumers) + tasks,
  M11 MAS/verification (HIPI serialization bound), governance cleanup in
  M02/M06/M07/M11/M13/M14/M16/M17/M18 MAS (frozen-matrix citations) + M15 tasks (DECERR),
  NEW arch_spec/SYS/counter_validation_manifest.yaml, scripts/semantic_contract_gate.py
  (C19-C23), scripts/semgate_mutation_harness.py (13 new mutations), mas/mas.json
  (rehash + manifest output entry + M02 broadcast note + C3K closure block),
  mas/semantic_contract_gate_evidence.json (regenerated). No RTL, no .claude/**, no idea/PRD.
gate:
  semantic_contract_gate: "PASS (ok=23 fail=0 error=0 / 23) — round=g3_round_c3k; C19-C23 added; evidence_sha256 e60c909e5f5b0d786c524925e2336b3ff01a4543c9b770b4bab9efe908f1383e (deterministic; two consecutive runs byte-identical)"
  mutation_suite: "45/45 caught (32 original + 13 new K1-K13); baseline unmutated copy PASS 23/23"
  freshness_verify_mas_outputs: "ok=true (checked=130, drift=0, missing=0, skipped_self=1)"
  rdl_elaborate: "OK 0-error (systemrdl)"
  yaml_sweep: "44/44 parse OK"
  json_sweep: "13/13 parse OK"
  module_completeness: "18 x 6 = 108 files, 0 missing"
  counter_manifest_invariant: "13/13 entries PASS (2^width>threshold AND comparator in {>=, ==0} AND saturating_no_wrap AND terminal_reachable)"
  frozen_rtl: "git zero-diff (rtl/gpgpu + rtl/dram, 0 porcelain lines)"
  self_hash: "recomputed via Nix blank-field convention: 9f2585b38c5bbcf79390b683e59363a72803f8415ced94aa995bfd8587a095ed (independently reproduced, MATCH)"
findings_closed: { CRITICAL: 1, HIGH: 2, MEDIUM: 2, LOW: 3 }
new_observations: 1   # M09/M12 pre-existing current_epoch_*_o / reset_epoch_o / epoch_drain_count_o rows labeled "to M05" (telemetry dest side); NOT in G1-G8; recorded for next review, NOT fixed this round.
verdict: >
  C3K edits close every C3J finding (G1-G8) at the spec/MAS/gate layer with a
  non-vacuous gate check and a negative mutation per structural finding. A fresh
  independent strict re-review (a NEW recursive review, not this fix artifact's
  self-report) is required to recompute the harness/strict gate before ready-for-rtl
  may be opened. Machine PASS != semantic readiness.
ready_for_rtl: "CLOSED — stop at G3 user gate; explicit user authorization + fresh strict review required."
---

# gpgpu_chiplets — G3 directed fix round C3K (pre-RTL semantic closure)

## 0. What this round is (and is not)

This is the **C3K directed-fix round**. Its sole finding authority is
`spec_review_g3_recursive_post_c3i_20260713-141432Z.md` (the **C3J review**), which
returned **CRITICAL=1, HIGH=2, MEDIUM=2, LOW=3 → STRICT-FAIL-AND-HARNESS-FAIL**. The
C3J review's headline was correct and is the mandate here: C3I fixed the four
first-fault/epoch defects genuinely, **but the semantic gate still never opened the
M01 aggregator port surface or the M05 fault-code authority**, so a fresh CRITICAL
(G1: M03 8-bit `==256` dead watchdog → unbounded RECOVERY hang) and a HIGH (G2: M05
§12/§13 stale second authority) shipped machine-green — the exact "a gate check that
can only pass" failure mode, recurring one module over.

This artifact records the fixes and the re-hardened evidence. It is **spec-only**: no
RTL was authored, no `bb-spec-review` was run, no handoff opened or closed. Per project
policy it **does not** open a `ready-for-rtl` handoff and **does not** self-declare the
strict gate passed — that requires a *fresh* independent recursive review (a C3L-review)
plus explicit user authorization. The machine evidence below is what a fresh review
would re-run; it is reported as **machine PASS**, held strictly separate from the
**semantic readiness verdict**.

The C3J review adjudicated the finding-count history explicitly (C3H body = 12 findings
1C/3H/4M/4L; C3H header 1C/4H/5M/4L double-counted the F-04/F-08 groupings; C3I dropped
LOW 4→3). C3K inherits the **C3J** count as authoritative: **1C / 2H / 2M / 3L = G1..G8**.

## 1. Gate computation (both predicates)

The C3J finding counts are the input; C3K closes them. After C3K:

- **Findings closed this round:** CRITICAL=1 (G1), HIGH=2 (G2, G3), MEDIUM=2 (G4, G5),
  LOW=3 (G6, G7, G8).
- **Residual (this fix round's own count):** CRITICAL=0, HIGH=0 at the spec/MAS/gate
  layer. Every C3J finding has a disk-verified closure + (for the structural ones) a
  non-vacuous gate check + a negative mutation that fails when the fix is reverted.

Gate predicates — **computed against the C3J findings this round closes**, not a
self-issued clean bill:

- **Harness gate** `CRITICAL==0 && HIGH<=2`: the C3J CRITICAL and both HIGH are closed
  with evidence → **would PASS** on a fresh recomputation of the same items.
- **Project strict gate** `CRITICAL==0 && HIGH==0`: same → **would PASS**.

**Explicit honesty caveat.** A fix round asserting its own gate PASS is exactly the
circularity the C3H/C3J reviews punished. The binding verdict for RTL readiness must
come from a **new independent recursive review** that does not inherit any C3K CLOSED /
23-check / 45-mutation conclusion. This artifact's "would PASS" is a statement about the
closed findings, not authorization. **RTL readiness: NOT YET — pending C3L strict review
+ user sign-off.**

## 2. CRITICAL — closed

### [CLOSED] G1 — M03 RECOVERY drain watchdog was an 8-bit counter compared `== 256`: escape unreachable → unbounded RECOVERY hang (dead-counter class, already fixed in M07/M13/M16, missed on M03)

- **Was (C3J-verified):** `recovery_drain_count_q` declared **8-bit**
  (`FSM.md:66`, `tasks.md:34`), threshold `RecoveryDrainTimeoutCycles = 256`, escape
  compare `recovery_drain_count_q == RecoveryDrainTimeoutCycles` (`FSM.md:39/70/81`),
  `datapath.md:15` "watchdog compare is one 8-bit equality". An 8-bit register holds
  0..255; `256 = 9'b1_0000_0000` is not representable → the compare is permanently false
  → the `RECOVERY → LOCKED_FAIL_STOP` C-04 arc is never taken → RECOVERY can hang forever
  with a stuck-busy domain. The invariant `FSM.md:143` "no infinite RECOVERY" was false as
  written.
- **Fix (disk):** across the **five** M03 files that carry the counter (MAS/FSM/datapath/
  tasks/verification; DFT.md has no counter content and was not touched):
  - width widened to **`recovery_drain_count_q[8:0]`** (9-bit; `2^9 = 512 > 256`);
  - compare changed to **`>= 9'd256`** (`>=`, not `==`) at every site (FSM transition row,
    Event line, assertion binds, datapath critical-path note);
  - counter **starts at 0** on RECOVERY entry, increments by 1 **only** while
    `state==RECOVERY && (|m02_busy_i)`, and **saturates/holds at the threshold (no wrap —
    never rolls 511→0)**;
  - FSM next-state **priority fixed and explicit**: reset/cold-POR > security-violation >
    **clean-drain success `!(|m02_busy_i)` (evaluated BEFORE the timeout compare)** >
    `>= 9'd256` → LOCKED_FAIL_STOP > increment/saturate. A legitimately just-completed
    drain wins over a same-cycle timeout.
  - `MAS.md:45` records the full hardened contract and names the sibling pattern
    (M07 `watchdog_count_q[8:0]`, M13/M16 `[5:0] >= 6'd32`, M02 `>=`/no-wrap).
- **Assertions added (M03 `verification.md` + `FSM.md`):**
  `assert_m03_recovery_drain_no_wrap_13` (saturates at 256, never wraps),
  `assert_m03_recovery_drain_fires_at_256_14` (with a stuck domain the counter reaches 256
  and the escape FIRES — reachability, non-vacuous),
  `assert_m03_recovery_clean_drain_wins_15` (clean-drain success beats a same-cycle
  timeout); existing `_timeout_to_failstop_8` / `_progress_or_timeout_9` /
  `_c04_heartbeat_..._12` retargeted `==`→`>=`; the §6 "RECOVERY is bounded" invariant
  rewritten to be TRUE (escape reachable).
- **Gate (tree-level generalization):** **C23** reads the new
  `arch_spec/SYS/counter_validation_manifest.yaml` and asserts, for every safety-critical
  timeout/retry counter, `2^width_bits > threshold` AND comparator `>=` (or down-counter
  `==0`) AND `saturating_no_wrap` AND `terminal_reachable`; **and it opens the real M03/M07
  source files** to confirm the live text carries `[8:0]`/`>= 9'd256` (the manifest cannot
  drift from the modules it validates). This generalizes G1 into a tree-wide dead-counter
  gate covering M02/M03/M06/M07/M09/M10/M12/M13/M16 (13 entries, all PASS).
- **Mutations (all caught, singleton):** **K1** manifest width 9→8 → C23; **K2** manifest
  M03 comparator `>=`→`==` → C23; **K3** manifest M03 `saturating_no_wrap` true→false →
  C23; **K4** live M03 `[8:0]`→`[7:0]` while manifest stays 9-bit (live-vs-manifest drift)
  → C23. Reverting the fix re-fails the gate.
- **Disk confirmation (main agent, independent):** live M03 text has **27** correct-pattern
  sites (`[8:0]` / `>= 9'd256` / saturating-no-wrap); the only `==256`/`[7:0]`/`8-bit`
  strings remaining are **fix-rationale prose** ("the prior `==256` was a dead escape…",
  "an 8-bit `[7:0]` counter can never equal 256") describing the CLOSED bug, not a live
  contract clause. Counter-manifest invariant re-run: 13/13 PASS.

## 3. HIGH — closed

### [CLOSED] G2 — M05 §12/§13 was a stale SECOND fault-code/reqid authority that self-declared "authoritative" and contradicted `error_code.yaml`

- **Was (C3J-verified):** `M05 MAS.md` §12 (~:398-431) declared "fault_code[7:0]
  **authoritative** encoding … the main agent **MUST mirror** this table into
  error_code.yaml (M05 is the authoritative source)", yet listed **withdrawn `0x34`
  AXI_ORPHAN_W_BEAT as live** and was **missing 10 live C3G codes** (0x35/0x36/0x37/0x45/
  0x66-0x6B); §13 stopped at `0xF4` and called `0xF5-0xFF` reserved though `error_code.yaml`
  allocates `0xF5-0xFB`.
- **Fix (disk) — single-authority + derived view:**
  - **error_code.yaml is the SOLE machine authority for fault codes.** Added a machine-
    checkable `fault_code_partition:` block: `live:` = the 33 captured codes (all
    fault_code_numeric_map keys except 0x00), `withdrawn: [0x34]`, `reserved_ranges:` =
    the complement. Independently verified: the three sets are pairwise disjoint and their
    union is exactly 0x00-0xFF (256 codes); `live` == numeric_map keys minus 0x00 with zero
    diff; 0x34 present only in `fault_code_withdrawn`.
  - **requester_id_map.yaml is the SOLE machine authority for requester IDs.** Added
    `non_transaction_log_only_reqid:` (0xF0-0xFB) so it is the complete requester-ID owner;
    `error_code.yaml.requester_id_fault_map` annotated as a derived copy; the two agree
    exactly on 0xF0-0xFB and on transaction IDs 0x00-0x17.
  - **M05 §12/§13 demoted to DETERMINISTIC DERIVED VIEWS.** The "M05 is authoritative /
    MUST mirror" language is deleted; §12 is now §12.1 live-decode + §12.2 withdrawn, both
    tagged `generated-from: arch_spec/ID/error_code.yaml` with "on discrepancy error_code.yaml
    wins". §12.1 now carries all 33 live codes (10 previously-missing added with matching
    owner modules); **0x34 moved out of live into §12.2 withdrawn/provenance**. §13 tagged
    `generated-from: arch_spec/ID/requester_id_map.yaml`, rows 0xF5-0xFB added, the
    "0xF5-0xFF reserved" line corrected to "0xF0-0xFB allocated … 0xFC-0xFF reserved".
  - §11.3/§11.3.1 152-bit payload bitmap **untouched** (32+8+8+64+32+8=152 preserved).
- **RDL cross-check:** `FIRST_FAULT_CODE data[7:0]` + `FIRST_FAULT_REQID data[7:0]` are
  8-bit, consistent with the payload widths — no RDL edit needed.
- **Gate:** **C21** opens M05 §12.1/§12.2/§13 and does a **bidirectional set-equality**
  check against `error_code.yaml` (fault_code_partition + numeric_map) and
  `requester_id_map.yaml`; fails if M05 §12.1 live set ≠ authority live set, if 0x34 leaks
  into live, if any live code is missing from M05, or if the reqid sets diverge.
  Anti-vacuity: fails if 0 rows parse from §12.1.
- **Mutations (caught):** **K9** restore 0x34 into M05 §12.1 live → C21; **K10** delete
  live 0x66 from M05 §12.1 (missing vs error_code) → C21.
- **Disk confirmation:** `0x34` appears in M05 only in the §12.2 withdrawn row; error_code
  `fault_code_partition.withdrawn = [0x34]`; C21 PASS.

### [CLOSED] G3 — C3H F-04 gate blind spot: the gate never opened `M01 MAS.md` (§8 sink rows / §7 envelope) or `M05 §12/§13`; deleting all 16 aggregator sink rows or corrupting the envelope arithmetic shipped PASS

- **Was (C3J-verified):** with C3I's C15-C18 hardening the **producer** and **YAML** side,
  no check opened the **M01 aggregator** port surface. C3J's own `mktemp` mutations proved
  it: deleting all 16 M01 §8 sink rows (MUT-A2), corrupting the §7 envelope `=168`→`=152`
  (MUT-F), and pointing an epoch input at a ghost module (MUT-G) all passed 18/18.
- **Fix (gate hardening — 4 new consumer/aggregator-side checks + the tree counter check):**
  - **C19** opens `M01 MAS.md §8` and, for the **16 physical producer bundles** derived from
    `first_fault_event.yaml` producer_legs (14 producers + M09 gpgpu/mem + M12 hipi/mem),
    asserts each has a matching active input **sink row**, a direction (into M01), a width,
    a clock domain, and a **distinct ack-back port** with **no two bundles sharing an ack**.
    Anti-vacuity: hard-fail if <16 rows parse. This is the sink-side mirror of C9.
  - **C20** opens `M01 §7` (envelope→168) + `M05 §11.3.1` (payload→152) + `first_fault_event.yaml`
    field slices + RDL FIRST_FAULT register widths, and reconciles **each of the 6 payload
    fields' [hi:lo] slice + width field-by-field across all four authorities** (not a sum).
    A same-sum field swap (fault_code↔requester_id) is caught because names bind to slices.
  - **C22** builds the `current_epoch*_i` driver graph (see G4/G5) — forward + reverse,
    no ghost source.
  - **C23** the tree-wide counter check (see G1).
- **Proof of teeth (main-agent + Worker C mutations, all caught):** **K5** delete ALL M01 §8
  sink rows → C19; **K6** delete a single M01 §8 row → C19; **K7** corrupt §7 `168`→`152`
  → C20; **K8** swap two equal-width envelope fields → C20 (the sum-preserving mutation the
  old gate could never catch); plus **K11/K12/K13** epoch-graph corruptions → C22. The exact
  C3J MUT-A2/MUT-F/MUT-G escapes are now closed.
- **Gate/Mutation summary:** semantic gate **PASS 23/23** (was 18); mutation suite **45/45
  caught** (32 original + 13 new); baseline unmutated copy PASS 23/23; evidence deterministic
  (two consecutive runs byte-identical, `e60c909e…`).

## 4. MEDIUM — closed

### [CLOSED] G4 — epoch-source provenance contradiction: M08/M09/M12 named M05 as their `current_epoch` source, but M05 has ZERO epoch output

- **Was (C3J-verified):** `M08:43`, `M09:50-51`, `M12:56-57` `current_epoch*_i` source cells
  named **M05**; M05 has zero `current_epoch` ports (it consumes epoch only as a field inside
  the first-fault payload). M11's `:44` note ("same source M12 hipi-side/M13 use") was
  self-false. True owner is M02 (`M02:55 current_epoch_o[15:0]`, "M02 owns the single source").
- **Fix (disk):** the `current_epoch*_i` **source/depends-on** cells changed **M05 → M02**:
  M08 `current_epoch_i`; M09 `current_epoch_gpgpu_i` + `current_epoch_mem_i`; M12
  `current_epoch_hipi_i` + `current_epoch_mem_i`. M11's `:44` note rewritten so all epoch
  inputs trace to M02's single `current_epoch_o`, distributed to non-clk_sys sides via each
  module's existing domain-safe handoff (M11 clk_hipi 2FF, M09/M12 CDC-FIFO epoch carry) —
  no raw multibit 2FF, no M05. Port names/widths unchanged; only the driver attribution.
- **Gate:** **C22** reverse direction — every `current_epoch*_i` input across all 18 modules
  must resolve to a real driver = M02; **fails if any input attributes to M05, M99, or any
  module with no `current_epoch_o` output**. M02 asserted sole `current_epoch_o` owner.
- **Mutations (caught):** **K11** M03 epoch source M02→M05 → C22; **K12** M08 epoch source
  M02→M99 ghost → C22.
- **Disk confirmation:** M05 grep for `current_epoch` = 0 ports (premise confirmed); no
  `current_epoch*_i` input row names M05 as source (all → M02); C22 PASS.

### [CLOSED] G5 — M02 §7 epoch fan-out incomplete (6 real consumers absent) + stale port/module names

- **Was (C3J-verified):** `M02 §7` distribution table named only **8** consumers
  (M03/M08/M09/M10/M11/M12/M13/M16); **14** modules declare a real `current_epoch*_i` input
  (the 8 + M04/M06/M07/M14/M17/M18). Stale names: M11 row `current_epoch_i`/`hipi_link_ctrl_replay`
  (real `current_epoch_hipi_i`/`hipi_endpoint`); M13 row `current_epoch_i` (real
  `current_epoch_hipi_i`/`current_epoch_sys_i`).
- **Fix (disk):** `M02 §7` distribution table rebuilt from 8 rows to **14 consumers** with
  exact live port + module names (M09/M12 both per-domain sides), each annotated with its
  clock domain and — for non-clk_sys consumers — the existing domain-safe handoff mechanism.
  `current_epoch_o` broadcast list + `REQ-M02-F07` count updated 8→14. Stale M11/M13 names
  corrected. The `mas.json` M02 g3_round_a `epoch_source` note (main-agent-owned) updated from
  "Broadcast to M03/M08/M09/M10/M11/M12/M13/M16" to the full 14-consumer set with the
  domain-safe-handoff + "M05 is NOT an epoch source" clarification.
- **Gate:** **C22** forward + reverse completeness — every M02 §7-named consumer has a real
  epoch input, AND every real epoch input across the tree is covered by M02 §7 (reverse
  incompleteness fails). Anti-vacuity: fails on 0 §7 rows or 0 epoch inputs.
- **Mutation (caught):** **K13** delete the M14 consumer row from M02 §7 while M14 still has
  an epoch input (reverse-incomplete) → C22.
- **Disk confirmation:** all-18 `current_epoch*_i` sweep = 14 consumers; M02 §7 lists all 14
  with real names; C22 PASS.

## 5. LOW — closed

### [CLOSED] G6 — LEG_HIPI shared `u_ff_cdc_hipi` 2-way serialization worst-case latency unquantified
- **Fix (disk):** grounded in the real CBB contract (`cbb/rtl/cdc/cbb_req_ack_sync.sv`
  four-phase req/ack, SyncStages=2 each direction; `first_fault_event.yaml` ack_bound_cycles=4
  = FIRST_FAULT_ACK_MAX_CYCLES; u_ff_cdc_hipi DataWidth=168). M11 MAS §6.2 now states a
  **named design-committed conservative upper bound**
  `HIPI_FIRST_FAULT_SERIALIZATION_MAX_CYCLES = N_members(2)·T_xfer(12) + T_sync_roundtrip(4) =
  28 clk_hipi cycles` (= 56 ns at the 500 MHz / 2.0 ns clk_hipi from
  `clock_domain_frequency_plan.yaml`), for the worst case where M11's first-fault queues behind
  an in-flight M12_hipi first-fault on the single shared CBB. `T_xfer=12` is broken down
  (source-hold + req 2FF + dst accept incl ack-bound 4 + ack 2FF + recovery), boundary `>=`
  saturating, with the 4 stated assumptions (bounded 1:1 clock ratio, no metastability retry
  beyond SyncStages=2, exactly 2 members, ack ≤4). Explicitly labeled a design-committed
  conservative bound, not a closed-form CBB theorem.
- **Assertions (M11 `verification.md`):** `assert_m11_first_fault_serialization_bounded`
  (M11 completes ≤28 clk_hipi even behind M12_hipi — bounded, no starvation) +
  `assert_m11_first_fault_independent_of_m13_ctrl_leg` (M13 busy / EPOCH_DRAIN / EPOCH_FATAL /
  reset-mid-flight on the now-separate LEG_CTRL does not block/delay M11's HIPI first-fault). A
  short M11-behind-M12 transaction model is in the MAS text. (This bound is a MAS assertion,
  intentionally **out of gate scope** — no vacuous gate check was fabricated for it.)

### [CLOSED] G7 — dangling `/tmp frozen matrix §N` citations
- **Fix (disk):** all **68** "frozen matrix §N" citations across M02/M06/M07/M11/M13/M14/M16/
  M17/M18 MAS+tasks+verification replaced with the real in-repo authority via a deterministic
  section→authority map: §3 fault codes → `arch_spec/ID/error_code.yaml fault_code_numeric_map`;
  §4 reqid → `arch_spec/ID/requester_id_map.yaml`; §2 leg membership → `error_code.yaml
  capture_legs` (impl `first_fault_event.yaml aggregator_legs`); §5 epoch → `M02 MAS §7`.
  Confirmed: `grep -rn "frozen matrix|frozen_matrix" mas/` = **0 hits**. (No such citation
  existed in first_fault_event.yaml or module_tree.md.)

### [CLOSED] G8 — M15 stale `WRITE → DECERR` wording superseded by RC-13
- **Fix (disk):** `M15 tasks.md:27` refresh-collision aspect now defers to RC-13 (bidirectional
  SLVERR+poison; DECERR reserved for decode-miss only); the original WRITE→DECERR wording is
  explicitly withdrawn and points to §9 RC-13. The stale `:84` "main agent MUST sync M14 row 51
  to SLVERR" forward-reference note (itself stale — M14 already reads SLVERR) marked RESOLVED,
  and the `:75` §8 changelog copy tombstoned `[SUPERSEDED by §9 RC-13]`. `M14 FSM.md:51` confirmed
  already correct (SLVERR+poison) — not edited.

## 6. New observation (recorded, NOT fixed — out of C3J G1-G8 authority)

While independently re-deriving G4 on live disk, the main agent observed that **M09 and M12
carry pre-existing `current_epoch_*_o`, `reset_epoch_o`, and `epoch_drain_count_o` OUTPUT rows
whose destination cell reads "to M05"** (CSR telemetry-snapshot forwards), while M05 has zero
epoch input ports. This is the same M05-epoch-provenance smell as G4 but on the **output/
destination side**, which the C3J review scoped only on the `_i` **input source** side (and
which C3K therefore fixed only on the input side). These rows pre-date C3K, survived every
prior review including C3J, and are **not** part of the G1-G8 finding authority this round is
mandated to close.

Per the round's hard constraint (finding authority = the C3J artifact only; do not scope-creep),
**C3K does not modify these rows.** It records the observation here so the next independent
strict review can adjudicate whether "to M05" is a real dangling telemetry destination (M05
needs a CSR snapshot input, or the destination should be M03/M01) or benign documentation. C22
checks epoch INPUT drivers; it does not yet check epoch-OUTPUT destinations — a candidate
hardening for the next round if the review rules it a defect.

## 7. Evidence — commands run (this round, live disk, all via `BB_CAD_PYTHON`)

```
# semantic gate (deterministic; 23 checks; reproduces evidence_sha256 twice)
$BB_CAD_PYTHON scripts/semantic_contract_gate.py
  → semantic-contract gate: PASS (ok=23 fail=0 error=0 / 23)   round=g3_round_c3k
  → evidence_sha256 e60c909e5f5b0d786c524925e2336b3ff01a4543c9b770b4bab9efe908f1383e
  → (run twice; byte-identical)

# mutation harness (32 original + 13 new K1-K13; in-repo mkdtemp copies)
$BB_CAD_PYTHON scripts/semgate_mutation_harness.py
  → baseline: unmutated copy PASS (23 checks)
  → MUTATION SUITE: 45/45 caught

# freshness (self-entry aware; after Nix-convention rehash of 199 non-self hashes)
$BB_CAD_PYTHON .claude/skills/bb-mas/scripts/verify_mas_outputs.py --mas-path mas/mas.json
  → ok=true checked=130 skipped_self=1 drift=0 missing=0

# RDL real elaboration
$BB_CAD_PYTHON -c "from systemrdl import RDLCompiler; ...elaborate()"
  → OK 0-error

# YAML + JSON parse sweep + module completeness
  → YAML 44/44 OK ; JSON 13/13 OK ; 18×6 = 108 module files, 0 missing

# counter-manifest invariant (independent)
  → 13/13 entries PASS (2^width>threshold ∧ comparator∈{>=,==0} ∧ saturating_no_wrap ∧ terminal_reachable)

# frozen RTL
git status --short designs/gpgpu_chiplets/rtl/gpgpu rtl/dram
  → (empty) 0 porcelain lines

# mas.json self-hash (Nix blank-field convention, independently re-derived → MATCH)
  → 9f2585b38c5bbcf79390b683e59363a72803f8415ced94aa995bfd8587a095ed
```

## 8. Machine PASS vs semantic verdict (explicit separation)

- **Machine spine:** green (gate 23/23, mutations 45/45, freshness ok, RDL 0-error, YAML 44/44,
  JSON 13/13, 108/108 files, counter-manifest 13/13, frozen RTL 0-diff, self-hash reproducible).
- **Semantic verdict:** every C3J finding (G1-G8) is closed at the spec/MAS/gate layer, but this
  fix artifact **does not** issue the binding readiness verdict. A machine PASS is necessary, not
  sufficient — C3H proved a 14/14 gate can be green over a CRITICAL, and C3J proved an 18/18 gate
  can be green over two blocking defects; the gate now reaches the M01 aggregator surface, the M05
  authority, the epoch driver graph, and the tree-wide counter class, but **only a fresh
  independent recursive review (C3L)** that does not inherit any C3K conclusion may recompute the
  harness/strict gate for RTL readiness. The §6 new observation is an explicit hand-off item for
  that review.

## 9. Posture — STOP at G3 user gate

Per project policy and the round mandate:
- **No** `ready-for-rtl` handoff opened; **no** handoff closed (0 open handoffs on disk).
- **No** RTL authored or modified (frozen GPU/DRAM boundary intact, `rtl/gpgpu` + `rtl/dram`
  0-diff).
- **No** `bb-spec-review` run; **no** residual written; **no** readiness self-declared.
- **No** idea/PRD/`.claude/**` change (idea files confirmed untouched — mtimes predate this
  session).
- Writes confined to `designs/gpgpu_chiplets/` (M03 five-file set, M05 MAS §12/§13, error_code.yaml,
  requester_id_map.yaml, epoch cells in M08/M09/M11/M12, M02 §7 + tasks, M11 MAS/verification,
  governance cleanup in 9 modules + M15 tasks, NEW counter_validation_manifest.yaml, the two
  gate scripts, mas.json rehash + closure block, regenerated gate-evidence JSON).

**Next step is the user's:** authorize a fresh **C3L independent strict re-review** (which must
also adjudicate the §6 new observation), or direct otherwise. The pipeline halts here at the G3
user gate.

