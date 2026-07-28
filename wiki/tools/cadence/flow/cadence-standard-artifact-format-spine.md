---
title: Cadence Standard Artifact Format Spine
type: design-note
status: reviewed
scope: Babel/cadence_harness standard EDA artifacts between Cadence tools
source_links:
  - "local:/home/s8/Babel/.claude/references/cadence_flow_overview.md"
  - "https://standards.ieee.org/ieee/1800/7743/"
  - "https://standards.ieee.org/ieee/1801/7466/"
  - "https://si2.org/openeda-si2-release/"
  - "https://standards.ieee.org/ieee/1497/5706/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, artifacts]
topic_tags: [area/eda-tools, concept/artifact-contract, concept/standard-formats]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Standard Artifact Format Spine

## Purpose

The Cadence harness is tool-specific, but its inter-stage data spine uses standard digital IC artifact families. The wiki should teach agents to reason in terms of these artifacts, not in terms of one monolithic tool log.

## Spine

```text
SystemVerilog RTL
  + MAS-derived SDC
  + Liberty/LEF/QRC technology collateral
  -> Genus netlist + SDF + reports
  -> Conformal LEC and Xcelium gate simulation
  -> Innovus DEF/enc/GDS + SPEF + timing/DRC/power reports
  -> JSON gate evidence
```

## Artifact Contracts

| artifact | producer | consumer | critical checks |
|---|---|---|---|
| SystemVerilog RTL | RTL agent and reusable IP tree | Xcelium, Genus, JasperGold, Conformal golden side | Synthesizable source boundary, frozen IP policy, top module consistency. |
| SVA | Verification agent | JasperGold and Xcelium assertion paths | Property scope, reset assumptions, bounded proof or simulation evidence. |
| SDC | `bb-create-sdc` from MAS | Genus, Innovus timing, Tempus upgrade path | Clocks, generated clocks, IO delays and exceptions trace to MAS. |
| Liberty `.lib` | ASAP7 PDK collateral | Genus, Innovus, timing, rail/power | Correct corner and VT set; no mixed corner evidence. |
| LEF/technology LEF | ASAP7 PDK collateral | Genus PLE, Innovus init/floorplan/place/route | Tech LEF before cell LEF, scaled libraries match the flow. |
| Verilog netlist | Genus | Innovus, Conformal revised side, Xcelium gate sim | `netlist.v` exists, top matches, blackbox policy recorded. |
| SDF | Genus or implementation timing path | Xcelium gate sim | Instance annotation path is correct; annotation failures are hard evidence. |
| DEF | Innovus | physical verification, debug and handoff | Placement/routing output exists and matches saved design. |
| SPEF | Quantus/QRC via Innovus | timing and rail-analysis | Non-empty, corner-correct, generated from routed design. |
| GDSII | Innovus `streamOut` | physical signoff upgrade path and final research deliverable | Streamout map and merged standard-cell GDS exist. |
| coverage database | Xcelium `cov_work/` | IMC when available | Presence is not coverage closure; parser must exist. |
| JSON reports | skill parsers | `bb-gate` and agents | Schema-compatible and traceable to native evidence. |

## Format Claim Boundaries

- IEEE and Si2 pages establish standard-family existence and authority, not Cadence command syntax.
- Cadence skills establish how this harness reads and writes the formats.
- ASAP7 notes establish which specific local PDK collateral files are used.
- `gpgpu_chiplets` cannot claim tapeout signoff from research-flow DEF/GDS alone.

## Practical Review Questions

- Does every handoff artifact have exactly one owning producer?
- Does the next tool consume the canonical path, not a stale copy?
- Is each timing/power report tied to an explicit corner?
- Are missing optional artifacts recorded as gaps rather than inferred success?
