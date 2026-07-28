---
title: AXI-Lite Register Slice and Decoupler Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/interconnect/axi-lite-register-slice-decoupler-contract.md"
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/axi"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/axi, concept/register-slice]
confidence: high
name: axi-lite-register-slice-decoupler
version: 0.1.0
---

# AXI-Lite Register Slice and Decoupler Contract

## Overview

`axi-lite-register-slice-decoupler` is the CBB for timing isolation and safe enable/disable around AXI4-Lite CSR paths. AXI-Lite has independent address, data, and response channels. A safe slice must preserve channel handshakes and must not accidentally serialize or couple channels beyond the intended local policy.

This CBB is not a full AXI4 interconnect, burst adapter, width converter, or coherency bridge.

## Channel Scope

| channel | direction | must preserve |
|---|---|---|
| AW | master to slave | write address valid/ready and address/control stability under stall. |
| W | master to slave | write data/strb stability under stall. |
| B | slave to master | write response stability under stall. |
| AR | master to slave | read address valid/ready and address/control stability under stall. |
| R | slave to master | read data/response stability under stall. |

## Interface

Expose a complete AXI-Lite slave-side bundle and master-side bundle with identical address, data, and strobe widths. Optional control:

| name | direction | width | description |
|---|---|---:|---|
| decouple_i | input | 1 | When asserted, block new downstream transactions after draining or according to documented error policy. |
| idle_o | output | 1 | No outstanding accepted transaction remains. |
| err_decoupled_o | output | 1 | Access attempted while decoupled, if error-response mode is enabled. |

## Behavioral Contract

- Each AXI-Lite channel obeys valid/ready stability independently.
- Write address and write data may arrive in either order; the CBB must not assume same-cycle AW/W.
- B response is emitted only after the write transaction has sufficient AW and W information and downstream policy allows completion.
- R response is emitted only for an accepted AR transaction.
- `decouple_i` must have one of two documented policies: drain-then-block or immediate error response.
- `idle_o` is true only when no accepted transaction is pending inside the slice/decoupler.

## Timing Cut Modes

| mode | behavior |
|---|---|
| per-channel slice | Each channel gets an independent stream register/skid buffer. |
| write-join slice | AW and W are buffered independently then joined before downstream write. |
| drain decoupler | Existing accepted transactions complete, then new requests are blocked. |
| error decoupler | Requests during decoupled state complete with a defined error response. |

## Verification Requirements

| check | method |
|---|---|
| AXI-Lite channel stability | SVA protocol assertions |
| AW before W and W before AW both work | directed tests |
| no response without accepted request | assertion |
| decouple drain behavior correct | directed drain test |
| idle trustworthy for reset/gating | assertion |
| invalid accesses return documented response | CSR tests |

## GPGPU Chiplet Guidance

Use this CBB between the host/HIPI control path and CSR/debug/register block. Do not use it on full AXI memory traffic; that path requires AXI4 burst, ID, ordering, and outstanding handling.

## Reuse Tag

Set `mas.modules[i].reuse = "axi-lite-register-slice-decoupler"`.
