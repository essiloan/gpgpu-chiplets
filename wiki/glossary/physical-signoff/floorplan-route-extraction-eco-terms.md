---
title: Floorplan Route Extraction and ECO Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/physical-design/floorplan/floorplan-utilization-macro-and-boundary-contract.md"
  - "local:wiki/physical-design/pin-placement/io-pin-tsv-hipi-placement-contract.md"
  - "local:wiki/physical-design/cts/clock-tree-cts-skew-latency-policy.md"
  - "local:wiki/physical-design/placement-route/placement-congestion-wide-datapath-contract.md"
  - "local:wiki/physical-design/extraction/qrc-spef-parasitic-extraction-contract.md"
  - "local:wiki/physical-design/signoff-checklists/timing-physical-eco-change-control.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "physical-design"
  - "sta"
  - "power"
  - "physverify"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "concept/floorplan"
  - "concept/routing"
  - "concept/extraction"
  - "concept/glossary"
confidence: high
---

# Floorplan Route Extraction and ECO Terms

This glossary expands physical-design vocabulary beyond STA/PDN/DFT into floorplan, pin placement, CTS, route, extraction and ECO control. Current local ASAP7 Innovus physical initialization limitations still apply.

## Implementation Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| floorplan | physical plan | Die/core outline, rows, macros, blockages, pins and power/clock planning context. | Architecture-to-PD handoff needs early floorplan assumptions. | RTL hierarchy. |
| utilization | density | Ratio of placed cell/macro area to available placement area. | Early floorplan metric; must state calculation basis. | Runtime resource use. |
| macro | hard macro | Pre-designed physical block with fixed geometry/ports. | DRAM/VIP or SRAM-like wrappers may create macro-style planning assumptions. | RTL module. |
| blockage | placement/routing blockage | Physical region restricting placement or routing. | Used to reserve package boundary, macro keepouts and power structures. | Protocol backpressure. |
| pin placement | IO placement | Assignment of interface pins/ports around block or die boundaries. | HIPI, DRAM, clock/reset and debug pin placement affects routing and timing. | RTL port declaration. |
| TSV | through-silicon via | Vertical interconnect through a die used in 3D integration contexts. | Planning term for stacked DRAM/package discussions. | On-chip routing via. |
| bump | micro-bump/C4 | Package connection point between die/package/interposer. | Used for future chiplet/package binding vocabulary. | Verilog port. |
| placement | cell placement | Assigning standard cells/macros to legal locations. | Congestion and wide-datapath placement are PD risk terms. | Module instantiation. |
| congestion | routing congestion | Demand exceeding routing capacity in a region/layer. | May force floorplan, pipeline or interface changes. | AXI backpressure. |
| CTS | clock tree synthesis | Physical construction of clock distribution network. | Skew/latency/power terms depend on CTS stage evidence. | RTL clock-gating insertion. |
| skew | clock arrival difference | Difference in clock arrival time between sinks. | CTS and STA metric. | Latency budget for transactions. |
| insertion delay | clock latency | Delay from clock source to sink through clock tree. | Reported by CTS/timing tools. | Pipeline latency. |
| route | detailed route/global route | Physical routing of signal nets over metal layers. | DRC/antenna/ECO policies depend on route stage. | AXI route through fabric. |
| antenna | antenna effect | Manufacturing reliability issue from charge accumulation on interconnect during fabrication. | Routing policy term requiring checks/fixes. | Package antenna. |
| ECO | engineering change order | Controlled post-implementation modification to fix timing/function/physical issues. | Must preserve evidence chain and rerun affected checks. | Ad hoc edit. |
| extraction | RC extraction | Deriving parasitic resistance/capacitance from routed design. | QRC/SPEF contract defines local extraction evidence. | RTL elaboration. |
| SPEF | parasitic file | Standard parasitic exchange format output from extraction. | Drives post-route timing/power analysis. | SDF delay annotation. |
| streamout | GDS export | Export of layout database to GDS/OASIS-like stream. | Needs merge and physical verification boundary. | Catalog generation. |
| physical verification | PV | DRC/LVS/antenna/related layout checks. | Must name tool, decks, inputs and reports. | RTL lint. |
| signoff checklist | closure checklist | Required report/evidence packet for a maturity claim. | Current physical-design wiki uses claim-control matrices. | Passing one tool command. |

## Project Guardrails

- Do not claim physical closure while required physical init/signoff checks are blocked or absent.
- Floorplan terms should cite assumptions and should not imply final die/package dimensions.
- ECO changes must route back to RTL, synthesis, STA, verification and physical evidence as needed.
- Extraction/SPEF evidence requires actual routed design context, not only library availability.

## Read Next

| question | local note |
|---|---|
| How is floorplan scoped? | `wiki/physical-design/floorplan/floorplan-utilization-macro-and-boundary-contract.md` |
| How are HIPI pins planned? | `wiki/physical-design/pin-placement/io-pin-tsv-hipi-placement-contract.md` |
| What CTS terms matter? | `wiki/physical-design/cts/clock-tree-cts-skew-latency-policy.md` |
| How is congestion handled? | `wiki/physical-design/placement-route/placement-congestion-wide-datapath-contract.md` |
| How is ECO controlled? | `wiki/physical-design/signoff-checklists/timing-physical-eco-change-control.md` |
