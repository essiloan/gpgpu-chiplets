# Local Knowledge Source Policy

Status: reviewed
Last updated: 2026-07-09
Scope: `/home/s8/Babel` local-only knowledge architecture for `cadence_harness`.

## Purpose

This policy governs how `cadence_harness` stores and reuses project knowledge without relying on external retrieval during core RTL-to-GDSII work. The default mode is deterministic local learning: knowledge is explicitly stored as version-controlled Markdown, JSON schema, source registry records, generated local catalogs, and reproducible run artifacts.

## Source Classes

| Class | Meaning | Allowed use | Required evidence |
|---|---|---|---|
| `primary` | Official standard, vendor manual, PDK repository/file, tool output, or local source file. | Canonical facts, constraints, signoff policy, protocol fields. | Exact path/URL, version/date, local evidence if runnable. |
| `high-quality-secondary` | Maintained project docs, style guides, textbooks, reviewed technical notes. | Design patterns, coding conventions, architecture background. | Source link and applicability boundary. |
| `internal-derived` | Agent/human synthesis from local files or uploaded notes. | Project working knowledge, search surface, reusable summaries. | Source links to local files and status/confidence. |
| `community` | Issue, forum, blog, slide, or discussion. | Debug leads and non-authoritative context. | Must not be sole evidence for signoff or tool behavior. |
| `generated-cache` | Catalogs, extracted PDF text, search result caches. | Search acceleration only. | Rebuild command and source path. |

## Local-Only Rule

This deployment does not add a WebSearch/MCP/external retrieval dependency. External sources may be represented only if they are already present as local files or curated notes. Core Cadence flow stages must use local tool reports, local PDK facts, local references, and checked-in wiki entries.

## Promotion Path

```text
local file / uploaded note / tool report
  -> source_registry record
  -> wiki topic/source digest with front matter
  -> generated catalog and search index
  -> optional canonical .claude/reference if it constrains harness behavior
```

Generated files under `.claude/run_artifacts/knowledge_*` are not source-of-truth. They can be deleted and rebuilt from `wiki/`, `.claude/references/`, skill references, and local PDFs.

## Guardrails

- Do not store secrets, license endpoints, private keys, or support portal raw content in wiki or source registry.
- Do not convert a community/debug hint into a signoff rule without primary evidence.
- Do not use generated PDF text cache as the only cited source; cite the original PDF or curated summary.
- Do not let search ranking override source quality. Primary/local verified material wins over high-scoring low-quality notes.
- Every long-lived wiki entry should carry front matter with `title`, `type`, `status`, `confidence`, `source_links`, `topic_tags`, `source_quality`, and `last_verified`.
