# ASAP7 Cadence Assets — Chiplet_Server file map

Status: reviewed  
Last updated: 2026-07-08

This is the canonical PDK map consumed by `cadence_harness` on `Chiplet_Server`.
The live server path is `/home/s8/PDK/asap7` (`~/PDK/asap7` for user `s8`).

## Evidence

- Local live probe: `find ~/PDK/asap7/asap7sc7p5t_28 ...` on 2026-07-08.
- Local PDK README: `/home/s8/PDK/asap7/README.md` reports ASAP7 PDK 1.7 and 7.5-track standard-cell library version 28.
- Repository origin: `https://github.com/The-OpenROAD-Project/asap7`, local commit `d24f8b8`.

## Root Variables

```bash
ASAP7_ROOT=/home/s8/PDK/asap7
SC7P5T_28=$ASAP7_ROOT/asap7sc7p5t_28
BB_ASAP7_TECH_LEF=$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef
BB_ASAP7_CELL_LEF_GLOB=$SC7P5T_28/LEF/*.lef
BB_ASAP7_QRC_TECH_FILE=$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06
BB_ASAP7_STREAMOUT_MAP=$ASAP7_ROOT/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap
BB_ASAP7_CORE_SITE=asap7sc7p5t
```

## Physical Abstracts

| Asset | Server path / glob | Used by |
|-------|--------------------|---------|
| Tech LEF | `$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef` | Innovus init/floorplan, Genus PLE |
| Cell LEF | `$SC7P5T_28/LEF/*.lef` | Innovus placement, Genus PLE |
| Core site | `asap7sc7p5t` | Innovus floorplan site |
| GDS cells | `$SC7P5T_28/GDS/*.gds` | Innovus `streamOut -merge` |
| StreamOut map | `$ASAP7_ROOT/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap` | GDS layer mapping |

Load-order rule: tech LEF first, then cell LEF. If a renderer uses an Innovus `-lef` list, the
tech LEF must be first in that list.

## Timing / Power Liberty

ASAP7 r28 currently has NLDM and CCS Liberty archives under `$SC7P5T_28/LIB/{NLDM,CCS}`.
After the 2026-07-08 extraction pass, the live probe found 60 NLDM `.lib` files for r28, while the original 60 `.lib.7z` archives are retained.

| Corner | Glob after extraction | Archive glob before extraction |
|--------|------------------------|--------------------------------|
| TT | `$SC7P5T_28/LIB/NLDM/*TT*.lib` | `$SC7P5T_28/LIB/NLDM/*TT*.lib.7z` |
| SS | `$SC7P5T_28/LIB/NLDM/*SS*.lib` | `$SC7P5T_28/LIB/NLDM/*SS*.lib.7z` |
| FF | `$SC7P5T_28/LIB/NLDM/*FF*.lib` | `$SC7P5T_28/LIB/NLDM/*FF*.lib.7z` |

Harness consequence: Genus/Innovus timing renderers can now use the default `BB_GENUS_LIB_GLOB=$SC7P5T_28/LIB/NLDM/*TT*.lib`. The original `.lib.7z` archives are retained for provenance and reproducibility.

## QRC Tech File

ASAP7 r28 on this server exposes:

```text
$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06
$SC7P5T_28/qrc/qrcTechFile_typ03_unscaledV02
```

The harness defaults all MMMC RC corners to `qrcTechFile_typ03_scaled4xV06` because no separate
SS/TT/FF QRC files were present. Per-corner overrides are available through
`BB_ASAP7_QRC_SS`, `BB_ASAP7_QRC_TT`, and `BB_ASAP7_QRC_FF` if calibrated corner-specific QRC
files are later added.

## Functional / Verification Assets

| Asset | Path | Used by |
|-------|------|---------|
| Functional Verilog | `$SC7P5T_28/Verilog/*.v` | gate-level Xcelium simulations |
| CDL | `$SC7P5T_28/CDL/*.cdl` | optional physical LVS reference if a qualified LVS deck is available |
| Calibre docs/decks area | `$ASAP7_ROOT/asap7_pdk_r1p7/calibre` | reference only; no Calibre executable was found in the Cadence probe |

## Constraints and Caveats

- ASAP7 is a predictive PDK; PPA is relative/design-space evidence, not tapeout signoff.
- The public ASAP7 repository README states BSD 3-Clause licensing, but local PDK redistribution
  and foundry-deck handling still follow site policy.
- The server PDK has no full production IO pad library; MAS IO planning should remain a pin plan.
- The harness must not report corner-specific RC variation unless per-corner QRC files are actually
  present or explicitly supplied.
