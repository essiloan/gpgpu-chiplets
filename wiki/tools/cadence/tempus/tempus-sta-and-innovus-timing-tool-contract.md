---
title: Tempus STA and Innovus Timing Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness timing signoff path
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-tempus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-tempus/references/mmmc_recipe.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/skills/bb-gate/references/asap7_cadence_signoff_list.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, static-timing-analysis]
topic_tags: [area/eda-tools, area/physical-design, concept/tempus, concept/sta]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Tempus STA and Innovus Timing Tool Contract

## Role

Tempus is the Cadence signoff STA product. On the current `Chiplet_Server`, standalone `tempus` is not on PATH, so the harness timing skill uses Innovus integrated timing by default while preserving a Tempus upgrade path.

## Current Engine Matrix

| engine | status | allowed claim |
|---|---|---|
| `engine=innovus` | current runnable path | Local timing evidence from Innovus `timeDesign` and reports. |
| `engine=tempus` | documented upgrade path | Future standalone Tempus flow when binary/license exists. |

## Inputs

- design name and top module;
- Genus netlist and SDC for synthesis-stage timing;
- Innovus saved design for post-PD timing;
- SPEF when available for post-route accuracy;
- MMMC corner list.

## Outputs

- rendered `innovus_timing.tcl` or future `tempus.tcl`;
- setup and hold reports;
- per-corner WNS/TNS;
- `timing_met`;
- `timing_signoff.json` or stage-specific STA JSON.

## Timing Claim Boundaries

| claim | required evidence |
|---|---|
| Synthesis timing estimate | Genus timing report or synthesis-stage timing JSON. |
| Post-route local timing closure | Innovus integrated timing across required corners. |
| Standalone Tempus signoff | Future `tempus` run with versioned evidence and parser support. |
| Tapeout-ready timing | Not claimable from current ASAP7 research-flow alone. |

## Review Checklist

- Is the actual engine named?
- Are setup and hold both reported?
- Are corner names normalized to ASAP7 Cadence corner names?
- Does the report flag missing SPEF as lower-quality evidence?

