---
title: "M03 local_system_controller — Datapath"
module_id: M03
status: complete
revision: "mas-v5-g3-round-c3k-2026-07-13-recovery-drain-9bit-ge-nowrap-g1"
---

# M03 local_system_controller — Datapath

## 1. Pipeline stages / latency
- State register (1 cycle) + telemetry counter (free-running) + recovery drain watchdog counter (`recovery_drain_count_q[8:0]`, 9-bit, saturating/no-wrap, increments in RECOVERY while `|m02_busy_i` — G1 Round C3K).
- No data FIFOs; small register file for reset_cause + sticky events + epoch_at_boot + fail_stop_epoch.

## 2. Critical path
- State-transition combinational decode (m02_alive + m11_link + m14_init + m04_auth + m06_security_violation + `recovery_drain_count_q >= threshold` → next state). The new terms add one wide OR into the next-state LUT; still <0.5 ns at 500 MHz on ASAP7 (the security violation path is one OR-gate, the watchdog compare is one 9-bit `>=` comparator — `recovery_drain_count_q[8:0] >= 9'd256`, G1 Round C3K).

## 3. Queue/buffer ownership
- None (telemetry counters + state register + drain watchdog counter + fail_stop_epoch latch only).

## 4. CDC FIFO params
- None (M03 is entirely clk_sys; cross-domain inputs arrive via M05 sticky-snapshot (CDC-05) or M11→M13→M05 control CDC (CDC-04), not directly). `m02_current_epoch_i` is sourced from M02 in the same clk_sys domain.

## 5. Data/control/test summary
- Control only: M03 consumes status snapshots from M02/M04/M06/M11/M14/M05 and drives boot sequencing + sys_boot_done + sw_reset_req + fail_stop_locked + recovery_drain_watchdog. C-03/C-04 add the drain watchdog counter + fail_stop_locked sticky + first-fault tagging with epoch.
