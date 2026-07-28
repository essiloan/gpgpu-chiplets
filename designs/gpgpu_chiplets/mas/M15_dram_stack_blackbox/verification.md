---
title: "M15 dram_stack_blackbox — Verification"
module_id: M15
status: complete
model_only: true
revision: "mas-v5-g3-fix-round-c3b-2026-07-12-refresh-phase-a-model-rc10-collision-slVERR-both-dirs-rc13"
---

# M15 dram_stack_blackbox — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m15_timing_model_consistent_1 | row-hit ~4c / row-miss ~48c / refresh 32c per model. **Round C3B (RC-10): the 32c refresh duration (`tRFC`) is a Phase-A abstract busy-model placeholder for the behavioral model — real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate); do NOT close analog retention on the 32c figure.** | REQ-M15-F04 (SYS-062) |
| assert_m15_bist_runs_on_init_2 | BISR March-C runs on mem_init; reports to M14 | REQ-M15-F03 (SYS-058) |
| assert_m15_bist_fail_reflected_3 | BIST FAIL path latches fail_code in bist_repair_status; M14 dram_init transitions to BIST_FAIL | REQ-M15-F03 |
| assert_m15_4_dies_concert_4 | 4 data dies act on same cmd/bank/row → 1024-bit beat | REQ-M15-F01 (SYS-024) |
| assert_m15_model_not_synth_5 | blackbox NOT synthesized (synthesis skip / `ifndef SYNTHESIS) | REQ-M15-F01 |
| assert_m15_wr_rsp_by_tag_6 | wr_rsp_valid asserts with wr_rsp_tag matching the original cmd_tag once durable | REQ-M15-F05 (SYS-024) |
| assert_m15_wr_rsp_uce_poison_7 | UCE on write → wr_rsp_poison=1 + wr_rsp_code=SLVERR | REQ-M15-F05 |
| assert_m15_illegal_cmd_decerr_8 | illegal opcode/layer/bank-group → DECERR on rresp (read) or wr_rsp_code (write); no silent drop. **Round C3B (RC-13): DECERR (2'b11) is RESERVED for decode-miss ONLY (bad opcode / bad layer / bad bank-group). Refresh-collision is NOT a decode-miss and MUST NOT return DECERR — see assert_m15_refresh_collision_decerr_9 (both directions SLVERR+poison).** | REQ-M15-F06 (SYS-030) |
| assert_m15_refresh_collision_decerr_9 | write colliding with refresh → wr_rsp_code=SLVERR + wr_rsp_poison=1; read colliding → rresp=SLVERR + rpoison=1. **Round C2 (RVC-10): detection is at cmd issue (refresh cmd issued into an open-row bank), NOT via the resp channel — the prior "collision reported via resp channel" wording is withdrawn (see FSM.md §2 superseded-record block).** **Round C3B (RC-13): the Round C2 write=DECERR / read=SLVERR asymmetry is WITHDRAWN — BOTH directions now return SLVERR+poison. DECERR (2'b11) is reserved for decode-miss ONLY (see assert_m15_illegal_cmd_decerr_8). The assertion ID `..._decerr_9` is RETAINED for continuity (do not renumber) but its body now checks SLVERR+poison in BOTH directions. The `>`-quoted superseded record in FSM.md §2 preserves the prior DECERR write-side wording for audit.** | REQ-M15-F06 |
| assert_m15_refresh_collide_detect_at_cmd_issue_13 | **RVC-10**: the REFRESH_COLLIDE transition is flagged on the cycle the REFRESH cmd is ISSUED into a bank with an open row (READ_WRITE state) — the M15 model observes the cmd opcode + bank state at issue and transitions that cycle, BEFORE any resp-channel feedback. The three aspects are disjoint and separately observable: (a) detection at issue (FSM leaves READ_WRITE on the refresh-cmd cycle, not on a later resp-cycle); (b) wait condition = REFRESH_COLLIDE held for exactly tRFC (32 cycles — Phase-A abstract busy-model placeholder per RC-10); (c) response action per direction (RC-13 symmetric): **colliding WRITE → `wr_rsp_code=SLVERR + wr_rsp_poison=1`** (M14 first-fault via wr_rsp_poison); **colliding READ → `rresp=SLVERR + rpoison=1`** (M14 first-fault via rpoison). After tRFC the bank returns to IDLE (re-armed). | REQ-M15-F06 (RVC-10, RC-13) |
| assert_m15_ecc_status_16b_10 | ecc_status is 16 bits (8 slices × 2-bit {clean,CE,UCE,reserved}); consistent with M14 ECC polynomial | REQ-M15-F05 (H-03) |
| assert_m15_thermal_40b_11 | thermal is 40 bits (5 dies × 8-bit signed °C); die map matches manifest | REQ-M15-F05 (M-01) |
| assert_m15_no_silent_drop_12 | no completion arc (DURABLE or FAULT) is skipped — every absorbed WRITE eventually produces a wr_rsp_valid | REQ-M15-F05/F06 |

## 2. Coverage points
- behavioral timing model (sim only); NOT in coverage denominator.
- storage_model FSM × 64 banks (cover IDLE/ACTIVATE/READ_WRITE/PRECHARGE/REFRESH/REFRESH_COLLIDE/ILLEGAL).
- write_completion_model FSM × 8 entries (cover WR_PEND/ECC_CHECK/REFRESH_CHK/DURABLE/FAULT).
- bist_model FSM (cover IDLE/RUN/DONE/FAIL).

## 3. Directed tests
- `m15_row_activate_read_precharge`: verify tRCD/tRL/tRP.
- `m15_refresh_during_active`: refresh during open row → verify refresh waits.
- `m15_bist_on_init_pass`: mem_init → verify BISR runs + DONE repair status.
- `m15_bist_on_init_fail`: inject unrecoverable row → verify FAIL + bist_repair_status fail_code + M14 dram_init → BIST_FAIL.
- `m15_write_completion_okay`: WRITE → verify wr_rsp_valid with matching tag + OKAY.
- `m15_write_completion_uce`: inject UCE on write → verify wr_rsp_poison + SLVERR.
- `m15_illegal_cmd`: drive illegal opcode → verify DECERR + no silent drop.
- `m15_refresh_collision_write`: WRITE during refresh → verify **SLVERR (2'b10) + wr_rsp_poison** (RC-13: was DECERR+poison in Round C2; now SLVERR+poison to match the read-direction; DECERR reserved for decode-miss ONLY).
- `m15_refresh_collision_read`: READ during refresh → verify SLVERR + rpoison.
- `m15_refresh_collision_symmetric_both_dirs` (Round C3B — RC-13): drive a refresh-collision with a WRITE then separately with a READ on the same bank; verify BOTH return SLVERR (2'b10) + poison (`wr_rsp_poison=1` for the write, `rpoison=1` for the read). Specifically verify the write-collision does NOT return DECERR (2'b11) — the prior Round C2 asymmetry is closed. Separately, drive an illegal-cmd decode-miss on the same bank → verify THAT returns DECERR (DECERR is still reachable for decode-miss; it is reserved for that case ONLY). The directed test therefore exercises both resp codes and proves the RC-13 reservation contract: SLVERR for refresh-collision (both dirs); DECERR for decode-miss ONLY. (assert_m15_refresh_collision_decerr_9; assert_m15_illegal_cmd_decerr_8.)
- `m15_refresh_collide_detect_wait_respond` (Round C2 — RVC-10; Round C3B — RC-13 symmetric SLVERR): three-part directed test exercising the disjoint aspects: (a) **Detection at cmd issue** — open a row (ACTIVATE → READ_WRITE), then issue a REFRESH cmd to the SAME bank while the row is open; expect the FSM to transition READ_WRITE → REFRESH_COLLIDE on the SAME cycle the refresh cmd is issued (monitor cmd_opcode + bank_state at issue; verify NO dependence on resp-channel feedback — gate the resp-channel inputs and confirm the transition still fires). (b) **Wait condition** — once in REFRESH_COLLIDE, hold for exactly tRFC=32 cycles (Phase-A abstract busy-model placeholder per RC-10; real tRFC owned by OI-MEM-006); verify new cmds to this bank are stalled during the window; verify no early IDLE return at cycle <32. (c) **Response action per direction (RC-13 symmetric SLVERR+poison for BOTH)** — (c-write) repeat with a colliding WRITE: verify `wr_rsp_code=SLVERR + wr_rsp_poison=1` emitted through the write_completion_model path and M14 first-fault is raised via wr_rsp_poison (NOT DECERR — the Round C2 write=DECERR asymmetry is withdrawn); (c-read) repeat with a colliding READ: verify `rresp=SLVERR + rpoison=1` emitted through the read-retire path and M14 first-fault raised via rpoison. After tRFC, verify IDLE re-arm. (assert_m15_refresh_collide_detect_at_cmd_issue_13.)
- `m15_ecc_status_slice_walk`: walk each slice through {clean, CE, UCE} → verify ecc_status encoding.
- `m15_thermal_die_walk`: drive each of 5 dies past 85 °C / 95 °C → verify thermal field encoding.

## 4. Formal targets: none (model-only; not synthesized).
