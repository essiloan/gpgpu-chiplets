---
title: Physical Design Artifact Directory Contract
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness physical artifact directory and manifest
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/doc/cadence_harness/cadence-harness-guide.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [physical-design, signoff, knowledge-base]
topic_tags: [area/physical-design, concept/artifact, concept/provenance]
confidence: high
---

# Physical Design Artifact Directory Contract

## Purpose

Physical design generates many large and stage-sensitive artifacts. This note defines the
minimum directory and manifest shape expected by the knowledge base and downstream agents.

## Canonical Locations

| Path | Contents |
|---|---|
| `designs/<name>/pd/` | Innovus scripts, logs, `.enc`, DEF, SPEF, timing, DRC and rail reports. |
| `designs/<name>/gdsii/` | Streamed GDSII and streamOut logs. |
| `designs/<name>/constraints/` | SDC and optional power-intent input collateral. |
| `designs/<name>/synth/` | Genus netlist, SDF, area/timing/power summaries consumed by PD. |
| `designs/<name>/reports/` | Cross-stage human-readable summaries and gates. |

## Manifest Fields

```yaml
physical_artifact_manifest:
  design_name:
  top_module:
  generated_at:
  generator:
  tool_versions:
    innovus:
    quantus:
    tempus_or_innovus_timing:
    voltus_or_rail_engine:
  inputs:
    netlist:
    sdc:
    lef:
    liberty:
    qrc:
    streamout_map:
  outputs:
    enc:
    def:
    spef:
    gds:
    timing_json:
    rail_report:
    drc_report:
  hashes:
    netlist_sha256:
    sdc_sha256:
    gds_sha256:
  limitations:
```

## Evidence Rules

- A report path without the file present is not evidence.
- A zero-byte GDS, DEF, SPEF or log is a failure until explained.
- If a run is blocked by license or tool availability, the manifest must preserve the attempted inputs and failing phase.
- Derived summaries must point back to raw logs.
- Do not overwrite a previous passing artifact set without retaining the date or manifest hash.

## Search Terms

Agents should retrieve this note for:

```text
physical artifact manifest enc def gds spef report path hash provenance
```

