---
description: Run Verilator (OSS) sim + line/branch/toggle coverage — the IMC-free alternative to xcelium+IMC.
argument-hint: <file-list tb_cpp top_module design_name>
---

Run the `bb-invoke-verilator` skill (definition: `.claude/skills/bb-invoke-verilator/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Before any Bash/tool execution, source `.claude/scripts/cadence_env.sh` (it pins the native s8 Verilator binaries under `/home/s8/.local/bin`).

Use the skill contract as the source of truth for required inputs (RTL `file_list.f` + a C++ testbench `tb_cpp` + `top_module`), the C++ TB coverage-write convention, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
