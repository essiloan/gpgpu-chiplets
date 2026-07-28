# PDK Extraction Log — ASAP7 on Chiplet_Server

Status: completed  
Date: 2026-07-08  
Host: `Chiplet_Server` / `Practical_Training`  
User: `s8`  
PDK root: `/home/s8/PDK/asap7`

## Operation

Executed a non-destructive extraction pass over PDK compressed collateral, excluding `.git` internals.
Original archives were retained.

| Archive type | Count | Action | Result |
|--------------|-------|--------|--------|
| `.7z` | 768 | `7za x -aos` into each archive directory | 768 ok, 0 fail |
| `.gz` | 192 | `gzip -dk` into each archive directory | 192 ok, 0 fail |

Raw extraction log: `/tmp/asap7_extract_20260708_024742.log`.

## Post-Extraction Counts

| Asset | Count |
|-------|-------|
| r28 NLDM Liberty `.lib` | 60 |
| r28 CCS Liberty `.lib` | 180 |
| r27 NLDM Liberty `.lib` | 60 |
| r27 CCS Liberty `.lib` | 180 |
| 6T NLDM Liberty `.lib` | 72 |
| 6T CCS Liberty `.lib` | 216 |
| SRAM generated Liberty `.lib` | 36 |
| Datasheet extracted `.txt` | 192 |

PDK size after extraction: about 74G under `/home/s8/PDK/asap7`.

## Harness Consequence

`$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --check-pdk` now reports no PDK warnings.
Default Genus/Innovus timing globs can resolve r28 NLDM Liberty files.

## Caveat

The shell wrapper returned an end-of-file syntax warning after printing the successful summary, but independent log and file-count checks found no extraction failures.
