---
title: JasperGold Formal Proof Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness JasperGold formal
source_links:
  - "local:.claude/skills/bb-invoke-jaspergold/SKILL.md"
  - "local:wiki/tools/cadence/jaspergold/jaspergold-formal-cdc-lint-tool-contract.md"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, formal]
topic_tags: [area/verification, concept/formal, concept/jaspergold]
confidence: high
---

# JasperGold Formal Proof Contract

## Purpose

JasperGold formal is used for small wrapper, CBB and protocol properties where exhaustive or bounded proof provides stronger evidence than simulation alone.

## Good Formal Targets

| target | property examples |
|---|---|
| FIFO/skid/register slices | no loss, no duplication, no underflow, no overflow. |
| arbiters | one-hot grant, grant implies request, bounded fairness under assumptions. |
| AXI ID scoreboard | no response without request, no duplicate active ID mapping. |
| reset/fault FSM | no false success after reset, denied access eventually visible. |
| CDC wrappers | structural intent plus related safety invariants; CDC tool still required. |

## Proof Record

```yaml
formal_proof:
  top_module:
  property_file:
  engine: jaspergold
  assumptions:
  guarantees:
  bounded_depth:
  results:
    proven:
    falsified:
    inconclusive:
  artifacts:
```

## Assumption Discipline

- Environment assumptions must be listed beside the proof result.
- A property must not assume the same condition it claims to prove.
- Backpressure and error behavior must not be excluded unless the design contract excludes them.
- Bounded liveness claims must include the bound.

## Handoff Semantics

| result | action |
|---|---|
| proven | can strengthen simulation evidence for the named requirement. |
| falsified | open `rtl-needs-fix` with counterexample path. |
| inconclusive | not a pass; increase bound, simplify target or use simulation evidence. |
| license/tool failure | escalation, not a waiver. |

