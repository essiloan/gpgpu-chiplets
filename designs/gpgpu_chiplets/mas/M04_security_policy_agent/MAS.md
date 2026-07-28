---
title: "M04 security_policy_agent — MAS"
module_id: M04
module_name: security_policy_agent
clock_domain: clk_sys
status: complete
revision: "mas-v4-g3-round-c3f-2026-07-13-h01-first-fault-payload-leg"
parent_authority: "../../arch_spec/SYS/security_threat_model.md, ../../arch_spec/SYS/boot_lifecycle_security.md"
note: "Round B is additive on top of Round A §2 (clear_authorized predicate) — that section is NOT modified. Round B adds fail-secure handling for the undefined strap value 2'b11."
---

# M04 security_policy_agent — MAS

Modeled security policy: reads lifecycle straps + CSR, computes auth-result (TEST/DEV/LOCKED), enforces static aperture firewall policy interface to M10/M14, and exports the `clear_authorized` qualifier that M05 uses to gate first-fault clear. NOT a Root of Trust (OI-SEC-001 product-level gate).

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | |
| lifecycle_strap_i[1:0] | in | 2 | clk_sys | rst_sys_n | top pad | TEST/DEV/LOCKED |
| csr_lifecycle_unlock_i | in | 1 | clk_sys | rst_sys_n | M05 CSR | auth-result injection unlock |
| csr_aperture_policy_i[7:0] | in | 8 | clk_sys | rst_sys_n | M05 CSR | static aperture bitmap |
| csr_debug_policy_grant_i | in | 1 | clk_sys | rst_sys_n | M05 status_window.DEBUG_POLICY[0] | debug-policy grant bit (latched) |
| m10_firewall_check_i | in | 32 | clk_sys | rst_sys_n | M10 | per-transaction aperture check (addr+id+prot) |
| m14_firewall_check_i | in | 32 | clk_sys | rst_sys_n | M14 | DRAM aperture check |
| current_epoch_i[15:0] | in | 16 | clk_sys | rst_sys_n | M02 epoch bus | **C3H F-03** clk_sys current_epoch (same domain as the aggregator; no sync). M04 stamps this into `m04_first_fault_event_epoch_o` at fault detection so the M05 aggregator can age/drop a cross-reset-boundary event. |
| lifecycle_o[1:0] | out | 2 | clk_sys | rst_sys_n | to M03, M06, M16 | TEST/DEV/LOCKED |
| auth_result_o | out | 1 | clk_sys | rst_sys_n | to M03 | modeled auth ok |
| firewall_decision_o[1:0] | out | 2 | clk_sys | rst_sys_n | to M10, M14 | allow/deny/DECERR |
| first_fault_o | out | 1 | clk_sys | rst_sys_n | to M05 (local strobe) | **C3H F-01 note** — the bare local event strobe is retained under the name `first_fault_o` for the internal FSM's own use, but the *first-fault leg VALID toward the M05 aggregator* is now the explicitly-named `m04_first_fault_valid_o` row below (the frozen `first_fault_event.yaml producer_legs[M04].ports.valid`). Existing consumers that read `first_fault_o` see the same event; the aggregator leg binds to `m04_first_fault_valid_o`. |
| m04_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M05 first_fault aggregator (LEG_SEC, same-domain) | **C3F H-01 / C3H F-01** — M04 security first-fault VALID (the frozen-YAML leg VALID name). Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator (held stable until `m04_first_fault_ack_i`). M04 is the HIGHEST-priority leg (security category wins same-cycle arbitration). |
| m04_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01** M04-owned security fault_code (M05 MAS §12): `0x40` FIREWALL_APERTURE_DENY, `0x41` LIFECYCLE_ILLEGAL_TRANSITION (incl. M04_INVALID_STRAP 2'b11 sanitize), `0x42` DEBUG_UNLOCK_FAILURE, `0x43` DESCRIPTOR_VERSION_MISMATCH, `0x44` PROFILE_MISMATCH. |
| m04_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01** requester_id (M05 MAS §13): a firewall-deny on a specific transaction → the offending downstream AXI ID (`0x00`–`0x17`); a non-transaction lifecycle/strap/debug fault → reserved log code `0xF2` (lifecycle_violation). |
| m04_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01** faulting aperture address for a firewall deny (the denied transaction PA, from `m10_firewall_check_i` / `m14_firewall_check_i`); `0` for non-address faults (strap/debug/lifecycle). |
| m04_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01** syndrome: `{raw_sampled_strap[1:0], attempted_lifecycle[1:0], firewall_decision[1:0], ...}` — the security-decision evidence (e.g. the raw 2'b11 strap for M04_INVALID_STRAP); `0` if none. |
| m04_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3H F-03** per-producer event epoch: M04 stamps `current_epoch_i[15:0]` (its clk_sys domain current_epoch) into this field ATOMICALLY at fault detection (envelope[167:152]). The aggregator compares it against the live clk_sys current_epoch and drops a stale (cross-reset-boundary) event. NOT back-filled from live state at aggregation time. |
| m04_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M05 LEG_SEC sub-aggregator | **C3H F-05/F-01** hold-until-ack: M04 holds `m04_first_fault_valid_o` + the payload bundle + `m04_first_fault_event_epoch_o` stable until this ack is observed (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_SEC is same-domain (clk_sys), so this is a plain register handshake, no CDC. |
| clear_authorized_o | out | 1 | clk_sys | rst_sys_n | to M05 | **C-14 authorized-clear qualifier** — gates first-fault clear |
| invalid_strap_flag_o | out | 1 | clk_sys | rst_sys_n | to M05 telemetry | **Round B** — sticky flag: set when the sampled `lifecycle_strap_i` == 2'b11 (undefined); cold-POR-only clear; M05 records as first-fault cause M04_INVALID_STRAP |

## 2. `clear_authorized` predicate (C-14 — generatable)

```
clear_authorized_o =
    (lifecycle_o != 2'b10)           // SECURITY_LIFECYCLE != LOCKED
    AND csr_debug_policy_grant_i;    // DEBUG_POLICY.grant
```

Semantics:
- In `TEST` (2'b00) or `DEV` (2'b01): `clear_authorized_o = csr_debug_policy_grant_i`.
- In `LOCKED` (2'b10): `clear_authorized_o = 1'b0` **always** — the clear path is denied regardless of DEBUG_POLICY. M05 returns SLVERR (2'b10, frozen per M05 §7) on any attempted write to FIRST_FAULT_CLEAR.
- `csr_debug_policy_grant_i` is driven by M05 from `status_window.DEBUG_POLICY[0]` (latched by an authorized debug unlock sequence — out of scope for baseline; defaults to 0 in LOCKED anyway).
- This predicate is the SOLE qualifier M05 uses to accept `first_fault_clear_req`. There is no other path to clear first-fault.
- **Round C2 (RVD-02, 2026-07-12)**: `first_fault_clear_req` is a 1-cycle strobe produced by M05 write-decode (M05 MAS §10 / FSM §7), NOT an RDL output. M05 AND-gates the strobe with the `clear_authorized_o` value that M04 exports here, so M04 itself does not consume the strobe — it only sources the qualifier. There is no change to the M04 contract beyond this clarification.

## 3. Protocol / reset-epoch behavior
- Lifecycle is read once at EARLY_MGMT entry; subsequent changes require CSR unlock + scoped reset.
- auth_result_o is modeled (product RoT is OI-SEC-001).
- Firewall decisions are combinational from csr_aperture_policy + transaction metadata.
- `clear_authorized_o` is combinational from `lifecycle_o` + `csr_debug_policy_grant_i`.
- **Round B (REQ-M04-F07) — invalid strap 2'b11 fail-secure:** the SECURITY_LIFECYCLE strap defines TEST=2'b00, DEV=2'b01, LOCKED=2'b10. The 2'b11 value is undefined. M04 samples the strap once at cold-POR EARLY_MGMT through a fail-secure sanitize function: `sanitized = (sampled == 2'b11) ? 2'b10 : sampled`. The internal `lifecycle_q` register NEVER holds 2'b11. On a 2'b11 sample, M04 enters LOCKED directly, raises first-fault to M05 cause=M04_INVALID_STRAP (with the raw sampled value as evidence), and asserts `invalid_strap_flag_o` (sticky telemetry, cold-POR-only clear). Because 2'b11 maps to LOCKED, §2 forces `clear_authorized_o=0` for the 2'b11 case (consistent with genuine LOCKED). A post-POR strap glitch 2'b11 → 2'b00 does NOT take the device out of LOCKED (LOCKED is held by `lifecycle_q`, not the live strap).

## 4. Key parameters / dependencies
- No module params.
- Dependencies: M02 (clock), M05 (CSR), feeds M03/M05/M06/M10/M14/M16.

## 5. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M04-F01 | SYS-003 | lifecycle policy + auth-result modeled |
| REQ-M04-F02 | SYS-008 | static aperture firewall (M10/M14) |
| REQ-M04-F03 | SYS-014 | first-fault on policy violation |
| REQ-M04-F04 | SYS-015 | reset-domain drain on LOCKED transition |
| REQ-M04-F05 | SYS-017 | NOT a RoT (product-level OI-SEC-001) |
| REQ-M04-F06 | SYS-014 | **C-14** exports `clear_authorized_o` gating M05 first-fault clear (LOCKED denies) |
| REQ-M04-F07 | SYS-003 | **Round B (M-04)** — fail-secure handling for undefined SECURITY_LIFECYCLE strap value 2'b11: sanitized to LOCKED (most restrictive) at the cold-POR sample edge; `lifecycle_q` NEVER holds 2'b11; first-fault M04_INVALID_STRAP raised; `invalid_strap_flag_o` sticky telemetry (cold-POR-only clear); post-POR strap glitch does NOT exit LOCKED |
| REQ-M04-F08 | SYS-014 | **C3F H-01 / C3H F-01/F-03/F-05** M04 first-fault producer leg: `m04_first_fault_valid_o` (VALID) + `{m04_first_fault_code_o, m04_first_fault_reqid_o, m04_first_fault_addr_o, m04_first_fault_syndrome_o}` payload bundle + `m04_first_fault_event_epoch_o[15:0]` (stamped from `current_epoch_i` at fault time) + `m04_first_fault_ack_i` (hold-until-ack), toward the M05 first_fault aggregator via LEG_SEC (clk_sys same-domain). The 168-bit envelope `{event_epoch[15:0], launch_sequence=0, fault_code, requester_id, address, syndrome, reset_cause=0}` is frozen ATOMICALLY at fault detection and held until ack. M04 owns the security category (`0x40`–`0x44`) and is the HIGHEST-priority leg in same-cycle arbitration (`security > uncorrectable > protocol > availability > thermal > correctable`; leg tie-break per `first_fault_event.yaml aggregator.leg_tiebreak`). Machine contract: `mas/interfaces/first_fault_event.yaml`. |

## 6. First-fault producer leg — atomic envelope + hold-until-ack (C3H F-01/F-03/F-05)

M04 is a same-domain (clk_sys) LEG_SEC producer. Its first-fault leg presents the
frozen-YAML port set with directions/widths pinned in §1:

- **VALID**: `m04_first_fault_valid_o` (the `first_fault_event.yaml producer_legs[M04].ports.valid` name).
- **Payload**: `{m04_first_fault_code_o[7:0], m04_first_fault_reqid_o[7:0], m04_first_fault_addr_o[63:0], m04_first_fault_syndrome_o[31:0]}`.
- **Event epoch (F-03)**: `m04_first_fault_event_epoch_o[15:0]` = `current_epoch_i[15:0]` sampled ATOMICALLY on the fault-detection cycle (NOT re-read at aggregation time). This is the producer's real epoch source port required by `fill_ownership.event_epoch: per_producer`.
- **Ack (F-05/F-01)**: `m04_first_fault_ack_i` from the M05 LEG_SEC sub-aggregator.
- **launch_sequence / reset_cause**: M04 drives 0 for both; the M05 aggregator fills them per `fill_ownership` (reset_cause owner=M02, launch_sequence owner=M08).

**Atomic freeze**: on the fault-detection cycle M04 latches the full 168-bit
envelope `{event_epoch[15:0], launch_sequence=0, fault_code, requester_id, address,
syndrome, reset_cause=0}` into a hold register in ONE cycle (single write-enable
gating all fields together). No field is back-filled from live state after capture.

**Hold-until-ack**: M04 holds `m04_first_fault_valid_o` high AND the entire envelope
(payload + `m04_first_fault_event_epoch_o`) bit-stable from assert until
`m04_first_fault_ack_i` is observed (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). At
most one un-ACKed first-fault event; a second distinct security fault is held off
until the current one is consumed. LEG_SEC is same-domain (clk_sys), so this is a
plain hold-until-ack register handshake — no CDC, no multi-bit 2FF.

**Bindable assertion (C3G H-01.A + C3H)**: `assert_m04_first_fault_payload_hold_until_ack`
— while `m04_first_fault_valid_o` is high, the payload bundle AND
`m04_first_fault_event_epoch_o` are held stable until `m04_first_fault_ack_i`
(see verification.md).
