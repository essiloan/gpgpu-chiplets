---
title: Stream Mux Demux Router Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/interconnect/stream-mux-demux-router-contract.md"
  - "local:wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
  - "local:wiki/cbb/arbiters/round-robin-arbiter-contract.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/valid-ready, concept/interconnect]
confidence: high
name: stream-mux-demux-router
version: 0.1.0
---

# Stream Mux Demux Router Contract

## Overview

`stream-mux-demux-router` is a valid-ready interconnect CBB for selecting one of multiple input streams, routing one stream to multiple outputs, or combining mux/demux into a small local router. It is for simple local stream fabrics, not a replacement for AXI interconnect or a full NoC.

The main risk is combinational backpressure loops. Every instance must state whether arbitration, route selection, and ready propagation are combinational or registered.

## Interface Families

Mux:

| name | direction | width | description |
|---|---|---:|---|
| in_valid_i | input | N | Input valid vector. |
| in_ready_o | output | N | Per-input ready. |
| in_data_i | input | N*WIDTH | Input payloads. |
| out_valid_o | output | 1 | Output valid. |
| out_ready_i | input | 1 | Output ready. |
| out_data_o | output | WIDTH | Selected payload. |
| sel_o | output | log2(N) | Selected input index. |

Demux:

| name | direction | width | description |
|---|---|---:|---|
| in_valid_i | input | 1 | Input valid. |
| in_ready_o | output | 1 | Input ready. |
| in_data_i | input | WIDTH | Input payload. |
| route_i | input | log2(N) | Selected output. |
| out_valid_o | output | N | Per-output valid. |
| out_ready_i | input | N | Per-output ready. |
| out_data_o | output | N*WIDTH | Per-output payload. |

## Behavioral Contract

- No accepted input item may be dropped or duplicated.
- Output data remains stable under output backpressure.
- Mux grants obey the selected arbiter contract.
- Demux route must remain stable for an item while it is waiting under backpressure.
- Registered cuts must be inserted if ready propagation would form a combinational loop.
- Route decode errors must be impossible by construction or surfaced as an error path.

## Selection and Routing

| mode | use case | required note |
|---|---|---|
| fixed mux | static selection controlled by configuration | selection must not change during an active stalled item. |
| priority mux | emergency/fault path | starvation risk must be accepted. |
| round-robin mux | fair service among same-class inputs | fairness assumptions must be documented. |
| address demux | CSR/register routing | invalid address policy must be defined. |
| class demux | command/data/debug traffic split | route fields must be validated. |

## Verification Requirements

| check | method |
|---|---|
| no loss/no duplication | scoreboard |
| one-hot output valid for demux | assertion |
| route stable under stall | assertion |
| mux grant legal and fair/priority-correct | arbiter assertion |
| no combinational ready loop | lint/timing review |
| invalid route behavior covered | directed test |

Example route stability assertion:

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  in_valid_i && !in_ready_o |=> $stable(route_i));
```

## GPGPU Chiplet Guidance

Use this CBB for small wrapper-local routing of CSR/debug/performance streams and command descriptors. Do not use it to model AXI ordering, ID handling, burst splitting, or HIPI packet reliability unless a higher-level protocol note defines those semantics.

## Reuse Tag

Set `mas.modules[i].reuse = "stream-mux-demux-router"`.
