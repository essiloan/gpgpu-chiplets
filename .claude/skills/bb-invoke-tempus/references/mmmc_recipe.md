# MMMC Recipe — Tempus / Innovus (cadence_harness)

Canonical Multi-Mode Multi-Corner TCL rendered into `mmmc_<stamp>.tcl` by
`render_tempus_tcl.py` (engine=tempus) and consumed by Innovus (engine=innovus, already baked
into the saved `<name>.enc` at `init_design` time in `bb-invoke-innovus`).

Source of truth for corner *naming* and *voltage* is
`references/asap7_cadence_corners.md`; this file is the TCL-side companion.

## Sign-off corner set (3 corners — ASAP7 has no SF/FS)

| Corner | Type | Liberty glob | QRC tech file |
|--------|------|--------------|---------------|
| `ss_0p72v_100c` | **Worst (setup)** | `$SC7P5T_28/LIB/NLDM/*SS*.lib` | `qrcTechFile_typ03_scaled4xV06` |
| `tt_0p77v_25c` | Typical | `$SC7P5T_28/LIB/NLDM/*TT*.lib` | `qrcTechFile_typ03_scaled4xV06` |
| `ff_0p88v_m40c` | **Best (hold)** | `$SC7P5T_28/LIB/NLDM/*FF*.lib` | `qrcTechFile_typ03_scaled4xV06` |

## Canonical MMMC TCL (one view × three corners × three RC corners)

```tcl
create_view -name FUNC -type functional

create_corner -name ss_0p72v_100c
create_corner -name tt_0p77v_25c
create_corner -name ff_0p88v_m40c

update_corner ss_0p72v_100c \
    -timing        [glob $SC7P5T_28/LIB/NLDM/*SS*.lib] \
    -rc_corner     [create_rc_corner -name rcSS \
                       -qx_tech_file $env(BB_ASAP7_QRC_SS)]
update_corner tt_0p77v_25c \
    -timing        [glob $SC7P5T_28/LIB/NLDM/*TT*.lib] \
    -rc_corner     [create_rc_corner -name rcTT \
                       -qx_tech_file $env(BB_ASAP7_QRC_TT)]
update_corner ff_0p88v_m40c \
    -timing        [glob $SC7P5T_28/LIB/NLDM/*FF*.lib] \
    -rc_corner     [create_rc_corner -name rcFF \
                       -qx_tech_file $env(BB_ASAP7_QRC_FF)]
```

> **Multi-V_T note.** Each corner glob `*SS*.lib` / `*TT*.lib` / `*FF*.lib` pulls all V_T
> groups (SLVT/LVT/RVT) together — the STA engine needs all thresholds to resolve cells the
> netlist references. Do NOT restrict to a single V_T at STA time (Genus already chose the V_T;
> STA just has to find the timing for the chosen cell).

## Standalone Tempus flow (engine=tempus)

```tcl
# tempus_<stamp>.tcl
read_mmmc   mmmc_<stamp>.tcl          ;# the recipe above
read_netlist <netlist.v>               ;# flat post-synth / post-route netlist
init_design  <top_module>
read_sdc     <constraints>/<name>.sdc
# post_pd: read_spef <name>.spef       ;# Quantus sign-off SPEF (per-corner via mmmc)

# Per-corner reports (parser segments on `=== CORNER <name> ===`)
puts "=== CORNER ss_0p72v_100c ==="
report_timing -corners ss_0p72v_100c -path_type full_clock -delay_type max > setup_ss_0p72v_100c.rpt
report_timing -corners ss_0p72v_100c -path_type full_clock -delay_type min > hold_ss_0p72v_100c.rpt
# ... repeat for tt_0p77v_25c, ff_0p88v_m40c
```

## Innovus integrated flow (engine=innovus — the path that runs on this box)

The MMMC view/corner setup is created at `init_design` time inside `bb-invoke-innovus` and
travels inside the saved `<name>.enc`. So `innovus_timing.tcl` only does:

```tcl
restoreDesign designs/<name>/pd/<name>.enc.dat <name>
extractRC                       ;# Quantus QRC, uses the rc_corners bound in MMMC
# read_spef <name>.spef         ;# optional external sign-off SPEF (overrides extracted RC)

puts "=== ANALYSIS setup ==="
timeDesign                       ;# reports WNS/TNS per view
puts "=== ANALYSIS hold ==="
timeDesign -hold

puts "=== CORNER ss_0p72v_100c ==="
report_timing -view ss_0p72v_100c -late  > setup_ss_0p72v_100c.rpt
report_timing -view ss_0p72v_100c -early > hold_ss_0p72v_100c.rpt
# ... repeat for tt / ff
```

## Sign-off acceptance

- Setup must close at `ss_0p72v_100c` (worst-case slow / low-V / hot).
- Hold must close at `ff_0p88v_m40c` (best-case fast / high-V / cold).
- **Every** corner `timing_met == true` (WNS ≥ 0) — encoded in the gate as `AND(corners)`.
- Crosstalk delta < 5% of nominal delay (informational, reported via `-crosstalk_delta`).

## Mode → corner set

| Mode | Corners | SPEF | When |
|------|---------|------|------|
| `synth` | `["tt_0p77v_25c"]` | none | post-Genus quick check (Genus already reported TT) |
| `post_pd` | 3 corners (full sign-off) | from Quantus | post-route sign-off (the real STA use) |
