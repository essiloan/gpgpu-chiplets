---
title: "M14 dram_stack_controller — tasks.md"
module_id: M14
status: complete
revision: "mas-v6-g3-fix-round-c3b-2026-07-12-thermal-cumulative-l2-residency-rc11"
---

# M14 dram_stack_controller — tasks.md

## 1. Ports (see MAS.md §1)
- dram_wide_tsv_*_o: 1228 bits out (controller→blackbox).
- dram_wide_tsv_*_i: 1114 bits in (blackbox→controller).
- Aggregate TSV port width: 2342 bits (separate unidirectional; NO time-mux).
- **New output (Round C2 — RVC-08; port-addition note also in FSM.md §5): `thermal_fatal_o` — 1-bit latched thermal fatal. Asserted when thermal FSM transitions THROTTLE_L2_ACTIVE → THERMAL_FATAL_LATCHED (persistent >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES while throttling). Stays high until cold-POR. DISTINCT from `thermal_throttle_o` (which is the level indicator 0/1/2). The two post-split thermal states are observable as: THROTTLE_L2_ACTIVE ⇒ thermal_throttle_o=level 2 AND thermal_fatal_o=0; THERMAL_FATAL_LATCHED ⇒ thermal_throttle_o=level 2 AND thermal_fatal_o=1. Main-agent integration will mirror this port note into M14/MAS.md (this Domain C scope does NOT own MAS.md).**

## 2. Params (frozen this round per OI-MEM-005 + G3 Directed Fix A)
- CONTEXTS = 32 (24R/8W)
- REFRESH_INTERVAL_CYCLES = 3900
- SCRUB_FULL_SWEEP_CYCLES = 2_000_000
- THERMAL_WARN_C = 85, THERMAL_THROTTLE_FATAL_C = 95
- THERMAL_DIE_COUNT = 5
- **THERMAL_FATAL_PERSIST_CYCLES = 10_000** (Round C2 — RVC-08: cycles of persistent max_die_temp >= 95 °C while in THROTTLE_L2_ACTIVE before transitioning to THERMAL_FATAL_LATCHED — SECONDARY trigger post-RC-11)
- **THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000** (Round C3B — RC-11: cumulative L2-residency budget; PRIMARY trigger for THERMAL_FATAL_LATCHED; ≈ 1 ms-equivalent window at nominal operating frequency. Closes the 94-96 °C oscillation hole where the consecutive-persist counter kept resetting.)
- **l2_residency_accum_q[31:0]** (Round C3B — RC-11: internal accumulator; increments each cycle in THROTTLE_L2_ACTIVE; does NOT reset on THROTTLE_L2_ACTIVE→WARN_L1; clears only on cold-POR or a 100_000-cycle sustained < 85 °C recovery window with no THROTTLE_L2_ACTIVE entry)
- ECC_DATA_WIDTH = 128, ECC_CHECK_BITS = 9, ECC_SLICES = 8
- ECC_STATUS_WIDTH = 16 (8 × 2 bits/slice)
- THERMAL_WIDTH = 40 (5 × 8-bit signed °C)
- ADDR_WIDTH = 48, CANONICAL_DPA_BITS = addr[29:0], ADDR_HIGH_ZERO_BITS = addr[47:30]
- WR_RSP_TIMEOUT_CYCLES = 4096
- BISR_TIMEOUT_CYCLES = 100_000
- OPEN_ROW_CACHE_DEPTH = 64
- **RVB-01**: W_PENDING_TABLE_DEPTH = 8 (one entry per in-flight W context; 8W cap FROZEN); `s_axi_awready=0` asserted at w_pending_count==8 (legal AXI backpressure; no 9th-AW acceptance); deadlock-free because each W context drains within WR_RSP_TIMEOUT_CYCLES

## 3. CBB instances
```systemverilog
// SECDED ECC × 8 slices (1024-bit / 128 = 8)
for (genvar s = 0; s < 8; s++) begin : gen_ecc
  cbb_secded_codec #(.DataWidth(128)) u_ecc_slice (...);
  // signature: cbb/rtl/memory/cbb_secded_codec.sv
  //   #(parameter int unsigned DataWidth=64) — encode/decode + syndrome + correctable/uncorrectable
end
// 32-context scheduler
cbb_credit_scoreboard #(.MaxOutstanding(32), .IdWidth(5)) u_sch (...);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv
// RR arbiter + bounded FP override
cbb_round_robin_arbiter #(.NumReq(32)) u_rr_sch (...);
cbb_fixed_priority_arbiter #(.NumReq(32)) u_fp_sch (...);
// Open-row cache backing (optional)
cbb_sram_1p #(.DataWidth(64), .Depth(64)) u_row_cache (...);
// signature: cbb/rtl/memory/cbb_sram_1p.sv #(DataWidth, Depth)
// Write-completion pending-tag table (project-defined; small register file)
//   depth = 8 (one per in-flight W-context; RVB-01 FROZEN 8W cap), width = tag(8) + addr(48) + wbeat_count(4) + state(3) + issue_time(32)
//   RVB-01: w_pending_count (live occupancy 0..8) gates s_axi_awready:
//     s_axi_awready = (w_pending_count < 8) && (other accept conditions);
//     when w_pending_count==8, awready=0 (legal AXI backpressure, no 9th-AW acceptance).
```
## 4. FSM (see FSM.md — 7 FSMs: sch_32ctx, write_completion, open_row_cache, refresh_scrub, ecc, dram_init, thermal)
- **RVB-01 8W capacity gate** on sch_32ctx + write_completion: `s_axi_awready=0` whenever `w_pending_count==8`; the 9th-AW stalls until a B_EMIT frees a W context (bounded by WR_RSP_TIMEOUT_CYCLES = 4096 per context).
## 5. RTL
- AXI4 slave decode + 32-context scheduler + open-row cache + refresh/scrub + ECC + repair + thermal + dram_init + write_completion (gates AXI B).
- **RVB-01**: `s_axi_awready` gated by `w_pending_count < 8`; per-AW tag assigned from a free-tag pool with one-to-one wr_rsp_tag ↔ AXI BID mapping (no completion lost, no duplication).
- Address-canonicality assertion on addr[47:30] (fatal on non-zero); the fault emits `first_fault_code_o==0x37` DRAM_ADDR_CANONICALITY (**C3G H-01.A**, reassigned from the retired `0x30`).
- **C3G H-01.A first-fault payload leg**: `first_fault_valid_o` + payload bundle `{first_fault_code_o[7:0], first_fault_reqid_o[7:0], first_fault_addr_o[63:0], first_fault_syndrome_o[31:0]}`, hold-until-ack toward the M05 aggregator over CDC-05 (clk_mem→clk_sys req/ack mailbox; LEG_MEM member). Bind `assert_m14_first_fault_payload_hold_until_ack_26` (payload bit-frozen while valid, one un-ACKed event outstanding). Codes M14 owns: 0x10/0x20 ECC, 0x50/0x51/0x52 thermal, 0x63 controller_hang, 0x37 canonicality; reqid 0xF1 thermal / 0xF4 controller_hang / real AXI ID 0x00-0x17 for transaction faults.
- **C3H first-fault epoch + ack ports**: add three ports on the M14 instantiation — `.current_epoch_i(current_epoch_i[15:0]),` (input, M02 epoch bus) near the clk/reset inputs, and `.first_fault_event_epoch_o(first_fault_event_epoch_o[15:0]), .first_fault_ack_i,` next to the existing `first_fault_*` connections. `first_fault_event_epoch_o[15:0]` (out, F-03) stamps `current_epoch_i` atomically at fault detection into envelope[167:152]; `first_fault_ack_i` (in, F-05) is the M05 LEG_MEM hold-until-ack (bounded, FIRST_FAULT_ACK_MAX_CYCLES=4). Both cross clk_mem↔clk_sys via the existing CDC-05 req/ack mailbox.
- clk_mem register-slice at the TSV bundle boundary (M-10 PPA note).
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram blackbox core.
## 7. Files to emit: `rtl/dram/dram_stack_controller.sv` + sub-files per helper; update `rtl/file_list.f`.
## 8. Round C2 deltas (RVC-08 — THERMAL ONLY; do NOT touch write_completion / sch_32ctx / ecc / dram_init / 8W-capacity invariants)
- The overloaded `THROTTLE_L2_FATAL` thermal state is SPLIT into two disjoint states:
  - `THROTTLE_L2_ACTIVE` — recoverable throttle (stall new issues); observable via `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`. Entry: max_die_temp >= 95 °C (from WARN_L1). Recovery exit: max_die_temp < 85 °C sustained 100_000 cycles → WARN_L1 (latch never asserted).
  - `THERMAL_FATAL_LATCHED` — latched fatal; observable via `thermal_fatal_o=1`. Entry: persistent max_die_temp >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES (=10_000) cycles while in THROTTLE_L2_ACTIVE. Exit: cold-POR only (latched; temperature recovery does NOT clear).
- `thermal_state` encoding widens from 2 bits to 3 bits (the split requires a third bit to distinguish recoverable throttle from latched fatal).
- New param `THERMAL_FATAL_PERSIST_CYCLES = 10_000`. New output `thermal_fatal_o` (1-bit latched).
- New assertion `assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24` + directed test `m14_thermal_throttle_then_persistent_fatal`. Existing `assert_m14_thermal_throttle_5` updated to reflect the split.
- The §7 invariant "Thermal throttle reduces QoS gracefully (level 1 → level 2 → fatal)" is UNCHANGED (it already matches the split: level 2 = THROTTLE_L2_ACTIVE, fatal = THERMAL_FATAL_LATCHED).
- **NO change to write_completion FSM (§3), sch_32ctx FSM (§6), ecc FSM (§4), dram_init FSM (§2), or the 8W-capacity / tag-one-to-one invariants (RVB-01) — those are read-only regressed by Domain D.**

## 9. Round C3B deltas (RC-11 — THERMAL CUMULATIVE L2-RESIDENCY; do NOT revert Round C2 RVC-08 content)
- New PRIMARY trigger for THERMAL_FATAL_LATCHED: `l2_residency_accum_q >= THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000`. The Round C2 consecutive-persist arc (`persistent >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES`) is RETAINED as a SECONDARY trigger — either trigger firing is sufficient.
- New internal accumulator `l2_residency_accum_q[31:0]`:
  - Increments each cycle in `THROTTLE_L2_ACTIVE`.
  - Does NOT reset on the `THROTTLE_L2_ACTIVE → WARN_L1` recovery edge.
  - Clears ONLY on (a) cold-POR, OR (b) `max_die_temp < 85 °C` sustained for 100_000 CONTINUOUS cycles with no THROTTLE_L2_ACTIVE entry during the window.
  - This is the key RC-11 invariant: oscillating 94-96 °C with period < 10_000 cycles (which resets the consecutive-persist counter on each exit) STILL makes `l2_residency_accum_q` climb and eventually reach the budget → FATAL.
- New assertion `assert_m14_thermal_oscillation_reaches_fatal_25` + directed test `m14_thermal_oscillation_cumulative_residency_fatal`.
- The RVC-08 observability split (THROTTLE_L2_ACTIVE ⇒ `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`; THERMAL_FATAL_LATCHED ⇒ `thermal_throttle_o=level 2` AND `thermal_fatal_o=1`) and cold-POR-only clear of `thermal_fatal_o` are UNCHANGED — RC-11 only adds the cumulative trigger and counter, it does not revert any Round C2 invariant.
- **Port addition note** (`thermal_fatal_o`, RVC-08) is unchanged; the new `l2_residency_accum_q` register and `THERMAL_FATAL_L2_RESIDENCY_BUDGET` param are internal (no new port). Main-agent integration will mirror the param into M14/MAS.md (this Domain C scope does NOT own MAS.md).
- **NO change to write_completion FSM (§3), sch_32ctx FSM (§6), ecc FSM (§4), dram_init FSM (§2), open_row_cache FSM, refresh_scrub FSM, or the 8W-capacity / tag-one-to-one invariants (RVB-01) — those are read-only regressed by Domain D.**
