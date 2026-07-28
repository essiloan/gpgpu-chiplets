---
title: "M03 local_system_controller — tasks.md"
module_id: M03
status: complete
revision: "mas-v5-g3-round-c3k-2026-07-13-recovery-drain-9bit-ge-nowrap-g1"
---

# M03 local_system_controller — tasks.md

## 1. Ports (see MAS.md §1)
## 2. Params
- `RecoveryDrainTimeoutCycles = 256` (C-04, G3 Round A 2026-07-12). Counter `recovery_drain_count_q[8:0]` (9-bit), compare `>= 9'd256`, saturating no-wrap — G1 Round C3K 2026-07-13.
## 3. CBB instances: none
## 4. FSM (see FSM.md — 7 states incl. LOCKED_FAIL_STOP + RECOVERY drain watchdog)

## 5. RTL structure
```systemverilog
local_system_controller #(
  .RecoveryDrainTimeoutCycles(256)
) u_m03 (
  .clk_i(clk_sys), .rst_ni(rst_sys_n),
  .m02_locked_i, .m02_reset_status_i, .m02_busy_i, .m02_alive_i,
  .m02_current_epoch_i,                       // C-09 epoch consume side
  .m04_lifecycle_i, .m04_auth_result_i,
  .m06_security_violation_i,                  // C-03 trigger
  .m11_link_state_i, .m14_dram_init_done_i, .m05_first_fault_i,
  .csr_system_activity_state_o, .sys_boot_done_o, .reset_cause_o,
  .sw_reset_req_o,
  .fail_stop_locked_o,                        // C-03
  .recovery_drain_watchdog_o,                 // C-04
  .telemetry_counters_o
);
```
Internal: state register (3-bit) + reset_cause_q (2-bit) + telemetry counter (64-bit free-running) + recovery_drain_count_q (9-bit, `[8:0]`, saturating no-wrap, compare `>= 9'd256` — G1 Round C3K) + epoch_at_boot_q (16-bit) + fail_stop_epoch_q (16-bit) + fail_stop_locked_q (1-bit sticky).

## 6. What NOT to modify
- CBBs, rtl/gpgpu, rtl/dram (read-only).

## 7. Files to emit
- `rtl/control/local_system_controller.sv`
- update `rtl/file_list.f`

## 8. C3K G1 delta (RECOVERY drain watchdog width/compare/no-wrap — do NOT revert prior content)
- The RECOVERY drain watchdog counter is `recovery_drain_count_q[8:0]` — 9-bit, declared width (NOT 8-bit `[7:0]`). Increments by 1 ONLY while `state==RECOVERY && (|m02_busy_i)`; starts at 0 on RECOVERY entry; saturates/holds at the threshold (no wrap).
- Timeout compare is `recovery_drain_count_q >= RecoveryDrainTimeoutCycles (9'd256)` (`>=`, NOT `==`). An 8-bit `[7:0]` counter (max 255) can never equal 256, so the prior `==256` was a dead escape (RECOVERY hang). Same hardening as M07/M13/M16/M02.
- Clean-drain success (`!(|m02_busy_i)`) is evaluated BEFORE the timeout compare each cycle (fixed RECOVERY next-state priority — see FSM.md §2).
- New assertions `assert_m03_recovery_drain_no_wrap` + `assert_m03_recovery_drain_fires_at_256` + `assert_m03_recovery_clean_drain_wins` (see verification.md).
