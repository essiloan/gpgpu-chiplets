---
title: VT Sizing Effort and PLE Policy
type: design-note
status: reviewed
scope: Babel/cadence_harness Genus VT sizing and PLE policy for ASAP7
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/references/asap7_libs.md"
  - "local:/home/s8/Babel/wiki/pdk/asap7/cells/asap7-standard-cell-library-selection-and-vt-policy.md"
  - "https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, physical-design, power]
topic_tags: [area/eda-tools, pdk/asap7, concept/vt, concept/ple]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# VT Sizing Effort and PLE Policy

## Decision

Genus synthesis shall load ASAP7 multi-VT Liberty variants and run with PLE enabled. VT restrictions and effort changes are optimization levers that require QoR evidence, not default assumptions.

## Multi-VT Policy

| VT class | typical role | review concern |
|---|---|---|
| SLVT | speed recovery. | leakage/power growth. |
| LVT | balanced timing recovery. | area and leakage. |
| RVT | lower leakage/default. | may miss timing on critical paths. |

Initial synthesis should read all allowed VT classes so the tool can trade timing and leakage. Later iterations may constrain VT usage only with explicit power/timing evidence.

## Effort Policy

| effort | allowed use |
|---|---|
| low | smoke/debug only. |
| medium | default first real run. |
| high | timing/QoR iteration after inspecting paths. |

Do not jump to high effort as a substitute for missing constraints, unsynthesizable structure, or architecture-level timing problems.

## PLE Policy

PLE is required in the local Genus/ASAP7 contract because the harness uses ASAP7 physical abstracts and expects downstream physical correlation. PLE success does not mean Innovus PD can run; the known ASAP7 ADN license wall remains a separate PD/environment issue.

## Report Requirements

Each accepted synthesis iteration should record:

- effort;
- Liberty glob or library set;
- VT classes loaded;
- PLE status;
- top worst paths;
- area/cell count;
- warnings related to unmapped cells, blackboxes or physical data.

## Optimization Guardrails

- Do not repair frozen GPGPU timing by changing core source.
- Do not use SLVT explosion as a permanent fix without power review.
- Do not flatten debug/security hierarchy for marginal area savings.
- Do not claim physical closure from PLE-only synthesis.

