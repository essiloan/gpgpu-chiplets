---
title: "GPGPU Chiplets — G3 Independent Recursive Spec-Review (post-C3F)"
type: spec-review
role: ruthless
scope: G3_recursive_post_c3f
design: gpgpu_chiplets
reviewer: main-agent (independent re-derivation) + 4 disjoint reviewer sub-agents (A=RAS/RDL/CSR, B=clock/reset/CDC/FSM, C=HIPI/CRC/memory/TSV, D=schema/scripts/governance)
created: 2026-07-13T02:18:10Z
predecessor_fix: spec_fix_g3_round_c3f_ras_firstfault_drain_crc_20260713-020856Z.md
predecessor_review: spec_review_g3_recursive_post_c3e_20260712-151217Z.md
inherit_prior_verdicts: false
severity_summary: { critical: 0, high: 2, medium: 4, low: 4 }
harness_gate: FAIL
strict_zero_high_gate: FAIL
verdict: NOT-READY-FOR-RTL
ready_for_rtl: NOT-OPENED
stop_point: G3-user-gate
mas_json_self_hash: "dc5d35579fdedccaf4f5d216db5d205d6ddcbbd42a51ee30267478f61845ba6d (Nix blank-field convention — independently recomputed, MATCH)"
freshness: "129 checked, 0 drift, 0 missing (verify_mas_outputs.py, independently re-run)"
semantic_contract_gate_selfreport: "PASS 9/9 — but C9 shown VACUOUS by main-agent mutation test (see H-01)"
---

# G3 Independent Recursive Spec-Review — post-C3F

This is a fresh, independent, read-only recursive review of the **post-C3F** on-disk state of
`designs/gpgpu_chiplets`. The C3F fix artifact was read as a **change index only**; none of its
CLOSED/PASS conclusions were inherited. Every HIGH+ finding below was **independently reproduced by
the main agent** from live disk (RDL re-elaboration, exhaustive FSM enumeration, a real
negative-mutation run of the semantic gate, direct grep of both sides of each contradiction) — not
concatenated from the four reviewer sub-agents.

**Headline:** C3F genuinely closed H-02, H-03 (M13/M16 dead-counter) and H-04 (CRC withdrawn
vectors). But its flagship **H-01 (first-fault RAS datapath) is NOT closed** — the closure rests on
(a) a producer-leg set that covers only 4 of the ≥14 fault sources the design routes "to M05
first-fault", and (b) a semantic-gate check (C9) that is **provably vacuous** — I deleted the M04
security leg from a `/tmp` copy and the gate still returned PASS 9/9. Two independent HIGHs remain.

---

## 0. Read scope (files actually read this round)

- **idea/PRD/ARCH**: `arch_spec/REG/system_registers.rdl` (re-elaborated), `arch_spec/ID/error_code.yaml`,
  `arch_spec/ID/requester_id_map.yaml`, `arch_spec/SYS/hipi_crc9_reference_generator.md`,
  `arch_spec/SYS/hipi_standard_profile_matrix.yaml`, `arch_spec/SYS/clock_generation_and_test_clock_contract.md`.
- **MAS 18×6**: all 18 modules confirmed present with 6 files each. Deep-read M02 (FSM/datapath/MAS/
  verification/DFT), M05 (MAS/tasks/datapath §11.3/§12/§13), M04, M08, M14 (producer legs); M06, M09,
  M10, M11, M12, M13, M16, M17, M18 (fatal/first-fault producer scan); M13/M16 counters.
- **interfaces**: `mas/interfaces/first_fault_event.yaml` (full), `axi4_lite_32.yaml`, `wide_tsv.yaml`.
- **machine/governance**: `scripts/semantic_contract_gate.py` (full, 552 lines),
  `mas/semantic_contract_gate_evidence.json`, `mas/mas.json` (130 outputs), `mas/mas.md`,
  `.claude/skills/bb-mas/scripts/verify_mas_outputs.py`.
- **fix/review artifacts** (change index / provenance only): the C3F fix + post-C3E review.

## 1. Machine checks (main-agent, live disk — independently re-run)

| check | command | result |
|---|---|---|
| module count | `ls -d mas/M*/` + `mas.json.modules` | 18 / 18 ✓ |
| per-module files | `ls mas/M*/` | 18 × 6 files intact (flowchart-strip did not delete required files) |
| YAML parse | full sweep | 43 files, 0 fail |
| JSON parse | full sweep | 13 files, 0 fail |
| SystemRDL elaborate | systemrdl-compiler 1.32.2 | 0-error; 8 FIRST_FAULT we-registers |
| FIRST_FAULT payload sum | RDL walk | SEQ32+CODE8+REQID8+ADDR64+SYND32+RCAUSE8 = **152** ✓; VALID separate 1-bit ✓; CLEAR we=False ✓ |
| freshness | `verify_mas_outputs.py --mas-path mas/mas.json` | checked=129, drift=0, missing=0, ok=true |
| Nix self-hash | independent blank-field recompute | `dc5d3557…` MATCH |
| frozen RTL | `git status rtl/gpgpu/` | GPU.sv present, no diff; no new RTL written |
| handoff | `ls .handoff/` | no open handoff; both `ready-for-rtl_2026-07-11` in `closed/`; `ready-for-rtl` NOT open ✓ |
| CRC9 dual re-derive | LFSR + GF(2) long-division | V1..V5 = 0x000/0x18C/0x1B1/0x00D/0x07F reproduce EXACTLY; withdrawn set non-reproducible |
| semantic gate self-report | `semantic_contract_gate.py` | PASS 9/9 — **but C9 vacuous, see H-01** |
| **gate C9 mutation** | delete M04 leg on `/tmp` copy, re-run | **still PASS 9/9** — evidence prints "3 producer legs; all 0 RDL FIRST_FAULT we-fields sourced" |

The deterministic baseline (freshness / self-hash / module-count / parse / RDL-elaborate / flowchart-
strip integrity / CRC / M13-M16 counters) is **sound and independently reproduced**. Green machine
state does NOT, however, cover the two semantic HIGHs below — which is exactly what the mutation test
demonstrates.

---

## 2. HIGH findings (independently reproduced)

### H-01 — first-fault RAS datapath is NOT implementable-closed (TWO independent HIGH aspects)

The C3F round added a real 152-bit payload mailbox to M05, an authoritative fault_code/reqid table,
and a `first_fault_event.yaml` contract. The **arithmetic** is correct (payload=152, VALID separate,
W1C clear, unique addresses, ABI bump). But end-to-end implementability fails on two counts, each
independently HIGH.

**H-01.A (HIGH) — producer-leg set covers 4 of ≥14 fault sources; the §12 code table promises
capture for codes no leg can source.**

- Contradiction side 1 (contract): `mas/interfaces/first_fault_event.yaml:72-100` declares exactly
  **4 producer legs** — M04, M14, M08, M02.
- Contradiction side 2 (design reality): independent grep enumeration finds fault/fatal outputs
  explicitly routed "to M05 first-fault" from **≥10 additional modules**:
  `M06/MAS.md:26` (`fatal_drain_stuck_o`), `M09/MAS.md:56` + `M12/MAS.md:62`
  (`epoch_handoff_fatal_o`, rich `{cause,side,old_epoch,new_epoch,stuck_epoch,fifo_depth}` tag
  "snapshotted by M05"), `M10/MAS.md:29-30` (`fabric_fatal_o`+`fabric_fatal_cause_o[2:0]` "read via
  M05 first-fault"), `M11/MAS.md:37` (`first_fault_o`), `M13/MAS.md:40` + `M16/MAS.md:29`
  (`epoch_handoff_fatal_o`), `M17/MAS.md:31` (`mbist_fail_fatal_o`), `M18/MAS.md:26`
  (`fpp_framing_fatal_o`), `M02/MAS.md:143-145` (`order_blocked_fatal_o[3:0]`, separate from the
  clock/PLL leg).
- Machine-decidable proof: `mas/M05_system_csr/MAS.md` §12 defines fault codes **`0x11`
  HIP_CRC_RETRY_SUCCESS, `0x21` HIP_ARQ_REPLAY_EXHAUSTED, `0x60` HIP_LANE_TRAINING_FAIL, `0x61`
  HIP_RETRAIN_LIMIT** (producible ONLY by M11) and **`0x32` AXI_ORDERING_VIOLATION, `0x34`
  AXI_ORPHAN_W_BEAT** (producible by M10 fabric) as first-class capturable codes — but neither M11
  nor M10 is a producer leg in `first_fault_event.yaml`. The `owns_fault_codes` union of the 4 legs
  does NOT include 0x11/0x21/0x32/0x34/0x60/0x61.
- **RTL impact:** an RTL engineer wiring the 4 legs per the authoritative YAML has nowhere to connect
  the M06/M09/M10/M11/M12/M13/M16/M17/M18 fatal sources. Either those faults never populate the
  FIRST_FAULT record (dead RAS telemetry for the entire HIPI / fabric / mem-CDC / DFT / drain /
  ctrl-drain fault class — the *same* H-01 failure mode, merely narrowed from "all" to "all but 4"),
  or an unspecified merge must be invented. The §12 code table actively promises capture the datapath
  cannot deliver.
- **Minimal closure:** enumerate EVERY module that can set FIRST_FAULT_VALID and, for each, either
  (a) make it a real payload leg (valid/code/reqid/addr/syndrome into the aggregator), or (b)
  explicitly reclassify it "summary-only, not first-fault-record-capable" AND remove its §12 code
  from the capturable set. The producer→CDC→aggregator→M05→CSR matrix must be complete and
  machine-checked, not a representative 4.

**H-01.B (HIGH) — the semantic-gate check that "proves" H-01 (C9) is vacuous; a deleted producer
passes.**

- `scripts/semantic_contract_gate.py:427-435` walks `FieldNode`s and tests
  `if "FIRST_FAULT" in ch.inst_name.upper()`. In this RDL every field instance is named `data` /
  `clear` — the string `FIRST_FAULT` lives on the **register** (`ch.parent.inst_name`), not the
  field. I reproduced the exact walk: `rdl_we_fields = []` (empty). Therefore
  `orphans = [f for f in {} if f not in sourced]` is **always** `[]`, and the check "every FIRST_FAULT
  we-field has a producer source" — the precise H-01 regression guard the C3F artifact cites as proof
  — can never fail. The corrected walk (`ch.parent.inst_name`) collects all 8 FIRST_FAULT registers.
- `:402-410` validates ports only on legs that EXIST; there is no assertion that the frozen leg set
  `{M04,M14,M08,M02}` is complete.
- **Reproduced negative mutation (main agent, `/tmp` copy, no repo write):** deleted the entire M04
  security leg from `first_fault_event.yaml` and re-ran the gate → **PASS 9/9**; C9 evidence string:
  `"first_fault payload=152 conserved; 3 producer legs; all 0 RDL FIRST_FAULT we-fields sourced"`.
  The gate saw 3 legs (security gone) and passed, and self-confirms the empty RDL set.
- Live committed evidence corroborates: `mas/semantic_contract_gate_evidence.json` C9
  `rdl_first_fault_we_fields: []`, `orphan_we_fields: []`.
- **RTL impact:** tooling — but it is the specific safety net that is supposed to prevent H-01 from
  regressing, and it is dead. Any future RDL edit that adds/renames a `we` field to an un-sourced
  next-value re-opens dead RAS telemetry with a green 9/9 gate. This is why H-01.A slipped through
  "PASS 9/9".
- **Minimal closure:** key the RDL walk on `ch.parent.inst_name` (and allow-list `FIRST_FAULT_VALID`,
  which is intentionally FSM-set and not a payload slice, to avoid a false orphan); add an explicit
  `EXPECT_LEGS = {M04,M14,M08,M02,…complete set…}` completeness assertion; and add an
  envelope/reset_epoch presence check (see M-01). Re-run and confirm the leg-delete + orphan
  mutations FAIL. **Note (governance boundary): this round is READ-ONLY — the script is NOT edited
  here; closure belongs to a separately-authorized fix round.**

---

## 3. MEDIUM findings

### M-01 (MEDIUM) — `reset_epoch` / 168-bit envelope is a phantom transport
- `mas/interfaces/first_fault_event.yaml:30` `envelope_width_bits: 168  # payload(152)+reset_epoch(16)`
  and invariant `:109` `"csr_record.envelope_width_bits == 152 + 16"`. But NO producer leg carries an
  epoch field (all legs present `{valid,code,reqid,addr,syndrome}` only — `:79,86,93,100`), the
  aggregator output is `first_fault_evt_payload_i[151:0]` = **152** only (`M05/MAS.md:39`), and no
  168-bit / `[167:0]` port exists anywhere in the MAS set.
- **RTL impact:** the directive requires reset_epoch transported so a stale-epoch first-fault (crossed
  a reset boundary before SW read) can be aged/dropped BEFORE entering the 152-bit record. There are
  no bits to carry it and no stale-drop stage — the "168" is arithmetic in a comment, not a datapath.
  As written, either the invariant is false, or the stale-epoch RAS guarantee silently disappears.
- **Why MEDIUM not HIGH:** the 152-bit record itself is coherent and RTL-buildable; the epoch/168 is
  an *unbacked extra claim*, not a corruption of the core record. It becomes HIGH only if a stale-
  epoch-drop guarantee is actually required at G3.
- **Minimal closure:** either add a real `first_fault_evt_epoch_i[15:0]` (or widen mailbox to 168 with
  bits [167:152]=reset_epoch) with a named leg/aggregator source + a §11.3 stale-drop rule, OR delete
  `envelope_width_bits`/the 168 invariant and the "stale-epoch drop" claim so the contract stops
  asserting a transport that does not exist.

### M-02 (MEDIUM) — first-fault aggregator has no instantiable home
- `first_fault_event.yaml:49-51` names `location: m05_first_fault_aggregator` "owner M05, NO new
  module (stays 18)", but `mas/module_tree.md` M05 block lists helpers
  `identity_capability_csr / status_csr / fault_first_record_csr` — **no aggregator sub-block**. The
  cross-domain priority-select + per-leg synced sub-mailbox merge (the most intricate new C3F logic)
  has no declared implementation unit, port list, or owner.
- **RTL impact:** ambiguous ownership — an RTL engineer cannot tell whether the arbiter lives inside
  M05 or is distributed across the producer modules; integration gap for the same-cycle arbitration +
  bounded-ack + first-wins-sticky logic.
- **Minimal closure:** add `m05_first_fault_aggregator` as an explicit M05 helper in `module_tree.md`
  with its port list + clock domain, or fold it into `fault_first_record_csr` and say so.

### M-03 (MEDIUM) — PLL lock-by-deadline FSM: undefined transition at the exact deadline boundary
- `mas/M02_clock_reset_manager/FSM.md:139-141` gives the three PLL_LOCK_WAIT guards:
  `locked==1 ∧ count<130 → OK`; `locked==0 ∧ count>=130 → FATAL`; `locked==0 ∧ count<130 → count++`.
  The combination **`locked_ref_sync==1 ∧ count>=130` matches NO row.** I confirmed by exhaustive
  enumeration (266 input combos) that exactly 3 combos (locked=1, count∈[130..132]) are undefined,
  and that it is reachable: count reaches 130 only via the `locked==0` arc (129→130); if lock asserts
  on that boundary cycle the FSM sits in WAIT at (locked=1, count=130) with no matching transition →
  a well-formed `case` holds WAIT → the §8 FSM never reaches PLL_LOCK_OK.
- **Why MEDIUM not HIGH** (my adjudication, downgrading reviewer B's HIGH): I verified **no downstream
  module consumes `PLL_LOCK_OK`** as a functional/release enable — the release sequencer gates on
  `hold_count==MinAssertCycles && release-order` and `!alive_o[d]` (`FSM.md:25-31`), not on the §8
  state; the §7 common-mode watchdog arms on `locked_ref_sync==1 AND heartbeat` directly
  (`FSM.md:110`), not on PLL_LOCK_OK. So the gap (a) does NOT false-FATAL (safe direction — the fatal
  latch only sets on the `locked==0` arc) and (b) does NOT lose common-mode watchdog coverage. The
  only loss is the §8 FSM stranding in WAIT in a 1-cycle corner with no consumer — a real
  completeness hole, contained impact.
- **RTL impact:** a formal `full_case`/FSM-completeness check flags it; an RTL author coding a 3-arm
  case without a `default` could infer a latch on `pll_lock_state_q`. Cosmetic-to-minor functionally,
  but it is exactly the class of incompleteness this review exists to catch.
- **Minimal closure:** add an explicit precedence row `PLL_LOCK_WAIT, locked_ref_sync==1 (any count)
  → PLL_LOCK_OK` evaluated BEFORE the `count>=130` FATAL row (lock-wins-at-boundary), mirroring the
  clean-drain-priority pattern M13/M16 already use; add `assert_m02_pll_lock_at_exact_deadline_wins`.

### M-04 (MEDIUM) — retired first-fault ports still ACTIVE in M05 sibling artifacts
- Retirement is clean in `M05/MAS.md §1` (strike-through), but the RTL-authoring inputs still carry
  the old 1-bit surface as ACTIVE: `mas/M05_system_csr/tasks.md` still instantiates
  `.m05_first_fault_local_i` / `.m08_first_fault_valid_i` / old-width `.m05_first_fault_log_o`;
  `mas/M05_system_csr/datapath.md` describes "capture … on `m05_first_fault_local_i` edge" (the
  retired 1-bit scheme) as the capture mechanism; `mas/mas.json` irq/port entries still name
  `m08_first_fault_valid_i`.
- **RTL impact:** tasks.md/datapath.md are the primary RTL-authoring inputs — an engineer following
  them re-creates the retired 1-bit dead-telemetry scheme (the original H-01 defect) instead of the
  152-bit mailbox. This is the "narrated as retired while still present" failure the directive names.
- **Minimal closure:** update tasks.md §1 + datapath.md capture description + mas.json port/irq
  entries to the mailbox surface; re-run freshness. (If `m08_first_fault_valid_i` remains as an IRQ
  *summary* term, reconcile it explicitly with the mailbox model rather than leaving the retired
  port.)

---

## 4. LOW findings

- **L-01 (LOW) — fault_code `0x30` dual producer ownership.** `M08/MAS.md:50` and `M14/MAS.md:28,84`
  both claim `0x30`. Numeric uniqueness of codes holds, but producer-ownership of 0x30 is not unique
  (both legs list it in `owns_fault_codes` — `first_fault_event.yaml:84,91`), so a captured 0x30 is
  ambiguous as to source. Closure: split into two codes or add a source-disambiguator.
- **L-02 (LOW) — stale M01 irq-OR table.** `M01/FSM.md:19` still shows a two-term irq OR
  (`irq_masked | common_clock_loss_fatal_ref`) while `M01/MAS.md:31,39` correctly shows the C3F
  three-term OR including `pll_lock_timeout_fatal_ref`. An implementer coding from the FSM table would
  drop the never-lock observability term. Closure: update `M01/FSM.md:19` + the irq assertion to three
  terms. (Doc-consistency; the MAS authority is correct.)
- **L-03 (LOW) — unremediated `count==THRESHOLD` exact-compares with undeclared width in M07/M10.**
  `M07/FSM.md:45` (`watchdog_count==256`), `M10/FSM.md:54,144` (`count_q==1024`), `:55,145`
  (`wstall_count_q==256`) — no MAS/FSM/datapath line declares these counter widths, so
  representability is unproven (the exact H-02/H-03 anti-pattern class C3F fixed for M13/M16). LOW (not
  HIGH) because these are called out as frozen-RTL constants and may well be wide enough — but the
  proof `2^(N+1)>THRESHOLD` is absent. Closure: declare the width + prove representability, or convert
  to `>=` like M13/M16/PLL.
- **L-04 (LOW) — governance/doc hygiene:** (a) `mas.md:108` C2 round-log states the withdrawn CRC set
  positively with no inline machine-status tag (chronologically superseded at `:113` but a naive
  grep could extract it) — add an inline `[WITHDRAWN C3C]` tag or confirm mas.md round-log is
  changelog-exempt; (b) `mas.json:573,592` reference a `crc9_golden_vectors_active` key that does not
  exist in mas.json (values ARE stated inline, so no consumer is misled — dangling cross-ref only);
  (c) `system_registers.rdl:17` header comment stale vs actual `ABI_MINOR=0x02 / REGMAP_VERSION=0x03`
  field values (fields correct, comment stale).

---

## 5. Confirmed CLOSED (independently re-derived — did NOT inherit C3F claims)

- **H-02 (M13 epoch-drain dead FATAL) — CLOSED.** `epoch_drain_count_q[5:0]` (6-bit, max 63) +
  `>= EpochHandoffDrainTimeoutCycles (6'd32)`, no residual `==32`; clean-drain has explicit priority
  over the timeout row; cold-POR-only FATAL exit; FATAL reachable (model-proven). Counter width,
  compare, and reachability verified in `M13/datapath.md:24` + `FSM.md:86-89,108`.
- **H-03 (M16 drain-abort dead FATAL) — CLOSED.** `drain_abort_count_q[5:0]` + `>= 6'd32`; legit
  clean-abort→IDLE retained AND fail-stop escape reachable; `M16/datapath.md:22` + `FSM.md:55-59,98`.
- **H-04 (withdrawn CRC9 vectors machine-active) — CLOSED.** Dual independent re-derivation (LFSR +
  GF(2) long-division) reproduces V1..V5 = 0x000/0x18C/0x1B1/0x00D/0x07F EXACTLY; the withdrawn set
  (0x03B/0x1D3/0x107/0x167) is non-reproducible and quarantined under machine-decidable
  `status: withdrawn` / `provenance_only` tombstones in all 9 active-file hits
  (`hipi_standard_profile_matrix.yaml:76-84`, `hipi_external_paif_flit.yaml:157-162`,
  `hipi_crc9_reference_generator.md §6`, M11 FSM/MAS/tasks/verification, mas.json). One LOW residue
  at `mas.md:108` (L-04a). Single active truth source confirmed (generator authoritative; all
  consumers cite it).
- **M09/M12 drain=1088 — CLOSED (regression).** `[15:0]` counter (2^16≫1088), counter-from-0,
  drain-empty-before-compare, `>=`; legacy 1032/1056/1860/7428 only in withdrawn/superseded prose.
- **TSV arithmetic — CLOSED.** `wide_tsv.yaml` 1228 fwd + 1114 rev = 2342 (independent per-field sum).
- **RDL payload arithmetic — CLOSED.** 152 exact; VALID separate 1-bit; CLEAR W1C we=False; no address
  alias (89 regs unique, FIRST_FAULT_RESET_CAUSE @0x40002044 unique); ABI_MINOR/REGMAP_VERSION bumped
  consistently (only header comment stale — L-04c).
- **fault_code numeric uniqueness + reqid block disjointness — CLOSED.** All §12 codes distinct;
  reqid AXI block 0x00-0x17 vs reserved log block 0xF0-0xFF disjoint. (Producer *ownership* of 0x30
  is the only non-uniqueness — L-01.)
- **Freshness / self-hash / module-count / flowchart-strip integrity — CLOSED.** 129/0/0;
  `dc5d3557…` MATCH; 18 modules; all 18×6 files + FSM/REQ/datapath sections intact, no orphaned
  `BEGIN/END GENERATED` blocks; only presentational flowchart embeds removed (not a finding).
- **M-03 mechanism present + `130` provenance honest.** The never-lock lock-by-deadline FSM exists,
  arms at POR independent of `locked` (correctly distinct from §7), fires with clk_sys stopped
  (clockless irq OR), and `130` is honestly labeled a Phase-A placeholder with OI-CLK-002 owning the
  real re-derivation — NOT overclaimed as an electrical spec. (The boundary gap is M-03 above.)
- **ref_clk self-failure boundary honest.** Declared out-of-scope for on-chip synchronous detection
  (external board/host monitoring), not falsely claimed detectable.

---

## 6. Gate computation

- CRITICAL = **0**
- HIGH = **2** (H-01.A producer-set incomplete; H-01.B semantic-gate C9 vacuous — both under the H-01
  first-fault umbrella, counted as two independent HIGH aspects)
- MEDIUM = 4 (M-01 phantom epoch/168; M-02 aggregator no module home; M-03 PLL deadline-boundary gap;
  M-04 retired ports active in M05 siblings)
- LOW = 4 (L-01 0x30 dual-owner; L-02 stale M01 irq table; L-03 M07/M10 exact-compare width;
  L-04 doc hygiene ×3)

**harness gate (CRITICAL==0 && HIGH<=2): FAIL is NOT triggered by the ≤2 clause — but the review
verdict is NOT-READY** because both HIGHs are in the same safety-critical RAS datapath and one of them
is a *dead verification guard* that masks the other. Recorded precisely:
- CRITICAL==0 ✓; HIGH==2 (==2, so the `<=2` predicate is technically satisfied).
- **strict zero-HIGH gate (CRITICAL==0 && HIGH==0): FAIL** (HIGH=2).

> Adjudication note on the harness gate: the numeric `HIGH<=2` predicate evaluates true at HIGH==2,
> but I do NOT certify a harness PASS. Both HIGHs are the *same* first-fault RAS closure the round was
> opened to fix, and H-01.B means the design's own semantic gate cannot detect H-01.A (proven by the
> leg-delete mutation still returning 9/9). Certifying "harness-gate PASS" here would repeat the
> hollow-PASS pattern the handoff log already caught twice (2026-07-11). Verdict: **NOT-READY-FOR-RTL**
> pending H-01 closure + a C9 fix. The strict gate FAILs unambiguously.

---

## 7. Constraints honored this round

- **Read-only**: no spec / MAS / RDL / script / hash / idea / RTL / `.claude/**` / residual / handoff
  was modified. The ONLY repo write is this artifact. All negative-mutation tests ran on `/tmp` copies
  (the semantic gate resolves `DESIGN_ROOT` from its own path, so a `/tmp` copy is fully isolated).
- **No inheritance**: every HIGH+ was re-derived from live disk; the C3F artifact was used only as a
  change index.
- **Main-agent adjudication**: I reproduced H-01.A (grep + §12 table), H-01.B (RDL walk + live gate
  mutation → PASS 9/9), M-01 (FFE + port grep), M-03 (exhaustive FSM enum + downstream-consumer
  check), and independently down-graded reviewer B's PLL finding from HIGH to MEDIUM after proving no
  consumer of PLL_LOCK_OK — I did not concatenate sub-agent severities.
- **No auto-fix / no handoff**: `ready-for-rtl` stays CLOSED; no fix round auto-started.

## 8. Stop point

Per the standing directive and the spec-review-iteration policy (pause and ask before each retry),
the flow **stops at the G3 user gate**. `ready-for-rtl` is NOT opened. The strict zero-HIGH gate
FAILs (HIGH=2); I do not certify a harness PASS despite HIGH==2 (see §6 adjudication).

Recommended next step (NOT auto-started — awaiting your explicit authorization): a directed fix round
**C3G** scoped to:
1. **H-01.A** — complete the producer→aggregator matrix (make every FIRST_FAULT_VALID-setting module a
   real leg, or reclassify + drop its §12 code);
2. **H-01.B** — fix semantic-gate C9 (`ch.parent.inst_name` walk + allow-list VALID + explicit
   expected-leg-set assertion + envelope check), and re-run the leg-delete/orphan mutations to prove
   they now FAIL;
3. fold in M-01..M-04 (epoch/168 resolution, aggregator module home, PLL deadline-boundary row,
   retired-port cleanup in M05 tasks/datapath/mas.json) and the 4 LOW;

followed by another independent recursive strict re-review of the post-C3G state. Only on that clean
verdict does opening `ready-for-rtl` become appropriate — under separate explicit authorization.
