---
title: "M09 gpgpu_mem_cdc_bridge — Verification"
module_id: M09
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M09 gpgpu_mem_cdc_bridge — Verification

## 1. Assertion IDs (sized for Depth=32 per channel; conservative capacity; 25-bit sideband incl. epoch)

| ID | Assertion | REQ |
|---|---|---|
| assert_m09_channel_complete_cdc_1 | all 5 channels (AW/W/B/AR/R) cross via independent cbb_async_fifo_gray | REQ-M09-F01 (SYS-055) |
| assert_m09_no_combinational_path_2 | no clk_gpgpu→clk_mem combinational path (lint) | REQ-M09-F01 |
| assert_m09_depth_pow2_3 | each FIFO Depth is power-of-2 (32) — conservative capacity with margin over the 16-token bound | REQ-M09-F03 |
| assert_m09_backpressure_legal_4 | AXI VALID/READY backpressure into M08 is legal, not a frozen-core mod | REQ-M09-F03 (SYS-021/031) |
| assert_m09_reset_drain_before_assert_5 | both-side drain before re-arm | REQ-M09-F01 (SYS-015) |
| assert_m09_residency_bounded_6 | peak residency ≤ 32 entries per channel during 58-cycle dst stall | REQ-M09-F03 (timing closure) |
| assert_m09_reset_epoch_monotonic_7 | reset_epoch_q monotonic per side (module-internal; `reset_epoch_o` port tombstoned C3M) | REQ-M09-F01 (SYS-073) |
| assert_m09_epoch_check_drop_mismatch_8 | on CDC-payload epoch mismatch, the beat is dropped + fatal raised + first-fault latched; the mismatched response is NEVER delivered to the master | REQ-M09-F04 (SYS-073) |
| assert_m09_epoch_monotonic_wrap_por_only_9 | current_epoch monotonic within a reset epoch; wraps ONLY on cold POR | REQ-M09-F04 |
| **assert_m09_drain_bounded_enters_on_epoch_change_10** | **RVC-01: current_epoch change while in-flight traffic present -> FSM enters EPOCH_DRAIN within 1 cycle; new stale-epoch beats are NOT forwarded to the FIFO write side** | **REQ-M09-F05 (SYS-015)** |
| **assert_m09_drain_bounded_normal_completes_11** | **RVC-01: in EPOCH_DRAIN, all 5 FIFOs empty AND no outstanding B/R -> EPOCH_OK within M09_DRAIN_TIMEOUT_CYCLES (1088) under normal downstream service** | **REQ-M09-F05** |
| **assert_m09_drain_timeout_fatal_1088_12** | **RVC-01: EPOCH_DRAIN + !drain_empty && epoch_drain_count_q >= 1088 -> EPOCH_FATAL + epoch_handoff_fatal_o pulse + first-fault latched (renamed from `_1056_12` in Round C3D H-03; chain `_1032_12`→`_1056_12`→`_1088_12`)** | **REQ-M09-F05** |
| **assert_m09_drain_timeout_poisons_inflight_13** | **RVC-01: at the DRAIN->FATAL transition, every beat still resident in the 5 FIFOs is stale-dropped (forward) / never delivered to master (return); master NEVER observes a beat whose stamped_epoch != post-timeout local_epoch** | **REQ-M09-F05** |
| **assert_m09_drain_fatal_cold_por_only_exit_14** | **RVC-01: EPOCH_FATAL cannot transition to EPOCH_OK without por_n_i==0; warm sw_reset_req / fault_reset_req do NOT clear FATAL** | **REQ-M09-F05** |
| **assert_m09_first_fault_payload_hold_until_ack_gpgpu** | **C3H F-05 DUAL-DOMAIN SPLIT** (supersedes the single `_15`): while `m09_first_fault_valid_gpgpu_o` is high, `{m09_first_fault_code_o, reqid, addr, syndrome}_gpgpu` AND `m09_first_fault_event_epoch_gpgpu_o[15:0]` are held STABLE until `m09_first_fault_ack_gpgpu_i`; `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`; `event_epoch==current_epoch_gpgpu_i` sampled at capture (atomic, no back-fill); at most one un-ACKed gpgpu event. LEG_GPGPU (clk_gpgpu→clk_sys req/ack). | **REQ-M09-F06 (C3H F-05)** |
| **assert_m09_first_fault_payload_hold_until_ack_mem** | **C3H F-05 DUAL-DOMAIN SPLIT**: analogous mem-side property — while `m09_first_fault_valid_mem_o` high, `{...}_mem` AND `m09_first_fault_event_epoch_mem_o` held until `m09_first_fault_ack_mem_i`; `syndrome.side==1`; `event_epoch==current_epoch_mem_i` at capture. LEG_MEM (clk_mem→clk_sys via CDC-05). | **REQ-M09-F06 (C3H F-05)** |
| **assert_m09_first_fault_no_bundle_spans_two_domains** | **C3H F-05**: each per-side first-fault bundle is driven only in its own clock domain; no first-fault scalar is shared across clk_gpgpu/clk_mem. | **REQ-M09-F06 (C3H F-05)** |

## 2. Coverage points
- Per-channel FIFO toggle (write/read pointers, full/empty).
- reset_epoch_handoff FSM: EPOCH_OK / EPOCH_DRAIN / EPOCH_FATAL (all 3 states + every transition in §2.3).
- epoch_check MATCH/MISMATCH_FATAL (both directions × all 5 channels).
- Toggle on all 5 channel valid/ready signals.
- **RVC-01**: epoch_drain_count_q saturating at 1088 on EPOCH_FATAL entry (module-internal counter, scan-observable); epoch_handoff_fatal_o pulse on the DRAIN->FATAL transition; first-fault cause field distinguishing `drain_timeout` vs `epoch_payload_mismatch`.

## 3. Directed tests
- `m09_16_outstanding_stress`: 16 outstanding single-beat writes → verify all 5 FIFOs handle ≤16 in-flight (depth 32 = conservative margin).
- `m09_dram_stall_58c`: stall M10 for 58 cycles → verify peak residency ≤32 per channel (timing assertion).
- `m09_reset_with_outstanding`: assert reset mid-transaction → verify drain + epoch bump.
- `m09_epoch_mismatch_drop_first_fault`: inject a payload with a stale/mismatched epoch on each of AW/W/B/AR/R (both directions) → verify beat dropped, fatal raised, first-fault latched with the correct requester_tag+aperture_id+channel+stamped/expected epoch, and the master NEVER sees the mismatched response.
- `m09_epoch_forward_cross_domain`: drive different current_epoch values on clk_gpgpu vs clk_mem → verify the forwarded (module-internal) current_epoch_gpgpu_o / current_epoch_mem_o Gray-sync signals track across the Gray-sync and the epoch_check uses the correct destination-side value.
- **`m09_drain_normal_completes`** (RVC-01): drive epoch change with shallow in-flight traffic; downstream M10 responsive → verify FSM enters EPOCH_DRAIN, drains all 5 FIFOs + retires outstanding B/R within M09_DRAIN_TIMEOUT_CYCLES (1088), returns to EPOCH_OK with updated local_epoch_q; no fatal, no stale drop.
- **`m09_drain_timeout_with_downstream_stuck`** (RVC-01): drive epoch change with in-flight traffic AND stall M10 indefinitely (> 1088 cycles) → verify epoch_drain_count_q reaches 1088, FSM enters EPOCH_FATAL, epoch_handoff_fatal_o pulses once, first-fault latched with cause=drain_timeout + stuck_epoch + fifo_depth_at_timeout; all remaining FIFO beats are stale-dropped / never delivered.
- **`m09_drain_24slot_same_cycle_timeout`** (RVC-01, H-03): model all OS_BUDGET=24 M10 scoreboard slots hitting the per-slot service-timeout in the SAME cycle, each synthesizing a B/R terminal, with the return FIFO ready-to-accept throughout DRAIN → verify the LAST of the 24 near-simultaneous same-direction terminals is observed (retired as "no outstanding B/R") at ~1055 cycles, comfortably below the 1088 threshold (1055 modeled worst case + 33 implementation margin), so the FSM completes a normal drain to EPOCH_OK and does NOT spuriously trip EPOCH_FATAL. This is the directed test that distinguishes the correct 1088 bound from the withdrawn 1032 (which would have falsely fatal'd a full-scoreboard same-cycle-timeout drain) and confirms the 33-cycle margin over the ~1055 real completion covers the drain-empty observe register stage + compare edge. Also assert that with the same 24-slot scenario but M10 held stuck past 1088, the FSM does fatal exactly at 1088 (counter-from-0, drain_empty-evaluated-before-compare, `>=` compare).
- **`m09_drain_fatal_cold_por_only_exit`** (RVC-01): in EPOCH_FATAL, pulse warm sw_reset_req AND fault_reset_req → verify FSM stays in EPOCH_FATAL (no clear); then pulse por_n_i==0 → verify FSM clears to EPOCH_OK via SRC_RESET (cold restart).
- **`m09_first_fault_payload_leg`** (C3G H-01.A / **C3H F-05 dual-domain split**): drive an epoch-handoff drain-timeout on EACH side independently → verify the gpgpu-side FSM asserts `m09_first_fault_valid_gpgpu_o` with `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`, and the mem-side FSM asserts `m09_first_fault_valid_mem_o` with `syndrome.side==1`; verify each bundle+event_epoch is held bit-stable until its OWN ack (`m09_first_fault_ack_gpgpu_i` → LEG_GPGPU/clk_sys; `m09_first_fault_ack_mem_i` → LEG_MEM/CDC-05) and only one event per side is outstanding; verify each `event_epoch` is that side's own `current_epoch_<side>_i` (not the stale/stuck epoch), and that NO first-fault scalar spans clk_gpgpu/clk_mem.

## 4. Formal targets
- Prove no combinational clk_gpgpu→clk_mem path.
- Prove Depth=32 pow2 (CBB-level).
- Prove reset_epoch monotonic.
- Prove epoch mismatch ⇒ beat dropped + master never sees mismatched response (REQ-M09-F04).
- **RVC-01**: Prove EPOCH_DRAIN always transitions to EPOCH_OK OR EPOCH_FATAL within M09_DRAIN_TIMEOUT_CYCLES+1 (1089) (no livelock / no stuck DRAIN).
- **RVC-01**: Prove EPOCH_FATAL is terminal until cold POR (warm sw/fault reset do NOT clear it).
- **C3G H-01.A / C3H F-05**: Prove `assert_m09_first_fault_payload_hold_until_ack_gpgpu` and `..._mem` — each side's `m09_first_fault_valid_<side>_o` high → its payload+event_epoch bit-stable until its own `m09_first_fault_ack_<side>_i`, `code==0x35`/`reqid==0xF5`/`addr==0`, only one un-ACKed event per side (fatal latch holds until cold POR); and `assert_m09_first_fault_no_bundle_spans_two_domains`.
