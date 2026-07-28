# Server ASAP7 Inventory — 2026-07-08

Status: reviewed  
Host: `Chiplet_Server` / user `s8`  
Harness root: `/home/s8/Babel`  
PDK root: `/home/s8/PDK/asap7`

## Source and Version Evidence

| Item | Evidence |
|------|----------|
| Git remote | `https://github.com/The-OpenROAD-Project/asap7.git` |
| Local commit | `d24f8b8` |
| PDK README | reports ASAP7 PDK current version 1.7 |
| 7.5-track standard-cell library | root README reports `asap7sc7p5t_28` current version 28 |
| License note | root README states ASAP7 PDK and libraries use BSD 3-Clause |

## r28 Assets Found

| Asset class | Probe result |
|-------------|--------------|
| Tech LEF | `/home/s8/PDK/asap7/asap7sc7p5t_28/techlef_misc/asap7_tech_1x_201209.lef` |
| Cell LEF | 4 files under `/home/s8/PDK/asap7/asap7sc7p5t_28/LEF/*.lef` |
| Site name | `asap7sc7p5t` in cell LEF |
| NLDM Liberty | 60 extracted `.lib` files and 60 retained `.lib.7z` archives under r28 `LIB/NLDM` |
| CCS Liberty | 180 extracted `.lib` files and retained `.lib.7z` archives under r28 `LIB/CCS` |
| QRC | `qrcTechFile_typ03_scaled4xV06` and `qrcTechFile_typ03_unscaledV02` |
| GDS | RVT/LVT/SLVT/SRAM GDS files under `GDS/` |
| StreamOut map | `asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap` |

## Harness Consequences

- `ASAP7_ROOT` must default to `/home/s8/PDK/asap7`, not older local Babel paths.
- r28 cell LEF glob is `$SC7P5T_28/LEF/*.lef`; the older scaled-LEF subdirectory assumption is not valid for r28 on this server.
- r28 tech LEF is under `$SC7P5T_28/techlef_misc/`, not under the cell-LEF directory.
- Core site default is `asap7sc7p5t`.
- QRC defaults to typ03 scaled. The harness must not claim slow/fast QRC files unless supplied.
- Genus and Innovus timing flows can now use the extracted r28 NLDM Liberty files through the default `BB_GENUS_LIB_GLOB`.

## Retrieval Log

```yaml
retrieval_log:
  task: "Audit server-side ASAP7 PDK binding for cadence_harness"
  date: "2026-07-08"
  remote_queries:
    - "find ~/PDK/asap7 -maxdepth 2"
    - "find ~/PDK/asap7/asap7sc7p5t_28 -maxdepth 3 for LEF/LIB/qrc/GDS/Verilog"
    - "grep SITE in asap7sc7p5t_28 LEF files"
    - "git remote -v and git rev-parse --short HEAD in ~/PDK/asap7"
  sources_checked:
    - title: "~/PDK/asap7/README.md"
      type: "repository README"
      status: "used"
      reason: "Version, citation, and license overview"
    - title: "~/PDK/asap7/asap7sc7p5t_28 file tree"
      type: "local PDK assets"
      status: "used"
      reason: "Authoritative for runner path defaults on Chiplet_Server"
  gaps:
    - "Liberty extraction was later performed on 2026-07-08; see pdk_extraction_2026-07-08.md."
    - "No full RTL-to-GDS Cadence run was performed."
```
