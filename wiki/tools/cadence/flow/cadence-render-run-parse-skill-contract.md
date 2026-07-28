---
title: Cadence Render Run Parse Skill Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence skill execution pattern
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-xcelium/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-jaspergold/SKILL.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, execution]
topic_tags: [area/eda-tools, concept/tool-wrapper, concept/evidence]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Render Run Parse Skill Contract

## Contract

Every Cadence leaf skill follows a deterministic three-phase execution model:

```text
render script -> run tool under controlled environment -> parse native evidence into JSON
```

This pattern is the main boundary between agent reasoning and commercial EDA execution.

## Phase Responsibilities

| phase | allowed behavior | forbidden behavior |
|---|---|---|
| Render | Convert validated arguments into Tcl, shell or do-file text. Check required local paths. Record output paths. | Check out licenses, run Cadence binaries, infer success, mutate design sources. |
| Run | Source Cadence environment, verify version, execute one tool command with timeout, append exit code. | Edit scripts after render, hide license failures, transform native reports. |
| Parse | Read log/report/artifact files, extract metrics, create JSON contract, fail closed on missing evidence. | Treat missing metrics as zero, convert tool warnings into success without classification, invent artifact paths. |

## Common JSON Fields

| field | meaning |
|---|---|
| `artifact_path` | Primary artifact consumed by the next stage. |
| `script_path` | Rendered script used for the run. |
| `log_path` | Tool log with exit marker. |
| `valid` | Tool-stage validity, not product signoff. |
| `error` | `null` or sentinel such as `VERSION_MISMATCH`, `LICENSE_CHECKOUT_FAILED`, `ENGINE_NOT_FOUND` or timeout. |
| domain metrics | Timing, area, coverage, equivalence, DRC, IR or extraction metrics used by gates. |

## Failure Sentinels

| sentinel family | examples | escalation owner |
|---|---|---|
| Environment | `VERSION_MISMATCH`, `ENGINE_NOT_FOUND`, missing wrapper path. | Harness maintainer. |
| License | `LICENSE_CHECKOUT_FAILED`, `IMC_LICENSE_FAILED`. | User or site EDA admin. |
| Timeout | `GENUS_TIMEOUT`, `INNOVUS_TIMEOUT`, `JG_TIMEOUT`, `TEMPUS_TIMEOUT`. | Owning agent, then user if structural. |
| Design invalid | unresolved module, assertion failure, LEC mismatch, unwaived CDC, DRC violation. | Owning design agent. |
| Parse invalid | missing native report, missing slack, missing SPEF, missing EM evidence. | Skill parser or tool-run owner. |

## Evidence Preservation

Each accepted run should preserve:

- input path and SHA record when available;
- rendered script;
- native log;
- native report;
- parsed JSON;
- version/license evidence lines where non-sensitive;
- handoff or quality-gate decision that consumed the JSON.

## Review Checklist

- Can a reviewer re-run the rendered script from the same root?
- Does the JSON name the native evidence path?
- Is a missing Cadence tool treated as an explicit error?
- Are local fallback paths documented as fallback, not as signoff equivalence?
- Does the parser distinguish "not parsed" from "zero violations"?

