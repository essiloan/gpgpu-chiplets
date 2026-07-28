---
title: SIMT Resource Occupancy and Forward Progress Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets simt observability
source_links:
  - "local:wiki/design-patterns/gpgpu/ventus-gpgpu.md"
  - "local:wiki/glossary/gpgpu/gpgpu-execution-and-programming-model-terms.md"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
  - "url:https://rocm.docs.amd.com/projects/HIP/en/latest/understand/programming_model.html"
  - "url:https://registry.khronos.org/OpenCL/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/computer-architecture, concept/gpgpu, concept/simt, concept/forward-progress]
confidence: high
---

# SIMT Resource Occupancy and Forward Progress Pattern

## Purpose

This pattern defines safe architecture-level observability for SIMT-like execution without changing the frozen GPGPU core. It helps performance and verification reason about progress, stalls and resource pressure.

## Observability Classes

| class | examples | allowed implementation |
|---|---|---|
| launch progress | command accepted, dispatched, completed | wrapper state/counters |
| memory pressure | AXI read/write beats, outstanding depth, backpressure cycles | fabric and adapter counters |
| execution progress | active wave/warp-like group count, retired instruction proxy | only if exposed by core or safe wrapper observation |
| stall reason | memory wait, command wait, fault hold, reset hold | wrapper-local cause counters |
| occupancy estimate | resident work or active context proxy | estimate only unless core exposes exact state |

## Forward-Progress Contract

```yaml
forward_progress:
  command_accept:
    bounded_by: command_queue_space
    failure_status: busy_or_fault
  descriptor_validation:
    bounded_by: validation_fsm_timeout
    failure_status: malformed_descriptor
  gpgpu_execution:
    bounded_by: watchdog_if_enabled
    failure_status: execution_timeout
  memory_response:
    bounded_by: fabric_timeout
    failure_status: memory_timeout_or_poison
  completion_write:
    bounded_by: completion_path_timeout
    failure_status: completion_write_failed
```

## Counter Schema

| counter | meaning | reset behavior |
|---|---|---|
| `cmd_accepted_count` | accepted launch commands | clear-on-reset, optional privileged clear |
| `cmd_completed_count` | successful completions | clear-on-reset |
| `cmd_failed_count` | faulted completions | sticky threshold optional |
| `gpu_active_cycles` | wrapper believes core is active | clear-on-reset |
| `gpu_wait_mem_cycles` | memory backpressure while active | clear-on-reset |
| `fabric_timeout_count` | in-flight transaction exceeded timeout | sticky or saturating |
| `watchdog_count` | no-progress timeout events | sticky |

## Design Rules

- Do not infer exact warp/wavefront occupancy unless the frozen core exposes it.
- Do not drive scheduling decisions from approximate counters unless the error model is documented.
- Keep progress counters outside the performance-critical GPGPU core where possible.
- Treat watchdog timeout as a fault source, not a normal flow-control mechanism.
- Every forward-progress assumption must be paired with a verification scenario.

## Verification Hooks

| check | method |
|---|---|
| no false success after timeout | directed timeout/fault test |
| backpressure increments memory stall counters | AXI backpressure regression |
| reset clears live counters and preserves sticky faults | reset/fault test |
| approximate occupancy is documented | review checklist |
| command eventually completes under fair memory | bounded liveness or simulation watchdog |
