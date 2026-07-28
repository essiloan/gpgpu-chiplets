---
title: "Host Runtime ABI (single launch, polling-first, optional single IRQ)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "memory_ownership_and_firewall_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §Baseline minimal host command ABI, §External host model"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-018, SYS-019, SYS-033, SYS-048, SYS-053"
owning_sys_ids: [SYS-018, SYS-019, SYS-033, SYS-048, SYS-053]
owner_role: host_abi_owner
verification_method:
  - "host smoke tests (SUBMIT/POLL/READ_FAULT/RESET/ICACHE_INVALIDATE)"
  - "ABI compatibility tests"
  - "duplicate-doorbell negative"
  - "torn-descriptor negative"
  - "stale-completion negative"
  - "concurrent-access negative (HOST+DEVICE on same buffer)"
implementation_status: authoritative
evidence_status: architecture-target
---

# Host Runtime ABI

## 1. Scope

External host CPU/runtime/driver/reference model communicates only via HIPI. Chiplet contains no host CPU. Host executes tokenizer/chat-template, offline checkpoint conversion/quantization, HIPI bulk provisioning, integrity/fence, launch descriptor, HIPI token/result readout, detokenization.

## 2. ABI contract (SYS-018, SYS-033)

- One versioned launch descriptor (shadow register window).
- One atomic doorbell commit.
- One completion record + one first-fault record.
- Polling-first operation.
- Optional single level/pulse IRQ (frozen in this revision as a single output pin `irq` — see top_level_interface_inventory.yaml).
- One active launch at a time.
- NO queue rings, multi-queue scheduling, multi-context, preemption, MSI/MSI-X.

## 3. Descriptor fields (SYS-027)

```yaml
launch_descriptor:
  storage: host_writes_shadow_registers
  descriptor_version: required
  launch_sequence: monotonic_u32
  start_pc: required
  workgroup_id: required
  wavefront_count_size: required
  kernel_size_3d: required
  model_kv_activation_result_dpa: within_static_apertures
  byte_sizes_and_resource_limits: range_checked
  kernel_asid: 0  # fixed static; no translation
  flags: baseline_allowlist_only
```

## 4. Doorbell semantics (SYS-048)

```yaml
doorbell:
  accept_when: [descriptor_complete, system_operational, no_active_launch]
  reject_when: [busy, profile_mismatch, firewall_closed, illegal_field, duplicate_sequence]
  commit: atomically_snapshot_shadow_to_active_descriptor
  post_accept_descriptor_write: reject_or_defer_without_mutating_active_descriptor
```

## 5. Completion / first-fault (SYS-019, SYS-048)

```yaml
completion_record:
  fields: [valid, launch_sequence, completion_code, result_bytes, instruction_count, cycle_count]
  visibility: atomic_snapshot_after_explicit_completion_fence
  # result_bytes is host-managed pre-set metadata (the buffer size the host
  # allocated), NOT a device-produced completion field. The device NEVER writes
  # RESULT_BYTES — the host reads back its own pre-set value. Runtime authors
  # MUST NOT wait for a device update to result_bytes; it is valid immediately
  # after the host sets it (RDL: sw=rw; hw=r, no HW write path — see
  # REG/system_registers.rdl RESULT_BYTES_t).

first_fault_record:
  fields: [valid, launch_sequence, fault_code, requester_id, address, syndrome, reset_cause]
  policy: first_fault_sticky_until_authorized_clear
```

## 6. Minimal command set (SYS-033)

- `SUBMIT_ONE_KERNEL`
- `POLL_COMPLETION`
- `READ_FAULT`
- `RESET_OR_DRAIN`
- `ICACHE_INVALIDATE`

## 7. Host paths (idea/02)

| Path | Route |
|---|---|
| Host command | external host → HIPI endpoint control adapter → AXI4-Lite control fabric → GPGPU command/CSR adapter → GPU.io_host_req/rsp |
| Weight/model load | external host → HIPI bulk adapter → AXI4 data fabric → DRAM controller → 3D DRAM stack |
| Result readback | 3D DRAM → AXI4 data fabric → HIPI bulk adapter → external host (CSR/status via independent control fabric) |
| Debug | JTAG and HIPI debug/CSR path; JTAG for test/debug; HIPI for software-visible status and trace dump |

## 8. Deferred (SYS-018, SYS-033)

- Queue rings and multi-queue scheduling
- Multi-context or preemption
- MSI/MSI-X
- Full IOMMU / PASID / SVM / page-fault replay
- Complex hardware scheduler
- Autonomous DMA engine (HIPI endpoint issues explicit AXI R/W to fixed apertures)

## 9. Optional IRQ

- Single output pin `irq` (level-sensitive, active-high, from clk_sys domain).
- Maskable via CSR.
- Polling remains the baseline authority; IRQ is a pulse convenience only.
- No MSI/MSI-X; no complex interrupt controller.
