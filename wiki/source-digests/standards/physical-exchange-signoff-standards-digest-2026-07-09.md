---
title: Physical Exchange and Signoff Standards Digest 2026-07-09
type: source-digest
status: reviewed
scope: LEF DEF timing power exchange and physical signoff
source_links:
  - "https://si2.org/lef-def-downloads/"
  - "https://www.accellera.org/downloads/standards/upf"
  - "https://www.globenewswire.com/news-release/2025/03/19/3045618/0/en/accellera-announces-ieee-standard-1801-2024-is-available-through-ieee-get-program.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "local:/home/s8/Babel/wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/pdk/asap7/source-digests/asap7-authoritative-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "physical-design"
  - "sta"
  - "power"
  - "physverify"
  - "gdsii"
  - "signoff"
topic_tags: [area/physical-design, area/eda-tools, concept/lef-def, concept/signoff]
confidence: high
---

# Physical Exchange and Signoff Standards Digest

## Purpose

This digest routes physical-design and signoff discussions to exchange-format and signoff-source families. The emphasis is on evidence boundaries: public standards and product pages can define terms, but local run reports and PDK/tool facts determine Babel results.

## Source Families

| Source family | Use in Babel | Boundary |
|---|---|---|
| Si2 LEF/DEF | Technology/library/design exchange vocabulary for macro/site/pin/routing information | Local LEF/DEF files in ASAP7 platform remain the executable source. |
| IEEE 1801 / UPF | Power intent vocabulary and power-domain planning | Power-aware implementation requires local UPF and tool evidence. |
| Cadence Quantus | Extraction product capability context | Local QRC tech files and local extraction run evidence are required for claims. |
| Cadence Pegasus | Physical verification product capability context | Local decks and run reports are required for DRC/LVS/antenna claims. |
| Local ASAP7 source map | PDK asset and corner availability | Highest authority for local demo/no-tapeout scope. |
| Local physical-design source map | Project physical flow and license boundary | Highest authority for current Innovus/ASAP7 blockage. |

## Babel-Specific Guidance

- Treat LEF/DEF, Liberty, QRC, SDC, SPEF, SDF, UPF, GDS/OASIS, and DRC/LVS reports as artifact classes requiring explicit provenance.
- Do not state "signoff clean" unless the relevant tool, deck, PDK, corner, and run report are available.
- For ASAP7, keep the no-tapeout/demo boundary visible; public academic PDK use is not foundry signoff.
- Current `Chiplet_Server` physical implementation with ASAP7/Innovus has a known advanced-node license blocker. That fact must be retained in physical-design notes.

## Signoff Claim Matrix

| Claim | Acceptable evidence |
|---|---|
| "DEF generated" | DEF file path, tool log, script version, design version. |
| "SPEF extracted" | SPEF path, extraction tool, tech file, corner, log. |
| "Timing closed" | STA reports across declared MMMC views and constraints. |
| "DRC/LVS clean" | Deck name/version, layout/netlist inputs, report summary. |
| "IR/EM acceptable" | Power vector/activity basis, rail analysis report, limits. |
| "Tapeout ready" | Not supported by current no-tapeout ASAP7 harness unless a future qualified flow changes scope. |

## Search Keywords

`LEF`, `DEF`, `Si2`, `UPF`, `IEEE 1801`, `SPEF`, `SDF`, `GDS`, `OASIS`, `DRC`, `LVS`, `Quantus`, `Pegasus`, `signoff`, `MMMC`.

