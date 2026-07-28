---
title: ASAP7 Cadence Harness Flow Binding Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 Cadence execution policy
source_links:
  - "local:/home/s8/Babel/.claude/scripts/cadence_env.sh"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages:
  - "environment"
  - "synthesis"
  - "lec"
  - "simulation"
  - "place-route"
  - "sta"
  - "extraction"
  - "power"
topic_tags: [pdk/asap7, area/eda-tools, area/physical-design, concept/cadence-flow]
confidence: high
---

# ASAP7 Cadence Harness Flow Binding Contract

## Tool Binding

The local Cadence inventory defines executable reality for Chiplet_Server:

| Function | Default local binding |
|---|---|
| Synthesis | Genus. |
| Simulation | Xcelium `xrun`. |
| Logical equivalence | Conformal LEC via `lec`. |
| Implementation | Innovus through `/data/eda_tools/z_cadence/bin/innovus`. |
| STA | Innovus integrated timing by default; standalone Tempus is not assumed. |
| RC extraction | Innovus `extractRC` using ASAP7 QRC tech file; direct Quantus is not assumed. |
| Rail analysis | Innovus rail-analysis path; standalone Voltus is not assumed. |
| Formal/static checks | JasperGold where licensed and validated. |

Cadence public pages provide product-level role vocabulary. The local inventory and run logs decide what was actually executed.

## Flow Stages

| Stage | ASAP7 inputs | Required outputs |
|---|---|---|
| Synthesis | NLDM Liberty, constraints, RTL filelist | Genus log, area/timing/power summary, unmapped/blackbox report. |
| LEC | RTL, synthesized netlist, library setup | LEC report with pass/fail and blackbox scope. |
| Floorplan | Tech LEF, cell LEF, site, die/core constraints | Floorplan Tcl/log and utilization summary. |
| Place/route | LEF/Lib/MMMC/QRC setup | Innovus logs, congestion/timing/design checks. |
| Extraction | QRC tech file | SPEF/RC report or explicit unavailable marker. |
| Power/rail | Liberty, switching/power intent if available, rail-analysis Tcl | Power/rail reports or documented scope limitation. |
| StreamOut | Layermap, cell GDS, design database | GDS path, stream log, merge manifest. |

## Environment Rules

- Always source `.claude/scripts/cadence_env.sh` before invoking harness validation.
- Preserve provider/runtime environment variables; do not print secrets.
- Record tool versions only through sanitized probes.
- Do not call direct binaries that the inventory marks as unsupported or missing.

## GPGPU Chiplet Constraints

ASAP7 flow work must respect the project architecture:

- single frozen GPGPU RTL IP tree;
- frozen Phase A DRAM AXI VIP semantics;
- HIPI-only external path;
- AXI internal fabric;
- non-coherent software-managed memory;
- wrapper/adapter/shell changes only.

Physical feedback may create tasks for wrapper pipelining, floorplan constraints, pin planning, and clock/reset shell refinement. It must not reopen the frozen core microarchitecture.

## Manifest Schema

Each run should produce a compact manifest:

```yaml
cadence_asap7_run:
  pdk_root: "/home/s8/PDK/asap7"
  pdk_commit: "d24f8b8"
  library: "asap7sc7p5t_28"
  tools:
    synthesis: "genus"
    implementation: "innovus"
  corners:
    timing: ["ss_0p72v_100c", "tt_0p77v_25c", "ff_0p88v_m40c"]
    rc_policy: "typ03 QRC reused unless overridden"
  claims:
    tapeout_signoff: false
```

