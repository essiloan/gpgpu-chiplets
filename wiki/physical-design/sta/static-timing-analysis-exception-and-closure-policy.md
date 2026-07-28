---
title: Static Timing Analysis Exception and Closure Policy
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness STA and timing exceptions
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/wiki/synthesis/constraints/clock-reset-generated-clock-and-exception-contract.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [sta, physical-design, signoff]
topic_tags: [area/physical-design, concept/sta, concept/sdc]
confidence: high
---

# Static Timing Analysis Exception and Closure Policy

## Scope

STA closure in this harness means evidence-backed timing analysis under the local MMMC policy.
It does not imply product signoff unless the correct signoff tool, libraries, extracted parasitics
and reports are present.

## Exception Rules

| Exception | Required source |
|---|---|
| False path | Architecture/CDC evidence that the path is not functionally timed. |
| Multicycle path | Protocol latency requirement and verification coverage. |
| Asynchronous clock group | CDC inventory and synchronization strategy. |
| Case analysis | Mode definition, lifecycle/test setting or reset condition. |
| Max/min delay override | Interface contract and signoff review. |

## Timing Closure Packet

```yaml
timing_closure_packet:
  engine:
  stage: post_synth | post_place | post_cts | post_route
  corners:
    - name:
      setup_wns:
      setup_tns:
      hold_wns:
      hold_tns:
      violating_paths:
  exceptions:
    manifest:
    reviewed_by:
  parasitics:
    spef:
    extraction_engine:
  limitations:
```

## Escalation

- Setup failures after route: first inspect floorplan/congestion and critical path class.
- Hold failures after CTS/route: allow buffer insertion/hold opt, then re-run timing and LEC if netlist changes.
- Paths through model-only DRAM/HIPI blocks: label model limitation and do not claim product timing.
- Paths inside frozen GPGPU core: do not edit core RTL; escalate with path evidence.

## Pass Condition

A physical timing pass requires setup and hold evidence for all requested analysis views, with
the exception manifest checked and no unexplained missing corners.
