---
title: SRAM Wrapper 1P 2P Byte-Enable Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/memory/sram-wrapper-1p-2p-byte-enable-contract.md"
  - "local:wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md"
  - "url:https://opentitan.org/book/hw/ip/sram_ctrl/index.html"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/physical-design"
  - "concept/memory"
  - "concept/sram"
confidence: high
name: sram-wrapper-1p-2p-byte-enable
version: 0.1.0
---

# SRAM Wrapper 1P 2P Byte-Enable Contract

## Overview

`sram-wrapper` is the CBB boundary for single-port and two-port local memories. The wrapper hides technology mapping, byte-enable semantics, read latency, reset/read-under-write behavior, and optional ECC/parity from the module using the memory.

Directly inferring memories in many modules creates inconsistent behavior across simulation, synthesis, and physical implementation. A wrapper contract makes memory behavior explicit and replaceable.

## Interface Families

Single-port:

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Memory clock. |
| rst_ni | input | 1 | Wrapper reset, not necessarily memory array reset. |
| req_i | input | 1 | Access request. |
| we_i | input | 1 | Write enable. |
| be_i | input | DATA_WIDTH/8 | Byte enables. |
| addr_i | input | ADDR_WIDTH | Word address. |
| wdata_i | input | DATA_WIDTH | Write data. |
| rvalid_o | output | 1 | Read data valid. |
| rdata_o | output | DATA_WIDTH | Read data. |
| err_o | output | 1 | Optional access/ECC error. |

Two-port variants must state whether the ports are true dual-port, one-read/one-write, or time-multiplexed.

## Parameters

| name | default | description |
|---|---:|---|
| DATA_WIDTH | 64 | Data width. |
| DEPTH | 1024 | Number of words. |
| ByteEnable | 1 | Byte write support. |
| ReadLatency | 1 | Cycles from accepted read request to valid read data. |
| ReadUnderWrite | undefined | `old`, `new`, `no-change`, `undefined`, or `error`. |
| MemImpl | inferred | `inferred`, `macro`, `flop`, or `vip`. |
| Integrity | none | `none`, `parity`, `ecc`. |

## Behavioral Contract

- Address is word-addressed unless explicitly documented otherwise.
- `req_i` acceptance and read-data latency are deterministic.
- Byte-enable writes update only selected byte lanes.
- Read-under-write same-address behavior is explicitly stated.
- If the physical memory cannot reset contents, software/RTL must not assume zeroed array contents after reset.
- Wrapper reset resets control flops and valid/error state; it may not clear the memory array.
- Invalid address, illegal byte enable, or integrity error policy must be visible.

## Implementation Guidance

- Use one wrapper per memory style instead of scattering inferred arrays.
- Separate memory control flops from array contents in reset reasoning.
- Keep optional ECC/parity outside or inside the wrapper consistently across all instances.
- Record SRAM macro replacement points even when Phase A uses inferred memory.
- For ASAP7 no-tapeout, record whether a memory is synthesized flops/registers or modeled as a macro black box.

## Verification Requirements

| check | method |
|---|---|
| byte-enable correctness | directed lane tests |
| read latency exact | assertion |
| read-under-write policy | directed same-address tests |
| reset does not imply array zero unless implemented | X/reset tests |
| illegal access policy | negative tests |
| macro/inferred model equivalence | wrapper-level regression |

Example latency assertion:

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  req_i && !we_i |-> ##ReadLatency rvalid_o);
```

## GPGPU Chiplet Guidance

Use SRAM wrappers for wrapper-local queues, scoreboards, descriptor buffers, and RAS logs. Do not wrap or modify frozen GPGPU internal memories unless the integration plan explicitly declares a non-invasive top-level memory replacement, which is outside Phase A.

## Reuse Tag

Set `mas.modules[i].reuse = "sram-wrapper-1p-2p-byte-enable"`.
