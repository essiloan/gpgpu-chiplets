---
title: PDN Ring Stripe and Power Intent Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness power plan and PDN
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/pdn/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [power-plan, physical-design, ir-em-power]
topic_tags: [area/physical-design, concept/pdn, concept/power-integrity]
confidence: high
---

# PDN Ring Stripe and Power Intent Contract

## Scope

This contract defines the minimum power-delivery information needed before PD execution. It
does not claim product PDN signoff; it supports reproducible research-flow power planning.

## Required Decisions

| Decision | Required evidence |
|---|---|
| Power/ground net names | Net names, library power pins, SDC/CPF/UPF consistency if present. |
| Single or multiple domains | Domain list and rationale. Phase A defaults to simple always-on VDD/VSS unless power intent exists. |
| Ring/stripe strategy | Layers, widths, pitches, offsets, blockages, macro handling. |
| Power switch/isolation | Only if backed by UPF/CPF and RTL intent. |
| Activity assumption | Workload class, toggle estimate or simulation source. |
| Rail-analysis target | Static/dynamic method availability and current server limitations. |

## PDN Review Matrix

| Risk | Control |
|---|---|
| Wide DRAM traffic causes local droop | Keep DRAM bus region visible and run rail-analysis when tool support exists. |
| Debug island starves during fault mode | Keep management/debug supply assumptions explicit. |
| Power domains invented late | Require architecture or power-intent source before adding domains. |
| Rail report uses unrealistic activity | Record workload/activity source and confidence. |
| Tool cannot run rail-analysis | Mark the evidence gap rather than passing the gate. |

## Minimal PDN Manifest

```yaml
pdn_contract:
  power_nets: [VDD]
  ground_nets: [VSS]
  domains:
    - name: AON
      supply: VDD
      ground: VSS
      members:
  rings:
  stripes:
  special_routes:
  activity_source:
  rail_analysis_engine:
  limitations:
```

## Project Non-Goals

- No product package PDN signoff.
- No EM signoff without a supported tool/deck and current-density report.
- No multi-voltage claim unless power intent and level-shifter/isolation semantics exist.

