---
title: PULP AXI and Chipyard TileLink Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: open-source interconnect and adapter architecture references
source_links:
  - "https://github.com/pulp-platform/axi"
  - "https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/index.html"
  - "https://github.com/chipsalliance/rocket-chip"
  - "local:/home/s8/Babel/wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/axi, concept/tilelink]
confidence: high
---

# PULP AXI and Chipyard TileLink Source Digest

## Purpose

This digest records high-quality open-source interconnect references useful for AXI component vocabulary, adapter review, and TL-like conceptual mapping. It must not be used to redefine Babel's local protocols.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| PULP AXI repository | Open-source AXI component patterns, crossbar/demux/mux/register slice terminology, verification ideas | Exact implementation is not imported automatically. |
| Chipyard TileLink documentation | TL concepts, diplomacy/node vocabulary, adapter reasoning | Babel GPGPU port is only "TL-like"; local RTL is authoritative. |
| Rocket Chip repository | Context for TileLink ecosystem and generator-based SoC integration | Not a dependency of Babel unless separately adopted. |
| Local protocol/interface maps | Actual Babel AXI, wrapper, adapter and handshake contracts | Highest authority for local behavior. |

## Babel-Specific Interpretation

- Use PULP AXI as a source of practical AXI component vocabulary when discussing crossbars, width converters, ID management, and buffering.
- Use Chipyard/TileLink only to understand TL-like A/D channel concepts and adapter risks.
- The local GPGPU wrapper must be specified from local RTL ports and the Babel interface contract, not from generic TL documentation.
- Any borrowed module or code requires a separate license, compatibility, style, and verification review.

## Adapter Review Topics

| Topic | Evidence needed |
|---|---|
| AXI ID handling | Local adapter RTL, outstanding transaction rules, assertions/tests. |
| Burst conversion | Local wrapper contract and target slave capability. |
| Response mapping | Local error policy and scoreboard expectations. |
| Backpressure | Ready/valid assertions and simulation. |
| Ordering | AXI rules plus local design constraints. |
| TL-like mapping | Local GPGPU port behavior; external TL sources are only conceptual. |

## Search Keywords

`PULP AXI`, `AXI crossbar`, `AXI register slice`, `AXI mux`, `AXI demux`, `Chipyard TileLink`, `TileLink diplomacy`, `TL-like`, `adapter`, `ready valid`.

