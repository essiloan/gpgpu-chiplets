---
title: Valid Ready Credit Flow-Control Review Contract
type: protocol-note
status: reviewed
scope: Babel/cadence_harness local wrapper flow control
source_links:
  - "local:wiki/interfaces/streaming-handshake/valid-ready-streaming-interface-contract.md"
  - "local:wiki/interfaces/streaming-handshake/credit-outstanding-and-backpressure-interface-contract.md"
  - "local:wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md"
  - "url:https://opentitan.org/book/hw/ip/tlul/"
  - "url:https://github.com/pulp-platform/axi"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/rtl"
  - "area/verification"
  - "concept/flow-control"
  - "concept/backpressure"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Valid Ready Credit Flow-Control Review Contract

## Decision

Valid/ready and credit counters are allowed local flow-control mechanisms, but each use must name its payload, ordering rule, reset behavior and backpressure limit. They are not substitutes for AXI, HIPI or DRAM protocol semantics.

## Flow-Control Families

| family | local use | main risk |
|---|---|---|
| valid/ready stream | command/event/debug streams, packet staging, local FIFOs. | Combinational loops, unstable payload under backpressure. |
| AXI valid/ready | AXI channel handshakes. | Treating independent channels as if they handshake atomically. |
| credit counter | outstanding transaction limits, HIPI packet buffers, source-ID scoreboard. | Credit leak, deadlock under reset, off-by-one full/empty. |
| HIPI PAIF ready | Protocol adapter backpressure in HIPI reference. | PAIF ready polarity may differ from common ready/valid intuition; check local HIPI note before coding. |

## Required Contract Per Stream

```yaml
flow_control_contract:
  name:
  payload_fields:
  producer:
  consumer:
  clock:
  reset:
  handshake: valid_ready | credit | req_ack
  max_backpressure_cycles:
  ordering: fifo | per_id | unordered
  drop_policy: no_drop | explicit_drop_with_counter
  reset_policy: drain | cancel | poison
```

## Review Rules

- Payload must remain stable while `valid=1` and `ready=0`.
- A receiver may deassert ready without losing payload.
- A sender may hold valid until accepted and must not require ready to assert valid.
- A bounded FIFO must expose full/empty or credit state to prevent overflow/underflow.
- Cross-clock streams require asynchronous FIFO or explicit CDC handshake, not a direct valid/ready wire.
- Reset release must not create phantom valid beats or leaked credits.

## Deadlock Review Questions

| question | expected evidence |
|---|---|
| Can control traffic progress while bulk data is backpressured? | Management escape path or priority rule. |
| Can a full response FIFO block a request path needed to drain it? | Dependency graph review. |
| Can reset leave one side believing a credit exists? | Reset/credit assertion. |
| Are request and response buffers independently sized? | Buffer depth table in MAS. |
| Does an error path consume the same saturated resource it reports? | Fault-path stress regression. |

## Verification Hooks

- Stable payload assertions.
- No transfer when `valid && !ready`.
- Exactly one transfer per `valid && ready`.
- Credit never underflows or overflows.
- Backpressure timeout counter reaches expected value under forced stalls.

