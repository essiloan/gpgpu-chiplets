---
title: Category Source Map Rollup 2026-07-09
type: source-digest
status: reviewed
scope: Babel/wiki topic-local source maps rollup
source_links:
  - "local:/home/s8/Babel/wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/design-patterns/source-digests/design-patterns-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/glossary/source-digests/glossary-authoritative-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/pdk/asap7/source-digests/asap7-authoritative-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/synthesis/source-digests/synthesis-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/digital-ic-design, concept/provenance, concept/source-map]
confidence: high
---

# Category Source Map Rollup

## Purpose

This rollup points agents to the topic-local source maps created during the enterprise wiki expansion. It prevents the root `wiki/source-digests` directory from becoming a duplicate of every topic note.

## Topic Source Maps

| Topic | Source map | Primary use |
|---|---|---|
| CBB | `wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md` | FIFO, arbiter, handshake, CDC, reset, RAM, pipeline block evidence. |
| Coding style | `wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md` | SystemVerilog style, lint, review and naming discipline. |
| Design patterns | `wiki/design-patterns/source-digests/design-patterns-enterprise-source-map-2026-07-09.md` | Chiplet/GPGPU/DMA/memory/security/RAS architecture patterns. |
| Glossary | `wiki/glossary/source-digests/glossary-authoritative-source-map-2026-07-09.md` | Controlled vocabulary and alias normalization. |
| Interfaces | `wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md` | Interface contracts, registers, interrupts, clock/reset, adapter boundaries. |
| ASAP7 PDK | `wiki/pdk/asap7/source-digests/asap7-authoritative-source-map-2026-07-09.md` | ASAP7 assets, corners, library/QRC/LEF/tech file limits. |
| Protocols | `wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md` | AXI, memory, DMA, chiplet and protocol evidence. |
| Synthesis | `wiki/synthesis/source-digests/synthesis-enterprise-source-map-2026-07-09.md` | Genus, SDC, constraints, timing/power/area and LEC evidence. |
| Cadence tools | `wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md` | Local Cadence product/toolchain source boundary. |
| Verification | `wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md` | Verilator/C++, Xcelium/SV/UVM, SVA, formal, CDC, coverage. |
| Physical design | `wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md` | Floorplan, PDN, MMMC, CTS, routing, extraction, STA, IR/EM, streamout. |

## Retrieval Rule

Start with this rollup when the question is "which topic source map already exists?" Then open the topic-local source map. Create a new root digest only when the source family cuts across several topics or defines source governance.

## Gap Categories

| Gap | Handling |
|---|---|
| A topic has no source map | Create `wiki/<topic>/source-digests/<topic>-enterprise-source-map-YYYY-MM-DD.md`. |
| A source spans multiple topics | Create a root digest in `wiki/source-digests/<source-class>/`. |
| A source is local-only evidence | Prefer `wiki/source-digests/local/`. |
| A source is a standard family | Prefer `wiki/source-digests/standards/`. |
| A source is an official company/product page | Prefer `wiki/source-digests/official/`. |
| A source is an open-source tool/flow | Prefer `wiki/source-digests/open-source-eda/` or `community/` depending on role. |

## Search Keywords

`source map rollup`, `topic-local source map`, `CBB source map`, `protocols source map`, `verification source map`, `physical design source map`, `Cadence source map`.

