---
title: Knowledge Source Provenance and Learning Mode Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:.claude/references/local_learning_mode_architecture.md"
  - "local:.claude/references/knowledge_source_policy.md"
  - "local:.claude/references/knowledge_taxonomy.md"
  - "local:wiki/source-digests/official/source-digest-governance-and-authority-policy-2026-07-09.md"
  - "local:wiki/source-digests/local/harness-knowledge-learning-mode-source-digest-2026-07-09.md"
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
topic_tags:
  - "area/eda-tools"
  - "concept/local-learning"
  - "concept/provenance"
  - "concept/source-quality"
  - "concept/glossary"
confidence: high
---

# Knowledge Source Provenance and Learning Mode Terms

This glossary explains the local learning-mode vocabulary used by the harness knowledge system. It helps agents maintain evidence discipline when adding or searching wiki notes.

## Provenance Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| local learning mode | local-first learning | Deterministic knowledge mode using `.claude`, `wiki`, registry, catalog and local search artifacts. | Active harness learning architecture on Chiplet_Server. | External live web retrieval. |
| source registry | registry | YAML inventory of durable sources and local notes. | `.claude/references/source_registry.yaml` records wiki/source provenance. | Generated catalog. |
| source digest | curated source summary | Source-family summary with authority class, use boundary and gaps. | `wiki/source-digests` and topic source maps route agents to evidence. | Full standard or official manual. |
| source quality | authority class | Metadata class such as primary, internal-derived, community or generated-cache. | Controls confidence and claim strength in notes. | Writing quality. |
| primary source | authoritative source | Original standard, official manual, source repo, design doc or measurement report. | Preferred for design-critical vocabulary and rules. | Popular tutorial. |
| internal-derived | local synthesis | Note derived from local project sources, harness inventory or curated synthesis. | Common class for wiki notes that combine local constraints with source links. | Uncited personal opinion. |
| generated-cache | reproducible index/cache | Artifact produced by scripts and rebuildable from sources. | Catalog and PDF text cache are searchable, not source authority. | Hand-authored evidence. |
| retrieval log | search trail | Record of queries, checked sources, included/rejected evidence and gaps. | Required when professional external retrieval matters. | Bibliography only. |
| frontmatter | YAML metadata | Top-of-file metadata used for validation and retrieval. | Required fields include title, type, status, confidence, source links and tags. | Body heading. |
| topic tag | controlled tag | Search/routing label for area, concept or status. | Helps local search and catalog filtering. | Free-form hashtag spam. |
| synonym expansion | keyword expansion | Search support mapping terms to aliases. | `.claude/references/synonyms.yaml` improves local search recall. | Glossary definition. |
| catalog | knowledge catalog | Generated inventory of Markdown entries and metadata. | Rebuilt after wiki changes for search/discoverability. | Source registry authority. |
| local link | `local:` link | Link to a project-local file path or note. | Must resolve after upload to Chiplet_Server. | External URL. |
| evidence chain | provenance chain | Link from claim to source, requirement, design note, test/report or analysis. | Required for design-critical conclusions. | Confidence label alone. |
| claim boundary | evidence limit | Explicit statement of what a note/source can and cannot prove. | Prevents source digests and glossary entries from overstating compliance or closure. | Lack of detail. |
| stale source | outdated evidence | Source whose version/date may no longer represent current behavior. | Tool, standard, PDK and project facts must be checked for freshness. | Low-quality source by default. |
| promoted source | curated durable source | Local or external source elevated into registry/wiki/catalog. | Should include reason, status and source quality. | Temporary search hit. |
| validation pass | metadata check pass | Result from wiki/registry/catalog validation scripts. | Confirms structure and links, not technical correctness. | Design review approval. |
| link check | path existence check | Check that local links resolve to existing files. | Useful after uploading wiki expansions. | Semantic citation validation. |
| non-drift rule | semantic preservation | Rule that refinements should not change the meaning of existing project constraints. | Important when expanding old wiki areas. | Freezing all future improvements. |

## Project Guardrails

- A generated catalog entry proves discoverability, not correctness.
- A source digest summarizes source authority; it is not a license to quote or redistribute restricted documents.
- When a term has both generic and local meanings, the local project meaning wins for harness actions.
- Validation scripts must be reported honestly, including failures and what they do not check.

## Read Next

| question | local note |
|---|---|
| How does local learning mode work? | `.claude/references/local_learning_mode_architecture.md` |
| What source classes are allowed? | `.claude/references/knowledge_source_policy.md` |
| What wiki types and tags exist? | `.claude/references/knowledge_taxonomy.md` |
| How are source digests governed? | `wiki/source-digests/official/source-digest-governance-and-authority-policy-2026-07-09.md` |
| What category source maps exist? | `wiki/source-digests/local/category-source-map-rollup-2026-07-09.md` |
