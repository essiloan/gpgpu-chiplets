# Innovus TCL Flow Template — ASAP7 (cadence_harness)

Canonical ASAP7 Place&Route TCL structure rendered by `render_innovus_tcl.py`. Adapted from
the `ASAP7_Cadence_调研报告.md` appendix A (lines 826–936) with **two corrections** baked in
per the cadence_harness references:

1. **MMMC corners tightened** to the canonical sign-off set
   (`ss_0p72v_100c / tt_0p77v_25c / ff_0p88v_m40c`) — see `asap7_cadence_corners.md`. The
   report appendix used the loose `tt_0p7v_25c / ss_0p63v_100c / ff_0p77v_m40c`; do NOT copy
   those back.
2. **NanoRoute signal layer range = M2..M7** (`routeBottomRoutingLayer M2`,
   `routeTopRoutingLayer M7`). The appendix used `2..9`, which collides with the M8/M9 power
   layers — M1 is intra-cell, M8/M9 reserved for power (see `asap7_cadence_assets.md`).

Reference for the agent when debugging or hand-tuning an Innovus run.

```tcl
# 0. Globals
set PDK $env(ASAP7_ROOT)
set SC  $PDK/asap7sc7p5t_28

# 1. MMMC — 3 corners × liberty + QRC rc_corner  (BEFORE init_design)
create_view -name FUNC -type functional
create_corner -name ss_0p72v_100c
create_corner -name tt_0p77v_25c
create_corner -name ff_0p88v_m40c
update_corner ss_0p72v_100c -timing [glob $SC/LIB/NLDM/*SS*.lib] \
    -rc_corner [create_rc_corner -name rcSS -qx_tech_file $env(BB_ASAP7_QRC_SS)]
update_corner tt_0p77v_25c -timing [glob $SC/LIB/NLDM/*TT*.lib] \
    -rc_corner [create_rc_corner -name rcTT -qx_tech_file $env(BB_ASAP7_QRC_TT)]
update_corner ff_0p88v_m40c -timing [glob $SC/LIB/NLDM/*FF*.lib] \
    -rc_corner [create_rc_corner -name rcFF -qx_tech_file $env(BB_ASAP7_QRC_FF)]

# 2. init_design — LEF list has tech LEF FIRST, then cell LEFs (mandatory order)
init_design -netlist  $DESIGN.syn.v \
            -lef      [list $SC/techlef_misc/asap7_tech_1x_201209.lef \
                           {*}[glob $SC/LEF/*.lef]] \
            -top      $TOP
read_sdc $DESIGN.sdc

# 3. Floorplan + IO pins
floorplan -core_margin 8 8 8 8 -site asap7sc7p5t -util 0.6
editPin -fixOverlap 1 -side Top    -layer 9 -spreadType center -spacing 0.2 -pin [list clk]
editPin -fixOverlap 1 -side Bottom -layer 8                                 -pin [dbGet top.allIos.name]

# 4. Power ring + stripes  (see asap7_pdn.md)
addRing   -nets {VDD VSS} -width 0.5 -spacing 0.2 -layer {top M9 bottom M9 left M8 right M8}
addStripe -nets {VDD VSS} -layer M8 -width 0.5 -spacing 0.5 -set_to_set_distance 10 -start_with first
addStripe -nets {VDD VSS} -layer M9 -width 0.5 -spacing 0.5 -set_to_set_distance 10 -start_with first

# 5. Placement
setPlaceMode -congEffort medium -timingDriven true -place_global_reorder_chain true
placeDesign

# 6. CTS (ccopt, useful skew)
setCTSMode -engine ck
createCTSFile -out ccopt.spec.tcl
ccopt_design

# 7. Routing (NanoRoute, M2..M7 signal, timing+SI driven)
setNanoRouteMode -routeBottomRoutingLayer M2 -routeTopRoutingLayer M7
setNanoRouteMode -routeWithTimingDriven true -routeWithSiDriven true
setNanoRouteMode -droutePostRouteSpreadWire true
routeDesign

# 8. Post-route opt
setOptMode -fixDRC true -fixFanoutLoad true -usefulSkew CCC
optDesign -postRoute -expandedViews

# 9. RC extraction (Quantus via extractRC) + timing sign-off
extractRC
timeDesign -prefix postRoute
timeDesign -prefix postRoute -hold
report_timing -path_type full_clock -delay_type max > setup.rpt
report_timing -path_type full_clock -delay_type min > hold.rpt
reportArea > area.rpt

# 10. Output
defOut   -floorplan -placement -routing $DESIGN.def
saveDesign $DESIGN.enc
streamOut $DESIGN.gds -mapFile asap7.streamOut.map -merge [glob $SC/GDS/*.gds] \
          -units 1000 -libName asap7

# 11. DRC / connectivity
verify_drc          -limit 1000 > drc.rpt
verifyConnectivity  -noAntenna -error 1000 > conn.rpt
summaryReport -outfile summary.rpt
```

## Per-phase command reference

| Phase | Command | Purpose |
|-------|---------|---------|
| MMMC | `create_corner` / `update_corner` / `create_rc_corner` | bind liberty + QRC per corner |
| init | `init_design -netlist -lef -top` | load netlist + LEF into corner-aware DB |
| init | `read_sdc` | timing constraints (after init_design) |
| floorplan | `floorplan -util -site -core_margin` | core area + site rows |
| floorplan | `editPin -side -layer` | IO pin placement (ASAP7 has no IO-pad lib) |
| pdn | `addRing -nets {VDD VSS} -layer {top M9 … M8}` | core power ring |
| pdn | `addStripe -nets {VDD VSS} -layer M8/M9` | core power straps |
| place | `setPlaceMode` / `placeDesign` | global + detail placement |
| cts | `setCTSMode` / `createCTSFile` / `ccopt_design` | clock-tree synthesis (useful skew) |
| route | `setNanoRouteMode` / `routeDesign` | signal routing (NanoRoute) |
| opt | `setOptMode` / `optDesign -postRoute` | post-route DRC/timing repair |
| extract | `extractRC` | Quantus parasitic extraction → SPEF |
| report | `timeDesign` / `report_timing` / `reportArea` | per-corner setup/hold + area |
| streamout | `defOut` / `saveDesign` / `streamOut -mapFile -merge` | DEF + .enc + GDSII |
| verify | `verify_drc` / `verifyConnectivity` | DRC + connectivity sign-off |

## Action → phase mapping (`render_innovus_tcl.py --action`)

| action | emits |
|--------|-------|
| `init` | MMMC + `init_design` + `read_sdc` (or `restoreDesign` if `--restore-design`) |
| `floorplan` | `floorplan` + `editPin` + `addRing` + `addStripe` |
| `place` | `setPlaceMode` + `placeDesign` |
| `cts` | `setCTSMode` + `createCTSFile` + `ccopt_design` |
| `route` | `setNanoRouteMode` + `routeDesign` |
| `opt` | `setOptMode` + `optDesign -postRoute` |
| `extract` | `extractRC` + `timeDesign` (+hold) + `report_timing` + `reportArea` |
| `streamout` | `defOut` + `saveDesign` + `streamOut` |
| `verify_drc` | `verify_drc` + `verifyConnectivity` + `summaryReport` |

Subset runs require `--restore-design <path>.enc` so the DB is loaded via `restoreDesign`
instead of a fresh `init_design`.

## Version-specific notes (Innovus 25.12)

- `-no_gui` is mandatory in headless mode (no DISPLAY); the runner always passes it.
- `create_rc_corner -qx_tech_file` is what binds ASAP7 QRC to each corner — without it
  `extractRC` uses a default rc_corner and Quantus sign-off disagrees.
- License feature name: `Innovus` (checked out at startup). A failure surfaces as
  `LICENSE_CHECKOUT_FAILED` in `run_innovus.py`.
- `ccopt_design` replaces the legacy `ckclock_tree` flow; useful skew is on by default in 25.12.
