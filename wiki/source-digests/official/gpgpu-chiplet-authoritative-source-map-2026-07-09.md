---
title: GPGPU Chiplet Authoritative Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets
source_links:
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "https://www.accellera.org/downloads/standards/systemrdl"
  - "https://ieeexplore.ieee.org/document/9036129"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/digital-ic-design, area/eda-tools, concept/provenance]
confidence: high
---

# GPGPU Chiplet Authoritative Source Map

## Purpose

This digest records the external source families used to create the `gpgpu_chiplets` local wiki expansion. It is a routing map, not a replacement for the original standards or local server facts.

## Source Families

| Family | Source quality | Used for | Boundary |
|---|---|---|---|
| Arm AMBA AXI/ACE specification | primary standard | AXI4/AXI4-Lite channel vocabulary, burst/ID/response/order concerns. | Does not define the raw Ventus `GPU` TL-like port. |
| Accellera SystemRDL | primary standard | Register single-source rationale and generated views. | The project may use SystemRDL or a compatible YAML/HJSON flow, but must preserve single-source semantics. |
| IEEE Std 1838-2019 | primary standard | Die-centric DFT concepts: die wrapper, serial control, optional parallel access. | This no-tapeout project should adopt architecture concepts, not claim full compliance without implementation evidence. |
| JEDEC HBM public pages | primary standard metadata | HBM/3D stacked memory terminology and RAS/capacity/bandwidth context. | Full standard clauses may be gated; do not copy or infer exact timing from public summaries. |
| Cadence Integrity 3D-IC, Innovus, Genus, Xcelium, JasperGold pages | company official | Cadence flow context: implementation, 3D planning, simulation, formal/static checks. | Local Chiplet_Server tool versions and run reports remain canonical for executable behavior. |
| OpenTitan/lowRISC docs | high-quality community repository | Lifecycle controller, alert handling, generated registers, style, comportability patterns. | Adapt patterns only; do not import OpenTitan security architecture wholesale. |
| Linux kernel DMA API docs | official project docs | Address-space separation, IOMMU mapping, non-coherent cache-line hazards. | Software ABI evidence, not hardware IOMMU requirement. |
| Chipyard/TileLink and SiFive TileLink spec | high-quality community/company docs | Understanding TL-like A/D semantics and adapter risk. | The project port is "TL-like"; exact Ventus RTL is authoritative. |
| Accellera UVM and Verilator docs | primary/community verification docs | Verification reuse patterns and current IMC-free C++ TB path. | Phase A is directed tests + assertions + scoreboard before full UVM; cocotb is retired for this harness. |

## Local Authority Ranking

1. `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md`.
2. Server RTL facts under `designs/gpgpu_chiplets/rtl/gpgpu` and `rtl/dram`.
3. `.claude/references/*`, `.claude/schemas/*`, and tool reports.
4. This curated wiki expansion.
5. External source URLs listed above.

When a conflict appears, prefer the local project authority for project boundaries and prefer the official external standard for protocol vocabulary. Record unresolved conflicts in `designs/gpgpu_chiplets/arch_spec` instead of silently choosing.
