# QRC / SPEF Setup — cadence_harness

Canonical QRC setup rendered by `render_quantus_tcl.py`.

## Current Chiplet_Server Reality

2026-07-07 live probe:

- `quantus` is not on `PATH`.
- A direct install-tree `quantus` binary exists under the Innovus tree, but direct execution failed
  with a missing `libzmq.so.5`.
- `/data/eda_tools/z_cadence/bin/innovus` is a wrapper that supplies the required library setup.

Therefore `bb-invoke-quantus` runs QRC through:

```bash
innovus -no_gui -files quantus_<stamp>.tcl
```

The Tcl uses Innovus/QRC commands:

```tcl
restoreDesign <cell> route <design.enc>
set_qrc_tech_file $env(BB_ASAP7_QRC_TECH_FILE)
setExtractRCMode -engine postRoute -effortLevel medium
extractRC
write_spef <top>_<corner>.spef
report_rc > qrc_<stamp>.txt
exit
```

## Corner Binding

| Corner | QRC tech file glob |
|--------|--------------------|
| `ss_0p72v_100c` | `$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06` |
| `tt_0p77v_25c` | `$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06` |
| `ff_0p88v_m40c` | `$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06` |

Use the same corner binding in Innovus MMMC timing and post-route SPEF generation. A mismatched
QRC tech file silently corrupts timing and rail-analysis evidence.

## Output Use

| Consumer | Use of SPEF |
|----------|-------------|
| `bb-invoke-tempus --engine innovus` | post-route MMMC timing |
| `bb-invoke-voltus` | rail-analysis IR/power/current-density |
| standalone Tempus/Voltus future upgrade | same artifact, after tool availability is verified |

## Effort Policy

| Effort | Use | Trade-off |
|--------|-----|-----------|
| `low` | quick debug only | may miss coupling detail |
| `medium` | default research-flow closure | balanced runtime/accuracy |
| `high` | final rerun for marginal timing/IR cases | slower; use when evidence justifies |

## Standalone Quantus Upgrade Path

When a real standalone `quantus` command is installed and verified:

1. Update `.claude/references/cadence_tool_versions.md`.
2. Probe `quantus -help` / command signatures.
3. Update `run_quantus.py` and this note.
4. Re-run parser/gate tests and at least one small design extraction.

Do not assume the current Innovus wrapper Tcl is automatically valid for standalone Quantus.
