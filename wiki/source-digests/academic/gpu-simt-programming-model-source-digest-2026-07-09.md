---
title: GPU SIMT Programming Model Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: GPU SIMT and accelerator programming model context
source_links:
  - "https://docs.nvidia.com/cuda/cuda-c-programming-guide/"
  - "https://rocm.docs.amd.com/"
  - "https://www.khronos.org/opencl/"
  - "local:/home/s8/Babel/wiki/design-patterns/gpgpu/ventus-gpgpu.md"
  - "local:/home/s8/Babel/wiki/design-patterns/source-digests/design-patterns-enterprise-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [idea, architecture, rtl, verification]
topic_tags: [area/computer-architecture, concept/gpgpu, concept/simt, concept/programming-model]
confidence: medium
---

# GPU SIMT Programming Model Source Digest

## Purpose

This digest records official programming-model sources useful for GPGPU vocabulary and architecture discussions. It does not define the local Ventus/GPGPU RTL behavior.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| NVIDIA CUDA C Programming Guide | SIMT/thread/block/grid/memory-space vocabulary and mature GPU programming model context | CUDA compatibility is not implied. |
| AMD ROCm documentation | AMD GPU software stack and accelerator programming context | ROCm compatibility is not implied. |
| Khronos OpenCL | Cross-vendor parallel programming terminology and execution model context | OpenCL support is not implied. |
| Local Ventus/GPGPU note | Project-specific GPGPU architecture and RTL context | Local note and RTL are authoritative. |

## Babel-Specific Application

| Concept | How to use it |
|---|---|
| Kernel launch | Use as vocabulary for host-controlled accelerator work submission; local CSR/queue contract defines implementation. |
| SIMT/SIMD | Use carefully; preserve local execution model and RTL terms. |
| Memory spaces | Use to structure local/global/shared/private terminology only when the local architecture supports the distinction. |
| Barriers/fences | Use as conceptual background; local non-coherent memory contract defines behavior. |
| Occupancy/utilization | Use for performance discussion only with local resource counts and workload assumptions. |

## Non-Substitution Rules

- Do not claim CUDA, ROCm, or OpenCL compatibility without a software stack and conformance evidence.
- Do not map external memory model semantics onto Babel without local architecture review.
- Do not infer warp/wavefront size or scheduler behavior from company documentation unless local RTL confirms it.

## Search Keywords

`SIMT`, `GPGPU`, `CUDA programming guide`, `ROCm`, `OpenCL`, `kernel launch`, `thread block`, `warp`, `wavefront`, `memory space`, `occupancy`.

