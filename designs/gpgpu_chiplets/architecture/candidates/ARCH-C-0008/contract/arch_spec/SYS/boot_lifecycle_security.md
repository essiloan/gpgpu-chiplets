---
title: "Boot / Lifecycle / Security (TEST/DEV/LOCKED; policy model; NOT product RoT)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §Boot ownership, §Boot state machine, §Lifecycle states, §Security rules"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-001, SYS-002, SYS-013, SYS-019, SYS-036, SYS-037, SYS-039"
owning_sys_ids: [SYS-001, SYS-002, SYS-013, SYS-019, SYS-036, SYS-037, SYS-039]
owner_role: security_owner
verification_method:
  - "lifecycle/auth-result transition tests"
  - "negative access regression"
  - "capability-claim scan"
  - "manifest/version/hash/auth-result fault injection"
  - "claim-to-implementation audit"
implementation_status: authoritative
evidence_status: architecture-target (product RoT/crypto deferred)
---

# Boot / Lifecycle / Security

## 1. Boot ownership (SYS-001)

- Logic die contains `local_system_controller` (M03) + `security_policy_agent` (M04, modeled policy/auth-result, NOT a RoT).
- M03 owns reset sequencing, HIPI sideband bring-up, DRAM controller init, Ventus release, CSR/debug visibility.
- External host loads model weights via HIPI, submits Ventus host_req, reads results.
- Before GPGPU release: HIPI sideband/JTAG MUST read BOOT_STATUS, RESET_CAUSE, LINK_STATE, DRAM_INIT_STATUS.

## 2. Boot state machine

```text
RAW_POR
  → local_power_good
  → local_clock_good
  → local_reset_released
  → local_policy_model_start
  → lifecycle_decode
  → local_controller_ready
  → debug_security_policy_ready
  → sideband_training
  → HIPI_profile_config_match
  → D2D_data_training
  → DRAM_controller_init
  → DRAM_quick_check_or_scrub
  → firewall_default_deny
  → external_host_ready
  → launch_doorbell_or_host_req_enabled
  → Ventus_release
  → operational
  → recovery / locked_fail_stop
```

## 3. Lifecycle states (SYS-002, SYS-037)

| State | Debug | DFT | Policy/model | Data plane |
|---|---|---|---|---|
| TEST | enabled | enabled | test policy model | restricted static test windows |
| DEV | gated by modeled auth-result | limited | development policy model | default-deny then fixed apertures |
| LOCKED | locked default; safe status only | disabled except safe monitors | locked policy model | default-deny then explicitly allowed |

`RAW/PROD/RMA/SCRAP` are NOT implemented, NOT encoded, NOT in capability CSR (productization deferred). Baseline uses strap/fuse input model + sticky lifecycle + auth-result injection + alert escalation + reset/controller linkage. NOT hardware-backed OTP/eFuse/credential/RoT.

## 4. Security rules (SYS-013, SYS-019)

- All GPGPU/DRAM apertures reset-default-deny.
- D2D management messages MUST NOT be blocked by TC_WR/TC_RD bulk.
- Debug unlock = lifecycle × auth-result × audit log × rate limit.
- Policy/model load MUST carry manifest version + rollback floor + hash + auth-result status. Baseline allows testbench injection; NOT signature verification.
- Security alert → close data plane + first-fault + interrupt/scoped reset. Secret wipe only with real secret storage (deferred).
- Perf counters and trace buffer are access-controlled.

## 5. Identity/profile compatibility gate (SYS-036)

Before data-plane enable, host reads + validates via management path: VENDOR_ID, DEVICE_ID, INSTANCE_ID, REVISION_ID, ARCH_VERSION, HIPI_PROFILE_ID, PACKAGE_PROFILE, ABI_MAJOR/MINOR, REGMAP_VERSION, DESCRIPTOR_VERSION, CAPABILITY, BUILD_ID. Mismatch → fail closed (data plane disabled, mismatch cause exposed).

## 6. Claim boundary (SYS-039)

- Baseline = policy stub + auth-result behavioral model.
- NOT real RoT, credential store, crypto engine, attestation, signature verification, encrypted session.
- Product-level deferred contract: real OTP/eFuse, RoT/key/crypto, A/B NVM, RMA credential, field update.

## 7. Threat model + firmware resilience

See `security_threat_model.md` + `firmware_resilience_contract.md`. `protect → detect → recover` structure.
