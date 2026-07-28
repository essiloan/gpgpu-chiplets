---
name: bb-audit-dft-readiness
description: "Synthesis-stage DFT/JTAG readiness audit (cadence_harness). Profile-gated: architecture-readiness (research) audits DFT spec consistency, JTAG/TAP/test-mode RTL reachability, scan-enable/test-clock/test-reset/ICG-bypass intent, memory/DRAM blackbox test boundary, and IEEE 1838 die/stack access planning — manufacturing_test_claim=prohibited, NO netlist rewrite. production-test profile fail-closes DFT_ENGINE_UNAVAILABLE when Modus is not on PATH (current server). NEVER fakes Modus insertion/ATPG/collateral. Emits synth_dft_report.json (stage=dft). Trigger: bba-synth-dft worker (Stage 1) or explicit /bb-audit-dft-readiness."
model: sonnet
---

# bb-audit-dft-readiness (cadence_harness)

> DFT/JTAG is an architecture requirement that must NOT disappear from the flow just because
> Modus isn't installed (synthesis refactor plan §4.15/§6.9/§9.4). This skill keeps a DFT
> owner in the loop with a typed capability gap rather than hiding or fabricating evidence.

## Role
Produce the synthesis-stage DFT evidence (`synth_dft_report.json`, stage=dft) consumed by
`synth_fanin.py` / `assemble_synth_report.py`. Two profiles (from `synthesis_profile.json`
`dft` axis):

| profile | what runs on this server | manufacturing_test_claim |
| --- | --- | --- |
| `architecture-readiness` | audit only (spec + RTL reachability + intent + boundaries + IEEE 1838 planning). `netlist_transform=none` — the release candidate = logic candidate bytes. | **prohibited** |
| `production-test` | none — `modus` not on PATH → `engine_status=MODUS_NOT_ON_PATH`, fail-closed `DFT_ENGINE_UNAVAILABLE`. | not_claimed (blocked) |

## Workflow
1. `synth_preflight.py` → confirm `modus` capability (expected `MODUS_NOT_ON_PATH` here).
2. Read `mas/mas.json` DFT/JTAG/test section + `rtl_artifact.json` + the sealed logic candidate manifest.
3. Run `audit_dft.py`:
   - **research**: walk the checklist (spec frozen, JTAG/TAP/test-mode RTL reachability, scan
     enable / test clk / test rst / ICG bypass intent, memory/DRAM blackbox test boundary,
     IEEE 1838 die/stack access planning) → `architecture_intent_complete`, `production_gap_reasons[]`.
   - **production**: short-circuit to `engine_status=MODUS_NOT_ON_PATH`, `insertion_status=not_executed`,
     `manufacturing_test_claim=not_claimed`, exit non-zero (`DFT_ENGINE_UNAVAILABLE`).
4. Emit `synth_dft_report.json` (validates against `synth_dft_report.schema.json`).

## Hard rules
- ❌ Never describe JTAG RTL port presence as "production DFT complete".
- ❌ Never rewrite the logic candidate in-place under research profile (`netlist_transform` must be `none`).
- ❌ Never fabricate scan chains / ATPG coverage / DFT DRC numbers.
- ✅ Production-test profile MUST fail-closed when `modus` is absent — the typed blocker is the correct artifact.

## Output
`designs/<name>/synthesis/dft/synth_dft_report.json` matching `synth_dft_report.schema.json`.
