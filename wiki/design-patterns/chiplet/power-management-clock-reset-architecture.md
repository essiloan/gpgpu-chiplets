---
title: Power Management Clock Reset Architecture
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets power clock reset
source_links:
  - "https://opentitan.org/book/hw/ip/pwrmgr/"
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/clkmgr/"
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/rstmgr/"
  - "local:/home/s8/Babel/wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "cdc"
  - "synthesis"
topic_tags: [area/chiplet, area/rtl, concept/power-management, concept/reset]
confidence: high
---

# Power Management Clock Reset Architecture

## Decision

Phase A keeps power management simple and observable. OpenTitan power/clock/reset managers are high-quality patterns, but this project needs a small local controller, not a full SoC power manager.

## States

| State | Meaning |
|---|---|
| `RESET_HELD` | clocks may be present; GPGPU and adapters held reset. |
| `MGMT_READY` | management/debug CSR accessible. |
| `DRAM_READY` | DRAM Phase A wrapper initialized or limitation recorded. |
| `LINK_READY` | HIPI management/data profile ready. |
| `COMPUTE_READY` | GPGPU wrapper released. |
| `OPERATIONAL` | command submission allowed. |
| `DRAINING` | no new commands; outstanding transactions resolving. |
| `FAULTED` | fatal status visible; recovery/reset required. |

## Clock Policy

- Default Phase A uses `clk_sys` for main RTL.
- Optional sideband/debug clocks require explicit CDC entries.
- Clock gating starts at wrapper-level enable only.
- No DVFS or dynamic ratios in Phase A.

## Reset Policy

```text
assert reset
  -> block new doorbells
  -> drain/cancel/poison outstanding fabric transactions
  -> hold GPGPU wrapper reset
  -> reinitialize DRAM/HIPI wrapper models
  -> restore firewall default deny
  -> expose RESET_CAUSE and last fault
```

## Required Registers

- `PWR_STATE`
- `CLK_STATUS`
- `RESET_CAUSE`
- `RESET_REQUEST`
- `DRAIN_STATUS`
- `THROTTLE_STATUS`
- `WAKE_OR_RECOVERY_REASON`

## Verification

1. Normal reset release sequence.
2. Reset during outstanding read/write.
3. Drain request while GPGPU busy.
4. Clock disable not allowed while unsafe outstanding exists.
5. Faulted state blocks command submission and preserves debug status.

## Deferred Features

Fine-grained clock gating, DVFS, retention, isolation cell planning, UPF/CPF power intent and product low-power modes are deferred until baseline timing/power evidence exists.

