# ASAP7 Liberty for Genus (cadence_harness)

Where the standard-cell timing/power libraries live and how to feed them to Genus.

## Location

```
$SC7P5T_28/LIB/NLDM/         # NLDM liberty, per functional-group × V_T × corner, .lib.7z
```

Five functional groups: `INVBUF`, `SIMPLE`, `AO`, `OA`, `SEQ`.
Four V_T: `SLVT`, `LVT`, `RVT`, `SRAM`.
Three corners: `TT`, `SS`, `FF`.

## ⚠️ Extraction prerequisite

The `.lib` are shipped compressed as `.lib.7z`. Genus cannot read `.7z`. Extract once:

```bash
mkdir -p liberty && cd liberty
for z in $SC7P5T_28/LIB/NLDM/*TT_nldm_*.7z; do 7z x "$z"; done
```

`bb-invoke-genus` checks for extracted `.lib`; if none, it errors with a clear hint rather
than silently failing.

## Reading for synthesis (corner = TT)

```tcl
read_lib [glob $SC7P5T_28/LIB/NLDM/*TT_RVT_*.lib \
              $SC7P5T_28/LIB/NLDM/*TT_LVT_*.lib \
              $SC7P5T_28/LIB/NLDM/*TT_SLVT_*.lib]
```

> Unlike yosys (which only reads the first `library(){}` block per file), Genus reads every
> block correctly — so the split-by-category ASAP7 layout works as-is. Do NOT pre-merge files.

## Multi-V_T strategy

- Read RVT + LVT + SLVT together → Genus picks the optimal threshold per cell (sizing freedom).
- Restrict SLVT (leakage-heavy) with a leakage budget: `set_db max_leakage_power <mW>`.
- SRAM lib only needed if the design instantiates SRAM macros (ASAP7 ships no real SRAM — use FakeRAM2.0).

## Cell naming

`<FUNC><DRIVE>_ASAP7_75t_<VT>` — e.g. `INVx1_ASAP7_75t_R`, `DFFHQNx4_ASAP7_75t_SL`,
`BUFx4_ASAP7_75t_L`. Use this form when naming CTS buffers / clock cells.

## What to check if Genus reports "cell not found"

1. Liberty extracted? (`.lib`, not `.lib.7z`)
2. All V_T read? (a cell only in SLVT won't map if only RVT was read)
3. Correct corner glob? (synthesis uses `*TT*`; mixing in `*SS*` inflates delays)
