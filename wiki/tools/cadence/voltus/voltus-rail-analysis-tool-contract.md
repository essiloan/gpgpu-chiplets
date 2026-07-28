---
title: Voltus Rail Analysis Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness power IR current-density analysis
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-voltus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-voltus/references/voltus_flow.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-voltus/Gotcha/voltus_pitfalls.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, power, rail-analysis]
topic_tags:
  - "area/eda-tools"
  - "area/physical-design"
  - "concept/voltus"
  - "concept/ir-drop"
  - "concept/power"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Voltus Rail Analysis Tool Contract

## Role

Voltus is the Cadence power integrity product family, but standalone `voltus` is not currently available on `Chiplet_Server`. The harness skill named `bb-invoke-voltus` runs Innovus rail-analysis commands and records that engine explicitly.

## Current Execution Contract

| item | local policy |
|---|---|
| Engine | Innovus rail-analysis. |
| Standalone Voltus | Upgrade path only. |
| Inputs | Innovus saved design, SPEF, Liberty, power/ground nets, activity file for dynamic mode. |
| Modes | static or dynamic rail analysis. |
| Outputs | power report, IR report, current-density evidence, parsed JSON. |

## Live Command Constraints

Local probes recorded these command-level facts:

- `analyze_rail` uses a domain or net type with output directory, not a guessed `-type static` form;
- `set_rail_analysis_mode` selects static/dynamic method and accuracy;
- `set_rail_analysis_domain` names power and ground nets;
- `create_power_pads` supports `-auto_fetch`;
- `report_em` was not available in the local Innovus help probe.

## Evidence Policy

| field | acceptance |
|---|---|
| `ir_drop_mv` | numeric worst IR value when parsed. |
| `power_mw` | switching/internal/leakage/total when report supports it. |
| `em_violations` | numeric only if parsed from evidence; `null` means not clean. |
| `em_evidence_status` | must distinguish `parsed` from `unparsed`. |
| `rail_report_paths` | preserve IR and current-density report paths. |

## GPGPU-Chiplet Use

ASAP7 nominal voltage is low, so IR evidence is a required research-flow PD gate item. The 35 mV soft budget is a harness policy, not a universal foundry rule.

## Review Checklist

- Is the engine recorded as `innovus_rail_analysis`?
- Is dynamic mode blocked if activity file is missing?
- Is missing EM/current evidence treated as unknown, not zero?
- Are power and ground net names explicit?

