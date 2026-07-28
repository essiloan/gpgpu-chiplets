# Innovus Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-innovus` and their fixes.

## 1. LEF loaded cell-first → `init_design` rejects via / overlapping site errors

**Cause:** ASAP7 needs the **tech LEF first** (it defines layers, vias, sites); cell LEFs
reference those sites. The `ASAP7_Cadence_调研报告.md` appendix A globs cell LEFs first and
appends tech after — that ordering is wrong for Innovus 25.12 (`asap7_cadence_assets.md`
documents tech-first).
**Fix:** The renderer emits `[list <tech.lef> {*}[glob …/scaled/*.lef]]` so tech is first. If
you hand-edit the TCL, keep tech first; do not copy the appendix's cell-first order back.

## 2. `extractRC` numbers disagree with standalone Quantus / Tempus sign-off

**Cause:** QRC tech file not bound per corner. Without `create_rc_corner -qx_tech_file`, every
corner uses the default rc_corner and extraction is wrong for SS/FF.
**Fix:** Each `update_corner` must carry `-rc_corner [create_rc_corner -name rcXX -qx_tech_file
<…/qrcTechFile_<slow|typ|fast>_…>]`. The renderer's MMMC block does this for all three corners;
see `innovus_flow_template.md`. This is exactly the recipe in
`asap7_cadence_corners.md`.

## 3. NanoRoute collides with the power grid (DRC storm on M8/M9)

**Cause:** Signal routing allowed on the power layers.
**Fix:** `setNanoRouteMode -routeBottomRoutingLayer M2 -routeTopRoutingLayer M7`. M1 is
intra-cell only, M8/M9 are reserved for the PDN (`addRing`/`addStripe`). The appendix's
`routeTopRoutingLayer 9` is wrong for this harness — corrected to M7 in the renderer.

## 4. `ccopt_design` makes timing worse (or inserts impossible buffers)

**Cause:** useful skew pushed past the clock period, or CTS buffers selected from a V_T not
loaded for that corner.
**Fix:** Keep `-usefulSkew CCC` (enabled in `setOptMode`) — it is the 25.12 default and usually
helps. If hold regresses, run `optDesign -postRoute -hold`. For CTS buffer selection, the
multi-V_T liberty must be read at every corner (the MMMC block does this); never restrict CTS
to RVT-only.

## 5. `streamOut` produces an empty or DRC-failing GDS

**Cause:** Missing `-mapFile` (layer mapping), or `-merge` glob doesn't hit the cell GDS
(`$SC/GDS/*.gds`), so the output has no standard-cell geometry.
**Fix:** `render_innovus_tcl.py` now fails before TCL generation if the selected `-mapFile`
does not exist. Set `BB_ASAP7_STREAMOUT_MAP` or pass `--streamout-map` to a real ASAP7 layer map.
Then verify that `ls $SC/GDS/*.gds` returns the cell layouts. `-merge [glob $SC/GDS/*.gds]` MUST resolve or the
GDS has abstracts only. `parse_innovus.py` checks `gds_size_bytes > 0` and reports
`artifact missing` otherwise.

## 6. `Checking out license …` then hang / abort

**Cause:** No Innovus license seat (`CDS_LIC_FILE` wrong or all seats busy). Innovus is the
most expensive license in the flow.
**Fix:** `lmstat -a -c $CDS_LIC_FILE -feature Innovus`. The runner classifies this as
`LICENSE_CHECKOUT_FAILED` → `escalate-user` (not auto-fixable, see SKILL.md table).

## 7. Timeout on a flat full flow (init → streamOut)

**Cause:** One Innovus run doing floorplan+place+cts+route+opt+extract+streamout on a big
design exceeds `BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS` (default 7200 s).
**Fix:** Use `--action` to run a subset and `saveDesign`/`restoreDesign` between phases, or
raise `BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS`. The runner returns `INNOVUS_TIMEOUT` and the log
tail shows `exit:124`.

## 8. Headless: `No DISPLAY environment variable set`

**Cause:** Innovus tries the GUI by default.
**Fix:** Always invoke `innovus -no_gui -files <tcl>`. The runner passes `-no_gui`.

## 9. `timeDesign` reports "no paths" / empty timing tables

**Cause:** SDC read before `init_design`, or clock/create_clock missing in the SDC.
**Fix:** Order is MMMC → `init_design` → `read_sdc`. The renderer enforces this. If the SDC
itself lacks `create_clock`, `bb-create-sdc` must regenerate it.

## 10. Corner names with wrong casing / decimal

**Cause:** e.g. `tt_0p7v_25c` (loses precision), `TT_0p77V_25C` (case), decimal point.
**Fix:** Use the canonical lowercase `0p77` form from `asap7_cadence_corners.md`. The renderer
hard-codes the three canonical names; passing any other to `--corners` is rejected.
