---
title: Physical Design Enterprise Expansion Plan 2026-07-09
type: design-note
status: reviewed
scope: Babel/cadence_harness wiki/physical-design expansion
source_links:
  - "local:/home/s8/Babel/wiki/physical-design"
  - "local:/home/s8/Babel/wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [knowledge-base, physical-design]
topic_tags:
  - "area/physical-design"
  - "concept/documentation-plan"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Physical Design Enterprise Expansion Plan 2026-07-09

## Objective

Expand `wiki/physical-design` from a small checklist-oriented area into an enterprise-grade
local learning surface for no-tapeout ASAP7 physical-design planning, evidence control and
Cadence harness execution boundaries.

## Existing State

Remote audit found 4 Markdown documents:

- package thermal and PDN architecture;
- architecture-to-physical handoff checklist;
- multi-die DFT / IEEE 1838-style checklist;
- ASAP7 Cadence physical-flow checklist.

These existing documents were treated as valid anchor notes. The expansion adds new stage-level
contracts and does not rewrite their core meaning.

## Added Areas

| Area | Purpose |
|---|---|
| `source-digests` | Authority map and retrieval routing. |
| `flow` | Stage map, license blocker policy, artifact directory contract. |
| `floorplan` | Utilization, macro/model and chiplet boundary planning. |
| `pin-placement` | HIPI, DRAM/TSV, debug, clock/reset and DFT pin classes. |
| `power-plan` | PDN, power intent and UPF policy. |
| `placement-route` | Congestion, route, DRC, antenna and ECO rules. |
| `cts` | Clock tree metrics and reset/CDC boundary discipline. |
| `mmmc` | ASAP7 corner/view policy. |
| `sta` | STA closure and exception policy. |
| `extraction` | QRC/SPEF extraction contract. |
| `ir-em-power` | Rail-analysis, IR/EM and power evidence control. |
| `thermal` | Package thermal/SI/PI risk register. |
| `signoff-checklists` | Claim-control, file-format and ECO matrices. |

## Non-Drift Policy

- Do not claim product tapeout or foundry signoff.
- Preserve the existing ASAP7 no-tapeout and current Innovus ADN license-blocker boundary.
- Keep public Cadence sources as capability context, not current server proof.
- Keep OpenROAD references as cross-check/community context, not the active Cadence harness path.
- Do not modify frozen GPGPU or DRAM VIP architecture constraints.

## Validation Plan

After upload:

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/normalize_wiki_frontmatter.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_source_registry.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
```

Representative searches should cover Innovus ADN blocker, floorplan utilization, pin placement,
PDN, UPF, congestion, CTS, MMMC, STA exceptions, QRC/SPEF, IR/EM, GDS/DEF/LEF and claim control.

