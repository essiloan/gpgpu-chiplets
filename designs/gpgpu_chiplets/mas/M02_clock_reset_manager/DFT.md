---
title: "M02 clock_reset_manager — DFT"
module_id: M02
status: complete
revision: "mas-v7-g3-fix-round-c3h-2026-07-13-seq-counter-ge-nowrap-f12-c3i-f12-recover-retry-3bit"
---

# M02 clock_reset_manager — DFT

## 1. Controllability / observability
- **Release-sequencer counters (F-12 Round C3H; C3I F-12 widen)**: the per-domain `order_wait_count_q[d][6:0]` (7-bit) and `recover_retry_count_q[d][2:0]` (3-bit) are scan-accessible in the clk_sys partition — preload near their thresholds (`>= 7'd64` / `>= 3'd3`) to exercise the `order_blocked_fatal_o[d]` / `alive_unrecoverable_fatal_o[d]` latch-set and no-wrap behavior without running the full functional cycle count.
- All reset/clock-alive status observable via M03 telemetry (reset_status_o, busy_o, alive_o).
- current_epoch_o + fault_cause_o observable via M03 telemetry / M05 CSR (read-only sticky).
- Voluntary reset controllable via M03 sw_reset_req CSR bits.
- **Common-mode clock-loss (M-04 Round C3D)**: `common_clock_loss_fatal_ref_o` (ref_clk_i domain sticky) is observable (a) externally on the top-level irq pad via the clockless OR at M01 (independent of clk_sys), and (b) via M05 CSR after the 2ff sync back into clk_sys on recovery. For controllability in test, the heartbeat divider and the ref-domain watchdog counter are scan-accessible in their respective partitions (see §2); the ref-domain arm/latch can be forced via scan to exercise the fatal path without physically stopping clocks.
- **PLL lock-by-deadline (M-03 Round C3F)**: `pll_lock_timeout_fatal_ref_o` (ref_clk_i domain sticky) is observable externally on the SAME clockless top-level irq OR term at M01 (independent of clk_sys). For controllability, the ref-domain `pll_lock_deadline_count_q` and `pll_lock_state_q`, and the `locked_ref_sync` input, are scan-accessible in the ref_clk_i partition; the never-lock fatal can be forced via scan (hold locked=0 + preload count near 130) without physically running 130 ref cycles.

## 2. Scan partition + OCC
- M02 internal state registers (4 × cbb_reset_domain_controller FSM + 4 × cbb_reset_sync + 4 × cbb_sync_2ff) are scanned in the clk_sys partition.
- OCC isolates the 4 functional roots during scan capture (at-speed capture on clk_sys only during functional-test mode; scan shift on scan_clk ≤50 MHz).
- gpgpu_pll_wrapper is a blackbox — NOT scanned.
- **Ref-domain watchdog (M-04 Round C3D)**: the clk_sys-side heartbeat divider (`heartbeat_sys_q`, HEARTBEAT_DIV=64) scans in the clk_sys partition; the ref_clk_i-domain watchdog registers (`heartbeat_ref_sync`, `locked_ref_sync`, `hb_watchdog_count_q`, `armed_q`, `common_clock_loss_fatal_ref_q`) scan in a ref_clk_i partition (ref_clk_i is a low-speed always-on clock; scan shift via scan_clk). The clk_sys→ref and ref→clk_sys 2ff crossings are scan-isolated per standard CDC-scan rules.
- **Ref-domain PLL lock-by-deadline (M-03 Round C3F)**: the ref_clk_i-domain lock-by-deadline registers (`pll_lock_deadline_count_q[7:0]`, `pll_lock_state_q[1:0]`, `pll_lock_timeout_fatal_ref_q`) scan in the same ref_clk_i partition; `locked_ref_sync` (shared with the C3D watchdog) is scan-isolated per CDC-scan rules.

## 3. MBIST
- M02 has no SRAM; no MBIST target.

## 4. JTAG access
- M02 status readable indirectly via M05 CSRs (M16 → M06 → M07 → M05); no direct JTAG path into M02.

## 5. Blackbox-boundary
- gpgpu_pll_wrapper is a blackbox (set_dont_touch); not scanned, not synthesized.

## 6. Denominator rule
- M02 internal FFs counted in coverage denominator (incl. the ref-domain watchdog registers, M-04 Round C3D, and the ref-domain PLL lock-by-deadline registers, M-03 Round C3F).
- gpgpu_pll_wrapper interior NOT counted (blackbox).
