---
title: Cadence Digital Implementation and Signoff Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: Cadence synthesis implementation extraction timing power physical verification
source_links:
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "physical-design"
  - "sta"
  - "power"
  - "physverify"
  - "signoff"
topic_tags: [area/eda-tools, area/physical-design, concept/cadence, concept/signoff]
confidence: high
---

# Cadence Digital Implementation and Signoff Source Digest

## Purpose

This digest groups public Cadence product pages used for Babel implementation and signoff terminology. These pages are useful for capability framing and tool-family vocabulary; local installed versions, licenses, scripts, and run reports are required for executable claims.

## Source Families

| Cadence source | Use in Babel | Boundary |
|---|---|---|
| Genus Synthesis Solution | Synthesis flow vocabulary and product context | Local Genus scripts/reports determine actual synthesis behavior. |
| Innovus Implementation System | Floorplan, place/route, CTS, optimization context | Local Innovus version/license/PDK determines whether a flow can run. |
| Tempus Timing Signoff Solution | STA and timing signoff vocabulary | Standalone availability on server must be checked; Innovus timing reports may be the current path. |
| Quantus Extraction Solution | Parasitic extraction terminology and flow position | Local QRC tech files and successful run evidence required. |
| Voltus IC Power Integrity Solution | Power/IR/EM analysis context | Local availability, vectors, libraries, and reports required. |
| Pegasus Verification System | Physical verification context | Local decks and run reports required for DRC/LVS claims. |

## Current Babel Boundary

- Public Cadence pages do not prove a tool is installed or licensed on `Chiplet_Server`.
- The local Cadence inventory and run logs are the authority for executable behavior.
- The current ASAP7 physical implementation path has a known Innovus advanced-node license blocker; do not overwrite that fact with public product capability statements.
- Topic notes should cite Cadence pages for "what kind of tool/function this is" and local reports for "what happened here."

## Claim Control

| Claim | Needs public product page? | Needs local evidence? |
|---|---:|---:|
| "Genus is a Cadence synthesis tool" | Yes | Useful but not enough for project result. |
| "This design synthesized successfully" | No | Yes, log/report required. |
| "Innovus supports implementation/floorplanning workflows" | Yes | Local command behavior still required. |
| "ASAP7 layout was placed/routed on this server" | No | Yes, and currently blocked by license findings. |
| "Tempus/Voltus/Pegasus signoff passed" | Public context optional | Full local reports/decks/corners required. |

## Search Keywords

`Cadence Genus`, `Cadence Innovus`, `Cadence Tempus`, `Cadence Quantus`, `Cadence Voltus`, `Cadence Pegasus`, `implementation`, `signoff`, `extraction`, `rail analysis`, `physical verification`.

