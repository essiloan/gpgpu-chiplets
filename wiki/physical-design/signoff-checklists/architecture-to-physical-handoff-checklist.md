---
title: Architecture to Physical Handoff Checklist
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets architecture physical handoff
source_links:
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "local:/home/s8/Babel/wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "synthesis"
  - "lec"
  - "physical-design"
  - "sta"
  - "power"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "area/eda-tools"
  - "pdk/asap7"
  - "concept/handoff"
  - "concept/signoff"
confidence: high
---

# Architecture to Physical Handoff Checklist

## Purpose

This checklist turns architecture assumptions into physical-flow inputs and report expectations for Genus/Innovus/Conformal/STA/power work in the local Babel harness.

## Required Architecture Inputs

| Input | Why physical flow needs it |
|---|---|
| Top module and hierarchy | Synthesis filelist, blackbox policy, floorplan partitions. |
| Clock/reset list | SDC, CDC, reset timing and gating assumptions. |
| Frozen core boundary | Prevents accidental GPGPU/DRAM core edits. |
| Wide datapath map | Congestion and timing risk for 1024-bit paths. |
| Memory/TSV/HIPI model status | Distinguishes real RTL, behavioral model and future PHY. |
| Register/address source | CSR decode and generated docs consistency. |
| Power/thermal hooks | Power analysis and rail/thermal status planning. |
| Verification status | Avoids physically implementing unverified architecture. |

## Handoff Package

```text
arch_spec/
  SYS/physical_flow_contract.md
  SYS/package_phy_thermal_contract.md
  ID/address_map.yaml
  REG/system_registers.rdl
mas/
  mas.json
constraints/
  gpgpu_chiplets.sdc
reports/
  architecture_handoff_checklist.md
```

## Gate Questions

- Are all blackboxes/models named and justified?
- Is `CLK_SYS=500 MHz` represented in constraints?
- Are optional clocks and resets listed?
- Are generated registers available before synthesis?
- Is the DRAM VIP clearly marked non-product and possibly non-synthesizable?
- Does floorplan know which boundaries are HIPI, DRAM/TSV, debug and host-visible?
- Are timing exceptions source-backed rather than invented late?
- Are physical non-goals stated: no tapeout, no product HBM PHY, no foundry signoff?

## Evidence Expectations

| Stage | Evidence |
|---|---|
| Synthesis | Genus log, unmapped cells, area/timing summary, constraint report. |
| LEC | Conformal result or scoped limitation. |
| Floorplan | Innovus floorplan script, utilization, boundary notes. |
| Place/route | Innovus logs, congestion, route status. |
| STA | MMMC timing reports using local ASAP7 views. |
| Power | Activity assumption and report. |
| GDSII | streamOut log and artifact path if generated. |

## Blockers

- Unverified reset during outstanding transaction policy.
- Missing address/register single source.
- Banned feature present in MAS or RTL.
- GPGPU/DRAM core parameter drift.
- No SDC for primary clock.
- Ambiguous behavioral model treated as product RTL.

