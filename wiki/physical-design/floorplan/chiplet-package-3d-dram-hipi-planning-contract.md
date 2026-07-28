---
title: Chiplet Package 3D DRAM and HIPI Planning Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness chiplet package physical planning
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [architecture, floorplan, physical-design, package]
topic_tags: [area/chiplet, area/physical-design, concept/3d-ic, concept/hipi]
confidence: high
---

# Chiplet Package 3D DRAM and HIPI Planning Contract

## Project Boundary

The architecture has a logic die, a 3D stacked DRAM boundary, and a HIPI-only external
die-to-die/host-facing path. Phase A has RTL-level models and wrappers, not a product HBM PHY,
TSV implementation, package SI/PI signoff or thermal signoff.

## Physical Planning Questions

| Question | Required answer |
|---|---|
| Where is the DRAM/TSV boundary represented? | Floorplan edge/region name, port class, model status. |
| Where is HIPI represented? | HIPI endpoint region, lane/side placeholder, error/status counters. |
| What is real RTL? | Frozen GPGPU wrapper/fabric/register logic and any synthesizable shell. |
| What is a model? | DRAM AXI VIP, future PHY, package channel, thermal behavior. |
| What is excluded? | Real HBM PHY, TSV extraction, package SI/PI, foundry/package qualification. |

## Planning Matrix

| Concern | Architecture requirement | PD note requirement |
|---|---|---|
| 3D DRAM heat | Status/throttle hooks in architecture. | Hotspot risk and thermal non-goal explicitly recorded. |
| DRAM bandwidth | AXI width, outstanding depth and bank wrapper contract. | Route-congestion risk and bus-corridor planning. |
| HIPI link | HIPI-only, no UCIe/CXL/PCIe fallback. | Dedicated boundary region and no alternate D2D pin plan. |
| Debug during failure | Mgmt path must remain accessible. | Debug/lifecycle pin class kept separate from data pins. |
| RAS | Error counters and first-fault log. | Observability pins/registers not optimized away without waiver. |

## Non-Claim Language

Use:

```text
The floorplan reserves a model-level DRAM/TSV boundary and HIPI endpoint region.
```

Do not use:

```text
The 3D DRAM stack, TSV, PHY and package channel are physically signed off.
```

