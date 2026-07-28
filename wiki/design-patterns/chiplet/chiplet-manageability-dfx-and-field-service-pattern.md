---
title: Chiplet Manageability DFx and Field Service Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets manageability dfx
source_links:
  - "local:wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://standards.ieee.org/ieee/1838/5073/"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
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
  - "area/digital-ic-design"
  - "concept/manageability"
  - "concept/dfx"
  - "concept/ras"
confidence: high
---

# Chiplet Manageability DFx and Field Service Pattern

## Purpose

Enterprise chiplets need management behavior that survives partial failures and supports diagnosis. This pattern defines a minimal manageability/DFx plane without turning Phase A into a full product management controller.

## Management Plane Functions

| function | Phase A representation | required visibility |
|---|---|---|
| identity | chiplet ID, revision, feature bitmap | read-only CSR and catalog entry. |
| lifecycle/debug | debug state, unlock attempt, lock reason | sticky status and access policy. |
| link status | HIPI state, profile, training/model status | management-readable status. |
| reset status | reset cause, last failed release stage | sticky reset/fault record. |
| RAS status | first fault, last fault, severity, source | privileged read and clear. |
| test mode | DFT/test enable state model | lifecycle-gated status, not ordinary user control. |
| field service | snapshot of counters and first-fault state | bounded, non-invasive capture. |

## DFx Boundary

| DFx term | local meaning |
|---|---|
| DFT | scan/test access planning and reset/clock-gate test controls. |
| DFD | debug visibility, trace, fault capture and lifecycle gating. |
| DFR | error detection, sticky counters, watchdog and recovery hooks. |
| DFM | package/test/manufacturing constraints tracked as future handoff evidence. |

## Fault-Tolerant Access Rule

At least one management path must remain usable under bulk data-path backpressure. In Phase A, this means:

- management/status traffic must have higher priority than bulk GPGPU memory traffic;
- management reads must not depend on GPGPU forward progress;
- fatal fault state must be latched before reset clears volatile local state;
- debug/test access must remain lifecycle-gated even in failure mode.

## Minimum Register Set

```yaml
manageability_registers:
  CHIPLET_ID:
    fields: [vendor_id, product_id, revision, feature_bitmap]
  MGMT_STATUS:
    fields: [lifecycle_state, debug_locked, link_ready, compute_released]
  RESET_FAULT_STATUS:
    fields: [reset_cause, first_fault_code, first_fault_source, sticky_fatal]
  DFX_STATUS:
    fields: [scan_mode_seen, test_enable_seen, dft_locked, service_snapshot_valid]
  SERVICE_SNAPSHOT_CTRL:
    fields: [capture, clear, busy, privilege_error]
```

## Verification Pattern

| check | method |
|---|---|
| management read under bulk saturation | directed AXI/HIPI backpressure test |
| debug lock blocks privileged controls | access-control test and assertion |
| first fault survives local reset | reset/fault injection test |
| DFT/test controls are not ordinary CSRs | register permission review |
| service snapshot is bounded | watchdog and latency test |

## Guardrails

- Do not add unauthenticated debug bypass paths for easier simulation.
- Do not expose scan/test controls as ordinary runtime features.
- Do not claim IEEE 1838 or UCIe manageability compliance from this pattern.
- Do not let field-service snapshot logic read sensitive buffers unless the security note allows it.
