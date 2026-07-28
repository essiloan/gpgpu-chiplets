---
name: bb-analyze-synth-power
description: "Synthesis-stage power analysis as an independent evaluator (cadence_harness). Method-neutral: vectorless-estimate (explicit toggle/static-probability assumptions) or activity-driven (VCD/SAIF/TCF/SHM with scope/time-window mapping + coverage). Two execution modes — consume-native-evidence (reuse the implementation native power report when research DFT left the netlist unchanged and the manifest matches) or standalone-replay (re-run a gate-level power engine when the candidate/activity/method changed). Engine selection is capability-gated: Genus power flow available; Joules selectable ONLY after a feature/license/command smoke (the on-disk `joules` wrapper returns an Xcelium signature → wrapper-only → unselectable). NEVER equates synthesis-scope power to the full-system 18 W target without a comparable scope budget; unknown power stays null, never 0. Emits synth_power_report.json (stage=power). Trigger: bba-synth-power worker (Stage 1) or explicit /bb-analyze-synth-power."
model: sonnet
---

# bb-analyze-synth-power (cadence_harness)

> Closes the power-evidence gap (synthesis refactor plan §4.5/§9.7): Genus emits report_power but
> the prior flow never parsed it, and activity/scope/budget were absent — inviting a false PPA
> claim against the full-system 18 W. This skill owns the methodology + typed failure; the raw
> number parse is deterministic.

## Role
Independent evaluator over the immutable release candidate. Produces `synth_power_report.json`
(stage=power) consumed by `synth_fanin.py` / `assemble_synth_report.py`. Distinct from
implementation (which generates the candidate) and from Voltus (post-route EM/IR signoff).

## Hard rules
- ❌ Never encode unknown/unparsed power as 0 — missing components stay `null`.
- ❌ Never compare synthesis-scope total directly to the full-system 18 W — use `scope_budget`.
- ❌ Never select Joules when the capability manifest says `wrapper-only` (the wrapper returns an Xcelium signature).
- ❌ Never describe a Genus/Joules estimate as Voltus post-route power/EM/IR signoff.
- ❌ Never "fix" a budget miss by lowering the activity assumption.
- ✅ activity-driven requires activity file + scope/time-window mapping + coverage threshold.
- ✅ vectorless-estimate may produce a valid estimate, but final report MUST carry `power_closed=false` + reconciliation pending.

## Workflow
1. Read the release-candidate manifest + the implementation native power report + activity set +
   power-intent set + scope budget + capability manifest.
2. Select engine/method: Genus native (consume-native-evidence) is the Stage-0 baseline; Joules
   only after capability smoke.
3. Run `analyze_power.py` → parse internal/switching/leakage/total (+ units), enforce
   activity/mapping/coverage/scope-budget, emit `synth_power_report.json`.
4. `budget_verdict` ∈ pass|fail|advisory|not_evaluable. `not_evaluable` when activity/mapping/scope
   are missing or incomparable — recorded as a CLAIM_GAP, never a silent pass.

## Output
`designs/<name>/synthesis/power/synth_power_report.json` matching `synth_power_report.schema.json`.
