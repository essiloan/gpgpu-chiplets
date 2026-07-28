---
description: Create a structured harness issue/handoff.
argument-hint: <design-path> <label>
---

Run the `bb-create-issue` skill (definition: `.claude/skills/bb-create-issue/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
