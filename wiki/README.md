---
title: Babel Local Knowledge Wiki
type: index
status: reviewed
scope: Babel/cadence_harness
source_links: [.claude/references/knowledge_taxonomy.md, .claude/references/knowledge_source_policy.md]
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/digital-ic-design, area/eda-tools, status/design-relevant]
confidence: high
---

# Babel Local Knowledge Wiki

This wiki is the local, deterministic learning surface for the Cadence Claude Code harness. It is intentionally offline-first: agents search and read local Markdown, curated local notes, local PDK/tool references, and generated local PDF text caches.

## Contract

- Canonical harness runtime/config remains under `.claude/`.
- Long-lived reusable engineering knowledge lives under `wiki/`.
- Generated search/catalog/PDF text caches live under `.claude/run_artifacts/knowledge_*` and can be rebuilt.
- Every long-lived wiki entry should carry front matter compatible with `.claude/schemas/wiki_entry.schema.json`.
- **Closed write-back loop**: each pipeline stage captures reusable lessons under `wiki/lessons/` via `/bb-capture-lesson` (enforced by the `lesson_captured` gate check + the `bb-hook-handoff-lesson-check` handoff hook across all 5 stages), so the wiki grows from every run. Retrieve them with `/bb-search-knowledge --category lessons`.

## Main Roots

See `wiki/_taxonomy.md` and `.claude/references/knowledge_taxonomy.md` for the controlled directory and tag vocabulary.

Regenerate the catalog:

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root . --write-md wiki/_catalog.md --write-json .claude/run_artifacts/knowledge_index/catalog.json
```
