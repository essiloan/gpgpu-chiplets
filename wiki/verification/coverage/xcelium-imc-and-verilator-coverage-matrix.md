---
title: Xcelium IMC and Verilator Coverage Matrix
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness coverage engine matrix
source_links:
  - "local:.claude/skills/bb-collect-coverage/SKILL.md"
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "url:https://verilator.org/guide/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/coverage, concept/xcelium, concept/verilator]
confidence: high
---

# Xcelium IMC and Verilator Coverage Matrix

## Matrix

| situation | path | result |
|---|---|---|
| Xcelium and IMC available | `xrun -coverage all` -> `cov_work` -> IMC reports. | Full SV path with functional and code coverage. |
| Xcelium available but IMC absent | `cov_work` exists but code coverage cannot be parsed by current harness. | fail-closed or switch to Verilator. |
| Verilator supports RTL | C++ TB -> `coverage.dat` -> `verilator_coverage`. | current IMC-free real code coverage path. |
| Verilator rejects RTL | unsupported construct or build failure. | use Xcelium+IMC if available or escalate. |
| functional-only stdout | `Coverage: NN %` but no code coverage. | not enough for signoff. |

## Selection Rule

Use Xcelium+IMC when full SystemVerilog capability and IMC are available. On the current Chiplet_Server state, use Verilator+C++ for modules that fit the synthesizable subset so line/branch/toggle are real parsed values.

## Do Not Do

- Do not claim Xcelium TCL text coverage unless a local command proves the report exists.
- Do not parse proprietary binary coverage databases with unverified assumptions.
- Do not fill `code_coverage` with estimated values.
- Do not waive IMC absence silently.

## Reporting

The report must say which engine produced each metric. If a metric is unavailable, mark the report invalid or route to escalation rather than using a placeholder.

