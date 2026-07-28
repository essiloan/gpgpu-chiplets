---
title: "Retrieval Log: Source Digests Enterprise Expansion 2026-07-09"
type: reading-log
status: reviewed
source_links:
  - "https://www.iso.org/standard/74393.html"
  - "https://csrc.nist.gov/publications/detail/sp/800-160/vol-1-rev-1/final"
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "https://www.accellera.org/downloads/standards/systemrdl"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/"
  - "https://verilator.org/guide/latest/"
  - "https://opentitan.org/book/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, synthesis, physical-design, signoff]
topic_tags: [concept/retrieval-log, concept/provenance, area/digital-ic-design]
confidence: high
---

# Retrieval Log: Source Digests Enterprise Expansion

## Task

Enrich `wiki/source-digests` with professional, comprehensive, enterprise-level source-family digests while preserving existing source-map content and Babel local project constraints.

## Date

2026-07-09

## Local Sources Checked

| Source | Status | Reason |
|---|---|---|
| `wiki/source-digests/official/gpgpu-chiplet-authoritative-source-map-2026-07-09.md` | used | Existing source-map boundary to preserve. |
| `wiki/source-digests/official/enterprise-chiplet-architecture-source-map-2026-07-09.md` | used | Existing enterprise source-map boundary to preserve. |
| `.claude/references/knowledge_source_policy.md` | used | Local source-quality classes and promotion path. |
| `.claude/references/knowledge_taxonomy.md` | used | Wiki root taxonomy and front matter expectations. |
| `.claude/references/source_registry.yaml` | used | Registry format and existing source records. |
| `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` | used | Local architecture constraints and non-substitution rules. |
| Topic-local source maps under `wiki/*/source-digests/` | used | Rollup target and duplication avoidance. |

## External Queries

- `ISO IEC IEEE 42010 architecture description official standard page`
- `NASA Systems Engineering Handbook official`
- `NIST SP 800-160 Volume 1 Revision 1 official`
- `NIST SP 800-193 Platform Firmware Resiliency official`
- `Arm AMBA AXI protocol specification IHI0022 official`
- `Accellera SystemRDL standard downloads official`
- `Accellera UVM IEEE 1800.2 standard downloads official`
- `Accellera IEEE 1801 UPF official`
- `IEEE 1838 2019 test access architecture official`
- `JEDEC HBM DRAM standard official JESD235`
- `Cadence Genus Innovus Tempus Quantus Voltus Pegasus official`
- `Cadence Xcelium JasperGold vManager Indago official`
- `Cadence Integrity 3D-IC TSMC 3DFabric official`
- `OpenROAD documentation OpenROAD-flow-scripts ASAP7 official`
- `Verilator official documentation SystemVerilog C++ testbench`
- `OpenTitan lowRISC Verilog coding style comportability official`
- `PULP platform AXI Chipyard TileLink documentation official`
- `Linux kernel DMA API HOWTO official`
- `AMD ROCm documentation NVIDIA CUDA programming guide OpenCL`
- `Roofline model Williams Waterman Patterson MLPerf TinyStories`
- `SiliconCompiler documentation Hammer VLSI documentation official`

## Sources Used

| Source | Type | Status | Use |
|---|---|---|---|
| ISO/IEC/IEEE 42010 official page | standard metadata | used | Architecture description governance. |
| NASA Systems Engineering Handbook | agency handbook | used | Requirements/V&V lifecycle framing. |
| NIST SP 800-160 Rev. 1 | agency publication | used | Systems security engineering vocabulary. |
| NIST SP 800-193 | agency publication | used | Platform resilience framing. |
| Arm AMBA AXI/ACE public specification pages | standard/specification source | used | AXI vocabulary and protocol source routing. |
| Accellera SystemRDL/UVM/PSS/UPF pages | standards organization | used | RTL, verification, register and power-intent source routing. |
| IEEE 1838 public record | standard record | used | Multi-die test access vocabulary. |
| JEDEC HBM public pages | standards organization | used | HBM terminology and gated-source warning. |
| Cadence public product pages | company official | used | Tool-family vocabulary for synthesis, implementation, signoff and verification. |
| TSMC 3DFabric | company official | used | 2.5D/3D packaging vocabulary. |
| AMD ROCm/Instinct and NVIDIA CUDA docs | company official | used | GPGPU programming model context only. |
| OpenROAD/OpenROAD-flow-scripts/ASAP7 | open-source EDA | used | Flow and ASAP7 ecosystem routing. |
| Verilator official guide/repository | open-source EDA | used | IMC-free C++ verification path routing. |
| OpenTitan/lowRISC | open hardware community | used | Style, comportability and quality guidance. |
| PULP AXI/Chipyard/Rocket Chip | open hardware community | used | Interconnect/adapter conceptual references. |
| Linux kernel DMA docs | official project docs | used | DMA address-space and non-coherent memory vocabulary. |
| Roofline/MLPerf/TinyStories | academic/benchmark | used | Performance-model and workload reporting context. |
| SiliconCompiler/Hammer | open-source flow docs | used | Flow orchestration architecture references. |

## Gaps and Caveats

- Full IEEE, Arm, JEDEC and other standards content may require licensed access; public pages are used as routing metadata and high-level availability evidence.
- Cadence public pages are not evidence of local server license availability or flow success.
- TSMC public pages are not evidence of foundry entitlement or package signoff.
- External GPGPU programming model sources do not imply CUDA, ROCm or OpenCL compatibility.
- OpenROAD/Verilator/OpenTitan/PULP/Chipyard sources are useful engineering references but do not replace Babel local constraints.

## Output

New root `wiki/source-digests` documents were prepared for `official/`, `standards/`, `open-source-eda/`, `community/`, `academic/`, and `local/`, plus this retrieval log and a human-readable expansion plan.

