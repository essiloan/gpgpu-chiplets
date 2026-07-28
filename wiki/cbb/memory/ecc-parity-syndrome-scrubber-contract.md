---
title: ECC Parity Syndrome Scrubber Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/memory/ecc-parity-syndrome-scrubber-contract.md"
  - "local:wiki/cbb/memory/sram-wrapper-1p-2p-byte-enable-contract.md"
  - "local:wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  - "url:https://opentitan.org/book/hw/ip/sram_ctrl/index.html"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/ecc, concept/ras]
confidence: high
name: ecc-parity-syndrome-scrubber
version: 0.1.0
---

# ECC Parity Syndrome Scrubber Contract

## Overview

`ecc-parity-syndrome-scrubber` is the CBB contract for memory or queue integrity protection. It covers parity, SECDED-style ECC, syndrome capture, error counters, correction policy, and optional scrub behavior.

Integrity bits without a reporting and recovery path are not sufficient. The architecture must define whether an error is corrected, poisoned, retried, logged, interrupted, or fatal.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| data_i | input | DATA_WIDTH | Data before encode/check. |
| code_i | input | CODE_WIDTH | Stored parity/ECC bits for check path. |
| data_o | output | DATA_WIDTH | Corrected or pass-through data. |
| code_o | output | CODE_WIDTH | Generated parity/ECC bits for write path. |
| syndrome_o | output | SYN_WIDTH | Syndrome or error classification. |
| correctable_o | output | 1 | Correctable error detected. |
| uncorrectable_o | output | 1 | Uncorrectable error detected. |
| poison_o | output | 1 | Data should be treated as poisoned. |

Optional CSR/log side:

| name | direction | width | description |
|---|---|---:|---|
| err_addr_o | output | ADDR_WIDTH | Address associated with error, if available. |
| err_count_o | output | COUNT_WIDTH | Saturating counter. |
| clear_i | input | 1 | Clear sticky status. |

## Parameters

| name | default | description |
|---|---:|---|
| DATA_WIDTH | 64 | Protected data width. |
| Scheme | parity | `parity`, `secded`, or project-defined. |
| CorrectData | 1 | Correct data on correctable error. |
| PoisonOnUncorr | 1 | Mark uncorrectable data as poisoned. |
| CounterSaturates | 1 | Error counters saturate instead of wrapping. |

## Behavioral Contract

- Encoding used on write and checking used on read must be the same scheme and width.
- Correctable and uncorrectable classifications must be mutually consistent.
- Correctable errors must either return corrected data or explicitly mark data as poisoned.
- Uncorrectable errors must not silently return trusted data.
- Syndrome, address, and counters must be stable enough for debug/CSR capture.
- Scrubbing must not violate normal memory port arbitration or create unbounded latency.

## RAS Policy Options

| policy | behavior | when acceptable |
|---|---|---|
| detect-only parity | report error, data may be poisoned | small control RAMs where retry/reset is acceptable. |
| SECDED correct | correct single-bit, report/log | memories where silent data corruption is unacceptable. |
| fatal on uncorrectable | raise fault and halt/drain | command queues, descriptors, security state. |
| scrub on read | rewrite corrected data after read | low traffic memories with spare bandwidth. |
| background scrub | periodic scan | larger memories, requires arbitration and power budget. |

## Verification Requirements

| check | method |
|---|---|
| encode/decode round trip | directed and random tests |
| all single-bit errors classified correctable for SECDED | exhaustive per bit if width practical |
| selected multi-bit errors classified uncorrectable | directed tests |
| counters saturate and clear correctly | CSR tests |
| poison/fault path triggered | fault injection |
| scrub does not corrupt concurrent access | arbitration tests |

## GPGPU Chiplet Guidance

Use parity or ECC wrappers for command descriptors, outstanding scoreboards, RAS logs, and small SRAM wrappers around the management plane. Do not claim end-to-end GPGPU memory ECC unless the frozen GPGPU and DRAM model paths are covered by a documented integrity scheme.

## Reuse Tag

Set `mas.modules[i].reuse = "ecc-parity-syndrome-scrubber"`.
