---
title: Host Runtime Command Queue ABI Architecture
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets host runtime ABI
source_links:
  - "https://www.khronos.org/opencl/"
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
  - "local:/home/s8/Babel/wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/runtime-abi"
  - "concept/opencl"
  - "status/design-relevant"
confidence: high
---

# Host Runtime Command Queue ABI Architecture

## Decision

Phase A uses a minimal host runtime ABI: one launch descriptor, one doorbell, one completion/fault path and polling-first operation. OpenCL command queues are a useful conceptual reference, but the hardware ABI shall remain much smaller than a full OpenCL runtime.

## ABI Objects

| Object | Producer | Consumer | Notes |
|---|---|---|---|
| Launch descriptor | host/runtime | command CSR adapter | Packed to raw `GPU.io_host_req`. |
| Doorbell | host/runtime | local controller/adapter | One-shot submit signal. |
| Completion | GPGPU wrapper | host/runtime | Success, fault, timeout, killed/reset. |
| Fault record | RAS/fabric/firewall | host/runtime/debug | First-fault and last-fault visible. |
| Result buffer | GPGPU | host/runtime | Read only after completion/fence. |
| Capability/version | chiplet | host/runtime | ABI compatibility check. |

## Minimal Descriptor

```yaml
launch_descriptor:
  version:
  flags:
  wg_id:
  num_wf:
  wf_size:
  start_pc:
  kernel_asid:
  kernel_size_3d: [x, y, z]
  csr_knl:
  vgpr_size_total:
  sgpr_size_total:
  lds_size_total:
  vgpr_size_per_wf:
  sgpr_size_per_wf:
  pds_size_per_wf:
  pds_baseaddr:
  gds_baseaddr:
  gds_size_total:
  asid:
```

## ABI State Machine

```text
IDLE
  -> DESCRIPTOR_WRITTEN
  -> DOORBELL_SEEN
  -> HOST_REQ_PACKED
  -> GPU_RUNNING
  -> COMPLETED | FAULTED | TIMEOUT | KILLED
  -> HOST_ACK
  -> IDLE
```

## Register Rules

- Descriptor fields are captured atomically at doorbell or via versioned valid bit.
- Doorbell writes while busy return error or set `SUBMIT_WHILE_BUSY`.
- Completion includes descriptor sequence ID.
- Fault code is stable until host acknowledgement.
- ABI version and capability bits are read-only and generated from source.
- Polling is mandatory; interrupt is optional Phase B.

## Verification

Minimum tests:

1. Valid descriptor -> host_req field pack.
2. Doorbell while busy -> visible error.
3. Completion sequence ID matches descriptor.
4. Fault record survives reset policy as specified.
5. Host readback before completion is flagged as software contract violation in test harness.

## Deferred Features

Multi-queue scheduling, preemption, MSI-X-like interrupts, multi-process contexts, virtual memory faults and coherent shared memory are deferred. They require new ABI version and architecture review.

