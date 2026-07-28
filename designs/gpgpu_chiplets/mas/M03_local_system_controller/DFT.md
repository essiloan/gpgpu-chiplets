---
title: "M03 local_system_controller — DFT"
module_id: M03
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-fail-stop-and-watchdog"
---

# M03 local_system_controller — DFT

## 1. Controllability / observability
- All state + telemetry readable via M05 CSR.
- sw_reset_req CSR bits write M03 outputs (controllability).
- fail_stop_locked_o + recovery_drain_watchdog_o + epoch_at_boot + fail_stop_epoch all observable via M05 CSR (read-only sticky).

## 2. Scan partition + OCC
- M03 in clk_sys partition; OCC-isolated during scan capture.

## 3. MBIST
- None (no SRAM).

## 4. JTAG access
- Indirect via M16→M06→M07→M05→M03 CSR read.

## 5. Blackbox-boundary
- None.

## 6. Denominator rule
- All M03 FFs counted (no frozen-core interior).
