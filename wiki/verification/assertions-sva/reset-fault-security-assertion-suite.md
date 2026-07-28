---
title: Reset Fault and Security Assertion Suite
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness reset fault security assertions
source_links:
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
  - "local:wiki/interfaces/register-map/register-side-effect-and-ral-contract.md"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://opentitan.org/book/doc/contributing/dv/index.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl, formal]
topic_tags: [area/verification, concept/assertions, concept/reset, concept/security]
confidence: high
---

# Reset Fault and Security Assertion Suite

## Purpose

Reset, fault and security assertions protect the wrapper shell around frozen cores. They verify deterministic recovery and visible denial behavior without modifying core internals.

## Reset Properties

| property | requirement |
|---|---|
| reset clears valid outputs | observable outputs return to documented idle values. |
| reset resolves outstanding | outstanding requests are drained, cancelled or poisoned according to architecture. |
| reset release is synchronous | local domain leaves reset on a destination clock edge. |
| no false completion after reset | a pre-reset request cannot produce an untagged post-reset success. |
| management reachable | required status register can be read after reset. |

## Fault Properties

| property | requirement |
|---|---|
| decode miss visible | reserved address access produces error and fault status. |
| first fault sticky | first fault is retained until authorized clear. |
| clear authority | unauthorized writes cannot clear fault state. |
| fault completion | command that fails produces the documented completion code. |
| no silent data leak | denied read does not return protected data. |

## Security and Lifecycle Properties

| target | assertions |
|---|---|
| debug lock | debug/test writes denied in locked state. |
| capability bits | unimplemented features read as absent and writes fail or are ignored by policy. |
| privilege | host-visible registers enforce allowed write masks. |
| mode transition | lifecycle state changes are monotonic or explicitly controlled. |

## Formal Use

Small reset/fault state machines are good bounded formal targets. Required proof notes:

- reset and clock assumptions;
- legal bus environment assumptions;
- maximum outstanding bound;
- proof depth or convergence status;
- unreachable states if any.

