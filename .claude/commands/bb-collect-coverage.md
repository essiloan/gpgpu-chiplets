---
description: Collect Xcelium/IMC coverage evidence when IMC is available.
argument-hint: <cov_work-or-design-path>
---

Run the `bb-collect-coverage` skill (definition: `.claude/skills/bb-collect-coverage/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Before any Bash/tool execution, source `.claude/scripts/cadence_env.sh`. If a fallback validation uses Icarus Verilog or Verilator, show the `/home/s8/.local/bin/...` entry path.

Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
