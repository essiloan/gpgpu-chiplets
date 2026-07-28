---
title: "System Operational Scenarios (cold boot → provisioning → launch → decode → completion → recovery)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §End-to-end operational scenarios"
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §Boot state machine"
owning_sys_ids: [SYS-001, SYS-002, SYS-036, SYS-037, SYS-038, SYS-048, SYS-053]
owner_role: system_architect
verification_method:
  - "directed E2E regression: one test per scenario with explicit pre/postconditions"
  - "assertion: ownership transitions HOST_OWNED→DEVICE_OWNED→RESULT_READY→HOST_OWNED enforced"
  - "assertion: duplicate transport sequence or doorbell never produces second DRAM/CSR/launch side effect (exactly-once scoreboard)"
  - "recovery timeout escalation test: recovery_timeout → FATAL → higher-layer reset"
implementation_status: authoritative
evidence_status: architecture-target (tests not yet executed)
---

# System Operational Scenarios

Baseline defines six end-to-end scenarios. Each lists path, precondition, observable events, timeout, rollback, postcondition, and the directed-test ID space. Baseline allows exactly one active launch at a time.

## 1. Cold boot and compatibility check

| Field | Value |
|---|---|
| Path | `POR (por_n async low→high) → local_system_controller → clock_reset_manager release sequence → HIPI sideband alive → identity/profile/ABI read → DRAM repair/BIST/init → GPGPU wrapper release` |
| Precondition | por_n observed high and stable; ref_clk 25 MHz valid |
| Observable events | BOOT_STATUS transitions; RESET_CAUSE latched; CLK_ALIVE per domain; LINK_STATE RESET→SIDEBAND_ALIVE→PROFILE_CHECK→TRAINING→READY; DRAM_INIT_STATUS; system activity RESET→EARLY_MGMT→INITIALIZING→OPERATIONAL |
| Timeout | per-domain clock-alive timeout (OI-CLK-001..006); DRAM init/repair timeout (OI-MEM-001..006); link training timeout (OI-HIPI-001..003) |
| Rollback | any mismatch or init timeout → data plane stays disabled; first-fault latched; system activity → DEGRADED or RECOVERY |
| Postcondition | system activity = OPERATIONAL; host reads identity/profile/stack topology consistent with build manifest |
| Test IDs | E2E-COLD-BOOT-001..005 |

## 2. Model provisioning

| Field | Value |
|---|---|
| Path | `host pinned/non-cacheable buffer → HIPI bulk write → hipi_mem_cdc_bridge → axi_mem_fabric_2m1s → dram_stack_controller → 3D DRAM stack region (weight / KV / workspace)` |
| Precondition | system activity = OPERATIONAL; target region in HOST_OWNED; aperture firewall open for the host; HIPI link READY; doorbell not yet accepted for the target launch sequence |
| Observable events | HIPI bulk transaction sequence numbers progress; AXI AW/W owner lock per transaction; DRAM write commits; explicit fence write observed |
| Timeout | HIPI bulk timeout (OI-PERF-001..006); DRAM write service (model: 20 cycles/commit) |
| Rollback | decode/firewall/link error → fault path; partial-success must NOT silently enable launch |
| Postcondition | specified region byte count + checksum/status match expected; region transitions HOST_OWNED→DEVICE_OWNED only after fence |
| Test IDs | E2E-PROVISION-001..004 |

## 3. Kernel launch

| Field | Value |
|---|---|
| Path | `host writes shadow descriptor (AXI-Lite) → doorbell atomic commit → active snapshot validation/packing → GPU.io_host_req` |
| Precondition | shadow descriptor complete; previous launch completed or explicitly cleared; system activity = OPERATIONAL; target buffer ownership = DEVICE_OWNED |
| Observable events | launch_sequence assigned (monotonic); doorbell accept latched; GPU.io_host_req_valid pulse; active descriptor frozen for launch lifetime |
| Timeout | command-accept timeout (OI-PERF-001..006) |
| Rollback | illegal field / busy / duplicate sequence / timeout → deterministic error code; no torn/half commit; descriptor unchanged |
| Postcondition | exactly one active launch; active descriptor immutable until completion or recovery clear |
| Test IDs | E2E-LAUNCH-001..006 (incl. duplicate-doorbell negative, busy-write negative, stale-sequence negative) |

## 4. Decode execution

| Field | Value |
|---|---|
| Path | `GPU memory adapter (io_out_a_0/io_out_d_0) → gpgpu_mem_cdc_bridge → axi_mem_fabric_2m1s → dram_stack_controller → wide-TSV → 3D stack` |
| Precondition | launch accepted; ownership DEVICE_OWNED; data plane firewall open |
| Observable events | io_inst_cnt_0/1 increment; io_cycle_cnt advances; source/ID scoreboard allocates per request; DRAM row hit/miss; ECC events; no watchdog timeout |
| Timeout | watchdog timeout per launch (OI-PERF-001..006); DRAM read service (model: 24 hit / 48 miss cycles) |
| Rollback | timeout / poison / protocol error → drain/cancel/poison outstanding; first-fault recorded |
| Postcondition | all responses attributed to correct requester/launch_sequence; no orphan/stale responses |
| Test IDs | E2E-DECODE-001..005 |

## 5. Completion and result visibility

| Field | Value |
|---|---|
| Path | `GPU.io_host_rsp → wrapper completion → status/completion record (clk_sys) → explicit fence → host readback via HIPI bulk` |
| Precondition | launch completed or faulted; outstanding GPGPU/AXI traffic drained |
| Observable events | completion_record.valid; launch_sequence matches; instruction_count/cycle_count captured; result_bytes; ownership DEVICE_OWNED→RESULT_READY after drain/fence |
| Timeout | drain timeout per SYS-015 |
| Rollback | stale/mismatched completion rejected; fault code traced to launch_sequence |
| Postcondition | host observes matching completion; ownership RESULT_READY→HOST_OWNED after readback fence |
| Test IDs | E2E-COMPLETION-001..004 (incl. stale-completion negative) |

## 6. Recovery and relaunch

| Field | Value |
|---|---|
| Path | `fault detected → stop new work → drain/cancel/poison outstanding → scoped reset (rst_hipi_n / rst_gpgpu_n / rst_mem_n per scope) → clear only authorized sticky state → re-check profile/identity → relaunch` |
| Precondition | fatal fault or explicit recovery command |
| Observable events | first-fault retention; reset_epoch increment; outstanding traffic drained/canceled/poisoned; no old completion leaks into new epoch |
| Timeout | recovery timeout; escalation to FATAL on second timeout |
| Rollback | recovery failure escalates to higher-layer (full data-plane reset); reset_cause preserved |
| Postcondition | no orphan responses; no stale completions; reset_cause preserved; data-plane re-enabled only after re-check |
| Test IDs | E2E-RECOVERY-001..006 (incl. stale-response-after-reset negative, duplicate-side-effect-after-replay negative) |

## 7. Cross-scenario invariants (SYS-048, SYS-053)

- Doorbell acceptance is the only commit point (SYS-048). Shadow descriptor, doorbell, active descriptor, `GPU.io_host_req`, and completion record all correlated by the same `launch_sequence`.
- Buffer ownership transitions: `HOST_OWNED → DEVICE_OWNED → RESULT_READY → HOST_OWNED`. HIPI bulk R/W to a DEVICE_OWNED buffer is rejected (fail closed). Transition to RESULT_READY requires matching completion/fault + drained/canceled/poisoned outstanding traffic + matching launch_sequence. Transition back to HOST_OWNED requires explicit readback fence (SYS-048).
- Exactly-once side effects: duplicate transport sequence or doorbell must never produce a second DRAM write, CSR write, or GPGPU launch (SYS-053). Replay/duplicate returns cached completion or explicit duplicate error.
- One active launch at a time; no parallel queues, multi-context, or preemption (SYS-018, SYS-033).

## 8. Evidence status

implementation_status: authoritative (scenarios frozen). evidence_status: architecture-target (directed tests enumerated, not yet executed). Closure in `requirement_traceability.yaml` rows SYS-001/038/048/053.
