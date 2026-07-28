---
title: Cadence Tools Enterprise Expansion Plan 2026-07-09
type: design-note
status: reviewed
scope: Babel/cadence_harness wiki/tools/cadence expansion planning
source_links:
  - "local:/home/s8/Babel/wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/.claude/references/cadence_flow_overview.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [documentation, cadence, tools]
topic_tags: [area/eda-tools, concept/documentation-plan, concept/cadence]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Tools Enterprise Expansion Plan 2026-07-09

## Objective

Increase `wiki/tools/cadence` from an empty directory shell into an enterprise-grade local learning surface for Cadence tool use in `cadence_harness`.

## Existing State

Remote audit on 2026-07-09 found:

- `wiki/tools/cadence` existed;
- subdirectories existed for Conformal, Genus, Innovus, JasperGold, Quantus/PhysVerify, Tempus, Voltus and Xcelium;
- Markdown count was `0`.

Therefore this pass adds documents only and does not rewrite existing Cadence tool wiki content.

## Document Set

| group | documents |
|---|---|
| Source governance | enterprise source map. |
| Cross-tool flow | stage map, render-run-parse contract, environment/license/version governance, standard artifact spine, evidence contract, MMMC/signoff map, failure taxonomy, upgrade path, local retrieval guide. |
| Tool contracts | Genus, Innovus, Xcelium, IMC/cov_work, Conformal, JasperGold, Tempus/Innovus timing, Quantus/QRC, PhysVerify/Pegasus boundary, Voltus/Innovus rail-analysis. |

## Design Principles

- Local runnable facts override public product pages.
- Official Cadence pages establish role, not server availability.
- Missing standalone tools are documented as upgrade paths.
- Every tool page names canonical inputs, outputs and blocking evidence.
- Research-flow limitations remain explicit.
- Existing `gpgpu_chiplets` architecture guardrails remain unchanged.

## Validation Plan

After upload:

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/normalize_wiki_frontmatter.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_source_registry.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
```

Then run targeted `bb-search-knowledge` queries for Genus, Innovus, Tempus fallback, Voltus rail-analysis, IMC missing, Conformal LEC and PhysVerify boundaries.

