---
title: "M10 axi_mem_fabric_2m1s — Verification"
module_id: M10
status: complete
revision: "mas-v5-g3-round-c1-2026-07-12-opp-bound-fairness-fatal-enum"
---

# M10 axi_mem_fabric_2m1s — Verification

> **Round C3B 2026-07-12 (RA-02/03/04/05/09/10/11/12)**: this verification plan supersedes the
> Round-C1 `eventually[0:N]` fairness SVA. The fairness claim is now an **INDUCTIVE SAFETY property**
> (forbidden-state) with NO `eventually`: per-requester `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4`
> (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR — both-HIGH or both-EQUAL); on
> reaching the bound the next accepted-grant-opportunity MUST accept N. Three windows (RA-03/04):
> both-HIGH → same-class RR; single-HIGH → HIGH-quota `Q_HIGH=4` + force-grant; none-HIGH → same-class
> RR. Forced-waiter withdrawal escape (RA-05). Frozen priority (RA-09). Duplicate fairness assertion
> IDs merged into the canonical `assert_m10_opportunity_bound_safety` (RA-10/11/12). The bindable SVA
> in MAS §5.3 carries the environment `assume` blocks (VALID-stable, registered grant,
> scoreboard-capacity model) and the `lost_opp[N]` counter. The phrase "proven at spec altitude" has
> been stripped everywhere (RVA-01); the formal status is an **OBLIGATION** (`OI-M10-ARB-BSV-01`),
> NOT yet proven (HONEST). A two-requester executable reference model is built by the main agent as
> **spec-consistency evidence only** — it is NOT an RTL formal proof (the proof stays the obligation
> `OI-M10-ARB-BSV-01`).

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m10_aw_owner_lock_through_wlast_1 | write_owner unique until WLAST handshake | REQ-M10-F02 (SYS-051) |
| assert_m10_no_cross_master_w_interleave_2 | cross-master W during OWNED_W raises first-fault | REQ-M10-F02 |
| assert_m10_bid_rid_route_valid_3 | B/R responses route only by valid BID/RID context | REQ-M10-F03 |
| assert_m10_stale_response_fatal_4 | stale/cross-master OR stale-epoch response = dropped + fatal first-fault; not delivered to master | REQ-M10-F03/F06 (C-08) |
| assert_m10_denied_write_full_burst_decerr_5 | denied write absorbs full W burst then single DECERR | REQ-M10-F04 |
| assert_m10_forced_grant_fairness_6 | **LEGACY ALIAS (Round C3B RA-10/11/12)** — formerly the Round-C1 forced-grant fairness assertion; now an alias cross-ref pointing at the canonical `assert_m10_opportunity_bound_safety` (the inductive-safety rewrite, no `eventually`). The canonical assertion merges this and `_23` into one. | REQ-M10-F01/F11 (SYS-047) |
| **assert_m10_opportunity_bound_safety** | **CANONICAL (Round C3B RA-02/RA-10/11/12)** — inductive-safety fairness: per-requester `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR — both-HIGH or both-EQUAL); on reaching the bound, the next accepted-grant-opportunity MUST accept N. NO `eventually` — BMC + k-inductible. Three windows: both-HIGH → RR; single-HIGH → Q_HIGH=4 + force-grant; none-HIGH → RR. SVA template in MAS §5.3. | REQ-M10-F01/F11 (SYS-047, RA-02/03/04/09/10/11/12) |
| **assert_m10_forced_reservation_cancelled_on_withdrawal** | **(Round C3B RA-05)** — when `forced_grant_pending[N]==1` AND requester N de-asserts VALID or loses grant-eligibility, within 1 cycle `forced_grant_pending[N]` clears AND `lost_opp[N]` resets to 0 AND the HIGH-quota re-arms; a HIGH requester is NOT permanently blocked. | REQ-M10-F01/F11 (SYS-047, RA-05) |
| assert_m10_timeout_bounded_7 | per-slot timeout within 1024 cycles raises first-fault (first terminal latches slot, freezes other watchdogs — RVA-10) | REQ-M10-F05/F07 |
| assert_m10_no_combinational_ready_loop_8 | arbiter grant registered; no comb READY loop on AW/AR **or W** (W-gate `WREADY_N` is registered) | REQ-M10-F01/F14 (SYS-055 WPB-03, RVA-08) |
| assert_m10_epoch_stamped_on_alloc_9 | every scoreboard entry gets {owner, axi_id, epoch, kind, terminal_latched} stamped at alloc | REQ-M10-F06 (C-08/C-09) |
| assert_m10_epoch_mismatch_drops_fatal_10 | response epoch != entry epoch -> drop + `fabric_fatal_cause_o=M10_FF_PROTOCOL` (stale-epoch is a protocol cause under the G3 Round C1 reconciliation canonical 5-value enum) + first-fault; master observes no valid response | REQ-M10-F06 |
| assert_m10_synth_terminal_unique_per_slot_13 | a slot produces at most one of {real response, synthetic response} | REQ-M10-F07 (C-10) |
| ~~assert_m10_orphan_w_poison_decerr_14~~ | ~~orphan W (master-abandoned: epoch rollback, no live AW context) -> DECERR B + `fabric_fatal_cause_o=M10_FF_PROTOCOL` + first-fault~~ | ~~REQ-M10-F08~~ — **WITHDRAWN entirely (G3 Round C1 reconciliation 2026-07-12 Decision 2).** M10 has NO orphan-W terminal path. W-before-AW is a progress path: registered `WREADY_N=0` backpressure + `aw_boost_req[N]` AW-priority-boost/reserve so the AW lands and creates the context. Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. |
| assert_m10_no_b_without_aw_context_14b | PURE INVARIANT (kept; supports Decision 2): the fabric NEVER generates a B without an accepted AW context — no BVALID is ever asserted without a live AW context for that BID in the scoreboard; no BID is ever fabricated or reserved outside the master's real ID pool. This is an invariant, NOT a positive orphan-W terminal. | REQ-M10-F08/F13 (RVA-06) |

> **Canonical no-B-without-AW invariant cross-ref (RVDr-03 unification 2026-07-12).**
> The canonical architectural invariant is **"no B is ever generated without an accepted
> AW context; no BID is ever fabricated or reserved outside the master's real ID pool."**
> It is expressed as two bindable assertion IDs that are PAIRED (same invariant, two
> angles) and MUST stay byte-consistent:
>   - `assert_m10_no_b_without_aw_context_14b` — the pure master-observable invariant
>     (this file, §1 table above; directed regression `m10_no_b_without_aw_context` in §3;
>     formal target in §4). Canonical reference: **verification.md §1**.
>   - `assert_m10_no_synth_b_without_aw_30` — the synth-path-specific form (every
>     synthesized B on the C-10 or firewall-deny path matches an accepted AW scoreboard
>     entry at synth time; no fabricated BID). Canonical reference: **FSM.md §9 + §10.4**.
> Both files cross-reference the SAME canonical invariant; the two IDs are deliberately
> paired, not renamed, to avoid disturbing the Round C1 assertion tables. If either file
> is edited, the other MUST be kept consistent (see FSM.md §10.4 for the mirror
> cross-ref).
| assert_m10_synth_decerr_on_decode_or_deverr_15 | synthetic terminal on decode-miss or firewall_decision=DENY_DEVERR is DECERR (resp=3) | REQ-M10-F07/F09 (C-10) |
| assert_m10_synth_slverr_on_service_timeout_16 | synthetic terminal on service-timeout or firewall_decision=DENY_SLVERR is SLVERR (resp=2) | REQ-M10-F07/F09 (C-10) |
| assert_m10_synth_read_single_beat_rlast_17 | synthetic terminal for a timed-out READ is a single beat, RLAST=1, poison=1 | REQ-M10-F07 (C-10) |
| assert_m10_late_real_after_synth_is_fatal_no_double_18 | real late B/R after SYNTH_SENT is fatal first-fault (`fabric_fatal_cause_o=M10_FF_PROTOCOL`) AND produces no second completion | REQ-M10-F07 (C-10) |
| assert_m10_firewall_enum_reserved_is_fatal_19 | firewall_decision_i==2'b11 -> `fabric_fatal_o=1`, `fabric_fatal_cause_o=M10_FF_SECURITY`, no forward, slot poisoned | REQ-M10-F09 (RVA-11) |
| assert_m10_decode_miss_is_decerr_20 | unmapped-address / decode-miss -> DECERR (M10 address-decode LUT, not firewall) | REQ-M10-F10 |
| assert_m10_wlast_stall_starts_at_aw_accept_21 | wstall_count_q starts at AW-accept, not at slave-W-request | REQ-M10-F12 |
| assert_m10_wlast_stall_timeout_to_synth_22 | wstall_count_q >= 256 (L-03 `>=`, `wstall_count_q` `>=9-bit`) -> SLVERR synth + slot release + slot latched (terminal_latched=1) | REQ-M10-F07/F12 |
| assert_m10_arb_bounded_service_23 | **LEGACY ALIAS (Round C3B RA-02/RA-10/11/12)** — formerly the Round-C1 canonical fairness assertion with the `eventually[0:OPP_BOUND_*]` SVA; now an alias cross-ref pointing at the canonical `assert_m10_opportunity_bound_safety` (inductive-safety rewrite, NO `eventually`). The `eventually` form is WITHDRAWN (RA-02). The formal proof remains OBLIGATION `OI-M10-ARB-BSV-01` (NOT yet proven, HONEST). | REQ-M10-F11 (SYS-047, RVA-01/02/03/04/05) |
| assert_m10_aw_before_w_owner_gate_24 | every W beat forwarded by the W mux has w_gate_for_owner[N]==1 (matching AW scoreboard entry exists) AND the registered WREADY is asserted; L-02 | REQ-M10-F13/F14 (SYS-051, RVA-08/09) |
| assert_m10_timeout_count_freezes_on_synth_27 | once a slot's first synth terminal fires, the slot's per-slot and WLAST-stall watchdog counts are FROZEN (terminal_latched=1) — no second synth path can fire on that slot | REQ-M10-F07 (RVA-10) |
| assert_m10_fatal_cause_enum_disjoint_28 | `fabric_fatal_cause_o` is a one-hot enum: exactly one cause value is reported on any fatal cycle, no bit reuse across security/protocol/timeout; first-fault-cause is sticky and not overwritten | REQ-M10-F09 (RVA-11) |
| assert_m10_slot_reservation_for_forced_winner_29 | when the HIGH quota is exhausted and an EQUAL requester is waiting, the next slot that frees is reserved for that EQUAL requester (a HIGH requester cannot refill it) — refill-race elimination | REQ-M10-F11 (SYS-047, RVA-04) |
| assert_m10_quota_rearm_only_on_forced_grant_30 | the HIGH-quota counter `high_handshake_cnt` re-arms ONLY after the forced-grant handshake to the EQUAL waiter completes — not on a cycle count, not on EQUAL idle | REQ-M10-F11 (SYS-047, RVA-05) |
| **assert_m10_first_fault_payload_hold_until_ack** | **C3G H-01.A**: while `m10_first_fault_valid_o` is high, the payload bundle `{m10_first_fault_code_o, m10_first_fault_reqid_o, m10_first_fault_addr_o, m10_first_fault_syndrome_o}` AND `m10_first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until the LEG_MEM sub-aggregator / CDC-05 mailbox ack (`m10_first_fault_ack_i`); at most one un-ACKed event; the emitted `m10_first_fault_code_o` matches the frozen `fabric_fatal_cause_o`→code map (SECURITY→0x40, PROTOCOL→0x32, TIMEOUT→0x6A, RESERVED→0x40); a transaction fatal drives `m10_first_fault_reqid_o`=offending slot AXI ID, a non-txn fatal drives `0xF6`. | REQ-M10-F15 (C3G H-01.A) |
| **assert_m10_first_fault_event_epoch_stamped_at_capture** | **C3H F-03**: on the fault-detection cycle m10_first_fault_event_epoch_o == current_epoch_i sampled that cycle, not updated while m10_first_fault_valid_o high (atomic, no back-fill) | REQ-M10-F15 |
| **assert_m10_count_q_no_wrap** | **L-03 (C3G)**: the per-slot service-timeout counter `count_q` (declared `>=11-bit`, `count_q[10:0]`) is counter-from-0, terminates on `count_q >= FABRIC_TIMEOUT (=1024)` (`>=`, NOT `==`), and NEVER wraps past `2^11-1=2047` before it is frozen (`terminal_latched`) or cleared. `2^11 > 1024` so the terminal value is representable. | REQ-M10-F05/F07 (L-03) |
| **assert_m10_wstall_count_q_no_wrap** | **L-03 (C3G)**: the per-slot WLAST-stall counter `wstall_count_q` (declared `>=9-bit`, `wstall_count_q[8:0]`) is counter-from-0, terminates on `wstall_count_q >= WLASTStallTimeout (=256)` (`>=`, NOT `==`), and NEVER wraps past `2^9-1=511` before it is frozen or cleared. `2^9 > 256` so the terminal value is representable. | REQ-M10-F07/F12 (L-03) |

## 2. Coverage points
- write_owner_lock FSM; response_route FSM; timeout FSM (incl. SYNTH_RESP state + `terminal_latched` freeze, RVA-10); per-slot scoreboard FSM (FREE/ALLOC_ISSUED/ALLOC_DONE/POISONED/SYNTH_SENT/RELEASED, with `terminal_latched` bit).
- Forced-grant arbiter (Round C3B inductive-safety form): three windows — both-HIGH (same-class RR `SAME_CLASS_MAX=1`), single-HIGH (HIGH-quota `Q_HIGH=4` + force-grant `HIGH_RIVAL_MAX=4`), none-HIGH (same-class RR); per-requester `lost_opp[N]` counter (0→bound→forced_grant_pending→clear), `forced_grant_pending[N]` assertion on bound-reach, slot-reservation-for-forced-winner, forced-waiter-withdrawal-escape (RA-05), `aw_boost_req`-vs-forced-reservation conflict (RA-09 — forced wins, aw_boost stays asserted for next slot).
- **Withdrawn (Round C1)**: the W-gate FSM (GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED) and the aging-override/`AGE_MAX` mechanism are NOT coverage points — the W-gate is a single registered form (RVA-08/09) and `AGE_MAX` is withdrawn (forced-grant subsumes the aging role).
- BID/RID+epoch scoreboard alloc/stamp/free; `terminal_latched` freeze coverage.
- firewall_decision_i enum (all 4 values covered incl. reserved → `M10_FF_SECURITY`).
- `fabric_fatal_cause_o` enum (canonical 5-value form: NONE/SECURITY/PROTOCOL/TIMEOUT/RESERVED; reserved-illegal values `3'b101/3'b110/3'b111` → `M10_FF_RESERVED` fail-closed).
- Synthetic terminal: one coverage bin per {DECERR, SLVERR} × {write, read}; each with `terminal_latched=1` freeze.
- Arbiter bounded-service (Round C3B safety form): cross bins for {both-HIGH, single-HIGH, none-HIGH} × {slot-not-full, slot-full (does NOT count as accepted-grant-opportunity)} × {aw_boost asserted, not} × {forced waiter withdraws, does not}.
- W-gate: bins for {AW-before-W (normal, W forwarded within 1 cycle of AW-accept), W-before-AW backpressure (registered `WREADY_N=0` + `aw_boost_req[N]` asserted, NO timer, NO orphan terminal — progress path)}. No orphan-W bin (orphan-W withdrawn, Decision 2; master abandonment is handled by the M09/M12 `reset_epoch_handoff` drain RVC-01/02).

## 3. Directed tests
- `m10_dual_master_w_skew`: skew AW/W from both masters -> verify no interleave.
- `m10_stale_b_response`: inject stale B (no live context) -> expect fatal first-fault (`M10_FF_PROTOCOL` — stale/cross-master response is a protocol cause under the canonical 5-value enum).
- `m10_stale_epoch_response`: stamp epoch E0, return response with sideband epoch E1 -> expect DROP + `fabric_fatal_cause_o=M10_FF_PROTOCOL` (stale-epoch is a protocol cause under the canonical 5-value enum) + master does NOT see valid B/R; slot stays allocated; eventual timeout -> synth.
- `m10_firewall_deny_devver_write`: firewall_decision_i=DENY_DEVERR mid-burst -> expect full W absorb + DECERR B (single); no fatal.
- `m10_firewall_deny_slverr_read`: firewall_decision_i=DENY_SLVERR on AR -> expect SLVERR R (single beat, RLAST=1); no fatal.
- `m10_firewall_reserved_is_fatal`: firewall_decision_i=2'b11 -> `fabric_fatal_o=1`, `fabric_fatal_cause_o=M10_FF_SECURITY`; slot poisoned; M05 first-fault.
- `m10_decode_miss_decerr`: AR unmapped -> DECERR from M10 LUT (not firewall); no fatal.
- `m10_service_timeout_synth_slverr`: slave accepts W but never returns B -> at 1024 cycles synthesize SLVERR; `terminal_latched=1`; per-slot AND WLAST-stall counts frozen (RVA-10); slot released; master forwards.
- `m10_wlast_stall_timeout_after_slot_timeout_freezes`: drive both per-slot timeout and WLAST-stall timeout toward the same slot -> verify the FIRST terminal latches the slot and the second watchdog path is FROZEN (no second synth, `assert_m10_timeout_count_freezes_on_synth_27`).
- `m10_late_real_after_synth`: slave returns B AFTER synth sent -> `fabric_fatal_cause_o=M10_FF_PROTOCOL`; master does NOT see second completion.
- ~~`m10_orphan_w_poison_on_epoch_rollback`~~ — **WITHDRAWN (G3 Round C1 reconciliation 2026-07-12 Decision 2).** M10 has NO orphan-W terminal path; W-before-AW is a progress path, and master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The directed test is removed.
- `m10_w_before_aw_no_timer_fatal`: W arrives, AW is CDC-delayed far beyond any threshold -> verify backpressure only (WREADY=0) AND `aw_boost_req[N]` is asserted to the arbiter so the AW is force-advanced into the next free slot (reserved; HIGH cannot refill it); NO orphan-W fatal, NO fabricated BID; when AW eventually arrives, W is forwarded. (RVA-07 regression; supports Decision 2.)
- `m10_no_b_without_aw_context`: attempt to inject a BVALID without a live AW context -> verify suppressed; no fabricated BID on any synthetic terminal path. (RVA-06 regression.)
- `m10_wlast_stall_timeout`: AW accepted, master never drives W -> at 256 cycles synthesize SLVERR; slot released; `terminal_latched=1`.
- `m10_forced_grant_nonhigh_vs_single_high`: drive M0 HIGH (TC_RAS/secure) continuously + M1 non-HIGH continuously (single-HIGH window) -> verify `lost_opp[M1]` increments to `HIGH_RIVAL_MAX=4` and on the next accepted-grant-opportunity M1 is force-granted; verify the quota re-arms ONLY on the forced-grant handshake. Covers `assert_m10_opportunity_bound_safety` (HIGH_RIVAL_MAX sub-property). (RA-02.)
- `m10_both_high_same_class_rr`: drive BOTH M0 and M1 HIGH (TC_RAS from both masters, both-HIGH window) -> verify same-class RR with `SAME_CLASS_MAX=1` (each is capped at 1 consecutive grant before the other is granted); verify `Q_HIGH=4` does NOT apply in the both-HIGH window. Covers `assert_m10_opportunity_bound_safety` (SAME_CLASS_MAX sub-property, both-HIGH). (RA-03/04.)
- `m10_none_high_same_class_rr`: drive both requesters non-HIGH (both-EQUAL, none-HIGH window) -> verify same-class RR with `SAME_CLASS_MAX=1`. Covers `assert_m10_opportunity_bound_safety` (SAME_CLASS_MAX sub-property, none-HIGH). (RA-03/04.)
- `m10_forced_grant_slot_reservation`: fill the scoreboard, exhaust the HIGH quota (single-HIGH window), free a slot -> verify the freed slot is reserved for the non-HIGH waiter and a HIGH requester cannot refill it (RVA-04 regression).
- `m10_forced_reservation_cancelled_on_withdrawal`: drive M0 HIGH continuously + M1 non-HIGH continuously; let M1 reach `HIGH_RIVAL_MAX=4` so `forced_grant_pending[M1]==1`; then have M1 DE-ASSERT VALID (or lose grant-eligibility via firewall/epoch) before its reserved slot is consumed -> verify `forced_grant_pending[M1]` clears within 1 cycle, `lost_opp[M1]` resets to 0, and the HIGH requester M0 is NOT permanently blocked (on the next accepted-grant-opportunity M0 may be granted again if `high_quota_cnt < Q_HIGH`). Covers `assert_m10_forced_reservation_cancelled_on_withdrawal` (RA-05).
- `m10_aw_boost_vs_forced_reservation_conflict`: simultaneously assert `forced_grant_pending[M1]` (single-HIGH window, M1 at HIGH_RIVAL_MAX=4) AND `aw_boost_req[M0]` (W-before-AW backpressure for M0); free one slot -> verify the FORCED RESERVATION wins (M1 gets the slot) AND `aw_boost_req[M0]` stays asserted; free a second slot -> verify M0's aw_boost claims it. (RA-09.)
- `m10_arb_opportunity_bound_safety_bmc`: drive the two-requester reference-model state space (both-HIGH / single-HIGH / none-HIGH × slot-full / slot-free × aw_boost / no-aw_boost × withdrawal / no-withdrawal) -> verify `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` / `SAME_CLASS_MAX=1` for any reachable state. Spec-consistency evidence only — NOT an RTL formal proof. (RA-02 / §5.5.)
- `m10_arb_bounded_service_slot_full_not_counted`: saturate the scoreboard (24 OS) with slow transactions, then drive a fresh AW/AR -> verify the slot-full cycles are NOT accepted-grant-opportunities (do NOT increment `lost_opp[N]`).
- `m10_l02_aw_before_w_normal`: AW arrives then W (normal case) -> W forwarded within 1 cycle of AW-accept, no backpressure.
- `m10_l02_w_before_aw_backpressure_no_timer`: W arrives cycles before AW -> backpressure (WREADY=0) held until AW scoreboard entry exists; NO timer, NO orphan escalation; forwarded once AW owns a slot.
- `m10_first_fault_payload_leg`: drive each fatal cause (firewall-reserved→SECURITY, stale-epoch/decode-miss/firewall-deny/late-real→PROTOCOL, service-timeout/WLAST-stall→TIMEOUT) -> verify `m10_first_fault_valid_o` asserts with `m10_first_fault_code_o` = frozen map (0x40/0x32/0x6A resp.), `m10_first_fault_reqid_o` = offending slot AXI ID for txn faults / 0xF6 for non-txn, `m10_first_fault_addr_o` = offending AW/AR address, `m10_first_fault_syndrome_o` carries the cause+slot context; verify the bundle is held bit-stable until the LEG_MEM/CDC-05 ack and only one event is outstanding. (C3G H-01.A.)
- `m10_count_q_no_wrap`: run a slot to the FABRIC_TIMEOUT terminal via `count_q >= 1024` and separately hold a slot pending across `count_q==1023,1024,1025` to confirm the `>=` guard fires (not skipped) and `count_q` never wraps 2047→0 before freeze. (L-03.)
- `m10_wstall_count_q_no_wrap`: analogous for `wstall_count_q >= 256`; confirm the `>=` guard and no 511→0 wrap before freeze. (L-03.)

## 4. Formal targets
- Prove write_owner_lock uniqueness by induction.
- **OI-M10-ARB-BSV-01 (NOT yet proven, HONEST OBLIGATION)**: Prove `assert_m10_opportunity_bound_safety` — per-requester `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR — both-HIGH or both-EQUAL); on reaching the bound, the next accepted-grant-opportunity MUST accept N (`forced_grant_pending[N]`); the forced-waiter withdrawal escape (RA-05) restores forward progress. Method: BMC + k-induction on the arbiter + scoreboard FSM **under the §5.3 environment assumptions** (VALID-stable, registered grant, scoreboard-capacity model). Parameterized by `Q_HIGH=4`, `HIGH_RIVAL_MAX=4`, `SAME_CLASS_MAX=1`, `OS_BUDGET=24`. **The SVA is a forbidden-state SAFETY property — NO `eventually` (RA-02); BMC + k-induction discharge it directly.** Until OI-M10-ARB-BSV-01 closes, the fairness claim is a **TARGET** (MAS §5.4 inductive argument), NOT a RTL-proven fact. **No file may describe this property as "proven" (RVA-01).** A two-requester executable reference model (built by the main agent) serves as **spec-consistency evidence only** — it is NOT an RTL formal proof.
- Prove per-slot terminal uniqueness (`assert_m10_synth_terminal_unique_per_slot_13`) and watchdog-count freeze on first synth (`assert_m10_timeout_count_freezes_on_synth_27`) by induction — RVA-10.
- Prove stale-epoch response is never delivered to master (`assert_m10_epoch_mismatch_drops_fatal_10`) — prove master's BVALID/RVALID does not pulse on stale-epoch slave response.
- Prove late real B/R after SYNTH_SENT cannot produce a second master-observable completion.
- Prove `assert_m10_no_b_without_aw_context_14b` — no BVALID is ever asserted without a live AW context for that BID; no fabricated BID exists on any path (RVA-06).
- Prove `assert_m10_fatal_cause_enum_disjoint_28` — the cause enum is one-hot and first-fault-sticky (RVA-11).
- Prove `assert_m10_slot_reservation_for_forced_winner_29` — a freed slot is reserved for the forced non-HIGH winner (single-HIGH window) and cannot be refilled by a HIGH requester (RVA-04).
- Prove `assert_m10_quota_rearm_only_on_forced_grant_30` — the HIGH-quota counter re-arms ONLY on the forced-grant handshake (RVA-05; applies to the single-HIGH window only — both-HIGH and none-HIGH windows use same-class RR and do NOT consume `Q_HIGH`).
- Prove `assert_m10_forced_reservation_cancelled_on_withdrawal` (RA-05) — the forced-waiter withdrawal escape restores forward progress for a HIGH requester.
- **OI-M10-AW-W-GATE-01 (NOT yet proven, OBLIGATION)**: Prove `assert_m10_aw_before_w_owner_gate_24` — every W beat crossing the fabric W mux has, at the same cycle, `w_gate_for_owner[N]==1` AND the registered WREADY asserted. Method: invariant proof on the registered W-gate + scoreboard (the W-gate is NOT an FSM in Round C1; it is a registered output that is a pure function of the scoreboard state, RVA-08/09). Until OI-M10-AW-W-GATE-01 closes, L-02 is closed at the architecture altitude only (MAS §7).
- Prove `assert_m10_first_fault_payload_hold_until_ack` (C3G H-01.A) — while `m10_first_fault_valid_o` is high the payload bundle is bit-stable until ack, only one un-ACKed event outstanding, and the code matches the frozen `fabric_fatal_cause_o`→code map.
- Prove `assert_m10_count_q_no_wrap` and `assert_m10_wstall_count_q_no_wrap` (L-03) by induction — the counters are wide enough (`>=11-bit` / `>=9-bit`) that the `>=`-terminal fires before any wrap; no `count[N:0]==THRESHOLD` dead-guard exists.
