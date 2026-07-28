---
title: AXI4 Transaction Profile Ordering and Burst Contract
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets internal AXI4 fabric
source_links:
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "local:wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://github.com/pulp-platform/axi"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/axi"
  - "concept/protocol"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# AXI4 Transaction Profile Ordering and Burst Contract

## Decision

`gpgpu_chiplets` shall use a constrained AXI4 profile for internal bulk memory traffic. The profile is not "whatever AXI allows"; it is the explicit subset that the GPGPU wrapper, HIPI host ingress, fabric, DRAM Phase A wrapper and verification harness agree to implement.

## Local Phase A Profile

| item | local rule |
|---|---|
| role | Internal logic-die fabric only. |
| masters | `gpgpu_mem_m_axi`, `hipi_host_m_axi`. |
| slaves | `dram_phase_a_s_axi`, optional error/default responder, CSR/debug through AXI-Lite bridge only. |
| address width | 64-bit system physical address map. |
| high-throughput data width | 1024-bit on the GPGPU-to-DRAM path where practical. |
| HIPI ingress data width | May be narrower than 1024-bit, but must split/coalesce before issuing internal AXI beats. |
| burst type | Aligned `INCR` bursts first. `FIXED` allowed only for explicitly documented device registers. |
| unaligned access | Rejected or legalized at the wrapper boundary; not silently forwarded. |
| narrow bursts | Rejected unless MAS names the use case and strobe behavior. |
| exclusive/locked/atomic | Unsupported in Phase A. |
| cache/coherent attributes | Must not be interpreted as host coherency. |
| outstanding depth | Small bounded depth, reviewed per master and per target. |

## Ordering Rules

AXI permits concurrency and multiple independent channels. The project shall freeze only the ordering it actually needs:

| ordering object | rule | reason |
|---|---|---|
| same master, same AXI ID, same direction | Preserve response order. | Required for deterministic scoreboarding and replay-free wrappers. |
| same master, different AXI IDs | Reordering allowed only if the local scoreboard and target support it. | Prevents implicit ordering assumptions in the frozen GPGPU wrapper. |
| write address vs write data | AW and W may handshake independently. | AXI4 implementation must not assume paired-cycle acceptance. |
| write completion | A write is host-visible complete only after B response. | Required for command descriptor ownership transfer. |
| read after write to same address | Must be ordered by software fence or explicit dependency unless the same ID/order rule covers it. | Phase A is non-coherent and software-managed. |
| CSR side effects | Use AXI4-Lite profile, not bulk AXI. | Avoids side-effect ambiguity under burst traffic. |

## Burst Legality

| check | local policy | failure response |
|---|---|---|
| address alignment | Align to beat size unless adapter legalizes. | SLVERR or wrapper fault before fabric issue. |
| length support | MAS-defined maximum, usually small enough for bounded buffers. | SLVERR or DECERR with fault counter. |
| boundary crossing | No crossing into a different decoded region. | Split only if explicitly implemented; otherwise error. |
| WSTRB consistency | WSTRB must match legal byte lanes for each beat. | SLVERR and byte-strobe coverage failure. |
| `LAST` correctness | WLAST/RLAST must match expected burst length. | Protocol assertion failure. |

## Error Mapping

| condition | local response | local evidence |
|---|---|---|
| decode miss | DECERR | per-master decode-miss directed test |
| target fault | SLVERR | fault injection plus visible counter |
| unsupported burst | SLVERR before or at target boundary | negative protocol test |
| timeout | SLVERR or poison/fault event after watchdog policy | timeout regression |
| reset during outstanding | drain, cancel or poison according to reset policy | reset regression with scoreboard |

## MAS Fields

```yaml
axi4_transaction_profile:
  addr_width_bits: 64
  default_data_width_bits: 1024
  masters:
    gpgpu_mem_m_axi:
      id_width_bits: TBD
      max_outstanding_reads: 8
      max_outstanding_writes: 8
    hipi_host_m_axi:
      id_width_bits: TBD
      max_outstanding_reads: 4
      max_outstanding_writes: 4
  supported_bursts: [INCR]
  unsupported:
    - exclusive
    - locked
    - atomics
    - coherent_snoop
    - implicit_order_across_ids
  default_decode_response: DECERR
```

## Verification Checklist

- Bind AXI protocol assertions to every master/slave bundle.
- Run aligned burst read/write with random backpressure.
- Run illegal burst, unaligned address, WSTRB mismatch and decode-miss tests.
- Prove or simulate per-ID ordering under mixed read/write saturation.
- Confirm management/CSR traffic still completes while GPGPU bulk traffic saturates the DRAM path.

