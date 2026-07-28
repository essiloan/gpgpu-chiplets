---
description: Run bba-guru-verification on a ready-for-verification handoff. RTL + verif_plan_seed -> functional/code coverage evidence (Xcelium+IMC or Verilator+C++ when IMC is absent).
argument-hint: <design-path-or-issue-number>
---

Spawn the `bba-guru-verification` sub-agent (definition: `.claude/agents/bba-guru-verification.md`).

Expected `$ARGUMENTS`: a `designs/<name>` path, or an issue number carrying the
`ready-for-verification` label. The agent builds SystemVerilog/UVM or Verilator C++ testbenches, runs **Xcelium (xrun)** with
`-coverage all` when IMC is available, otherwise uses **Verilator + C++** for real line/branch/toggle coverage, optionally proves SVA with **JasperGold**, and drives
coverage to functional 100 / line 100 / branch≥95 / toggle≥90 before opening `ready-for-synth`.

Note: verification must close all 4 coverage axes to 100% before synthesis can start.

On failure: report; do NOT auto-retry. Suggest `/bb-list-issues`.
