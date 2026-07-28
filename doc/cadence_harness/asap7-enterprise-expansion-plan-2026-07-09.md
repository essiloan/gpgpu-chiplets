---
title: "ASAP7 Enterprise Wiki Expansion Plan 2026-07-09"
type: design-note
status: reviewed
scope: "Babel/cadence_harness wiki/pdk/asap7 expansion"
source_links:
  - "local:/home/s8/Babel/wiki/pdk/asap7"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [knowledge-base, pdk-binding, physical-design]
topic_tags: [pdk/asap7, area/eda-tools, concept/agent-workflow, concept/documentation-plan]
confidence: high
---

# ASAP7 Enterprise Wiki Expansion Plan

## Objective

Expand `wiki/pdk/asap7` from an empty directory scaffold into a reusable enterprise-grade knowledge area for ASAP7 PDK binding, Cadence harness execution, physical-flow evidence, and no-tapeout claim control.

## Existing State

Before expansion, the remote directory contained only empty subdirectories:

- `cells`
- `corners`
- `drc-lvs-pex`
- `lef-lib-qrc`
- `limitations`

No existing ASAP7 wiki Markdown content was rewritten.

## Added Knowledge Areas

| Area | Purpose |
|---|---|
| `source-digests` | Authority map and source-quality routing. |
| `overview` | ASAP7 positioning and project authority boundary. |
| `assets` | Server path and asset inventory contract. |
| `lef-lib-qrc` | LEF/Lib/QRC binding rules. |
| `corners` | MMMC and variation policy. |
| `cells` | Standard-cell and multi-view usage. |
| `drc-lvs-pex` | DRM, Calibre/deck boundary, GDS StreamOut. |
| `flow` | Cadence harness and OpenROAD cross-reference. |
| `pdn-floorplan` | PDN, floorplan, and GPGPU physical risks. |
| `limitations` | Predictive PDK limitations, licensing, provenance. |
| `verification` | Evidence matrix and report gates. |

## Non-Drift Policy

- Existing `physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md` remains the higher-level project checklist.
- The new ASAP7 docs specialize the PDK area and do not change GPGPU/DRAM architecture constraints.
- Claims are constrained to no-tapeout predictive-PDK evidence.
- Calibre/foundry signoff claims remain blocked unless future live evidence is added.

## Validation Plan

1. Upload new docs to `~/Babel/wiki/pdk/asap7`.
2. Upload this plan and retrieval log.
3. Update `.claude/references/source_registry.yaml`.
4. Run frontmatter normalization and validation.
5. Validate source registry.
6. Rebuild knowledge catalog.
7. Run representative search queries for PDK assets, corners, QRC, Calibre boundary, GDS StreamOut, and limitations.

