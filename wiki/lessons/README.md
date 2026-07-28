---
title: "Stage Lessons (write-back)"
type: index
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:wiki/lessons/README.md"
source_quality: internal-derived
last_verified: 2026-07-11
flow_stages: [architecture, rtl, verification, synthesis, physical-design, signoff]
topic_tags: [area/digital-ic-design, area/eda-tools, concept/knowledge-management]
confidence: high
---

# Stage Lessons — the write-back half of the local learning loop

This directory holds **reusable lessons captured from real pipeline runs**. It is the
symmetric write-back to `bb-search-knowledge`: every `bba-*` stage that finishes must
either drop a distilled lesson here (via `/bb-capture-lesson`) or explicitly decline
with a reason. Later designs retrieve these entries with
`bb-search-knowledge --category lessons`, so the corpus grows smarter from each run.

## Layout

```
wiki/lessons/
├── architecture/    # bba-architect lessons (recorded in mas.json)
├── rtl/             # bba-guru-rtl lessons (recorded in rtl_artifact.json)
├── verification/    # bba-guru-verification lessons (recorded in test_report.json)
├── synthesis/       # bba-guru-synthesis lessons (recorded in synth_report.json)
└── pd/              # bba-guru-pd lessons (recorded in pd_report.json)
```

## Lesson kinds (`kind`)

| kind | when to capture |
|------|-----------------|
| `reuse-promotion` | A block invented for this design is generic enough to lift into `wiki/cbb/` for the next design. Records the promoted CBB + the interface contract. |
| `pitfall` | A bug/gotcha that cost real iterations (lint loop, CDC trap, timing regressor, DRC class). Records the symptom, root cause, and the fix that worked. |
| `pattern` | A structural design/verification pattern that reused across designs (FSM idiom, handshake structure, TB scaffolding). |
| `tool-recipe` | A non-obvious Cadence tool invocation/workaround (Genus flag, Innovus TCL recipe, JasperGold CDC waiver pattern) worth remembering. |

## Frontmatter contract (every entry)

```yaml
---
title: "<short searchable title>"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:<source-artifact>"          # e.g. local:designs/<name>/rtl_artifact.json
source_quality: internal-derived
last_verified: <YYYY-MM-DD>
flow_stages: [<stage>]                   # the capturing stage
topic_tags: [area/digital-ic-design, stage/<stage>]
confidence: medium                       # low | medium | high
# capture-specific keys:
design: <slug>
kind: reuse-promotion | pitfall | pattern | tool-recipe
stage: architecture | rtl | verification | synthesis | pd
captured_at: <UTC ISO8601>
correlation_id: <sha256 or NA>           # optional: failing-artifact dedup key
---
```

The body should be **distilled, not dumped** — a future agent must be able to read one
entry and act on it. Raw logs belong in the stage artifact, not here.

## Capture vs. decline (enforcement)

The `bb-gate` `lesson_captured` predicate (rtl/test/synth/pd) and the
`bb-hook-handoff-lesson-check` hook (all 5 stages, incl. architect) require, before
handoff, that the producing artifact carries **either**:

- a non-empty `lessons[]` whose entries each have a non-empty `path` pointing here, **or**
- a `lessons_declined: { reason: "<one concrete sentence>" }` justifying why this run
  produced nothing reusable.

A silent skip fails the gate and the hook blocks the handoff write. The decline path
exists so a genuinely trivial stage is not forced to emit noise — but the decision must
be explicit and auditable.

## Indexing

Entries are auto-indexed by `build_knowledge_catalog.py` and auto-searchable by
`search_knowledge.py` (both glob `wiki/**/*.md`). No registration is needed when a new
lesson is added — run `/bb-capture-lesson`, which writes the entry, validates the
frontmatter, and rebuilds the catalog in one shot.
