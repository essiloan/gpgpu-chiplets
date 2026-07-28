---
title: Round-Robin Arbiter Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/arbiters/round-robin-arbiter-contract.md"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/arbiter, concept/qos]
confidence: high
name: round-robin-arbiter
version: 0.1.0
---

# Round-Robin Arbiter Contract

## Overview

`round-robin-arbiter` grants one of N requesters while rotating priority after a successful grant. It is the default CBB when starvation is not acceptable and all requesters are intended to have comparable service rights.

Round-robin is a fairness mechanism, not a complete QoS policy. Weighted service, latency guarantees, emergency priority, and deadlock avoidance require additional architecture-level rules.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Clock. |
| rst_ni | input | 1 | Reset. |
| req_i | input | N | Request vector. |
| gnt_o | output | N | One-hot grant vector. |
| grant_valid_o | output | 1 | At least one requester granted. |
| grant_idx_o | output | log2(N) | Encoded granted requester. |
| consume_i | input | 1 | Grant was consumed; rotate pointer if asserted. |
| mask_i | input | N | Optional availability mask. |

## Parameters

| name | default | description |
|---|---:|---|
| N | 4 | Number of requesters. |
| LockGrant | 0 | If 1, hold grant until requester completes multi-cycle transaction. |
| FairReset | 0 | If 1, reset pointer can be configured for deterministic or randomized fairness tests. |

## Behavioral Contract

- `gnt_o` must be one-hot or zero.
- A grant may be issued only for `req_i & mask_i`.
- The rotation pointer advances only after an accepted/consumed grant.
- A continuously requesting unmasked input must eventually be granted if other requesters eventually consume grants.
- If `LockGrant=1`, grant remains stable until the current transaction completes.
- Reset initializes the pointer deterministically unless explicitly configured otherwise.

## Fairness Boundary

Round-robin fairness is conditional:

- downstream must eventually accept grants;
- a locked requester must eventually complete;
- masks must not permanently disable a requester;
- the shared resource must not reorder or drop grants in a way that defeats the arbiter's service model.

Record these conditions in MAS if software-visible fairness or performance counters depend on them.

## Verification Requirements

| check | method |
|---|---|
| one-hot grant | assertion |
| grant only to active request | assertion |
| pointer rotates on consume | directed test |
| no starvation under fair assumptions | formal liveness or bounded fairness test |
| lock mode preserves selected requester | assertion |
| reset pointer deterministic | directed reset test |

Example one-hot assertion:

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  $onehot0(gnt_o));
```

## GPGPU Chiplet Guidance

Use round-robin arbitration for same-class requesters such as debug/CSR clients, wrapper-internal queue banks, or equally prioritized memory-side sources. For fault, reset, or security paths, use fixed priority with an explicit starvation statement.

## Reuse Tag

Set `mas.modules[i].reuse = "round-robin-arbiter"`.
