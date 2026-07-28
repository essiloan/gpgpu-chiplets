---
title: "M12 hipi_mem_cdc_bridge — Verification (Option A FROZEN; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M12 hipi_mem_cdc_bridge — Verification

## 1. Assertion IDs (sized for Option A; 25-bit sideband incl. epoch)

| ID | Assertion | REQ |
|---|---|---|
| assert_m12_channel_complete_cdc_1 | all 5 channels cross via independent cbb_async_fifo_gray | REQ-M12-F01 (SYS-055) |
| assert_m12_no_combinational_path_2 | no clk_hipi→clk_mem combinational path (lint) | REQ-M12-F01 |
| assert_m12_depth_pow2_3 | each FIFO Depth is power-of-2 (AW/B/AR=16, W/R=128) | REQ-M12-F02 |
| assert_m12_backpressure_legal_4 | AXI VALID/READY backpressure is legal protocol behavior | REQ-M12-F02 (SYS-021/031) |
| assert_m12_reset_drain_before_assert_5 | both-side drain before re-arm | REQ-M12-F01 (SYS-015) |
| assert_m12_option_A_holds_128_worst_case_6 | W/R depth=128 holds the worst-case live beat count (8 OS × 16-beat INCR) — depth = exactly the token bound, not "+2 Gray-skew" | REQ-M12-F02 (SYS-047) |
| assert_m12_reset_epoch_monotonic_7 | reset_epoch_q monotonic per side (module-internal; `reset_epoch_o` port tombstoned C3M) | REQ-M12-F01 (SYS-073) |
| assert_m12_epoch_check_drop_mismatch_8 | on CDC-payload epoch mismatch, the beat is dropped + fatal raised + first-fault latched; the mismatched response is NEVER delivered to the master | REQ-M12-F03 (SYS-073) |
| assert_m12_epoch_monotonic_wrap_por_only_9 | current_epoch monotonic within a reset epoch; wraps ONLY on cold POR | REQ-M12-F03 |
| **assert_m12_drain_bounded_enters_on_epoch_change_10** | **RVC-02: current_epoch change while in-flight traffic present -> FSM enters EPOCH_DRAIN within 1 cycle; new stale-epoch beats (incl. mid-burst W/R) are NOT forwarded to the FIFO write side** | **REQ-M12-F04 (SYS-015)** |
| **assert_m12_drain_bounded_normal_completes_11** | **RVC-02: in EPOCH_DRAIN, all 5 FIFOs empty AND no outstanding B/R -> EPOCH_OK within M12_DRAIN_TIMEOUT_CYCLES (1088) under normal downstream service** | **REQ-M12-F04** |
| **assert_m12_drain_timeout_fatal_1088_12** | **RVC-02: EPOCH_DRAIN + !drain_empty && epoch_drain_count_q >= 1088 -> EPOCH_FATAL + epoch_handoff_fatal_o pulse + first-fault latched (renamed from `_1056_12` in Round C3D H-03; chain `_1032_12`→`_1056_12`→`_1088_12`)** | **REQ-M12-F04** |
| **assert_m12_drain_timeout_poisons_inflight_13** | **RVC-02: at the DRAIN->FATAL transition, every beat still resident in the 5 FIFOs (esp. depth-128 W/R up to 128 entries) is stale-dropped (forward) / never delivered to master (return); master NEVER observes a beat whose stamped_epoch != post-timeout local_epoch** | **REQ-M12-F04** |
| **assert_m12_drain_fatal_cold_por_only_exit_14** | **RVC-02: EPOCH_FATAL cannot transition to EPOCH_OK without por_n_i==0; warm sw_reset_req / fault_reset_req do NOT clear FATAL** | **REQ-M12-F04** |
| **assert_m12_first_fault_payload_hold_until_ack_hipi** | **C3H F-05 DUAL-DOMAIN SPLIT** (supersedes single `_15`): while `m12_first_fault_valid_hipi_o` is high, `{m12_first_fault_code_o, reqid, addr, syndrome}_hipi` AND `m12_first_fault_event_epoch_hipi_o[15:0]` are held STABLE until `m12_first_fault_ack_hipi_i`; `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`; `event_epoch==current_epoch_hipi_i` sampled at capture (atomic, no back-fill); at most one un-ACKed hipi event. LEG_HIPI via the dedicated `u_ff_cdc_hipi` (clk_hipi→clk_sys). | **REQ-M12-F05 (C3H F-05)** |
| **assert_m12_first_fault_payload_hold_until_ack_mem** | **C3H F-05 DUAL-DOMAIN SPLIT**: analogous mem-side — while `m12_first_fault_valid_mem_o` high, `{...}_mem` AND `m12_first_fault_event_epoch_mem_o` held until `m12_first_fault_ack_mem_i`; `syndrome.side==1`; `event_epoch==current_epoch_mem_i` at capture. LEG_MEM (clk_mem→clk_sys via CDC-05). | **REQ-M12-F05 (C3H F-05)** |
| **assert_m12_first_fault_no_bundle_spans_two_domains** | **C3H F-05**: each per-side first-fault bundle is driven only in its own clock domain; no first-fault scalar is shared across clk_hipi/clk_mem. | **REQ-M12-F05 (C3H F-05)** |
| **assert_m12_first_fault_hipi_escape_independent_of_m13_mailbox** | **C3H F-07**: the hipi-side first-fault crossing is the dedicated `u_ff_cdc_hipi`, bounded even when the M13 ctrl data mailbox is busy/EPOCH_DRAIN/EPOCH_FATAL. | **REQ-M12-F05 (C3H F-07)** |

> Prior Option B assertions (`assert_m12_option_B_credit_caps_64_7`) are
> WITHDRAWN 2026-07-11. The W/R depth-derivation "+2 Gray-skew = 130 → pow2 128"
> is WITHDRAWN 2026-07-12 (incoherent; ceil_pow2(130)=256, not 128).

## 2. Coverage points
- Per-channel FIFO toggle.
- reset_epoch_handoff FSM: EPOCH_OK / EPOCH_DRAIN / EPOCH_FATAL (all 3 states + every transition in §2.3).
- epoch_check MATCH/MISMATCH_FATAL (both directions × all 5 channels).
- **RVC-02**: epoch_drain_count_q saturating at 1088 on EPOCH_FATAL entry (module-internal counter, scan-observable); epoch_handoff_fatal_o pulse on the DRAIN->FATAL transition; first-fault cause field distinguishing `drain_timeout` vs `epoch_payload_mismatch`; mid-burst W/R quiesce on epoch change.

## 3. Directed tests
- `m12_8_outstanding_16_beat_stress`: 8 OS × 16-beat INCR → verify depth=128 W/R holds the worst-case live beat count exactly.
- `m12_dram_stall_58c`: 58-cycle stall → verify residency bounded by depth.
- `m12_reset_with_outstanding`: reset mid-burst → verify drain + epoch.
- `m12_epoch_mismatch_drop_first_fault`: inject a payload with a stale/mismatched epoch on each of AW/W/B/AR/R (both directions, incl. mid-burst on W/R) → verify beat dropped, fatal raised, first-fault latched with the correct requester_tag+aperture_id+channel+stamped/expected epoch, and the master NEVER sees the mismatched response. For W/R, verify the entire outstanding burst is quiesced (not just the single mismatched beat).
- `m12_epoch_forward_cross_domain`: drive different current_epoch values on clk_hipi vs clk_mem → verify the forwarded (module-internal) current_epoch_hipi_o / current_epoch_mem_o Gray-sync signals track across the Gray-sync and the epoch_check uses the correct destination-side value.
- **`m12_drain_normal_completes`** (RVC-02): drive epoch change with shallow in-flight traffic; downstream M10 responsive → verify FSM enters EPOCH_DRAIN, drains all 5 FIFOs + retires outstanding B/R within M12_DRAIN_TIMEOUT_CYCLES (1088), returns to EPOCH_OK with updated local_epoch_q; no fatal, no stale drop.
- **`m12_drain_timeout_with_downstream_stuck`** (RVC-02): drive epoch change with full depth-128 W/R traffic in-flight AND stall M10 indefinitely (> 1088 cycles) → verify epoch_drain_count_q reaches 1088, FSM enters EPOCH_FATAL, epoch_handoff_fatal_o pulses once, first-fault latched with cause=drain_timeout + stuck_epoch + channel_last_drained; all remaining FIFO beats (incl. up to 128 W/R beats) are stale-dropped / never delivered.
- **`m12_drain_24slot_same_cycle_timeout`** (RVC-02, H-03): model all OS_BUDGET=24 M10 scoreboard slots hitting the per-slot service-timeout in the SAME cycle, each synthesizing a B/R terminal, with the return FIFO ready-to-accept throughout DRAIN → verify the LAST of the 24 near-simultaneous same-direction terminals is observed (retired as "no outstanding B/R") at ~1055 cycles, comfortably below the 1088 threshold (1055 modeled worst case + 33 implementation margin), so the FSM completes a normal drain to EPOCH_OK and does NOT spuriously trip EPOCH_FATAL. This is the directed test that distinguishes the correct 1088 bound from the withdrawn 1032 (which would have falsely fatal'd a full-scoreboard same-cycle-timeout drain) and confirms the 33-cycle margin over the ~1055 real completion covers the drain-empty observe register stage + compare edge. Also assert that with the same 24-slot scenario but M10 held stuck past 1088, the FSM does fatal exactly at 1088 (counter-from-0, drain_empty-evaluated-before-compare, `>=` compare).
- **`m12_drain_fatal_cold_por_only_exit`** (RVC-02): in EPOCH_FATAL, pulse warm sw_reset_req AND fault_reset_req → verify FSM stays in EPOCH_FATAL (no clear); then pulse por_n_i==0 → verify FSM clears to EPOCH_OK via SRC_RESET (cold restart).
- **`m12_first_fault_payload_leg`** (C3G H-01.A / **C3H F-05 dual-domain split**): drive an epoch-handoff drain-timeout on EACH side independently → verify the hipi-side FSM asserts `m12_first_fault_valid_hipi_o` with `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`, and the mem-side FSM asserts `m12_first_fault_valid_mem_o` with `syndrome.side==1`; verify each bundle+event_epoch is held bit-stable until its OWN ack (`m12_first_fault_ack_hipi_i` → LEG_HIPI/`u_ff_cdc_hipi`; `m12_first_fault_ack_mem_i` → LEG_MEM/CDC-05) and only one event per side is outstanding; verify each `event_epoch` is that side's own `current_epoch_<side>_i` (not the stale/stuck epoch), that NO first-fault scalar spans clk_hipi/clk_mem, and (F-07) that the hipi-side escape via `u_ff_cdc_hipi` stays bounded while the M13 ctrl data mailbox is busy.

## 4. Formal targets
- Prove no combinational clk_hipi→clk_mem path.
- Prove Depth pow2 (CBB-level).
- Prove epoch mismatch ⇒ beat dropped + master never sees mismatched response (REQ-M12-F03).
- **RVC-02**: Prove EPOCH_DRAIN always transitions to EPOCH_OK OR EPOCH_FATAL within M12_DRAIN_TIMEOUT_CYCLES+1 (1089) (no livelock / no stuck DRAIN).
- **RVC-02**: Prove EPOCH_FATAL is terminal until cold POR (warm sw/fault reset do NOT clear it).
- **C3G H-01.A / C3H F-05/F-07**: Prove `assert_m12_first_fault_payload_hold_until_ack_hipi` and `..._mem` — each side's `m12_first_fault_valid_<side>_o` high → its payload+event_epoch bit-stable until its own `m12_first_fault_ack_<side>_i`, `code==0x35`/`reqid==0xF5`/`addr==0`, only one un-ACKed event per side (fatal latch holds until cold POR); plus `assert_m12_first_fault_no_bundle_spans_two_domains` and `assert_m12_first_fault_hipi_escape_independent_of_m13_mailbox`.
