---
title: Physical Design Stage Architecture and Evidence Map
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets physical stage map
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/cadence_flow_overview.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [physical-design, signoff]
topic_tags: [area/physical-design, area/eda-tools, concept/evidence, concept/flow]
confidence: high
---

# Physical Design Stage Architecture and Evidence Map

## Scope

This note defines the physical-design stage map for `gpgpu_chiplets`. It is a knowledge
contract, not proof that the current server can complete all stages. The executable truth is
still the `bb-invoke-*` JSON report and live tool logs.

## Stage Stack

| Stage | Planned harness engine | Required inputs | Evidence artifact |
|---|---|---|---|
| PD readiness | `bb-gate synth` and handoff | gate netlist, SDC, synthesis report, LEC/CDC status. | `quality_gate_synth.json`, `.handoff/ready-for-pd.md`. |
| Init and floorplan | Innovus | netlist, SDC/MMMC, LEF, Liberty, QRC, site. | init log, floorplan TCL, die/core dimensions, DEF. |
| Power plan | Innovus | VDD/VSS naming, power intent, utilization, stripe/ring policy. | power-plan TCL, special nets, connectivity report. |
| Placement | Innovus | floorplan, timing views, blockage/congestion constraints. | placement log, utilization, congestion and timing summary. |
| CTS | Innovus ccopt | clock list, root policy, generated-clock policy. | CTS log, skew/latency report, hold-risk report. |
| Route and opt | Innovus NanoRoute / opt | routed layers, DRC rules from LEF, timing views. | routed DEF, route status, DRC summary, timing report. |
| Extraction | Innovus QRC wrapper | routed design, QRC tech file. | SPEF and extraction log. |
| STA | Innovus timing by default | MMMC views, netlist, SPEF. | per-corner setup/hold WNS/TNS and path reports. |
| Rail/power | Innovus rail-analysis on this server | power nets, activity assumption, PDN. | IR/current-density files, power report, limitation notes. |
| Physical verification | Innovus verify_drc/connectivity; Pegasus/Calibre optional | GDS/DEF/LEF/decks. | DRC/connectivity report; no foundry signoff unless deck evidence exists. |
| StreamOut | Innovus streamOut | map file, merged cell GDS. | GDS path, streamOut log, manifest. |

## Handoff Principles

- Physical design consumes a verified netlist and constraints. It must not change frozen GPGPU or DRAM core RTL.
- Any physical fix that requires RTL edits becomes an upstream issue with a minimal wrapper-level scope.
- Timing exceptions must be sourced from architecture/SDC policy, not invented inside PD to hide failures.
- A green physical gate requires evidence files, not merely a tool command returning zero.
- For ASAP7, all claims must say whether they are predictive-PDK research evidence or product signoff evidence.

## Required Report Packet

```yaml
pd_report:
  design_name:
  top_module:
  input_netlist:
  input_sdc:
  input_corners:
  floorplan:
    die_area:
    core_area:
    utilization:
    boundary_notes:
  implementation:
    placement_status:
    cts_status:
    route_status:
    drc_violations:
  timing:
    setup_wns_by_corner:
    hold_wns_by_corner:
    exception_manifest:
  extraction:
    spef_path:
    qrc_tech_file:
  power_integrity:
    engine:
    ir_drop_summary:
    current_density_summary:
    activity_assumption:
  physical_verification:
    deck:
    result:
    limitations:
  output:
    def_path:
    gds_path:
    enc_path:
```

## Non-Drift Rule

Existing signoff-checklist notes remain valid high-level checklists. This map adds stage
granularity and does not reinterpret the project as product tapeout, full 3D package signoff,
or foundry-certified ASAP7 closure.

