---
title: Non-Coherent Host Device Memory Protocol Contract
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets software-managed memory protocol
source_links:
  - "local:wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:wiki/design-patterns/cache-memory/memory-ordering-fence-and-ownership-transfer-pattern.md"
  - "local:wiki/interfaces/dma-buffer/host-memory-buffer-dma-abi-contract.md"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://docs.kernel.org/core-api/dma-attributes.html"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/chiplet"
  - "concept/dma"
  - "concept/memory-consistency"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Non-Coherent Host Device Memory Protocol Contract

## Decision

Phase A memory is software-managed and non-coherent. The host and accelerator communicate through explicit ownership transfer, descriptor writes, doorbells, completion/status reads and optional readback. Hardware shall not silently add host cache snooping, shared virtual memory, page-fault replay or coherent atomics.

## Ownership State Machine

```text
HOST_OWNS_BUFFER
  host writes/flushes descriptor and payload
  -> HOST_RELEASED_TO_DEVICE
  host writes doorbell through HIPI/AXI-Lite
  -> DEVICE_OWNS_BUFFER
  GPGPU reads/writes local DRAM aperture
  -> DEVICE_COMPLETED
  host observes completion/fault
  -> HOST_RECLAIMS_BUFFER
```

## Protocol Rules

| step | requirement |
|---|---|
| buffer allocation | Host-visible address and device-visible address must be distinguished in documentation. |
| descriptor write | Descriptor is complete before doorbell write. |
| doorbell | Doorbell is an ordering point for command submission, not a cache maintenance primitive by itself. |
| device execution | GPGPU accesses local DRAM through wrapper/fabric, not host coherent memory. |
| completion | Completion write/status means device has finished its local ownership interval. |
| readback | Host must follow the modeled readback/fence policy before consuming results. |

## Banned Inferences

- Do not call this model CXL or PCIe DMA.
- Do not add PASID/SVM, demand paging, ATS or host page-fault replay.
- Do not infer coherent atomics from AXI or HIPI.
- Do not claim Linux DMA API compliance for a bare RTL harness; use Linux docs to guide address/ownership terminology.

## Required MAS Fields

```yaml
memory_ownership_protocol:
  coherency: software_managed_non_coherent
  host_interface: HIPI
  command_submission: descriptor_plus_doorbell
  ownership_states:
    - HOST_OWNS_BUFFER
    - HOST_RELEASED_TO_DEVICE
    - DEVICE_OWNS_BUFFER
    - DEVICE_COMPLETED
    - HOST_RECLAIMS_BUFFER
  prohibited:
    - host_cache_snoop
    - shared_virtual_memory
    - PASID
    - demand_paging
    - coherent_atomics
```

## Verification Hooks

- Doorbell before descriptor ready is rejected or produces a documented fault.
- Completion is not visible until device-side writes are modeled complete.
- Host readback before completion returns old data or a fault according to the ABI model.
- Illegal host access outside DRAM/CSR aperture produces deterministic error.
- Negative test proves no hidden coherent path exists.

