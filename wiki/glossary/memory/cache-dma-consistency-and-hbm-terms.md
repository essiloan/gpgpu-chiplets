---
title: Cache DMA Consistency and HBM Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md"
  - "local:wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md"
  - "local:wiki/design-patterns/chiplet/traffic-matrix-bandwidth-latency-budget.md"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
  - "url:https://openroad.readthedocs.io/en/latest/main/src/sta/README.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, physical-design]
topic_tags:
  - "area/computer-architecture"
  - "area/chiplet"
  - "concept/memory"
  - "concept/dma"
  - "concept/glossary"
confidence: high
---

# Cache DMA Consistency and HBM Terms

This glossary defines memory-system terms used in the local GPGPU chiplet architecture. The project baseline is software-managed non-coherent DMA unless a later note changes that contract.

## Memory Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| DMA | direct memory access | Hardware-initiated data movement without the CPU executing each data load/store. | Used for host/GPGPU memory movement and command/data staging. | Coherent cache access. DMA may be non-coherent. |
| non-coherent DMA | software-managed DMA | DMA path that does not automatically maintain cache coherence with CPU caches. | Current project memory contract. Software or runtime must manage visibility. | Weakly ordered coherent memory. |
| cache coherence | coherency | Mechanism that keeps cached copies consistent according to a coherence protocol. | Not assumed for Phase A GPGPU/device memory. | Memory consistency. Coherence is about copies; consistency is about ordering/visibility rules. |
| memory consistency | memory model | Rules describing the allowed visibility/order of memory operations. | Needed for host-device synchronization and fences. | AXI ordering only. Bus ordering does not fully define software memory semantics. |
| fence | barrier | Operation that enforces visibility or ordering constraints. | Required concept for non-coherent data handoff and command queue synchronization. | Reset or interrupt. |
| cache flush | clean/writeback | Operation that writes dirty cache data back to memory. | Host runtime may need this before device reads non-coherent buffers. | Cache invalidate, which discards or marks stale lines. |
| cache invalidate | invalidate | Operation making cached data unavailable/stale so future reads fetch fresh data. | Host runtime may need this after device writes. | Flush/writeback. |
| scratchpad | local memory, SRAM buffer | Explicitly managed local storage rather than transparent cache. | Useful for GPGPU memory hierarchy discussion if local core exposes it. | Shared memory in a vendor programming model unless mapped by ABI. |
| DRAM VIP | memory model, verification IP | Simulation model standing in for a DRAM or memory subsystem. | Phase A uses frozen DRAM VIP boundary, not a full physical DRAM stack. | Physical HBM stack. |
| HBM | high-bandwidth memory | Stacked DRAM product family with very high bandwidth. | Reference term for bandwidth/stacking discussions; local Phase A contract is DRAM VIP unless stated. | Any wide SRAM or local memory. |
| TSV | through-silicon via | Vertical interconnect through a die, often discussed in stacked memory. | Appears in DRAM stack architecture notes as physical context. | Package bump or on-chip via. |
| bank | memory bank | Independently addressable memory subdivision. | Important for performance modeling and conflict analysis. | AXI ID or requester. |
| row buffer | DRAM row buffer | DRAM internal row activation state affecting latency/bandwidth. | Use only as background unless the VIP models row behavior. | Cache line. |
| traffic matrix | bandwidth matrix | Table of source-target traffic volume, burstiness and latency expectations. | Architecture input for fabric, FIFO and memory sizing. | Functional connectivity matrix only. |
| arithmetic intensity | ops per byte | Workload ratio of compute operations to memory traffic. | Used by roofline-style TinyStories/workload analysis. | AXI bus utilization. |
| memory aperture | address window | Address range exposing memory or device buffers. | Used for host-visible device memory and DRAM VIP mapping. | Physical memory die size. |

## Project Guardrails

- Do not imply hardware cache coherence for the GPGPU path unless a design note, RTL interface and verification plan are present.
- State who performs flush/invalidate/fence actions: host runtime, driver, firmware, testbench or hardware.
- Distinguish "simulated memory behavior" from physical DRAM/HBM implementation claims.
- Tie bandwidth terms to frequency, bus width, efficiency and traffic pattern.

## Read Next

| topic | local note |
|---|---|
| non-coherent DMA contract | `wiki/design-patterns/dma/non-coherent-dma-memory-contract.md` |
| memory hierarchy | `wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md` |
| DRAM/VIP boundary | `wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md` |
| traffic budget | `wiki/design-patterns/chiplet/traffic-matrix-bandwidth-latency-budget.md` |
