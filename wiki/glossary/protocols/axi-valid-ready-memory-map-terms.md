---
title: AXI Valid-Ready and Memory Map Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "local:wiki/protocols/bus/axi4-lite.md"
  - "local:wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
  - "local:wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/axi"
  - "concept/protocol"
  - "concept/glossary"
confidence: high
---

# AXI Valid-Ready and Memory Map Terms

This glossary covers bus and streaming vocabulary used by the Phase A internal AXI fabric and wrapper contracts. Arm AMBA is the public source family; local design notes define the project subset.

## Protocol Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| AMBA | Arm AMBA | Arm on-chip interconnect specification family that includes AXI and APB variants. | Source vocabulary for AXI/AXI4-Lite discussion. | Local fabric implementation. |
| AXI4 | AXI full | Memory-mapped protocol with separate read/write address, data and response channels. | Internal fabric reference for GPGPU/DRAM traffic. | AXI4-Stream, which has no address channel. |
| AXI4-Lite | AXI-Lite | Simplified memory-mapped AXI subset without bursts and with reduced complexity. | Used for CSR/control paths and simple register access. | Full AXI data movement. |
| channel | AW/W/B/AR/R | Independent valid-ready path carrying a class of AXI information. | Use exact channel names when writing assertions and monitors. | Interface as a whole. |
| beat | transfer beat | One accepted data transfer on a channel. | Useful for counters, scoreboard and bandwidth estimates. | Transaction. A burst transaction may contain multiple beats. |
| burst | multi-beat transaction | Addressed transfer covering multiple data beats under protocol rules. | Phase A rules should specify which bursts are supported or converted. | FIFO burst of unrelated stream data. |
| transaction ID | AXI ID | Identifier used to associate responses and permit concurrency/reordering under AXI rules. | Critical for outstanding tracking and scoreboard design. | Requester ID/security domain. |
| outstanding transaction | in-flight request | Request accepted by fabric but not fully completed. | Must be drained or safely handled during reset/fault sequences. | FIFO occupancy. |
| response | BRESP/RRESP | Protocol status returned for write or read transfers. | Used by scoreboards and error handling. | Software exception or ISA trap. |
| valid-ready handshake | ready/valid | Transfer occurs when valid and ready are high on a clock edge. | Shared vocabulary across AXI channels and stream CBBs. | Req/ack handshake, which may be multi-cycle or two-phase. |
| backpressure | ready deassertion | Downstream throttling by withholding ready or credits. | Important for deadlock, buffer sizing and performance analysis. | Reset or link-down condition. |
| register slice | pipeline cut | Timing pipeline inserted in a protocol path while preserving protocol behavior. | Use approved CBB/register-slice rules for timing closure. | Protocol adapter, which may transform semantics. |
| skid buffer | elastic one-entry buffer | Small buffer that preserves ready/valid semantics across backpressure timing. | Default CBB for timing-safe valid-ready cuts. | Async FIFO. Skid buffers do not cross unrelated clocks. |
| address map | memory map | Assignment of address ranges to targets, registers or memory apertures. | Project address/security domain note is authoritative. | Physical floorplan. |
| aperture | address window | Bounded address range exposing a target resource. | Used for DRAM VIP, control registers and device memory windows. | Cache line. |
| requester | initiator, master | Entity issuing memory-mapped transactions. | Use requester/responder in new notes; master/slave only when matching legacy spec names. | Security principal unless access policy is defined. |
| responder | target, subordinate | Entity accepting requests and producing responses. | Useful for AXI target mapping and CSR/VIP wrappers. | Software service. |

## Project Guardrails

- State whether a path is AXI4, AXI4-Lite, stream valid-ready, or a local TL-like wrapper interface.
- Never infer burst, ID width, ordering or error semantics from a filename. Read the local protocol contract.
- Reset rules must account for outstanding transactions.
- Backpressure-related deadlock is an architecture issue, not merely a FIFO sizing issue.

## Read Next

| topic | local note |
|---|---|
| internal AXI fabric | `wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md` |
| simple control bus | `wiki/protocols/bus/axi4-lite.md` |
| register slice/skid buffer | `wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md` |
| address/security domain | `wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md` |
| reset with outstanding work | `wiki/cbb/clock-reset/reset-domain-controller-sequencing-contract.md` |
