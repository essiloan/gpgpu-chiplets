---
title: IO Pin TSV and HIPI Placement Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness IO pin placement for chiplet boundaries
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "https://si2.org/lef-def-downloads/"
  - "https://openroad.readthedocs.io/en/latest/main/src/ppl/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [floorplan, pin-placement, physical-design]
topic_tags: [area/physical-design, concept/pin-placement, area/chiplet]
confidence: high
---

# IO Pin TSV and HIPI Placement Contract

## Purpose

Pin placement must make architecture boundaries visible to physical design. For this project,
the critical boundaries are HIPI, DRAM/TSV, management/debug, clock/reset, power and DFT.

## Pin Classes

| Class | Examples | Placement rule |
|---|---|---|
| HIPI data/control | link data, valid/ready, sideband status. | Group on the HIPI-facing edge; no fallback D2D group. |
| DRAM/TSV model | AXI memory, bank select, DRAM status. | Group on memory-facing side; mark as model-level if not real PHY. |
| Clock/reset | `clk_sys`, resets, test clocks. | Keep roots accessible for CTS and CDC review. |
| Management/debug | CSR, lifecycle, RAS, debug access. | Keep separate from high-swing data groups when possible. |
| Power/ground | VDD/VSS pins or pads in abstract planning. | Must align with PDN plan and rail-analysis assumptions. |
| DFT/test | test mode, loopback, wrapper controls. | Must not be optimized away or mixed with normal data semantics. |

## Required Pin Plan Fields

```yaml
pin_plan:
  version:
  source:
  units:
  boundary_edges:
    north:
    south:
    east:
    west:
  pin_groups:
    - name:
      class:
      direction:
      edge:
      layer:
      spacing:
      count:
      model_status:
  waived_pins:
```

## Review Checklist

- Do pin groups map to MAS interfaces by name?
- Are HIPI pins the only external D2D pins?
- Are model-only DRAM/TSV pins labeled as model-only?
- Are reset/debug pins reachable when datapath traffic is blocked?
- Does the pin plan avoid forcing all 1024-bit buses through one congested edge?
- Is every manual pin placement reproducible from a TCL fragment or MAS-derived file?

