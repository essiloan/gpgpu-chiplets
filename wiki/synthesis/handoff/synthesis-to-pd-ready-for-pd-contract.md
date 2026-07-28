---
title: Synthesis to PD Ready for PD Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness synthesis to physical-design handoff
source_links:
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/doc/cadence_harness/asap7_adn_license_situation_report_2026-07-08.md"
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
  - "local:/home/s8/Babel/wiki/pdk/asap7/verification/asap7-physical-flow-evidence-matrix-and-gates.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/implementation/innovus-implementation-system.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, physical-design, signoff]
topic_tags: [area/physical-design, area/eda-tools, concept/handoff, concept/synthesis]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Synthesis to PD Ready for PD Contract

## Decision

`ready-for-pd` is a controlled handoff, not a promise that Innovus P&R can complete on the current server. The handoff must carry synthesis evidence plus known ASAP7/Innovus environment limits.

## Handoff Package

| artifact | path pattern | required |
|---|---|---|
| netlist | `designs/<name>/synth/netlist.v` | yes |
| constraints | `designs/<name>/constraints/<name>.sdc` | yes |
| synthesis report | `designs/<name>/synth_report.json` | yes |
| Genus logs/reports | `designs/<name>/synth/` | yes |
| CDC/RDC report | `designs/<name>/cdc/cdc_report.json` | yes |
| LEC report | `designs/<name>/lec/lec_report.txt` | yes |
| ready note | `designs/<name>/.handoff/ready-for-pd.md` | yes |
| SDF | `designs/<name>/synth/<name>.sdf` | best effort |

## Ready-for-PD Note Contents

```markdown
# Ready for PD

## Inputs
## Outputs
## Tool Versions
## Timing Summary
## Area/Cell Summary
## CDC/RDC
## LEC
## Constraint Summary
## Known Limitations
## PD Action Items
```

## PD Consumer Assumptions

- PD consumes exactly one canonical netlist path.
- SDC is the same artifact used by synthesis/timing.
- Corner names match ASAP7 Cadence policy.
- Physical abstracts and LEF/QRC paths come from PDK/harness references.
- Any missing Innovus ADN license is an environment blocker, not a synthesis escape.

## Known Current Caveat

The harness has documented that Genus synthesis is usable on `Chiplet_Server`, while ASAP7 Innovus physical loading/P&R may be blocked by the advanced-node license wall. A `ready-for-pd` handoff may therefore mean "synthesis package is ready for PD owner/environment," not "PD already passes."

## Acceptance Table

| check | pass condition |
|---|---|
| artifact freshness | hashes match current MAS/RTL/test/SDC inputs. |
| synthesis | netlist exists, cells and area positive. |
| timing | reported scenarios are non-empty and honest. |
| equivalence | LEC match true. |
| CDC/RDC | clean true. |
| constraints | SDC lint valid. |
| caveats | environment/license limitations stated. |

## Non-Handoff Conditions

- Missing netlist.
- Schema-invalid `synth_report.json`.
- Empty `corners[]`.
- CDC/RDC or LEC waived without accepted exception.
- SDC edited manually without MAS update.
- Claims of all-corner closure when only TT Genus timing exists.

