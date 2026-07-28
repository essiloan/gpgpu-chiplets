# ASAP7 Cadence MMMC Corners — Chiplet_Server policy

Status: reviewed  
Last updated: 2026-07-08

This note defines the corner names and the current Cadence MMMC policy for `cadence_harness`.
It separates timing Liberty corners, which ASAP7 r28 provides as SS/TT/FF archives, from QRC RC
technology files, where the live server currently provides only typ03 files.

## Naming Convention

```text
<process>_<voltage>v_<temperature>c
```

| Token | Format | Example |
|-------|--------|---------|
| process | `ss` / `tt` / `ff` | `ss` |
| voltage | `0p` + millivolts, no decimal point | `0p77` |
| temperature | `m` prefix for negative, integer C | `m40` |

## Canonical Timing Corners

| Corner | Timing role | Voltage | Temp | Liberty glob after extraction | QRC binding on this server |
|--------|-------------|---------|------|--------------------------------|----------------------------|
| `ss_0p72v_100c` | setup worst | 0.72 V | +100 C | `$SC7P5T_28/LIB/NLDM/*SS*.lib` | `$BB_ASAP7_QRC_SS` -> typ03 scaled default |
| `tt_0p77v_25c` | typical | 0.77 V | +25 C | `$SC7P5T_28/LIB/NLDM/*TT*.lib` | `$BB_ASAP7_QRC_TT` -> typ03 scaled default |
| `ff_0p88v_m40c` | hold best | 0.88 V | -40 C | `$SC7P5T_28/LIB/NLDM/*FF*.lib` | `$BB_ASAP7_QRC_FF` -> typ03 scaled default |

Signoff gates still require setup/hold timing evidence for all requested timing corners. RC corner
variation must be described as "typ03 QRC reused across timing corners" until real per-corner QRC
files are supplied.

## Innovus / Tempus MMMC Template

```tcl
create_view -name FUNC -type functional

create_corner -name ss_0p72v_100c
create_corner -name tt_0p77v_25c
create_corner -name ff_0p88v_m40c

update_corner ss_0p72v_100c -timing [glob $SC/LIB/NLDM/*SS*.lib]     -rc_corner [create_rc_corner -name rcSS -qx_tech_file $env(BB_ASAP7_QRC_SS)]
update_corner tt_0p77v_25c -timing [glob $SC/LIB/NLDM/*TT*.lib]     -rc_corner [create_rc_corner -name rcTT -qx_tech_file $env(BB_ASAP7_QRC_TT)]
update_corner ff_0p88v_m40c -timing [glob $SC/LIB/NLDM/*FF*.lib]     -rc_corner [create_rc_corner -name rcFF -qx_tech_file $env(BB_ASAP7_QRC_FF)]
```

## Per-Stage Usage

| Stage | Tool path | Corners | Notes |
|-------|-----------|---------|-------|
| Synthesis | Genus | TT by default | Requires extracted Liberty or `BB_GENUS_LIB_GLOB` override |
| Post-synth STA | Innovus integrated timing by default | TT or requested subset | Standalone Tempus remains an upgrade path |
| Post-route STA | Innovus integrated timing | SS/TT/FF timing corners | QRC typ03 reused unless overrides exist |
| QRC/SPEF | Innovus `extractRC` | requested corner label | File binding defaults to `BB_ASAP7_QRC_TECH_FILE` |
| IR/power | Innovus rail-analysis | TT default | Standalone Voltus is not on PATH |

## Forbidden Spellings

- `tt_0p7v_25c` — loses precision; use `tt_0p77v_25c`.
- `TT_0p77V_25C` — corner names are lowercase.
- `tt-0p77v-25c` — use underscores.
- `tt_0.77v_25c` — use `0p77`.
