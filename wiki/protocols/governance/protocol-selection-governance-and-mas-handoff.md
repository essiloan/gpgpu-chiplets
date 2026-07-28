---
title: Protocol Selection Governance and MAS Handoff
type: design-note
status: reviewed
scope: Babel/cadence_harness protocol governance for gpgpu_chiplets
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md"
  - "local:wiki/interfaces/schema/mas-interface-schema-and-handoff-contract.md"
  - "local:wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/protocol"
  - "concept/mas"
  - "concept/governance"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Protocol Selection Governance and MAS Handoff

## Decision

Protocol choices are architecture-level decisions. They must be frozen before RTL wrapper generation and must be represented in MAS with concrete widths, requesters, targets, unsupported features, reset/error policies and verification hooks.

## Governance Rules

| rule | consequence |
|---|---|
| HIPI-only external path is fixed. | Any non-HIPI D2D mention is reference-only unless the idea authority is rewritten. |
| AXI is internal fabric. | AXI cannot be used to imply host coherency or external protocol behavior. |
| AXI4-Lite is CSR/control. | No bulk memory movement through CSR registers. |
| Memory is software-managed non-coherent. | No PASID/SVM/IOMMU/coherent atomics in Phase A. |
| Frozen cores remain frozen. | Protocol adapters live in wrappers/shells, not inside GPGPU or DRAM VIP internals. |

## MAS Handoff Schema

```yaml
protocols:
  external_d2d:
    adopted: HIPI
    profile: hipi_phase_a_profile
    non_adopted_references: [UCIe, CXL, PCIe, CHI, BoW, AIB]
  internal_fabric:
    bulk: AXI4
    csr: AXI4_Lite
    streams: valid_ready_named_contracts
  memory_model:
    coherency: software_managed_non_coherent
    phase_a_target: DRAM_AXI_VIP_wrapper
    product_target: TSV_stacked_DRAM_contract
  debug:
    primary: HIPI_CSR_debug
    optional: UART_16550_debug_console
```

## Required Per-Protocol Fields

| field | why required |
|---|---|
| adopted/reference-only status | Prevents protocol creep. |
| clock/reset | Required for CDC/RDC and reset sequencing. |
| width and ID fields | Required for RTL ports and assertions. |
| ordering and outstanding limits | Required for scoreboards and deadlock review. |
| error response mapping | Required for deterministic fault behavior. |
| lifecycle/security gating | Required for debug and management safety. |
| verification hooks | Required for ready-for-RTL gate. |

## Handoff Gate

Before `ready-for-rtl.md`, the harness should report:

- HIPI-only preserved.
- Non-adopted protocols absent from implementation.
- AXI4 and AXI4-Lite profiles named with widths and unsupported features.
- Non-coherent memory ownership protocol named.
- DRAM VIP vs product TSV DRAM boundary preserved.
- Protocol checker/negative-test plan exists.
- No GPGPU/DRAM core parameter or port semantic changes were proposed.

