---
title: Design Patterns Enterprise Source Map 2026-07-09
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets design-pattern expansion
source_links:
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://registry.khronos.org/OpenCL/"
  - "url:https://rocm.docs.amd.com/projects/HIP/en/latest/understand/programming_model.html"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://opentitan.org/book/util/reggen/index.html"
  - "url:https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "url:https://www.iso.org/standard/74393.html"
  - "url:https://mlcommons.org/benchmarks/inference/"
  - "url:https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "area/computer-architecture"
  - "concept/design-pattern"
  - "concept/provenance"
confidence: high
---

# Design Patterns Enterprise Source Map 2026-07-09

This source map records the evidence families used for the `wiki/design-patterns` enterprise expansion. It intentionally complements existing design-pattern notes without rewriting their local scope.

## Expansion Policy

- Existing notes remain the binding local interpretation for their topics.
- New notes fill missing architecture patterns: command dispatch, event/fault notification, memory ownership, address translation boundary, register schema, physical-aware partitioning, risk coverage, and PPA governance.
- External sources provide vocabulary, review discipline and architecture patterns. Local idea/design constraints decide what is allowed in Phase A.
- Do not infer product compliance from this source map.

## Source Families

| source family | authority class | use in new design patterns | project boundary |
|---|---|---|---|
| UCIe Consortium specifications | primary public specification family | Chiplet manageability, DFx, protocol layering and D2D integration vocabulary. | HIPI remains the local D2D protocol; UCIe is reference vocabulary unless adopted explicitly. |
| Arm AMBA specifications | primary vendor specification family | AXI channel, transaction, ordering, QoS and memory-map terminology. | The local AXI subset is defined by `wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md`. |
| Khronos OpenCL registry | primary open standard family | Command queue, kernel dispatch, event and memory-object concepts for accelerator software interface thinking. | The chiplet does not claim OpenCL runtime compatibility. |
| AMD ROCm HIP and NVIDIA CUDA guides | primary vendor programming docs | GPU execution, stream/event, memory, occupancy and profiling concepts. | Used for concept normalization only; no CUDA/HIP ABI promise. |
| Linux DMA API documentation | primary operating-system documentation | Non-coherent DMA, DMA addresses, cache maintenance and ownership transfer boundaries. | Host runtime is external; Phase A models a static aperture rather than a full IOMMU. |
| Accellera SystemRDL and OpenTitan reggen | primary/high-quality open methodology | Register schema, generated collateral, side-effect fields and documentation consistency. | The project may use SystemRDL/reggen-like patterns without mandating a specific generator. |
| OpenTitan methodology/comportability | high-quality open silicon methodology | Review gates, alerts, interrupts, lifecycle, register quality and reusable IP expectations. | Patterns are adapted to a smaller accelerator chiplet. |
| NASA Systems Engineering and ISO/IEC/IEEE 42010 | high-quality systems/architecture guidance | Stakeholder concerns, viewpoints, requirements, risk, verification and decision evidence. | Lightweight local wiki workflow remains the implementation. |
| MLCommons Inference and Roofline model | benchmark/modeling references | Latency/throughput reporting, workload sizing and compute/memory balance. | Project-specific TinyStories assumptions must be stated before using metrics. |
| PULP AXI, OpenPiton and other open hardware repositories | community/high-quality implementation references | Interconnect, fabric, NoC and reusable RTL design patterns. | Imported patterns require local lint, CDC, formal and review evidence. |

## Local Constraints to Preserve

| constraint | meaning for new design-pattern notes |
|---|---|
| Frozen GPGPU core | New patterns may wrap, observe and schedule, but not silently change the core. |
| Frozen DRAM VIP boundary | Memory patterns must state where simulation VIP stops and product DRAM architecture begins. |
| HIPI-only external path | Do not introduce PCIe, CXL or UCIe as Phase A implementation paths. |
| AXI internal fabric | Use AXI/AXI4-Lite/stream CBB vocabulary for local fabric and CSR paths. |
| Single GPGPU target | Multi-GPU, coherent multi-chiplet and host-SVM patterns are deferred unless the idea authority changes. |
| No-tapeout ASAP7/Cadence harness | Physical-aware patterns should produce review artifacts and constraints, not silicon signoff claims. |

## Added Pattern Areas

| area | why it was missing |
|---|---|
| Command queue and doorbell | Existing notes mention launch, but not a detailed dispatch pattern. |
| Completion/event/fault notification | RAS and command notes need a common event vocabulary. |
| Memory ownership and ordering | Non-coherent DMA note needs a source-to-sink handoff pattern. |
| DMA aperture and translation boundary | Address-space terms need a concrete firewall/IOMMU boundary pattern. |
| Register schema and side effects | Existing SystemRDL contract benefits from a design-pattern view. |
| SIMT resource observability | Ventus guide is broad; architecture needs safe counters without changing core semantics. |
| Physical-aware partitioning | Physical handoff exists; architecture needs earlier partition choices. |
| Risk coverage and fault injection | Requirements trace exists; risk-to-test pattern was under-specified. |
| PPA telemetry | Roofline and traffic notes need an architecture-level PPA governance loop. |
