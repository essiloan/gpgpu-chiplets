---
title: Enterprise Chiplet Architecture Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets enterprise architecture
source_links:
  - "https://www.iso.org/standard/50508.html"
  - "https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "https://csrc.nist.gov/publications/detail/sp/800-160/vol-1-rev-1/final"
  - "https://csrc.nist.gov/publications/detail/sp/800-193/final"
  - "https://www.khronos.org/opencl/"
  - "https://mlcommons.org/benchmarks/inference/"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/digital-ic-design, area/eda-tools, concept/provenance]
confidence: high
---

# Enterprise Chiplet Architecture Source Map

## Ranking

| Rank | Source family | Use in this wiki package |
|---|---|---|
| P0 local authority | `idea/gpgpu-chiplets.md`, local RTL, local harness references | Project boundary, banned features, frozen RTL, flow constraints. |
| P1 standards/agencies | ISO/IEC/IEEE 42010, NASA SE Handbook, NIST SP 800-160/193, Khronos OpenCL, IEEE 1838, Accellera | Architecture governance, requirements, security, runtime, DFT and verification vocabulary. |
| P1 company official | Cadence, TSMC, AMD official architecture/platform pages | 3D-IC, chiplet/HBM, EDA flow and enterprise accelerator context. |
| P2 high-quality open hardware/software | OpenTitan, lowRISC style, Linux kernel DMA API, PULP AXI, OpenPiton, Verilator | Practical patterns and implementation discipline. |
| P3 papers/benchmarks | Roofline, MLPerf, TinyStories | Performance model and workload reporting discipline. |

## Non-Substitution Rule

External architecture sources may strengthen the local wiki, but they do not override project-specific decisions:

- HIPI is the only D2D protocol.
- The compute core is a frozen local GPGPU RTL tree.
- DRAM_AXI_VIP is a Phase A model, not product DRAM.
- Phase A is non-coherent and software-managed.
- ASAP7 no-tapeout reports are project deliverables, not product signoff.

## Recommended Citation Use

Use external sources for:

- viewpoint and traceability method;
- vocabulary and review checklist;
- comparison against enterprise accelerator practice;
- architecture risk identification;
- verification and physical handoff evidence expectations.

Do not use them for:

- exact RTL port facts unless local files confirm;
- Cadence command behavior unless local tool reports confirm;
- foundry/package signoff claims;
- introducing non-HIPI D2D options.
