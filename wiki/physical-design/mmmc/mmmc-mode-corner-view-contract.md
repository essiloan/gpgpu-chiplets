---
title: MMMC Mode Corner View Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness ASAP7 MMMC views
source_links:
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [mmmc, sta, physical-design]
topic_tags: [area/physical-design, concept/mmmc, pdk/asap7]
confidence: high
---

# MMMC Mode Corner View Contract

## Canonical Local Corners

The current ASAP7/Cadence harness uses these local timing corner names:

| Corner | Timing role | Local evidence |
|---|---|---|
| `ss_0p72v_100c` | Setup-worst timing view. | SS NLDM Liberty glob; typ03 QRC reused unless overridden. |
| `tt_0p77v_25c` | Typical/default synthesis and analysis view. | TT NLDM Liberty glob; typ03 QRC reused. |
| `ff_0p88v_m40c` | Hold/best timing view. | FF NLDM Liberty glob; typ03 QRC reused. |

## Mode Contract

Phase A has one main functional mode unless MAS defines additional test or low-power modes.
Additional modes require:

- SDC mode-specific constraints;
- CDC/reset implications;
- verification scenarios;
- PD report naming;
- source-backed timing exceptions.

## QRC Policy

The local server currently exposes typ03 QRC files. Therefore reports must say:

```text
Timing uses SS/TT/FF Liberty views; RC variation reuses typ03 QRC unless future per-corner QRC files are supplied.
```

Do not claim independent slow/fast RC signoff without actual QRC files.

## Required MMMC Manifest

```yaml
mmmc_manifest:
  modes:
    - name: FUNC
      sdc:
  corners:
    - name:
      liberty_glob:
      qrc_tech_file:
      role:
  analysis_views:
    setup:
    hold:
  exceptions_source:
  limitations:
```

