---
title: "M14 dram_stack_controller — DFT"
module_id: M14
status: complete
revision: "mas-v4-g3-fix-round-c1-2026-07-12-8w-capacity-contract"
---

# M14 dram_stack_controller — DFT

## 1. Controllability / observability
- dram_init_done_o + thermal_throttle_o + perf_counters_o + first_fault_o via M05 (CDC-05 snapshot).
- Per-context status + ECC syndrome CSR + write-completion pending table + first-fault slice index readable via CSR.
- BIST fail_code readable via perf_counters_o[7:0] when in BIST_FAIL state.
- **RVB-01**: `w_pending_count[3:0]` (live W-context occupancy 0..8) + `s_axi_awready_stall_at_8w` status bit readable via CSR for debug of 8W-full backpressure conditions; per-tag wr_rsp pending bit-vector readable to verify no-completion-lost.

## 2. Scan partition + OCC
- M14 in clk_mem partition; OCC at clk_mem root.
- 32-context scheduler FFs + open-row cache + ECC registers + write_completion FSM FFs + thermal FSM FFs + dram_init FSM FFs scanned.

## 3. MBIST
- Open-row cache (if cbb_sram_1p backing) covered by M17 MBIST March-C.
- DRAM storage array is in M15 (blackbox interior; NOT MBIST-target on logic die).

## 4. JTAG access
- Indirect via M05 CSR. BIST start/rearm and fail_code readback via CSR.

## 5. Blackbox-boundary
- M15 dram_stack_blackbox = model-only; NOT synthesized.
- M14 controller is synthesizable. The 2342-bit TSV bundle terminates at the M14↔M15 boundary; clk_mem register-slice (M-10) sits inside M14's synthesizable partition for timing isolation.

## 6. Denominator rule
- M14 FFs counted (including write_completion scoreboard, thermal FSM, dram_init FSM).
- clk_mem register-slice FFs (~2342) counted in M14's synthesizable partition.
- M15 storage array EXCLUDED (blackbox per SYS-058).
