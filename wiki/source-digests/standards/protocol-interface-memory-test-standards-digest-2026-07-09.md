---
title: Protocol Interface Memory and Test Standards Digest 2026-07-09
type: source-digest
status: reviewed
scope: AXI, registers, HBM, DMA, chiplet test access
source_links:
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "https://developer.arm.com/documentation/ihi0024/latest/"
  - "https://www.accellera.org/downloads/standards/systemrdl"
  - "https://www.ieee.org/"
  - "https://ieeexplore.ieee.org/document/9036129"
  - "https://www.jedec.org/standards-documents/focus/memory-hbm"
  - "local:/home/s8/Babel/wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/axi"
  - "concept/memory"
  - "concept/dft"
confidence: high
---

# Protocol Interface Memory and Test Standards Digest

## Purpose

This digest records official standard families relevant to bus protocols, register descriptions, stacked memory terminology, DMA-related software/hardware boundaries, and multi-die test access. It must be used with local Babel interface contracts, because the local project uses a specific HIPI + AXI + wrapper architecture.

## Source Families

| Source family | Use in Babel | Boundary |
|---|---|---|
| Arm AMBA AXI/ACE specifications | AXI4/AXI4-Lite channel vocabulary, burst/order/response concepts, interconnect review terms | Does not define the raw local GPGPU TL-like port or HIPI. |
| Accellera SystemRDL | Register single-source vocabulary and generated view rationale | Local project may use SystemRDL or a compatible schema, but must preserve single-source semantics. |
| IEEE 1838 | Multi-die test access architecture vocabulary: die wrapper, control path, optional parallel access | Do not claim compliance without local DFT implementation and review evidence. |
| JEDEC HBM public materials | HBM terminology, generation context, capacity/bandwidth/RAS framing | Full details may be gated; do not infer exact timing or command rules from public summaries. |
| Local protocol and interface source maps | Project-specific AXI, HIPI, register, reset, interrupt, and adapter contracts | Highest authority for local signal usage. |

## Babel-Specific Application

| Area | Guidance |
|---|---|
| AXI fabric | Cite Arm AMBA for vocabulary, then cite local `wiki/protocols/bus` contracts for the actual project topology and restrictions. |
| Register maps | Use SystemRDL concepts to justify single-source generation, but preserve local address map and CSR ownership. |
| Memory | Separate product 3D/HBM terminology from the Phase A `DRAM_AXI_VIP` model. |
| DFT/test | Use IEEE 1838 language for planning die wrapper/test access; avoid compliance claims. |
| Protocol alternatives | UCIe/CXL/PCIe/CHI/BoW may be mentioned only as comparison or future external context unless the project idea changes. |

## Evidence Requirements

| Claim type | Required evidence |
|---|---|
| "AXI compliant" | Local RTL/interface assertions/tests plus the relevant AXI requirement basis. |
| "Register spec is single-source" | Source file, generated RTL/docs/headers/RAL, diff or generation log. |
| "HBM or 3D DRAM behavior" | Actual memory IP/spec/model evidence, not just public JEDEC overview. |
| "IEEE 1838-like planning" | Planning note and interface definition. |
| "IEEE 1838 compliant" | Implementation, validation, and review evidence. |

## Search Keywords

`AMBA AXI`, `IHI0022`, `AXI4`, `AXI4-Lite`, `SystemRDL`, `CSR`, `register single source`, `IEEE 1838`, `die wrapper`, `HBM`, `JEDEC`, `JESD235`, `JESD238`.

