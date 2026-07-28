---
title: Non-Coherent DMA Memory Contract for GPGPU Chiplet
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets software-managed memory
source_links:
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/dma"
  - "concept/memory-consistency"
  - "status/design-relevant"
confidence: high
---

# Non-Coherent DMA Memory Contract for GPGPU Chiplet

## Decision

Phase A memory semantics are software-managed and non-coherent. The host loads data, submits work, polls or reads completion, and explicitly handles ownership, cache maintenance and fences. Hardware shall not implement host cache snooping, directory coherence, shared virtual memory, page fault replay, PASID/SVM or cross-host coherent atomics.

## Evidence and Interpretation

The Linux DMA API documentation distinguishes CPU virtual addresses, CPU physical addresses and bus/DMA addresses, and explains that IOMMUs/bridges may translate device-visible addresses. It also calls out cache-line hazards on DMA-incoherent systems. This is directly relevant to the project because the GPGPU has a 32-bit local DPA while the system architecture requires a 64-bit global physical address map.

Project inference: use a minimal static aperture firewall in Phase A instead of full IOMMU. This matches the `idea` requirement to reduce complexity while preserving address attribution and negative access tests.

## Address Spaces

| Name | Meaning | Phase A treatment |
|---|---|---|
| HVA | Host virtual address | Host software only, never visible in RTL. |
| HPA | Host physical address | Optional software-side concept, not directly trusted by chiplet. |
| IOVA/DMA address | Device-visible bus address after mapping | Phase A may model as explicit host-provided physical/load address. |
| DPA | GPGPU device physical/local address | Raw 32-bit GPU address. |
| SPA | 64-bit system physical address inside logic die | `window_base + DPA` after firewall translation. |
| MMIO/CSR | Control/status region | Accessed through HIPI endpoint and AXI4-Lite/CSR. |

## Phase A Contract

```yaml
memory_model:
  coherency: software_managed_non_coherent
  gpgpu_dpa_width_bits: 32
  system_pa_width_bits: 64
  windows:
    - name: dram_window0
      base: "configured CSR"
      size: "256MiB or 512MiB wrapper target"
      permissions: [gpgpu_read, gpgpu_write, host_load, host_readback]
  default_policy: deny
  fences:
    host_to_device: "host clean/sync before doorbell"
    device_to_host: "completion visible before host reads result"
  cache_policy:
    phase_a: "non-cacheable or explicit clean/invalidate in software model"
```

## Required Rules

- All DMA apertures are closed after reset.
- Host or firmware must configure a small set of static windows before launching.
- Reserved holes return deterministic fault response and increment a counter.
- Completion must imply device writes are visible through the chosen host readback path.
- Backdoor preload/dump tasks in simulation are testbench features, not product ABI.
- Memory ownership transitions must be documented in the host runtime ABI and tested.

## Verification

Minimum tests:

1. Host loads model buffer, rings doorbell, kernel reads data, completion observed.
2. GPGPU access outside aperture returns fault.
3. Host reads result only after completion/fence.
4. Reset during outstanding memory access drains, poisons or cancels deterministically.
5. Misaligned or partial writes preserve byte strobe behavior.

## Deferred Features

Full IOMMU, PASID, page tables, demand paging, cache coherent host memory and page fault replay are deferred. They require a new architecture version and cannot be introduced as local RTL convenience changes.

