---
title: Non-Adopted D2D and Coherent Protocol Boundary
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets protocol exclusions
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.computeexpresslink.org/spec-landing"
  - "url:https://pcisig.com/specifications"
  - "url:https://developer.arm.com/documentation/ihi0050/latest/"
  - "url:https://www.opencompute.org/"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/die-to-die-interconnect"
  - "concept/coherency"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Non-Adopted D2D and Coherent Protocol Boundary

## Decision

UCIe, CXL, PCIe, AMBA CHI, BoW and AIB-class interfaces are useful references, but they are not adopted protocols for `gpgpu_chiplets` Phase A. Any future use requires reopening the architecture authority document and regenerating PRD, arch_spec and MAS.

## Boundary Table

| protocol family | useful reference value | not allowed in Phase A |
|---|---|---|
| UCIe | Public chiplet protocol stack, manageability, package and interoperability vocabulary. | UCIe adapter, UCIe PHY, UCIe streaming/protocol layer, dynamic UCIe/HIPI choice. |
| CXL | Host/device memory, cache and coherency terminology. | CXL.io, CXL.cache, CXL.mem, CXL Type 3 memory device behavior, HDM decoder, coherent attach. |
| PCIe | Host I/O enumeration, BAR/MSI/MSI-X, DMA vocabulary. | PCIe endpoint/root complex, BAR-based host ABI, PCIe DMA engine, MSI-X dependency. |
| AMBA CHI | Coherent interconnect concepts and ordering vocabulary. | CHI C2C, snoop filter, directory, coherent atomics, ACE/ACE-Lite-style host coherency. |
| OCP BoW / AIB-class | Physical D2D ecosystem comparison and open chiplet context. | Replacing HIPI PHY, mixed D2D PHY plan, fallback link mode. |

## Why This Matters

The project target is a small, no-tapeout, single-GPGPU AI inference accelerator with software-managed non-coherent memory. Adding a second protocol family would add host enumeration, coherency, security, verification and physical-design scope that is not justified by the current objective.

## Required Language in Generated Artifacts

Generated PRD, arch_spec, MAS and wiki notes should use explicit wording:

```text
External D2D protocol: HIPI only.
Non-adopted references: UCIe, CXL, PCIe, CHI, BoW/AIB are comparison and vocabulary references only.
Phase A coherency: software-managed non-coherent accelerator-local memory.
```

## Red Flags

- "HIPI now, UCIe later" without a versioned architecture decision.
- "CXL-like memory" when the design only has a local DRAM VIP or TSV memory target.
- "PCIe-style BAR" when the host access path is HIPI and local CSR/DRAM apertures.
- "CHI bridge" to solve ordering when the design only needs bounded AXI ordering.
- "coherent DMA" used as shorthand for software-managed ownership transfer.

## Review Gate

Any document that mentions a non-adopted protocol must state:

1. Whether the protocol is adopted or reference-only.
2. Which specific local problem the comparison helps explain.
3. Which features are explicitly not inherited.
4. Whether PRD/arch_spec/MAS need to change. For Phase A, they should not.

