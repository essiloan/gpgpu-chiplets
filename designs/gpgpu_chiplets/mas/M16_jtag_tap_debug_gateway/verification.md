---
title: "M16 jtag_tap_debug_gateway — Verification"
module_id: M16
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
---

# M16 jtag_tap_debug_gateway — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m16_tap_fsm_standard_1 | TAP FSM matches IEEE 1149.1 transitions | REQ-M16-F01 (SYS-066) |
| assert_m16_ir_mandatory_present_2 | EXTEST/SAMPLE/PRELOAD/BYPASS all decode correctly | REQ-M16-F01 |
| assert_m16_1_outstanding_axilite_3 | at most 1 outstanding AXI-Lite | REQ-M16-F02 (SYS-068) |
| assert_m16_locked_fail_closed_4 | lifecycle==LOCKED -> DEBUG_ACCESS returns DECERR | REQ-M16-F03 (SYS-014) |
| assert_m16_trst_n_tap_only_5 | TRST_n only affects TAP; never releases clk_sys logic | REQ-M16-F04/F07 (SYS-073) |
| assert_m16_cdc_mailbox_no_loss_6 | TCK->clk_sys mailbox delivers every command | REQ-M16-F02 |
| assert_m16_illegal_ir_forces_bypass_7 | UPDATE_IR with undecoded value -> illegal_ir_o + IR<=BYPASS within 1 cycle; TAP does NOT go to TLR | REQ-M16-F05 (C-06) |
| assert_m16_trst_n_during_txn_drains_8 | TRST_n_i assert during REQ -> gateway FSM transitions to DRAIN_ABORT within 1 clk_sys cycle of status sync | REQ-M16-F07 (C-06) |
| assert_m16_epoch_handoff_stamp_on_req_9 | every AXI-Lite req stamps entry.epoch = current_epoch_i at REQ entry | REQ-M16-F06 (C-06) |
| assert_m16_epoch_handoff_resp_gated_on_match_10 | RESP only reached when response_epoch == entry.epoch; mismatch -> DRAIN_ABORT | REQ-M16-F06 (C-06) |
| assert_m16_epoch_handoff_drain_timeout_fatal_11 | DRAIN_ABORT + drain_abort_count_q>=6'd32 (not clean-abort this cycle) -> FATAL + epoch_handoff_fatal_o + first-fault | REQ-M16-F06 (C-06) |
| assert_m16_epoch_handoff_fatal_only_cold_por_exit_12 | FATAL cannot exit to IDLE without por_n_i==0 | REQ-M16-F06 (C-06) |
| assert_m16_trst_n_async_filter_13 | TRST_n_i pulses shorter than async-filter window do NOT cause TLR transition | REQ-M16-F07 |
| assert_m16_first_fault_payload_hold_until_ack | **C3G H-01.A** — while `m16_first_fault_valid_o` is high, the payload bundle `{m16_first_fault_code_o, m16_first_fault_reqid_o, m16_first_fault_addr_o, m16_first_fault_syndrome_o}` plus `m16_first_fault_event_epoch_o[15:0]` is held STABLE (bit-frozen) from assert until the LEG_CTRL sub-aggregator ack `m16_first_fault_ack_i`; at most one un-ACKed event outstanding; a second distinct fault is held off until the current one is consumed. Verifies an `illegal_ir_o` event drives `m16_first_fault_code_o==0x45`, `m16_first_fault_reqid_o==0xF9`, syndrome carries the offending IR value; an `epoch_handoff_fatal_o` event drives `m16_first_fault_code_o==0x35`, `m16_first_fault_reqid_o==0xF5`, syndrome carries `{side, old_epoch, new_epoch, stuck_epoch, leg_id}` (leg_id == M16's id among the 0x35 producers). Does NOT alter the C3F drain-counter `drain_abort_count_q[5:0]`/`>=6'd32`/`<6'd32` logic. | REQ-M16-F08 (C3G H-01.A) |
| assert_m16_first_fault_event_epoch_stamped_at_capture | **C3H F-03**: on the fault-detection cycle m16_first_fault_event_epoch_o == current_epoch_i sampled that cycle, not updated while m16_first_fault_valid_o high (atomic, no back-fill) | REQ-M16-F08 |

### 1.1 Drain-counter invariants (H-02/H-03/M-01 fix)
- **Counter width**: `drain_abort_count_q` is `[5:0]` (6-bit). Width >= ceil(log2(threshold+1)) = ceil(log2(33)) = 6 bits for threshold 32 — the threshold value is representable and the counter does NOT wrap before reaching it (max 63 >> 32).
- **FATAL entry is bounded and reachable**: the timeout arc uses `drain_abort_count_q >= 6'd32` (not exact `==`), so FATAL is guaranteed reachable when the txn is stuck (no dead/unreachable escape). The continue-arc guard remains `< 6'd32`.
- **Clean abort does NOT false-fire**: the DRAIN_ABORT→IDLE clean-abort row (0-outstanding observed) is evaluated with PRIORITY over the timeout row; if a clean abort is observed on the same cycle the counter would reach 32, the exit to IDLE wins and `assert_m16_epoch_handoff_drain_timeout_fatal_11` does NOT fire.

## 2. Coverage points
- TAP FSM 16 states; IR decode (incl. illegal-IR -> BYPASS arc).
- AXI-Lite gateway FSM (IDLE/REQ/RESP/DENY/DRAIN_ABORT/FATAL).
- Cross: TRST_n assert × gateway FSM state (in-flight vs idle).
- Cross: DRAIN_ABORT entry × first-fault tagged with both-side epochs.
- Cross: cold POR while in FATAL -> clears to IDLE.

## 3. Directed tests
- `m16_tap_fsm_walk`: walk TAP through all 16 states; verify transitions.
- `m16_debug_access_axilite`: issue AXI-Lite read via DEBUG_ACCESS; verify response.
- `m16_locked_denies`: LOCKED + DEBUG_ACCESS -> expect DECERR.
- `m16_trst_n_tap_only`: pulse TRST_n -> verify TAP->TLR but clk_sys logic unaffected.
- `m16_illegal_ir_forces_bypass`: load undecoded IR (e.g. 0xFF if private) -> verify illegal_ir_o pulse + IR<=BYPASS + TAP continues from UPDATE_IR to RTI (not TLR).
- `m16_trst_during_txn`: assert TRST_n while REQ outstanding -> verify gateway -> DRAIN_ABORT within 1 clk_sys cycle of status sync; TAP->TLR.
- `m16_epoch_handoff_mismatch_drain`: stamp req with E0, change epoch to E1 before RESP -> verify DRAIN_ABORT; drop RESP; first-fault tagged.
- `m16_epoch_handoff_drain_timeout`: hold DRAIN_ABORT with stuck M06 -> at 32 clk_sys cycles expect FATAL + epoch_handoff_fatal_o + first-fault.
- `m16_epoch_handoff_fatal_cold_por_exits`: in FATAL, pulse por_n_i low -> IDLE; warm sw_reset does NOT clear.
- `m16_trst_glitch_filtered`: TRST_n pulse < async-filter window -> no TLR.

## 4. Formal targets
- Prove TAP FSM standard (IEEE 1149.1 transitions).
- Prove TRST_n scoping (clk_sys FFs cannot change due to TRST_n alone).
- Prove illegal-IR forces BYPASS and never forces TLR.
- Prove gateway FATAL is terminal until cold POR.
- Prove RESP cannot be delivered to mailbox on epoch mismatch.
