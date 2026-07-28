---
title: HIPI Endpoint to Internal Fabric Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets HIPI endpoint fabric bridge
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/hipi"
  - "concept/axi"
  - "concept/interface-contract"
confidence: high
---

# HIPI Endpoint to Internal Fabric Interface Contract

## Decision

The external host-facing chiplet interface remains HIPI-only. The HIPI endpoint shall translate accepted host commands, memory operations and CSR/debug accesses into the local AXI/AXI-Lite profile with explicit requester, privilege and error metadata.

## Bridge Responsibilities

| responsibility | rule |
|---|---|
| packet acceptance | accept only supported HIPI profile operations |
| requester attribution | stamp every local transaction with `host_hipi_m` or narrower generated requester ID |
| address decode | enforce address-map aperture before issuing into the fabric |
| ordering | preserve host-visible order for command doorbells, CSR side effects and completion reads |
| fault handling | map unsupported packet, decode miss and protection fault to HIPI-visible status and local fault log |
| lifecycle gating | block debug/test access unless lifecycle policy allows it |

## Local Interface

```yaml
hipi_fabric_bridge:
  clocks:
    hipi_link_clk: optional
    clk_sys: required
  crossings:
    control: req_ack_or_async_fifo
    bulk_data: async_fifo_if_separate_clock
  masters:
    - hipi_host_m_axi
    - hipi_host_m_axil
  sideband:
    requester_id:
    privilege:
    lifecycle_state:
    traffic_class:
    packet_seq:
```

## Traffic Classes

| class | local target | priority |
|---|---|---|
| management status | `SYS_CSR`, fault/status registers | P0/P1 |
| command/control | descriptor, doorbell, completion | P1 |
| model load/readback | DRAM apertures | P2 |
| debug/DFx | debug trace, test controls | gated P1 |
| unsupported/reserved | error responder | deterministic fault |

## Non-Goals

- Do not add UCIe, CXL, PCIe or CHI C2C fallback paths.
- Do not expose raw GPGPU internal ports directly to HIPI packets.
- Do not let HIPI packet fields bypass address-map and security-domain checks.
- Do not make the HIPI endpoint a second compute scheduler.

## Verification Hooks

1. Supported HIPI CSR read/write maps to correct AXI-Lite region.
2. Unsupported operation produces deterministic status and no local transaction.
3. Forbidden debug access is denied before internal fabric issue.
4. Link reset or bridge reset with outstanding request follows drain/cancel/poison policy.
5. Host command doorbell ordering is preserved relative to descriptor writes.

