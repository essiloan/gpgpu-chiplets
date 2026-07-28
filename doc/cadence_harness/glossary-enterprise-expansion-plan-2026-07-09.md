---
title: Glossary Enterprise Expansion Plan 2026-07-09
type: design-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/glossary/source-digests/glossary-authoritative-source-map-2026-07-09.md"
  - "local:wiki/glossary/index/glossary-taxonomy-and-usage-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, synthesis, physical-design, signoff]
topic_tags: [area/digital-ic-design, concept/glossary, concept/agent-workflow, status/design-relevant]
confidence: high
---

# Glossary Enterprise Expansion and Refinement Plan 2026-07-09

## Objective

Maintain `wiki/glossary` as a source-traceable enterprise vocabulary layer for `gpgpu_chiplets` and the Cadence harness. The second refinement pass expands the glossary from the initial 14-note domain set into a full-wiki routing layer aligned with the current `wiki/` catalog, local source maps and learning-mode architecture.

## Design Direction

The glossary is organized by engineering domain rather than alphabetically. This keeps terms close to the design notes that use them and helps agents disambiguate overloaded terms such as block, domain, register, channel, model, profile, report and signoff.

The glossary remains a controlled vocabulary and retrieval entry point. It does not replace binding design notes, protocol contracts, coding-style rules, tool contracts, physical-design checklists or source digests.

## Delivered Structure

| directory | purpose |
|---|---|
| `wiki/glossary/source-digests/` | Authoritative source map and evidence policy for glossary terms. |
| `wiki/glossary/index/` | Usage contract and maintenance rules. |
| `wiki/glossary/architecture/` | Architecture governance, system context, partitioning, traffic, gates and risk vocabulary. |
| `wiki/glossary/cadence-tools/` | Cadence toolchain command, report, run-directory, license and escalation vocabulary. |
| `wiki/glossary/chiplet/` | Chiplet, SiP, package and die-to-die vocabulary. |
| `wiki/glossary/codingstyle/` | Synthesizable SystemVerilog style, lint, waiver and review vocabulary. |
| `wiki/glossary/gpgpu/` | GPGPU/SIMT execution and programming-model vocabulary. |
| `wiki/glossary/interfaces/` | Interface schema, register map, interrupt, debug and command ABI vocabulary. |
| `wiki/glossary/isa/` | RISC-V/vector/CSR vocabulary. |
| `wiki/glossary/protocols/` | AXI, valid-ready, HIPI profile, adapter and compliance-evidence vocabulary. |
| `wiki/glossary/memory/` | DMA, coherence, consistency and DRAM/HBM-like vocabulary. |
| `wiki/glossary/cdc-reset/` | CDC/RDC, reset and clock-gating vocabulary. |
| `wiki/glossary/pdk-asap7/` | ASAP7 PDK, library, view, corner, exchange format and licensing-boundary vocabulary. |
| `wiki/glossary/rtl/` | CBB, RTL and microarchitecture vocabulary. |
| `wiki/glossary/verification/` | UVM, SVA, Verilator+C++, coverage, scoreboard, lint and formal vocabulary. |
| `wiki/glossary/physical-signoff/` | STA, physical, PDN, DFT, package, floorplan, routing, extraction and ECO vocabulary. |
| `wiki/glossary/power-performance/` | PPA, roofline, telemetry, thermal, SI/PI and throttling vocabulary. |
| `wiki/glossary/security-ras/` | Security, RAS, telemetry, debug and lifecycle vocabulary. |
| `wiki/glossary/requirements/` | Requirements, viewpoints, phase gates and traceability vocabulary. |
| `wiki/glossary/source-provenance/` | Learning-mode, source registry, source quality, catalog and validation vocabulary. |
| `wiki/glossary/synthesis/` | Synthesis, constraints, QoR, retiming, clock gating and LEC vocabulary. |
| `wiki/glossary/tools-flow/` | EDA artifact, report, waiver and harness-output vocabulary. |

## Second-Pass Gap Closure

| gap observed in current wiki | refinement action |
|---|---|
| Design-patterns expanded into enterprise architecture, ConOps, partitioning, QoS, RAS, PPA and risk notes. | Added architecture and power-performance glossary entries. |
| Interfaces expanded into schemas, register maps, events, debug, security domains and command ABI. | Added interface/register/interrupt/debug glossary. |
| Protocols expanded beyond AXI into HIPI profile, PAIF/CPIF adapters, lifecycle and compliance evidence. | Added HIPI profile/adapter/compliance glossary. |
| Synthesis wiki now covers Genus, constraints, QoR, retiming, clock gating, handoff and LEC. | Added synthesis/constraint/QoR/LEC glossary. |
| ASAP7 wiki now covers asset inventory, LEF/LIB/QRC, corners, limitations and license blockers. | Added ASAP7 PDK/library/corner glossary. |
| Cadence tools wiki now covers stage ownership, tool contracts, run evidence, license/version governance and failure taxonomy. | Added Cadence toolchain glossary. |
| Verification wiki now explicitly retires cocotb and centers Verilator+C++ plus formal/lint/coverage evidence. | Added Verilator/C++/formal/lint glossary. |
| Source-digests wiki now governs authority, registry, catalog and learning-mode source quality. | Added source-provenance/learning-mode glossary. |

## Evidence Policy

- Primary standards and official vendor/project docs define baseline terminology.
- Local wiki entries define project-specific meaning.
- Community sources are used only for implementation background when local CBB notes already carry the project contract.
- Glossary entries must not create compliance claims.

## Validation Plan

1. Upload all glossary notes and this planning document to `Chiplet_Server:~/Babel`.
2. Update `.claude/references/source_registry.yaml`.
3. Run frontmatter normalization.
4. Run wiki frontmatter validation.
5. Run source registry validation.
6. Rebuild the knowledge catalog.
7. Test local retrieval queries across glossary domains.

## Follow-Up Candidates

- Add an acronym-only index generated from glossary tables if retrieval demand grows.
- Add bidirectional backlinks from high-use design notes to the glossary landing pages.
- Add a lightweight duplicate-term checker for glossary tables.
- Consider a generated term inventory if the glossary exceeds one note per active engineering subdomain.
