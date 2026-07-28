---
title: Placement Congestion and Wide Datapath Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness placement congestion for wide GPGPU datapaths
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/gpl/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [placement, physical-design]
topic_tags: [area/physical-design, concept/placement, concept/congestion]
confidence: high
---

# Placement Congestion and Wide Datapath Contract

## Scope

The GPGPU integration includes wide internal memory/datapath interfaces. Placement must
explicitly manage congestion risk before route failures are blamed on RTL.

## Congestion Drivers

| Driver | Expected review |
|---|---|
| 1024-bit memory paths | Identify source/sink regions and crossing channels. |
| Multiple outstanding AXI IDs | Check scoreboard/fabric locality and fanout. |
| Debug/RAS fanout | Avoid high-fanout status trees across the whole die without buffering policy. |
| DRAM/TSV boundary | Keep bus paths short to memory-facing region where possible. |
| HIPI endpoint | Keep external link packet/control logic near HIPI boundary. |

## Placement Knobs

| Knob | Use |
|---|---|
| Utilization reduction | First-line response to broad congestion. |
| Region constraints | Keep wrappers/adapters near their boundary. |
| Blockages/halos | Protect macro/blackbox or model regions. |
| Buffering and cloning | Control high fanout and long control nets. |
| Hierarchy preservation | Keep frozen core boundaries understandable for debug and ECO review. |

## Evidence Requirements

```yaml
placement_congestion_report:
  utilization:
  worst_regions:
  overflow_or_congestion_metric:
  top_crossing_nets:
  wide_bus_paths:
  applied_constraints:
  remaining_risks:
```

## Escalation Criteria

- If congestion is localized at a wrapper boundary, propose wrapper-level buffering or interface partitioning.
- If congestion is inside the frozen GPGPU core, do not modify the core. Record it as a core reuse limitation.
- If congestion is caused by model-only PHY/DRAM placeholders, do not treat it as silicon evidence.

