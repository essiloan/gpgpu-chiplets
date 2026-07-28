---
title: Credit Counter and Outstanding Scoreboard Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md"
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/flow-control, concept/outstanding-transaction]
confidence: high
name: credit-counter-outstanding-scoreboard
version: 0.1.0
---

# Credit Counter and Outstanding Scoreboard Contract

## Overview

`credit-counter-outstanding-scoreboard` is a control CBB for limiting in-flight operations and matching responses to issued requests. It is used when an adapter must avoid overflowing downstream resources, preserve source-ID ownership, or expose safe quiescence for reset/clock gating.

This CBB is not a protocol by itself. It is a local implementation helper for AXI, HIPI, queue, or memory-controller adapters.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Clock. |
| rst_ni | input | 1 | Reset. |
| alloc_valid_i | input | 1 | New request accepted. |
| alloc_id_i | input | ID_WIDTH | Request/source ID allocated. |
| free_valid_i | input | 1 | Response/completion observed. |
| free_id_i | input | ID_WIDTH | ID released by response. |
| can_alloc_o | output | 1 | At least one credit/slot available. |
| outstanding_o | output | COUNT_WIDTH | Current in-flight count. |
| idle_o | output | 1 | No outstanding operations. |
| err_o | output | 1 | Overflow, underflow, duplicate allocation, or invalid free. |

## Parameters

| name | default | description |
|---|---:|---|
| MaxOutstanding | 8 | Maximum in-flight requests. |
| ID_WIDTH | 4 | ID width if per-ID tracking is enabled. |
| TrackId | 1 | Enables bitmap/table tracking by ID. |
| SaturatingError | 1 | Sticky error holds until clear instead of wrapping. |

## Behavioral Contract

- `can_alloc_o` deasserts before accepting a request that would exceed `MaxOutstanding`.
- `outstanding_o` increments on accepted allocation and decrements on legal free.
- Underflow and overflow must be impossible by construction or reported by `err_o`.
- If `TrackId=1`, duplicate allocation of an active ID and free of an inactive ID are errors.
- `idle_o` must be reliable enough for reset, clock gating, and drain decisions.
- Reset clears all active entries and records no outstanding operations.

## Use Cases

- GPGPU TL-like-to-AXI adapter source-ID scoreboard.
- AXI outstanding read/write throttling.
- HIPI credit or packet buffer accounting.
- Command queue drain before reset.
- Debug halt quiescence check.

## Verification Requirements

| check | method |
|---|---|
| no count wraparound | assertion |
| no allocation when full | assertion |
| no free when empty | assertion |
| ID uniqueness when tracking | assertion/formal |
| idle implies zero active entries | assertion |
| random request/response ordering | scoreboard test |

Example count assertion:

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  outstanding_o <= MaxOutstanding);
```

## Common Pitfalls

- Using only a count when protocol responses can return out of order by ID.
- Treating `idle_o` as combinational while free/alloc occur in the same cycle.
- Forgetting separate read and write outstanding limits for AXI.
- Resetting the scoreboard while downstream can still return responses.

## GPGPU Chiplet Guidance

This CBB is central for the frozen GPGPU wrapper because the wrapper may need to map local source tags onto AXI IDs and drain outstanding requests before reset or debug halt. Do not add a complex scheduler; keep the scoreboard local and bounded.

## Reuse Tag

Set `mas.modules[i].reuse = "credit-counter-outstanding-scoreboard"`.
