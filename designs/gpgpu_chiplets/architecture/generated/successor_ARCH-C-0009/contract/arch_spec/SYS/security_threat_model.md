---
title: "Security Threat Model (asset/threat/control; baseline policy stub only)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "boot_lifecycle_security.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §Threat model 与 firmware resilience closure"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-002, SYS-009, SYS-013, SYS-019, SYS-039"
owning_sys_ids: [SYS-002, SYS-009, SYS-013, SYS-019, SYS-039]
owner_role: security_owner
verification_method:
  - "threat-model review"
  - "auth/version/hash fault injection"
  - "claim-to-implementation audit"
  - "lifecycle/auth-result transition tests"
  - "negative access regression"
implementation_status: authoritative
evidence_status: architecture-target (product RoT/crypto deferred)
---

# Security Threat Model

Baseline = policy/auth-result model. NOT cryptographic secure boot. The `protect → detect → recover` structure applies; baseline controls are stubs unless explicitly implemented.

## 1. Asset × threat × control matrix

| Asset / invariant | Trust boundary | Threat | Baseline control | Product-level deferred |
|---|---|---|---|---|
| GPGPU launch integrity | external host/HIPI → command adapter | descriptor tamper, replay, field overflow | versioned descriptor, range check, launch_sequence, default-deny | authenticated session / anti-replay window |
| DRAM region integrity | HIPI/AXI/firewall → controller/blackbox | unauthorized write, decode alias, partial load, layer/bank alias | static aperture, address bijection, reserved-hole fault, load checksum/status | memory integrity/encryption policy |
| Control and lifecycle | management/debug CSR | privilege escalation, debug backdoor, illegal transition | lifecycle-gated writes, sticky audit, one-way lock model | hardware RoT, OTP/eFuse/token verification |
| Firmware/policy image | host load → local controller | rollback, unauthorized image, corruption | manifest/version/hash/auth-result model; fail closed | real signature verification, protected key storage, redundant recovery image |
| Frozen RTL provenance | build system → elaborated design | core drift, parameter override, unverified build | filelist digest, forbidden-path diff, build-ID CSR | signed release manifest / supply-chain attestation |
| Verification backdoor | testbench → DRAM/GPGPU model | backdoor escaping into synthesizable/product ABI | synthesis boundary scan, test-only compile guard, negative host-access test | lifecycle-bound manufacturing test path |

## 2. Protect → Detect → Recover

```text
PROTECT: immutable/default policy + versioned manifest + write authorization + rollback floor
DETECT:  manifest parse/hash/auth-result + illegal version + watchdog + first-fault log
RECOVER: keep data plane closed → select known-good policy/model or external reload → re-measure → explicit host ack
```

## 3. Authorization matrix (SYS-052)

| Lifecycle | DBG_ACCESS | DFT_CTRL | MBIST/STACK/HIPI test | safe-status (IDCODE/BYPASS) |
|---|---|---|---|---|
| TEST | allowed | allowed | allowed | always |
| DEV | explicit auth-result required | limited | limited | always |
| LOCKED | safe-status allowlist only | disabled | disabled | always |

## 4. Claim boundary (SYS-039)

Baseline controls are stubs unless explicitly implemented. Testbench may inject `auth_ok/auth_fail`, version mismatch, hash mismatch, recovery result. NOT real RoT / credential / crypto / attestation / encrypted HIPI session / A/B NVM. Product claim requires real credential/crypto evidence.

## 5. Required counters/logs

- Debug unlock attempts + lifecycle transitions + manifest/version/hash/auth-result status.
- Security alert → first-fault + scoped reset.
- Capability-claim scan: no capability bit advertised without implementation object + reproducible evidence.
