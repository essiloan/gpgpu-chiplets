---
title: SiliconCompiler and Hammer Flow Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: open-source ASIC flow orchestration patterns
source_links:
  - "https://docs.siliconcompiler.com/"
  - "https://github.com/siliconcompiler/siliconcompiler"
  - "https://hammer-vlsi.readthedocs.io/"
  - "https://github.com/ucb-bar/hammer"
  - "local:/home/s8/Babel/doc/cadence_harness/cadence-harness-guide.md"
  - "local:/home/s8/Babel/wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [synthesis, physical-design, signoff]
topic_tags: [area/eda-tools, area/physical-design, concept/flow-orchestration]
confidence: medium
---

# SiliconCompiler and Hammer Flow Source Digest

## Purpose

This digest captures open-source ASIC flow orchestration projects that are useful as architecture references for flow metadata, tool abstraction, reproducible runs, and platform separation. They are not part of the current Babel executable flow unless explicitly adopted later.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| SiliconCompiler docs/repository | Flowgraph, tool step, target/platform, manifest and reproducibility concepts | Do not introduce SiliconCompiler as a dependency without a project decision. |
| Hammer VLSI docs/repository | Tool/plugin/technology abstraction patterns and ASIC flow organization | Do not rewrite the Cadence harness around Hammer unless separately planned. |
| Local cadence harness guide | Existing Babel flow conventions | Local flow remains authoritative. |
| Local Cadence source map | Tool-specific source boundaries | Public open-source flow patterns cannot replace local Cadence evidence. |

## Babel-Specific Use

| Pattern | Potential benefit |
|---|---|
| Structured run manifest | Better traceability for tool version, inputs, scripts, outputs, and status. |
| Platform/tool separation | Clearer boundary between `platforms/asap7`, design sources, and flow scripts. |
| Step graph | More explicit dependencies between synthesis, floorplan, route, STA, power, and reports. |
| Reproducible configuration | Easier review of changes to clocks, corners, constraints, and options. |

## Non-Substitution Rules

- Do not change `cadence_harness` execution model just because another framework organizes flows differently.
- Use these sources to improve documentation and metadata discipline first.
- Any migration to a new orchestrator would need a separate architecture decision and compatibility audit.

## Search Keywords

`SiliconCompiler`, `Hammer VLSI`, `ASIC flow orchestration`, `flowgraph`, `manifest`, `tool plugin`, `technology plugin`, `run metadata`, `platform abstraction`.

