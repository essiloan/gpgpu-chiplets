---
title: Timing Physical ECO and Change Control
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness physical ECO governance
source_links:
  - "local:/home/s8/Babel/wiki/physical-design/sta/static-timing-analysis-exception-and-closure-policy.md"
  - "local:/home/s8/Babel/wiki/physical-design/placement-route/routing-drc-antenna-and-eco-policy.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [physical-design, sta, signoff]
topic_tags: [area/physical-design, concept/eco, concept/change-control]
confidence: high
---

# Timing Physical ECO and Change Control

## Scope

ECOs are allowed only when they preserve architecture authority and leave reproducible evidence.
They must not become an untracked way to modify frozen IP or mask invalid constraints.

## ECO Classes

| Class | Examples | Required follow-up |
|---|---|---|
| Timing ECO | Buffer insertion, cell sizing, useful skew, hold fix. | Re-run STA; LEC if netlist changes. |
| DRC ECO | Spacing/via/routing repair. | Re-run DRC and check timing side effects. |
| Congestion ECO | Utilization change, region/blockage adjustment. | Re-run place/route summaries. |
| Power ECO | Stripe/ring change, buffer relocation for rail. | Re-run rail and timing checks. |
| RTL ECO | Wrapper-level logic fix. | Return upstream to RTL/verif/synth before PD. |

## Forbidden ECOs

- Editing frozen GPGPU or DRAM VIP internals.
- Adding unsupported timing exceptions to pass timing.
- Removing debug/RAS/DFT pins without architecture approval.
- Treating model-only PHY/TSV fixes as product physical closure.

## ECO Record

```yaml
eco_record:
  id:
  trigger:
  class:
  before_artifacts:
  after_artifacts:
  commands:
  changed_instances_or_nets:
  reports_rerun:
  residual_risk:
```

## Acceptance

An ECO is accepted only after the affected evidence is regenerated. A timing ECO without
updated timing is incomplete; a netlist-changing ECO without equivalence evidence is incomplete.

