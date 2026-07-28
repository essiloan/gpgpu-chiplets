# Innovus Rail-Analysis Flow — cadence_harness

Canonical Tcl structure rendered by `render_voltus_tcl.py`.

## Current Chiplet_Server Reality

2026-07-07 live probe through `ssh Chiplet_Server`:

- `voltus` is not on `PATH`.
- `innovus` resolves to `/data/eda_tools/z_cadence/bin/innovus`; this wrapper is required because
  it supplies `LD_PRELOAD` / `LD_LIBRARY_PATH`.
- Direct install-tree `quantus` exists but direct execution failed with a missing `libzmq.so.5`.
- Innovus help exposes `analyze_rail`, `set_rail_analysis_mode`, `set_rail_analysis_domain`,
  `create_power_pads`, and `report_power_rail_results`.
- Innovus help does not expose `report_em`.

Therefore this skill keeps the historical name `bb-invoke-voltus`, but the current execution
engine is `innovus_rail_analysis`.

## Tcl Skeleton

```tcl
restoreDesign <top> route <design.enc>

read_lib {
  <corner liberty files>
}
read_spef <post_route.spef>

# Optional dynamic activity.
read_activity_file {waves.vcd} -format VCD -set_net_freq true

set_power_analysis_mode -reset

set_rail_analysis_domain -name core_power -pwrnets {VDD} -gndnets {VSS}
set_power_rail_layers_nets -enable_nets {VDD VSS}

set_rail_analysis_mode -reset
set_rail_analysis_mode \
  -method static \
  -accuracy xd \
  -avg_em_analysis true \
  -rms_em_analysis true \
  -peak_em_analysis true \
  -report_voltage_drop true \
  -em_report_line_threshold 1 \
  -em_threshold 0

catch {create_power_pads -net {VDD} -auto_fetch} _bb_power_pad_status
puts "BB_POWER_PAD_STATUS $_bb_power_pad_status"

analyze_rail core_power -type domain -output rail_<stamp>

report_power > power_<stamp>.rpt
report_power_rail_results -plot ir    -filename rail_ir_<stamp>.rpt
report_power_rail_results -plot jpeak -filename rail_jpeak_<stamp>.rpt
report_power_rail_results -plot jrms  -filename rail_jrms_<stamp>.rpt
report_power > power_<stamp>.txt
exit
```

## Command Signatures Verified by Help

| Command | Signature used |
|---------|----------------|
| `analyze_rail` | `analyze_rail <name> -type {domain net} -output <dir>` |
| `set_rail_analysis_mode` | `-method {static dynamic era_static era_dynamic}` + `-accuracy {xd hd}` |
| `set_rail_analysis_domain` | `-name <domain> [-pwrnets <nets>] [-gndnets <nets>]` |
| `create_power_pads` | `-net <net> -auto_fetch` |
| `report_power_rail_results` | `-plot ir|jpeak|jrms|... -filename <file>` |

Do not emit old standalone-Voltus-style forms such as:

- `set_analysis_mode -analysis_type ...`
- `set_multi_vdd_constraint -floorVoltage ...`
- `create_power_pads -auto`
- `analyze_rail -type static|dynamic -voltage ... -report_dir ...`
- `report_em`

## Static vs Dynamic

| Mode | Required input | Rail method |
|------|----------------|-------------|
| static | routed design + SPEF + Liberty | `set_rail_analysis_mode -method static` |
| dynamic | static inputs + VCD/FSDB activity | `read_activity_file ...`; `set_rail_analysis_mode -method dynamic` |

If dynamic mode is requested without activity, `run_voltus.py` returns `ACTIVITY_FILE_MISSING`
before consuming a license.

## Standalone Voltus Upgrade Path

When a real standalone Voltus binary is installed and verified:

1. Update `.claude/references/cadence_tool_versions.md` with the live `voltus -version` output.
2. Re-probe Tcl command signatures from the installed Voltus help.
3. Update `render_voltus_tcl.py` only if the standalone command set differs.
4. Change `run_voltus.py` engine selection and version pin.
5. Run the gate and parser regression tests; do not assume current Innovus rail Tcl is identical.
