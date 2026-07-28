---
description: Capture one reusable stage lesson into wiki/lessons/ (local learning write-back).
argument-hint: <stage> <design> <kind> <title> [--body-file <path>] [--source-artifact <path>]
---

Run the `bb-capture-lesson` skill (definition: `.claude/skills/bb-capture-lesson/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Use the skill contract as the source of truth for required inputs, the captured artifact path, and the frontmatter-validation / catalog-rebuild result. Report the exact `path` returned and remind the caller to record it (plus title/kind/stage) into the producing stage artifact's `lessons[]`.
