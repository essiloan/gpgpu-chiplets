---
title: "M08 gpgpu_subsystem_wrapper — DFT"
module_id: M08
status: complete
revision: "mas-v3-g3-critical-round-a"
---

# M08 gpgpu_subsystem_wrapper — DFT

## 1. Controllability / observability
- AXI4-Lite slave (M07) controls cmd_csr; AXI master observable through M09.
- perf_counters + watchdog status + dup-doorbell state readable via M05.
- `watchdog_timeout_o` observable directly to M05.
- `epoch_o` / `epoch_fault_o` observable to M10/M05.

## 2. Scan partition + OCC
- M08 wrapper logic (adapters + scoreboard + dup-doorbell FSM + watchdog FSM + epoch counter) in clk_gpgpu partition.
- OCC at clk_gpgpu root for at-speed capture.
- **GPU core interior (rtl/gpgpu/**) is NOT scanned** (frozen core exclusion).

## 3. MBIST
- M08 has no internal SRAM; GPU core caches (if any) are inside the frozen blackbox.

## 4. JTAG access
- Indirect via M16→M06→M07→slave0 (gpgpu_cmd_csr).
- Doorbell launch + watchdog + epoch registers all reachable through this path.

## 5. Blackbox-boundary (DENOMINATOR rule)
- rtl/gpgpu/** (287 modules) = READ-ONLY BLACKBOX, EXCLUDED from coverage denominator per SYS-058.
- M08 denominator = wrapper adapters + scoreboard + dup-doorbell FSM + watchdog FSM + epoch counter.

## 6. Denominator rule
- Reported coverage excludes frozen GPU core interior; wrapper logic counted.

## 7. DFT-aware reset
- On scan-resume, dup-doorbell FSM is forced to IDLE and watchdog FSM to DISARM via the OCC-captured reset.
- Epoch counter is initialized to 0 on scan-resume; the first post-scan AXI request stamps epoch=1.
