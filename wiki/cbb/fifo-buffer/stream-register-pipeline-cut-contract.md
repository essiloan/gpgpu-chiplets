---
title: Stream Register Pipeline Cut Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md"
  - "local:wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/common_cells"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/valid-ready, concept/pipeline]
confidence: high
name: stream-register-pipeline-cut
version: 0.1.0
---

# Stream Register Pipeline Cut Contract

## Overview

`stream-register-pipeline-cut` is a one-stage valid-ready pipeline register used to improve timing, isolate generated modules, or create a clear stage boundary. Unlike an arbitrary data flop, it must preserve handshake semantics and backpressure stability.

The CBB may be configured as a full register slice, a lightweight pass-through stage, or a fall-through stage. The selected mode must be explicit because it changes timing and bubble behavior.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Clock. |
| rst_ni | input | 1 | Reset. |
| valid_i | input | 1 | Input valid. |
| ready_o | output | 1 | Input ready. |
| data_i | input | WIDTH | Input payload. |
| valid_o | output | 1 | Output valid. |
| ready_i | input | 1 | Output ready. |
| data_o | output | WIDTH | Output payload. |

## Parameters

| name | default | description |
|---|---:|---|
| WIDTH | 64 | Payload width. |
| Mode | full | `full`, `fallthrough`, or `bypass`. |
| ResetData | 0 | Whether data flops reset; valid must always reset. |

## Behavioral Contract

- Valid bit resets to zero.
- Data is sampled only on a legal input handshake or legal internal refill.
- `data_o` is stable while `valid_o && !ready_i`.
- No combinational loop may exist from downstream `ready_i` through upstream logic and back to `valid_o`.
- Throughput in steady state is one item per cycle for `full` mode if downstream is ready.
- Mode-dependent latency must be captured in MAS and verification expectations.

## Pipeline Placement Guidance

| placement | reason |
|---|---|
| After command descriptor decode | isolate CSR/control logic from queue logic. |
| Before AXI-Lite register block | break ready path and improve timing. |
| Between HIPI packet decode and AXI request issue | isolate protocol unpacking from fabric arbitration. |
| Before high-fanout status consumers | limit fanout and stabilize data. |

## Verification Requirements

| check | method |
|---|---|
| stable output under stall | SVA |
| no loss/no duplication | scoreboard |
| latency matches selected mode | directed test |
| valid resets cleanly | reset test |
| no combinational valid-ready loop | lint/timing review |

Example no-loss model requirement: the sequence accepted at input must equal the sequence accepted at output, in order, after accounting for configured latency.

## Common Pitfalls

- Registering `data` but not `valid`.
- Registering `valid` but leaving `data` combinational under stall.
- Adding a cut on only one AXI channel and assuming global transaction ordering has not changed.
- Using a bypass mode in a timing path that needed a full cut.

## GPGPU Chiplet Guidance

Use this CBB for generated wrapper cuts where timing is uncertain. Prefer it over manually adding flops in MAS-generated RTL because the handshake proof obligations are explicit.

## Reuse Tag

Set `mas.modules[i].reuse = "stream-register-pipeline-cut"`.
