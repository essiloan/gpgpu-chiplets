---
title: Command Queue Doorbell Dispatch Architecture
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets command dispatch
source_links:
  - "local:wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md"
  - "local:wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md"
  - "url:https://registry.khronos.org/OpenCL/"
  - "url:https://rocm.docs.amd.com/projects/HIP/en/latest/understand/programming_model.html"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/command-queue"
  - "concept/doorbell"
  - "concept/gpgpu"
confidence: high
---

# Command Queue Doorbell Dispatch Architecture

## Purpose

This pattern defines a minimal host-to-GPGPU dispatch path. It borrows queue, stream and event vocabulary from OpenCL/HIP/CUDA, but the local implementation is a small deterministic command ABI, not a full vendor runtime.

## Dispatch Components

| component | role | owner |
|---|---|---|
| descriptor memory | host-written command payload and buffer addresses | external host/runtime plus device aperture |
| doorbell register | host-visible launch trigger | wrapper CSR shell |
| command validator | checks version, size, permissions and busy state | wrapper shell |
| dispatch bridge | maps accepted command to frozen core host/request interface | wrapper shell |
| completion record | status, error, timestamp/counter and output pointer | wrapper shell or completion memory |
| fault path | malformed descriptor, protection fault or timeout | RAS/fault containment |

## Descriptor Contract

```yaml
command_descriptor:
  magic:
  version:
  opcode: infer | preload | clear | debug | reserved
  flags:
    interrupt_on_completion:
    profile_enable:
    fence_before_start:
    fence_after_complete:
  input_regions:
    weights_addr:
    kv_cache_addr:
    prompt_addr:
    workspace_addr:
  output_regions:
    result_addr:
    completion_addr:
  dimensions:
    prompt_tokens:
    decode_tokens:
    batch_size:
  security:
    requester_id:
    aperture_id:
  checksum_or_length:
```

## Doorbell Rules

- Doorbell write is accepted only when the command interface is idle or queue space is available.
- Doorbell does not bypass descriptor validation.
- Doorbell acceptance must be ordered after host writes to the descriptor region according to the memory ownership pattern.
- A rejected doorbell must produce deterministic status, not a silent drop.
- Reset while a command is active must either drain, cancel, poison or mark the command failed.

## State Machine

```text
IDLE
  -> DOORBELL_SEEN
  -> FETCH_OR_LATCH_DESCRIPTOR
  -> VALIDATE_DESCRIPTOR
  -> CHECK_APERTURE_AND_LIFECYCLE
  -> DISPATCH_TO_GPGPU_WRAPPER
  -> WAIT_FOR_COMPLETION_OR_TIMEOUT
  -> WRITE_COMPLETION_AND_STATUS
  -> IDLE
  -> FAULT_HOLD on validation/security/timeout errors
```

## Verification Hooks

| scenario | expected evidence |
|---|---|
| valid single command | directed launch and completion scoreboard |
| doorbell while busy | deterministic busy response or queued behavior |
| malformed descriptor | fault completion and first-fault log |
| bad aperture | firewall denial and no GPGPU release |
| reset during dispatch | no stale completion success |
| backpressure on completion write | timeout/drain behavior visible |

## Read Next

| topic | local note |
|---|---|
| host ABI | `wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md` |
| event/fault notification | `wiki/design-patterns/events/interrupt-alert-doorbell-and-fault-event-pattern.md` |
| memory ownership | `wiki/design-patterns/cache-memory/memory-ordering-fence-and-ownership-transfer-pattern.md` |
| RAS | `wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md` |
