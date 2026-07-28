---
title: HBM TSV DRAM Protocol Source Boundary
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets 3D DRAM protocol boundary
source_links:
  - "local:wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "url:https://www.jedec.org/"
  - "url:https://www.businesswire.com/news/home/20250416843598/en/JEDEC-and-Industry-Leaders-Collaborate-to-Release-JESD270-4-HBM4-Standard-Advancing-Bandwidth-Efficiency-and-Capacity-for-AI-and-HPC"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/physical-design"
  - "concept/hbm"
  - "concept/dram"
  - "concept/tsv"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# HBM TSV DRAM Protocol Source Boundary

## Purpose

The project architecture uses a 3D stacked DRAM / TSV target while Phase A uses an AXI DRAM VIP. This note prevents agents from turning a behavioral AXI memory model into a claimed JEDEC HBM controller or PHY.

## Source Boundary

| source family | what it supports | what it does not support alone |
|---|---|---|
| JEDEC public HBM material | HBM is a standards family for high-bandwidth stacked DRAM; HBM4/JESD270-4 public release context is relevant to AI/HPC bandwidth motivation. | Full controller timing, command encodings, PHY training, compliance or vendor-specific implementation details. |
| Cadence 3D-IC material | Multi-die planning needs power, thermal, timing, inter-die physical verification and package-aware implementation. | It does not define the project DRAM protocol. |
| local DRAM VIP RTL | Phase A AXI read/write functional memory model. | It is not HBM, not TSV PHY and not a final DRAM controller. |
| `idea/gpgpu-chiplets.md` | Requires retaining 3D stacked DRAM target and frozen DRAM VIP Phase A boundary. | Does not authorize modifying the VIP core parameters. |

## Contract Split

```text
Phase A simulation:
  AXI4 -> DRAM_AXI_VIP wrapper -> behavioral memory

Product architecture target:
  AXI/internal memory command -> DRAM controller -> TSV-native stacked DRAM interface
```

## Required Architecture Fields

| field | why required |
|---|---|
| capacity target | Prevents confusing one 256 MiB VIP bank with the full product target. |
| interleave policy | Determines address map, bank selection and bandwidth model. |
| ECC/poison policy | Required for error visibility and RAS planning. |
| refresh/scrub model | Required before claiming DRAM-controller realism. |
| thermal throttle hook | 3D stacked memory needs thermal/power visibility even in no-tapeout planning. |
| TSV/package assumption | Required for physical handoff and 3D-IC planning. |

## Claim Control

- Acceptable: "Phase A uses an AXI DRAM VIP behind a wrapper while preserving a 3D stacked DRAM/TSV product contract."
- Not acceptable: "The design implements HBM4."
- Not acceptable: "The VIP is the DRAM controller."
- Not acceptable: "JEDEC compliance is covered by AXI tests."

## Verification Hooks

- AXI VIP wrapper tests for bank select, capacity boundary, byte strobes and backpressure.
- Error injection propagates poison/fault status to host-visible registers.
- Architecture checklist records which product DRAM fields are still placeholders.
- Physical handoff notes separate TSV/package assumptions from RTL VIP behavior.

