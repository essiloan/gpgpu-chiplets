---
title: Requirement Functional and Code Coverage Closure
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness coverage closure
source_links:
  - "local:.claude/skills/bb-create-verif-plan/SKILL.md"
  - "local:.claude/schemas/test_report.schema.json"
  - "local:wiki/verification/flow/verification-stage-architecture-and-engine-selection.md"
  - "url:https://www.accellera.org/downloads/standards/ucis"
  - "url:https://opentitan.org/book/doc/contributing/dv/index.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/coverage, concept/traceability]
confidence: high
---

# Requirement Functional and Code Coverage Closure

## Closure Model

Coverage closure has three layers:

| layer | question answered | evidence |
|---|---|---|
| requirement coverage | did every accepted requirement receive a test, assertion or review artifact? | trace matrix and FTP mapping. |
| functional coverage | did the TB observe all planned scenarios and negative cases? | coverpoint accounting or equivalent C++ counters. |
| code coverage | did RTL structure execute/toggle enough to expose dead or untested paths? | IMC or Verilator code coverage report. |

No single layer substitutes for the others.

## Required Mapping

```yaml
coverage_item:
  id: FTP-001
  requirement: REQ-...
  stimulus:
  checker:
  scoreboard:
  coverage_metric:
  artifact:
  status: planned | hit | blocked | unreachable
```

## Closure Rules

- P0 requirements must be closed by at least one checker, not only a waveform.
- Every negative requirement must have a negative test or formal proof.
- Every error response code must be observed and checked.
- Every reset state must be reached by simulation or formal cover.
- Code coverage holes on P0 logic block handoff until explained by architecture or fixed by stimulus.

## Coverage Debt

Use a debt record, not a silent waiver:

```yaml
coverage_debt:
  id:
  metric: functional | line | branch | toggle
  path_or_bin:
  reason:
  owner:
  expires:
  required_future_evidence:
```

Coverage debt does not allow `ready-for-synth` unless the quality gate policy explicitly permits that category.

## Project-Specific P0 Closure Set

| target | required evidence |
|---|---|
| command descriptor | success, malformed, denied and reset-during-submit. |
| AXI adapter | ID/order, strobe, response, backpressure and decode miss. |
| DRAM wrapper | bank select, read/write data, error aperture and frozen VIP preservation. |
| firewall/security | permitted access, denied access, sticky fault and clear policy. |
| management progress | CSR read/write while bulk memory traffic is stalled. |

