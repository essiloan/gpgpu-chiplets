---
title: Verification Evidence Directory and Report Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness verification artifacts
source_links:
  - "local:.claude/schemas/test_report.schema.json"
  - "local:.claude/agents/bba-guru-verification.md"
  - "local:wiki/verification/flow/verification-stage-architecture-and-engine-selection.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/evidence, concept/reporting]
confidence: high
---

# Verification Evidence Directory and Report Contract

## Purpose

Verification evidence must be reproducible from paths and reports, not reconstructed from chat context. This note defines the directory and report expectations for `designs/<name>`.

## Directory Contract

| path | content |
|---|---|
| `verif/verification_plan.md` | plan, FTPs, coverage targets, test list. |
| `verif/test_cases.md` | case-to-requirement mapping. |
| `tb/` | generated and specialized TB files. |
| `sim_results/` | logs, waveforms, coverage databases and coverage summaries. |
| `formal/` | property runs and proof reports. |
| `coverage.json` | optional intermediate coverage summary. |
| `test_report.json` | authoritative verification handoff report. |

## Report Requirements

`test_report.json` must include:

- engine used;
- coverage metrics;
- test list with pass/fail/skip status;
- input artifacts and hashes or paths;
- iteration count;
- failure summary if not passing;
- traceability summary where MAS provides requirement IDs.

## Evidence Quality

| evidence | quality |
|---|---|
| parsed pass/fail with scoreboard and coverage | signoff candidate. |
| assertion proof or failure with artifacts | signoff candidate for property scope. |
| waveform screenshot or manual inspection | debug only. |
| smoke run reaching finish | bring-up only. |
| generated plan with no run | planning only. |

## Retention

Keep logs short enough to inspect but complete enough to debug. Large generated build directories may be rebuildable; final reports must retain command, version, engine and source file list.

