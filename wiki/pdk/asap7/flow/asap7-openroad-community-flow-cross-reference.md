---
title: ASAP7 OpenROAD Community Flow Cross Reference
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 community collateral comparison
source_links:
  - "https://github.com/The-OpenROAD-Project/asap7"
  - "https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/tree/master/flow/platforms/asap7"
  - "local:/home/s8/PDK/asap7"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
source_quality: mixed-secondary
last_verified: 2026-07-09
flow_stages: [source-evaluation, physical-design, portability]
topic_tags: [pdk/asap7, area/physical-design, area/eda-tools, concept/openroad]
confidence: medium
---

# ASAP7 OpenROAD Community Flow Cross Reference

## Purpose

OpenROAD ASAP7 collateral is useful for community context, naming checks, and open-flow comparison. It is not the executable authority for the Babel Cadence harness.

## What Can Be Reused

| Reusable element | How to use it |
|---|---|
| Platform naming | Compare library, corner, LEF, and layer naming against local bindings. |
| Flow structure | Use as a conceptual reference for PDK platform organization. |
| Known ASAP7 constraints | Treat as candidates to investigate locally, not automatic Cadence constraints. |
| Regression ideas | Use small examples to validate that ASAP7 views load correctly. |

## What Must Not Be Copied Blindly

- OpenROAD Tcl commands into Cadence Tcl.
- Platform file paths into `/home/s8/PDK/asap7`.
- OpenROAD liberty/lef selection into Genus/Innovus without checking local files.
- Community DRC assumptions into Calibre/Pegasus claims.
- Power grid templates without comparing to ASAP7 DRM, tech LEF, and Innovus behavior.

## Cadence Mapping Checklist

Before borrowing an OpenROAD idea:

```text
[ ] Identify the exact OpenROAD file and commit.
[ ] Map paths to Chiplet_Server ASAP7 paths.
[ ] Map corners to Babel corner names.
[ ] Map commands to Genus/Innovus equivalents.
[ ] Run a small render/load smoke test.
[ ] Record the borrowed idea as background, not primary evidence.
```

## Project Use Cases

OpenROAD collateral can help with:

- sanity-checking cell library inventory;
- detecting common ASAP7 platform naming conventions;
- building comparative no-tapeout flow notes;
- explaining why Cadence harness defaults differ from open-source examples.

## Confidence Boundary

Community flow collateral has medium-high value for orientation but lower authority than live server probes and local run reports. When community collateral conflicts with Chiplet_Server facts, prefer Chiplet_Server and record the conflict.
