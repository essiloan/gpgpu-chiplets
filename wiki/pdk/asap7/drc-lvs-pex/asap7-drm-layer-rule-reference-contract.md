---
title: ASAP7 DRM Layer and Rule Reference Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 DRM usage
source_links:
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf"
  - "local:/home/s8/PDK/asap7/README.md"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [floorplan, routing, drc, signoff]
topic_tags: [pdk/asap7, area/physical-design, concept/drc, concept/design-rule-manual]
confidence: high
---

# ASAP7 DRM Layer and Rule Reference Contract

## Purpose

This note defines how the harness should reference the ASAP7 Design Rule Manual (DRM). It deliberately avoids copying detailed rule tables. When exact numerical rules are needed, cite the DRM section, table, or figure and run the relevant physical verification command.

## DRM Structure

The checked DRM is `asap7_drm_201207a.pdf` under `/home/s8/PDK/asap7/asap7_pdk_r1p7/docs`. Its table of contents includes:

| DRM area | Relevant sections / tables |
|---|---|
| Terminology and rule conventions | Section 1.2, rule-type table. |
| FEOL layer information | Section 2.1, Table 2.1.1. |
| MOL layer information | Section 2.2, Table 2.2.1. |
| BEOL layer information | Section 2.3, Table 2.3.1. |
| Marker layer information | Section 2.4, Table 2.4.1. |
| Geometry and front-end rules | Sections 3.1 through 3.11. |
| Metal and via rules | Sections 3.12 through 3.19. |

The BEOL layer table covers M1 through M9 and V1 through V9 families. The MOL layer table covers local interconnect and V0 families.

## Reference Rules

- Use DRM section/table identifiers in architecture and signoff notes.
- Do not transcribe whole rule tables into wiki notes.
- Do not convert conceptual DRM examples into project constraints unless a layout or script actually depends on them.
- When an Innovus DRC or route issue references a layer, link the issue back to the corresponding DRM section.
- If a rule value is extracted into a script, record the source table, extraction date, and script path.

## Project-Relevant Rule Families

| Project concern | DRM family to check |
|---|---|
| Standard-cell placement/site assumptions | FEOL, MOL, LEF site and row rules. |
| Local routing congestion | M1-M3, V1-V3, local interconnect rules. |
| Power straps and grids | M4-M9, via stacking, width/spacing, density-related checks. |
| GDS StreamOut layer mapping | BEOL and marker layer information plus layermap. |
| DRC triage | The exact rule family named in the tool report. |

## Documentation Pattern

Use this form when a design note depends on a rule:

```text
Evidence: ASAP7 DRM r1p7, Section <section>, Table <table>, checked against
<tool report path> on <date>. Interpretation: <project-specific effect>.
```

## Limits

The DRM is a predictive PDK manual. Passing checks against it does not imply foundry signoff. A production claim would require foundry-qualified decks, tool qualification, waiver management, LVS/PEX closure, and manufacturing release evidence outside this project scope.

