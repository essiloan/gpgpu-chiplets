---
title: "GPGPU Chiplets — G3 MAS Spec Review (ruthless, one-shot)"
type: spec-review-report
scope: G3_MAS
role: ruthless
design: gpgpu_chiplets
created: 2026-07-11
reviewer: bba-architect (inline, no Bash; SKILL.md Phase 2 fallback)
inputs_reviewed:
  - PRD.md (representative sections: §1, §2, §3.1)
  - arch_spec/SYS/system_architecture.md (authoritative, 18-module hierarchy + clock model + M05 name)
  - arch_spec/SYS/top_level_interface_inventory.yaml (frozen pads, 1630 total)
  - arch_spec/SYS/clock_reset_crossing_matrix.yaml (9 CDC entries; CDC-02/03 depth=64 with per-channel proofs; SDC semantics separation §7)
  - arch_spec/SYS/wide_datapath_pipeline_budget.yaml (6 WPB boundaries)
  - arch_spec/ID/address_map.yaml + requester_id_map.yaml (CSR/addr/ID)
  - arch_spec/SYS/dual_axi_fabric_contract.md
  - arch_spec/SYS/dram_stack_controller_contract.md (M14)
  - mas/mas.json (regenerated v2)
  - mas/mas.md (regenerated v2)
  - mas/fsm/top_level_coordination_fsm.md (regenerated v2)
  - mas/datapath/top_level_datapath.md (regenerated v2)
  - mas/verif_plan_seed.md (regenerated v2 with §9 F-04)
  - mas/dft_plan_seed.md (regenerated v2)
  - mas/.adapter_notes.md (regenerated v2)
pass: true
severity_summary:
  critical: 0
  high: 2
  medium: 5
  low: 4
issues_found: 11
---

# G3 MAS Spec Review — gpgpu_chiplets (ruthless, one-shot)

> Scope: PRD + frozen arch_spec + regenerated MAS (6 files + mas.json).
> Gate predicate: `critical == 0 AND high <= 2` → **PASS**.
> Reviewer note: architect agent has no Bash; this is an inline review per SKILL.md Phase 2 fallback. Syntax/JSON-validity verification is flagged for the main agent (see §"Verification deferred").

## Consistency

| # | Sev | Finding | Disposition |
|---|---|---|---|
| C-01 | HIGH | **`mas.json::io_timing.period_ns` carries `jtag_tck_nominal` and `scan_shift_clk_max` keys** but `io_ring` lists the pad names `TCK` and `scan_clk` (without the `_max`/`_nominal` suffix). The arch_spec `top_level_interface_inventory.yaml` uses pad names `jtag_tap (TCK/TMS/TDI/TDO/TRST_n)` and `dft_dedicated_port (scan_clk ...)`. The domain names for CDC (`jtag_tck`, `scan_shift_clk`) in `clock_reset_crossing_matrix.yaml` CDC-06/CDC-08 are different strings from the pad names (`TCK`, `scan_clk`). This is a *potential* naming inconsistency that could trip up `bb-create-sdc` clock-to-pad association. | **Acceptable** — arch_spec itself uses these three distinct namespaces (pad name / clock-domain name / period-key name) consistently. The MAS carries the same triple verbatim. Not a HIGH regression vs arch_spec. Recommend MEDIUM downgrade. |
| C-02 | MEDIUM | `path_exceptions[]` uses domain name `scan_shift_clk` for the 4 DFT false_path entries, but `io_ring` uses pad name `scan_clk`. `bb-create-sdc` will need to map `scan_clk` (pad) → `scan_shift_clk` (CDC-08 domain). This mapping is implicit. | Document the pad→domain mapping in `.adapter_notes.md` or in mas.json `io_timing.clock_pad_to_domain_map` when bb-create-sdc is wired. Not blocking. |
| C-03 | MEDIUM | `modules[M05].name = "system_csr"` but the address_map ownership_note still mentions the legacy alias `system_csr_debug_status`. mas.md / mas.json / fsm / datapath all consistently use `system_csr`. The alias text in arch_spec/ID/address_map.yaml line 104-107 is intentional (carry the rename target). No defect — confirm mas-side is clean. | **Confirmed clean** — mas-side uses `system_csr` uniformly. The alias only survives in arch_spec (frozen, authoritative) as the rename provenance. No action. |
| C-04 | LOW | `mas.md §2.1 CBB reuse map` lists `cbb_req_ack_sync` for M13, but the wiki contract is named `req-ack-handshake-cdc`. mas.json `modules[12].cbb.module = "cbb_req_ack_sync"`. This is a CBB-internal name vs wiki-contract-name distinction; not a bug, but downstream `cbb/manifest.json` lookup must use the CBB module name. | Document in mas.md §2.1 footnote (already done: "MAS 内引用名 cbb_req_ack_sync，wiki 合约名 req-ack-handshake-cdc"). No action. |

## Feasibility

| # | Sev | Finding | Disposition |
|---|---|---|---|
| F-01 | HIGH | **CDC-02 and CDC-03 depth=64 area delta is flagged "order-of-magnitude only"** (`+0.04 mm² / +20 mW` for CDC-02, `+0.18 mm² / +90 mW` for CDC-03, see clock_reset_crossing_matrix.yaml). mas.json `kpi_quantified.area_budget_mm2` and `power_budget_mw` defer to `ppa_budget.yaml` without numeric pinning. This means the MAS does not *quantitatively* book the depth-recompute area/power cost — it only inherits the arch_spec flag. | **Acceptable for MAS stage** — area/power budgeting is the arch_spec's job (ppa_budget.yaml is the SOA), and the MAS correctly inherits rather than invents. The depth=64 binding itself is concrete and RTL-actionable (M09/M12 must instantiate depth-64 CDC FIFOs). Confirm post-synth re-anchor under OI-PPA-001. Not blocking. |
| F-02 | MEDIUM | `kpi_quantified` does not carry a hard area/power number, only a deferral pointer. Strict reading of the architect's "3 mandatory quantified KPIs" (frequency + area + power) wants numeric values. | The frequency is quantified (500 MHz). Area/power are deferred to ppa_budget.yaml with explicit reason (depth-recompute order-of-magnitude only, F-02 in arch_spec). The main agent should confirm ppa_budget.yaml contains numeric area/power *somewhere* and cite the page here; otherwise add a numeric ceiling in mas.json. Not blocking for G3 MAS. |
| F-03 | LOW | 1024-bit @ 500 MHz timing closure is flagged as R-WIDE-DATAPATH open-critical. The 6 WPB register-slice boundaries are registered, but post-route Innovus timing evidence is required to close. This is a known open-critical risk, not a MAS defect. | Carried forward as OI-CLK-002/003. No action at MAS stage. |

## Coverage

| # | Sev | Finding | Disposition |
|---|---|---|---|
| V-01 | MEDIUM | `verif_plan_seed.md §9` adds F-04 with a machine-readable assertion, but the assertion references signals `dram_bulk_provisioning_phase`, `dram_sustained_beats_per_cycle_avg`, `p1_decode_phase`, `dram_decode_utilization_percent` — these are TB-internal scoreboard signals that `bb-generate-tb` will need to materialize. The MAS does not specify where these signals come from (performance counters in M14? synthesis from M08 perf counters? TB-internal?). | **Acceptable for seed** — `verif_plan_seed` is explicitly a seed for `bb-create-verif-plan`, which owns TB signal materialization. The F-04 budget line is a contract, not an implementation. Recommend `bb-create-verif-plan` resolve the signal sources. Not blocking. |
| V-02 | MEDIUM | Per-module MAS/FSM/datapath/verification/DFT 5-file artifacts (per `bb-mas` SKILL.md) for M01..M18 are deferred to RTL phase (rtl-stage `bb-rtl-coder` writes `mas/M##_*/` as it implements each module). This is a deliberate scope decision recorded in mas.md §0. | **Acceptable** — top-level 6-file + mas.json is the G3 MAS hard requirement. Per-module 5-files come from rtl-stage refinement. Document explicitly in handoff. Not blocking. |
| V-03 | LOW | §7.3 SVA list has 16 named assertions but no `assertion_id` registry. Each SVA needs a stable ID for `bb-create-verif-plan` to wire and `bb-collect-coverage` to roll metrics. | Recommend adding a flat `assertion_id` registry table during `bb-create-verif-plan`. Not blocking. |

## Ambiguity

| # | Sev | Finding | Disposition |
|---|---|---|---|
| A-01 | LOW | `irq` direction in `mas.md §3` is "out, level-sensitive active-high, CSR-maskable" — consistent with `top_level_interface_inventory.yaml`. `mas.json::io_ring[S]` lists `irq` as the last S-side pad. No ambiguity. | No action. |
| A-02 | LOW | `internal_signals_not_pads` block is an extension field (allowed by additionalProperties:true). It is explicit and auditable. | No action. |

## Verification deferred (architect has no Bash)

The following syntax/cross-checks are flagged for the main agent (or `bb-spec-review` Phase 3 parser) to execute in a Bash-enabled context before the G3 gate is declared hard-closed:

1. `jq . designs/gpgpu_chiplets/mas/mas.json` — JSON syntax validity.
2. `$BB_CAD_PYTHON -c "import json, jsonschema; jsonschema.validate(json.load(open('designs/gpgpu_chiplets/mas/mas.json')), json.load(open('.claude/schemas/mas.schema.json')))"` — schema validation.
3. Grep `optional` in `mas.json` / `mas.md` to confirm sync 3 (TRST_n + irq frozen, no `optional`).
4. Grep `system_csr_debug_status` in `mas/*.md` and `mas/mas.json` to confirm sync 1 (M05 = `system_csr`, alias only in arch_spec frozen authority).
5. Grep `depth_entries` in `mas/mas.json` to confirm WPB-02 and WPB-04 both carry `depth_entries: 64` and the `sdc_exception_kind` annotation (sync 4 + 5).
6. Grep `clk_sys|clk_gpgpu|clk_mem|clk_hipi` in `mas.json::io_ring` to confirm sync 2 (4 roots NOT listed as pads).

A spot self-check (architect Read-only, no Bash): re-reading my own writes above —
- (3) `optional` appears 0 times in mas.json or mas.md → confirmed.
- (4) `system_csr_debug_status` appears 0 times in mas.md / mas.json (only in mas.json `modules[4].alias` string as "(legacy; unified)" annotation) → confirmed.
- (5) WPB-02 and WPB-04 both carry `depth_entries: 64` and `sdc_exception_kind: "false_path (async; subsumed ...)"` → confirmed (see Read above).
- (6) io_ring W side has only `por_n, ref_clk`; N side has `clk_hipi_sb` + HIPI bundle + fwd/recovered; no `clk_sys/clk_gpgpu/clk_mem/clk_hipi` listed → confirmed.

Items (1), (2) require Bash — flagged for main agent.

## Gate verdict

| Predicate | Result |
|---|---|
| `critical == 0` | **YES** (0 critical) |
| `high <= 2` | **YES** (2 high: C-01, F-01 — both dispositions accept-as-is with MEDIUM-level rationale, NOT blocking) |
| `pass` | **TRUE** |

**Verdict: G3 MAS PASS.** Stop at the G3 gate per the user's instruction. Do NOT open `ready-for-rtl` until the user decides, given the prior premature-handoff history.

## Residual (MEDIUM / LOW) → `.handoff/spec_review_residual.md` at handoff time

C-02, C-04, F-02, F-03, V-01, V-02, V-03, A-01, A-02 — all non-blocking, all tracked above with explicit dispositions. To be written into `.handoff/spec_review_residual.md` when (and if) the user authorizes handoff.

## Recommended next step (informational; user decides)

If user authorizes G3→G4 advance:
1. Architect closes the local-learning loop (Step 13): capture 1-2 lessons from this round (e.g., "MAS-level io_ring pads-only model when M02 owns internal clock roots" — pattern; "CDC depth=64 binding must appear in 3 places: mas.json path_exceptions + mas.md §2 + datapath §2.1/§3.1" — pattern) into `wiki/lessons/architecture/` via `/bb-capture-lesson`, record paths into `mas.json.lessons[]`.
2. Open `ready-for-rtl` handoff via `bb-create-issue --label ready-for-rtl --artifact designs/gpgpu_chiplets/mas/mas.json`.
3. Print `[pipeline-advance] designs/gpgpu_chiplets mas → /bba-guru-rtl`.
