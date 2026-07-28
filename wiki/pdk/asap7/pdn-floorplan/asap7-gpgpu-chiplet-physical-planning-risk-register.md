---
title: ASAP7 GPGPU Chiplet Physical Planning Risk Register
type: design-note
status: reviewed
scope: gpgpu_chiplets ASAP7 physical implementation risk management
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "floorplan"
  - "place-route"
  - "sta"
  - "signoff"
topic_tags: [pdk/asap7, area/chiplet, area/physical-design, concept/risk-register]
confidence: high
---

# ASAP7 GPGPU Chiplet Physical Planning Risk Register

## Scope

This risk register maps ASAP7 physical-flow issues to the frozen `gpgpu_chiplets` architecture boundary. It is intended for PRD/ARCH/MAS and implementation handoff reviews.

## Risk Register

| ID | Risk | Evidence trigger | Allowed mitigation | Forbidden mitigation |
|---|---|---|---|---|
| PDK-R1 | `CLK_SYS=500 MHz` timing fails in wrapper or fabric. | Genus/Innovus timing report. | Add wrapper pipeline/register slices, refine constraints, rebalance AXI paths. | Modify GPGPU core pipeline semantics. |
| PDK-R2 | Wide memory datapath causes route congestion. | Innovus congestion or DRC reports. | Floorplan channels, pin grouping, wrapper staging, crossbar placement constraints. | Change DRAM VIP core protocol or GPGPU memory port semantics. |
| PDK-R3 | Typ03 QRC reuse hides RC corner variation. | MMMC report shows same QRC file for all corners. | State limitation and add calibrated QRC files if available. | Claim full RC-corner signoff. |
| PDK-R4 | Missing Calibre deck blocks DRC/LVS/PEX claims. | No real `.rul` deck and no executable probe. | Mark as no-tapeout Innovus-check flow. | Claim Calibre clean signoff. |
| PDK-R5 | GDS merge misses a Vt family. | StreamOut log or missing-cell inventory. | Add required GDS family and rerun StreamOut. | Ignore missing cells in final handoff. |
| PDK-R6 | Low-Vt overuse increases leakage. | Power report or Vt mix report. | Constrain low-Vt to critical paths. | Globally force low-Vt for all wrapper logic without PPA review. |
| PDK-R7 | HIPI boundary pins conflict with physical routing. | Floorplan/pin placement reports. | Reorder wrapper pins and create boundary corridors. | Add non-HIPI fallback interfaces. |
| PDK-R8 | DRAM VIP model boundary is mistaken for real HBM/TSV PHY. | Documentation or signoff wording. | Label Phase A VIP and separate 3D DRAM contract. | Claim real TSV/HBM PHY implementation. |

## Review Gates

At each physical milestone, review:

- architecture constraints still match the idea document;
- PDK binding matches `/home/s8/PDK/asap7`;
- timing corner policy is visible;
- PDK limitations are in the report;
- wrapper-only design changes are listed;
- open risks have owners or deferral notes.

## Escalation Rules

Escalate to architecture review when:

- wrapper-only timing fixes cannot meet the target;
- the memory/interface width creates infeasible floorplan pressure;
- a required PDK collateral item is missing;
- a report would otherwise require a banned feature or a false signoff claim.

