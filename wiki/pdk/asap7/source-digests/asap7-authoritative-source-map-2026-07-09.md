---
title: ASAP7 Authoritative Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness ASAP7 PDK knowledge base
source_links:
  - "local:/home/s8/PDK/asap7/README.md"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/Calibre_Usage_Instructions.txt"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "https://github.com/The-OpenROAD-Project/asap7"
  - "https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/tree/master/flow/platforms/asap7"
  - "https://doi.org/10.1016/j.mejo.2016.04.006"
  - "https://doi.org/10.1109/ICCAD.2017.8203889"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages:
  - "source-evaluation"
  - "pdk-binding"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [pdk/asap7, area/physical-design, area/eda-tools, concept/provenance]
confidence: high
---

# ASAP7 Authoritative Source Map

## Purpose

This source map defines which evidence families should be used when the Babel harness answers questions about ASAP7 PDK usage, Cadence physical flow binding, and no-tapeout design claims. It is a routing document: use it to find the original source, not as a replacement for the PDK, DRM, library collateral, or live server probes.

## Authority Ranking

| Rank | Source family | Use for | Do not use for |
|---|---|---|---|
| 1 | Live Chiplet_Server paths under `/home/s8/PDK/asap7` | Actual files available to the harness: LEF, Liberty, GDS, Verilog, CDL, QRC, layermap, README, DRM. | General claims about ASAP7 beyond this checked deployment. |
| 2 | Babel local references under `.claude/references/asap7_*` | Stable harness variables, corner policy, runner defaults, known gaps. | Replacing a fresh live probe when files have changed. |
| 3 | ASAP7 GitHub repository | Public version, license, citations, library versions, install and deck notes. | Proving that every file exists on Chiplet_Server. |
| 4 | ASAP7 paper and ASAP7 cell-library paper | Predictive PDK intent, DTCO background, academic/research scope, process/cell-library rationale. | Exact local file paths, harness tool behavior, or current server availability. |
| 5 | Cadence product pages and local Cadence inventory | Tool-role terminology for Genus, Innovus, extraction, implementation, and signoff context. | Claiming licensed feature availability unless the local inventory proves it. |
| 6 | OpenROAD ASAP7 platform collateral | Community reference for ASAP7 flow conventions and sanity checks. | Direct Cadence harness configuration without adaptation and live validation. |

## Source Families

| Source | Evidence class | Key facts used by this wiki |
|---|---|---|
| `/home/s8/PDK/asap7/README.md` | local primary repository README | ASAP7 PDK current version 1.7, `asap7sc7p5t_28` current version 28, BSD 3-Clause license statement, required citations. |
| `/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/asap7_drm_201207a.pdf` | local primary DRM | Layer families and design-rule table structure for FEOL, MOL, BEOL, marker, and physical rule families. |
| `/home/s8/PDK/asap7/asap7_pdk_r1p7/Calibre_Usage_Instructions.txt` | local primary usage note | Calibre decks are not part of the GitHub repository and must be downloaded separately from ASU; specific DRC/LVS/xACT rule paths are expected only when real decks exist. |
| `/home/s8/Babel/.claude/references/asap7_cadence_assets.md` | local harness reference | Canonical `ASAP7_ROOT`, r28 path variables, Tech LEF, cell LEF, Liberty, QRC, GDS, StreamOut map, functional Verilog and CDL binding. |
| `/home/s8/Babel/.claude/references/asap7_cadence_corners.md` | local harness reference | Canonical `ss_0p72v_100c`, `tt_0p77v_25c`, `ff_0p88v_m40c` timing corners and typ03 QRC reuse policy. |
| ASAP7 GitHub repository | public primary/community repository | Public package layout, license statement, version pointers, citation guidance, Calibre deck download note. |
| ASAP7 Microelectronics Journal paper | peer-reviewed primary paper | ASAP7 is a predictive 7 nm FinFET PDK for academic design exploration and is not tied to a specific foundry. |
| ASAP7 ICCAD 2017 cell-library paper | peer-reviewed primary paper | 7.5-track standard-cell library and DTCO context. |
| Cadence Genus and Innovus product pages | company official | Product-level tool roles for synthesis and implementation. Local tool versions remain authoritative for execution. |
| OpenROAD-flow-scripts ASAP7 platform | community project collateral | Cross-checks for open-flow ASAP7 naming, platform conventions, and portability risks. |

## Claim Control

- Treat ASAP7 as predictive and research-oriented unless a source explicitly proves otherwise.
- Treat `d24f8b8` and `/home/s8/PDK/asap7` as the server-specific evidence used for this wiki expansion.
- Treat PDK file presence and Cadence command availability as live-server facts, not public-web facts.
- Treat Calibre, foundry signoff, production LVS, and xACT PEX as unavailable until a real deck and executable probe are recorded.
- Treat QRC variation as typ03 reused across timing corners unless separate calibrated QRC files are added and recorded.

## Open Gaps

- No full RTL-to-GDS Cadence run was executed as part of this documentation expansion.
- No production foundry deck exists in the checked repository snapshot.
- No `tempus`, `voltus`, `pegasus`, `virtuoso`, or `spectre` executable availability is assumed unless a future live inventory changes the policy.
- No exact DRM rule tables are duplicated here; use DRM section and table references when detailed rule values are needed.

