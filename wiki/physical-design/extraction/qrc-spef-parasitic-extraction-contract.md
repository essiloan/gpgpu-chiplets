---
title: QRC SPEF Parasitic Extraction Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness parasitic extraction and SPEF
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/rcx/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [extraction, sta, physical-design]
topic_tags: [area/physical-design, concept/qrc, concept/spef]
confidence: high
---

# QRC SPEF Parasitic Extraction Contract

## Scope

Parasitic extraction links routed physical geometry to post-route timing and power analysis.
The current harness uses Innovus `extractRC`/QRC wrapper behavior rather than direct standalone
Quantus invocation.

## Required Inputs

| Input | Rule |
|---|---|
| Routed database | Must be produced by the same flow stage being analyzed. |
| QRC tech file | Use local ASAP7 typ03 scaled default unless an explicit override exists. |
| Corner label | Must match MMMC corner naming policy. |
| SPEF output path | Must be recorded and checked for nonzero size. |
| Netlist/DEF match | The extracted design must correspond to the timing netlist. |

## Extraction Report

```yaml
extraction_report:
  engine: innovus_extractRC
  qrc_tech_file:
  corner:
  spef_path:
  spef_size_bytes:
  rc_corner_policy:
  warning_count:
  failed_nets:
  limitations:
```

## Claim Control

- SPEF present means parasitics were exported; it does not mean timing is closed.
- One typ03 QRC file reused across SS/TT/FF must be described as a local limitation.
- Direct Quantus binary availability is not assumed on this server.
- PEX/LVS signoff is separate from timing SPEF extraction.

## Failure Handling

If extraction fails:

1. Check routed DB/DEF presence.
2. Check QRC file path and environment variables.
3. Check license/tool wrapper messages.
4. Mark timing reports as pre-extraction or incomplete.

