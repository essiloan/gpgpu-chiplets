---
title: Chiplet Boot Lifecycle Security Contract
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets boot-security
source_links:
  - "https://opentitan.org/book/hw/ip/lc_ctrl/index.html"
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/alert_handler/"
  - "https://opentitan.org/book/doc/contributing/hw/comportability/"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/security"
  - "concept/lifecycle"
  - "status/design-relevant"
confidence: high
---

# Chiplet Boot Lifecycle Security Contract

## Decision

The logic die shall include a small local system controller and trusted debug/security policy block. Phase A does not need a full product root of trust, but it must define lifecycle-visible reset, debug, firewall and fault behavior so that later RTL and verification do not create ungoverned backdoors.

## Evidence

OpenTitan lifecycle controller documentation is a high-quality open hardware reference showing lifecycle state as hardware-controlled policy that affects debug, test, key/security and reset behavior. OpenTitan alert handler and comportability docs provide reusable patterns for alert aggregation and security event escalation. This project adapts the pattern at a smaller scale.

## Boot State Machine

```text
RAW_POR
  -> local_power_good
  -> local_clock_good
  -> local_reset_released
  -> local_controller_ready
  -> lifecycle_decode
  -> debug_security_policy_ready
  -> HIPI_sideband_ready
  -> HIPI_profile_config_match
  -> DRAM_phase_a_init
  -> firewall_default_deny_confirmed
  -> external_host_ready
  -> queues_enabled
  -> GPGPU_release
  -> operational
  -> recovery_or_fatal
```

## Minimal Lifecycle States

| State | Debug | DFT | DMA/firewall | Use |
|---|---|---|---|---|
| `TEST` | enabled by strap/config | enabled | restricted | manufacturing/lab test model. |
| `DEV` | authenticated or explicit unlock CSR in simulation | limited | default-deny until configured | development. |
| `LOCKED` | locked by default | safe monitors only | default-deny | production-like regression. |

Full RAW/RMA/SCRAP states are deferred, but the register map should leave encoding space.

## Security Rules

- Firewall apertures are closed after reset.
- Debug unlock is lifecycle-gated and must be visible in status.
- Error injection controls are unavailable in `LOCKED` unless explicitly compiled for verification.
- HIPI management/security messages must not depend on saturated data VC progress.
- Firmware/image authentication may be a stub in Phase A, but registers must distinguish `unchecked`, `accepted`, `rejected` and `rollback_blocked`.
- Any fatal security alert must set sticky fault status readable through management/debug path.

## Required Registers

| Register | Purpose |
|---|---|
| `LC_STATE` | Current lifecycle state and transition busy/error. |
| `DEBUG_POLICY` | Debug lock, unlock attempt counter, token-valid model bit. |
| `BOOT_STATUS` | Boot FSM state and last failed state. |
| `RESET_CAUSE` | POR, software reset, watchdog, fatal alert, link reset. |
| `FW_AUTH_STATUS` | Stub or real firmware/image authentication result. |
| `ALERT_CAUSE` | Security, protocol, memory, thermal and watchdog classes. |

## Verification

Minimum tests:

1. Reset reaches `firewall_default_deny_confirmed` before GPGPU release.
2. Locked debug access fails and increments a counter.
3. DEV unlock allows selected debug CSR only.
4. Fatal alert blocks new command submission.
5. Data-plane saturation does not block management status read.

## Non-Goals

Do not implement full public-key secure boot, certificate chain, anti-rollback storage, product RMA erase flow or OpenTitan-compatible lifecycle controller in Phase A. Preserve the contract surface so those can be added intentionally later.

