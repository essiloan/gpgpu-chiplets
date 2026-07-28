---
title: io_ring lists chip pads only when clock roots are internal
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/mas/mas.json"
source_quality: internal-derived
last_verified: 2026-07-11
flow_stages: [architecture]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/architecture]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: architecture
captured_at: "2026-07-11T12:37:51.444388+00:00"
---

# io_ring must list chip pads only when clock roots are internal

## Symptom
bb-create-floorplan synthesized phantom top-level pads for `clk_sys/clk_gpgpu/clk_mem/clk_hipi` and `rst_*_n`, and bb-create-sdc emitted `create_clock` on ports that are actually internal nets — because `mas.json::io_ring` listed the 4 functional clock roots as pads.

## Root cause
The 4 functional clock roots in this design are GENERATED INSIDE M02 `clock_reset_manager` (from a 25 MHz `ref_clk` pad via a PLL/VCO blackbox — OI-CLK). They are internal nets, not chip pads. An earlier projection listed them in `io_ring`, conflating "clocks that exist in the design" with "clocks to create at chip pads." A related contradiction also had arch_doc calling `clk_sys` a top-level input while M02 claimed "4 root generators."

## Fix (binding)
- `mas.json::clock_domains[]` = the functional roots only, each with `source: "internal (M02 from ref_clk)"`.
- `mas.json::io_ring[]` = CHIP PADS ONLY. The only clock/reference pads are `ref_clk`, `clk_hipi_sb` (250 MHz sideband), `TCK` (jtag), `scan_clk` (DFT shift), and the HIPI PHY forwarded/recovered (4 GHz DDR blackbox). The 4 functional roots AND their `rst_*_n` resets MUST NOT appear in io_ring.
- Add an `internal_signals_not_pads` block documenting that the roots/resets are M02-internal.
- Move ancillary test/sideband clocks into `ancillary_clock_interfaces[]`, NOT `clock_domains[]` (bb-create-sdc expects clock_domains = "clocks to create," not "all clocks that exist").

## How to apply
When a `clock_reset_manager` generates the functional roots internally, audit `io_ring` for any `clk_*`/`rst_*` that is not a real chip pad, and freeze ONE clock-ownership model (either pad-input roots OR M02-generated roots) across top interface + M02 responsibility + reset/alive sequence + downstream MAS contract. bb-create-floorplan consumes `io_ring[].pads` literally.

## Source
designs/gpgpu_chiplets — clock-ownership contradiction (top-input vs M02-generated) resolved in arch-v2-g2-strict-rebuild; io_ring schema fixed in mas-v2 (4 roots + resets removed from io_ring, internal_signals_not_pads block added).
