---
title: Request Acknowledge Handshake CDC Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/sync/req-ack-handshake-cdc-contract.md"
  - "local:wiki/cbb/sync/2ff-sync.md"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/cdc, concept/handshake]
confidence: high
name: req-ack-handshake-cdc
version: 0.1.0
---

# Request Acknowledge Handshake CDC Contract

## Overview

`req-ack-handshake-cdc` transfers one control transaction or a small stable data bundle across unrelated clock domains using a four-phase request/acknowledge protocol. It is slower than an asynchronous FIFO but easier to reason about for rare register-like transactions.

This CBB is appropriate when every event must be observed exactly once and the source can wait for acknowledgement before issuing the next request.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_src_i | input | 1 | Source clock. |
| rst_src_ni | input | 1 | Source reset. |
| req_src_i | input | 1 | Source request valid. |
| data_src_i | input | WIDTH | Data held stable while request is active. |
| ready_src_o | output | 1 | Source may issue a new request. |
| ack_src_o | output | 1 | Optional source-domain completion pulse. |
| clk_dst_i | input | 1 | Destination clock. |
| rst_dst_ni | input | 1 | Destination reset. |
| req_dst_o | output | 1 | Destination-domain request pulse or level. |
| data_dst_o | output | WIDTH | Destination-domain stable data. |
| ack_dst_i | input | 1 | Destination accepts/completes request. |

## Protocol Contract

- Source asserts request only when `ready_src_o` is high.
- Source holds `data_src_i` stable until the synchronized acknowledgement returns.
- Destination observes one request, captures stable data, and asserts acknowledgement after accepting it.
- Source must not issue a second request until acknowledgement has returned and the handshake returns to idle.
- Reset must force both sides to idle; a reset during an active handshake must either drop the transaction with a visible reset cause or reinitialize both sides consistently.

## Data-Bundle Constraint

This CBB can carry a data bundle only because the bundle is held stable for the entire handshake. Do not synchronize each data bit independently. The synchronized request is the event; the data is sampled after stability has been guaranteed by protocol.

## Latency and Throughput

Latency is multiple cycles in both domains because request and acknowledgement each pass through synchronizer chains. This CBB is not for high-throughput streaming. If a producer can generate a burst, use async FIFO.

## Verification Requirements

| check | method |
|---|---|
| no request while busy | source assertion |
| data stable during outstanding request | SVA |
| exactly one destination accept per source request | scoreboard |
| reset returns both sides to idle | reset test |
| no deadlock for legal destination ack | formal liveness or bounded simulation |
| synchronizer chains recognized | CDC analysis |

Example source assertion:

```systemverilog
assert property (@(posedge clk_src_i) disable iff (!rst_src_ni)
  req_pending_q |-> $stable(data_src_i));
```

## GPGPU Chiplet Guidance

Use this CBB for slow control crossings such as debug halt request, reset cause transfer, or clock-domain management commands. Do not use it for AXI payloads, HIPI traffic, command queues, or memory response streams.

## Reuse Tag

Set `mas.modules[i].reuse = "req-ack-handshake-cdc"`.
