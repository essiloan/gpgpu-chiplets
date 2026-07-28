# Genus TCL Template — ASAP7 (cadence_harness)

Canonical synthesis TCL structure rendered by `render_genus_tcl.py`. Reference for the agent
when debugging or hand-tuning a Genus run.

```tcl
# 1. Search paths
set_db lib_search_path [list $SC7P5T_28/LIB/NLDM]

# 2. Multi-V_T liberty — read ALL V_T (SLVT/LVT/RVT) so Genus can size by threshold
read_lib [glob $SC7P5T_28/LIB/NLDM/*TT_RVT_*.lib \
              $SC7P5T_28/LIB/NLDM/*TT_LVT_*.lib \
              $SC7P5T_28/LIB/NLDM/*TT_SLVT_*.lib]

# 3. LEF for PLE — tech LEF first, then cell LEFs
read_lef  [glob $SC7P5T_28/LEF/*.lef]
read_tech_lef $SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef

# 4. RTL
read_hdl -sv [glob rtl/*.sv]
elaborate <top>

# 5. PLE — ASAP7 MANDATORY (else netlist won't route in Innovus)
set_attr -module <top> enable_ple true

# 6. Constraints
read_sdc constraints/<name>.sdc

# 7. Synthesize (3-step: gen → map → opt)
set_db syn_global_effort medium
syn_gen
syn_map
syn_opt

# 8. Outputs
write_verilog -hierarchical synth/netlist.v
write_sdf     synth/<top>.sdf
report_timing > synth/timing.rpt
report_area   > synth/area.rpt
report_power  > synth/power.rpt
```

## Key commands (quick reference)

| Command | Purpose |
|---------|---------|
| `read_lib` | load NLDM liberty (timing/power) |
| `read_lef` / `read_tech_lef` | load physical abstract for PLE |
| `read_hdl -sv` | read SystemVerilog RTL |
| `elaborate` | elaborate top module |
| `set_attr enable_ple true` | enable Physical Layout Estimator |
| `read_sdc` | read timing constraints |
| `syn_gen` / `syn_map` / `syn_opt` | generic / mapping / optimization |
| `write_verilog -hierarchical` | emit gate-level netlist |
| `write_sdf` | emit SDF for gate-level sim |

## Version-specific notes (Genus 25.12)

- Use `set_db` (modern), NOT the legacy `set_attribute` / `set_target_library` (those are
  rejected by 25.12 — see `genus_pitfalls.md`).
- `-no_gui` is mandatory in headless mode (no DISPLAY).
- License feature name: `Genus_Synthesis`.
