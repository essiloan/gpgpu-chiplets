---
title: Chiplet Package Thermal and PDN Architecture
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets package thermal PDN
source_links:
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, physical-design, power, signoff]
topic_tags:
  - "area/chiplet"
  - "area/physical-design"
  - "concept/package"
  - "concept/pdn"
  - "concept/thermal"
confidence: high
---

# Chiplet Package Thermal and PDN Architecture

## Scope

This note captures architecture-level package, thermal and power-delivery concerns. It does not claim real 3D package signoff. TSMC 3DFabric/CoWoS, Cadence 3D-IC and Heterogeneous Integration Roadmap materials are used for concern discovery and checklist discipline.

## Architecture Inputs

| Input | Required in architecture |
|---|---|
| Logic die power estimate | Activity classes, clock, rough utilization and report target. |
| 3D DRAM adjacency | TSV boundary, thermal coupling assumption, memory throttle hook. |
| HIPI endpoint region | Lane/PHY boundary placeholder, loopback/error counters. |
| 1024-bit internal datapath | Routing congestion and switching current risk. |
| Management/debug path | Must remain accessible during degraded data path. |

## Package/Physical Concerns

| Concern | Architecture response |
|---|---|
| Hotspot under DRAM stack | Thermal sensor/throttle status and physical floorplan note. |
| PDN droop from wide memory traffic | Power counters, activity classes and PDN budget hook. |
| TSV/bump planning | Top-level TSV boundary ports and no false claim of real PHY. |
| Signal integrity | HIPI lane behavioral model and error counters, real SI deferred. |
| Mechanical/reliability | RAS counters and package-level non-goals documented. |

## Required Handoff Fields

```yaml
package_physical_contract:
  logic_die_process: ASAP7
  no_tapeout: true
  stacked_dram_target_mib: 512
  tsv_boundary: architectural_model
  hipi_phy: behavioral_or_logic_model
  thermal_hooks:
    - temp_status
    - throttle_request
    - emergency_shutdown_model
  pdn_hooks:
    - activity_class
    - rail_analysis_report
    - power_domain_note
```

## PD Checklist

- Define which blocks are real RTL, blackbox, behavioral model or future physical IP.
- Reserve physical notation for DRAM/TSV/HIPI boundaries even if modeled.
- Do not use architecture diagrams as evidence of route feasibility.
- Track congestion risk for 1024-bit paths.
- Tie thermal/power counters to simulation activity or report assumptions.

## Non-Goals

No real HBM PHY, TSV extraction, package SI/PI, thermal solver closure, foundry signoff or product reliability qualification is implied.

