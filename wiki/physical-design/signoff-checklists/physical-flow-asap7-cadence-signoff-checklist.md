---
title: ASAP7 Cadence Physical Flow Signoff Checklist for GPGPU Chiplet
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets physical-flow
source_links:
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "lec"
  - "physical-design"
  - "sta"
  - "power"
  - "physverify"
  - "gdsii"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "area/eda-tools"
  - "pdk/asap7"
  - "concept/signoff"
  - "status/design-relevant"
confidence: high
---

# ASAP7 Cadence Physical Flow Signoff Checklist for GPGPU Chiplet

## Scope

This checklist maps the `gpgpu_chiplets` no-tapeout physical goal to the actual Babel/Cadence harness. Local server references and tool reports remain canonical for executable commands and versions. Public Cadence pages only provide product-level context.

## Local Tool Reality

Use local references for current versions:

- Genus for synthesis.
- Xcelium for simulation and coverage.
- Innovus for P&R, integrated timing, QRC extraction and rail-analysis.
- Conformal LEC for logical equivalence.
- JasperGold for formal/static/CDC where licensed.
- ASAP7 assets through `.claude/references/asap7_*`.

Standalone Tempus, Voltus, Pegasus, Assura, Calibre and direct Quantus-on-PATH are not assumed unless a live server probe proves availability.

## Required Evidence by Stage

| Stage | Required evidence |
|---|---|
| RTL freeze | Filelist, forbidden-path diff, parameter override scan for frozen GPGPU/DRAM cores. |
| Lint/static | slang or JasperGold lint report, no unreviewed fatal warnings. |
| CDC/RDC | Clock/reset domain inventory and CDC report or documented single-clock Phase A. |
| Synthesis | Genus log, area/timing/power summary, constraint report, unmapped/blackbox review. |
| LEC | Conformal report between RTL and synthesized netlist, or documented scope if wrappers only. |
| Floorplan | Innovus floorplan script, die/core size, macro/blackbox assumptions, IO/TSV/HIPI boundary notes. |
| Placement/route | Innovus logs, congestion, utilization, DRC/connectivity checks. |
| STA/MMMC | Innovus timing reports for ASAP7 corners/views used by harness. |
| Extraction | Innovus extractRC/QRC evidence if enabled. |
| Power/rail | Power report and rail-analysis evidence if enabled; otherwise limitation noted. |
| GDSII | streamOut log and generated GDSII path. |

## GPGPU-Specific Physical Risks

- The frozen GPGPU tree is large and generated; full physical closure may require hierarchy, blackboxing or staged wrapper-first closure.
- 1024-bit memory datapath can dominate routing congestion.
- DRAM TSV boundary is architectural/model-level in Phase A, not a real HBM PHY.
- HIPI endpoint is behavioral or logic-level unless a real PHY exists.
- `CLK_SYS=500 MHz` is an architecture target; failing paths must be traced to wrapper/core/model boundary before changing core RTL.

## Checklist Before PD Handoff

```text
[ ] PRD/ARCH/MAS use the same top module name.
[ ] Frozen GPGPU/DRAM core paths are unchanged.
[ ] Wrapper-only RTL changes are listed.
[ ] SDC defines clk_sys and resets.
[ ] Address/register map source hash is recorded.
[ ] All blackboxes and abstracts are named.
[ ] Physical non-goals are explicit: no real TSV/HBM PHY, no tapeout signoff.
[ ] Reports directory contains stage logs and manifests.
```

## Non-Goals

Do not claim foundry signoff, product LVS, product IR/EM closure, package SI/PI closure, thermal signoff or IEEE/JEDEC compliance from this no-tapeout ASAP7 flow. Treat those as architecture planning and report-generation targets unless proper tool decks and evidence exist.

