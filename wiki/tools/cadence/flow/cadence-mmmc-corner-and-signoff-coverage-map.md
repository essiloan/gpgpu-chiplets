---
title: Cadence MMMC Corner and Signoff Coverage Map
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence MMMC and signoff coverage
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/.claude/skills/bb-gate/references/asap7_cadence_signoff_list.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-tempus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, mmmc, signoff]
topic_tags: [area/eda-tools, area/physical-design, concept/mmmc, concept/signoff]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence MMMC Corner and Signoff Coverage Map

## Decision

Cadence timing and physical evidence must state corner coverage explicitly. A single typical-corner result is not equivalent to post-route signoff coverage.

## Harness Corner Set

| corner | role | expected check |
|---|---|---|
| `ss_0p72v_100c` | setup worst corner | setup WNS/TNS must close for PD gate. |
| `tt_0p77v_25c` | nominal corner | synthesis and sanity reference. |
| `ff_0p88v_m40c` | hold worst corner | hold WNS must close for PD gate. |

## Stage Coverage

| stage | timing engine | corner scope | claim allowed |
|---|---|---|---|
| Synthesis | Genus | nominal/TT by default | Early QoR and synthesis-stage slack, not final post-route timing signoff. |
| Synthesis STA gate | Innovus timing path through `bb-invoke-tempus` when configured | TT or configured list | Gate-level timing evidence before PD. |
| Post-route STA | Innovus integrated timing | three harness corners | Current server signoff-timing evidence. |
| Future standalone Tempus | Tempus | same MMMC recipe | Upgrade path if standalone binary/license exists. |
| Rail analysis | Innovus rail-analysis | normally one selected power/IR corner | IR/power evidence, not timing closure. |

## What Counts as Covered

| evidence | covered | not covered |
|---|---|---|
| `timeDesign` per corner with parsed WNS/TNS | Setup/hold timing under local MMMC recipe. | Foundry signoff methodology beyond ASAP7 research flow. |
| Quantus SPEF from routed design | RC-informed post-route analysis. | Silicon-calibrated extraction claim unless calibration source exists. |
| Genus timing report | Synthesis estimate. | Final routed timing. |
| Innovus `verify_drc` | In-design route legality and connectivity checks. | Pegasus/Calibre/foundry deck signoff. |

## Gate Policy

- `synth` gate may use Genus and synthesis-stage STA evidence, but must not claim routed closure.
- `pd` gate requires per-corner timing evidence, DRC/connectivity evidence, LEC match, GDS existence and rail/power evidence.
- IR drop soft budget is a project research-flow rule; exceeding it creates an improvement item even if not a hard stop.

## Review Checklist

- Are corner names identical across SDC, MMMC, SPEF, timing JSON and gate report?
- Does the note distinguish setup and hold roles?
- Does the report identify whether SPEF was read or internally extracted?
- Are missing standalone signoff tools documented as gaps?

