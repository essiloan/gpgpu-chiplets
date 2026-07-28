---
title: Valid Ready Streaming Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets streaming handshake
source_links:
  - "local:wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
  - "local:wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md"
  - "local:wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/rtl, area/digital-ic-design, concept/valid-ready, concept/interface-contract]
confidence: high
---

# Valid Ready Streaming Interface Contract

## Decision

All local streaming payload interfaces introduced around the frozen GPGPU wrapper shall use a documented valid/ready contract. The contract covers command packing streams, TL-like-to-AXI adapter staging, completion streams, event streams and debug/telemetry streams.

## Channel Rule

| item | rule |
|---|---|
| `valid` | producer asserts when payload is available and keeps payload stable until handshake |
| `ready` | consumer asserts when it can accept the payload |
| handshake | transfer occurs on a cycle where `valid && ready` is true |
| payload | data, mask, address, ID, opcode, sideband and error fields are sampled only on handshake |
| reset | reset clears valid state unless an interface explicitly documents recovery/drain semantics |
| no drop | a producer must not withdraw a live payload before handshake unless reset/drain policy says so |

## Payload Schema

Every streaming interface should have a table like this in MAS and RTL handoff:

| field | width | meaning | source |
|---|---:|---|---|
| `opcode` | TBD | command or transaction class | local wrapper |
| `addr` | TBD | byte address or CSR offset | address map |
| `data` | TBD | payload beat | local port profile |
| `strb` | TBD | byte enables when present | AXI/TL-like mapping |
| `id` | TBD | source/outstanding correlation | ID map |
| `last` | 1 | final beat when multibeat | channel profile |
| `err` | TBD | sideband error/poison | fault taxonomy |

## Interface Invariants

- Payload is stable while `valid=1` and `ready=0`.
- `ready` may depend on downstream capacity, but must not create a combinational loop through upstream `valid`.
- A pipeline or skid buffer may be inserted only if it preserves ordering and sideband fields.
- Backpressure must not hide a fatal alert, first-fault record or management escape path.
- If an interface crosses clock domains, it must use an async FIFO or documented handshake bridge, not raw multi-bit sampling.

## MAS Requirements

```yaml
stream_interface:
  name:
  direction:
  clock:
  reset:
  payload_fields:
  ordering_domain:
  max_stall_cycles:
  crossing: synchronous | cdc_fifo | req_ack
  reset_behavior: clear | drain | poison | preserve
  assertions:
    - payload_stable_when_stalled
    - handshake_no_drop
    - no_comb_valid_ready_loop
```

## Verification Hooks

| check | expected evidence |
|---|---|
| stalled transfer | payload remains stable under randomized `ready` |
| bubble insertion | accepted payload sequence is unchanged |
| reset during valid | behavior matches clear/drain/poison policy |
| CDC crossing | bridge or FIFO instance appears in CDC inventory |
| combinational loop | lint/formal check has no valid-ready loop waiver |

## Read Next

- `wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md`
- `wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md`
- `wiki/interfaces/streaming-handshake/credit-outstanding-and-backpressure-interface-contract.md`

