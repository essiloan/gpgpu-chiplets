---
title: AXI4 AXI4-Lite Profile and Port Map Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets AXI profile
source_links:
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "local:wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
  - "local:wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/hc"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "synthesis"
topic_tags: [area/digital-ic-design, area/rtl, concept/axi, concept/interface-contract]
confidence: high
---

# AXI4 AXI4-Lite Profile and Port Map Contract

## Decision

The internal logic-die fabric uses a constrained AXI profile. Full AMBA vocabulary is used for clarity, but the project shall document a local subset with exact widths, supported bursts, ID behavior, error handling and QoS policy before RTL generation.

## Port Classes

| port class | protocol | owner | purpose |
|---|---|---|---|
| `hipi_host_m_axi` | AXI4 or AXI4-Lite profile | HIPI endpoint wrapper | host access to CSR, memory load/readback and debug apertures |
| `gpgpu_mem_m_axi` | AXI4 profile | GPGPU TL-like-to-AXI adapter | bulk DRAM traffic from frozen core |
| `mgmt_m_axil` | AXI4-Lite profile | local controller | boot, lifecycle, RAS and status access |
| `csr_s_axil` | AXI4-Lite profile | register block | command/status/control registers |
| `dram_s_axi` | AXI4 profile | DRAM VIP/controller wrapper | Phase A memory model target |
| `error_s_axil` | AXI4-Lite profile | decode error responder | deterministic decode miss completion |

## Required Profile Fields

```yaml
axi_profile:
  name:
  protocol: axi4 | axi4_lite
  addr_width:
  data_width:
  id_width:
  user_width:
  max_burst_len:
  supported_burst: [fixed, incr]
  narrow_burst: supported | rejected
  unaligned_access: supported | rejected
  exclusive_access: unsupported
  atomics: unsupported
  qos_width:
  region_width:
  outstanding:
    read:
    write:
  response_mapping:
    decode_miss: DECERR
    target_fault: SLVERR
```

## Phase A Local Defaults

| item | local default |
|---|---|
| coherent transactions | unsupported |
| atomics/exclusive | unsupported unless explicitly added to MAS |
| user sideband | zero-width or generated local metadata only |
| decode miss | deterministic error response plus fault log |
| QoS | small fixed classes for management, command, host DMA and GPGPU bulk |
| AXI-Lite | CSR/control path only; no multibeat bulk data |

## Port Map Table

Every MAS and RTL handoff should include this table:

| signal family | source | target | width | clock | reset | notes |
|---|---|---|---:|---|---|---|
| `AW*` | requester | fabric/target | profile-defined | `clk_sys` | `rst_sys_n` | write address |
| `W*` | requester | fabric/target | profile-defined | `clk_sys` | `rst_sys_n` | write data |
| `B*` | target | requester | profile-defined | `clk_sys` | `rst_sys_n` | write response |
| `AR*` | requester | fabric/target | profile-defined | `clk_sys` | `rst_sys_n` | read address |
| `R*` | target | requester | profile-defined | `clk_sys` | `rst_sys_n` | read data/response |

## Verification Hooks

- Protocol checker or SVA package bound to each local AXI profile.
- Decode miss test per master.
- Unsupported burst/atomic/exclusive negative tests.
- Backpressure and timeout test per channel.
- Width and ID assertions generated from MAS.

