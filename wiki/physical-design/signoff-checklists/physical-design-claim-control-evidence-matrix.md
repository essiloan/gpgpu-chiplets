---
title: Physical Design Claim Control Evidence Matrix
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness physical design claim governance
source_links:
  - "local:/home/s8/Babel/wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md"
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [physical-design, signoff, knowledge-base]
topic_tags: [area/physical-design, concept/claim-control, concept/evidence]
confidence: high
---

# Physical Design Claim Control Evidence Matrix

## Purpose

Physical-design language is easy to overstate. This matrix defines what a note or agent may
claim based on available evidence.

## Claim Matrix

| Claim | Minimum evidence | Current default status |
|---|---|---|
| PD plan exists | Floorplan/PDN/pin/STA contracts. | Allowed. |
| Innovus is planned engine | Local skill and tool-version docs. | Allowed. |
| Innovus ASAP7 init runs | Successful LEF/read/init log. | Not allowed until license blocker resolved. |
| Floorplan generated | Floorplan TCL, DEF or tool DB. | Only if artifact exists. |
| Placement complete | Tool log and placed DEF/DB. | Only if artifact exists. |
| CTS complete | CTS report and post-CTS timing. | Only if artifact exists. |
| Route complete | Routed DEF/DB and route report. | Only if artifact exists. |
| DRC clean | DRC report and declared deck/tool level. | Not foundry-signoff by default. |
| STA closed | Per-corner setup/hold timing with parasitic policy. | Not allowed without reports. |
| IR/EM clean | Rail/EM reports and supported engine. | Full EM signoff not default. |
| GDS delivered | Nonzero GDS and streamOut log. | Only if artifact exists. |
| Product tapeout ready | Foundry decks, signoff tools, closure reports, package signoff. | Out of scope. |

## Required Wording

Use "research-flow evidence" when using ASAP7 public/predictive assets and in-flow checks.
Use "product signoff" only when the tool/deck/report chain supports it.

## Review Gate

Before marking a physical-design note as `verified`, check:

- exact artifact path exists;
- source/date/tool version recorded;
- limitation language present;
- no forbidden product-signoff phrase;
- registry entry and catalog search include the note.

