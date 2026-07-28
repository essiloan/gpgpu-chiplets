---
title: Physical Design Enterprise Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness physical-design enterprise retrieval
source_links:
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "https://openroad.readthedocs.io/"
  - "https://si2.org/lef-def-downloads/"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [knowledge-base, physical-design, signoff]
topic_tags: [area/physical-design, area/eda-tools, concept/provenance, concept/source-quality]
confidence: high
---

# Physical Design Enterprise Source Map

## Purpose

This map routes agents to high-quality physical-design references while preserving the local
`cadence_harness` truth boundary. Public tool pages and community documentation define
capability vocabulary. The local server probes define what can actually be executed on
`Chiplet_Server`.

## Authority Order

| Rank | Source family | Use | Do not use for |
|---|---|---|---|
| 1 | Local harness probes and skill docs | Installed versions, command wrappers, known blockers, report contracts. | Generalizing to another Cadence installation. |
| 2 | Local ASAP7 inventory and PDK binding notes | LEF/Lib/QRC/GDS path names, corner naming, predictive-PDK limits. | Product foundry signoff claims. |
| 3 | Cadence official product pages | Tool roles: Innovus implementation, Tempus STA, Quantus extraction, Voltus power integrity, Pegasus physical verification. | Claiming these standalone tools are installed on this server. |
| 4 | Standards and industry organizations | Power intent, LEF/DEF interchange, 3D DFT, heterogeneous integration concern discovery. | Replacing licensed standards text or foundry decks. |
| 5 | OpenROAD and ASAP7 community docs | Cross-checking stage vocabulary and open implementation flow concepts. | Overriding the Cadence harness execution contract. |

## Source Families

| Family | Representative sources | Project interpretation |
|---|---|---|
| Cadence digital implementation | Innovus, Genus, Tempus, Quantus, Voltus, Pegasus pages. | Use for enterprise terminology and stage responsibilities. Current server execution remains limited by license and PATH probes. |
| Local Cadence harness | `bb-invoke-innovus`, `cadence_tool_versions`, `cadence_flow_overview`. | Authoritative for command names, wrapper behavior and output JSON. |
| ASAP7 binding | `asap7_cadence_assets`, `asap7_cadence_corners`, server PDK inventory. | Authoritative for local r28 assets and the typ03 QRC reuse policy. |
| LEF/DEF | Si2 LEF/DEF downloads and language reference. | Establishes file-format vocabulary for library and routed-design interchange. |
| Low-power intent | IEEE 1801 / UPF public availability notices and tool support context. | Defines the power-intent class of concerns; Phase A uses simple VDD/VSS unless CPF/UPF collateral is supplied. |
| Chiplet package | TSMC 3DFabric, Heterogeneous Integration Roadmap, Cadence Integrity 3D-IC. | Used for concern discovery only: thermal, PDN, bump/TSV, SI/PI and multi-die planning. |
| Open implementation | OpenROAD docs and ASAP7 repository. | Useful for stage checklists and research-flow concepts; not a substitute for local Cadence evidence. |

## Local Reality Gate

The current server has Innovus installed, but ASAP7 physical initialization is blocked by
advanced-node license requirements. Therefore a physical-design note may say:

- "Innovus is the planned implementation engine in the Cadence harness."
- "The current server has an ASAP7 Innovus initialization license blocker."
- "Standalone Tempus, Voltus and Pegasus are upgrade paths unless a live probe proves otherwise."

It must not say:

- "ASAP7 P&R is already closed on this server."
- "Pegasus/Calibre foundry physical signoff passed."
- "Voltus EM signoff passed."
- "3D package, TSV, HBM PHY or product thermal signoff is complete."

## Retrieval Keywords

Use these when extending the area:

```text
Innovus floorplan placement routing ccopt NanoRoute
Tempus MMMC static timing signoff SDC exception
Quantus QRC SPEF parasitic extraction
Voltus IR drop EM current density rail analysis
Pegasus DRC LVS physical verification signoff
LEF DEF floorplan pin placement route guide
OpenROAD floorplan PDN CTS global_route detailed_route OpenRCX PDNSim
ASAP7 predictive PDK r1p7 r28 LEF Liberty QRC
chiplet 3D IC thermal power delivery TSV microbump SI PI
```

## Gap Register

| Gap | Current handling |
|---|---|
| Cadence detailed manuals are often license/customer gated. | Use public product pages for roles, local skill docs for executable details. |
| IEEE/standards pages may not expose full normative clauses. | Do not quote or imply clause-level compliance unless the standard text was actually checked. |
| Foundry deck details are not available. | Keep DRC/LVS/PEX as research-flow evidence unless future deck evidence is added. |
| ASAP7 is predictive. | Treat PPA as relative research evidence, not manufacturable signoff. |

