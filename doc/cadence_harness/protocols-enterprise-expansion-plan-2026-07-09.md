---
title: "Protocols Enterprise Expansion Plan 2026-07-09"
type: design-note
status: reviewed
scope: Babel/cadence_harness wiki/protocols expansion
source_links:
  - "local:wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/protocol"
  - "concept/documentation-plan"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Protocols Enterprise Expansion Plan 2026-07-09

## Objective

Expand `wiki/protocols` from a small protocol note set into an enterprise-grade local protocol knowledge base for `gpgpu_chiplets`, while preserving the existing project direction:

- HIPI-only external path.
- Internal AXI4/AXI4-Lite fabric and CSR protocols.
- Phase A software-managed non-coherent memory.
- DRAM AXI VIP as simulation model only.
- UART as optional debug only.
- No UCIe/CXL/PCIe/CHI/BoW fallback.

## Added Coverage

| area | new coverage |
|---|---|
| source governance | authoritative source map, protocol tiers and claim control. |
| AXI | transaction profile, ordering, burst legality, CSR AXI-Lite side effects and checker plan. |
| wrapper boundary | TL-like-to-AXI reference boundary and valid/ready/credit review. |
| HIPI | Phase A profile, traffic classes, lifecycle, PAIF/CPIF layering, management/debug/security. |
| memory | non-coherent ownership protocol and HBM/TSV/DRAM VIP claim boundary. |
| UART | 16550-style optional debug profile. |
| verification | protocol compliance/evidence matrix. |
| governance | MAS handoff fields and ready-for-RTL protocol gate. |

## Drift Control

Existing protocol documents were not moved or rewritten. The expansion adds companion notes that refine architecture and verification usage around the existing documents.

## Follow-Up Candidates

- Add exact HIPI standard clause anchors after authorized PDF re-review.
- Add checker-specific binding examples once the RTL wrapper names are frozen.
- Add a generated MAS schema example after PRD/arch_spec/MAS are regenerated.
- Add waveform/log examples after the first AXI/HIPI negative-test simulation run.

