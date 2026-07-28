---
title: Linux Kernel DMA Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: DMA address spaces, non-coherent memory, software-managed cache discipline
source_links:
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
  - "https://docs.kernel.org/core-api/dma-attributes.html"
  - "local:/home/s8/Babel/wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:/home/s8/Babel/wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/computer-architecture, area/chiplet, concept/dma, concept/memory-consistency]
confidence: high
---

# Linux Kernel DMA Source Digest

## Purpose

This digest records Linux kernel DMA documentation as a high-quality source for address-space separation and non-coherent DMA software discipline. It supports Babel's Phase A software-managed non-coherent memory contract by providing terminology and host-side context.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| Linux DMA API HOWTO | DMA mapping vocabulary, CPU/device address distinction, cache maintenance concepts | Linux API behavior is host software context, not RTL implementation by itself. |
| Linux DMA attributes documentation | DMA attribute vocabulary and practical cache/coherency considerations | Attribute support is architecture/driver dependent. |
| Local non-coherent DMA contract | Babel-specific memory and fence policy | Local note is authoritative for project behavior. |

## Babel-Specific Use

| Concept | Relevance |
|---|---|
| CPU physical/virtual vs device/DMA address | Helps document host/device aperture and address translation assumptions. |
| Streaming vs coherent DMA | Helps distinguish software-managed non-coherent buffers from coherent memory. |
| Cache maintenance | Supports verification of flush/invalidate/fence expectations in non-coherent operation. |
| Alignment and ownership | Useful for API and test planning around buffer handoff. |
| Error handling | Helps structure DMA fault reporting and invalid access policy. |

## Non-Substitution Rules

- Do not infer that Babel includes a Linux driver, IOMMU, or coherent interconnect unless local design documents say so.
- Do not treat Linux API semantics as hardware protocol requirements.
- Do not cite Linux docs for HIPI or AXI electrical/protocol behavior.

## Search Keywords

`Linux DMA API`, `DMA mapping`, `non-coherent DMA`, `cache maintenance`, `device address`, `DMA address`, `streaming DMA`, `coherent DMA`, `IOMMU`, `fence`.

