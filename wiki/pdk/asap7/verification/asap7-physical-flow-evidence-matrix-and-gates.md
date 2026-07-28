---
title: ASAP7 Physical Flow Evidence Matrix and Gates
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 verification and signoff evidence gates
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "lint"
  - "synthesis"
  - "lec"
  - "simulation"
  - "place-route"
  - "sta"
  - "extraction"
  - "streamout"
  - "reporting"
topic_tags: [pdk/asap7, area/verification, area/physical-design, concept/evidence-gate]
confidence: high
---

# ASAP7 Physical Flow Evidence Matrix and Gates

## Purpose

This matrix defines what evidence must exist before a Babel agent reports an ASAP7 physical-flow milestone as complete. It complements, rather than replaces, stage-specific scripts and generated reports.

## Evidence Matrix

| Gate | Evidence | Pass language |
|---|---|---|
| PDK inventory | Root path, commit, asset counts, library version. | "ASAP7 r1p7 / r28 binding checked." |
| RTL scope | Frozen GPGPU/DRAM boundary and wrapper-only diff. | "Core RTL unchanged; wrapper changes listed." |
| Synthesis | Genus log, constraints, Liberty filelist, area/timing/power summary. | "Synthesis completed under selected ASAP7 Liberty views." |
| LEC | `lec` report or explicit blocked reason. | "RTL/netlist equivalence checked for stated scope." |
| Floorplan | Innovus floorplan log, site, utilization, die/core dimensions. | "Floorplan generated with ASAP7 site and LEF views." |
| Place/route | Innovus logs, timing snapshot, congestion/design checks. | "Implementation evidence captured; open violations listed." |
| MMMC timing | SS/TT/FF timing reports or explicit corner subset. | "Timing checked across requested ASAP7 corners." |
| Extraction | QRC tech file, extraction log, SPEF/RC artifact if generated. | "Extraction used typ03 ASAP7 QRC" or limitation. |
| Power/rail | Power report, rail-analysis log if run, assumptions. | "Power/rail evidence generated under stated stimulus." |
| GDS StreamOut | StreamOut log, layermap, GDS merge list, GDS artifact. | "No-tapeout GDS artifact generated." |
| DRC/LVS/PEX | Tool/deck evidence. | Only claim what was actually run. |

## Minimum Report Bundle

For an enterprise-level handoff, collect:

```text
reports/
  pdk_manifest.yaml
  tool_versions.md
  synthesis/
  lec/
  innovus/
  timing/
  extraction/
  power/
  streamout/
  limitations.md
```

## Failure Handling

- A missing optional stage can be acceptable if the limitation is explicit.
- A missing PDK root, tech LEF, cell LEF, or Liberty glob is a hard failure.
- A missing Calibre deck is not a hard failure for no-tapeout implementation, but it blocks Calibre DRC/LVS/PEX claims.
- A mismatch between PRD/ARCH/MAS top names and implementation top names blocks handoff.

## Search Hooks

Use these terms in retrieval validation:

- `ASAP7 PDK inventory r28 tech LEF Liberty QRC`
- `ASAP7 MMMC ss_0p72v_100c tt_0p77v_25c ff_0p88v_m40c`
- `ASAP7 Calibre deck not bundled DRC LVS PEX boundary`
- `ASAP7 GDS streamout layermap merge`

