---
title: "M05 system_csr — Verification"
module_id: M05
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-slverr-w1c-survival"
---

# M05 system_csr — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m05_single_outstanding_axilite_1 | at most 1 outstanding W and 1 outstanding R | REQ-M05-F01 |
| assert_m05_w1c_semantics_2 | first-fault registers cleared only on authorized W1C | REQ-M05-F03 |
| assert_m05_irq_masks_correctly_3 | irq_o only asserts when unmasked first-fault/completion/ras_alert is sticky | REQ-M05-F05 (B.4) |
| assert_m05_ro_write_rejected_4 | writes to read-only status CSRs return SLVERR/DECERR | REQ-M05-F02 |
| assert_m05_canonical_name_system_csr_5 | module name is `system_csr` (legacy alias not used) | REQ-M05-F01 (SYS-044) |
| assert_m05_clear_denied_in_locked_6 | FIRST_FAULT_CLEAR write when m04_clear_authorized_i==0 → BRESP=SLVERR + NO state change (C-14) | REQ-M05-F04 |
| assert_m05_clear_accepted_when_authorized_7 | FIRST_FAULT_CLEAR write when m04_clear_authorized_i==1 → BRESP=OKAY + sticky cleared (C-14) | REQ-M05-F04 |
| assert_m05_irq_level_held_8 | irq_o is level-held while irq_pending; does NOT self-deassert (B.4) | REQ-M05-F05 |
| assert_m05_irq_equation_9 | irq_o == IRQ_MASK[0] AND (completion_pending OR first_fault_valid OR ras_alert_pending) (B.4) | REQ-M05-F05 |
| assert_m05_ro_write_slverr_10 | write to a RO field → BRESP=SLVERR; the addressed register's bits UNCHANGED (Round B) | REQ-M05-F06 |
| assert_m05_lifecycle_gated_w1c_slverr_11 | W1C write-1 to a lifecycle-gated sticky bit while lifecycle==LOCKED → BRESP=SLVERR; bit UNCHANGED (Round B) | REQ-M05-F06 |
| assert_m05_aperture_denied_slverr_12 | write to a register not granted by m04_aperture_policy_o → BRESP=SLVERR; register UNCHANGED (Round B) | REQ-M05-F06 |
| assert_m05_decode_fail_decerr_13 | write to an address that decodes to no register → BRESP=DECERR (NOT SLVERR); m05_status.DECERR_LAST latched; no register touched (Round B) | REQ-M05-F06 |
| assert_m05_w1c_survival_cross_register_14 | inject W1C sticky bit set in register A; then issue a SLVERR-denied write to register B; verify A's sticky bit is still set (Round B) | REQ-M05-F07 |
| assert_m05_w1c_survival_vs_decerr_15 | inject W1C sticky bit set in register A; then issue a DECERR decode-fail write to a bad address; verify A's sticky bit is still set (Round B) | REQ-M05-F07 |
| assert_m05_slverr_decerr_first_fault_16 | raise two distinct SLVERR/DECERR events; verify only the FIRST is latched in m05_status.SLVERR_LAST/DECERR_LAST (Round B) | REQ-M05-F06 |
| assert_m05_single_register_per_beat_17 | each W-channel beat resolves to at most one register; no broadcast/multicast writeback (Round B) | REQ-M05-F07 |

## 2. Coverage points
- AXI-Lite FSM (IDLE/W_DATA/W_RESP/R_RESP).
- CSR read/write toggle on all 32+ registers.
- IRQ expression coverage (all 3 source OR-terms + mask).
- FIRST_FAULT_CLEAR accept/deny cross coverage (clear_authorized × write).
- **Round B:** denied-condition cross coverage (D1 × D2 × D3 × D4 × decode_fail) × {each register class}.
- **Round B:** W1C survival — sticky-bit-set × {SLVERR on other register, DECERR on bad address}.

## 3. Directed tests
- `m05_first_fault_w1c_authorized`: inject first-fault + clear_authorized=1 → W1C → verify cleared (assert_m05_clear_accepted_when_authorized_7).
- `m05_first_fault_w1c_denied`: inject first-fault + clear_authorized=0 (LOCKED) → W1C → expect SLVERR + state retained (assert_m05_clear_denied_in_locked_6).
- `m05_irq_masking`: mask + inject first-fault → verify irq_o stays low (assert_m05_irq_masks_correctly_3).
- `m05_irq_level_held`: unmask + inject first-fault → verify irq_o held high until authorized clear (assert_m05_irq_level_held_8).
- `m05_irq_completion_source`: unmask + drive a completion_event via the M08→M05 mailbox (launch_accept → completion_event → BUFFER_OWNERSHIP=RESULT_READY, COMPLETION_VALID=1; no first-fault) → verify irq_o asserts; then host ACK → irq_o deasserts (RB-02/RB-03 Round C3A).
- `m05_irq_ras_source`: unmask + raise m08_ras_alert_pending_i → verify irq_o asserts (B.4 equation).
- `m05_ro_write`: write to status CSR → expect SLVERR.
- `m05_ro_write_slverr_unchanged` (Round B): write to a RO field → verify BRESP=SLVERR AND every bit of that register UNCHANGED (assert_m05_ro_write_slverr_10).
- `m05_lifecycle_gated_w1c_locked` (Round B): in LOCKED, W1C write-1 to a lifecycle-gated sticky bit → SLVERR + bit UNCHANGED (assert_m05_lifecycle_gated_w1c_slverr_11).
- `m05_aperture_denied_slverr` (Round B): configure m04_aperture_policy_o to deny register R; write R → SLVERR + R UNCHANGED (assert_m05_aperture_denied_slverr_12).
- `m05_decode_fail_decerr` (Round B): write to an unmapped offset → BRESP=DECERR (NOT SLVERR); m05_status.DECERR_LAST latched; no register changed (assert_m05_decode_fail_decerr_13).
- `m05_w1c_survival_cross_register` (Round B): set a sticky W1C bit in first_fault_window; then issue a SLVERR-denied write to status_window; verify the first_fault sticky bit is still set (assert_m05_w1c_survival_cross_register_14).
- `m05_w1c_survival_vs_decerr` (Round B): set a sticky W1C bit; issue a DECERR to a bad address; verify the sticky bit survives (assert_m05_w1c_survival_vs_decerr_15).
- `m05_slverr_decerr_first_fault` (Round B): raise SLVERR (D2) then SLVERR (D4) then DECERR; verify SLVERR_LAST=D2 (first) and DECERR_LAST set only by the DECERR (assert_m05_slverr_decerr_first_fault_16).
- `m05_single_register_per_beat` (Round B): write a pattern that, if broadcast, would corrupt multiple registers; verify only the addressed register changes (assert_m05_single_register_per_beat_17).

## 4. Formal targets
- Prove single-outstanding AXI-Lite invariant.
- Prove authorized-clear: state change IMPLIES m04_clear_authorized_i was 1 on the write cycle.
- Prove SLVERR-denied: NOT m04_clear_authorized_i IMPLIES BRESP==SLVERR AND state unchanged.
- Prove irq equation matches the generatable form for all input combinations (B.4).
- **Round B:** prove per-register atomicity — for any two registers A ≠ B, a write to A cannot change B's bits.
- **Round B:** prove denied/decode_fail paths leave ALL registers' W1C sticky bits unchanged.
