---
title: IMC Coverage and Xcelium cov_work Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness IMC coverage collection status
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-collect-coverage/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-collect-coverage/references/imc_coverage_format.md"
  - "local:/home/s8/Babel/doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "https://www.cadence.com/en_US/home/training/all-courses/86225.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/vmanager-ds.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, coverage]
topic_tags: [area/eda-tools, area/verification, concept/coverage, concept/imc]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# IMC Coverage and Xcelium cov_work Contract

## Role

`cov_work/` is coverage data produced by Xcelium. IMC is the intended Cadence coverage report path for this harness, but the current `Chiplet_Server` probe did not find `imc`.

## Current Server Policy

| condition | policy |
|---|---|
| Xcelium generated `cov_work/` | Record that coverage data exists. |
| IMC missing | `bb-collect-coverage` returns `IMC_NOT_FOUND` and fails closed. |
| Coverage JSON absent | Test gate cannot claim coverage closure. |
| Verilator fallback selected by a separate flow | Treat as separate non-IMC evidence path, not as Xcelium coverage completion. |

## Evidence Required for Coverage Closure

- simulator log;
- coverage database path;
- coverage report native output;
- parsed line/branch/toggle/functional metrics;
- target threshold comparison;
- uncovered bins or documented unreachable coverage items;
- `test_report.json` satisfying the harness schema.

## Common Mistakes

- Treating `cov_work/` presence as 100% coverage.
- Treating missing IMC as zero uncovered bins.
- Mixing Xcelium coverage and Verilator coverage percentages without naming engines.
- Omitting branch/toggle floors and reporting only line coverage.

## Upgrade Checklist

When IMC becomes available:

- update `cadence_tool_versions.md`;
- smoke-test `imc -version`;
- run a small `cov_work/` fixture through `bb-collect-coverage`;
- validate parser output against `test_report.schema.json`;
- update this page from "missing" to "current" only after evidence exists.

