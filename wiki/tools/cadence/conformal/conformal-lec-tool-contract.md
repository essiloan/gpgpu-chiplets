---
title: Conformal LEC Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence Conformal LEC use
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/references/lec_do_file.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/Gotcha/conformal_pitfalls.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/conformal-technologies.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, equivalence]
topic_tags: [area/eda-tools, area/verification, concept/conformal, concept/lec]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Conformal LEC Tool Contract

## Role

Conformal LEC proves logical equivalence between a golden design and a revised design. In this harness it is the hard evidence path for RTL-to-netlist and netlist-to-post-route equivalence.

## Local Execution Contract

| item | local policy |
|---|---|
| Executable | `lec`, version 25.20 family. |
| Invocation | `lec -dofile <do_file>` through `bb-invoke-conformal`. |
| Golden | RTL or pre-ECO/pre-route netlist. |
| Revised | synthesized netlist, post-route netlist or ECO result. |
| Outputs | Conformal report, do-file, log and parsed LEC JSON. |

## What LEC Proves

| proves | does not prove |
|---|---|
| Boolean/logical equivalence at compared points. | Timing closure. |
| That synthesis or ECO did not change intended logic under modeled assumptions. | Physical DRC or LVS. |
| Blackbox-consistent equivalence when blackboxes are declared correctly. | Correctness of blackbox internals. |

## Blocking Conditions

| symptom | action |
|---|---|
| Non-equivalent points | hard stop; return to source stage. |
| Unmatched points | inspect blackbox, naming, flattening and compare setup before waiving. |
| Golden/revised direction wrong | regenerate do-file and rerun. |
| Blackbox missing | add explicit blackbox list with rationale. |
| License failure | escalate. |

## Review Checklist

- Are golden and revised roles named in the report?
- Are blackboxes explicit and justified?
- Is `match=true` based on Conformal equivalence plus zero non-equivalent points?
- Is LEC separated from physical LVS claims?

