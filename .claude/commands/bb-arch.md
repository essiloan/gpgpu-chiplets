---
description: Generate or revise architecture specification from PRD/design context.
argument-hint: <design-path>
---

Run the `bb-arch` skill (definition: `.claude/skills/bb-arch/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
