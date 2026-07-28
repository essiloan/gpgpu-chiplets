---
title: Architecture Risk Coverage and Fault Injection Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets risk coverage
source_links:
  - "local:wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md"
  - "local:wiki/verification/testbench-patterns/architecture-to-verification-traceability.md"
  - "local:wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "url:https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, verification, formal, signoff]
topic_tags:
  - "area/verification"
  - "area/chiplet"
  - "concept/risk"
  - "concept/coverage"
  - "concept/fault-injection"
confidence: high
---

# Architecture Risk Coverage and Fault Injection Pattern

## Purpose

This pattern converts architecture risks into verification targets. It complements the existing requirements traceability note by requiring negative tests, fault injection and explicit residual-risk tracking.

## Risk Record

```yaml
architecture_risk:
  id: RISK-###
  statement:
  source:
  affected_viewpoints: [interface, performance, security, physical, verification]
  likelihood: low | medium | high
  impact: low | medium | high
  mitigation:
  detection_method:
  verification_targets:
    - directed_test:
    - assertion:
    - coverage:
    - report_check:
  residual_risk:
  owner:
  status: open | mitigated | accepted | retired
```

## High-Value Fault Injection Points

| injection point | fault examples | expected observation |
|---|---|---|
| command descriptor | bad version, illegal length, bad aperture | command rejected and fault completion |
| AXI fabric | decode miss, timeout, response error | deterministic response and first-fault log |
| memory window | out-of-range read/write, permission violation | no data leak, no partial illegal write |
| reset controller | reset during outstanding, clock stopped | no false success, drain/fault visible |
| HIPI/link model | link not ready, management path failure | command blocked, status readable if possible |
| debug/lifecycle | unauthorized debug write | denied access and security alert |

## Coverage Closure Pattern

| coverage item | minimum closure evidence |
|---|---|
| every accepted requirement | test/assertion/report or explicit inspection evidence |
| every high-risk fault | injected at least once or marked untestable with rationale |
| every sticky fault bit | set, observed, cleared under allowed policy |
| every reset state | reached by directed test or formal cover |
| every aperture permission | positive and negative access tests |
| every command status | success, busy, malformed, denied, timeout and reset-failed |

## Guardrails

- Do not accept a risk as mitigated because a happy-path test passed.
- Do not count code coverage as requirement coverage without mapping.
- Do not inject faults by modifying frozen core internals unless the test environment owns that method.
- Do not hide untestable risks; mark residual risk and required future evidence.

## Read Next

| topic | local note |
|---|---|
| requirement gates | `wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md` |
| verification trace | `wiki/verification/testbench-patterns/architecture-to-verification-traceability.md` |
| RAS | `wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md` |
