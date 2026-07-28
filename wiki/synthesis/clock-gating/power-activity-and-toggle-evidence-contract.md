---
title: Power Activity and Toggle Evidence Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness synthesis power evidence policy
source_links:
  - "local:/home/s8/Babel/.claude/schemas/synth_report.schema.json"
  - "local:/home/s8/Babel/wiki/design-patterns/power-performance/ppa-telemetry-throttling-and-roofline-governance-pattern.md"
  - "https://www.cadence.com/en_US/home/resources/datasheets/joules-rtl-power-solution-ds.html"
  - "https://standards.ieee.org/ieee/1801/7466/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, synthesis, power]
topic_tags: [area/eda-tools, area/verification, concept/power, concept/activity]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Power Activity and Toggle Evidence Contract

## Decision

Synthesis power numbers are evidence only when the activity source, workload, corner, library and power-intent assumptions are visible. Default or vectorless power is acceptable for triage, not for architectural PPA claims.

## Evidence Levels

| level | source | allowed use |
|---|---|---|
| L0 vectorless | tool default activity. | Smoke/regression trend only. |
| L1 simulation toggle | SAIF/VCD/FSDB from directed tests. | Block-level power triage. |
| L2 workload activity | TinyStories/token decode workload traces. | Architecture PPA discussion. |
| L3 power-intent-aware | UPF/CPF plus activity and modes. | Low-power architecture review. |
| L4 silicon/signoff | product flow with extraction and signoff tools. | Out of current no-tapeout ASAP7 scope. |

## Required Metadata

```yaml
power_evidence:
  tool:
  version:
  netlist_or_rtl:
  library_corner:
  voltage:
  temperature:
  activity_source:
  workload:
  mode:
  clock_gating_policy:
  power_intent:
  limitations:
```

## GPGPU Workload Mapping

| traffic/workload | implication |
|---|---|
| host model load | bursty HIPI/AXI/DRAM traffic; not token steady state. |
| decode per token | GPGPU/DRAM dominant activity; HIPI should be light. |
| debug trace | not representative of production inference. |
| reset/link bring-up | management activity only. |

## Power Claims

| wording | minimum evidence |
|---|---|
| "power report generated" | tool report exists. |
| "power decreased vs baseline" | same workload, library, constraints and tool version. |
| "clock gating effective" | activity-aware comparison with equivalent timing/LEC status. |
| "meets power target" | explicit target, workload and corner, plus limitations. |

## Low-Power Intent Boundary

IEEE 1801/UPF is a standard way to represent power intent in industrial flows, but Phase A may choose "no explicit UPF yet." If so, documents must state that clock gating and enable control are local RTL/synthesis mechanisms, not a full multi-power-domain signoff flow.

