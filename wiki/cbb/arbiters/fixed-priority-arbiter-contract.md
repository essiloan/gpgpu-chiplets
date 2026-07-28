---
title: Fixed-Priority Arbiter Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/arbiters/fixed-priority-arbiter-contract.md"
  - "local:wiki/cbb/arbiters/round-robin-arbiter-contract.md"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/arbiter, concept/priority]
confidence: high
name: fixed-priority-arbiter
version: 0.1.0
---

# Fixed-Priority Arbiter Contract

## Overview

`fixed-priority-arbiter` grants the highest-priority active request according to a static ordering. It is appropriate for emergency, debug, reset, interrupt, or security-sensitive paths where priority must be deterministic and starvation of lower-priority requesters is acceptable or bounded externally.

Do not use fixed priority as a default convenience arbiter. It can starve lower-priority requesters indefinitely.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| req_i | input | N | Request vector. |
| gnt_o | output | N | One-hot grant vector. |
| grant_valid_o | output | 1 | Any grant active. |
| grant_idx_o | output | log2(N) | Encoded winning index. |
| mask_i | input | N | Optional requester mask. |

Optional registered version:

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Clock. |
| rst_ni | input | 1 | Reset. |
| consume_i | input | 1 | Grant accepted, if registered or locked. |

## Parameters

| name | default | description |
|---|---:|---|
| N | 4 | Requester count. |
| HighIndexPriority | 0 | Priority direction. If 0, lower index wins. |
| RegisteredGrant | 0 | Adds a registered grant stage. |
| LockGrant | 0 | Holds grant for multi-cycle operation. |

## Behavioral Contract

- Grant is one-hot or zero.
- Grant may be asserted only for an active and unmasked request.
- If multiple requests are active, the configured highest-priority request wins.
- The priority order must be documented in the module instance and visible in MAS.
- Lower-priority starvation is allowed only if the design note states why it is acceptable or how it is bounded.

## Acceptable Uses

- Security fault path preempting debug or performance traffic.
- Reset cause selection where power-on reset dominates software reset.
- Interrupt priority encoder with documented priority order.
- CSR mux where low-priority starvation cannot persist because accesses are serialized by a higher-level protocol.

## Verification Requirements

| check | method |
|---|---|
| grant highest active priority | exhaustive directed test for N small; constrained random for N large |
| one-hot grant | assertion |
| no grant without request | assertion |
| priority direction parameter covered | parameterized tests |
| starvation risk documented | review checklist |

Example priority assertion for low-index priority:

```systemverilog
assert property (@(*) req_i[0] |-> gnt_o[0]);
```

The exact assertion set should be generated per `N`; the example is only illustrative.

## GPGPU Chiplet Guidance

Use fixed priority for management/security/reset/fault muxing, not for ordinary memory request arbitration. If a fixed-priority arbiter sits in a path that can affect GPGPU progress, add counters and a starvation/fairness note.

## Reuse Tag

Set `mas.modules[i].reuse = "fixed-priority-arbiter"`.
