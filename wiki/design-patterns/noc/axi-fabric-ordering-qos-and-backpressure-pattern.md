---
title: AXI Fabric Ordering QoS and Backpressure Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets axi fabric
source_links:
  - "local:wiki/design-patterns/noc/internal-fabric-qos-deadlock-architecture.md"
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "local:wiki/glossary/protocols/axi-valid-ready-memory-map-terms.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://github.com/pulp-platform/axi"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/axi"
  - "concept/qos"
  - "concept/backpressure"
confidence: high
---

# AXI Fabric Ordering QoS and Backpressure Pattern

## Purpose

This pattern adds design-review detail to the existing internal-fabric architecture. It keeps the fabric small while making ordering, QoS, backpressure and timeout behavior auditable.

## Fabric Invariants

| invariant | rule |
|---|---|
| decode completeness | every accepted request maps to a target or deterministic error response. |
| per-ID ordering | responses for a given requester/ID follow the local AXI contract. |
| bounded outstanding | each requester and target has explicit limits. |
| management priority | management and fault status can progress under bulk saturation. |
| no hidden drops | denied or unsupported transactions produce observable fault/response. |
| reset safety | reset-during-outstanding has drain/cancel/poison behavior. |

## Backpressure Budget

```yaml
backpressure_budget:
  requester:
    max_aw_wait_cycles:
    max_w_wait_cycles:
    max_ar_wait_cycles:
  target:
    max_b_wait_cycles:
    max_r_wait_cycles:
  shared_fabric:
    timeout_cycles:
    management_escape_priority: true
    counters:
      - aw_backpressure_cycles
      - w_backpressure_cycles
      - ar_backpressure_cycles
      - r_backpressure_cycles
      - timeout_count
```

## QoS Classes

| class | traffic | arbitration rule |
|---|---|---|
| P0 | reset, lifecycle, fatal alert, management status | bounded latency and starvation-free under all modeled load |
| P1 | command, completion, fault queue | priority over bulk data |
| P2 | host model load/readback | fair with bulk but bounded by aperture policy |
| P3 | GPGPU bulk DRAM | high throughput, lower priority under control/fault pressure |

## Review Questions

- Which IDs can reorder, and which cannot?
- What happens when the GPGPU requester exhausts outstanding credits?
- Can a write-data channel stall block all management reads?
- Does a decode miss return an error without consuming unrelated buffers?
- Are timeout counters per requester, per target, or global?
- Does a register slice preserve valid-ready semantics under reset?

## Verification Hooks

| check | method |
|---|---|
| decode miss completes | directed DECERR/SLVERR test |
| management under saturation | constrained backpressure test |
| per-ID response order | scoreboard |
| outstanding limit full | credit-counter assertion |
| timeout escalation | fault injection |
| reset during outstanding | reset/drain regression |
