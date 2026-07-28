---
title: Floorplan Utilization Macro and Boundary Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness floorplan utilization and boundary planning
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/ifp/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [floorplan, physical-design]
topic_tags: [area/physical-design, concept/floorplan, concept/utilization]
confidence: high
---

# Floorplan Utilization Macro and Boundary Contract

## Scope

This note governs early floorplan choices for the `gpgpu_chiplets` logic die. It does not
assert a closed physical implementation. It records the choices that must be explicit before
Innovus or any alternate PD engine is run.

## Required Inputs

| Input | Minimum definition |
|---|---|
| Top module | Same name across PRD, arch spec, MAS, netlist and SDC. |
| Core site | Current ASAP7 r28 site from the local LEF inventory. |
| Utilization target | Initial target plus allowed relaxation range. |
| Aspect ratio | Default and justification if not square/near-square. |
| Macro/blackbox list | DRAM VIP, HIPI PHY placeholder, SRAM/memory macros and behavioral-only blocks. |
| Boundary classes | HIPI edge, DRAM/TSV edge, host/debug pins, power pins, scan/test pins. |

## Utilization Policy

| Condition | Action |
|---|---|
| Unknown congestion | Start conservatively and leave margin for 1024-bit internal datapaths. |
| Wide AXI/DRAM buses cross the core | Lower utilization or floorplan bus corridors before placement. |
| Behavioral model treated as blackbox | Reserve boundary region but label it non-product. |
| License-blocked PD run | Keep utilization as a planning assumption, not measured closure evidence. |

## Boundary Planning

- Place HIPI-related pins on the external D2D-facing side in the floorplan note.
- Place DRAM/TSV boundary signals on the memory-facing side; do not imply real TSV implementation.
- Keep management, reset, lifecycle and debug pins reachable during degraded datapath states.
- Reserve power rings/stripes before declaring pin placement stable.
- Mark every physical placeholder as `behavioral`, `blackbox`, `abstract`, or `real standard-cell RTL`.

## Exit Criteria

```yaml
floorplan_contract:
  die_area:
  core_area:
  utilization_target:
  aspect_ratio:
  site:
  boundary_edges:
    hipi:
    dram_tsv:
    debug_mgmt:
    power:
  congestion_risks:
  blackboxes:
  non_goals:
```

