---
description: Generate SystemVerilog/UVM (engine=xcelium) or C++ (engine=verilator) testbench artifacts.
argument-hint: <design-path> [engine=verilator|xcelium]
---

Run the `bb-generate-tb` skill (definition: `.claude/skills/bb-generate-tb/SKILL.md`) with `$ARGUMENTS` as the user-supplied task context.
Before any Bash/tool execution, source `.claude/scripts/cadence_env.sh`. If a fallback validation uses Icarus Verilog or Verilator, show the `/home/s8/.local/bin/...` entry path.

`engine` selects the TB language: `xcelium` (default, `tb/*.sv` SystemVerilog/UVM, `xrun -lint` precheck) or `verilator` (`tb/tb_<top>.cpp`, the IMC-free real-coverage path consumed by `bb-invoke-verilator`; structural + `slang` advisory precheck). cocotb is retired for this harness and must not be selected for new TB generation.

Use the skill contract as the source of truth for required inputs, generated artifacts, pass/fail fields, and parser behavior. Report the exact artifact paths and validation result back to the user.
