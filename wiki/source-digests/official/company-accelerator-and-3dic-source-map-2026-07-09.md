---
title: Company Accelerator and 3D-IC Source Map 2026-07-09
type: source-digest
status: reviewed
scope: company official chiplet accelerator 3D-IC and GPU context
source_links:
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://www.cadence.com/en_US/home/tools/ic-package-design-and-analysis/signal-and-power-integrity.html"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://rocm.docs.amd.com/"
  - "https://www.amd.com/en/products/accelerators/instinct.html"
  - "https://docs.nvidia.com/cuda/cuda-c-programming-guide/"
  - "local:/home/s8/Babel/wiki/design-patterns/source-digests/design-patterns-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/computer-architecture, concept/3dic, concept/gpgpu]
confidence: high
---

# Company Accelerator and 3D-IC Source Map

## Purpose

This digest captures company official sources that provide accelerator, GPU, 3D-IC, packaging, and signal/power-integrity context. These sources are useful for industry vocabulary and design-review checklists, not for changing Babel's project architecture.

## Source Families

| Company source | Use in Babel | Boundary |
|---|---|---|
| Cadence Integrity 3D-IC Platform | 3D-IC planning, multi-die integration, packaging-aware design context | Local project does not claim use of Integrity unless a local flow is added. |
| Cadence Sigrity / SI/PI pages | Package/channel/power integrity vocabulary | Local SI/PI analysis requires package models and tool reports. |
| TSMC 3DFabric | Foundry packaging vocabulary such as SoIC, CoWoS, InFO and 3D integration framing | Public page context only; no foundry signoff or process entitlement implied. |
| AMD ROCm and Instinct pages | GPGPU/accelerator software and product ecosystem context | Babel uses frozen local GPGPU RTL; ROCm is not automatically a software target. |
| NVIDIA CUDA Programming Guide | SIMT/GPU programming model vocabulary | Does not define local Ventus/GPGPU RTL behavior. |

## Babel-Specific Interpretation

- 3D-IC and package sources help identify planning concerns: die boundaries, thermal, PDN, SI/PI, TSV/bump planning, interposer/package assumptions, and multi-die test.
- GPGPU company sources help normalize terms such as SIMT, thread/block/kernel, memory hierarchy, occupancy, and programming model, but local GPGPU RTL remains authoritative.
- Cadence/TSMC sources can motivate a checklist item, but they cannot prove that Babel has closed package, thermal, or foundry signoff.

## Do Not Infer

Do not infer from company product pages that Babel has:

- a commercial package substrate or interposer design;
- foundry-qualified 3D integration;
- HBM product IP timing;
- ROCm/CUDA software compatibility;
- production-class GPU ISA or driver stack;
- package SI/PI closure.

## Search Keywords

`3D-IC`, `Integrity 3D-IC`, `Sigrity`, `TSMC 3DFabric`, `CoWoS`, `SoIC`, `InFO`, `ROCm`, `AMD Instinct`, `CUDA`, `SIMT`, `GPGPU`, `package SI PI`.

