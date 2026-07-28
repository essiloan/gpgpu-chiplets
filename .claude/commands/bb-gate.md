---
description: Run the unified quality gate for rtl/test/synth/pd artifacts.
argument-hint: <rtl|test|synth|pd> <artifact.json>
---

Run the `bb-gate` skill (definition: `.claude/skills/bb-gate/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
