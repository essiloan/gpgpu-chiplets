---
title: "M05 system_csr — FSM"
module_id: M05
status: complete
revision: "mas-v3-g3-round-c2-2026-07-12-rvd02-rvd03-rvd04"
---

# M05 system_csr — FSM

## 1. State encoding (AXI-Lite slave FSM; minimal)

| State | Encoding | Meaning |
|---|---|---|
| IDLE | 2'b00 | waiting for AW or AR |
| W_DATA | 2'b01 | AW accepted, waiting for W |
| W_RESP | 2'b10 | W accepted, emitting B |
| R_RESP | 2'b11 | AR accepted, emitting R |

## 2. Transition table

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | s_aw_valid_i | W_DATA | capture s_aw_addr |
| IDLE | s_ar_valid_i | R_RESP | read-decode addr |
| W_DATA | s_w_valid_i | W_RESP | write-decode + W1C check (see §3 for FIRST_FAULT_CLEAR) |
| W_RESP | s_b_ready_i | IDLE | emit BRESP (OKAY or SLVERR per §3) |
| R_RESP | s_r_ready_i | IDLE | emit RRESP + RDATA |

## 3. FIRST_FAULT_CLEAR write-decode (C-14; Round C2 RVD-02/RVD-04)

When write-decode targets FIRST_FAULT_CLEAR.clear:

```
first_fault_clear_req_internal = 1'b1;       // 1-cycle M05 write-decode strobe (NOT RDL output — see §7)
if (m04_clear_authorized_i) begin
    // ACCEPTED: emit first_fault_clear_req_o (1-cycle); clear sticky first-fault state; audit; BRESP=OKAY
    first_fault_clear_req_o <= 1'b1;          // 1-cycle (gated by clear_authorized — §7.2)
    bresp <= 2'b00;                           // OKAY
end else begin
    // DENIED (e.g., LOCKED): NO state change, NO first_fault_clear_req_o pulse,
    // audit "clear_denied", BRESP=SLVERR (2'b10 — frozen AXI-Lite encoding per §6)
    first_fault_clear_req_o <= 1'b0;
    bresp <= 2'b10;                           // SLVERR (NOT 2'b11 — RVD-04 freeze)
end
```

This is the SOLE write-decode path that clears first-fault; no other write can affect sticky first-fault state.

## 4. Invariants
- Single outstanding per W and R (AXI-Lite).
- W1C semantics on first-fault registers; write-decode rejects RO fields with SLVERR (2'b10) / DECERR (2'b11) per §6.
- **Round C3E M-A**: the "sub-word write to a status/RO CSR → DECERR" rule (MAS §4) is enforceable on HIPI/JTAG control writes because `s_w_strb_i[3:0]` now carries the true byte-lane mask end-to-end — M13's request mailbox transports WSTRB[3:0] bit-for-bit (the withdrawn 107-bit packed word dropped it). M05 uses `s_w_strb_i` in the write-decode as it always has; no M05 logic change is required, only the upstream transport gap is closed. M05 did NOT consume the removed legacy 2-bit `reset_epoch_o` (L-B) — no M05 port change.
- IRQ assertion is monotonic with unmasked first-fault (level-held per MAS §3; completion source gated by BUFFER_OWNERSHIP==RESULT_READY per RVD-03).
- `first_fault_clear_req_internal` is ALWAYS generated on a write to FIRST_FAULT_CLEAR.clear; the QUALIFIER `m04_clear_authorized_i` decides accept vs. SLVERR-denied. The external `first_fault_clear_req_o` pulse is emitted ONLY on the accept branch.

## 5. SLVERR / W1C-survival write-decode (Round B — REQ-M05-F06/F07; Round C2 RVD-04 encoding freeze)

The §3 FIRST_FAULT_CLEAR write-decode is unchanged except for the RVD-04
encoding correction (SLVERR=2'b10, DECERR=2'b11). Round B extends the
write-decode to ALL W-channel writes with a uniform response model:

**Round C2 (RVD-04) — frozen AXI-Lite RESP encoding used below:**
- OKAY = 2'b00 (accept)
- EXOKAY = 2'b01 (reserved; not used by M05)
- SLVERR = 2'b10 (denied — register exists but write refused)
- DECERR = 2'b11 (decode_fail — no such register)

```
// On W_DATA -> W_RESP transition (per AXI-Lite beat):
reg_select = one-hot decode of s_aw_addr_i into the M05 aperture;

if (reg_select == NONE) begin
    // decode_fail: no such register
    bresp       <= 2'b11;                    // DECERR (frozen encoding)
    m05_status.DECERR_LAST <= offset;        // first-fault-style
    // NO register writeback considered
end else begin
    R = selected register;
    denied = (R == FIRST_FAULT_CLEAR && first_fault_clear_req_internal && !m04_clear_authorized_i)  // D1 (§3)
          || (R_field_is_RO && writes_to_RO_field)                                         // D2
          || (R_has_lifecycle_gated_W1C && lifecycle==LOCKED)                              // D3
          || (!aperture_policy_grants(R, m04_aperture_policy_o))                           // D4
          ;
    if (denied) begin
        bresp <= 2'b10;                      // SLVERR (frozen encoding — NOT 2'b11)
        m05_status.SLVERR_LAST[D-code] <= 1; // first-fault-style
        // R_q UNCHANGED — writeback suppressed
    end else begin
        bresp <= 2'b00;                      // OKAY
        R_q <= apply_W1C_or_RW(R_q, s_w_data_i, s_w_strb_i);
    end
end
// No other register R' is touched in any branch — per-register atomicity (REQ-M05-F07).
```

> RVD-04 (2026-07-12) withdrawal note: the Round A §3 `bresp <= 2'b11` for the
> SLVERR-denied branch is SUPERSEDED by `bresp <= 2'b10`. SLVERR and DECERR
> have DISTINCT encodings in M05.

**Round B invariants added (REQ-M05-F06/F07):**
- Each W-channel beat resolves to AT MOST ONE register; there is no broadcast.
- On `denied`: target register `R_q` UNCHANGED; ALL other registers UNCHANGED (they were never considered).
- On `decode_fail`: ALL registers UNCHANGED.
- Sticky first-fault bits in any register survive SLVERR/DECERR on any register (including the denied register itself — a denied clear leaves the sticky bit set per §2).
- `SLVERR_LAST` and `DECERR_LAST` in `m05_status` are first-fault-style: only the FIRST event per cold-POR epoch is latched; subsequent events do NOT overwrite.

## 6. Per-rule REQ / assertion / directed-test mapping (Round B + Round C2)

| Rule | REQ | Assertion ID | Directed test |
|---|---|---|---|
| D1 (LOCKED clear-denied) → SLVERR + unchanged | REQ-M05-F04 (Round A) / F06 | assert_m05_clear_denied_in_locked_6 (Round A) | m05_first_fault_w1c_denied (Round A) |
| D2 (RO field write) → SLVERR + unchanged | REQ-M05-F06 | assert_m05_ro_write_slverr_10 | m05_ro_write_slverr_unchanged |
| D3 (lifecycle-gated W1C in LOCKED) → SLVERR + unchanged | REQ-M05-F06 | assert_m05_lifecycle_gated_w1c_slverr_11 | m05_lifecycle_gated_w1c_locked |
| D4 (aperture not granted) → SLVERR + unchanged | REQ-M05-F06 | assert_m05_aperture_denied_slverr_12 | m05_aperture_denied_slverr |
| decode_fail → DECERR (NOT SLVERR) | REQ-M05-F06 | assert_m05_decode_fail_decerr_13 | m05_decode_fail_decerr |
| SLVERR on reg R does NOT corrupt reg R' W1C | REQ-M05-F07 | assert_m05_w1c_survival_cross_register_14 | m05_w1c_survival_cross_register |
| DECERR on reg R does NOT corrupt reg R' W1C | REQ-M05-F07 | assert_m05_w1c_survival_vs_decerr_15 | m05_w1c_survival_vs_decerr |
| SLVERR_LAST / DECERR_LAST are first-fault (no overwrite) | REQ-M05-F06 | assert_m05_slverr_decerr_first_fault_16 | m05_slverr_decerr_first_fault |
| Single-register-per-beat (no broadcast) | REQ-M05-F07 | assert_m05_single_register_per_beat_17 | m05_single_register_per_beat |
| **Round C2 (RVD-04)** SLVERR encodes 2'b10 (not 2'b11) on ALL denied writes | REQ-M05-F08 | assert_m05_slverr_encoding_2b10_18 | m05_slverr_encoding_2b10 |
| **Round C2 (RVD-04)** DECERR encodes 2'b11 (distinct from SLVERR) | REQ-M05-F08 | assert_m05_decerr_encoding_2b11_19 | m05_decerr_encoding_2b11 |
| **Round C2 (RVD-03)** IRQ completion source gated by BUFFER_OWNERSHIP==2'b10 | REQ-M05-F10 | assert_m05_irq_completion_gated_by_result_ready_20 | m05_irq_completion_gated_by_result_ready |
| **Round C2 (RVD-02) + C3A (RB-01)** WITHDRAWN: ~~doorbell_commit_req_o exactly 1 cycle~~ (doorbell now M08-internal `doorbell_commit_pulse`; M05 not in doorbell path) | REQ-M05-F09 | ~~assert_m05_doorbell_commit_req_one_cycle_21~~ (withdrawn) | ~~m05_doorbell_commit_req_one_cycle~~ (withdrawn) |
| **Round C2 (RVD-02)** first_fault_clear_req_o gated by clear_authorized | REQ-M05-F09 | assert_m05_first_fault_clear_req_gated_by_authorized_22 | m05_first_fault_clear_req_gated_by_authorized |
| **Round C3A (RB-08)** first-fault set-dominates-clear (new fault + clear same cycle -> new fault wins, BRESP OKAY) | REQ-M05-F09 | assert_m05_first_fault_set_dominates_clear_23 | m05_first_fault_set_dominates_clear |
| **Round C3A (RB-03)** BUFFER_OWNERSHIP writer is M05 ownership FSM (sole HW writer) | REQ-M05-F10 | assert_m05_buffer_ownership_writer_is_m05_fsm_24 | m05_buffer_ownership_writer_is_m05_fsm |
| **Round C3A (RB-02)** completion source fires only at RESULT_READY; host ACK deasserts IRQ | REQ-M05-F10 | assert_m05_host_ack_deasserts_completion_irq_25 | m05_host_ack_deasserts_completion_irq |
| **Round C3A (RB-05)** M08->M05 completion mailbox is req/ack (NO multi-bit 2FF) | REQ-M05-F11 | assert_m05_completion_mailbox_no_multibit_2ff_26 | m05_completion_mailbox_no_multibit_2ff |

## 7. Pulse-decode output (RVD-02 Round C2 + RB-01 Round C3A 2026-07-12)

M05 produces ONE 1-cycle pulse output (`first_fault_clear_req_o`) by write-decode
— NOT by RDL. RDL defines ONLY the write-pulse FIELDS (`DOORBELL.commit`,
`FIRST_FAULT_CLEAR.clear`, `COMPLETION_ACK.commit`); the strobe below is derived
from the accepted-write strobe produced by M07 `axil_ctrl_fabric` when an
AXI-Lite W-beat is accepted at M05's slave port.

> **Round C3A withdrawal — `doorbell_commit_req_o` / §7.1:** the C2 §7.1 M05
> doorbell pulse is **WITHDRAWN**. The doorbell is now M08-internal
> (`doorbell_commit_pulse`, M08's own write-decode of DOORBELL.commit on M08's
> launch_shadow slave port — RB-01). M05 no longer accepts the DOORBELL write,
> generates no doorbell pulse, returns no doorbell BRESP. The §7.1 equation and
> `assert_m05_doorbell_commit_req_one_cycle_21` are retained ONLY in this
> provenance block; NOT live.

### 7.2 first_fault_clear_req_o (M05-internal clear strobe)

```
first_fault_clear_req_o <=
    (accepted_write_strobe_q
     AND (s_aw_addr_i == COMPLETION_FIRST_FAULT_CLEAR_OFFSET)
     AND s_w_data_i[0]
     AND m04_clear_authorized_i)        // AND-gated with M04 qualifier
```

Drives the §2 sticky-state clear. NEVER emitted in LOCKED state (the
`m04_clear_authorized_i` gate drops it, and §3 returns SLVERR=2'b10 instead).
**Set-dominates-clear (RB-08):** if a new first-fault source asserts the same
cycle as `accept_clear`, the new fault's set wins and is captured as the fresh
FIRST_FAULT record that cycle; the OLD record is retired as authorized; BRESP
stays OKAY. No first fault is ever lost.

## 8. BUFFER_OWNERSHIP ownership FSM (RB-02/RB-03 Round C3A 2026-07-12)

M05 is the SOLE HW writer of `BUFFER_OWNERSHIP[1:0]` (`sw=r; hw=rw`) via this
internal ownership FSM (named writer — closes RB-03). Inputs are the M08→M05
completion mailbox events (req/ack, clk_gpgpu→clk_sys — see MAS §11) and the
host COMPLETION_ACK write-pulse.

| State (encoding) | Event | Next | Action |
|---|---|---|---|
| HOST_OWNED (2'b00) | `m08_launch_accept_req_i` (launch_accept_event consumed) | DEVICE_OWNED (2'b01) | store active launch_sequence; ack M08 (`m08_launch_accept_ack_o`) |
| DEVICE_OWNED (2'b01) | `m08_completion_req_i` (completion_event consumed) | RESULT_READY (2'b10) | write COMPLETION_SEQUENCE/CODE/INST_CNT_0/1/CYCLE_CNT (hw we); set COMPLETION_VALID=1 (latched); ack M08 (`m08_completion_ack_o`) |
| RESULT_READY (2'b10) | host writes COMPLETION_ACK.commit=1 (accepted) | HOST_OWNED (2'b00) | clear COMPLETION_VALID=0; deassert completion IRQ source |
| RESULT_READY (2'b10) | host writes COMPLETION_ACK.commit=1 while NOT RESULT_READY | RESULT_READY (hold) | reject: SLVERR=2'b10, no transition (ACK only valid in RESULT_READY) |
| any | cold-POR | HOST_OWNED | COMPLETION_VALID=0; mailbox flushed |

Invariants:
- COMPLETION_ACK (@0x40002040, `sw=w`) is accepted (OKAY) ONLY in RESULT_READY;
  in any other state → SLVERR, no transition. Not lifecycle-gated (ownership
  handback is a normal op, not a security event).
- RESULT_BYTES is NOT touched by this FSM (`sw=rw`, host-managed — no HW source).
- IRQ completion source = `COMPLETION_VALID && (BUFFER_OWNERSHIP==RESULT_READY)`
  (MAS §3); fires on RESULT_READY entry, deasserts on host ACK→HOST_OWNED.
- **C3C M-03 clock split:** `launch_accept` is a clk_sys SAME-DOMAIN event (NO
  2FF sync); only `completion` crosses clk_gpgpu->clk_sys via the req/ack mailbox.
- The completion mailbox is req/ack pulse-stretch (NO multi-bit 2FF): M08 holds the
  multi-bit payload stable while req is high; M05 samples in clk_sys and acks.
- **C3C M-03 second-event / hold-until-ack / no-overwrite:** at most ONE un-ACKed
  event per class; M08 MUST NOT assert a second `*_req` with new payload until the
  prior `*_ack`; payload is held stable from req-assert until ack; a busy mailbox
  MUST NOT overwrite the pending payload; enforced by the BUFFER_OWNERSHIP
  single-launch-in-flight invariant (see MAS §11).

New bindable assertions (C3C M-03) — see MAS §11.2:
- `assert_m05_mailbox_no_second_req_before_ack` (per class)
- `assert_m05_mailbox_payload_hold_until_ack` (per class)
- `assert_m08_single_launch_in_flight` (producer-side; cross-referenced in M08 verification)
