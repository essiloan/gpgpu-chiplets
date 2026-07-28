---
title: AXI4 Interconnect Contract for GPGPU Chiplet
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets AXI fabric
source_links:
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/wiki/protocols/bus/axi4-lite.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/protocol"
  - "concept/axi"
  - "status/design-relevant"
confidence: high
---

# AXI4 Interconnect Contract for GPGPU Chiplet

## Project Boundary

`gpgpu_chiplets` should use AXI internally as a logic-die fabric, not as a new off-package protocol. The allowed Phase A topology is:

```text
M0: gpgpu_tl_to_axi_mem_adapter AXI4 master
M1: HIPI endpoint host-load/readback AXI4 master

S0: gpgpu_cmd_csr_adapter AXI4-Lite or CSR slave
S1: dram_phase_a_wrapper AXI4 slave
S2: system CSR/debug/timer/interrupt AXI4-Lite slave
```

This is a fixed `2M x 3S` contract unless architecture evidence justifies expansion. Do not replace it with a mesh NoC, coherent interconnect, CXL/CHI fabric, or PCIe-class host interface.

## Evidence

Arm AMBA AXI is the primary source for AXI channel vocabulary and ordering concepts. The local `idea/gpgpu-chiplets.md` is the project authority that fixes the internal AXI crossbar role and bans non-HIPI external transports.

## Required AXI Semantics

| Area | Phase A rule | Verification |
|---|---|---|
| Address width | System address map is 64-bit. Raw GPU 32-bit DPA is translated by a static aperture before AXI. | Address decode tests and reserved-region negative tests. |
| Data width | Preserve 1024-bit/128-byte data path between GPGPU adapter and DRAM VIP where possible. | Width static assertions and byte-strobe tests. |
| Burst policy | Start with aligned INCR bursts only; legalize size/len at adapter boundary. | Random aligned burst tests plus illegal burst rejection. |
| ID/source mapping | Map raw GPU source IDs to AXI IDs through a small scoreboard; preserve per-ID ordering. | Outstanding transaction scoreboard and ID reuse assertions. |
| Response mapping | Convert AXI OKAY/SLVERR/DECERR into wrapper-visible completion, fault, poison or retry policy. | Error injection tests. |
| QoS | Static priority: management/debug/control before bulk memory. | Data saturation test must not block control progress. |
| Outstanding depth | Keep small and explicit, for example 4-8 per master in Phase A. | Static config check and stress regression. |

## Design Rules

- AXI4 is for bulk DRAM access; AXI4-Lite or a narrow CSR protocol is for command/status registers.
- Do not allow HIPI host master to bypass firewall/default-deny rules.
- Do not permit raw GPGPU TL-like signals to connect directly to AXI slaves.
- Do not infer coherency from AXI. Phase A remains software-managed non-coherent memory.
- Every decode miss must return deterministic DECERR/SLVERR and update a fault counter.
- Management and debug accesses must remain available enough to diagnose a saturated or faulted data plane.

## MAS Fields to Freeze

```yaml
axi_fabric:
  topology: "2m_3s_fixed_phase_a"
  data_width_bits: 1024
  addr_width_bits: 64
  masters:
    - gpgpu_mem_axi_m
    - hipi_host_axi_m
  slaves:
    - gpgpu_cmd_csr_s
    - dram_phase_a_axi_s
    - sys_csr_debug_s
  ordering: "per_id_ordered_no_cross_id_reorder"
  outstanding_limit_per_master: 8
  default_decode_response: "DECERR"
```

## Search Terms

`AXI4`, `AXI4-Lite`, `2M x 3S`, `gpgpu memory adapter`, `ID scoreboard`, `DECERR`, `SLVERR`, `burst legality`, `non-coherent AXI`.

