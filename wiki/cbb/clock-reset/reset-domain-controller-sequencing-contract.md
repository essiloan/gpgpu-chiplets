---
title: Reset Domain Controller Sequencing Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/clock-reset/reset-domain-controller-sequencing-contract.md"
  - "local:wiki/cbb/clock-reset/reset-synchronizer-release-contract.md"
  - "local:wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md"
  - "url:https://opentitan.org/book/hw/ip/pwrmgr/index.html"
  - "url:https://opentitan.org/book/hw/ip/rstmgr/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/reset"
  - "concept/power-management"
  - "concept/rdf"
confidence: high
name: reset-domain-controller
version: 0.1.0
---

# Reset Domain Controller Sequencing Contract

## Overview

`reset-domain-controller` is a wrapper-level CBB that collects reset causes, power/clock readiness, debug overrides, and local drain status, then drives domain reset requests into reset synchronizers. It is the missing layer between raw reset pins and per-domain reset synchronizer instances.

The controller must be small and deterministic. It should not become firmware, a scheduler, or a hidden power-management microarchitecture.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_ctrl_i | input | 1 | Control clock for sequencing state. |
| rst_ctrl_ni | input | 1 | Control reset. |
| por_ni | input | 1 | Power-on reset indication. |
| sw_reset_req_i | input | N | Software-visible reset requests by domain. |
| fault_reset_req_i | input | N | Fault/watchdog reset requests by domain. |
| domain_idle_i | input | N | Transaction drain or quiescence indication. |
| clock_ready_i | input | N | Clock valid/PLL-ready indication. |
| reset_req_no | output | N | Active-low reset requests to per-domain synchronizers. |
| reset_status_o | output | N | Sticky or live status for CSR/debug. |

## Behavioral Contract

- Power-on reset dominates software and debug control.
- A reset request must not be released until the target clock is ready and the configured minimum hold cycles have elapsed.
- If the domain has outstanding transactions, the controller must either wait for drain or record an architectural forced-reset fault.
- Reset cause must be sticky until software or debug clears it.
- The controller must not directly fan out asynchronous resets into destination domains; use the reset-synchronizer CBB at the domain boundary.

## Sequencing Model

| state | entry condition | exit condition |
|---|---|---|
| `ASSERTED` | POR, fault reset, software reset, or parent reset active | reset request held for minimum cycles and clock ready |
| `WAIT_IDLE` | reset requested while domain has outstanding work | domain idle, timeout, or forced reset policy |
| `RELEASE_WAIT` | clock ready and idle condition satisfied | synchronizer release window complete |
| `RUN` | reset released | new reset request or fault |
| `FAULT_HOLD` | forced reset timeout or illegal reset dependency | debug/software acknowledgement |

## Project Policy

For `gpgpu_chiplets` Phase A, reset sequencing should be simple:

- one top-level system reset;
- optional independent reset requests for HIPI endpoint, GPGPU wrapper, DRAM VIP wrapper, and CSR/debug shell;
- no dynamic voltage/frequency reset policy;
- no full firmware-driven reset tree;
- no reset operation that changes frozen GPGPU/DRAM core parameters.

## Verification Requirements

| check | method |
|---|---|
| POR dominates all other reset sources | directed reset-cause tests |
| release requires clock ready | assertion |
| reset cause sticky bits are correct | CSR tests |
| forced reset timeout is visible | fault injection |
| reset does not release during outstanding AXI/HIPI transaction unless forced | scoreboard assertion |
| no reset dependency cycle | architecture review and formal reachability if state grows |

Example policy assertion:

```systemverilog
assert property (@(posedge clk_ctrl_i) disable iff (!rst_ctrl_ni)
  !clock_ready_i[d] |-> !reset_req_no[d]);
```

## Common Pitfalls

- Combining reset sequencing, power management, firmware loading, and error recovery into one opaque FSM.
- Releasing a domain before its clock is valid.
- Resetting an AXI slave while a master can still issue transactions.
- Failing to log which source caused reset.
- Building reset dependency cycles across domains.

## Reuse Tag

Set `mas.modules[i].reuse = "reset-domain-controller"` for a controller-style instance.
