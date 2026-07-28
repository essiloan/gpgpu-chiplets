---
title: Cadence Failure Taxonomy and Escalation Policy
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence failure classification
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-xcelium/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-voltus/SKILL.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, failure-analysis]
topic_tags: [area/eda-tools, concept/failure-taxonomy, concept/escalation]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Failure Taxonomy and Escalation Policy

## Purpose

Tool failures must be classified before the agent changes design collateral. The wrong fix path can corrupt the architecture: for example, changing RTL to mask a license failure or adding a false path to hide a CDC issue.

## Taxonomy

| class | examples | first response |
|---|---|---|
| Environment | binary missing, wrapper missing, version mismatch, PDK path missing | fix harness environment or update local inventory. |
| License | checkout denial, token exhaustion, feature unavailable | escalate to user/site admin; do not change design. |
| Input structure | missing file list, wrong top module, absent SDC, bad floorplan fragment | regenerate upstream artifact from the owning skill. |
| RTL correctness | compile error, assertion failure, formal falsified property | return to RTL or verification owner with exact evidence. |
| Constraint correctness | invalid SDC, unsafe false path, unconstrained clock, stale MAS timing | return to MAS/SDC owner; require traceability. |
| QoR closure | WNS/TNS negative, DRC, congestion, IR budget warning | controlled iteration by owning stage. |
| Equivalence | Conformal mismatch, unmatched points, blackbox mismatch | hard stop until LEC root cause is resolved. |
| Evidence parse | missing report, unparsed EM, missing slack, zero-size SPEF | parser/tool-run issue; do not accept gate. |

## Escalation Rules

| condition | escalation |
|---|---|
| License failure persists | User or EDA administrator. |
| Standalone tool requested but not installed | User decision: install/license tool or accept documented fallback. |
| LEC mismatch | Design owner; cannot be waived as timing-only issue. |
| Unwaived CDC/RDC violation | RTL/architecture owner; cannot proceed to synthesis. |
| Negative setup after bounded synthesis/PD iterations | Architecture or microarchitecture owner, with critical-path evidence. |
| EM/current-density evidence unavailable | PD owner and user; cannot claim EM clean. |

## Anti-Patterns

- Do not treat `VERSION_MISMATCH` as a reason to alter constraints.
- Do not convert all warning lines into non-blocking warnings; classify them.
- Do not waive false paths without a MAS or architecture reference.
- Do not call Innovus in-flow DRC "foundry clean".
- Do not mark coverage complete because `cov_work/` exists.

## Minimal Failure Report

```text
tool:
stage:
engine:
version:
command:
primary_error:
native_log:
native_report:
artifact_missing_or_present:
classification:
recommended_owner:
safe_next_action:
```

