---
title: Security Threat Model and Attack Surface for GPGPU Chiplet
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets security architecture
source_links:
  - "https://csrc.nist.gov/publications/detail/sp/800-160/vol-1-rev-1/final"
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/alert_handler/"
  - "https://opentitan.org/book/hw/ip/lc_ctrl/index.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/chiplet, area/digital-ic-design, concept/security, concept/threat-model]
confidence: high
---

# Security Threat Model and Attack Surface for GPGPU Chiplet

## Decision

Security architecture is in scope at the boundary level: lifecycle, debug access, DMA/firewall, firmware status, RAS alerts and register permissions. Full crypto engines and product root-of-trust are deferred.

## Assets

- model weights and prompt/result buffers;
- command descriptors and completions;
- debug/test controls;
- lifecycle state;
- firmware status;
- memory aperture configuration;
- fault and telemetry logs.

## Attack Surfaces

| Surface | Threat | Phase A mitigation |
|---|---|---|
| HIPI host access | unauthorized write/read/control | firewall default deny, privileged CSR, requester attribution. |
| Debug/DFT | lab backdoor in locked mode | lifecycle-gated debug/test registers. |
| DMA aperture | out-of-range or wrong-region access | static aperture, decode faults, first-fault log. |
| Command queue | malformed descriptor | version, busy check, field validation, fault completion. |
| Firmware status | bypass boot/security checks | explicit accepted/rejected/stub states. |
| Telemetry | sensitive data leakage | privilege-gated trace/debug buffers. |

## Trust Boundaries

```text
external host/runtime
  -> HIPI endpoint trust boundary
  -> firewall / local controller boundary
  -> GPGPU wrapper boundary
  -> DRAM region boundary
```

## Required Security Requirements

- Security state must be hardware-visible, not only software convention.
- Debug unlock must be lifecycle-gated.
- Firewall defaults to deny after reset.
- Reserved accesses fault deterministically.
- Fatal security alert blocks new command submission.
- Security errors are visible through management path.

## Verification

1. Locked debug read/write denied.
2. Unauthorized host write to system CSR denied.
3. GPGPU access outside aperture faults.
4. Malformed descriptor fails without launching compute.
5. Security alert blocks new doorbell.

## Deferred

Full cryptographic secure boot, key ladder, certificate validation, encrypted memory, side-channel defenses and production RMA policy are deferred. Keep hooks explicit so future upgrades do not require ABI-breaking changes.

