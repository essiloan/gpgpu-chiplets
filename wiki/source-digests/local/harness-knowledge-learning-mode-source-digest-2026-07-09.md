---
title: Harness Knowledge Learning Mode Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness local learning mode
source_links:
  - "local:/home/s8/Babel/doc/cadence_harness/knowledge_architecture_audit.md"
  - "local:/home/s8/Babel/doc/cadence_harness/knowledge_learning_mode_development_analysis_2026-07-08.md"
  - "local:/home/s8/Babel/doc/cadence_harness/local-learning-mode-doc-requirements-2026-07-09.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_source_policy.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_taxonomy.md"
  - "local:/home/s8/Babel/.claude/scripts/knowledge/build_knowledge_catalog.py"
  - "local:/home/s8/Babel/.claude/scripts/knowledge/search_knowledge.py"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/eda-tools, concept/agent-workflow, concept/provenance, concept/local-learning]
confidence: high
---

# Harness Knowledge Learning Mode Source Digest

## Purpose

This digest summarizes the source architecture behind the local learning mode. The goal is to keep future document expansion aligned with the harness: local Markdown, source registry, validation scripts, generated catalog, and explicit source quality.

## Learning Mode Layers

| Layer | Source | Role | What it is not |
|---|---|---|---|
| Policy | `.claude/CLAUDE.md`, `.claude/references/knowledge_source_policy.md` | Agent behavior and evidence rules | Not a topic-specific design note. |
| Taxonomy | `.claude/references/knowledge_taxonomy.md` | Wiki roots, type names, status/confidence vocabulary | Not a complete catalog. |
| Registry | `.claude/references/source_registry.yaml` | Durable list of curated sources and notes | Not proof that every linked claim was validated at clause level. |
| Wiki | `wiki/**` | Searchable curated knowledge | Not automatically authoritative over local RTL/run reports. |
| Source digests | `wiki/source-digests/**` and topic-local `source-digests/` | Source family routing and applicability boundaries | Not a substitute for original documents. |
| Scripts | `.claude/scripts/knowledge/*.py` | Front matter validation, registry validation, catalog build, search | Not semantic validation of every technical claim. |
| Run artifacts | `.claude/run_artifacts/**` | Rebuildable caches and run evidence | Not hand-authored source of truth unless promoted. |

## Enterprise Expansion Implications

- New wiki material should be created as local, reviewable Markdown before it is used by agents.
- External retrieval should terminate in source digests, topic notes, or harness references, not in direct tool invocation changes.
- Generated files such as `_catalog.md` are rebuildable and should not be hand-edited.
- Query validation should demonstrate that new terms are findable through `search_knowledge.py`.
- Local source links should use stable repository paths and be checked for existence when possible.

## Where New Source-Derived Knowledge Should Go

| Knowledge kind | Preferred destination |
|---|---|
| Cross-domain source authority | `wiki/source-digests/` |
| Topic-specific source map | `wiki/<topic>/source-digests/` |
| Reusable protocol/interface/design content | `wiki/protocols/`, `wiki/interfaces/`, `wiki/design-patterns/` |
| Tool executable facts | `.claude/references/` or run reports |
| Human planning/reporting | `doc/cadence_harness/` |
| Retrieval trail | `retrieval_logs/` |
| Generated search cache | `.claude/run_artifacts/knowledge_index/` |

## Validation Commands

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/normalize_wiki_frontmatter.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_source_registry.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
```

## Drift Controls

- Do not duplicate a topic-local source map in root `wiki/source-digests`; root digests should roll up and classify.
- Do not cite generated catalog entries as primary evidence.
- Do not mark a digest `verified` unless clause-level or report-level checks were performed.
- Do not let source-digest content silently introduce new architecture options that the local idea document forbids.

## Search Keywords

`learning mode`, `source registry`, `knowledge taxonomy`, `frontmatter`, `catalog`, `local search`, `provenance`, `retrieval log`, `generated cache`.

