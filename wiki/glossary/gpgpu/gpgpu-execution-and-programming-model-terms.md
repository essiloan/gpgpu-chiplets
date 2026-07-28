---
title: GPGPU Execution and Programming Model Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/gpgpu/ventus-gpgpu.md"
  - "local:wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
  - "url:https://rocm.docs.amd.com/projects/HIP/en/latest/understand/programming_model.html"
  - "url:https://docs.riscv.org/reference/isa/unpriv/unpriv-index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/chiplet"
  - "concept/gpgpu"
  - "concept/simt"
  - "concept/glossary"
confidence: high
---

# GPGPU Execution and Programming Model Terms

This glossary provides retrieval vocabulary around the frozen/local GPGPU core. Vendor programming guides are used to normalize common SIMT terms, but they do not imply CUDA or ROCm compatibility.

## Execution Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| GPGPU | general-purpose GPU | GPU-style accelerator used for non-graphics compute workloads. | Project target is a GPGPU chiplet around a frozen/local Ventus-style core. | AI accelerator in general. Not every accelerator uses SIMT execution. |
| SIMT | single instruction, multiple threads | Execution style where many lanes/threads follow a shared instruction stream with per-lane state. | Use when discussing warp/wavefront-like execution, divergence and memory coalescing assumptions. | SIMD. SIMD is vector-lane data parallelism from one instruction; SIMT exposes thread-like programming. |
| thread | work-item | Logical execution element in a GPU kernel. | Use for programming-model discussion only; RTL may represent groups of threads as lanes, warps or wavefronts. | OS thread or hardware process. |
| warp | wavefront, subgroup | Group of threads executed together by a GPU execution unit. | Use "warp/wavefront-like group" unless the local Ventus documentation defines the exact term and width. | Vector register group. |
| block | work-group, CTA | Group of threads scheduled together with possible shared resources. | Useful for workload and command-queue vocabulary. | RTL block. Avoid using "block" without context. |
| grid | ND-range | Collection of work-groups launched by a kernel. | Host-runtime command notes may use grid/work-group vocabulary for launch metadata. | Physical chiplet grid or floorplan grid. |
| kernel | GPU kernel, device function | Program entry executed across many GPU work-items. | Use for command queue, host runtime ABI and workload modeling. | OS kernel. |
| divergence | branch divergence | Condition where lanes in a SIMT group take different control-flow paths. | Relevant to performance modeling and verification of masks/predicates. | Pipeline hazard. Divergence is programming-model control flow. |
| predicate mask | active mask, lane mask | Per-lane enable state controlling which work-items participate in an operation. | Useful in Ventus/GPGPU review and scoreboard expectations. | AXI strobe. Byte strobes are memory data qualifiers, not lane execution masks. |
| occupancy | resident work | Degree to which execution resources hold active warps/work-groups. | Use as a performance planning term only if local hardware counters or model supports it. | FIFO occupancy. |
| coalescing | memory coalescing | Combining or organizing per-lane memory requests into wider or more efficient transactions. | Important for AXI traffic matrix and memory bottleneck analysis. | Cache coherence. Coalescing changes request shape, not global memory consistency policy by itself. |
| shared memory | local data share, LDS | Programmer-visible on-chip memory shared within a work-group in many GPU models. | Only use if local Ventus/core documentation exposes such a storage class. | SRAM wrapper or scratchpad unless the software contract says so. |
| global memory | device memory | Memory space visible to GPU kernels for large data. | Maps to the project non-coherent DMA/memory contract and DRAM VIP aperture. | Host cache-coherent memory unless coherency is explicitly specified. |
| memory fence | barrier, synchronization primitive | Operation that constrains visibility/order of memory operations under a programming model. | Project notes currently emphasize software-managed non-coherent memory and explicit ordering. | AXI response. A bus response is not a programming-model fence. |
| roofline model | arithmetic intensity model | Performance model comparing compute throughput and memory bandwidth limits. | Used for TinyStories/workload architecture planning. | RTL timing closure model. Roofline is workload-level, not gate-level timing evidence. |

## Project Interpretation

- Use vendor GPGPU terms to improve search and communication, not to create an ABI promise.
- When an entry affects RTL or verification, resolve it against `wiki/design-patterns/gpgpu/ventus-gpgpu.md` and the actual frozen local core.
- Performance terms such as occupancy, coalescing and roofline must include workload, data type, frequency and bandwidth assumptions before they support an architecture decision.
- Avoid mixing SIMT-level memory semantics with AXI transaction ordering. The software-visible memory model and internal fabric rules are separate contracts.

## Read Next

| topic | local note |
|---|---|
| local GPGPU reference | `wiki/design-patterns/gpgpu/ventus-gpgpu.md` |
| workload performance | `wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md` |
| memory contract | `wiki/design-patterns/dma/non-coherent-dma-memory-contract.md` |
| command ABI | `wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md` |
| AXI traffic | `wiki/design-patterns/chiplet/traffic-matrix-bandwidth-latency-budget.md` |
