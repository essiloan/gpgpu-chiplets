---
title: ASAP7 MMMC Corner Policy and Variation Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 timing and RC corner policy
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/LIB/NLDM"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [synthesis, sta, extraction, signoff]
topic_tags: [pdk/asap7, area/physical-design, concept/mmmc, concept/timing]
confidence: high
---

# ASAP7 MMMC Corner Policy and Variation Contract

## Canonical Corner Names

Use these exact names in harness-generated MMMC files and reports:

| Corner | Timing role | Voltage | Temperature | Liberty family | RC binding |
|---|---|---:|---:|---|---|
| `ss_0p72v_100c` | setup worst | 0.72 V | +100 C | `*SS*.lib` | typ03 QRC default |
| `tt_0p77v_25c` | typical | 0.77 V | +25 C | `*TT*.lib` | typ03 QRC default |
| `ff_0p88v_m40c` | hold best | 0.88 V | -40 C | `*FF*.lib` | typ03 QRC default |

The spelling is part of the contract. Do not use uppercase process tokens, decimal points in voltage tokens, or hyphen-separated names.

## Timing vs RC Separation

ASAP7 r28 provides SS/TT/FF Liberty timing views on this server. It does not provide separate SS/TT/FF QRC technology files in the checked binding. Therefore:

- timing variation may be reported across SS/TT/FF Liberty views;
- RC variation must be described as typ03 QRC reused across timing corners;
- a report must not claim full multi-RC-corner extraction unless new QRC files are supplied and registered.

## Stage Policy

| Stage | Default corner policy |
|---|---|
| Genus synthesis | TT by default unless a multi-corner synthesis mode is explicitly enabled. |
| Post-synthesis timing | TT or requested subset; record corner coverage in the run manifest. |
| Post-route timing | SS, TT, and FF timing views for meaningful setup/hold coverage. |
| Extraction | typ03 scaled QRC by default; label reused RC policy in report. |
| Power estimate | TT default unless explicit scenario-specific evidence exists. |

## Report Requirements

Every timing report summary must include:

- library glob used;
- number of Liberty files expanded;
- whether NLDM or CCS was used;
- QRC tech file path;
- corner names;
- explicit statement about RC reuse or per-corner QRC.

## Gate Conditions

| Gate | Pass condition |
|---|---|
| Corner inventory | All requested Liberty globs expand to one or more `.lib` files. |
| RC inventory | Selected QRC tech file exists and is readable. |
| MMMC script review | Timing corner names and RC corner names are not conflated. |
| Setup/hold signoff claim | Both slow/setup and fast/hold timing views were run, or the limitation is stated. |
| Publication claim | Predictive PDK and typ03-RC caveat are visible near PPA numbers. |

## Upgrade Path

Future upgrades may add:

- calibrated per-corner QRC files;
- CCS-based timing/power scenarios;
- standalone Tempus or Quantus invocation if the local environment is validated;
- derate or OCV policy.

Until those upgrades are recorded, the current policy remains NLDM timing plus typ03 QRC.

