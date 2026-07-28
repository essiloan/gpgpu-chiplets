---
description: Review PRD/ARCH/MAS consistency before downstream handoff.
argument-hint: <design-path>
---

Run the `bb-spec-review` skill (definition: `.claude/skills/bb-spec-review/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
