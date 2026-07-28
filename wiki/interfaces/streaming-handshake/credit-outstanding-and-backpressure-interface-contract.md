---
title: Credit Outstanding and Backpressure Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets flow control
source_links:
  - "local:wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md"
  - "local:wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
  - "local:wiki/interfaces/streaming-handshake/valid-ready-streaming-interface-contract.md"
  - "url:https://developer.arm.com/documentation/ihi0022/hc"
  - "url:https://github.com/pulp-platform/axi"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/rtl, area/digital-ic-design, concept/backpressure, concept/outstanding-credit]
confidence: high
---

# Credit Outstanding and Backpressure Interface Contract

## Decision

Every interface that can hold more than one transaction outstanding shall declare a credit or scoreboard model. Phase A keeps the model small and deterministic: bounded outstanding, visible timeout counters and explicit behavior under reset.

## Flow-Control Objects

| object | purpose | examples |
|---|---|---|
| outstanding credit | prevents over-issuing to a target or adapter | AXI read/write ID slots, TL-like source slots |
| response scoreboard | correlates request IDs to responses and errors | GPGPU source ID -> AXI ID/context |
| stall counter | detects and diagnoses backpressure | AW/W/AR/R/B wait cycles |
| timeout policy | converts indefinite stall into visible fault | fabric timeout, command timeout |
| management escape | lets status/fault reads progress under load | P0 management QoS |

## Required Declarations

```yaml
flow_control:
  requester:
    name:
    max_read_outstanding:
    max_write_outstanding:
    id_width:
    issue_policy: in_order | per_id_ordered | unordered_with_scoreboard
  target:
    name:
    max_accept_outstanding:
    response_policy:
  timeout:
    enabled: true
    cycles:
    fault_code:
  counters:
    - issued
    - completed
    - credit_full_cycles
    - timeout_count
```

## Interface Rules

- A request is accepted only when the interface owns a free credit or a documented unbounded target exists. Phase A should not use unbounded assumptions.
- Credit release occurs only on the architecturally correct completion: `B` for AXI writes, final `R` beat for AXI reads, D-channel response for TL-like traffic, or completion entry for command ABI.
- Backpressure must be counted at the boundary where it is observed, not only globally.
- Timeout escalation must include requester ID, target/decode region, channel, operation and sequence tag where available.
- Reset during outstanding transactions must resolve credits by drain, cancel or poison. Silent credit leakage is a design bug.

## Anti-Patterns

| anti-pattern | risk |
|---|---|
| single global busy bit for unrelated channels | false deadlock and poor debug visibility |
| issuing without a response scoreboard | lost or mismatched responses |
| timeout without fault attribution | hard-to-debug hang |
| management traffic sharing all bulk credits | status path can starve during failure |
| reset clearing local state while target still responds | stale response can corrupt next command |

## Verification Hooks

1. Fill every credit slot, then confirm no extra request is accepted.
2. Return responses out of order where allowed, and verify scoreboard correlation.
3. Hold target backpressure until timeout and check fault record.
4. Exercise reset with live credits and confirm final credit count is zero or poisoned.
5. Saturate bulk GPGPU traffic while management status read completes within budget.

