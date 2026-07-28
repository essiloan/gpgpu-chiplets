---
title: Wiki Local Knowledge Taxonomy
type: index
status: reviewed
scope: Babel/cadence_harness
source_links: [.claude/references/knowledge_taxonomy.md]
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/digital-ic-design, area/eda-tools]
confidence: high
---

# Wiki Local Knowledge Taxonomy

This file mirrors the active taxonomy in `.claude/references/knowledge_taxonomy.md` for fast local browsing.

Use these roots for new durable knowledge:

- `cbb/`: reusable RTL/common building blocks.
- `protocols/`: bus, serial, memory, and chiplet protocol notes.
- `interfaces/`: reusable interface contracts.
- `verification/`: simulation, coverage, formal, CDC/RDC, lint patterns.
- `synthesis/`: SDC and logic-synthesis knowledge.
- `physical-design/`: floorplan, PDN, MMMC, CTS, route, extraction, signoff.
- `pdk/asap7/`: local ASAP7 notes.
- `tools/cadence/`: local Cadence tool usage and report interpretation.
- `design-patterns/`: GPGPU, chiplet, NoC, DMA, cache/memory, AI accelerator patterns.
- `codingstyle/`: SystemVerilog style and review conventions.
- `glossary/`: terms and acronyms.
- `source-digests/`: curated summaries of local sources.
- `lessons/`: reusable lessons captured from pipeline runs — the write-back half of the learning loop (`/bb-capture-lesson`, enforced at the gate + handoff hook). Kinds: reuse-promotion, pitfall, pattern, tool-recipe.
