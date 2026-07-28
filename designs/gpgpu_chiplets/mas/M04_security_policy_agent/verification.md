---
title: "M04 security_policy_agent — Verification"
module_id: M04
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-invalid-strap-fail-secure"
---

# M04 security_policy_agent — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m04_locked_one_way_1 | LOCKED cannot return to TEST/DEV | REQ-M04-F01 |
| assert_m04_firewall_decisions_monotonic_2 | firewall_decision_o monotonic with csr_aperture_policy | REQ-M04-F02 |
| assert_m04_first_fault_on_violation_3 | any policy violation raises first_fault_o | REQ-M04-F03 |
| assert_m04_not_a_rot_4 | auth_result_o is a modeled signal (no real crypto path) | REQ-M04-F05 |
| assert_m04_locked_blocks_csr_5 | LOCKED restricts CSR surface (write-decode check) | REQ-M04-F01 |
| assert_m04_clear_authorized_locked_denies_6 | in LOCKED, clear_authorized_o is always 0 (C-14) | REQ-M04-F06 |
| assert_m04_clear_authorized_dev_grant_7 | in DEV/TEST, clear_authorized_o == csr_debug_policy_grant_i (C-14) | REQ-M04-F06 |
| assert_m04_invalid_strap_maps_to_locked_8 | cold-POR with lifecycle_strap_i==2'b11 → lifecycle_o==2'b10 (LOCKED); invalid_strap_flag_o==1; first-fault raised to M05 cause=M04_INVALID_STRAP (Round B) | REQ-M04-F07 |
| assert_m04_lifecycle_never_2b11_9 | lifecycle_o (== lifecycle_q) NEVER equals 2'b11 at any cycle, for any strap input sequence (Round B) | REQ-M04-F07 |
| assert_m04_invalid_strap_first_fault_10 | on a 2'b11 strap sample, first-fault is raised EXACTLY ONCE to M05 with cause=M04_INVALID_STRAP and evidence=raw 2'b11; subsequent cycles do NOT re-raise (Round B) | REQ-M04-F07 |
| assert_m04_first_fault_payload_hold_until_ack_11 | C3G H-01.A / **C3H F-01/F-03/F-05**: while `m04_first_fault_valid_o` is high toward the aggregator, the payload bundle `{m04_first_fault_code_o, m04_first_fault_reqid_o, m04_first_fault_addr_o, m04_first_fault_syndrome_o}` AND `m04_first_fault_event_epoch_o[15:0]` are held STABLE until `m04_first_fault_ack_i`; no change/withdraw before ack (LEG_SEC same-domain handshake) | REQ-M04-F08 |
| assert_m04_first_fault_event_epoch_stamped_at_capture | **C3H F-03**: on the fault-detection cycle, `m04_first_fault_event_epoch_o` == `current_epoch_i` sampled that cycle, and is NOT updated afterward while `m04_first_fault_valid_o` is high (atomic capture, no back-fill) | REQ-M04-F08 |
| assert_m04_invalid_strap_denies_clear_11 | with strap sampled as 2'b11 (→ LOCKED), clear_authorized_o==0 for any csr_debug_policy_grant_i (Round B) | REQ-M04-F06/F07 |
| assert_m04_invalid_strap_flag_sticky_12 | invalid_strap_flag_o, once set, clears ONLY on cold-POR (por_ni==0); warm/sw reset does NOT clear it (Round B) | REQ-M04-F07 |
| assert_m04_locked_holds_across_strap_glitch_13 | after cold-POR with strap==2'b11 (→ LOCKED), driving the strap pad to 2'b00 post-POR does NOT change lifecycle_o from LOCKED (Round B) | REQ-M04-F01/F07 |

## 2. Coverage points
- FSM (TEST→DEV→LOCKED, LOCKED hold).
- Firewall decision expression coverage (allow/deny/DECERR across all policy bitmap values).
- `clear_authorized_o` × `lifecycle` × `debug_policy_grant` cross coverage.
- **Round B:** strap sample × {2'b00, 2'b01, 2'b10, 2'b11} → `lifecycle_q` post-sanitize.
- **Round B:** invalid_strap_flag_o set/clear cross coverage (cold-POR vs warm/sw reset).
- **Round B:** post-POR strap glitch (2'b11→2'b00, 2'b11→2'b01) → lifecycle_o stays LOCKED.

## 3. Directed tests
- `m04_locked_permanent`: drive LOCKED then attempt return → expect hold.
- `m04_firewall_deny`: out-of-aperture transaction → expect deny + first-fault.
- `m04_aperture_check_random`: randomized addr+id+prot → cross-check against golden policy.
- `m04_clear_authorized_locked_denies`: in LOCKED, attempt first-fault clear → expect clear_authorized_o=0 (assert_m04_clear_authorized_locked_denies_6).
- `m04_clear_authorized_dev_grant`: in DEV with debug_policy_grant=1 → expect clear_authorized_o=1 (assert_m04_clear_authorized_dev_grant_7).
- `m04_invalid_strap_maps_to_locked` (Round B): cold-POR with strap=2'b11 → expect lifecycle_o=LOCKED, invalid_strap_flag_o=1, first-fault to M05 cause=M04_INVALID_STRAP (assert_m04_invalid_strap_maps_to_locked_8).
- `m04_lifecycle_never_2b11` (Round B): random strap sequences including 2'b11 → verify lifecycle_o never equals 2'b11 at any cycle (assert_m04_lifecycle_never_2b11_9).
- `m04_invalid_strap_first_fault` (Round B): strap=2'b11 at cold-POR → first-fault raised exactly once with evidence=2'b11 (assert_m04_invalid_strap_first_fault_10).
- `m04_invalid_strap_denies_clear` (Round B): strap=2'b11 → clear_authorized_o=0 regardless of csr_debug_policy_grant_i (assert_m04_invalid_strap_denies_clear_11).
- `m04_invalid_strap_flag_sticky` (Round B): set flag via 2'b11 sample; warm reset → flag holds; cold-POR → flag clears (assert_m04_invalid_strap_flag_sticky_12).
- `m04_locked_holds_across_strap_glitch` (Round B): cold-POR with 2'b11 → LOCKED; drive strap to 2'b00 → lifecycle_o stays LOCKED (assert_m04_locked_holds_across_strap_glitch_13).

## 4. Formal targets
- Prove LOCKED is one-way (inductive).
- Prove firewall decision matches csr_aperture_policy for all inputs.
- Prove clear_authorized_o == 0 whenever lifecycle == LOCKED (C-14).
- **Round B:** prove `lifecycle_q` (and hence `lifecycle_o`) NEVER equals 2'b11, for any input sequence.
- **Round B:** prove the strap sanitize function maps 2'b11 → 2'b10 at every load of `lifecycle_q`.
- **Round B:** prove `invalid_strap_flag_o` clears ONLY on cold-POR.
