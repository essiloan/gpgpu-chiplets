---
title: ASAP7 LEF Liberty QRC Binding Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 physical collateral binding
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/techlef_misc/README.txt"
  - "https://github.com/The-OpenROAD-Project/asap7"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "floorplan"
  - "place-route"
  - "sta"
  - "extraction"
topic_tags:
  - "pdk/asap7"
  - "area/physical-design"
  - "area/eda-tools"
  - "concept/lef"
  - "concept/liberty"
  - "concept/qrc"
confidence: high
---

# ASAP7 LEF Liberty QRC Binding Contract

## Purpose

This note defines how Cadence harness renderers should bind ASAP7 technology LEF, cell LEF, Liberty, and QRC files. It prevents silent mismatches between abstract placement views, timing views, and extraction inputs.

## LEF Binding

| View | Required path | Stage |
|---|---|---|
| Technology LEF | `$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef` | Genus PLE, Innovus init/floorplan. |
| Cell LEF | `$SC7P5T_28/LEF/*.lef` | Innovus placement and routing. |
| Core site | `asap7sc7p5t` | Floorplan core site. |

Rule: the technology LEF must appear before cell LEF in generated scripts.

## Liberty Binding

The default timing source is extracted NLDM Liberty:

```bash
$SC7P5T_28/LIB/NLDM/*.lib
```

Use process-corner filters only after validating that the glob expands:

| Process | Glob pattern |
|---|---|
| SS | `$SC7P5T_28/LIB/NLDM/*SS*.lib` |
| TT | `$SC7P5T_28/LIB/NLDM/*TT*.lib` |
| FF | `$SC7P5T_28/LIB/NLDM/*FF*.lib` |

CCS archives are present but should be treated as an upgrade path, not the default. A CCS switch must document extraction status, target Cadence command support, and correlation expectations.

## QRC Binding

Current QRC files:

```text
$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06
$SC7P5T_28/qrc/qrcTechFile_typ03_unscaledV02
```

The harness default is `qrcTechFile_typ03_scaled4xV06`. All RC corners currently reuse typ03 unless new calibrated per-corner files are added.

## Cross-View Consistency Checks

| Check | Required action |
|---|---|
| LEF vs Liberty cell names | Run a name inventory or tool load check before relying on timing reports. |
| GDS vs LEF family | Ensure merged GDS families correspond to selected LVT/RVT/SLVT/SRAM views. |
| Liberty archives | Reject `.lib.7z` in tool filelists unless an extraction step produced `.lib`. |
| QRC corner naming | Report typ03 reuse explicitly in MMMC and signoff summaries. |
| Site name | Verify `asap7sc7p5t` during Innovus floorplan creation. |

## Script Rendering Rules

- Emit environment-derived variables near the top of Tcl scripts.
- Emit expanded file lists in run manifests for reproducibility.
- Keep timing-corner and RC-corner names separate.
- Do not silently fall back to another library if a file is missing.
- Mark any switch from NLDM to CCS as a controlled flow change.

## Failure Language

If a run fails because the PDK binding is incomplete, report the missing view precisely:

```text
ASAP7_BINDING_ERROR: expected <view> at <path>; no fallback was used.
```

