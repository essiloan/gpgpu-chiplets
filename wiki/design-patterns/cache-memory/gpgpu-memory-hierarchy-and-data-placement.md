---
title: GPGPU Memory Hierarchy and Data Placement Architecture
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets memory hierarchy
source_links:
  - "https://www.khronos.org/opencl/"
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
  - "https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
  - "local:/home/s8/Babel/wiki/design-patterns/gpgpu/ventus-gpgpu.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/computer-architecture, concept/gpgpu, concept/memory-hierarchy, status/design-relevant]
confidence: high
---

# GPGPU Memory Hierarchy and Data Placement Architecture

## Decision

Phase A uses device-local accelerator memory managed by software. Data placement should be explicit: weights, KV cache, activations, command descriptors, results and debug buffers belong to named regions in the 3D DRAM target or CSR space. Do not add hardware coherence to hide placement uncertainty.

## Data Classes

| Data | Location | Lifetime | Access pattern |
|---|---|---|---|
| Weights | DRAM weight region | Loaded before inference session | Mostly read, bandwidth-sensitive. |
| KV cache | DRAM KV region | Grows per sequence | Read/write, latency-sensitive during decode. |
| Activations | DRAM/workspace region | Per layer/token | Temporary, bursty. |
| Command descriptor | CSR or command memory | Per launch | Host write, GPGPU wrapper read. |
| Completion/fault | CSR/ring | Per launch/fault | GPGPU/RAS write, host read. |
| Debug trace | reserved debug buffer | diagnostic | gated, non-critical. |

## Memory Hierarchy View

```text
GPGPU registers / local buffers
  -> L1/shared/scratchpad inside frozen core
  -> L2/SLC inside frozen core
  -> wrapper TL-like-to-AXI adapter
  -> AXI fabric
  -> DRAM Phase A wrapper / product TSV controller
```

The wrapper may observe counters and windows, but it must not rewrite cache or scratchpad microarchitecture.

## Placement Contract

```yaml
memory_regions:
  weights:
    base:
    size:
    permissions: [host_write_before_launch, gpgpu_read]
  kv_cache:
    base:
    size:
    permissions: [gpgpu_read, gpgpu_write, host_debug_read]
  activations:
    base:
    size:
    permissions: [gpgpu_read, gpgpu_write]
  result:
    base:
    size:
    permissions: [gpgpu_write, host_read_after_completion]
```

## Architecture Rules

- Host must finish model/prompt load before launch doorbell.
- Completion/fence must define when host may read results.
- Cache maintenance is software/runtime responsibility in non-coherent mode.
- Region base/limit must be generated from address map single source.
- Data placement changes must update traffic matrix and verification tests.
- Do not expose VIP backdoor load/dump as product-visible runtime ABI.

## Performance Hooks

Required counters:

- region read/write bytes;
- average and max read latency;
- backpressure cycles at adapter;
- bank select/count if two-bank Phase A wrapper is used;
- fault count by region.

## Verification

1. Load weights then launch.
2. Illegal write to read-only weight region after lock.
3. Result readback only after completion.
4. KV/activation region boundary tests.
5. Region counter matches traffic generator.

