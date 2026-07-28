---
title: RAS Debug and Fault Containment Contract
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets RAS debug
source_links:
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/alert_handler/"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/ras"
  - "concept/debug"
  - "status/design-relevant"
confidence: high
---

# RAS Debug and Fault Containment Contract

## Purpose

This note defines a minimal Reliability, Availability, Serviceability and debug contract for Phase A. The goal is not product-grade RAS; it is to make faults observable, attributable and containable so the harness can debug wrapper, AXI, HIPI endpoint and DRAM VIP integration.

## Fault Classes

| Class | Examples | Required response |
|---|---|---|
| Data correctable | retry success, correctable memory model error | counter and optional threshold interrupt. |
| Data uncorrectable | DRAM poison, retry exhausted, illegal response | poison/fault queue, block completion as failed. |
| Protocol | invalid burst, ID reuse, decode miss | deterministic error response and first-fault log. |
| Security | unauthorized DMA, locked debug access | alert, sticky status, optional command block. |
| Availability | watchdog, link training fail, hung adapter | timeout, drain/cancel/poison, recovery state. |
| Thermal/power model | throttle request, emergency model event | status and throttle/reset hook. |

## Required Observability

At least two access paths should reveal early failure state:

- management/debug CSR path through HIPI sideband or host-visible CSR;
- JTAG/IJTAG/test path model, even if behavioral in no-tapeout Phase A.

Minimum status:

```yaml
ras_status:
  first_fault_code:
  first_fault_source:
  last_fault_code:
  sticky_fatal:
  correctable_count:
  uncorrectable_count:
  fabric_timeout_count:
  firewall_fault_count:
  dram_poison_count:
  hipi_retry_or_crc_count:
  watchdog_count:
```

## Containment Rules

- Decode miss must not hang AXI or raw GPGPU adapter.
- Reset during outstanding transactions must resolve each outstanding request through drain, cancel or poison.
- GPGPU command completion must distinguish success, fault, timeout and killed/reset.
- Fatal memory poison must not be silently returned as normal data.
- Debug dump and fault log reads must have higher priority than bulk memory where feasible.
- First-fault log should latch earliest fatal event until explicitly cleared by privileged software.

## Verification Hooks

Directed tests:

1. AXI decode miss from GPGPU adapter.
2. HIPI host write to closed firewall window.
3. DRAM VIP error injection producing poison/fault.
4. Adapter timeout with outstanding request.
5. Watchdog after command no-completion.
6. Clear sticky fault only after privileged write.

Assertions:

- no valid response without an outstanding request;
- no outstanding request remains after reset completion;
- fatal fault eventually sets visible sticky status;
- management read eventually progresses under bulk traffic saturation.

## Deferred Features

Full ECC datapath, page retirement, lane degrade algorithm, field RMA telemetry, cross-trigger trace buffer and product-grade alert escalation are deferred. Keep CSR fields and test hooks minimal but named so future upgrades do not change software-visible semantics unnecessarily.

