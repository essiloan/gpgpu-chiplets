---
title: Polling First Optional Interrupt Delivery Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets polling interrupt delivery
source_links:
  - "local:wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md"
  - "local:wiki/interfaces/interrupt/event-interrupt-alert-register-interface-contract.md"
  - "local:wiki/design-patterns/events/interrupt-alert-doorbell-and-fault-event-pattern.md"
  - "url:https://registry.khronos.org/OpenCL/"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/chiplet, area/computer-architecture, concept/interrupt, concept/runtime-abi]
confidence: high
---

# Polling First Optional Interrupt Delivery Contract

## Decision

Phase A completion is polling-first. Interrupt delivery is optional and must be layered on top of durable completion/fault registers, not used as the only correctness path.

## Polling Path

```text
host writes descriptor
  -> host performs required ownership/fence step
  -> host writes doorbell
  -> device accepts or rejects
  -> host polls COMPLETION_STATUS / EVENT_STATUS
  -> host reads COMPLETION_RECORD and optional FAULT_RECORD
  -> host acknowledges completion
```

## Optional Interrupt Path

```text
completion/fault event
  -> interrupt pending bit set if enabled
  -> host receives notification through platform/HIPI model
  -> host reads durable status registers
  -> host clears interrupt pending
  -> host acknowledges completion separately
```

## Interface Rules

- A lost interrupt must not lose completion information.
- Polling must work when interrupt enable bits are zero.
- Interrupt enable writes must be privilege/lifecycle controlled if they can mask fatal notifications.
- Interrupt clear must not acknowledge command completion unless `COMPLETION_ACK` is also written.
- Repeated completions require sequence ID or queue index to prevent stale polling confusion.

## Capability Bits

| bit | meaning |
|---|---|
| `CAP_POLLING_COMPLETION` | mandatory Phase A |
| `CAP_INTERRUPT_NOTIFY` | optional notification path implemented |
| `CAP_INTERRUPT_PER_CLASS_ENABLE` | event class enables are supported |
| `CAP_COMPLETION_SEQUENCE_ID` | completion records carry sequence ID |
| `CAP_FAULT_RECORD_STICKY` | first-fault survives interrupt clear |

## Verification Hooks

1. Run full command completion with interrupts disabled.
2. Enable interrupt and confirm status polling still reports the same completion.
3. Clear interrupt while completion remains unacknowledged.
4. Submit two sequential commands and verify sequence ID disambiguates stale status.
5. Fault path produces both poll-visible fault and optional notification.

