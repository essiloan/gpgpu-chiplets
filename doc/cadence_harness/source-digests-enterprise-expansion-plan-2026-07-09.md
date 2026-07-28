---
title: "Source Digests Enterprise Expansion Plan 2026-07-09"
type: agent-knowledge-note
status: reviewed
scope: "Babel/cadence_harness wiki/source-digests expansion"
source_links:
  - "local:/home/s8/Babel/wiki/source-digests/official/gpgpu-chiplet-authoritative-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/source-digests/official/enterprise-chiplet-architecture-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_source_policy.md"
  - "local:/home/s8/Babel/.claude/references/source_registry.yaml"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, synthesis, physical-design, signoff]
topic_tags: [area/chiplet, concept/provenance, concept/source-quality]
confidence: high
---

# Source Digests Enterprise Expansion Plan

## Objective

Expand root `wiki/source-digests` from two high-level official source maps into an enterprise-grade source governance layer. The added documents should classify source families, record applicability boundaries, connect topic-local source maps, and make external retrieval reusable by local harness search.

## Existing Baseline

| Existing file | Keep behavior |
|---|---|
| `wiki/source-digests/official/gpgpu-chiplet-authoritative-source-map-2026-07-09.md` | Preserve as the GPGPU/chiplet source family map. |
| `wiki/source-digests/official/enterprise-chiplet-architecture-source-map-2026-07-09.md` | Preserve as the enterprise architecture source map. |

## Added Coverage

| Directory | New purpose |
|---|---|
| `official/` | Source-governance policy plus company official Cadence/TSMC/AMD/NVIDIA routing. |
| `standards/` | Architecture, verification, protocol, memory, test, power, and physical exchange standards. |
| `open-source-eda/` | OpenROAD/ASAP7, Verilator/C++, SiliconCompiler/Hammer flow references. |
| `community/` | OpenTitan/lowRISC, PULP AXI/Chipyard TileLink, Linux DMA source families. |
| `academic/` | Roofline/MLPerf/TinyStories, chiplet/HIR, GPU SIMT programming-model context. |
| `local/` | Babel local authority, harness learning mode, and topic source-map rollup. |

## Design Rules

- Preserve existing source map meaning.
- Keep public external sources as source-routing evidence, not project requirements.
- Tie every digest back to local project authority where relevant.
- Avoid compliance claims unless local artifacts support them.
- Ensure each digest is findable via `bb-search-knowledge --category source-digests`.

## Validation Plan

1. Upload new Markdown files to `~/Babel/wiki/source-digests`.
2. Upload this plan to `~/Babel/doc/cadence_harness`.
3. Upload retrieval log to `~/Babel/retrieval_logs`.
4. Update `.claude/references/source_registry.yaml`.
5. Run front matter normalization and validation.
6. Rebuild `wiki/_catalog.md`.
7. Run representative search queries for standards, Cadence, OpenROAD, Verilator, local authority, DMA, SIMT, and performance-model source routing.

