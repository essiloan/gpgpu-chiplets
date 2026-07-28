---
title: "M17 dft_scan_mbist_controller — Verification"
module_id: M17
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-scan-abort-vs-mbist-fail-split"
---

# M17 dft_scan_mbist_controller — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m17_test_reset_scoped_dft_1 | test_reset_n never releases functional logic | REQ-M17-F04 (SYS-073) |
| assert_m17_occ_isolates_functional_2 | OCC isolates functional clocks during shift | REQ-M17-F02 |
| assert_m17_6_partitions_covered_3 | all 6 partitions scanned (excluding frozen cores) | REQ-M17-F02/F05 |
| assert_m17_frozen_core_not_scanned_4 | M08 GPU interior + M15 storage not in scan chains | REQ-M17-F05 (SYS-058) |
| assert_m17_mbist_march_c_5 | MBIST runs March-C + reports pass/fail | REQ-M17-F03 |
| assert_m17_capture_at_speed_6 | at-speed capture on functional clk (not scan_clk) | REQ-M17-F02 |
| assert_m17_scan_abort_clean_exit_7 | `scan_abort_i` in SHIFT\|CAPTURE → ABART_EXIT within ABORT_DRAIN_CYCLES+1 → IDLE; NO FAIL/fault set | REQ-M17-F06 |
| assert_m17_scan_abort_no_fail_status_8 | after scan-abort, `mbist_status_o[FAIL]`==0, `mbist_fail_fatal_o`==0, no first-fault raised to M05 | REQ-M17-F06 |
| assert_m17_mbist_fail_latched_9 | March-C mismatch in COMPARE → MBIST_FAIL_FATAL; `mbist_status_o[FAIL]`=1; `mbist_fail_addr_o`=first mismatch; first-fault to M05 cause=M17_MBIST_FAIL | REQ-M17-F07 |
| assert_m17_mbist_fail_fatal_warm_reset_holds_10 | in MBIST_FAIL_FATAL, pulse rst_ni=0 with por_ni=1 → FAIL latch + addr + mbist_fail_fatal_o unchanged | REQ-M17-F07 |
| assert_m17_mbist_fail_fatal_cold_por_clears_11 | in MBIST_FAIL_FATAL, assert por_ni=0 then re-boot → IDLE; FAIL latch + addr cleared | REQ-M17-F07 |
| assert_m17_mbist_fail_rearm_audited_12 | in MBIST_FAIL_FATAL, assert mbist_start_i → MARCH_C; previous FAIL cleared; audit event emitted to M05 | REQ-M17-F07 |
| assert_m17_scan_abort_mbist_disjoint_13 | `scan_abort_i` asserted during MBIST MARCH_C/RUN/COMPARE has NO effect on mbist FSM (it remains in its current state); likewise, mbist_start_i during scan-abort has NO effect on scan FSM | REQ-M17-F06/F07 |
| assert_m17_mbist_fail_first_addr_only_14 | on multiple March-C mismatches in one run, `mbist_fail_addr_o` latches the FIRST mismatching address only; subsequent mismatches do NOT overwrite | REQ-M17-F07 |
| assert_m17_first_fault_payload_hold_until_ack | **C3G H-01.A** — while `m17_first_fault_valid_o` is high, the payload bundle `{m17_first_fault_code_o, m17_first_fault_reqid_o, m17_first_fault_addr_o, m17_first_fault_syndrome_o}` AND `m17_first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until `m17_first_fault_ack_i` from the LEG_DFT sub-aggregator; at most one un-ACKed event outstanding. Verifies a `mbist_fail_fatal_o` event drives `m17_first_fault_code_o==0x68`, `m17_first_fault_reqid_o==0xF8`, `m17_first_fault_addr_o=={44'h0, mbist_fail_addr_o[19:0]}`, syndrome carries `mbist_status_o`. The record fields cross functional → clk_sys via the LEG_DFT req/ack bundled-data handoff (NO free-running multi-bit 2FF). | REQ-M17-F08 (C3G H-01.A) |
| assert_m17_first_fault_event_epoch_stamped_at_capture | **C3H F-03**: on the fault-detection cycle m17_first_fault_event_epoch_o == current_epoch_i sampled that cycle, not updated while m17_first_fault_valid_o high (atomic, no back-fill) | REQ-M17-F08 |

## 2. Coverage points
- scan FSM (IDLE/SHIFT/CAPTURE/UNLOAD/ABORT_EXIT — Round B adds ABORT_EXIT).
- OCC FSM.
- mbist FSM (IDLE/MARCH_C/RUN/COMPARE/STATUS/MBIST_FAIL_FATAL — Round B adds MBIST_FAIL_FATAL).
- ABORT_DRAIN_CYCLES boundary: `abort_drain_count_q` is a DOWN counter (reload=4, decrement-on-stay), so the ABORT_EXIT→IDLE terminal fires at `==0` (C3L G-C3L-5); cover the counter at 1 (last decrement before terminal) and at 0 (terminal → IDLE).
- mbist_fail_addr_q capture (first mismatch boundary).
- Cross: scan_abort_i × scan-FSM-state (IDLE/SHIFT/CAPTURE/UNLOAD) → honored only in SHIFT/CAPTURE.
- Cross: mbist mismatch × mbist-FSM-state → fires only in COMPARE.

## 3. Directed tests
- `m17_full_scan_chain`: shift pattern → capture → unload → compare.
- `m17_mbist_pass`: known-good SRAM → expect PASS (STATUS path).
- `m17_mbist_detect_fault` (extended Round B): inject stuck-at fault → expect MBIST_FAIL_FATAL + first-fault addr + first-fault to M05 cause=M17_MBIST_FAIL (assert_m17_mbist_fail_latched_9).
- `m17_test_reset_no_functional_effect`: pulse test_reset_n → verify functional logic unchanged.
- `m17_scan_abort_clean_exit` (Round B): start SHIFT, assert scan_abort_i mid-shift → expect ABORT_EXIT within 5 cycles, then IDLE; FAIL=0, no fault (assert_m17_scan_abort_clean_exit_7, assert_m17_scan_abort_no_fail_status_8).
- `m17_scan_abort_in_capture` (Round B): assert scan_abort_i in CAPTURE → expect ABORT_EXIT → IDLE; no FAIL.
- `m17_mbist_fail_fatal_warm_reset_holds` (Round B): drive MBIST to FAIL, then warm reset (rst_ni pulse, por_ni held 1) → FAIL holds (assert_m17_mbist_fail_fatal_warm_reset_holds_10).
- `m17_mbist_fail_fatal_cold_por_clears` (Round B): drive MBIST to FAIL, then cold-POR → IDLE; FAIL cleared (assert_m17_mbist_fail_fatal_cold_por_clears_11).
- `m17_mbist_fail_rearm_audited` (Round B): drive MBIST to FAIL, assert mbist_start_i → MARCH_C; FAIL cleared; audit event emitted (assert_m17_mbist_fail_rearm_audited_12).
- `m17_scan_abort_ignored_in_mbist` (Round B): start MBIST MARCH_C, assert scan_abort_i → mbist FSM unaffected (assert_m17_scan_abort_mbist_disjoint_13).
- `m17_mbist_fail_first_addr_only` (Round B): inject faults at multiple addresses → expect mbist_fail_addr_o = FIRST fault address only (assert_m17_mbist_fail_first_addr_only_14).

## 4. Formal targets
- Prove test_reset_n scoping; prove OCC isolation.
- Prove scan-abort and MBIST-FAIL FSMs are disjoint (no shared state/transition).
- Prove MBIST_FAIL_FATAL is reachable ONLY from COMPARE.
- Prove mbist_fail_addr_q latches only the FIRST mismatch in a run.
