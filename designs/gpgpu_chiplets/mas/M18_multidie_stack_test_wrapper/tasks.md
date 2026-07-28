---
title: "M18 multidie_stack_test_wrapper — tasks.md"
module_id: M18
status: complete
revision: "mas-v4-g3-fix-round-c3b-2026-07-12-fpp-clear-fatal-source-pinned-rc14-frame-end-reserved-zero-rc15"
---

# M18 multidie_stack_test_wrapper — tasks.md

## 1. Ports (see MAS.md §1 — Round B adds fpp_framing_fatal_o, fpp_fail_cause_o, fpp_fail_data_o, fpp_clear_fatal_i, por_ni)
## 2. Params: DWR_DIE_COUNT=6, FPP_WIDTH=16, CHAIN_ORDER=[logic,base,data0..data3], FRAME_MAX_BITS=32 (Round B), TX_MAX_BITS=32 (Round B)
## 3. CBB instances: none (project-specific IEEE 1838-like wrapper)
## 4. FSM (see FSM.md — Round B adds FRAMING_ERROR_FATAL to fpp FSM + full 16-bit FPP frame-pattern table in §5)
## 5. RTL: dwr_controller + scm_chain + fpp_16bit (with framing-pattern decoder + FRAMING_ERROR_FATAL) + six_die_chain_order + tsv_bist handoff.
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram. DRAM die interiors are model-only blackbox.
## 7. Files to emit: `rtl/dft/multidie_stack_test_wrapper.sv`; update `rtl/file_list.f`.
## 8. Round B deltas (do NOT revert Round A content)
- fpp FSM gains FRAMING_ERROR_FATAL terminal state (reachable from any fpp state on framing violation).
- Full 16-bit FPP frame-pattern prefix dictionary in FSM.md §5: 0001=SYNC, 0010=DATA, 0100=END (exact), all others = violation.
- New ports: fpp_framing_fatal_o, fpp_fail_cause_o[2:0], fpp_fail_data_o[15:0], fpp_clear_fatal_i, por_ni.
- New params: FRAME_MAX_BITS=32, TX_MAX_BITS=32.
- FRAMING_ERROR_FATAL cleared ONLY by cold-POR or operator-authorized fpp_clear_fatal_i (lifecycle != LOCKED; audit-logged); NOT by warm/sw reset.
- First-fault: only the FIRST violation latches cause + evidence; subsequent violations do NOT overwrite.
## 9. Round C2 deltas (RVC-05 + RVC-09)
- **RVC-05 (FRAMING_ERROR_FATAL two-exit contract)**: the prior "the SOLE exit" wording on the cold-POR row is WITHDRAWN (kept as `>`-quoted record in FSM.md §4). FRAMING_ERROR_FATAL has EXACTLY TWO exits: (1) cold-POR (`por_ni==0` → IDLE, clears fatal + evidence + cause + counter); (2) operator-authorized clear (`fpp_clear_fatal_i` AND lifecycle != LOCKED → IDLE, audit-logged to M05). The §7 invariant "FRAMING_ERROR_FATAL is a terminal sink except cold-POR or authorized operator clear" is unchanged in substance (it was already two-exit); NO "SOLE" wording remains anywhere except inside the `>`-quoted superseded record.
- **RVC-09 (legal zero-data frame is NOT a runt)**: a frame that opens with FRAME_SYNC_PATTERN (prefix 0001) and closes on the next fpp_frame_i falling edge with FRAME_END_PATTERN (exact 16'b0100_000000000000) and frame_bit_count_q==0 is a LEGAL zero-data frame — returns to IDLE cleanly, NO fatal, NO first-fault, NO cause latched. New §4 row "legal zero-data frame"; §5 RUNT_OR_OVERRUN rule updated to carve out this case (RUNT applies only when there is a mid-frame violation); new assertion `assert_m18_legal_zero_data_frame_not_runt_17` + directed test `m18_legal_zero_data_frame`.

## 10. Round C3B deltas (RC-14 + RC-15 — do NOT revert Round B / Round C2 content)
- **RC-14 (`fpp_clear_fatal_i` source pinned to M05 `dft_clear_authorized`)**: the §1 port-table row for `fpp_clear_fatal_i` now names the source explicitly — the bit is sourced from M05's `dft_clear_authorized` CSR pulse, which M05 already AND-gates with `lifecycle_q != LOCKED` before exporting. The bit is only asserted when M05's authorized-clear is valid (operator-authorized, not LOCKED, audit-logged). M18 consumes it as a qualified strobe; M18 does NOT re-check lifecycle (M05 owns that gate). The existing authorized-clear FSM §4 row and `assert_m18_fpp_fatal_authorized_clear_14` are retained (the defensive LOCKED-ignored case is kept in the assertion for glitch-robustness). NO new port, NO new param — this is a source-pinning documentation change only.
- **RC-15 (FRAME_END_PATTERN low-12 reserved-must-be-zero → fatal on non-zero)**: the §5 FPP pattern-table row for FRAME_END_PATTERN now states the reserved-must-be-zero contract explicitly — the exact-match is `fpp_data_i == 16'b0100_000000000000`; ANY non-zero low-12 with prefix 0100 → `M18_FPP_BAD_END` → FRAMING_ERROR_FATAL. The §5 BAD_END rule is updated to explicitly include the prefix-0100-low-12-non-zero case. The §6 mapping table gains a new row; new assertion `assert_m18_frame_end_reserved_zero_18` + directed test `m18_frame_end_reserved_zero`; new formal target. The §4 fpp FSM does NOT need a new state — the BAD_END arc from {DATA_RX, FRAME_RX} already routes prefix-0100-low-12-non-zero to FRAMING_ERROR_FATAL; RC-15 only makes that contract explicit and adds the dedicated assertion/test that exposes the case (the prior BAD_END rule was ambiguous on whether low-12-non-zero was "non-END data" or "END with junk").
- NO change to the FRAMING_ERROR_FATAL two-exit contract (RVC-05), the legal-zero-data carve-out (RVC-09 — which still requires exact FRAME_END_PATTERN, so low-12-non-zero remains fatal), the DWR/SCM/tsv_bist_coord FSMs, ports (beyond the §1 source-pinning note), or params. NO new port.

## 11. C3G H-01.A deltas (do NOT revert prior content)
- New first-fault producer leg bundle to M05 via **LEG_DFT** (scan_clk → clk_sys req/ack):
  `m18_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}`,
  hold-until-ack. Instantiation:
```systemverilog
  // C3H F-03: current_epoch source (scan_clk domain), stamped into first-fault envelope
  .current_epoch_i(current_epoch_i[15:0]),
  // C3G H-01.A: first-fault producer leg (LEG_DFT, scan_clk -> clk_sys req/ack)
  .m18_first_fault_valid_o,
  .m18_first_fault_code_o(m18_first_fault_code_o[7:0]),      // 0x69 DFT_FPP_FRAMING
  .m18_first_fault_reqid_o(m18_first_fault_reqid_o[7:0]),    // 0xF8 dft
  .m18_first_fault_addr_o(m18_first_fault_addr_o[63:0]),     // 0 (non-address test-plane fault)
  .m18_first_fault_syndrome_o(m18_first_fault_syndrome_o[31:0]),  // {fpp_fail_cause_o[2:0], fpp_fail_data_o[15:0], ...}
  // C3H F-01/F-03/F-05: event epoch stamp + hold-until-ack
  .m18_first_fault_event_epoch_o(m18_first_fault_event_epoch_o[15:0]),
  .m18_first_fault_ack_i,
```
- Code owned: `0x69` DFT_FPP_FRAMING (from `fpp_framing_fatal_o`; reqid `0xF8` dft,
  syndrome = `{fpp_fail_cause_o, fpp_fail_data_o}`).
- `fpp_framing_fatal_o` remains the local FATAL control flag; the first-fault
  *record fields* now flow through the bundle. `fpp_fail_cause_o`/`fpp_fail_data_o`
  remain as the Round B evidence outputs and also feed the bundle syndrome.
- New assertion `assert_m18_first_fault_payload_hold_until_ack` (verification.md §1).
