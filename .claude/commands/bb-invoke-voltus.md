---
description: Run Innovus rail-analysis power/IR evidence or Voltus upgrade path.
argument-hint: <power arguments>
---

Run the `bb-invoke-voltus` skill (definition: `.claude/skills/bb-invoke-voltus/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Before any Bash/tool execution, source `.claude/scripts/cadence_env.sh`. If a fallback validation uses Icarus Verilog or Verilator, show the `/home/s8/.local/bin/...` entry path.

Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
