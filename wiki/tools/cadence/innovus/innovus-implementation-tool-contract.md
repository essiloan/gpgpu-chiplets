---
title: Innovus Implementation Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence Innovus implementation tool use
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/references/innovus_flow_template.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/Gotcha/innovus_pitfalls.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, physical-design]
topic_tags: [area/eda-tools, area/physical-design, concept/innovus]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Innovus Implementation Tool Contract

## Role

Innovus is the local implementation backbone. It replaces the open-source Magic/QRouter/KLayout style backend with one Cadence implementation database and a Tcl-driven physical flow.

## Local Execution Contract

| item | local policy |
|---|---|
| Version | Innovus 25.12 family via the site wrapper. |
| Invocation | `/data/eda_tools/z_cadence/bin/innovus -no_gui -files <tcl>` through harness scripts. |
| Inputs | Genus netlist, SDC, ASAP7 tech/cell LEF, Liberty corners, QRC tech files, optional floorplan fragment. |
| Core phases | init, floorplan, power, place, CTS, route, post-route optimization, extraction, timing, DRC, streamOut. |
| Outputs | saved `.enc` database, routed DEF, GDS, timing/area/DRC reports and parsed JSON. |

## Evidence Requirements

- rendered Innovus Tcl;
- version and exit marker in log;
- `.enc` saved design;
- DEF and GDS when streamout is requested;
- timing report with corner names;
- DRC/connectivity evidence if verification phase is included;
- parsed area, density, WNS/hold WNS and DRC metrics.

## Local Caveats

| caveat | consequence |
|---|---|
| LEF load order matters | tech LEF must precede cell LEF. |
| QRC is routed through Innovus | direct Quantus invocation is not the current path. |
| Tempus not standalone | Innovus timing is the current timing engine. |
| Voltus not standalone | Innovus rail-analysis is the current power/IR engine. |
| Pegasus not installed | Innovus in-flow DRC is not foundry signoff DRC. |

## Iteration Policy

| failure | first iteration |
|---|---|
| setup WNS negative | useful skew and post-route optimization, then return to synthesis if structural. |
| hold WNS negative | hold buffer/post-route hold optimization. |
| congestion | reduce utilization or improve floorplan/pin placement. |
| DRC violations | route repair/ECO route, then rerun verification. |
| GDS streamout missing | check map file and standard-cell GDS merge paths. |

## Review Checklist

- Does the floorplan fragment come from MAS-derived IO policy?
- Are power nets and ground nets consistent with ASAP7 conventions?
- Are per-corner reports preserved, not only the worst global number?
- Are in-flow DRC results labeled accurately?

