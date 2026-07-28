---
title: Event Interrupt Alert Register Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets event interrupt alert registers
source_links:
  - "local:wiki/design-patterns/events/interrupt-alert-doorbell-and-fault-event-pattern.md"
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "url:https://opentitan.org/book/util/reggen/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "concept/interrupt"
  - "concept/alert"
  - "concept/register-map"
confidence: high
---

# Event Interrupt Alert Register Interface Contract

## Decision

The interface layer shall separate doorbell, completion, interrupt, alert and telemetry events in registers and MAS. These concepts may converge in software handling, but they must remain distinct at the hardware interface boundary.

## Event Classes

| class | direction | persistence | clear authority |
|---|---|---|---|
| doorbell | host -> device | side-effecting write event | not clearable status |
| completion | device -> host | stored until host acknowledgement | host/runtime |
| interrupt | device -> host | pending notification | host/runtime, class enable |
| alert | device -> management/security | sticky until privileged clear or reset policy | lifecycle/privileged |
| telemetry | internal -> debug/status | sampled or counter-based | debug/privileged |

## Register Set

| register | access | rule |
|---|---|---|
| `EVENT_STATUS` | RO | summary of live and sticky event state |
| `EVENT_ENABLE` | RW privileged | enables interrupt notification by class |
| `EVENT_CLEAR` | WO/W1C | clears allowed interrupt/event pending bits |
| `ALERT_STATUS` | RO/sticky | fatal/security/containment events |
| `ALERT_CLEAR` | WO privileged | clears only reviewed classes |
| `COMPLETION_STATUS` | RO/sticky | command success/fault/timeout/killed |
| `COMPLETION_ACK` | WO | host acknowledgement, includes sequence ID |
| `DOORBELL` | WO side-effect | launch or control token |

## Ordering Rules

- Doorbell acceptance must not clear previous completion unless host acknowledgement is valid.
- Interrupt pending is a notification bit, not the only completion record.
- Alert status is visible even when interrupts are disabled.
- Event clear racing with a new event must have deterministic priority.
- First-fault information must not be erased by ordinary interrupt clear.

## Generated Metadata

```yaml
event_register:
  name:
  event_class: doorbell | completion | interrupt | alert | telemetry
  access:
  sticky:
  clear_policy:
  privilege:
  reset_behavior:
  sequence_id_field:
```

## Verification Hooks

1. Completion with interrupt disabled leaves completion record visible.
2. Alert with interrupts disabled remains sticky and privileged-readable.
3. Event clear racing with new event follows priority rule.
4. Doorbell write while busy returns deterministic status.
5. First-fault survives ordinary `EVENT_CLEAR`.

