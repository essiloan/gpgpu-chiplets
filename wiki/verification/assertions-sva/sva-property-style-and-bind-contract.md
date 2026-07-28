---
title: SVA Property Style and Bind Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness SVA assertions
source_links:
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://www.accellera.org/downloads/standards/sva"
  - "local:wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md"
  - "local:.claude/skills/bb-invoke-jaspergold/SKILL.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, formal, rtl]
topic_tags: [area/verification, concept/assertions, concept/sva]
confidence: high
---

# SVA Property Style and Bind Contract

## Decision

Assertions are first-class verification collateral. They should be written as reusable bindable modules when a property applies to multiple wrappers, CBBs or interfaces.

## Property Categories

| category | examples |
|---|---|
| protocol safety | valid data stability, no response without request, no underflow. |
| reset safety | reset clears outstanding state, reset release is synchronous in destination domain. |
| structural intent | one-hot grant, Gray pointer one-bit transition, ID allocation uniqueness. |
| fault policy | illegal access raises defined error and visible sticky status. |
| bounded liveness | request accepted eventually under explicit fairness assumptions. |

## Style Rules

- Name properties with `p_<interface>_<condition>`.
- Name assertions with `a_<interface>_<condition>`.
- Put assumptions in a separate section or module from guarantees.
- Use `disable iff` for reset only when reset behavior is not the property under test.
- Do not assume away backpressure, errors or full/empty states that the property must verify.
- For formal, document every environment assumption in the proof report.

## Bind Metadata

```yaml
assertion_bind:
  target_module:
  bind_file:
  checker_module:
  clock:
  reset:
  parameters:
  requirements:
  severity: p0 | p1 | p2
```

## Simulation and Formal Split

| use | assertion treatment |
|---|---|
| simulation | fail fast on P0 safety properties; keep messages actionable. |
| formal | prove small invariant properties; mark bounds and assumptions. |
| CDC/RDC | use structural CDC tool evidence, not only SVA. |

## Minimum P0 Assertions

- ready/valid data stability under stall;
- no response without outstanding request;
- outstanding count not negative or above capacity;
- reset resolves outstanding state per policy;
- fault bit eventually visible after denied access.

