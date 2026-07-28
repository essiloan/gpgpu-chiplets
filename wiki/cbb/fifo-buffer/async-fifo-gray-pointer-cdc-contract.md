---
title: Async FIFO Gray Pointer CDC Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md"
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "url:https://www.sunburst-design.com/papers/CummingsSNUG2002SJ_FIFO1.pdf"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/fifo"
  - "concept/cdc"
  - "concept/gray-code"
confidence: high
name: async-fifo-gray-pointer
version: 0.1.0
---

# Async FIFO Gray Pointer CDC Contract

## Overview

`async-fifo-gray-pointer` is the default CBB for transferring ordered data between unrelated write and read clocks. It uses local binary pointers for memory addressing, Gray-coded pointers for CDC, and synchronized opposite-domain pointers for full/empty calculation.

This CBB is the correct choice when data must cross clock domains at a sustained or bursty rate. It is heavier than a request/ack handshake but avoids the event-rate limitation of pulse/toggle synchronizers.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_w_i | input | 1 | Write clock. |
| rst_w_ni | input | 1 | Write-domain reset. |
| w_valid_i | input | 1 | Write data valid. |
| w_ready_o | output | 1 | FIFO can accept write. |
| w_data_i | input | WIDTH | Write data. |
| clk_r_i | input | 1 | Read clock. |
| rst_r_ni | input | 1 | Read-domain reset. |
| r_valid_o | output | 1 | FIFO has readable data. |
| r_ready_i | input | 1 | Reader accepts data. |
| r_data_o | output | WIDTH | Read data. |
| w_depth_o | output | AW+1 | Optional write-domain occupancy estimate. |
| r_depth_o | output | AW+1 | Optional read-domain occupancy estimate. |

## Parameters

| name | default | description |
|---|---:|---|
| WIDTH | 64 | Payload width. |
| DEPTH | 4 | FIFO entries. Power-of-two depth is strongly preferred. |
| SyncStages | 2 | Stages for Gray-pointer synchronizers. |
| FallThrough | 0 | Read-data fall-through policy. Must be documented. |
| MemImpl | flops | `flops`, `sram`, or technology wrapper. |

## Behavioral Contract

- Write occurs only on `w_valid_i && w_ready_o`.
- Read occurs only on `r_valid_o && r_ready_i`.
- Data order is preserved exactly.
- Full and empty must be computed in their local domains using synchronized Gray pointers.
- Pointer CDC must transfer Gray-coded pointers, not binary pointers.
- Reset must initialize both pointer domains and must not produce a false valid entry.
- Simultaneous write/read in different clocks is legal and must not corrupt memory.

## Implementation Rules

- Use an extra pointer bit to distinguish full from empty.
- Use Gray conversion before pointer synchronization so only one pointer bit changes per increment.
- Apply 2FF synchronizers per Gray bit and constrain them as CDC pointer synchronizers.
- Memory write port is controlled only by write domain; read port is controlled only by read domain.
- If `MemImpl=sram`, the SRAM wrapper must support one write port and one read port or the architecture must add arbitration.
- Do not expose exact cross-domain occupancy as architectural state unless the estimate latency is specified.

## Verification Requirements

| check | method |
|---|---|
| no overflow | write-domain assertion |
| no underflow | read-domain assertion |
| ordering preserved across random clocks | two-clock scoreboard |
| Gray pointer changes one bit per increment | assertion/formal |
| full/empty clear after reset | reset directed tests |
| clock ratio sweep | randomized simulation |
| structural CDC recognition | CDC report |

Example Gray property:

```systemverilog
assert property (@(posedge clk_w_i) disable iff (!rst_w_ni)
  $countones(wgray_q ^ $past(wgray_q)) <= 1);
```

## GPGPU Chiplet Guidance

Use this CBB only if `clk_sys`, HIPI link clock, GPGPU wrapper clock, or DRAM wrapper clock are truly asynchronous or independently gated. If Phase A uses one synchronous `CLK_SYS`, prefer `sync-fifo` and record the single-clock assumption in MAS.

## Common Pitfalls

- Synchronizing binary pointers.
- Computing full/empty from unsynchronized remote pointers.
- Using the same reset for both domains without proving clock availability.
- Treating almost-full/almost-empty as exact cross-domain counters.
- Combining fall-through read timing with a long valid-ready path.

## Reuse Tag

Set `mas.modules[i].reuse = "async-fifo-gray-pointer"`.
