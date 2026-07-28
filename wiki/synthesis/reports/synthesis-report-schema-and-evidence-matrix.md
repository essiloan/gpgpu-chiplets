---
title: Synthesis Report Schema and Evidence Matrix
type: design-note
status: reviewed
scope: Babel/cadence_harness synth_report evidence contract
source_links:
  - "local:/home/s8/Babel/.claude/schemas/synth_report.schema.json"
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/doc/cadence_harness/p1_fix_record_2026-07-08.md"
  - "local:/home/s8/Babel/doc/cadence_harness/p2_flow_fix_record_2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, timing, verification, physical-design]
topic_tags: [area/eda-tools, concept/synthesis-report, concept/evidence, concept/schema]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Synthesis Report Schema and Evidence Matrix

## Decision

`synth_report.json` is the machine gate artifact for synthesis. It must represent real evidence and remain schema-valid; parser gaps shall be marked partial/fail, not filled with fabricated values.

## Required Fields

| field | source | rule |
|---|---|---|
| `design_name` | command/MAS | match project name policy. |
| `top_module` | MAS/RTL artifact | match elaborated top. |
| `wns_ns`, `tns_ns` | timing report | numeric, scenario-aware. |
| `area_um2` | Genus area report | > 0 on success. |
| `cell_count` | Genus report | > 0 on success. |
| `cdc_clean` | JasperGold CDC/RDC report | mandatory before handoff. |
| `lec_match` | Conformal report | mandatory before handoff. |
| `corners[]` | timing engine/parser | min one; empty is fail-closed. |
| `inputs[]` | hash manifest | MAS, RTL artifact, test report, constraints. |
| `outputs[]` | hash manifest | netlist, reports, SDF if produced. |
| `iteration_count` | synthesis stage | bounded by policy. |

## Evidence Matrix

| evidence | producer | consumer | handoff status |
|---|---|---|---|
| SDC artifact and lint log | `bb-create-sdc` | Genus, timing, PD | required. |
| Genus log/TCL/report | `bb-invoke-genus` | synthesis reviewer | required. |
| netlist | Genus | LEC, STA, PD | required. |
| SDF | Genus best effort | GLS/debug | optional but recorded. |
| CDC/RDC report | JasperGold CDC path | gate runner | required. |
| LEC report | Conformal | gate runner, PD | required. |
| timing report | Innovus/Tempus/Genus stage | gate runner | required for claimed timing closure. |

## Parser Discipline

| parser issue | required behavior |
|---|---|
| cannot extract cell count | fail/partial with warning. |
| no timing corner records | fail gate. |
| timeout or license failure | environment error, not zero-valued success. |
| report format changed | update parser and keep raw report. |

## Human Review Summary

Every synthesis completion note should state:

- tool versions;
- top module;
- netlist path;
- cell count and area;
- WNS/TNS and corners;
- CDC/RDC status;
- LEC status;
- notable warnings;
- known environment limitations.

## Anti-Fabrication Rule

Never synthesize placeholder values such as `cell_count: 1`, `wns_ns: 0`, `lec_match: true`, or `cdc_clean: true` to satisfy the schema. The gate exists to prevent that class of failure.

