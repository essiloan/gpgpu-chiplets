---
title: "M18 multidie_stack_test_wrapper — Verification"
module_id: M18
status: complete
revision: "mas-v4-g3-fix-round-c3b-2026-07-12-fpp-clear-fatal-source-pinned-rc14-frame-end-reserved-zero-rc15"
---

# M18 multidie_stack_test_wrapper — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m18_chain_order_fixed_1 | chain order = logic → base → data0..3 (no reorder) | REQ-M18-F03 (SYS-058) |
| assert_m18_dwr_wraps_boundary_2 | DWR captures die boundary regs, not functional interior | REQ-M18-F01 (SYS-069) |
| assert_m18_fpp_framing_no_errors_3 | well-formed FPP frame (SYNC→DATA→END with valid prefixes, ≤32 beats) completes cleanly with no violation | REQ-M18-F02 |
| assert_m18_tsv_bist_coordination_4 | TSV-BIST start/done/status handshake with M14/M15 | REQ-M18-F03 |
| assert_m18_scm_serial_control_5 | SCM serial chain operates across 6 dies | REQ-M18-F01 |
| assert_m18_fpp_sync_decodes_6 | FRAME_SYNC_PATTERN (prefix 0001) on rising fpp_frame_i → FRAME_RX; frame_id latched | REQ-M18-F04 |
| assert_m18_fpp_bad_sync_fatal_7 | rising fpp_frame_i with prefix != 0001 → FRAMING_ERROR_FATAL; fpp_fail_cause_o=BAD_SYNC; first-fault raised | REQ-M18-F04 |
| assert_m18_fpp_sync_lost_fatal_8 | fpp_frame_i deasserted mid-frame with fpp_data_i != FRAME_END_PATTERN → FRAMING_ERROR_FATAL; cause=SYNC_LOST | REQ-M18-F04 |
| assert_m18_fpp_overrun_fatal_9 | fpp_frame_i held high past FRAME_MAX_BITS=32 beats without FRAME_END_PATTERN → FRAMING_ERROR_FATAL; cause=RUNT_OR_OVERRUN | REQ-M18-F04 |
| assert_m18_fpp_bad_end_fatal_10 | fpp_frame_i falling edge from DATA_RX with fpp_data_i != FRAME_END_PATTERN (exact) → FRAMING_ERROR_FATAL; cause=BAD_END | REQ-M18-F04 |
| assert_m18_fpp_tx_overrun_fatal_11 | TX path exceeds TX_MAX_BITS=32 beats without end → FRAMING_ERROR_FATAL; cause=TX_OVERRUN | REQ-M18-F04 |
| assert_m18_fpp_fatal_warm_reset_holds_12 | in FRAMING_ERROR_FATAL, pulse rst_ni=0 with por_ni=1 → FATAL flag + evidence + cause unchanged | REQ-M18-F04 |
| assert_m18_fpp_fatal_cold_por_clears_13 | in FRAMING_ERROR_FATAL, assert por_ni=0 then re-boot → IDLE; FATAL flag + evidence cleared | REQ-M18-F04 |
| assert_m18_fpp_fatal_authorized_clear_14 | in FRAMING_ERROR_FATAL with lifecycle != LOCKED, assert fpp_clear_fatal_i → IDLE; cleared; audit event to M05. With lifecycle == LOCKED, fpp_clear_fatal_i is IGNORED. **Round C3B (RC-14): the `fpp_clear_fatal_i` source is pinned — it is sourced from M05's `dft_clear_authorized` CSR pulse, which M05 already AND-gates with `lifecycle_q != LOCKED` before exporting. The bit is only asserted when M05's authorized-clear is valid (operator-authorized, not LOCKED, audit-logged). M18 consumes it as a qualified strobe; M18 does NOT re-check lifecycle (M05 owns that gate). The LOCKED-ignored case therefore never arises at M18 in normal operation — if M05 is LOCKED it simply does not assert `fpp_clear_fatal_i`. The directed test covers the defensive case where the bit is asserted despite LOCKED (e.g. a glitch) and M18 must still honor the FATAL-hold.** | REQ-M18-F04 |
| assert_m18_fpp_undefined_prefix_rejected_15 | any prefix not in {0001, 0010, 0100} (incl. 1000 reserved) at any frame point → FRAMING_ERROR_FATAL | REQ-M18-F04 |
| assert_m18_fpp_fatal_suspends_io_16 | in FRAMING_ERROR_FATAL, fpp_frame_o=0 and fpp_data_o=0; subsequent fpp_frame_i/fpp_data_i transitions do NOT cause state change | REQ-M18-F04 |
| assert_m18_legal_zero_data_frame_not_runt_17 | **RVC-09**: a frame that opens with FRAME_SYNC_PATTERN (prefix 0001) and closes on the next fpp_frame_i falling edge with FRAME_END_PATTERN (exact 16'b0100_000000000000) and frame_bit_count_q==0 returns to IDLE cleanly — NO FRAMING_ERROR_FATAL, NO first-fault, NO cause latched. This arc is explicitly NOT a runt (the RUNT_OR_OVERRUN rule applies only when there is a mid-frame violation). | REQ-M18-F04 |
| assert_m18_frame_end_reserved_zero_18 | **RC-15 (Round C3B)**: FRAME_END_PATTERN's reserved low-12 bits (`fpp_data_i[11:0]`) MUST be 0. The exact-match contract is `fpp_data_i == 16'b0100_000000000000`. Any non-zero value in the low-12 with prefix 0100 (`fpp_data_i[15:12]==4'b0100 && fpp_data_i[11:0]!=12'b0`) at a `fpp_frame_i` falling edge from DATA_RX (or from FRAME_RX in the legal-zero-data arc) → `M18_FPP_BAD_END` → FRAMING_ERROR_FATAL. The low-12 bits are reserved-must-be-zero, NOT a don't-care. The test covers: (a) a single low-12 bit set (e.g. `16'b0100_000000000001`) → FATAL; (b) all-low-12-bits-set (`16'b0100_111111111111`) → FATAL; (c) the exact-zero case (`16'b0100_000000000000`) → clean close (no fatal); (d) the low-12-non-zero case from the FRAME_RX legal-zero-data arc (prefix 0100, count==0, but low-12 non-zero) → STILL FATAL BAD_END (the RVC-09 legal-zero-data carve-out requires the EXACT FRAME_END_PATTERN, including low-12==0). | REQ-M18-F04 (RC-15) |
| assert_m18_first_fault_payload_hold_until_ack | **C3G H-01.A** — while `m18_first_fault_valid_o` is high, the payload bundle `{m18_first_fault_code_o, m18_first_fault_reqid_o, m18_first_fault_addr_o, m18_first_fault_syndrome_o}` AND `m18_first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until `m18_first_fault_ack_i` (the LEG_DFT sub-aggregator ack); at most one un-ACKed event outstanding. Verifies a `fpp_framing_fatal_o` event drives `m18_first_fault_code_o==0x69`, `m18_first_fault_reqid_o==0xF8`, `m18_first_fault_addr_o==0`, and the syndrome carries `{fpp_fail_cause_o[2:0], fpp_fail_data_o[15:0]}`. The record fields cross scan_clk → clk_sys via the LEG_DFT req/ack bundled-data handoff (NO free-running multi-bit 2FF). | REQ-M18-F05 (C3G H-01.A) |
| assert_m18_first_fault_event_epoch_stamped_at_capture | **C3H F-03**: on the fault-detection cycle m18_first_fault_event_epoch_o == current_epoch_i sampled that cycle, not updated while m18_first_fault_valid_o high (atomic, no back-fill) | REQ-M18-F05 |

## 2. Coverage points
- DWR/SCM/tsv_bist_coord FSMs; chain order.
- FPP FSM (IDLE/FRAME_RX/DATA_RX/FRAME_TX/FRAMING_ERROR_FATAL — Round B adds FRAMING_ERROR_FATAL).
- Frame-pattern prefix coverage: all 16 prefixes exercised at each frame position (rising/mid/falling).
- FRAME_MAX_BITS boundary (counter at 31 and at 32).
- Legal zero-data frame boundary (frame_bit_count_q==0 at FRAME_END falling edge — RVC-09).
- FRAME_END_PATTERN low-12 reserved-must-be-zero boundary (RC-15): low-12 == 0 (clean close), low-12 == 1 (fatal), low-12 == 0xFFF (fatal), and several intermediate non-zero values — at each of {falling edge from DATA_RX, falling edge from FRAME_RX (legal-zero-data arc)}.
- TX_MAX_BITS boundary.
- fpp_fail_cause_o all 5 encoded values (0..4).
- fpp_clear_fatal_i × lifecycle (TEST/DEV/LOCKED) cross coverage.

## 3. Directed tests
- `m18_dwr_full_chain`: shift pattern through 6 dies → verify order.
- `m18_fpp_data_roundtrip`: well-formed FPP frame → verify clean completion (no violation).
- `m18_tsv_bist`: trigger TSV-BIST → verify status.
- `m18_fpp_sync_decodes` (Round B): FRAME_SYNC_PATTERN rising → expect FRAME_RX with frame_id latched (assert_m18_fpp_sync_decodes_6).
- `m18_fpp_bad_sync_fatal` (Round B): rising frame with prefix 0011 → expect FRAMING_ERROR_FATAL + cause=BAD_SYNC (assert_m18_fpp_bad_sync_fatal_7).
- `m18_fpp_sync_lost_fatal` (Round B): mid-frame fpp_frame_i deassert with non-END data → expect cause=SYNC_LOST (assert_m18_fpp_sync_lost_fatal_8).
- `m18_fpp_overrun_fatal` (Round B): hold fpp_frame_i high for 33 beats without END → expect cause=RUNT_OR_OVERRUN (assert_m18_fpp_overrun_fatal_9).
- `m18_fpp_bad_end_fatal` (Round B): falling frame from DATA_RX with data != FRAME_END_PATTERN → expect cause=BAD_END (assert_m18_fpp_bad_end_fatal_10).
- `m18_fpp_tx_overrun_fatal` (Round B): drive TX past TX_MAX_BITS → expect cause=TX_OVERRUN (assert_m18_fpp_tx_overrun_fatal_11).
- `m18_fpp_fatal_warm_reset_holds` (Round B): warm reset in FATAL → holds (assert_m18_fpp_fatal_warm_reset_holds_12).
- `m18_fpp_fatal_cold_por_clears` (Round B): cold-POR in FATAL → clears (assert_m18_fpp_fatal_cold_por_clears_13).
- `m18_fpp_fatal_authorized_clear` (Round B): authorized clear in lifecycle=DEV → clears + audit; in LOCKED → ignored (assert_m18_fpp_fatal_authorized_clear_14).
- `m18_fpp_undefined_prefix_rejected` (Round B): exercise all 12 undefined prefixes at frame-open → expect FRAMING_ERROR_FATAL (assert_m18_fpp_undefined_prefix_rejected_15).
- `m18_fpp_fatal_suspends_io` (Round B): in FATAL, toggle fpp_frame_i/fpp_data_i → verify outputs stay idle and FSM stays (assert_m18_fpp_fatal_suspends_io_16).
- `m18_legal_zero_data_frame` (Round C2 — RVC-09): drive FRAME_SYNC_PATTERN on rising fpp_frame_i → immediately drive FRAME_END_PATTERN on the next falling edge (ZERO intervening DATA beats, frame_bit_count_q==0) → expect clean return to IDLE, fpp_framing_fatal_o=0, no first-fault to M05, fpp_fail_cause_o unchanged from reset. Contrast with a runt (early deassert with NON-END data) which DOES raise SYNC_LOST (assert_m18_legal_zero_data_frame_not_runt_17).
- `m18_frame_end_reserved_zero` (Round C3B — RC-15): drive a well-formed frame (SYNC → one DATA beat → falling edge) and on the falling edge present `fpp_data_i` with prefix 0100 but low-12 NON-zero. Cases: (a) `16'b0100_000000000001` (lowest bit set) → expect FRAMING_ERROR_FATAL + cause=BAD_END + first-fault; (b) `16'b0100_111111111111` (all low-12 set) → expect FRAMING_ERROR_FATAL + BAD_END; (c) several intermediate patterns (`16'b0100_000010000000`, `16'b0100_100000000000`, etc.) → all FATAL BAD_END. (d) Repeat from the FRAME_RX legal-zero-data arc (SYNC → immediate falling edge with prefix 0100 but low-12 non-zero) → STILL FATAL BAD_END (the RVC-09 carve-out requires the EXACT FRAME_END_PATTERN; a non-zero low-12 does NOT qualify). (e) Contrast: the exact-zero `16'b0100_000000000000` → clean close (no fatal). (f) Coverage: also verify that a prefix-0100 low-12-non-zero pattern is NOT treated as an undefined-prefix violation (it IS the FRAME_END prefix) — it is specifically a BAD_END (cause=BAD_END, not SYNC_LOST or BAD_SYNC). (assert_m18_frame_end_reserved_zero_18; also exercises assert_m18_fpp_bad_end_fatal_10.)

## 4. Formal targets
- Prove chain order fixed; prove DWR boundary-only capture.
- Prove FRAMING_ERROR_FATAL is reachable from any fpp-FSM state on the listed violations.
- Prove FRAMING_ERROR_FATAL is a terminal sink except for cold-POR or authorized clear (lifecycle-gated).
- Prove only FRAME_SYNC_PATTERN opens a frame (prefix==0001) and only FRAME_END_PATTERN (exact) closes it.
- **RC-15 (Round C3B)**: Prove the FRAME_END closing condition is EXACTLY `fpp_data_i == 16'b0100_000000000000` (prefix 0100 AND low-12 == 0). Prove no value with prefix 0100 and non-zero low-12 closes a frame — all such values are BAD_END → FRAMING_ERROR_FATAL.
