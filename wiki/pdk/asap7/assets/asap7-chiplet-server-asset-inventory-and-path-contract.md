---
title: ASAP7 Chiplet_Server Asset Inventory and Path Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 file binding
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/server_asap7_inventory.md"
  - "local:/home/s8/PDK/asap7/README.md"
  - "https://github.com/The-OpenROAD-Project/asap7"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [environment, synthesis, physical-design, signoff]
topic_tags: [pdk/asap7, area/eda-tools, area/physical-design, concept/file-manifest]
confidence: high
---

# ASAP7 Chiplet_Server Asset Inventory and Path Contract

## Contract

The executable ASAP7 root for the Babel harness is:

```bash
ASAP7_ROOT=/home/s8/PDK/asap7
SC7P5T_28=$ASAP7_ROOT/asap7sc7p5t_28
```

Do not infer PDK paths from old examples, OpenROAD defaults, or local workstation mirrors. Use the live server file map and the `.claude/references/asap7_*` notes.

## Canonical Variables

| Variable | Value |
|---|---|
| `ASAP7_ROOT` | `/home/s8/PDK/asap7` |
| `SC7P5T_28` | `$ASAP7_ROOT/asap7sc7p5t_28` |
| `BB_ASAP7_TECH_LEF` | `$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef` |
| `BB_ASAP7_CELL_LEF_GLOB` | `$SC7P5T_28/LEF/*.lef` |
| `BB_ASAP7_QRC_TECH_FILE` | `$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06` |
| `BB_ASAP7_STREAMOUT_MAP` | `$ASAP7_ROOT/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap` |
| `BB_ASAP7_CORE_SITE` | `asap7sc7p5t` |

## Asset Snapshot

Live probe on 2026-07-09 confirmed the following r28 assets:

| Asset class | Count / files | Harness use |
|---|---:|---|
| Cell LEF | 8 `.lef` files | Innovus placement, Genus physical library estimation. |
| GDS | 4 `.gds` files | StreamOut merge for LVT/RVT/SLVT/SRAM families. |
| Functional Verilog | 20 `.v` files | Gate-level simulation library models. |
| CDL | 4 `.cdl` files | LVS reference only when a qualified LVS flow exists. |
| NLDM Liberty | 60 extracted `.lib` files | Genus/Innovus timing by default. |
| CCS Liberty | 180 `.lib.7z` archives | Advanced timing/power upgrade path after extraction and validation. |
| QRC | 2 files | typ03 scaled/unscaled RC extraction inputs. |

## Required Load Order

For physical tools, load the technology LEF before cell LEF:

```text
1. $SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef
2. $SC7P5T_28/LEF/*.lef
```

The tech LEF defines technology and site information used by downstream cell abstracts. A renderer that emits a single `-lef` list must keep this order stable.

## File Families

| Family | Expected location | Notes |
|---|---|---|
| LEF | `$SC7P5T_28/LEF` | Includes 1x and 4x views for LVT, RVT, SLVT, and SRAM. |
| Tech LEF | `$SC7P5T_28/techlef_misc` | The 1x tech LEF is the current harness default. |
| Liberty | `$SC7P5T_28/LIB/NLDM` | Use extracted `.lib` files. Do not point tools at `.lib.7z`. |
| QRC | `$SC7P5T_28/qrc` | typ03 scaled is the default; no per-corner QRC is present. |
| GDS | `$SC7P5T_28/GDS` | Merge with block GDS during StreamOut when appropriate. |
| Verilog | `$SC7P5T_28/Verilog` | TT functional models by cell group and Vt family. |
| CDL | `$SC7P5T_28/CDL` | Reference only; LVS availability depends on decks and tools. |

## Validation Rules

- Fail early if `ASAP7_ROOT` does not exist.
- Fail early if the tech LEF is absent.
- Fail early if the selected Liberty glob expands to archives or zero files.
- Warn, do not fail, if optional GDS/CDL files are absent and the requested stage does not need them.
- Record the git short commit, root path, and asset counts in any run manifest intended for publication.

## Harness Anti-Patterns

- Do not use `asap7sc7p5t_27` when the run policy says r28.
- Do not use scaled LEF directories without checking they match the current Cadence renderer expectation.
- Do not assume CCS Liberty is usable until archives are extracted and the target tool command is validated.
- Do not treat Calibre placeholder directories as proof that full DRC/LVS/PEX is executable.

