---
title: Host Memory Buffer DMA ABI Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets host buffer DMA ABI
source_links:
  - "local:wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:wiki/design-patterns/dma/dma-aperture-iommu-and-ownership-boundary.md"
  - "local:wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://registry.khronos.org/OpenCL/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/dma"
  - "concept/runtime-abi"
  - "concept/memory-consistency"
confidence: high
---

# Host Memory Buffer DMA ABI Contract

## Decision

Phase A uses software-managed, non-coherent host/device buffers. The host runtime owns descriptor construction, buffer placement, explicit handoff and result visibility. The hardware exposes deterministic apertures, fault records and completion status; it does not provide full IOMMU, PASID/SVM or coherent shared memory.

## Buffer Classes

| buffer | host before launch | device during run | host after completion |
|---|---|---|---|
| weights | write and hand off | read-only | optional read/debug |
| prompt/input | write and hand off | read-only | no mutation expected |
| KV cache | initialize or preserve | read/write | inspect only after fence/completion |
| workspace/activation | allocate | read/write | undefined unless exported |
| result | allocate and hand off | write | read after completion/fence |
| completion/fault | allocate/CSR mirror | write status | poll/read |

## Ownership State Machine

```text
HOST_OWNED
  -> HOST_WRITTEN
  -> HOST_CACHE_MAINTENANCE_DONE
  -> DEVICE_OWNED
  -> DEVICE_COMPLETED_OR_FAULTED
  -> DEVICE_CACHE_MAINTENANCE_DONE
  -> HOST_VISIBLE
```

The exact cache maintenance primitive is platform-dependent. The interface contract records the required ordering points; it does not claim a specific host OS implementation.

## ABI Requirements

- Descriptor addresses must be inside allowed static apertures.
- Buffer length, alignment and access direction must be validated before dispatch.
- Hardware must reject device writes to read-only regions when firewall policy marks them read-only.
- Completion must identify success, fault, timeout, killed/reset and partial execution where applicable.
- Host-visible result read before completion is a software contract violation and should be caught in test harness.

## Descriptor Fields

```yaml
buffer_descriptor:
  address:
  length_bytes:
  direction: host_to_device | device_to_host | bidirectional
  aperture_id:
  alignment:
  ownership_epoch:
  flags:
    interrupt_on_completion:
    preserve_after_fault:
    debug_read_allowed:
```

## Verification Hooks

1. Valid ownership sequence completes.
2. Device write to read-only weights region faults.
3. Host readback before completion is flagged by harness checks.
4. Misaligned or out-of-range buffer is rejected before GPGPU release.
5. Faulted command leaves completion/fault record visible.

