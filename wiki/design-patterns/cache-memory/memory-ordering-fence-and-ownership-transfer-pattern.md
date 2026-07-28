---
title: Memory Ordering Fence and Ownership Transfer Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets memory ordering
source_links:
  - "local:wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
  - "local:wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://registry.khronos.org/OpenCL/"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/chiplet"
  - "concept/memory-consistency"
  - "concept/dma"
  - "concept/fence"
confidence: high
---

# Memory Ordering Fence and Ownership Transfer Pattern

## Purpose

This pattern gives the non-coherent memory contract an explicit handoff sequence. It prevents a common architecture bug: command launch appears correct, but descriptor or result visibility is undefined.

## Ownership States

| state | owner | allowed access |
|---|---|---|
| `HOST_DIRTY` | host/runtime | host may write; device must not consume. |
| `HOST_PREPARED` | host/runtime | host has performed required clean/sync and descriptor writes. |
| `DEVICE_OWNED` | device/GPGPU | device may read/write according to aperture. |
| `DEVICE_DONE` | device/wrapper | device writes complete; completion is ready. |
| `HOST_CONSUMABLE` | host/runtime | host has invalidated/synced as needed and may read. |
| `FAULTED` | management/RAS | owner transition failed; host must inspect fault. |

## Handoff Sequence

```text
host writes input buffers and descriptor
  -> host clean/sync for device-read regions
  -> host writes doorbell
  -> wrapper validates descriptor and aperture
  -> GPGPU/device reads and writes memory
  -> wrapper ensures completion record is ordered after device writes
  -> host observes completion
  -> host invalidate/sync for device-write regions
  -> host reads result buffers
```

## Fence Points

| fence point | reason | evidence |
|---|---|---|
| before doorbell | descriptor and input data must be visible to device | host/runtime API rule or testbench ordering model |
| before completion visible | device writes must be visible before success status | wrapper/fabric ordering rule |
| before host readback | host cache must not supply stale data | host/runtime cache maintenance |
| before reset/reuse | stale outstanding transactions must not target reused buffers | drain/cancel/poison policy |

## Verification Cases

| case | expected result |
|---|---|
| missing host prepare in test model | explicit negative test or documented not modeled |
| descriptor write after doorbell | command validator catches version/length mismatch or test records undefined behavior |
| device writes result after completion | assertion/scoreboard failure |
| host reads before completion | software/testbench error, not hardware success |
| reset before ownership returns | completion marked failed or buffer poisoned |

## Guardrails

- Do not treat AXI response ordering as the entire software memory model.
- Do not rely on simulation scheduling order as a cache-coherency substitute.
- Do not add hardware coherence to solve missing software ownership rules.
- Do not reuse a command/result buffer until ownership state is explicit.
