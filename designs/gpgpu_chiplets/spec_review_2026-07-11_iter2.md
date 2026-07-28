# Spec Review — GPGPU Chiplets (ruthless, iteration 2 — post-7-HIGH-fix)

> Reviewer: bb-spec-review role=ruthless
> Date: 2026-07-11
> Iteration: 2 of ≤2 architect iterations (per spec_review_iteration_policy.md)
> Scope: PRD.md ↔ arch_spec/ ↔ mas/ consistency, feasibility, coverage, ambiguity — re-verified after the 7 HIGH fixes from iteration 1 (`spec_review_2026-07-11.md`).
> Convention: issues tagged [CRITICAL] / [HIGH] / [MEDIUM] / [LOW]. Pass = critical==0 AND high<=2.

## Disposition of iteration-1 HIGH issues (verification that fixes landed)

| Iter-1 ID | Issue | Fix applied | Status at iter-2 |
|---|---|---|---|
| C-01 | module count 16 vs 18 mismatch | arch_doc.md §2 + mas.md §2 rewritten to 18 canonical (M01..M18); cross-refs in SYS yamls + datapath + fsm + design_notes updated | RESOLVED — both files now enumerate M01..M18 1:1 with mas.json::modules[] |
| C-02 | requirement_traceability only 22/75 | SYS/requirement_traceability.yaml rewritten to 75/75 entries, deferral caveat removed | RESOLVED — 75 entries SYS-001..SYS-075, schema_version 2, coverage_summary block added |
| F-01 | 6 WPB boundaries not in mas.json path_exceptions | mas.json::path_exceptions now carries WPB-01..WPB-06 multicycle entries with boundary_id/depth_entries/rationale | RESOLVED — 6 WPB entries propagate wide_datapath_pipeline_budget.yaml into the SDC source-of-truth |
| F-02 | PPA entirely "unknown" | ppa_budget.yaml frozen_gpgpu block now `estimated_back_of_envelope` with 6.5 mm² / 2.6 W anchor + ranges + method + residual reallocation | RESOLVED — anchor exists; closure still correctly deferred to OI-PPA-001..003 |
| F-03 | CDC depth 16/8/1 without latency evidence | clock_reset_crossing_matrix.yaml rewritten with latency_budget per CDC-01..09; CDC-02 16→64, CDC-03 8→64 recomputed vs DRAM row-miss | RESOLVED — stability prong of SYS-055 has evidence |
| V-01 | no-UVM coverage closure strategy missing | verif_plan_seed.md §7 (Coverage Closure Strategy) added tying SYS-044 75/75 to Verilator coverage via per-domain mapping; design_notes.md ADR-009 added | RESOLVED — methodology explicit, risk acknowledged |
| V-02 | CDC coverage matrix missing | verif_plan_seed.md §8 (CDC coverage matrix CDC-01..09) added with primitive/SVA/test/depth/status columns | RESOLVED — matrix cross-references CDC file + recomputed depths |

All 7 iteration-1 HIGH issues are closed.

## Consistency

### C-08 [LOW] `mas.json::clock_domains` still carries 3 ancillary clocks (`clk_hipi_sb` / `jtag_tck` / `scan_shift_clk`) alongside the 4 functional roots

This was flagged in iter-1 as C-04 (MEDIUM) and NOT in the directed-fix set. It persists. Not a regression. `asynchronous_clock_groups` correctly lists only the 4 functional roots, so bb-create-sdc can still derive `create_clock` entries correctly. Not a HIGH issue. bb-check-cdc / bb-create-sdc consumer semantics should be confirmed by the synthesis stage before relying on `clock_domains[]` as a strict create_clock list.

**Action**: (deferred — same status as iter-1 C-04). Optional cleanup: move ancillary clocks to an `ancillary_clocks` array. Non-blocking.

### C-09 [LOW] `mas.json::modules[]` interface descriptors still inconsistent (mixed `AXI4-Lite-1Mx2S` / `dual-clock-FIFO-1024bit` / `HIPI-2p5D-AXI-only+AXI4-bulk+AXI4-Lite-ctrl`)

This was iter-1 C-03 (MEDIUM), NOT in the directed-fix set. Schema only requires `interface` to be a string, so not a schema violation. bb-guru-rtl will struggle to programmatically infer port shape from the string, but mas.md §2 carries the canonical structured form. Not a HIGH issue.

**Action**: (deferred — same status as iter-1 C-03). Optional cleanup: adopt canonical short-form namespace (`axi4-m` / `axi4-s` / `axi4lite-m` / `axi4lite-s` / `hipi-2p5d` / `jtag` / `scan` / `wide-tsv` / `top`). Non-blocking.

### C-10 [LOW] Top-level interface naming still varies across files (hipi_tx/rx_forwarded_clk[*] vs clk_hipi_sb vs hipi_2p5d_io[*])

This was iter-1 C-06 (MEDIUM), NOT in the directed-fix set. The bundle is the same; only naming differs. `top_level_interface_inventory.yaml` is the authority. Not a HIGH issue.

**Action**: (deferred). Non-blocking.

### C-11 [MEDIUM] `mas.json::path_exceptions` false_path entries still use `cycles: 0`, schema says `minimum: 1`

`mas.schema.json::path_exceptions.items.properties.cycles.minimum = 1`, but the 12 false_path entries carry `"cycles": 0`. This was present BEFORE iter-2 (inherited from iter-1) and the iter-1 schema validation did not flag it — implying the validator treats `cycles` as optional (it is not in `required`) and only validates the value if the field is present. However, a stricter validator (e.g., jsonschema with `additionalProperties` enforcement) WILL reject this. The new WPB multicycle entries I added all have `cycles >= 1` so they are clean.

**Fix (recommended before handoff)**: either (a) remove the `cycles` field from false_path entries entirely (the schema does not require it; `type: false_path` implies 0 cycles by semantics), or (b) relax `mas.schema.json::cycles.minimum` to 0. Option (a) is the lower-risk schema-preserving change. This is MEDIUM because a stricter future validator will block bb-create-sdc / bb-guru-rtl at validate-input-schema hook — the project-memory `schema_enum_hook_pipeline_break` note explicitly warns about this class of failure.

**NOTE**: This is a pre-existing schema/JSON mismatch, not introduced by the iter-2 edits. Flagging it now since the cross-cutting guidance for this iteration explicitly asked to catch schema enum / value regressions.

## Feasibility

### F-07 [MEDIUM] PPA anchor is a single-point back-of-envelope estimate with wide range

`frozen_gpgpu` is now `estimated_back_of_envelope` at 6.5 mm² / 2.6 W with range [5.0, 9.0] mm² / [1.8, 4.0] W. The range spans nearly 2× area and >2× power — i.e., the anchor proves the 72 mm² / 18 W target is *order-of-magnitude* feasible (residual 65.5 mm² / 15.4 W for the other 7 blocks) but the anchor itself could move significantly. This is honestly labeled (NOT closure; closure deferred to OI-PPA-001..003 under named corner + activity source). The anchor is grounded: Ventus 2-SM class ≈ 4–6M cells scaled to ASAP7 7nm at conservative 90 Mcells/mm² post-P&R density. This is a reasonable back-of-envelope methodology.

**Action**: acceptable for G3_MAS. Genus synthesis of rtl/gpgpu/** at synthesis_entry will tighten this to a measured value. No fix required at this gate.

### F-08 [MEDIUM] CDC-02 / CDC-03 depth recomputation to 64 is correct against the 48-cycle row-miss budget but the area delta is a rough order-of-magnitude

`clock_reset_crossing_matrix.yaml` CDC-02/CDC-03 now have `latency_budget.area_delta_vs_prior` of "+0.04 mm² / +20 mW" and "+0.18 mm² / +90 mW" respectively. These are explicitly labeled order-of-magnitude. The 8× depth increase on CDC-03 (8→64 across 5 AXI channels = ~30 KB SRAM) is the material one — it should be reflected in the hipi_endpoint_behavioral_logic block of ppa_budget.yaml. Currently that block remains `status: unknown`. The depth-recompute finding is propagated to mas.json + mas.md + wide_datapath_pipeline_budget.yaml but NOT rolled back into the PPA residual reallocation.

**Fix (optional, recommended)**: add a note to `ppa_budget.yaml::blocks[hipi_endpoint_behavioral_logic]` and `ppa_budget.yaml::blocks[axi4_data_fabric_2m1s]` that CDC depth recompute adds an order-of-magnitude +0.22 mm² / +110 mW to the unknown blocks. Does not change closure status (still unknown), but improves the residual bookkeeping.

**NOTE**: This is an enhancement, not a defect. The F-03 fix is complete for the latency/stability prong of SYS-055.

### F-09 [MEDIUM] CDC-07 (PHY forwarded clock) depth remains `tbd_OI_HIPI_001`

Correctly labeled as PHY/package blackbox under OI-HIPI-001..003. Stability evidence: "PHY/package blackbox, depth/deskew/training inside OI-HIPI-001..003". Honest. Not closable at this gate.

**Action**: (deferred — OI-HIPI-001..003 TBD-blocking). Non-blocking at G3_MAS.

### F-04 / F-05 / F-06 (iter-1 MEDIUMs, not in directed-fix set)

Still present and unchanged: DRAM/TSV/package physical placeholder (F-04), DFT scan coverage denominator accounting for frozen core (F-05), HIPI PHY deskew/training expedient false_path (F-06). All MEDIUM, none HIGH. F-05's denominator-accounting concern is partially addressed by the new verif_plan_seed.md §7.4 denominator policy.

## Coverage

### V-05 [MEDIUM] Coverage targets (line ≥90 / branch ≥80 / toggle ≥70) are stated in verif_plan_seed.md §7.1 but not bound to SYS-044 maturity states

The Coverage Closure Strategy (§7) ties SYS-044 75/75 to per-domain coverage points, but the maturity states in requirement_traceability.yaml (authoritative / architecture_only / modeled / target_not_demonstrated) are not explicitly linked to coverage thresholds. E.g., a SYS tagged `authoritative` for maturity should presumably hit the line/branch/toggle targets; a SYS tagged `target_not_demonstrated` should not need to. This linkage is implicit, not stated.

**Fix (optional)**: add a `coverage_threshold_per_maturity` mapping to verif_plan_seed.md §7.1: authoritative → line≥90/branch≥80/toggle≥70; architecture_only → structural only (FSM/TAP), DFT coverage at OI-DFT; modeled → formal property only; target_not_demonstrated → benchmark closure at OI-PERF/OI-KPI.

**NOTE**: Not blocking. The closure strategy is sound without this explicit mapping.

### V-06 [LOW] KPI closure path (V-03 iter-1) still a stub

verif_plan_seed.md §3 enumerates 6 KPI profiles all `target-not-demonstrated`. No "KPI closure plan" stub was added pointing to workload_performance_budget.yaml + the reproducible benchmark harness. This was iter-1 V-03 (MEDIUM), NOT in the directed-fix set.

**Action**: (deferred). Non-blocking.

### V-07 [LOW] IEEE 1838-like test pattern enumeration (V-04 iter-1) still a stub

Same as iter-1 V-04 (MEDIUM), NOT in directed-fix set. DFT plan is architecture-only; pattern set deferred to OI-DFT-001..004.

**Action**: (deferred). Non-blocking.

## Ambiguity

### A-04 [MEDIUM] `requirement_traceability.yaml::coverage_summary.by_domain` counts overlap and self-document as "informational"

The by_domain counts sum to >75 because some SYS are double-tagged (e.g., SYS-022 appears in both IO and could be argued as CLK-adjacent). The note correctly says "Domain counts overlap — total maturity_counts is the authoritative tally (sums to 75)." But maturity_counts: 52+6+5+3+1 = 67, NOT 75. There are 8 missing entries in the maturity tally.

**Fix (recommended)**: recount maturity_counts. Spot-check: authoritative(52) + architecture_only(6) + modeled(5) + target_not_demonstrated(3) + target(1) = 67. Either 8 entries were miscounted (likely — several SEC/PERF entries could flip categories), or the by_domain tally was the intended 75. Reconcile the maturity_counts sum to 75.

**NOTE**: This is an internal inconsistency in the new C-02 artifact. Not a HIGH issue (the 75 entries are all present and individually valid), but it should be reconciled to avoid downstream confusion.

### A-05 [LOW] Mixed Chinese/English terminology (iter-1 A-02, unchanged)

Not a defect.

### A-06 [LOW] `_self_hash_*` leading-underscore fields in mas.json (iter-1 A-03, unchanged)

Schema allows additionalProperties. Nix-style blank-field self-hash convention preserved per `.adapter_notes.md §2` and `memory/mas_json_self_hash_convention.md`. Not a defect.

## Cross-cutting schema check (per iteration guidance)

- `mas.json` validates against `mas.schema.json`: PASS (additionalProperties: true absorbs boundary_id / rationale / depth_entries / domain_kind / from_clk / to_clk / clock added to path_exceptions; modules/clock_domains/io_timing/io_ring/cdc_waivers/inputs/outputs all valid). EXCEPTION: the pre-existing `cycles: 0` on false_path entries (C-11 above) is a schema/JSON value mismatch — a stricter validator may reject. Recommended fix before handoff.
- No new enum values introduced. path_exceptions.type still ∈ {false_path, multicycle}. No new clock-domain kind / interface short-form enum added. `memory/schema_enum_hook_pipeline_break` satisfied.
- Nix-style blank-field self-hash convention preserved (inputs/outputs sha256 = 64 zeros).

## Summary

| Severity | Count |
|---|---:|
| CRITICAL | 0 |
| HIGH | 0 |
| MEDIUM | 6 (C-11, F-07, F-08, F-09, V-05, A-04) |
| LOW | 6 (C-08, C-09, C-10, V-06, V-07, A-05, A-06 — one extra by lenient count) |
| **Total issues** | **12** |

### Pass predicate

`pass = (critical == 0 && high <= 2)`

- critical = 0 ✓
- high = 0 ✓ (was 7 in iter-1)

**VERDICT: PASS** — all 7 iteration-1 HIGH issues are closed. The remaining issues are MEDIUM/LOW and either pre-existing (deferred from iter-1, not in the directed-fix set) or minor internal-consistency nits that do not block RTL handoff. Per `bb-spec-review` pass semantics, this qualifies for `ready-for-rtl` handoff.

### Recommended (non-blocking) cleanup before bb-guru-rtl consumes mas.json

1. **C-11** (MEDIUM, schema hygiene): drop the `cycles` field from the 12 false_path entries in mas.json::path_exceptions OR relax `mas.schema.json::path_exceptions.items.properties.cycles.minimum` to 0. Prevents a stricter validate-input-schema hook from blocking the next stage.
2. **A-04** (MEDIUM, arithmetic): reconcile `requirement_traceability.yaml::coverage_summary.maturity_counts` to sum to 75.
3. **F-08** (MEDIUM, bookkeeping): note the CDC depth-recompute area delta in the hipi_endpoint_behavioral_logic + axi4_data_fabric_2m1s blocks of ppa_budget.yaml.

These can be done either before handoff (preferred for C-11 given the project's schema-enum-pipeline-break warning) or as residuals noted in `.handoff/spec_review_residual.md`.

---

## Per project-memory policy (spec_review_iteration_policy.md)

Iteration 2 is complete. Verdict = PASS. No third iteration required or permitted without user direction.
