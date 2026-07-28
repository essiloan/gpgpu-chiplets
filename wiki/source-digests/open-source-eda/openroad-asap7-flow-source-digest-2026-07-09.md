---
title: OpenROAD and ASAP7 Flow Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: OpenROAD flow, OpenROAD-flow-scripts, ASAP7 public ecosystem
source_links:
  - "https://openroad.readthedocs.io/"
  - "https://openroad-flow-scripts.readthedocs.io/"
  - "https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts"
  - "https://github.com/The-OpenROAD-Project/OpenROAD"
  - "https://github.com/The-OpenROAD-Project/asap7"
  - "local:/home/s8/Babel/wiki/pdk/asap7/source-digests/asap7-authoritative-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/physical-design/source-digests/physical-design-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "physical-design"
  - "sta"
  - "physverify"
  - "signoff"
topic_tags: [area/physical-design, area/eda-tools, pdk/asap7, concept/openroad]
confidence: high
---

# OpenROAD and ASAP7 Flow Source Digest

## Purpose

This digest records open-source EDA sources that are useful as independent terminology and flow-shape references for physical design, especially around ASAP7. They support review and comparison, but they do not replace the local Cadence harness facts.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| OpenROAD documentation | Flow stage vocabulary: floorplan, placement, CTS, routing, extraction, power grid, timing | Commands/options may differ from Cadence. |
| OpenROAD-flow-scripts documentation/repository | End-to-end open-source flow organization and platform setup patterns | Babel Cadence flow remains distinct. |
| OpenROAD repository | Open implementation details and command documentation | Not a source for Cadence command behavior. |
| OpenROAD ASAP7 repository | Public ASAP7 platform ecosystem reference | Local ASAP7 assets/corners under `platforms/asap7` remain authoritative. |
| Local ASAP7/physical-design maps | Babel-specific PDK and Innovus license boundary | Highest authority for local flow. |

## Babel-Specific Use

| Use | Recommended handling |
|---|---|
| Flow terminology | Safe to use as background: floorplan, PDN, global placement, detailed routing, RC extraction, timing. |
| Directory patterns | Use as comparison when structuring scripts/results, but keep Babel conventions. |
| ASAP7 public assets | Compare against local platform inventory before making claims. |
| Debug hints | Treat OpenROAD-specific issues as background unless the same artifact issue appears locally. |

## Non-Substitution Rules

- OpenROAD docs do not validate Cadence Innovus/Genus/Tempus/Voltus commands.
- OpenROAD ASAP7 success does not imply local Innovus ASAP7 success.
- Babel current Innovus/ASAP7 advanced-node license blocker remains a local fact.
- Public ASAP7 flows are not foundry signoff.

## Search Keywords

`OpenROAD`, `OpenROAD-flow-scripts`, `ASAP7`, `floorplan`, `global placement`, `detailed routing`, `CTS`, `PDN`, `RC extraction`, `open-source EDA`.

