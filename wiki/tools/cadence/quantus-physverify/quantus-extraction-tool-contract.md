---
title: Quantus Extraction Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Quantus/QRC extraction path
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-quantus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-quantus/references/qrc_setup.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-quantus/Gotcha/quantus_pitfalls.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, extraction]
topic_tags: [area/eda-tools, area/physical-design, concept/quantus, concept/spef]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Quantus Extraction Tool Contract

## Role

Quantus/QRC extraction provides parasitic RC evidence for post-route timing and rail/power analysis. In the current harness, QRC is invoked through Innovus `extractRC` rather than a direct standalone `quantus` command.

## Current Execution Contract

| item | local policy |
|---|---|
| Engine | Innovus wrapper plus QRC/extractRC. |
| Direct `quantus` | Not a supported current path on this server. |
| Inputs | Innovus saved design or routed DEF/LEF, QRC tech file, top module and corner. |
| Outputs | SPEF, extraction report, log and parsed RC summary JSON. |

## SPEF Acceptance

A SPEF is acceptable only when:

- generated from a routed design or explicitly documented DEF/LEF path;
- corner and QRC tech file are named;
- file size is non-trivial;
- parser records net count/cap/res summary when available;
- downstream timing/rail report references the intended SPEF.

## Failure Conditions

| symptom | classification | action |
|---|---|---|
| QRC tech file missing | PDK binding | fix ASAP7 environment or corner selection. |
| SPEF less than minimal size | extraction setup | inspect enc/DEF loading. |
| direct `quantus` library failure | environment | continue through Innovus wrapper; do not call direct binary. |
| timing mismatch versus internal RC | corner/QRC inconsistency | align QRC tech files and MMMC views. |

## Review Checklist

- Is extraction corner visible?
- Is SPEF consumed by the same corner timing/rail analysis?
- Is the current wrapper path separated from future standalone Quantus?
- Is zero parasitic evidence treated as failure?

