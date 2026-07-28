---
title: "M13 hipi_ctrl_cdc_bridge — Verification"
module_id: M13
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc"
---

# M13 hipi_ctrl_cdc_bridge — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m13_single_outstanding_1 | at most 1 outstanding AXI-Lite txn (between REQ_ISSUE and B/R handshake; awready/wready/arready=0 while busy) | REQ-M13-F01 |
| assert_m13_payload_held_src_domain_2 | request payload held in clk_hipi (120b) and response payload held in clk_sys (51b) until each full 4-phase completes | REQ-M13-F01 |
| assert_m13_sticky_event_no_loss_3 | toggle handshake never drops an event | REQ-M13-F01 |
| assert_m13_no_combinational_path_4 | no clk_hipi<->clk_sys combinational path (either direction) | REQ-M13-F01 |
| assert_m13_reset_drain_5 | both 1-OS mailboxes (request + response) drain within EpochHandoffDrainTimeoutCycles on reset/epoch change; else EPOCH_FATAL | REQ-M13-F01 |
| assert_m13_epoch_handoff_stamp_on_req_6 | every request has a stamped_epoch (from current_epoch_hipi_i) captured at allocation, carried in the 120-bit payload | REQ-M13-F02 (C-05) |
| assert_m13_epoch_handoff_mismatch_drains_7 | request stamped_epoch != local_epoch_q -> EPOCH_DRAIN within 1 cycle; in-flight req NOT forwarded to M06 | REQ-M13-F02 (C-05) |
| assert_m13_epoch_handoff_drain_timeout_fatal_8 | EPOCH_DRAIN + epoch_drain_count_q>=6'd32 (mailbox not drained this cycle) -> EPOCH_FATAL + epoch_handoff_fatal_o + first-fault | REQ-M13-F02 (C-05) |
| assert_m13_epoch_handoff_fatal_only_cold_por_exit_9 | EPOCH_FATAL cannot exit to EPOCH_OK without por_n_i==0 | REQ-M13-F02 (C-05) |
| assert_m13_epoch_handoff_idle_rollover_silent_10 | current_epoch_<side>_i change while no in-flight txn -> silent local_epoch_q update (no drain, no fatal) | REQ-M13-F02 (C-05) |
| **assert_m13_read_response_returns_rdata_11** | **H-A**: a read (is_write=0) issued by the M11 ctrl master returns RDATA[31:0] on M11's R channel — the response mailbox transports rdata=RDATA[31:0], resp=RRESP, is_read=1, and M13 drives RVALID/RDATA/RRESP; a read NEVER hangs or returns garbage/zero for a real RDATA | REQ-M13-F01 |
| **assert_m13_response_correlation_1to1_12** | exactly ONE response is produced per accepted request (never dropped, never doubled); the DRIVE_RESP occurs exactly once per REQ_ISSUE | REQ-M13-F01 |
| **assert_m13_wstrb_bit_conserved_13** | **M-A**: the request payload's wstrb[3:0] equals the M11 slave-side WSTRB[3:0] bit-for-bit (no WR/rsv substitution); WSTRB is transported to the clk_sys master unchanged | REQ-M13-F01 |
| **assert_m13_single_outstanding_blocks_second_txn_14** | while a txn is pending (WAIT_RESP/DRIVE_RESP), a second AW/W/AR is NOT accepted (awready/wready/arready=0) | REQ-M13-F01 |
| **assert_m13_epoch_returned_on_response_15** | the response payload's epoch[15:0] equals the pending request's stamped epoch (end-to-end correlation) | REQ-M13-F02 (C-05) |
| **assert_m13_stale_response_dropped_16** | a response whose epoch != the pending request's stamped epoch is dropped (EPOCH_DRAIN/FATAL) and is NEVER driven onto M11's B/R | REQ-M13-F02 (C-05) |
| **assert_m13_aw_w_join_17** | a write command is issued ONLY when both AW and W have been latched (either arrival order); neither alone issues a request | REQ-M13-F01 |
| **assert_m13_no_multibit_2ff_18** | neither the 120-bit request payload nor the 51-bit response payload crosses via raw multi-bit 2FF; both go through the cbb_req_ack_sync bundled-data hold register | REQ-M13-F01 |
| assert_m13_first_fault_payload_hold_until_ack | **C3G H-01.A / C3H F-03** — while `m13_first_fault_valid_o` is high, the payload bundle `{m13_first_fault_code_o, m13_first_fault_reqid_o, m13_first_fault_addr_o, m13_first_fault_syndrome_o}` AND `m13_first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until `m13_first_fault_ack_i`; at most one un-ACKed event outstanding. Verifies an `epoch_handoff_fatal_o` event drives `m13_first_fault_code_o==0x35`, `m13_first_fault_reqid_o==0xF5`, the syndrome carries `{side, old_epoch, new_epoch, stuck_epoch, leg_id}`, and `m13_first_fault_event_epoch_o==current_epoch_sys_i` sampled at capture (F-03, atomic, no back-fill). Record fields in clk_sys; NO additional multi-bit 2FF. Does NOT alter the C3F drain-counter `epoch_drain_count_q[5:0]`/`>=6'd32` logic. | REQ-M13-F03 (C3G H-01.A / C3H F-03) |
| assert_m13_first_fault_escape_independent_of_data_mailbox | **C3H F-07** — with the 120/51 data mailboxes held busy / in EPOCH_DRAIN / in EPOCH_FATAL, an `epoch_handoff_fatal_o` first-fault event still reaches M05 (valid observed + `m13_first_fault_ack_i` returned within the bounded same-domain latency); the first-fault valid/ack handshake shares NO backpressure with the control datapath. | REQ-M13-F03 (C3H F-07) |

### 1.1 Drain-counter invariants (H-02/H-03/M-01 fix)
- **Counter width**: `epoch_drain_count_q` is `[5:0]` (6-bit). Width >= ceil(log2(threshold+1)) = ceil(log2(33)) = 6 bits for threshold 32 — the threshold value is representable and the counter does NOT wrap before reaching it (max 63 >> 32).
- **FATAL entry is bounded and reachable**: the timeout arc uses `epoch_drain_count_q >= 6'd32` (not exact `==`), so EPOCH_FATAL is guaranteed reachable when a mailbox is stuck (no dead/unreachable escape).
- **Clean drain does NOT false-fire**: the EPOCH_DRAIN→EPOCH_OK clean-drain row (mailbox returns to IDLE) is evaluated with PRIORITY over the timeout row; if the mailbox drains cleanly on the same cycle the counter would reach 32, the clean exit wins and `assert_m13_epoch_handoff_drain_timeout_fatal_8` does NOT fire.

## 2. Coverage points
- AW/W-join + issue FSM (ACCEPT/REQ_ISSUE/WAIT_RESP/DRIVE_RESP); AW-before-W and W-before-AW orderings; read (AR) path; is_read=0 (B drive) vs is_read=1 (R drive).
- Request cbb_req_ack_sync FSM (IDLE/REQ/ACK_WAIT/ACK_DEASSERT); response cbb_req_ack_sync FSM (same states); toggle on sticky_event.
- reset_epoch_handoff FSM per side (EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL).
- Cross: EPOCH_DRAIN entry × first-fault tagged with both-side epochs.
- Cross: cold POR while in EPOCH_FATAL -> clears to EPOCH_OK.
- Cross: stale-epoch on the REQUEST direction vs stale-epoch on the RESPONSE direction (both drained).
- Read RDATA return: cover a full read round-trip (AR → M06 → RDATA → response mailbox → M11 R).

## 3. Directed tests
- `m13_write_round_trip`: AW+W -> request mailbox -> M06 -> BRESP -> response mailbox -> M11 B; verify latency + single-outstanding.
- `m13_read_round_trip` (H-A): AR -> request mailbox -> M06/M05 -> RDATA[31:0]+RRESP -> response mailbox -> M11 R; verify RDATA delivered bit-exact to the M11 ctrl master (assert_m13_read_response_returns_rdata_11).
- `m13_aw_w_either_order` (Round C3E): drive W before AW and AW before W; verify a write issues only after both are latched (assert_m13_aw_w_join_17).
- `m13_single_outstanding_blocks_2nd` (Round C3E): issue a txn, then present a second AW/AR before the response returns; verify it is back-pressured until the first B/R completes (assert_m13_single_outstanding_blocks_second_txn_14).
- `m13_wstrb_conserved` (M-A): issue a write with WSTRB=4'b0101; verify the clk_sys master sees WSTRB=4'b0101 (assert_m13_wstrb_bit_conserved_13); verify M05 can DECERR a sub-word write to a status CSR (cross-ref M05).
- `m13_response_correlation` (Round C3E): stream single-outstanding write/read txns; verify exactly one response per request, none dropped/doubled (assert_m13_response_correlation_1to1_12).
- `m13_sticky_event_no_loss`: back-to-back link state changes -> verify all delivered.
- `m13_reset_during_handshake`: reset mid-4-phase (request OR response mailbox) -> verify clean re-arm; both mailboxes drain.
- `m13_epoch_handoff_idle_rollover`: change current_epoch_<side>_i while mailboxes IDLE -> silent local_epoch_q update; no drain.
- `m13_epoch_handoff_mismatch_drain`: stamp req with E0, change local epoch to E1 mid-flight -> verify EPOCH_DRAIN, req NOT forwarded to M06, M11 back-pressured.
- `m13_epoch_returned_on_response` (Round C3E): verify the response epoch equals the request's stamped epoch (assert_m13_epoch_returned_on_response_15).
- `m13_stale_response_dropped` (Round C3E): force a response epoch != pending request epoch -> verify the response is dropped and NO stale B/R beat reaches M11 (assert_m13_stale_response_dropped_16).
- `m13_epoch_handoff_drain_timeout`: hold FSM in EPOCH_DRAIN with a stuck mailbox -> at 32 cycles expect EPOCH_FATAL + epoch_handoff_fatal_o + first-fault.
- `m13_epoch_handoff_fatal_cold_por_exit`: in EPOCH_FATAL, pulse por_n_i low -> EPOCH_OK; warm sw_reset does NOT clear.

## 4. Formal targets
- Prove single-outstanding (§0.3); prove the AW/W-join issues a write only with both beats latched.
- Prove read-data return: for every accepted read, RDATA reaches the M11 R channel (H-A mechanism proof).
- Prove response correlation 1:1 (exactly one response per accepted request; none dropped/doubled).
- Prove WSTRB[3:0] is conserved bit-for-bit across the request mailbox (M-A).
- Prove no raw multi-bit 2FF for either payload (both via the CBB hold register).
- Prove sticky-event no-loss.
- Prove assert_m13_epoch_handoff_mismatch_drains_7 by induction (no stale-epoch req reaches M06; no stale-epoch response reaches M11).
- Prove EPOCH_FATAL is terminal until cold POR.
