---
title: ASAP7 GDS StreamOut and Merge Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 GDSII generation
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/GDS"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [place-route, streamout, signoff]
topic_tags: [pdk/asap7, area/physical-design, concept/gdsii, concept/streamout]
confidence: high
---

# ASAP7 GDS StreamOut and Merge Contract

## Purpose

This note defines the minimum evidence required to treat an ASAP7 GDSII file as a valid harness artifact. It covers layer mapping, library GDS merge, block naming, and no-tapeout claim boundaries.

## Required Inputs

| Input | Canonical source |
|---|---|
| Routed design database | Innovus output for the target `gpgpu_chiplets` stage. |
| StreamOut map | `$ASAP7_ROOT/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap` |
| Cell GDS | `$SC7P5T_28/GDS/*.gds` |
| LEF views | Tech LEF plus r28 cell LEF loaded during implementation. |
| Top cell name | Must match PRD/arch_spec/MAS and final implementation run manifest. |

## GDS Merge Policy

The r28 GDS inventory contains four library GDS families:

- `asap7sc7p5t_28_L_220121a.gds`
- `asap7sc7p5t_28_R_220121a.gds`
- `asap7sc7p5t_28_SL_220121a.gds`
- `asap7sc7p5t_28_SRAM_220121a.gds`

Merge only the families required by the placed instance set, or merge all four with a clear manifest. If a placed cell has no GDS source, block the final GDS handoff and report the missing cell.

## StreamOut Evidence

A complete GDS handoff includes:

```text
[ ] StreamOut command or Tcl script.
[ ] StreamOut log.
[ ] Layermap path and checksum or timestamp.
[ ] Cell GDS merge list.
[ ] Top cell name.
[ ] Output GDS path and file size.
[ ] Known blackboxes or abstract-only blocks.
[ ] DRC/LVS status stated separately.
```

## Layer Map Discipline

Layer map selection is a PDK binding decision. Do not switch layermaps without recording:

- source file path;
- reason for switch;
- affected StreamOut stage;
- whether DRM layer naming still matches;
- whether downstream DRC/LVS/visualization scripts were updated.

## Non-Goals

A generated GDS file does not by itself prove:

- DRC clean layout;
- LVS equivalence;
- extracted parasitic correctness;
- package or IO readiness;
- manufacturability.

Those claims require separate reports and gates.

