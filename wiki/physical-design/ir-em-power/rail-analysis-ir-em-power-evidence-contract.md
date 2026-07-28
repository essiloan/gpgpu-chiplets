---
title: Rail Analysis IR EM and Power Evidence Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness IR drop EM power evidence
source_links:
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/pdn-ring-stripe-power-intent-contract.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [ir-em-power, physical-design, signoff]
topic_tags: [area/physical-design, concept/ir-drop, concept/em, concept/power]
confidence: high
---

# Rail Analysis IR EM and Power Evidence Contract

## Local Tool Boundary

The current server does not expose standalone Voltus on PATH. Local notes record Innovus
rail-analysis commands as the current harness path. Standalone Voltus remains an upgrade path.

## Evidence Classes

| Class | Required evidence | Claim level |
|---|---|---|
| Vectorless/static power | Power assumptions and report. | Planning evidence. |
| Activity-based power | Simulation/SAIF/VCD source and report. | Stronger research evidence. |
| IR drop | Rail-analysis setup, PDN, supply and output plot/report. | Research-flow rail evidence unless signoff tool/deck supports more. |
| Current density | Current-density report or plot if supported. | Do not call full EM signoff without supported command/deck. |
| Package PI/SI | Package model and tool evidence. | Out of Phase A unless explicitly supplied. |

## Report Contract

```yaml
rail_power_report:
  engine:
  method:
  supply_nets:
  ground_nets:
  activity_source:
  power_summary:
  ir_drop:
    max_drop_mv:
    report_path:
  current_density:
    result:
    report_path:
  unsupported_metrics:
  limitations:
```

## Fail-Closed Conditions

- Missing PDN or power nets.
- Missing activity source when report claims activity-based power.
- Missing rail-analysis report.
- Tool command not available.
- Attempt to classify unsupported current-density output as EM signoff.

## GPGPU-Specific Risks

- Memory traffic bursts can stress PDN near DRAM/fabric boundaries.
- HIPI link activity can create localized switching not captured by core-only activity.
- Debug/management logic must remain powered for error reporting.

