---
title: Glossary Taxonomy and Usage Contract
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/glossary/source-digests/glossary-authoritative-source-map-2026-07-09.md"
  - "local:wiki/_taxonomy.md"
  - "local:.claude/references/knowledge_source_policy.md"
  - "local:wiki/source-digests/local/category-source-map-rollup-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/digital-ic-design, concept/glossary, concept/agent-workflow, status/design-relevant]
confidence: high
---

# Glossary Taxonomy and Usage Contract

This note defines how agents should use `wiki/glossary`. The glossary is a controlled vocabulary for retrieval, review and design discussion. It is not a protocol specification, style guide or implementation waiver.

## Coverage Model

`wiki/glossary` is organized as a domain router for the whole wiki. A glossary note should answer "what does this term mean here, what should I not infer, and where do I read the binding contract?" It should not duplicate full protocol specifications, tool manuals, coding standards, or physical-design checklists.

| layer | glossary role | binding source |
|---|---|---|
| Architecture and requirements | Normalize terms for context, ConOps, gates, views, risks and traceability. | `wiki/design-patterns/`, `wiki/interfaces/schema/`, `wiki/verification/testbench-patterns/` |
| Protocol and interface | Disambiguate HIPI, AXI, TL-like, valid-ready, register, interrupt and debug terms. | `wiki/protocols/`, `wiki/interfaces/` |
| RTL and coding style | Route to CBB, synthesizable SystemVerilog, lint and review vocabulary. | `wiki/cbb/`, `wiki/codingstyle/` |
| Verification | Route to UVM/SVA, Verilator+C++, formal, lint, coverage and scoreboard terms. | `wiki/verification/`, `wiki/tools/cadence/xcelium/`, `wiki/tools/cadence/jaspergold/` |
| Implementation and signoff | Normalize synthesis, PDK, physical-design, STA, power, extraction, ECO and Cadence tool terms. | `wiki/synthesis/`, `wiki/pdk/asap7/`, `wiki/physical-design/`, `wiki/tools/cadence/` |
| Evidence and learning mode | Normalize source quality, registry, catalog, retrieval and claim-control terms. | `.claude/references/`, `wiki/source-digests/` |

## Agent Contract

| rule | required behavior |
|---|---|
| Prefer local project meaning | If a term has both generic and project-specific meanings, quote the local meaning first and then mention the general source family. |
| Preserve aliases | Keep common aliases such as CSR/register, CDC/clock-domain crossing, SiP/system-in-package and WFI/wavefront only when the alias is actually useful for retrieval. |
| Avoid compliance drift | Do not write "UCIe compliant", "AXI compliant", "UVM complete" or "signoff clean" from glossary content alone. |
| Link forward | Every glossary note should point to the most relevant local wiki notes for detailed architecture or implementation rules. |
| Flag uncertainty | Mark terms that depend on licensed specs, frozen third-party RTL, or tool-specific reports as "verify locally". |

## Canonical Term Pattern

Use this structure when adding or editing glossary entries:

| field | meaning |
|---|---|
| term | Canonical English term. |
| aliases | Acronyms, Chinese phrases or competing names. |
| definition | Short source-aligned definition. |
| project use | Meaning inside `gpgpu_chiplets` and the Cadence harness. |
| do not confuse with | Neighboring terms that are often incorrectly merged. |
| read next | Local wiki notes that carry the design contract. |

## Naming and Directory Policy

- Use lowercase kebab-case filenames.
- Keep one file per domain rather than one file per acronym until the domain note becomes too large.
- Put source maps under `glossary/source-digests/`.
- Put general navigation under `glossary/index/`.
- Do not place `.md` files directly in `wiki/glossary/`; use a domain subdirectory.

## Cross-Reference Priority

| need | preferred target |
|---|---|
| protocol rules | `wiki/protocols/` |
| reusable RTL primitive rules | `wiki/cbb/` |
| wrapper and register contracts | `wiki/interfaces/` |
| architecture decisions and trade-offs | `wiki/design-patterns/` |
| verification patterns | `wiki/verification/` |
| coding conventions | `wiki/codingstyle/` |
| synthesis constraints/QoR | `wiki/synthesis/` |
| physical implementation meaning | `wiki/physical-design/` |
| PDK/tool availability | `wiki/pdk/asap7/` and `wiki/tools/cadence/` |
| source provenance | `wiki/source-digests/` and `wiki/glossary/source-digests/` |

## Directory Coverage

| directory | primary role |
|---|---|
| `glossary/architecture/` | Architecture governance, system context, phase gates, partitioning, traffic and risk vocabulary. |
| `glossary/cadence-tools/` | Cadence tool, command, run-directory, report and license vocabulary. |
| `glossary/cdc-reset/` | Clock/reset, CDC/RDC, synchronizer, async FIFO and reset sequencing vocabulary. |
| `glossary/chiplet/` | Chiplet, SiP, die-to-die, package, sideband and multi-die DFT vocabulary. |
| `glossary/codingstyle/` | Synthesizable SystemVerilog, lint, waiver and code-review vocabulary. |
| `glossary/gpgpu/` | SIMT/GPGPU execution, programming model and workload vocabulary. |
| `glossary/interfaces/` | Interface schema, register map, interrupt, debug and command ABI vocabulary. |
| `glossary/isa/` | RISC-V, vector and CSR vocabulary around frozen-core integration. |
| `glossary/memory/` | DMA, non-coherent memory, cache, DRAM VIP and HBM-like vocabulary. |
| `glossary/pdk-asap7/` | ASAP7 PDK, library, view, corner, exchange format and license-boundary vocabulary. |
| `glossary/physical-signoff/` | STA, PDN, DFT, floorplan, routing, extraction, ECO and physical evidence vocabulary. |
| `glossary/power-performance/` | PPA, roofline, telemetry, thermal, SI/PI and throttling vocabulary. |
| `glossary/protocols/` | AXI, HIPI, protocol profiles, adapters, ordering and compliance-evidence vocabulary. |
| `glossary/requirements/` | Requirements, assumptions, acceptance criteria, traceability and evidence vocabulary. |
| `glossary/rtl/` | CBB, wrapper, adapter, microarchitecture and reusable primitive vocabulary. |
| `glossary/security-ras/` | Security, lifecycle, debug, telemetry, RAS and fault-containment vocabulary. |
| `glossary/source-digests/` | Source map and evidence policy for glossary terms. |
| `glossary/source-provenance/` | Learning-mode, source registry, source quality, catalog and validation vocabulary. |
| `glossary/synthesis/` | Synthesis, constraints, QoR, retiming, clock gating and LEC vocabulary. |
| `glossary/tools-flow/` | Generic EDA artifact, generated collateral, report, waiver and regression vocabulary. |
| `glossary/verification/` | UVM/SVA, Verilator+C++, formal, lint, coverage and scoreboard vocabulary. |

## Minimum Quality Bar

- A glossary entry must be specific enough for search.
- A design-critical term must include at least one local design implication.
- A term should not restate marketing language from a vendor page.
- A term should not hide when a definition is borrowed from another domain.
- A term should not create a new project policy unless the policy is also present in the relevant design note.

## Agent Query Examples

| query | expected glossary landing |
|---|---|
| `AXI outstanding ID ordering backpressure` | `glossary/protocols/axi-valid-ready-memory-map-terms.md` |
| `HIPI PAIF CPIF profile compliance adapter` | `glossary/protocols/hipi-profile-adapter-compliance-terms.md` |
| `async reset release synchronizer RDC` | `glossary/cdc-reset/clock-reset-cdc-rdc-terms.md` |
| `SIMT wavefront warp workgroup` | `glossary/gpgpu/gpgpu-execution-and-programming-model-terms.md` |
| `SystemRDL W1C sticky interrupt doorbell ABI` | `glossary/interfaces/interface-register-interrupt-debug-terms.md` |
| `Genus SDC QoR LEC retiming clock gating` | `glossary/synthesis/synthesis-constraint-qor-lec-terms.md` |
| `ASAP7 LEF LIB QRC ADN license corner` | `glossary/pdk-asap7/asap7-pdk-library-corner-exchange-terms.md` |
| `setup hold MCMM SDC SPEF` | `glossary/physical-signoff/sta-power-pdn-dft-package-terms.md` |
| `floorplan pin placement CTS route extraction ECO` | `glossary/physical-signoff/floorplan-route-extraction-eco-terms.md` |
| `UVM scoreboard SVA coverage` | `glossary/verification/uvm-sva-coverage-and-scoreboard-terms.md` |
| `Verilator C++ cocotb retired formal lint test_report` | `glossary/verification/verilator-cpp-formal-lint-coverage-terms.md` |
| `source registry catalog source quality local learning` | `glossary/source-provenance/knowledge-source-provenance-learning-mode-terms.md` |

## Maintenance Checklist

- Run wiki frontmatter validation after adding or moving glossary notes.
- Add each durable glossary note to `.claude/references/source_registry.yaml`.
- Rebuild `wiki/_catalog.md` after glossary expansion.
- Search for duplicate terms before creating a new file.
- If a term becomes a design rule, promote it to the relevant `wiki/design-patterns`, `wiki/protocols`, `wiki/cbb` or `wiki/interfaces` note.
