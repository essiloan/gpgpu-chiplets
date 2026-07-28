---
title: Glossary Authoritative Source Map 2026-07-09
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://docs.riscv.org/reference/isa/unpriv/unpriv-index.html"
  - "url:https://github.com/riscv/riscv-isa-manual"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
  - "url:https://rocm.docs.amd.com/projects/HIP/en/latest/understand/programming_model.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://openroad.readthedocs.io/en/latest/main/src/sta/README.html"
  - "url:https://github.com/The-OpenROAD-Project/asap7"
  - "local:wiki/source-digests/local/category-source-map-rollup-2026-07-09.md"
  - "local:wiki/source-digests/local/harness-knowledge-learning-mode-source-digest-2026-07-09.md"
  - "local:wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
  - "local:wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:wiki/synthesis/source-digests/synthesis-enterprise-source-map-2026-07-09.md"
  - "local:wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
  - "local:wiki/pdk/asap7/source-digests/asap7-authoritative-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "area/verification"
  - "area/physical-design"
  - "concept/glossary"
  - "concept/provenance"
confidence: high
---

# Glossary Authoritative Source Map 2026-07-09

This source map defines the evidence families used by `wiki/glossary`. It is a routing document, not a replacement for the standards or project design notes.

## Source Classes

| source family | authority class | glossary use | boundary |
|---|---|---|---|
| UCIe Consortium specifications | primary public specification family | Chiplet, SiP, die-to-die, sideband, manageability and DFx terminology. | The local project uses HIPI, not UCIe. UCIe terms are reference vocabulary only unless a design note explicitly adopts them. |
| Arm AMBA specifications | primary vendor architecture specification family | AXI, AXI4-Lite, channel, transaction, burst, ID, ordering and memory-map terminology. | Use public Arm material for vocabulary; detailed protocol compliance still follows the local AXI contract notes and any licensed spec held by the project. |
| RISC-V ISA manuals | primary ISA specification family | Instruction set, extension, CSR, privilege and vector terminology relevant to Ventus-style GPGPU cores. | Do not infer frozen core behavior beyond the checked-in Ventus/local RTL and project notes. |
| NVIDIA CUDA Programming Guide and AMD ROCm HIP programming model | primary vendor programming documentation | SIMT, warp, block/grid, work-group, wavefront and memory-space vocabulary. | Vendor programming terminology is used to normalize concepts; it is not evidence that the local RTL implements CUDA or ROCm software compatibility. |
| IEEE 1800 SystemVerilog | primary language standard | RTL, assertions, coverage, interface, module/package and synthesizable-language vocabulary. | Coding policy uses the local `wiki/codingstyle` subset, not every legal SystemVerilog construct. |
| Accellera UVM and SystemRDL | primary methodology/language standards | UVM component, sequence, scoreboard, RAL, register model and register-description terms. | Phase A verification may be directed/assertion-heavy before full UVM; SystemRDL is a single-source pattern, not a mandatory tool unless adopted by a design note. |
| OpenTitan methodology, reggen, signoff and comportability docs | high-quality open silicon reference | Development-stage, reusable IP, register, lint, CDC/RDC, security and quality-gate vocabulary. | OpenTitan is not the target chip. Borrow methodology only when it maps to local constraints. |
| CHIPS Alliance Verible | high-quality open tool documentation | Lint, style rule, waiver and CI gate terms. | Verible findings are lint evidence, not complete synthesis or signoff evidence. |
| OpenROAD/OpenSTA and ASAP7 repository | high-quality open tool/PDK reference | STA, Liberty, SDC, SPEF, floorplan, CTS, route, PDN and ASAP7 vocabulary. | Cadence harness signoff must use local tool reports and local PDK facts when available. |
| PULP `common_cells` and Cummings CDC/FIFO paper | community/high-quality implementation references | Reusable RTL primitive, FIFO, synchronizer and CDC implementation terminology. | Community RTL patterns require local review, lint, CDC and formal checks before reuse. |
| Cadence local tool source maps | internal-derived/local tool authority | Xcelium, JasperGold, Genus, Innovus, Tempus, Quantus, Voltus, Pegasus, Conformal, run-directory and report terms. | Public Cadence pages do not prove local availability; use local inventory and run evidence. |
| Topic-local source maps | internal-derived source rollups | Category-specific authority boundaries for CBB, protocols, interfaces, synthesis, physical design, verification and tools. | A source map routes evidence; it does not replace the binding design note or tool report. |
| Verilator and open-source verification docs | high-quality open tool/project docs | Verilator+C++ testbench and IMC-free reporting vocabulary. | Local policy retires cocotb for new work; Verilator pass is not Cadence signoff. |
| ISO/IEEE/NIST architecture and systems sources | primary/high-quality standards and guidance | Stakeholder, concern, viewpoint, requirement, resilience and evidence vocabulary. | Use for governance vocabulary; local project notes define actual gates and constraints. |

## Inclusion Policy

- Include terms that already appear in `wiki/`, `.claude/skills`, `designs/gpgpu_chiplets`, CBB collateral, or Cadence harness reports.
- Prefer one canonical English term with Chinese explanation, then list aliases.
- Mark project-specific interpretation explicitly when the term is adapted to `gpgpu_chiplets`.
- Do not add legal or compliance claims unless the exact standard version and local evidence are present.
- Do not duplicate HIPI and Ventus full references; point glossary readers to the existing project wiki entries.

## Glossary Directory Plan

| directory | content |
|---|---|
| `glossary/index/` | Navigation, naming rules and usage contract for agents. |
| `glossary/architecture/` | Architecture governance, system context, partitioning, traffic, gates and risk terms. |
| `glossary/cadence-tools/` | Cadence toolchain, command, report, run-directory, license and escalation terms. |
| `glossary/chiplet/` | Chiplet package, die-to-die and multi-die integration terms. |
| `glossary/codingstyle/` | SystemVerilog style, lint, waiver and review terms. |
| `glossary/gpgpu/` | SIMT/GPGPU execution and programming model terms. |
| `glossary/isa/` | RISC-V/vector/CSR terms that affect wrapper assumptions. |
| `glossary/protocols/` | AXI, valid-ready, request/response and register bus terms. |
| `glossary/interfaces/` | Interface schema, register-map, interrupt, debug and command ABI terms. |
| `glossary/memory/` | DMA, cache, consistency, memory hierarchy and HBM-like terms. |
| `glossary/cdc-reset/` | Clock, reset, CDC/RDC, synchronizer and FIFO terms. |
| `glossary/pdk-asap7/` | ASAP7 PDK, library view, corner, exchange format and licensing-boundary terms. |
| `glossary/power-performance/` | PPA, roofline, telemetry, thermal, SI/PI and throttling terms. |
| `glossary/rtl/` | CBB and microarchitecture implementation terms. |
| `glossary/verification/` | UVM, SVA, coverage, scoreboard and formal terms. |
| `glossary/physical-signoff/` | STA, PDN, DFT, package and physical implementation terms. |
| `glossary/security-ras/` | Lifecycle, debug, telemetry, RAS and fault-containment terms. |
| `glossary/requirements/` | Architecture governance, requirements and traceability terms. |
| `glossary/source-provenance/` | Learning mode, source registry, source quality, catalog and validation terms. |
| `glossary/synthesis/` | Synthesis, constraints, QoR, retiming, clock gating and LEC terms. |
| `glossary/tools-flow/` | Harness artifacts, generated collateral, reports and quality gates. |

## Validation Expectations

Each glossary note should answer four questions:

1. What does the term mean in authoritative source vocabulary?
2. What does it mean in this project?
3. What must not be inferred from the term?
4. Which local wiki notes or harness artifacts should an agent read next?

## Open Gaps

- Licensed JEDEC, Arm, Cadence and foundry documents may contain stricter terminology than public pages. Public glossary notes should not claim exact compliance with material that was not checked locally.
- HIPI protocol vocabulary is already captured in `wiki/protocols/chiplet/hipi-protocol.md`; this glossary only provides cross-domain navigation terms.
- Ventus-GPGPU terms are already represented in `wiki/design-patterns/gpgpu/ventus-gpgpu.md`; this glossary normalizes surrounding architecture vocabulary.
- Cadence and ASAP7 terms must be interpreted through local installation, license and run-report evidence; the glossary deliberately preserves current physical-flow blockers.
