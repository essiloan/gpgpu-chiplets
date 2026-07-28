---
title: JasperGold Formal CDC Lint Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence JasperGold use
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-jaspergold/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-check-cdc/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-check-lint/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-jaspergold/references/jaspergold_sgl.md"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "tools"
  - "cadence"
  - "formal"
  - "cdc"
  - "lint"
topic_tags: [area/eda-tools, area/verification, concept/jaspergold, concept/formal]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# JasperGold Formal CDC Lint Tool Contract

## Role

JasperGold provides formal verification, CDC/RDC analysis and formal lint in the Cadence harness.

## Local Modes

| mode | skill path | purpose | blocking result |
|---|---|---|---|
| property | `bb-invoke-jaspergold` | prove SVA assertions, find counterexamples, track unknowns. | falsified properties. |
| CDC/RDC | `bb-check-cdc` or `bb-invoke-jaspergold` | find unsafe crossings and reset-domain issues. | unwaived violations. |
| lint | `bb-check-lint` or `bb-invoke-jaspergold` | formal/static RTL lint. | source errors. |

## Required Evidence

- rendered JasperGold Tcl/SGL;
- file list and top module;
- clock/reset assumptions for CDC/RDC;
- property file and proof settings for property mode;
- native report and parsed JSON;
- proven/falsified/unknown counts or CDC/lint findings.

## CDC Policy

CDC evidence must be tied to MAS clock-domain definitions. A crossing is acceptable only when:

- it is protected by an approved synchronization CBB or protocol;
- it is waived with explicit rationale;
- or architecture changes remove the crossing.

Unwaived CDC/RDC findings block synthesis.

## Formal Proof Policy

| status | meaning |
|---|---|
| proven | Tool proved the property under stated assumptions. |
| falsified | Counterexample exists; treat as design or property bug. |
| unknown | Proof did not converge; do not treat as proven. |
| covered | Cover property reachable; not the same as assertion proof. |

## Review Checklist

- Are clock/reset assumptions visible?
- Are unknown properties tracked as open evidence?
- Are CDC waivers connected to CBB or architecture references?
- Is a license failure kept separate from design failure?

