---
title: "M03 local_system_controller — MAS"
module_id: M03
module_name: local_system_controller
clock_domain: clk_sys
status: complete
revision: "mas-v5-g3-round-c3k-2026-07-13-recovery-drain-9bit-ge-nowrap-g1"
parent_authority: "../../arch_spec/workflow.md §2, ../../arch_spec/SYS/system_activity_interface_matrix.yaml"
---

# M03 local_system_controller — MAS

Owns the boot FSM + reset-cause capture + telemetry. Coordinates the system_activity state model (RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY) and drives the data-plane-firewall-enable handoff to M01.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i | in | 1 | clk_sys | rst_sys_n | M02 | |
| rst_ni | in | 1 | async | por_n | M02 | |
| m02_locked_i | in | 1 | clk_sys | rst_sys_n | M02 | PLL lock |
| m02_reset_status_i[3:0] | in | 4 | clk_sys | rst_sys_n | M02 | per-domain reset status |
| m02_busy_i[3:0] | in | 4 | clk_sys | rst_sys_n | M02 | per-domain drain busy |
| m02_alive_i[3:0] | in | 4 | clk_sys | rst_sys_n | M02 | per-domain clock-alive |
| m04_lifecycle_i[1:0] | in | 2 | clk_sys | rst_sys_n | M04 | TEST/DEV/LOCKED |
| m04_auth_result_i | in | 1 | clk_sys | rst_sys_n | M04 | auth ok |
| m11_link_state_i[2:0] | in | 3 | clk_sys | rst_sys_n | M13→M11 sticky snapshot | HIPI link state |
| m14_dram_init_done_i | in | 1 | clk_sys | rst_sys_n | M05 snapshot | DRAM init |
| m05_first_fault_i | in | 1 | clk_sys | rst_sys_n | M05 | first-fault sticky |
| m02_current_epoch_i[15:0] | in | 16 | clk_sys | rst_sys_n | M02 | broadcast current_epoch (C-09 consume side); latched on state transitions for first-fault tagging |
| m06_security_violation_i | in | 1 | clk_sys | rst_sys_n | M04/M06 | security/firewall violation (one-cycle pulse, level-held sticky at M05); C-03 trigger |
| csr_system_activity_state_o[2:0] | out | 3 | clk_sys | rst_sys_n | to M05 CSR | RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY/LOCKED_FAIL_STOP (6 values, 3-bit encoding — see FSM.md) |
| sys_boot_done_o | out | 1 | clk_sys | rst_sys_n | to M01 | enables data_plane_enable |
| reset_cause_o[1:0] | out | 2 | clk_sys | rst_sys_n | to M05 | POR/sw/fault |
| sw_reset_req_o[3:0] | out | 4 | clk_sys | rst_sys_n | to M02 | per-domain sw reset |
| fail_stop_locked_o | out | 1 | clk_sys | rst_sys_n | to M01/M04/M05 | C-03: asserts on entry to LOCKED_FAIL_STOP; gates data_plane_enable=0 and forces M04 lifecycle=LOCKED; clears ONLY on cold POR |
| recovery_drain_watchdog_o[3:0] | out | 4 | clk_sys | rst_sys_n | to M05 | per-domain drain countdown status during RECOVERY (status/telemetry) |
| telemetry_counters_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 | cycle/event counters |

## 2. Protocol / reset-epoch behavior
- Activity-state transitions per arch_spec/workflow.md §2 boot FSM.
- Reset cause captured on entry to RESET (POR / sw / fault, first-fault retained).
- Telemetry counters free-run unless halted by DEGRADED/RECOVERY.
- **C-03 LOCKED_FAIL_STOP (G3 Round A 2026-07-12)**: reachable from OPERATIONAL / DEGRADED / RECOVERY on (security-violation OR drain-timeout). Once entered, `fail_stop_locked_o=1` forces data_plane_enable=0 and pins M04 lifecycle to LOCKED. The ONLY exit is a cold POR (por_n_i low → RESET with reset_cause=POR); there is no warm-reset, fault-recovery, or CSR software path out of LOCKED_FAIL_STOP. `m02_current_epoch_i` is latched at LOCKED_FAIL_STOP entry and tagged into the first-fault record so a post-mortem dump knows the epoch at which the chip froze.
- **C-04 RECOVERY drain watchdog (G3 Round A 2026-07-12; hardened G1 Round C3K 2026-07-13)**: RECOVERY is bounded by `RecoveryDrainTimeoutCycles = 256` (4× the per-domain M02 `DrainTimeoutCycles` to allow interleaved 4-domain sequencer action). The drain counter is `recovery_drain_count_q[8:0]` — **9-bit, declared width** — starts at 0 on entry to RECOVERY, increments by 1 ONLY while `state==RECOVERY && (|m02_busy_i)`, and **saturates/holds at the threshold (no wrap — never rolls 511→0)**. If `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` (`>= 9'd256`, a `>=` compare, NOT `==`) while any `m02_busy_i[d]==1`, the FSM transitions RECOVERY → LOCKED_FAIL_STOP (NOT an infinite hang). A natural `[7:0]` 8-bit counter (max 255) can NEVER equal the power-of-two threshold 256, so the prior `==256` equality on an 8-bit counter was a dead escape (RECOVERY could hang forever) — this is the same `count[N:0] >= THRESHOLD` hardening applied to M07 (`watchdog_count_q[8:0]`), M13/M16 (`[5:0] >= 6'd32`), and M02. Clean-drain success (`!(|m02_busy_i)`) is evaluated BEFORE the timeout compare each cycle, so a legitimately just-completed drain wins over a same-cycle timeout. `reset_cause_o` on the timeout arc is set to FAULT; the per-domain bit still stuck busy is logged in `recovery_drain_watchdog_o`.

## 3. Key parameters / dependencies
- `RecoveryDrainTimeoutCycles = 256` (C-04; 4× per-domain DrainTimeoutCycles, G3 Round A 2026-07-12). Counter reg `recovery_drain_count_q[8:0]` (9-bit), compare `>= 9'd256`, saturating no-wrap (G1 Round C3K 2026-07-13).
- Dependencies: M02 (clock/reset + current_epoch), M04 (lifecycle + security_violation), M11 (link via M13 snapshot), M14 (init via M05), M05 (first-fault, CSRs), M06 (firewall/security violation upstream).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M03-F01 | SYS-037 | system_activity state model RESET..RECOVERY + LOCKED_FAIL_STOP owned here |
| REQ-M03-F02 | SYS-073 | boot sequence driven by M02 reset_status + alive |
| REQ-M03-F03 | SYS-015 | reset-cause capture + outstanding drain handoff |
| REQ-M03-F04 | SYS-044 | telemetry counters feed M05 health CSR |
| REQ-M03-F05 | SYS-014 | C-03: LOCKED_FAIL_STOP only-exit-cold-POR + C-04 RECOVERY drain watchdog bounded (G3 Round A) |
