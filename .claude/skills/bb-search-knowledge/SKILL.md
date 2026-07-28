---
name: bb-search-knowledge
description: "Unified local-only search over Babel wiki, .claude references, skill references, and generated PDF text cache. No WebSearch, MCP, network, embedding, or external retrieval."
user-invocable: true
---

# bb-search-knowledge

## Responsibilities

Search the local learning surface for Cadence full-flow design work:

- `wiki/**/*.md`
- `.claude/references/*.md`
- `.claude/skills/*/references/*.md`
- `.claude/run_artifacts/knowledge_cache/pdf_text/*.txt`

This skill is **local-only**. It must not call WebSearch, WebFetch, MCP, curl, wget, browsers, external APIs, or embedding/vector services.

## Input Args

| arg | type | required | default | description |
|---|---|---:|---|---|
| query | string | yes | - | Keyword query. Synonyms are expanded from `.claude/references/synonyms.yaml`. |
| category | string | no | - | Optional path/category filter, e.g. `protocols`, `gpgpu`, `physical-design`, `cadence`. |
| max_results | int | no | 20 | Maximum matches. |

## Execution

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/search_knowledge.py \
  --root . --query "<query>" [--category "<category>"] --max-results <N>
```

## Output Contract

| field | description |
|---|---|
| `valid` | Always true if the search command ran. |
| `query` | Original query. |
| `expanded_terms` | Query terms plus local synonym expansions. |
| `count` | Total number of local matches before truncation. |
| `matches[]` | `path`, `title`, `type`, `score`, `matched_terms`, `snippet`. |

## Required Local Knowledge Maintenance

Before relying on PDF protocol content, rebuild the local PDF text cache when PDFs changed:

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/extract_pdf_text.py --root .
```

Regenerate the catalog after adding or editing durable wiki/reference notes:

```bash
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
```

## Resources

- `.claude/scripts/knowledge/search_knowledge.py`
- `.claude/scripts/knowledge/build_knowledge_catalog.py`
- `.claude/scripts/knowledge/extract_pdf_text.py`
- `.claude/references/knowledge_source_policy.md`
- `.claude/references/knowledge_taxonomy.md`
- `.claude/references/synonyms.yaml`
- `.claude/schemas/wiki_entry.schema.json`
- `.claude/schemas/knowledge_catalog.schema.json`
