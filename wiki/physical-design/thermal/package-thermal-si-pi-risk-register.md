---
title: Package Thermal SI PI Risk Register
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness package thermal signal and power integrity risks
source_links:
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://www.cadence.com/en_US/home/tools/ic-package-design-and-analysis/signal-and-power-integrity.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [package, power-plan, physical-design]
topic_tags: [area/chiplet, area/physical-design, concept/thermal, concept/signal-integrity]
confidence: high
---

# Package Thermal SI PI Risk Register

## Scope

This project models chiplet/package concerns at architecture and harness-documentation level.
No product package SI/PI/thermal signoff is claimed.

## Risk Register

| Risk | Trigger | Mitigation in Phase A |
|---|---|---|
| DRAM stack hotspot | Sustained memory traffic and local compute activity. | Thermal status/throttle hooks and workload activity notes. |
| PDN droop near memory/fabric | Wide DRAM/AXI bursts. | PDN plan, rail-analysis contract and activity source tracking. |
| HIPI SI margin unknown | Behavioral HIPI endpoint, no real channel model. | Link error counters, loopback tests, no PHY signoff claim. |
| TSV/microbump reliability unknown | DRAM/TSV modeled, not physically implemented. | Explicit model boundary and package non-goal. |
| Package/board resonance | No package PI model. | Out-of-scope entry; require Sigrity/package evidence in future. |
| Debug unavailable during thermal fault | Management power/clock path coupled to datapath. | Separate debug/lifecycle planning and reset tests. |

## Required Architecture Hooks

```yaml
package_risk_hooks:
  thermal:
    temp_status:
    throttle_request:
    emergency_shutdown_model:
  power_integrity:
    activity_class:
    rail_report_pointer:
  hipi_si:
    loopback_enable:
    prbs_or_pattern_mode:
    error_counters:
  debug:
    first_fault_log:
    lifecycle_gate:
```

## Future Evidence Needed

- package stackup and bump/TSV map;
- SI/PI model and analysis report;
- thermal model and workload power map;
- product reliability assumptions.

