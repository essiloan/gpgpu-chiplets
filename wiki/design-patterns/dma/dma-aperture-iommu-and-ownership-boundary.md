---
title: DMA Aperture IOMMU and Ownership Boundary Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets dma aperture
source_links:
  - "local:wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/dma"
  - "concept/iommu"
  - "concept/address-map"
confidence: high
---

# DMA Aperture IOMMU and Ownership Boundary Pattern

## Purpose

This pattern defines the boundary between a simple static DMA aperture and a full IOMMU/SVM design. Phase A uses the simple aperture model; IOMMU-like features are explicitly deferred.

## Address Translation Classes

| class | capability | Phase A status |
|---|---|---|
| static aperture | base/limit/permission checks over device-visible addresses | allowed and expected |
| window translation | local DPA plus base into wider system address | allowed if deterministic |
| requester attribution | requester ID or source tag used for permission checks | expected for debug/security |
| IOMMU page translation | page tables, TLB, faults and invalidation | deferred |
| shared virtual memory | device uses process virtual addresses | rejected for Phase A |
| page fault replay | device stalls and resumes after host resolves fault | rejected for Phase A |

## Aperture Record

```yaml
dma_aperture:
  id:
  local_dpa_base:
  local_dpa_size:
  system_base:
  system_limit:
  permissions: [host_write, host_read, gpgpu_read, gpgpu_write]
  requester_mask:
  cache_policy: non_coherent
  fault_response: decode_error | slave_error | poison_completion
  counters: [accepted, denied, boundary_cross, permission_fault]
```

## Ownership Boundary

| phase | owner | required action |
|---|---|---|
| allocate/map | host/runtime | create buffer and determine device-visible address. |
| prepare for device read | host/runtime | clean/cache-sync if non-coherent, write descriptor, fence before doorbell. |
| device execution | GPGPU/wrapper | access only within aperture and permissions. |
| prepare for host readback | wrapper/device | write completion after device writes are visible in the modeled contract. |
| host consume | host/runtime | invalidate/cache-sync if non-coherent, then read result. |

## Fault Rules

- Out-of-range access must produce deterministic fault status.
- Permission fault must identify requester/aperture when available.
- Fault response must not deadlock the AXI fabric.
- A denied write must not partially update memory.
- A denied read must not leak protected data.

## Guardrails

- Do not call the static aperture an IOMMU.
- Do not introduce PASID, ATS, page tables or SVM terminology unless the architecture is reopened.
- Do not allow host-provided descriptor addresses to bypass aperture checks.
- Do not hide cache-maintenance requirements inside the doorbell.
