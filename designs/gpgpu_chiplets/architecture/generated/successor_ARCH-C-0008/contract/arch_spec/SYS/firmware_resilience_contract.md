---
title: "Firmware Resilience Contract (protect→detect→recover; baseline policy stub)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "boot_lifecycle_security.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §Threat model 与 firmware resilience closure"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-019, SYS-039"
owning_sys_ids: [SYS-019, SYS-039]
owner_role: security_owner
verification_method:
  - "manifest/version/hash/auth-result fault injection"
  - "recovery sequence directed test"
  - "claim-to-implementation audit"
implementation_status: authoritative
evidence_status: architecture-target
---

# Firmware Resilience Contract

## 1. Policy model

Baseline = policy stub + auth-result injection. Real signature verification / protected key storage / redundant recovery image / attestation / encrypted session = product-level deferred contract.

## 2. PROTECT

- Immutable/default policy.
- Versioned manifest (manifest_version, rollback_floor, hash, auth-result).
- Write authorization via lifecycle + auth-result.
- Rollback floor enforced.

## 3. DETECT

- Manifest parse / hash / auth-result behavioral model.
- Illegal version → reject.
- Hash mismatch → reject.
- Watchdog timeout.
- First-fault log retention.

## 4. RECOVER

```text
1. keep data plane closed
2. select known-good policy/model OR external reload
3. re-measure (re-run compatibility gate)
4. explicit host acknowledgement required before data-plane re-enable
```

Recovery failure escalates to FATAL → higher-layer (full data-plane reset); reset_cause preserved.

## 5. Claim boundary

Baseline allows testbench injection of `auth_ok/auth_fail`, version mismatch, hash mismatch, recovery result. MUST NOT describe stub as real secure boot / signature verification / cryptographic assurance. Product claim requires real credential/crypto/RoT evidence (product_security_gate).

## 6. Open item

OI-SEC-001 (TBD-nonblocking): real RoT/key/crypto/credential implementation + evidence; close-by = product_security_gate.
