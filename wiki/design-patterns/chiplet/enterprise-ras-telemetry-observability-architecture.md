---
title: Enterprise RAS Telemetry and Observability Architecture
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets RAS telemetry
source_links:
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/alert_handler/"
  - "https://mlcommons.org/benchmarks/inference/"
  - "local:/home/s8/Babel/wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/ras"
  - "concept/telemetry"
  - "concept/observability"
confidence: high
---

# Enterprise RAS Telemetry and Observability Architecture

## Decision

Telemetry is an architecture feature, not an afterthought. Phase A should expose enough counters and first-fault state to explain performance, correctness, security and recoverability failures.

## Telemetry Classes

| Class | Examples |
|---|---|
| Performance | cycles, instruction counters, bytes, latency histogram, backpressure cycles. |
| Fabric | outstanding depth, decode errors, timeouts, ID allocation failures. |
| Memory | read/write beats, bank select, poison, error injection, capacity boundary hits. |
| HIPI/link | link state, retry/CRC/model error counters, VC occupancy if modeled. |
| Security | denied access, debug unlock attempts, lifecycle transitions. |
| Boot/power | reset cause, boot stage, drain status, throttle status. |
| Verification | coverage hooks, assertion failure category, fault injection trigger. |

## Counter Rules

- Counters must have clear reset behavior.
- Saturating counters are preferred for fault/error paths.
- First-fault log latches until privileged clear.
- Last-fault log may update continuously.
- Performance counters must be attributable to requester or traffic class where feasible.
- Debug/trace access is lifecycle-gated.

## Minimal Telemetry Schema

```yaml
telemetry:
  first_fault:
    code:
    source:
    requester_id:
    address:
    cycle:
  performance:
    gpgpu_cycles:
    mem_read_beats:
    mem_write_beats:
    adapter_backpressure_cycles:
  security:
    denied_access_count:
    debug_unlock_attempts:
  boot_power:
    reset_cause:
    boot_state:
    throttle_cycles:
```

## Observability Paths

At least one path must work when GPGPU is held in reset:

- management CSR via HIPI sideband/model;
- debug/JTAG-like path;
- simulation report artifact.

## Verification

1. Every injected fault updates first-fault or expected counter.
2. Counter clear requires privileged access.
3. Performance microbench counters match expected traffic.
4. Fatal state remains observable after reset policy.
5. Locked state prevents trace buffer read unless allowed.

