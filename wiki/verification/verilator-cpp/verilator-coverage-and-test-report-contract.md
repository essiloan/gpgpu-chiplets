---
title: Verilator Coverage and Test Report Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness Verilator coverage
source_links:
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "url:https://verilator.org/guide/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/coverage, concept/verilator]
confidence: high
---

# Verilator Coverage and Test Report Contract

## Decision

Verilator coverage is accepted as the current IMC-free code coverage path only when the run produces parsed real values for line, branch and toggle coverage. A run that only prints functional coverage is not enough for `ready-for-synth`.

## Evidence Chain

```text
RTL file_list + C++ TB
  -> verilator --cc --exe --build --coverage
  -> obj_dir/V<top>
  -> coverage.dat
  -> verilator_coverage coverage.dat
  -> test_report.json
```

Every arrow must leave a log or artifact path in the final report.

## Required `test_report.json` Fields

| field | requirement |
|---|---|
| `sim_engine` | `verilator`. |
| `functional_coverage` | parsed from TB stdout and cross-checked against the plan. |
| `code_coverage.line` | real value from `verilator_coverage`. |
| `code_coverage.branch` | real value from `verilator_coverage`. |
| `code_coverage.toggle` | real value from `verilator_coverage`. |
| `tests[]` | each entry has name, status and log. |
| `inputs[]` | hashes or paths for RTL artifact, MAS and TB. |

## Fail-Closed Cases

| condition | result |
|---|---|
| no `coverage.dat` | invalid report. |
| `verilator_coverage` missing | invalid report. |
| line/branch/toggle parse missing | invalid report. |
| TB prints `SMOKE RUN` without checkers | no signoff. |
| code coverage below target | add tests or explain unreachable architecture issue. |

## Thresholds

| metric | gate |
|---|---:|
| functional | 100% |
| line | 100% |
| branch | >= 95% |
| toggle | >= 90% |

Branch and toggle thresholds below 100% are allowed only as the project gate definition. Specific uncovered bins still require review when they correspond to P0 features.

## Report Interpretation

- Line coverage says RTL statements were executed, not that behavior was correct.
- Branch coverage can miss error and defensive paths; negative tests are required.
- Toggle coverage is sensitive to uninitialized or constant configuration fields; MAS should identify intended constants.
- Functional coverage remains the requirement-level closure metric.

