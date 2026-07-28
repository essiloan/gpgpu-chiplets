---
title: "M07 axil_ctrl_fabric_1m2s — DFT"
module_id: M07
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06"
---

# M07 axil_ctrl_fabric_1m2s — DFT

## 1. Controllability / observability: watchdog_timeout_o in M05 CSR. Per-slave `watchdog_count_q[8:0]` (9-bit, F-06 Round C3H) is scan-accessible in the clk_sys partition — preload near 9'd256 to exercise the timeout/no-wrap path without running 256 functional cycles.
## 2. Scan: clk_sys partition; register-slice FFs scanned.
## 3. MBIST: none.
## 4. JTAG: M16 reaches M07 master via M06.
## 5. Blackbox: none.
## 6. Denominator: all M07 FFs counted (register-slice instances + the per-slave `watchdog_count_q[8:0]` 9-bit counters are part of M07 coverage).
