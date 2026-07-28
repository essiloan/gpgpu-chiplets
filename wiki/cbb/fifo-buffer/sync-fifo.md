---
title: sync-fifo
type: cbb-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/fifo-buffer/sync-fifo.md"
  - "url:https://opentitan.org/book/hw/ip/prim/doc/prim_packer_fifo.html"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/fifo, concept/valid-ready]
confidence: medium
name: sync-fifo
content_hash: PLACEHOLDER_HASH
version: 0.1.0
---

# Sync FIFO (Synchronous First-In First-Out)

## Overview

`sync-fifo` is the common single-clock elastic storage CBB for decoupling producer and consumer latency while preserving in-order data. Both push and pop sides are synchronous to `clk`. It is not a CDC primitive; if writer and reader are in different clock domains, use the asynchronous FIFO CBB.

The design contract is intentionally protocol-centric: full/empty, valid/ready, read latency, overflow policy, and occupancy visibility must be specified before a FIFO is instantiated. Enterprise reuse depends less on the exact pointer implementation and more on preventing silent data loss, underflow reads, invalid timing assumptions, and inconsistent reset behavior.

## Source Anchors

| source | classification | relevance |
|---|---|---|
| OpenTitan primitive documentation | open silicon project | Documents a reusable primitive-library approach and FIFO-like valid/ready controls. |
| OpenTitan `prim_packer_fifo` documentation | open silicon project | Shows FIFO-style `wvalid/wready` and `rvalid/rready` controls with explicit depth reporting. |
| PULP `common_cells` | open hardware library | Contains stream/FIFO/register cells used as reusable SystemVerilog datapath components. |

## Interface

| name | direction | width | description |
|------|-----------|-------|-------------|
| clk | input | 1 | Clock |
| rst_ni | input | 1 | Active-low reset |
| clr_i | input | 1 | Optional synchronous clear; drains FIFO without resetting surrounding logic |
| wr_valid_i | input | 1 | Producer has valid write data |
| wr_ready_o | output | 1 | FIFO can accept write data |
| wr_data_i | input | WIDTH | Write data |
| rd_valid_o | output | 1 | FIFO has valid read data |
| rd_ready_i | input | 1 | Consumer accepts read data |
| rd_data_o | output | WIDTH | Read data |
| full | output | 1 | FIFO is full (writes ignored) |
| empty | output | 1 | FIFO is empty (rd_data invalid) |
| depth_o | output | log2(DEPTH)+1 | Current occupancy (optional) |

## Parameters

| name | default | description |
|------|---------|-------------|
| WIDTH | 8 | Data width |
| DEPTH | 16 | FIFO depth (power-of-2 recommended) |
| FallThrough | 0 | If 1, empty FIFO may present incoming data directly to reader. Must be documented because it changes timing. |
| RegOutput | 1 | If 1, output data is registered. |
| OverflowPolicy | block | `block`, `drop-new`, or `error`; `block` is default for lossless control/data paths. |

## Behavior

- Write occurs on `wr_valid_i && wr_ready_o`.
- Read occurs on `rd_valid_o && rd_ready_i`.
- Concurrent read and write are legal. If neither side is blocked, occupancy is unchanged.
- `wr_ready_o` must deassert before a write would exceed `DEPTH`.
- `rd_valid_o` must deassert when no valid item exists.
- `clr_i` must leave the FIFO empty and must not emit stale data after clear.
- Overflow/underflow must either be structurally impossible under valid/ready semantics or reported by explicit error pulses/counters.

## Timing

- All signals synchronous to `clk`
- Read data latency is controlled by `FallThrough` and `RegOutput`.
- `rd_data_o` must remain stable while `rd_valid_o && !rd_ready_i`.
- `wr_ready_o` and `rd_valid_o` must not create long combinational loops through adjacent valid/ready stages.
- For high fanout `full`, `empty`, or `depth_o`, register the status and document the resulting one-cycle response.

## Common Pitfalls

- Treating a synchronous FIFO as a CDC FIFO by synchronizing only `full`/`empty`.
- Changing `DEPTH` to a non-power-of-two without checking pointer wrap and comparator logic.
- Letting data change while `rd_valid_o` is asserted and `rd_ready_i` is low.
- Using a fall-through FIFO in a timing-critical loop without a pipeline cut.
- Exposing `depth_o` as exact software-observable state without defining read coherency.

## Verification Requirements

| check | method |
|---|---|
| no overflow when `OverflowPolicy=block` | assertion: no write when full unless simultaneous read frees entry |
| no underflow | assertion: no read when empty |
| data ordering preserved | scoreboard model |
| data stable under backpressure | SVA |
| reset/clear removes stale entries | directed reset and clear tests |
| all occupancy transitions covered | functional coverage |

Example protocol assertion:

```systemverilog
assert property (@(posedge clk) disable iff (!rst_ni)
  rd_valid_o && !rd_ready_i |=> rd_valid_o && $stable(rd_data_o));
```

## GPGPU Chiplet Guidance

Use synchronous FIFOs inside the command/CSR adapter, outstanding response scoreboards, HIPI packet staging, and performance-counter capture paths where both sides are in `CLK_SYS`. Do not use this CBB across the GPGPU core clock, HIPI link clock, or DRAM model clock unless those domains are proven identical and documented in MAS.

## Reuse Tag

Set `mas.modules[i].reuse = "sync-fifo"` to mark a module as a verbatim instantiation.
