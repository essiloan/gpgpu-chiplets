---
title: Interrupt Alert Doorbell and Fault Event Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets event architecture
source_links:
  - "local:wiki/design-patterns/command-queue/command-queue-doorbell-dispatch-architecture.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "url:https://registry.khronos.org/OpenCL/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/interrupt"
  - "concept/alert"
  - "concept/event"
confidence: high
---

# Interrupt Alert Doorbell and Fault Event Pattern

## Purpose

This pattern separates four event concepts that are often conflated: doorbells, completions, interrupts and alerts. Keeping them separate prevents host-control bugs and makes fault containment auditable.

## Event Classes

| event class | direction | meaning | persistence |
|---|---|---|---|
| doorbell | host to device | request to consume a command or control action | edge or write event; rejected if invalid |
| completion | device to host | command finished with success or failure status | stored record until consumed |
| interrupt | device to host | notification that software should inspect state | level or edge according to ABI |
| alert | device/internal to management | security, fatal or escalation condition | sticky until privileged clear/reset |
| telemetry event | device/internal | diagnostic event, performance threshold or debug marker | optional sampled record |

## Event Routing

```text
doorbell CSR
  -> command validator
  -> dispatch state machine
  -> completion record
  -> optional interrupt pending bit

fault source
  -> RAS classifier
  -> first-fault log
  -> alert/escalation policy
  -> optional interrupt pending bit
```

## Register Pattern

| register | fields | rule |
|---|---|---|
| `EVENT_STATUS` | completion, fault, alert, overflow | read-only live/sticky summary |
| `EVENT_ENABLE` | interrupt enables by class | lifecycle/privilege controlled |
| `EVENT_CLEAR` | write-one-clear bits | only clears allowed classes |
| `ALERT_STATUS` | fatal/security escalation bits | sticky and privileged |
| `DOORBELL` | command queue index or launch token | write-only or side-effecting |

## Design Rules

- Doorbell writes must not be treated as interrupts.
- Interrupt pending bits must not be the only source of completion status.
- Alerts must remain visible even if interrupts are disabled.
- Event clear must not erase first-fault information unless explicitly privileged.
- Completion and fault ordering must be defined when a command fails after partial execution.

## Verification Hooks

| scenario | expected behavior |
|---|---|
| completion with interrupt disabled | completion record visible, no interrupt notification |
| alert with interrupt disabled | alert status sticky and management-readable |
| repeated doorbell while busy | busy/fault path deterministic |
| clear while new event arrives | no lost event under defined priority |
| reset after alert | reset cause or first-fault state preserved according to RAS note |
