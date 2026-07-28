---
title: Retrieval Log for Interfaces Enterprise Expansion
type: reading-log
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets interfaces
source_links:
  - "local:wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
topic_tags: [area/chiplet, area/digital-ic-design, concept/interface-contract, concept/provenance, concept/retrieval-log]
confidence: high
---

# Retrieval Log for Interfaces Enterprise Expansion

```yaml
retrieval_log:
  task: "Expand wiki/interfaces for gpgpu_chiplets with enterprise-level interface contracts while preserving existing content."
  date: "2026-07-09"
  local_sources_checked:
    - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
    - "wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
    - "wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md"
    - "wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md"
    - "wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
    - "wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
    - "wiki/design-patterns/events/interrupt-alert-doorbell-and-fault-event-pattern.md"
    - "wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
    - "wiki/design-patterns/dma/dma-aperture-iommu-and-ownership-boundary.md"
    - "wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md"
    - "wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md"
  queries:
    - "Arm AMBA AXI specification official AXI4 AXI5 AXI-Lite"
    - "OpenTitan comportability interrupt alert register interface official documentation"
    - "Accellera SystemRDL official standard register description language side effects"
    - "Accellera IP-XACT official component interface memory map standard"
    - "Linux kernel DMA API HOWTO coherent streaming DMA official"
    - "UCIe specifications official die-to-die interface manageability RAS"
    - "SiFive TileLink specification Chipyard TileLink documentation source sink"
    - "PULP AXI GitHub outstanding ID register slice crossbar"
    - "NIST SP 800-160 systems security engineering official"
    - "IEEE 1838 3D stacked integrated circuits test access architecture official"
  sources_checked:
    - title: "Arm AMBA Specifications"
      type: "vendor specification portal"
      status: "used"
      reason: "Primary source family for AXI/AXI-Lite terminology and channel/profile discipline."
    - title: "Arm AMBA AXI and ACE Protocol Specification IHI0022"
      type: "vendor specification"
      status: "used"
      reason: "Primary AXI protocol reference for channel/response vocabulary."
    - title: "Linux DMA API HOWTO"
      type: "official kernel documentation"
      status: "used"
      reason: "Primary software-side reference for coherent/streaming DMA ownership vocabulary."
    - title: "Accellera SystemRDL"
      type: "standards organization documentation"
      status: "used"
      reason: "Primary register description source family for generated register collateral."
    - title: "Accellera IP-XACT"
      type: "standards organization documentation"
      status: "used"
      reason: "Primary component/interface packaging source family for schema and handoff vocabulary."
    - title: "OpenTitan Comportability and reggen"
      type: "official open hardware documentation"
      status: "used"
      reason: "High-quality open hardware pattern for registers, interrupts, alerts and generated collateral."
    - title: "UCIe Specifications"
      type: "standards consortium documentation"
      status: "background"
      reason: "Used only as enterprise chiplet interface context; not a project protocol target."
    - title: "Chipyard/TileLink Documentation and SiFive TileLink Specification"
      type: "official/open-source documentation"
      status: "background"
      reason: "Used only to interpret TL-like channel vocabulary around the frozen GPGPU core."
    - title: "PULP AXI"
      type: "open-source implementation documentation"
      status: "background"
      reason: "Implementation context for AXI modules, outstanding transactions and profile discipline."
    - title: "NIST SP 800-160 and SP 800-193"
      type: "government publication"
      status: "used"
      reason: "Security engineering and platform resiliency vocabulary for attribution/containment notes."
    - title: "IEEE 1838 Standard Page"
      type: "standards organization page"
      status: "background"
      reason: "DFx/test access planning vocabulary for multi-die context; no compliance claim made."
  gaps:
    - "Exact local AXI data width after final wrapper/fabric selection still requires MAS authority."
    - "Exact HIPI packet fields and link implementation details remain governed by existing HIPI local note."
    - "SystemRDL/YAML/HJSON tool choice for generated registers must be finalized before RTL handoff."
```

## Summary

The retrieval supports an interface package focused on local, testable contracts: handshake, credit/outstanding, AXI profile, HIPI bridge, DMA ownership, event/interrupt/alert registers, CSR side effects, version/capability, fault attribution, debug/DFx, MAS schema and interface verification. No external source is used to change the project architecture scope.

