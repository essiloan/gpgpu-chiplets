---
title: "Minimal Host Command ABI (shadow descriptor + atomic doorbell + completion/first-fault)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "host_runtime_abi.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §Register and address single source, §Baseline minimal host command ABI"
  - "designs/gpgpu_chiplets/idea/08-optimization-and-change-control.md §推荐立即落地的最小优化包"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-018, SYS-027, SYS-048"
owning_sys_ids: [SYS-018, SYS-027, SYS-048]
owner_role: host_abi_owner
verification_method:
  - "SystemRDL/ABI consistency check"
  - "ownership assertions"
  - "stale completion / duplicate doorbell / concurrent access negative tests"
implementation_status: authoritative
evidence_status: architecture-target
---

# Minimal Host Command ABI

This artifact and `REG/system_registers.rdl` together freeze the descriptor bit layout. Hand-maintaining a second register map in RTL/C-header/UVM-RAL/Markdown is forbidden.

## 1. ABI record (frozen semantics; bit offset from RDL)

```yaml
launch_descriptor:
  storage: host_writes_shadow_registers
  descriptor_version: required
  launch_sequence: monotonic_u32
  start_pc_and_workgroup_fields: exact_mapping_to_frozen_GPU_host_req
  model_kv_activation_result_dpa: within_static_apertures
  byte_sizes_and_resource_limits: range_checked
  context_tag: 0
  flags: baseline_allowlist_only

doorbell:
  accept_when: descriptor_complete_and_system_operational_and_no_active_launch
  reject_when: busy_or_profile_mismatch_or_firewall_closed
  commit: atomically_snapshot_shadow_to_active_descriptor
  post_accept_descriptor_write: reject_or_defer_without_mutating_active_descriptor

completion_record:
  fields: [valid, launch_sequence, completion_code, result_bytes, instruction_count, cycle_count]
  visibility: atomic_snapshot_after_explicit_completion_fence

first_fault_record:
  fields: [valid, launch_sequence, fault_code, requester_id, address, syndrome, reset_cause]
  policy: first_fault_sticky_until_authorized_clear
```

## 2. Buffer ownership transitions (SYS-048)

`HOST_OWNED → DEVICE_OWNED → RESULT_READY → HOST_OWNED`. See `memory_ownership_and_firewall_contract.md`.

## 3. Doorbell atomicity (SYS-048, SYS-053)

- Doorbell acceptance = only commit point.
- Atomic snapshot.
- Torn descriptor / duplicate doorbell / busy active-field mutation / stale completion = fail closed.
- Replay duplicate returns cached completion or duplicate error; never second side effect.

## 4. Minimal command set

`SUBMIT_ONE_KERNEL`, `POLL_COMPLETION`, `READ_FAULT`, `RESET_OR_DRAIN`, `ICACHE_INVALIDATE`.

## 5. Single source rule (idea/02)

Register description from `REG/system_registers.rdl` generates:
- RTL decode (`rtl/generated/csr/`)
- Software headers
- UVM RAL views (`verif/ral/`)
- Documentation (`reports/registers.md`)
- Address map (`ID/address_map.yaml`)

No hand-maintained duplicate register map.

## 6. Deferred (SYS-018)

Queue rings, multi-context, preemption, MSI/MSI-X, complex hardware scheduler, autonomous DMA, full IOMMU/PASID/SVM/page-fault replay.
