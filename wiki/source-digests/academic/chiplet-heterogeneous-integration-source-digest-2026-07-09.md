---
title: Chiplet and Heterogeneous Integration Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: chiplet architecture, heterogeneous integration, 2.5D/3D packaging context
source_links:
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md"
  - "local:/home/s8/Babel/wiki/physical-design/thermal/package-thermal-si-pi-risk-register.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [idea, architecture, physical-design, signoff]
topic_tags: [area/chiplet, area/physical-design, concept/heterogeneous-integration, concept/3dic]
confidence: high
---

# Chiplet and Heterogeneous Integration Source Digest

## Purpose

This digest routes chiplet and heterogeneous integration discussions to roadmap and company official sources, while preserving the local HIPI-only and no-tapeout project constraints.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| IEEE EPS Heterogeneous Integration Roadmap | Industry-level integration concerns: packaging, interconnect, thermal, reliability, test, co-design | Roadmap guidance is broad and not a local requirement by itself. |
| TSMC 3DFabric | Foundry packaging vocabulary and public 2.5D/3D integration context | No foundry entitlement or signoff implied. |
| Cadence Integrity 3D-IC | Tool/platform context for multi-die planning | Local flow does not currently claim Integrity usage. |
| Local chiplet physical notes | Project-specific package/thermal/PDN and risk-register content | Highest authority for Babel documentation boundaries. |
| Local idea document | HIPI-only and phase constraints | Highest architecture authority. |

## Babel-Specific Concerns

| Concern | Source use |
|---|---|
| Die-to-die boundary | Use external sources for planning vocabulary; HIPI remains the only local external D2D path. |
| Thermal and PDN | Use roadmap/company sources to make risk registers more complete; local evidence required for numeric claims. |
| Test access | Combine heterogeneous integration concerns with IEEE 1838-like planning notes. |
| Co-design | Use as a reminder to align architecture, physical, verification, and package assumptions. |
| Reliability | Treat as risk taxonomy unless local models or specs exist. |

## Non-Substitution Rules

- Do not introduce UCIe/CXL/BoW/PCIe/CHI as alternatives unless the project idea changes.
- Do not claim package, thermal, SI/PI, or foundry signoff from public overview pages.
- Do not infer bump pitch, TSV pitch, interposer rules, or thermal limits unless source and local applicability are explicit.

## Search Keywords

`chiplet`, `heterogeneous integration`, `HIR`, `3DFabric`, `CoWoS`, `SoIC`, `InFO`, `3D-IC`, `thermal`, `PDN`, `SI PI`, `multi-die`, `package co-design`.

