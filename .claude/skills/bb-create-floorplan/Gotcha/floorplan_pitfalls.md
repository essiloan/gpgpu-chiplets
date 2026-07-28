# Innovus Floorplan Pitfalls (cadence_harness)

Known failure modes of `bb-create-floorplan` (replaces the open-source Magic
deck) and their fixes.

## 1. `Site 'asap7sc7p5t' not found in any LEF`

**Cause:** the cell LEF (which carries the site definition) was not loaded —
only the tech LEF was. Innovus needs both.
**Fix:** the rendered TCL calls `read_tech_lef` before `read_lef { <cell_lef_glob> }`. If the glob `*/LEF/*.lef` matched nothing, the LEF
block is a comment and `create_floorplan` fails downstream. Check that `$SC7P5T_28/LEF/*.lef` matches the r28 cell LEFs.

## 2. `read_netlist` rejects the Genus netlist

**Cause:** Genus wrote the netlist with syntax Innovus' `read_netlist` does not
accept by default (e.g. `-sv` constructs or missing `module` keyword).
**Fix:** Genus `write_verilog -hierarchical` produces a structural Verilog
netlist Innovus reads cleanly. If you see parse errors, re-run Genus with
`write_verilog -hierarchical` (no `-sv`).

## 3. `create_floorplan -utilization` too high → congestion storm

**Cause:** ASAP7 7nm has aggressive metal pitch; util > 0.8 typically
congestes. Innovus will still create the floorplan but `bb-invoke-innovus` will
DRC-fail at route.
**Fix:** the default 0.65 is the sweet spot. If the downstream guru reports
congestion, lower utilization to 0.55–0.60, or add placement blockages around
macro channels.

## 4. `editPin -pin` with bus ranges fails

**Cause:** Innovus editPin accepts `rx_data[7:0]` as a literal only if the port
exists with that exact name in the netlist. A netlist with `rx_data[0]` …
`rx_data[7]` as separate bits needs them expanded.
**Fix:** `render_fp_py.py` passes pin names verbatim from MAS.io_ring; if MAS
uses compact `rx_data[7:0]` and the netlist has flattened bits, expand them in
MAS or the render config. The parser flags io_count mismatch when pad_list and
editPin counts disagree.

## 5. CTS not run — clock tree unbalanced

**Cause:** this skill ONLY declares `ccopt_clock_root`; the actual
`ccopt_design` runs in `bb-invoke-innovus`. Forgetting that leads to a "no CTS"
timing report.
**Fix:** never add `ccopt_design` here — it belongs to the PD stage. The TCL's
`saveDesign` snapshot is the hand-off boundary.

## 6. `init_design -top` wrong module name

**Cause:** MAS top module name ≠ netlist top (e.g. `top` vs `chip_top`).
Innovus aborts with `Cannot find module 'top'`.
**Fix:** the render config takes `top_module` from the caller (usually from
`bb-invoke-genus`'s artifact). Ensure the guru passes the same name Genus
elaborated.

## 7. aspect_ratio confusion

**Cause:** `-aspect_ratio 2.0` means width:height = 2:1 (wide), not area ratio.
**Fix:** default 1.0 (square). Only change when the die is known to be
rectangular (e.g. chiplet aspect from PRD).

## 8. MMMC corners not configured here

**Cause:** trying to add `create_corner` / `update_corner` in the floorplan TCL.
**Cause:** MMMC is `bb-invoke-innovus`'s job (it owns the corner set from
`references/asap7_cadence_corners.md`). Floorplan is corner-agnostic.
**Fix:** keep the floorplan TCL free of MMMC commands. `parse_fp.py` would flag
them as UNKNOWN_COMMANDS.

## 9. Magic→Innovus: no `place_io`/`add_clock_buffer`

**Cause:** someone copy-pasted the old Magic deck.
**Fix:** command mapping is fixed:
  `readspice`→`read_netlist`, `tech load`→`read_lef`+`read_tech_lef`,
  `floorplan -utilization`→`create_floorplan -utilization ... -site`,
  `place_io -side`→`editPin -side`, `add_clock_buffer`→(none, ccopt_design in
  bb-invoke-innovus).
