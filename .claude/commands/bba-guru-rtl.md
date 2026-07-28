---
description: Run bba-guru-rtl on a ready-for-rtl handoff. MAS → SystemVerilog + file_list.f + rtl_artifact.json (cadence_harness).
argument-hint: <design-path-or-issue-number>
---

Spawn the `bba-guru-rtl` sub-agent (definition: `.claude/agents/bba-guru-rtl.md`).

Expected `$ARGUMENTS`: a `designs/<name>` path, or an issue number carrying the `ready-for-rtl`
label. The agent consumes the MAS, generates lint-clean SystemVerilog (JasperGold checklint / xrun
-lint), writes `rtl_artifact.json`, and ends with a `ready-for-verification` handoff pointing to
`/bba-guru-verification`.

On failure: report; do NOT auto-retry. Suggest `/bb-list-issues`.
