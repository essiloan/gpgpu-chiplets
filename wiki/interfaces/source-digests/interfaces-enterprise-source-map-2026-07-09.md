---
title: Interfaces Enterprise Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets interfaces
source_links:
  - "local:wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/hc"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://www.accellera.org/downloads/standards/ip-xact"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "url:https://opentitan.org/book/util/reggen/index.html"
  - "url:https://www.uciexpress.org/specifications"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
topic_tags: [area/chiplet, area/digital-ic-design, concept/interface-contract, concept/provenance]
confidence: high
---

# Interfaces Enterprise Source Map 2026-07-09

## Purpose

This source map routes agents to the evidence families used by the `wiki/interfaces` expansion. It is not a protocol replacement document. Local project authority remains `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md`, the frozen GPGPU RTL tree, the frozen Phase A DRAM AXI VIP behavior and existing local interface notes.

## Evidence Ranking

| rank | family | used for | boundary |
|---|---|---|---|
| P0 local authority | idea entry, local RTL inventory, local wiki contracts | exact project scope, banned features, wrapper-only policy, HIPI-only boundary | overrides external examples |
| P1 interface standards | Arm AMBA AXI/AXI-Lite, Accellera SystemRDL/IP-XACT, UCIe public specifications | vocabulary for channels, register maps, interface packaging and die-to-die governance | does not introduce non-HIPI D2D |
| P1 official software/kernel docs | Linux DMA API, Khronos OpenCL, AMD HIP, NVIDIA CUDA | host/device buffer ownership, queues, completion and event vocabulary | hardware ABI remains smaller than full runtime |
| P2 open hardware practice | OpenTitan comportability/reggen, PULP AXI, Chipyard/TileLink documentation | practical register, alert, interrupt, ready/valid and fabric implementation patterns | not a binding replacement for local ports |
| P3 verification/community references | UVM, SVA, style guides and maintained open-source implementations | assertion, scoreboard and coverage terminology | must be backed by local tests before signoff |

## Non-Substitution Rules

- AMBA AXI is the internal fabric reference family; it does not override the local `GPU` raw port facts.
- TileLink material is background for interpreting the frozen core's TL-like A/D behavior; the local wrapper contract is authoritative.
- UCIe material is a high-quality chiplet interface reference family, but this project remains HIPI-only.
- OpenCL/HIP/CUDA vocabulary is useful for queue/event concepts, not for adding a full runtime, SVM, PASID, preemption or coherent atomics in Phase A.
- OpenTitan/reggen patterns are used for register discipline and alert/interrupt separation, not as a claim that the project implements TL-UL.

## Required Interface Coverage

| coverage area | local contract expected |
|---|---|
| channel handshake | valid/ready stability, payload immutability, no combinational loops, reset behavior |
| flow control | bounded outstanding credits, backpressure counters, timeout/fault visibility |
| AXI profile | exact widths, IDs, bursts, response mapping, timeout and QoS subset |
| host ABI | descriptors, doorbells, completion, polling-first notification and optional interrupt path |
| DMA buffers | ownership transfer, cache maintenance assumptions, aperture permissions and negative tests |
| register map | side effects, W1C/RO/RW semantics, version/capability and generated collateral |
| event/fault path | doorbell/completion/interrupt/alert separation and first-fault attribution |
| debug/DFx | lifecycle-gated access, test controls, telemetry and auditability |
| MAS handoff | machine-readable interfaces, clocks, resets, registers, widths and verification hooks |

## Evidence Capture Rule

Every new long-lived `wiki/interfaces` note should cite at least one local authority and one authoritative external source family when external vocabulary is used. If a note only describes a local fact, external references are optional and must not be used to strengthen the claim beyond the local evidence.

