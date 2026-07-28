# Local Learning Mode Architecture

Status: reviewed
Last updated: 2026-07-09
Scope: `cadence_harness` on `/home/s8/Babel`.

## Summary

The active learning mode is local-first and deterministic. It keeps Claude Code runtime/config assets under `.claude/`, durable reusable engineering knowledge under `wiki/`, and generated indexes/caches under `.claude/run_artifacts/knowledge_*`.

No external retrieval capability is added by this layer.

## Surfaces

| Surface | Path | Role |
|---|---|---|
| Taxonomy and policy | `.claude/references/knowledge_*.md` | Source quality, wiki roots, type/status/tag vocabulary. |
| Source registry | `.claude/references/source_registry.yaml` | Local source records for uploaded notes, local PDFs, tool/PDK facts. |
| Synonyms | `.claude/references/synonyms.yaml` | Keyword expansion for local search. |
| Wiki entries | `wiki/**.md` | Durable, reusable, agent-readable knowledge. |
| PDF text cache | `.claude/run_artifacts/knowledge_cache/pdf_text/*.txt` | Rebuildable local search cache for PDFs. |
| Catalog JSON/Markdown | `.claude/run_artifacts/knowledge_index/catalog.json`, `wiki/_catalog.md` | Rebuildable generated inventory. |
| Search skill | `.claude/skills/bb-search-knowledge/` | Unified local-only search. |
| Capture skill | `.claude/skills/bb-capture-lesson/` | Write-back: distil one reusable stage lesson into `wiki/lessons/<stage>/`, validate frontmatter, rebuild catalog. |
| Stage lessons | `wiki/lessons/<stage>/` | Reusable lessons captured from runs (architecture/rtl/verification/synthesis/pd) — the loop-closing surface. |

## Closed-Loop Write-Back

The learning mode is a closed loop, not read-only. After every pipeline stage the producing
agent must either capture at least one reusable lesson into `wiki/lessons/<stage>/` (via
`/bb-capture-lesson`) or explicitly decline with a reason. Enforcement is two-layered:

1. **Gate predicate** `lesson_captured` in `gate_runner.py` (rtl/test/synth/pd) — checks the
   stage artifact carries a non-empty `lessons[]` (paths into `wiki/lessons/`) OR a justified
   `lessons_declined.reason`. Shape-only; file-reality is guaranteed by the capture skill.
2. **Hard-block hook** `bb-hook-handoff-lesson-check.sh` (PreToolUse/Write|Edit on
   `.handoff/ready-for-*.md` / `signoff.md`) — covers **all 5 stages including bba-architect**
   (which has no gate) and is branch-independent, so it bites on `master` where the
   commit-quality-gate hook is a `feature/*|dev/*` no-op.

Captured entries use `type: lesson-note`, are fail-closed frontmatter-validated, are auto-indexed
by `build_knowledge_catalog.py` and auto-retrievable via `search_knowledge.py --category lessons`
(both glob `wiki/**/*.md`, so no registration is needed). The optional `lessons[]` /
`lessons_declined` fields live on `rtl_artifact` / `test_report` / `synth_report` / `pd_report` /
`mas` schemas.

## Maintenance Commands

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/maintain_knowledge_architecture.py --root . --check
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_source_registry.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/normalize_wiki_frontmatter.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/extract_pdf_text.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/search_knowledge.py --root . --query "HIPI CPIF"
```

## Current Local Knowledge Uploads

- wiki/protocols/chiplet/hipi-protocol.md copied from D:\obsidian-notes\Research\Chiplet\Agent workflow\doc4agent\hipi-protocol.md.
- wiki/design-patterns/gpgpu/ventus-gpgpu.md copied from D:\obsidian-notes\Research\Chiplet\Agent workflow\doc4agent\ventus-gpgpu.md.

## Removed Superseded Wiki Materials

The previous HIPI PDF suite, HIPI summary note, HIPI agent-reference filename, and legacy Ventus CBB note were removed from wiki/ on 2026-07-09 before uploading the current doc4agent Markdown entries. Generated PDF text caches derived from the removed HIPI PDFs were also purged because they are rebuildable search artifacts, not source-of-truth.
