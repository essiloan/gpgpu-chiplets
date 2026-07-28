---
title: ASAP7 Cell View Consistency and Gate-Level Simulation Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 standard-cell multi-view consistency
source_links:
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/LEF"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/LIB/NLDM"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/GDS"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/Verilog"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/CDL"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "lec"
  - "simulation"
  - "place-route"
  - "streamout"
topic_tags: [pdk/asap7, area/verification, area/physical-design, concept/gate-level-simulation]
confidence: high
---

# ASAP7 Cell View Consistency and Gate-Level Simulation Contract

## Purpose

Standard-cell views must agree across logical, timing, physical, and layout domains. A run that mixes inconsistent views can produce apparently clean reports that are not meaningful.

## View Map

| View | Local r28 source | Primary use |
|---|---|---|
| Liberty NLDM | `$SC7P5T_28/LIB/NLDM/*.lib` | Synthesis, timing, power estimation. |
| LEF | `$SC7P5T_28/LEF/*.lef` | Placement, routing, abstract geometry. |
| GDS | `$SC7P5T_28/GDS/*.gds` | StreamOut merge. |
| Verilog | `$SC7P5T_28/Verilog/*.v` | Gate-level simulation. |
| CDL | `$SC7P5T_28/CDL/*.cdl` | LVS reference when qualified decks and tools exist. |

## Consistency Rules

- Use one library revision per run: r28 for this harness.
- Keep Liberty and LEF Vt families aligned.
- Keep GDS merge families aligned with placed cell families.
- Use Verilog models matching the selected cell naming convention.
- Record any excluded cell group, especially `SRAM` views.

## Gate-Level Simulation Policy

Gate-level simulation is useful after synthesis or place/route when:

- the netlist is generated from the same Liberty family used by simulation models;
- cell model filelists are explicit and reproducible;
- reset behavior and X-propagation expectations are documented;
- timing-annotation scope is clear: zero-delay GLS, SDF GLS, or functional-only library check.

For Phase A, GLS should focus on wrappers, adapters, and top-level connectivity. It must not become a reason to rewrite the frozen GPGPU core.

## LEC Boundary

Conformal LEC compares RTL and synthesized netlist. The cell library provides implementation primitives, but the LEC proof still needs:

- identical RTL source list;
- stable synthesis constraints;
- no unreviewed blackbox changes;
- consistent clock/reset definitions;
- wrapper-only change list for the frozen IP boundary.

## View Inventory Manifest

Each physical run should emit a manifest with:

```yaml
asap7_views:
  root: "/home/s8/PDK/asap7"
  library: "asap7sc7p5t_28"
  liberty_nldm_count: 60
  lef_count: 8
  gds_count: 4
  verilog_count: 20
  cdl_count: 4
  qrc_files:
    - "qrcTechFile_typ03_scaled4xV06"
    - "qrcTechFile_typ03_unscaledV02"
```

## Failure Examples

| Failure | Required response |
|---|---|
| Placed cell has no GDS merge view | Mark StreamOut incomplete and identify the missing cell family. |
| Liberty cell absent from Verilog model | Block GLS until model filelist is fixed. |
| LEF site mismatch | Block floorplan and verify tech LEF load order. |
| CDL available but LVS deck absent | Do not claim LVS; record CDL-only readiness. |

