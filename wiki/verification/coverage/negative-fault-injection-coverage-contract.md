---
title: Negative Test and Fault Injection Coverage Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness negative tests fault injection coverage
source_links:
  - "local:wiki/design-patterns/verification-driven/architecture-risk-coverage-and-fault-injection-pattern.md"
  - "local:wiki/verification/assertions-sva/reset-fault-security-assertion-suite.md"
  - "url:https://opentitan.org/book/doc/contributing/dv/index.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, formal]
topic_tags: [area/verification, concept/fault-injection, concept/coverage]
confidence: high
---

# Negative Test and Fault Injection Coverage Contract

## Decision

Happy-path tests are insufficient for wrapper signoff. Every P0 error policy needs at least one negative test, assertion or formal cover proving that the error path is reachable and checked.

## Required Negative Families

| family | examples | expected observation |
|---|---|---|
| bad command | malformed length, bad version, doorbell while busy. | command rejected and completion/fault visible. |
| bad address | reserved aperture, bank hole, unaligned if disallowed. | error response and no memory side effect. |
| bad privilege | locked debug, unauthorized clear, illegal mode. | denial and sticky security/fault state. |
| bad timing | reset during outstanding, late response after reset. | deterministic drain/cancel/poison. |
| bad backpressure | long channel stall, response delay. | no data instability, no dropped transaction. |

## Coverage Items

```yaml
negative_coverage:
  fault_id:
  injected_by:
  expected_checker:
  expected_status:
  observed_artifacts:
  pass:
```

## Injection Boundaries

- Inject at wrapper-visible inputs, bus responses, reset controls or register writes.
- Do not edit frozen GPGPU or DRAM internals to create a fault.
- Do not use simulator force as signoff stimulus unless the architecture explicitly owns that injection mode.
- Do not hide untestable faults; record residual risk.

## Closure

Negative coverage is closed only when:

- the fault is injected;
- the DUT observes it;
- the expected error is checked;
- an unintended success is rejected;
- the status/fault side effect is visible and cleared only by the allowed sequence.

