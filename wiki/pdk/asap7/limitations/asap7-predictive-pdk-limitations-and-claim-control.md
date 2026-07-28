---
title: ASAP7 Predictive PDK Limitations and Claim Control
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 report claim control
source_links:
  - "local:/home/s8/PDK/asap7/README.md"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/mej_paper_asap7.pdf"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "https://doi.org/10.1016/j.mejo.2016.04.006"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [reporting, signoff, publication]
topic_tags: [pdk/asap7, area/physical-design, concept/claim-control, concept/limitations]
confidence: high
---

# ASAP7 Predictive PDK Limitations and Claim Control

## Core Limitation

ASAP7 is a predictive academic/research PDK, not a foundry production PDK. The local flow can produce useful relative PPA and no-tapeout physical implementation evidence, but it must not be presented as silicon-ready manufacturing evidence.

## Allowed Wording

Use:

- "ASAP7 predictive PDK no-tapeout flow"
- "relative PPA under ASAP7 r1p7 / r28 cell library"
- "Innovus implementation using ASAP7 collateral"
- "typ03 QRC reused across timing corners"
- "GDS artifact generated for no-tapeout flow"

Avoid:

- "foundry signoff"
- "manufacturable GDS"
- "production LVS clean"
- "silicon-proven timing"
- "HBM/TSV PHY signed off"
- "package-level SI/PI closure"

## Limitation Matrix

| Area | Limitation | Required caveat |
|---|---|---|
| Process | Predictive, not tied to a specific foundry. | PPA is comparative, not manufacturing proof. |
| Timing | Uses available ASAP7 Liberty and local tool flow. | No silicon correlation implied. |
| RC | typ03 QRC currently reused. | No full RC corner sweep unless new QRC files exist. |
| DRC/LVS | Real Calibre decks not established in the checked flow. | Do not claim production signoff. |
| IO/pads | No full production IO pad library is assumed. | MAS IO remains pin planning unless collateral exists. |
| Memory/TSV | Phase A DRAM is VIP/model-level. | Do not claim real HBM/TSV PHY. |
| Toolchain | Local Cadence command availability is limited by inventory. | Do not mention unavailable tools as executed. |

## Report Footer

Recommended footer:

```text
ASAP7 results are no-tapeout predictive-PDK results from the Chiplet_Server
Babel harness. They are useful for architecture and implementation feedback
but are not foundry manufacturing signoff.
```

## Publication Hygiene

If results are used outside the internal wiki:

- cite the ASAP7 PDK and standard-cell library papers as requested by the repository README;
- record the local PDK commit and library version;
- state tool versions and run scripts;
- state whether reports are pre-route or post-route;
- state missing DRC/LVS/PEX or RC-corner coverage.

