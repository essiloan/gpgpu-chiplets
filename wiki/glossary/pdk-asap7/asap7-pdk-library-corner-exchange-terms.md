---
title: ASAP7 PDK Library Corner and Exchange Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/pdk/asap7/overview/asap7-pdk-positioning-and-authority-boundary.md"
  - "local:wiki/pdk/asap7/assets/asap7-chiplet-server-asset-inventory-and-path-contract.md"
  - "local:wiki/pdk/asap7/lef-lib-qrc/asap7-lef-lib-qrc-binding-contract.md"
  - "local:wiki/pdk/asap7/corners/asap7-mmmc-corner-policy-and-variation-contract.md"
  - "local:wiki/pdk/asap7/limitations/asap7-predictive-pdk-limitations-and-claim-control.md"
  - "local:wiki/source-digests/open-source-eda/openroad-asap7-flow-source-digest-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "physical-design"
  - "sta"
  - "physverify"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "area/eda-tools"
  - "pdk/asap7"
  - "concept/pdk"
  - "concept/glossary"
confidence: high
---

# ASAP7 PDK Library Corner and Exchange Terms

This glossary explains PDK and exchange-format vocabulary used by the ASAP7/Cadence harness notes. It must not be read as proof that the local flow has completed physical implementation.

## PDK and Exchange Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| PDK | process design kit | Collection of technology files, libraries, rules, models and decks for implementation. | ASAP7 assets provide a predictive/open flow context for the harness. | Production foundry enablement. |
| ASAP7 | Arizona State Predictive PDK | Open predictive 7nm design kit family used for research flows. | Local notes bind available ASAP7-like assets on Chiplet_Server. | Certified manufacturing PDK. |
| predictive PDK | research PDK | Process kit intended for academic/research modeling rather than foundry tapeout. | Claim control requires avoiding production-readiness language. | Commercial foundry node. |
| standard-cell library | stdcell lib | Set of characterized cells with layouts, abstracts and timing/power models. | ASAP7 cell selection and view consistency must be checked locally. | RTL primitive library. |
| site | placement site | Legal placement grid unit for standard cells. | Innovus/OpenROAD placement depends on site definitions in LEF/tech data. | Floorplan region. |
| track | routing track | Routing grid line or pitch for metal routing. | Used by floorplan/routing risk notes. | Pipeline track in microarchitecture. |
| Vt option | threshold flavor | Cell threshold-voltage variant trading speed/leakage. | Library policy must state which ASAP7 cell views are allowed. | Supply voltage corner. |
| Liberty | `.lib` | Timing/power library model for cells/macros. | Used by synthesis, STA and timing-driven implementation. | LEF geometry abstract. |
| LEF | library exchange format | Technology and cell abstract geometry format. | Required for physical placement/routing and abstract view loading. | Liberty timing model. |
| DEF | design exchange format | Design placement, routing and floorplan exchange format. | Used for physical implementation handoff and inspection. | RTL netlist. |
| QRC tech | extraction technology | Cadence extraction setup describing process parasitics. | Needed for Quantus/Innovus parasitic extraction when supported locally. | SPEF output. |
| cap table | capacitance table | Approximate parasitic capacitance data for early timing/extraction. | May support early estimation; less complete than signoff extraction. | Liberty pin capacitance only. |
| GDSII | streamout, GDS | Layout stream format for final geometry exchange. | Physical verification and merge notes use streamout vocabulary. | DEF. |
| Calibre deck | DRC/LVS deck | Rule deck for physical verification in Mentor/Siemens Calibre ecosystem. | ASAP7 notes may reference decks, but availability and license must be local facts. | Cadence Pegasus deck. |
| DRC deck | design-rule deck | Rule file checking geometry legality. | Evidence requires actual run and report. | Lint rule file. |
| LVS deck | layout-versus-schematic deck | Rule setup comparing layout connectivity to netlist/schematic. | Required for physical validity claims. | Conformal LEC. |
| PEX | parasitic extraction | Extracting RC parasitics from layout for timing/noise/power analysis. | QRC/SPEF notes define current local extraction boundary. | Logic synthesis. |
| PVT corner | process-voltage-temperature corner | Characterization condition for timing/power variation. | Used by MMMC and ASAP7 corner policies. | Tool scenario without libraries. |
| MMMC view | analysis view | Mode/corner/constraint combination for timing and implementation. | Must match local tool asset availability. | One corner name in a filename. |
| ADN license | advanced-node license | Cadence license feature needed for some advanced-node physical operations. | Current Innovus ASAP7 physical initialization is blocked by ADN license errors. | Generic shell or PATH issue. |
| redistribution boundary | licensing boundary | Limit on copying or publishing PDK/vendor materials. | Source notes should cite public URLs or local inventory, not redistribute restricted content. | Technical incompleteness. |

## Project Guardrails

- Do not claim ASAP7 physical closure while Innovus physical initialization is blocked by ADN license errors.
- Treat local asset inventory as authority for available files and paths.
- Keep Liberty, LEF, QRC, DEF, GDS and decks distinct; they answer different flow questions.
- Public OpenROAD/ASAP7 material can guide vocabulary, but local Cadence behavior must be verified by local runs.

## Read Next

| question | local note |
|---|---|
| What is ASAP7's authority boundary? | `wiki/pdk/asap7/overview/asap7-pdk-positioning-and-authority-boundary.md` |
| What assets exist on Chiplet_Server? | `wiki/pdk/asap7/assets/asap7-chiplet-server-asset-inventory-and-path-contract.md` |
| How are LEF/LIB/QRC views bound? | `wiki/pdk/asap7/lef-lib-qrc/asap7-lef-lib-qrc-binding-contract.md` |
| How are corners handled? | `wiki/pdk/asap7/corners/asap7-mmmc-corner-policy-and-variation-contract.md` |
| What claim limits apply? | `wiki/pdk/asap7/limitations/asap7-predictive-pdk-limitations-and-claim-control.md` |
