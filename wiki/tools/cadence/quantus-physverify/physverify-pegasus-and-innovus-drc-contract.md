---
title: PhysVerify Pegasus and Innovus DRC Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness physical verification boundaries
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-physverify/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-conformal/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, physical-verification]
topic_tags:
  - "area/eda-tools"
  - "area/physical-design"
  - "concept/drc"
  - "concept/lvs"
  - "concept/pegasus"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# PhysVerify Pegasus and Innovus DRC Contract

## Role

Physical verification in this harness currently uses Innovus in-flow checks. Pegasus or Calibre-style foundry deck verification is a documented upgrade path, not a current server capability.

## Current Local Boundary

| capability | current path | claim boundary |
|---|---|---|
| Route DRC | Innovus `verify_drc` | In-design route/legalization evidence. |
| Connectivity | Innovus `verifyConnectivity` | Physical connectivity sanity evidence. |
| Geometry | Innovus `verifyGeometry` when used | Implementation geometry sanity evidence. |
| Logic equivalence | Conformal LEC | Logic equivalence, not physical LVS. |
| Foundry DRC/LVS | Pegasus/Calibre upgrade path | Not currently claimable. |

## Evidence Required

- rendered `physverify` Tcl;
- Innovus log;
- DRC report;
- connectivity report;
- geometry report when enabled;
- parsed violation count and `clean` boolean;
- explicit deck field: `innovus`, `pegasus` or `calibre`.

## Non-Equivalence Warnings

- Innovus `verify_drc` is not a replacement for foundry GDS signoff DRC.
- Conformal LEC is not physical LVS.
- GDS existence is not proof that the layout is manufacturing-clean.
- ASAP7 is a predictive research PDK, so even clean research-flow reports are not tapeout signoff.

## Upgrade Requirements

To promote Pegasus from upgrade path to current path:

- `pegasus` binary and version must be probed;
- rule decks and layer maps must be available and legally usable;
- a rendered deck script and parser must be implemented;
- GDS-level report fixtures must pass validation;
- wiki and registry must be updated.

## Review Checklist

- Does the report name the deck actually used?
- Are DRC/connectivity and LEC kept separate?
- Are physical signoff gaps visible in handoff?
- Are violations counted from native reports, not guessed from exit code alone?

