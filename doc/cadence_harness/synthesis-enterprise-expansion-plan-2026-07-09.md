---
title: "Synthesis Enterprise Expansion Plan 2026-07-09"
type: design-note
status: reviewed
scope: Babel/cadence_harness wiki/synthesis expansion
source_links:
  - "local:wiki/synthesis/source-digests/synthesis-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, timing, verification, physical-design]
topic_tags:
  - "area/eda-tools"
  - "area/digital-ic-design"
  - "concept/synthesis"
  - "concept/documentation-plan"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Synthesis Enterprise Expansion Plan 2026-07-09

## Objective

Expand `wiki/synthesis` from an empty skeleton into an enterprise-grade local synthesis knowledge base for `gpgpu_chiplets`, while preserving the existing project direction:

- Cadence Genus 25.12 is the primary synthesis engine.
- SDC is generated from MAS and validated before synthesis.
- CDC/RDC and LEC are mandatory evidence before `ready-for-pd`.
- ASAP7 PLE and multi-VT library policy are explicit.
- Frozen GPGPU and DRAM VIP boundaries are not modified by synthesis optimization.
- Innovus/ASAP7 ADN license limitations remain visible as environment constraints.

## Added Coverage

| area | new coverage |
|---|---|
| source governance | synthesis source map, claim-control tiers and non-transferable source boundaries. |
| flow | Genus/ASAP7 flow contract and synthesis stage gate/iteration policy. |
| constraints | MAS-driven SDC governance, clock/reset, exceptions and MCMM corner policy. |
| SDC patterns | generated SDC template, lint levels and review checklist. |
| clock gating/power | enable/test/LEC requirements plus activity and power-evidence levels. |
| retiming/hierarchy | approved retiming boundaries, frozen IP, dont-touch and hierarchy records. |
| QoR/PPA | metrics, regression triage, VT sizing, effort and PLE policy. |
| reports/verification | `synth_report.json` evidence matrix, LEC/CDC/RDC and netlist simulation contract. |
| handoff | synthesis-to-PD package and ready-for-pd caveats. |

## Drift Control

`wiki/synthesis` previously contained no Markdown documents, so no existing synthesis note was rewritten. The new notes intentionally align with existing `doc/cadence_harness`, `.claude/skills`, `wiki/pdk/asap7`, `wiki/interfaces`, `wiki/protocols` and `wiki/design-patterns` constraints.

## Source Strategy

The expansion uses:

1. Local harness sources for executable truth.
2. Cadence official public materials for tool role/provenance.
3. IEEE standards pages for SystemVerilog/UPF context.
4. Synopsys official materials only as cross-vendor terminology checks.
5. OpenROAD/OpenSTA/Yosys/ABC as community references for concepts and fallback mental models.

Vendor pages that require login or return restricted HTTP responses are used only at high-level public-product granularity, not for command syntax.

## Follow-Up Candidates

- Summarize authorized Cadence Genus/Conformal/Tempus/Joules manuals if available locally.
- Add real `gpgpu_chiplets` Genus report excerpts after the first full wrapper synthesis run.
- Add exact LEC and CDC/RDC setup snippets once stable scripts exist.
- Add a power-intent note if UPF/CPF is adopted beyond Phase A local clock-gating policy.
- Update the handoff contract if standalone Tempus/Joules or Innovus ADN licensing changes.

