---
title: Routing DRC Antenna and ECO Policy
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness routing DRC and ECO control
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/grt/README.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/drt/README.html"
  - "https://si2.org/lef-def-downloads/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [route, physical-design, signoff]
topic_tags: [area/physical-design, concept/routing, concept/drc, concept/eco]
confidence: high
---

# Routing DRC Antenna and ECO Policy

## Scope

Routing evidence must separate route completion, in-flow DRC, antenna handling, timing ECO and
foundry signoff. They are related but not interchangeable.

## Route Evidence

| Evidence | Meaning |
|---|---|
| Global route status | Feasibility and congestion estimate. |
| Detailed route status | Routed wires/vias generated. |
| In-flow DRC | Tool-rule checks available from the implementation database. |
| Antenna report/fix | Process antenna rule handling if supported by tech data. |
| Routed DEF | Physical design exchange output, not signoff by itself. |
| GDS streamOut | Layout stream output, not DRC/LVS proof by itself. |

## ECO Policy

- Timing ECOs must preserve functional equivalence and be followed by LEC when the netlist changes.
- Physical-only ECOs must record the before/after database and command script.
- Repeated ECO loops require a root-cause classification: timing, congestion, DRC, power, or model artifact.
- Do not hide architecture violations with route ECOs.

## DRC Claim Levels

| Claim | Required support |
|---|---|
| "Implementation DRC clean" | Innovus `verify_drc` or equivalent in-flow report with zero violations. |
| "Research-flow DRC clean" | In-flow DRC plus declared PDK limitations. |
| "Foundry signoff DRC clean" | Qualified deck, signoff tool, version, rule deck and report. Not available by default here. |

## Required Debug Packet

```yaml
routing_debug_packet:
  route_engine:
  route_layers:
  violations_by_type:
  antenna_status:
  top_congestion_regions:
  eco_iterations:
  changed_nets:
  signoff_claim_level:
```

