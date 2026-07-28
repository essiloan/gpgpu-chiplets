---
title: GDS DEF LEF StreamOut and Physical Verification Boundary
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness GDS DEF LEF and physical verification boundary
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://si2.org/lef-def-downloads/"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/odb/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [streamout, physverify, signoff]
topic_tags: [area/physical-design, concept/gdsii, concept/lef-def, concept/physical-verification]
confidence: high
---

# GDS DEF LEF StreamOut and Physical Verification Boundary

## File Roles

| File | Role | Not sufficient for |
|---|---|---|
| LEF | Technology and library physical abstracts. | Proving a routed design is legal. |
| DEF | Design floorplan, placement and routing exchange. | Foundry signoff by itself. |
| GDSII | Streamed layout geometry. | DRC/LVS cleanliness by itself. |
| SPEF | Extracted parasitics for timing/power. | Physical LVS/DRC by itself. |
| Rule deck | DRC/LVS/PEX rule source. | Useful only with qualified tool/version/report. |

## StreamOut Contract

```yaml
streamout_contract:
  design_name:
  input_database:
  streamout_map:
  merge_gds:
  output_gds:
  output_size_bytes:
  log:
  warnings:
  limitations:
```

## Physical Verification Claim Levels

| Level | Meaning |
|---|---|
| `none` | No physical verification evidence. |
| `in_flow_drc` | Innovus or implementation-tool DRC/connectivity only. |
| `research_deck` | Open/research deck, not foundry production signoff. |
| `foundry_signoff` | Qualified signoff tool, deck, version and clean report. |

## Current Policy

The default harness may use Innovus `verify_drc` and connectivity checks as research-flow
surrogates. Pegasus/Calibre/foundry deck signoff is not assumed on this server. Therefore a
GDS file is a deliverable artifact, not a signoff certificate.

