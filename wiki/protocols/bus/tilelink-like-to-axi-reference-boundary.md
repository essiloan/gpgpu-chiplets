---
title: TileLink-like to AXI Reference Boundary
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets frozen GPGPU wrapper
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "url:https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/"
  - "url:https://github.com/chipsalliance/rocket-chip"
  - "url:https://github.com/pulp-platform/axi"
source_quality: mixed-community
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/rtl"
  - "concept/tilelink"
  - "concept/axi"
  - "status/design-relevant"
confidence: medium
created: 2026-07-09
updated: 2026-07-09
---

# TileLink-like to AXI Reference Boundary

## Purpose

The frozen GPGPU RTL exposes a local memory/request interface that project notes call `TL-like`. That phrase is a wrapper-integration hint, not a compliance claim for the open TileLink specification used by Rocket Chip or Chipyard.

## Boundary Rule

| item | local rule |
|---|---|
| frozen core | Do not modify internal GPGPU ports, cache hierarchy, source semantics or microarchitecture. |
| reference vocabulary | TileLink documentation may help explain A/D-style request/response, source IDs and valid/ready behavior. |
| compliance | Do not claim TileLink, TL-UL, TL-C or TL-Cache compliance without exact field/spec review. |
| implemented adapter | The actual artifact is a `gpgpu_tl_like_to_axi` wrapper with local mapping rules. |
| verification authority | Local directed tests and assertions define correctness for this project. |

## Mapping Concerns

| TL-like concern | AXI concern | required adapter evidence |
|---|---|---|
| source tag | AXI ID | bounded source-to-ID scoreboard and no premature ID reuse. |
| opcode / read-write distinction | AR/AW/W/B/R channels | legal split with WLAST/RLAST handling. |
| size and mask | AWSIZE/ARSIZE/WSTRB | aligned legal access or explicit rejection. |
| response | RRESP/BRESP | local mapping to OKAY/SLVERR/DECERR/fault. |
| ready/valid | independent AXI channel handshakes | no combinational loop and stable payload assertions. |
| multi-beat payload | AXI burst length and beat count | beat packing, last-beat and byte-mask tests. |

## Non-Goals

- Do not insert a full TileLink bus or diplomacy framework into the Phase A design.
- Do not infer cache coherence from TileLink terminology.
- Do not translate GPGPU internal memory semantics by pattern matching field names from a public TileLink document.
- Do not use TileLink docs to override observed RTL behavior.

## Verification Hooks

- Source tag reuse only after response completion.
- Read/write outstanding limits are asserted.
- Illegal size/mask/opcode maps to deterministic wrapper fault.
- Reset/halt waits for scoreboard drain or emits a documented poison/cancel event.
- Cross-check every generated AXI transaction against the local AXI4 profile note.

