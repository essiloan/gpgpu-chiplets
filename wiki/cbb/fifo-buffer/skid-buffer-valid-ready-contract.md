---
title: Skid Buffer Valid-Ready Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
  - "local:wiki/cbb/fifo-buffer/sync-fifo.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/valid-ready, concept/backpressure]
confidence: high
name: skid-buffer
version: 0.1.0
---

# Skid Buffer Valid-Ready Contract

## Overview

`skid-buffer` is a small valid-ready elastic buffer that breaks a ready timing path while preserving a one-entry skid slot for data already accepted by the upstream side. It is usually depth 1 or 2, not a general queue.

The key contract is stability under backpressure: once output valid is asserted and downstream ready is low, output data must remain stable until the transfer completes.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Clock. |
| rst_ni | input | 1 | Reset. |
| in_valid_i | input | 1 | Upstream data valid. |
| in_ready_o | output | 1 | Buffer can accept upstream data. |
| in_data_i | input | WIDTH | Upstream payload. |
| out_valid_o | output | 1 | Downstream data valid. |
| out_ready_i | input | 1 | Downstream can accept data. |
| out_data_o | output | WIDTH | Downstream payload. |

## Parameters

| name | default | description |
|---|---:|---|
| WIDTH | 64 | Payload width. |
| Bypass | 1 | If 1, pass through when downstream is ready and buffer is empty. |
| RegReady | 1 | If 1, break the ready path. |
| Depth | 2 | Typically 1 or 2. Use sync FIFO for deeper buffering. |

## Behavioral Contract

- Transfer into the buffer occurs on `in_valid_i && in_ready_o`.
- Transfer out occurs on `out_valid_o && out_ready_i`.
- No accepted item may be dropped or duplicated.
- If `out_valid_o && !out_ready_i`, then `out_valid_o` and `out_data_o` remain stable.
- If `RegReady=1`, upstream ready does not depend combinationally on downstream ready in the same cycle.
- Reset leaves the buffer empty.

## When to Use

- Break long `ready` feedback paths between pipeline stages.
- Protect a producer from a one-cycle late downstream stall.
- Add small elasticity at wrapper boundaries.
- Improve timing in command/CSR or AXI-Lite adapter paths.

## When Not to Use

- Burst buffering that needs depth > 2.
- Clock-domain crossing.
- Storage where software-visible occupancy matters.
- AXI multi-channel ordering if the channels are not handled independently.

## Verification Requirements

| check | method |
|---|---|
| data stable under backpressure | SVA |
| no loss/no duplication | scoreboard |
| ready path cut when configured | structural or timing review |
| reset empties buffer | directed test |
| full bypass and stalled cases covered | functional coverage |

Example stability assertion:

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  out_valid_o && !out_ready_i |=> out_valid_o && $stable(out_data_o));
```

## GPGPU Chiplet Guidance

Use skid buffers at wrapper boundaries where generated adapters otherwise create long ready/valid loops. For high-throughput memory data, measure whether a sync FIFO or full pipeline register is more appropriate.

## Reuse Tag

Set `mas.modules[i].reuse = "skid-buffer"`.
