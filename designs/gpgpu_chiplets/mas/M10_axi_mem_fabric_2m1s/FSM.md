---
title: "M10 axi_mem_fabric_2m1s — FSM"
module_id: M10
status: complete
revision: "mas-v6-g3-round-c3f-2026-07-13-l02-fairness-obligation-reaffirm"
---

# M10 axi_mem_fabric_2m1s — FSM

> **Round C1 2026-07-12 rewrite.** This FSM document was rewritten live (not patch-marked) to
> close G3 spec-review findings **RVA-06, RVA-07, RVA-08, RVA-09, RVA-10, RVA-11**. The Round B
> artifacts (`ORPHAN_FORCED` w_gate FSM state, fabricated orphan-W synthetic-BID, the 8-cycle
> `W_GATE_ORPHAN_THRESHOLD`, the `AGE_MAX` aging override, the 24583/24576/7 cycle math, and the
> shared `fabric_fatal_o[3]` cause bitmap) are **withdrawn** and replaced as specified below.
> The Round B `W_GATE_ORPHAN_THRESHOLD=8` and the orphan-W synthetic-B FSM (§7 of Round B) are
> removed entirely; see §7 (history) for the withdrawal rationale.

## 1. FSMs

| FSM | Owner | States | Notes |
|---|---|---|---|
| arbiter FSM | cbb_round_robin_arbiter + Q_HIGH=4 quota wrapper (reused) + Round C3B safety-property state | RR pointer + HIGH-quota counter + per-requester `lost_opp[N]` counter + `forced_grant_pending[N]` | **opportunity-bounded fairness as an INDUCTIVE SAFETY property** (REQ-M10-F11; MAS §5; Round C3B RA-02). Three windows: both-HIGH → same-class RR (`SAME_CLASS_MAX=1`); single-HIGH → HIGH-quota `Q_HIGH=4` caps the single HIGH then force-grants the non-HIGH (`HIGH_RIVAL_MAX=4`); none-HIGH → same-class RR. Per-requester `lost_opp[N]` NEVER exceeds the bound; on reaching it, `forced_grant_pending[N]` raises and the next accepted-grant-opportunity MUST accept N. Forced-waiter withdrawal escape (RA-05): if the forced waiter de-asserts VALID or loses eligibility, the reservation cancels and the HIGH requester is NOT permanently blocked. Frozen priority (RA-09, high→low): security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` → normal quota/RR. Quota re-arms ONLY on the forced-grant handshake. NO aging override, NO AGE_MAX. NO `eventually` in any SVA. |
| write_owner_lock FSM | fabric top | IDLE/OWNED_W/DRAIN_W | AW-accepted master owns until its WLAST (unchanged from Round B). |
| response_route FSM | fabric top | IDLE/B_PENDING/R_PENDING | BID/RID scoreboard-based + epoch check (C-08) (unchanged). |
| timeout FSM | fabric top (per master, per slot) | IDLE/COUNTING/TIMEOUT/SYNTH_RESP | 1024-cycle bound + C-10 synthetic terminal (REQ-M10-F07). **Freezes on first terminal per slot (RVA-10).** |
| WLAST_stall FSM | fabric top (per slot) | IDLE/W_BEAT_OWED/WLAST_DONE | watchdog starts at AW-accept (REQ-M10-F12). **Freezes on first terminal per slot (RVA-10).** |
| scoreboard_entry FSM | per 24-entry slot | FREE/ALLOC_ISSUED/ALLOC_DONE/SYNTH_FROZEN/SYNTH_SENT/RELEASED | C-08 epoch stamp + C-10 slot release; **one-B-per-AW + freeze-on-first-terminal** (RVA-10). |
| w_gate (NOT an FSM — registered-output gate) | fabric top (per master) | — (no FSM states) | `WREADY_N` is a **registered output** that is a combinational read of the AW-scoreboard state (SYS-055). No GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED states. A small `w_wait_cnt[N]` monitor counter drives the AW-priority-boost trigger only. (RVA-08/09.) |

> **Removed FSMs (Round C1):**
> - **orphan_W FSM** (Round B IDLE/ORPHAN_DETECT/POISON_B) — **WITHDRAWN** (RVA-06). Orphan-W is no
>   longer a terminal path; WVALID-before-AW is backpressured + AW-priority-boosted (RVA-07). The
>   orphan_W FSM does not exist in Round C1.
> - **w_gate FSM** (Round B GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED) — **WITHDRAWN** (RVA-08/09). Replaced
>   by a registered-output gate (no FSM states). See §10.
> - **arbiter aging override** (Round B AGE_MAX=3 saturation FSM) — **WITHDRAWN**. Forced-grant
>   replaces aging; see §1 arbiter row + §11.

## 2. write_owner_lock transition table

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | RR grants master N AW | OWNED_W(N) | latch write_owner=N |
| OWNED_W(N) | master N WLAST handshake | IDLE | release write_owner |
| OWNED_W(N) | other master W (illegal) | OWNED_W(N) | raise first-fault; block |

## 3. Timeout transition table (per master, per slot; C-10 synthetic terminal, RVA-10 freeze-on-first)

| Current | Encoding | Event | Next | Action |
|---|---|---|---|---|
| IDLE | 2'b00 | master request issued to slave (slot ALLOC_ISSUED) | COUNTING | start count_q |
| COUNTING | 2'b01 | slave response received AND epoch matches entry.epoch | IDLE | clear count_q; slot FREE |
| COUNTING | 2'b01 | slave response received AND epoch mismatches entry.epoch | IDLE | C-08: DROP response; raise fatal (cause=PROTOCOL (stale-epoch), `fabric_fatal_cause_o==3'b010`); first-fault; slot stays ALLOC (waiting for valid or timeout); do NOT deliver to master |
| COUNTING | 2'b01 | count_q >= 1024 (FABRIC_TIMEOUT) AND slot is not already frozen | TIMEOUT | **L-03: `>=` (not `==`); `count_q` is `>=11-bit` (max 2047 > 1024) so the terminal is representable and no wrap can skip it.** TIMEOUT substate; raise fatal (cause=TIMEOUT (service-timeout), `fabric_fatal_cause_o==3'b011`); pick synth kind (DECERR for decode/firewall cause, SLVERR for service) — see §3.2; **latch slot.frozen<=1 (RVA-10)** |
| TIMEOUT | 2'b10 | synthesize DECERR (cause=decode-miss/firewall) | SYNTH_RESP | drive BRESP/RRESP=3 to original master with BID=same as the accepted AW's ID + epoch; poison=1 on R |
| TIMEOUT | 2'b10 | synthesize SLVERR (cause=service-timeout) | SYNTH_RESP | drive BRESP/RRESP=2 to original master with BID=same as the accepted AW's ID + epoch; poison=1 on R |
| SYNTH_RESP | 2'b11 | synthetic terminal accepted by master (BVALID&BREADY or RVALID&RLAST&RREADY) | IDLE | mark slot RELEASED; clear count_q; raise first-fault if not already |
| (any non-IDLE for this slot) | — | slot.frozen==1 already latched | (hold / no second synth) | **RVA-10:** any further watchdog/timeout event for this slot is a no-op; no second synth terminal is ever emitted; a late real B/R is logged as cause=PROTOCOL (late-real-after-synth = integrity violation; see §3.1 and §11) fatal but produces no second completion |

### 3.1 Synthetic-terminal + slot release semantics (C-10 / REQ-M10-F07) + RVA-10 freeze-on-first

- After SYNTH_RESP completes (accepted by master), the scoreboard slot is RELEASED.
- **First-terminal freeze (RVA-10):** on the FIRST timeout-terminal event for a slot, the slot's
  `frozen` latch is set. While `frozen==1`:
  - the per-slot `count_q` of the timeout FSM STOPS (does not continue counting, cannot re-fire).
  - the per-slot `WLAST_stall` FSM watchdog (§8) STOPS (`wstall_count_q` freezes; cannot fire a
    second SLVERR).
  - no second synthetic terminal of ANY kind can be emitted for this slot.
  This explicitly resolves RVA-10 (per-slot 1024-cyc timeout vs 256-cyc WLAST-stall both firing on
  the same slot → two synth terminals → `assert_m10_synth_terminal_unique_per_slot_13` violation).
- If a real late B/R for that slot arrives AFTER SYNTH_SENT: log as fatal first-fault
  (cause=PROTOCOL — late-real-after-synth is an integrity violation (B-without-accepted-AW-context
  category under the G3 Round C1 reconciliation 2026-07-12 canonical enum);
  `fabric_fatal_cause_o==3'b010`, see §11 enum) tagged with epoch; MUST NOT deliver a
  second completion to the master; slot remains RELEASED.
- For a timed-out READ: the synthetic response is a SINGLE beat with RLAST=1, poison=1 (the
  master's R-channel accepts exactly one terminal beat).
- Fatal-vs-recoverable split: SYNTH_RESP itself is RECOVERABLE for the master (it gets a terminal
  completion, can free its scoreboard, can issue new transactions); the underlying timeout + any
  late_real_after_synth is FATAL at the fabric level (M05 first-fault, and if the cause correlates
  with a security violation such as the firewall `2'b11` reserved encoding, M03 LOCKED_FAIL_STOP).
  The split lets the master make forward progress while the fabric flags the fault.

### 3.2 DECERR vs SLVERR cause mapping (per §6 enum + freeze)

- DECERR (BRESP/RRESP=2'b11): decode-miss (M10 LUT) OR firewall_decision=DENY_DEVERR.
- SLVERR (BRESP/RRESP=2'b10): service-timeout OR firewall_decision=DENY_SLVERR.
- When the cause is a timeout: the slot.frozen latch is set on the TIMEOUT→SYNTH_RESP transition
  (RVA-10). When the cause is decode-miss/firewall-deny (deterministic, no race), the slot also
  sets frozen on the same transition for uniform one-B-per-AW semantics.

## 4. Invariants

- write_owner is unique at any time (no cross-master W interleave).
- **Arbiter bounded service — INDUCTIVE SAFETY property (REQ-M10-F11, MAS §5 Round C3B RA-02 form)**:
  the fairness contract is the forbidden-state invariant `lost_opp[N] <= {HIGH_RIVAL_MAX=4,
  SAME_CLASS_MAX=1}`. Three windows (RA-03/04): both-HIGH → same-class RR (`SAME_CLASS_MAX=1`);
  single-HIGH → HIGH-quota `Q_HIGH=4` caps the single HIGH then force-grants the non-HIGH
  (`HIGH_RIVAL_MAX=4`); none-HIGH → same-class RR. On reaching the bound, `forced_grant_pending[N]`
  raises and the next accepted-grant-opportunity MUST accept N. A slot-full cycle is NOT an
  accepted-grant-opportunity; the next free slot is **reserved** for the forced-grant winner (HIGH
  cannot refill it) — this eliminates the Round-B refill race (RVA-04). **Forced-waiter withdrawal
  escape (RA-05):** if the forced waiter de-asserts VALID or loses grant-eligibility, the reservation
  is CANCELLED, `lost_opp[N]` resets to 0, `forced_grant_pending[N]` clears — a HIGH requester is NOT
  permanently blocked. **There is NO `eventually` in any SVA** (the Round-C1 `eventually[0:N]` form
  is withdrawn, RA-02). The Round-B 24583/24576/7 cycle math is withdrawn from the FSM (MAS §5
  carries the historical note). Formal proof remains the HONEST OBLIGATION `OI-M10-ARB-BSV-01`
  (NOT yet proven, do not cite as proven).
- **L-02 reaffirmation (Round C3F):** `assert_m10_opportunity_bound_safety` fairness (`lost_opp[N] <= HIGH_RIVAL_MAX=4 / SAME_CLASS_MAX=1`) is an OBLIGATION, NOT YET PROVEN — it stays open as `OI-M10-ARB-BSV-01`, close_by G4 via a JasperGold BMC + k-induction proof of the inductive-safety SVA. No prose or assertion table entry may cite it as proven until that JasperGold evidence lands.
- Timeout bounded at 1024 cycles (frozen).
- Stale/cross-master B/R response = fatal first-fault (cause=PROTOCOL (stale-epoch)).
- **One-B-per-AW + freeze-on-first-terminal (RVA-10)**: each accepted AW produces EXACTLY ONE B
  (same ID + epoch). On the FIRST terminal (real or synthetic) for a slot, the per-slot `frozen`
  latch is set; no second terminal of any kind can be emitted for that AW. Late real responses
  after SYNTH_SENT are fatal-but-silent (no second completion).
- **L-02 W-gate (REQ-M10-F13 Round C1)**: W beats are forwarded by the W mux only when
  `w_gate_for_owner[N]==1` (matching AW scoreboard entry exists). When a W arrives with no matching
  AW slot, `WREADY_N` is registered-low (backpressure) AND the AW-accept for master N is
  priority-boosted so the AW lands and creates the context. **There is no orphan-W terminal path
  and no orphan-W FSM in Round C1** (RVA-06/07).

## 5. C-10 scoreboard timeout — slot state machine (REQ-M10-F07, RVA-10 freeze-on-first)

Per-slot FSM (one of 24):

| State | Encoding | Meaning |
|---|---|---|
| FREE | 3'b000 | slot available |
| ALLOC_ISSUED | 3'b001 | AW/AR accepted from master; issued downstream; count_q running |
| ALLOC_DONE | 3'b010 | (write path only) WLAST received; waiting for slave B |
| SYNTH_FROZEN | 3'b011 | a terminal (real or synthetic) has been emitted for this slot; per-slot watchdogs frozen (RVA-10) |
| SYNTH_SENT | 3'b100 | synthetic terminal accepted; slot pending release |
| RELEASED | 3'b101 | transient back to FREE on next cycle |

> The Round B `POISONED` state (3'b011) is renamed `SYNTH_FROZEN` in Round C1 to express the
> RVA-10 freeze semantics explicitly. The encoding is unchanged.

| Current | Event | Next | Action |
|---|---|---|---|
| FREE | AW-accept (write) or AR-accept (read) from master N | ALLOC_ISSUED | stamp {owner=N, axi_id, epoch=mN_epoch_i, kind=W/R, frozen=0}; start count_q |
| ALLOC_ISSUED | (write) WLAST handshake | ALLOC_DONE | continue count_q |
| ALLOC_ISSUED/ALLOC_DONE | slave response (B or R) AND epoch matches | SYNTH_FROZEN | forward response to master; clear count_q; latch frozen=1 (RVA-10: prevents any further synth for this slot) |
| ALLOC_ISSUED/ALLOC_DONE | slave response AND epoch mismatches | (hold state) | C-08: drop response; cause=PROTOCOL (stale-epoch) fatal; first-fault; do NOT deliver to master; (slot is NOT yet frozen — still waiting for valid response or timeout) |
| ALLOC_ISSUED/ALLOC_DONE | count_q >= 1024 (FABRIC_TIMEOUT) AND frozen==0 | SYNTH_FROZEN | **L-03: `>=`, `count_q` `>=11-bit`.** cause=TIMEOUT (service-timeout) fatal; pick synth kind (DECERR or SLVERR per §3.2); latch frozen=1; transition through TIMEOUT→SYNTH_RESP per §3 |
| ALLOC_ISSUED/ALLOC_DONE | wstall_count_q >= 256 (WLASTStallTimeout, §8) AND frozen==0 | SYNTH_FROZEN | **L-03: `>=`, `wstall_count_q` `>=9-bit`.** cause=TIMEOUT (WLAST-stall) fatal; synthesize SLVERR per §3; latch frozen=1 |
| SYNTH_FROZEN | synth terminal accepted by master | SYNTH_SENT | RELEASED on next cycle |
| SYNTH_SENT | any | RELEASED | free slot for reuse (frozen bit cleared on RELEASE→FREE) |
| RELEASED | any | FREE | free slot for reuse |
| SYNTH_FROZEN (already frozen) | real late B/R for this slot after frozen latched | (hold SYNTH_FROZEN) | cause=PROTOCOL (late-real-after-synth = integrity violation, B-without-accepted-AW-context category) fatal; MUST NOT deliver second completion |

Entry/exit actions per state are part of §3. Bindable assertion: `assert_m10_synth_terminal_unique_per_slot_13` — a slot produces at most one of {real response, synthetic response}; **added in Round C1: `assert_m10_timeout_count_freezes_on_synth_27`** — once `slot.frozen==1`, neither `count_q` nor `wstall_count_q` may increment, and no second synth terminal may be emitted.

## 6. C-08 epoch-stamped scoreboard (REQ-M10-F06)

Every scoreboard entry stores `{owner, AXI ID, epoch[15:0], state, kind, frozen}`. The epoch is
stamped at AW/AR-accept from `m0_epoch_i` (owner=M0) or `m1_epoch_i` (owner=M1). AXI sideband
carries epoch[15:0] on returned B/R (per Domain 1's `axi4_1024_project.yaml`); M10 compares the
response's sideband epoch against the stamped epoch.

On mismatch:
1. DROP the response (NOT delivered to master).
2. Raise fatal with `fabric_fatal_cause_o==3'b010` (PROTOCOL — stale-epoch is a protocol cause under the G3 Round C1 reconciliation 2026-07-12 canonical 5-value enum; see §11 enum).
3. First-fault to M05 tagged with {owner, axi_id, stamped_epoch, response_epoch}.
4. Slot stays in its current state (waiting for either a valid response or timeout→synthetic).

This prevents a stale pre-reset response from being delivered to a master in a new epoch.
Bindable: `assert_m10_stale_response_fatal_4` (carried over, refined): on any returned B/R, if
response_epoch != entry.epoch -> response is dropped AND `fabric_fatal_cause_o==PROTOCOL (3'b010)` pulses
within 1 cycle AND master does not observe a valid B/R.

## 7. Orphan-W policy — WITHDRAWN in Round C1 (RVA-06, RVA-07)

> **HISTORY / WITHDRAWN.** Round A/B 2026-07-12 specified an orphan-W FSM
> (IDLE/ORPHAN_DETECT/POISON_B) that synthesized a DECERR B with a fabricated BID (low-nibble 0xF)
> whenever a W-channel beat arrived with no matching AW scoreboard entry, after an 8-cycle
> `W_GATE_ORPHAN_THRESHOLD` timeout. This is **withdrawn in Round C1** because:
>
> - **RVA-06 (CRITICAL):** AXI4 AW and W are independent channels — WVALID-before-AW is **NOT a
>   protocol error**, it is a normal ordering permitted by AMBA. Fabricating a B for a W whose AW
>   has not yet been accepted violates the AXI4 rule "B requires an accepted AW" and fabricates a
>   BID that collides with live ID pools (GPGPU 0x0F, HIPI 0x17). The fabricated B can complete
>   the wrong in-flight transaction (spurious DECERR / double completion / silent-corruption
>   precursor).
> - **RVA-07 (CRITICAL):** the 8-cycle `W_GATE_ORPHAN_THRESHOLD` was derived from the unsaturated
>   `W_max_awar=7`, but the same MAS admitted the AW could wait up to 24583 cyc when saturated.
>   A valid W whose AW was merely CDC-delayed (not absent) got misclassified orphan-W at cycle 8 →
>   DECERR B for an ID with no AW yet → master fatal / deadlock under exactly the saturation
>   scenario where the W-gate matters.
>
> **Round C1 replacement (RVA-06 + RVA-07 fix):** WVALID-before-AW is handled as a **progress path,
> not a terminal**:
>
> 1. The w_gate (§10) holds `WREADY_N=0` (registered) so the W is backpressured (does not enter the
>    fabric, does not consume a slot, is NOT absorbed, NOT dropped).
> 2. Simultaneously the w_gate monitor counter `w_wait_cnt[N]` triggers an **AW-priority-boost** for
>    master N: the arbiter reserves the next free slot for N's AW and force-advances N's AW-accept
>    so the AW lands and creates the scoreboard context (RVA-07 fix).
> 3. Once the AW slot exists, `w_gate_for_owner[N]==1` and the W advances normally.
>
> There is NO orphan-W FSM in Round C1, NO fabricated BID, NO synthetic DECERR for W-without-AW, NO
> `W_GATE_ORPHAN_THRESHOLD`. The `assert_m10_orphan_w_poison_decerr_14` assertion is **withdrawn**
> (see §9). The w_gate assertion `assert_m10_aw_before_w_owner_gate_24` is retained but restated
> in §10 to match the registered-output form (no FSM, no 8-cycle terminal).

## 8. WLAST-stall watchdog (REQ-M10-F12, RVA-10 freeze-on-first)

The W-beat-stall watchdog is owned by the per-slot WLAST_stall FSM. Its `wstall_count_q` starts at
AW-accept (when the W beat is owed), NOT at slave-W-request. **L-03 (C3G): `wstall_count_q` is
declared `>=9-bit` (`wstall_count_q[8:0]`, max 511 > WLASTStallTimeout=256), counter-from-0, and the
terminal compare is `>=` (not `==`) so a skipped exact value cannot escape the guard and no wrap can
occur before freeze (`assert_m10_wstall_count_q_no_wrap`).**

| Current | Encoding | Event | Next | Action |
|---|---|---|---|---|
| IDLE | 1'b0 | AW-accept for this slot (write) | W_BEAT_OWED | wstall_count_q=0; start counting |
| W_BEAT_OWED | 1'b1 | WLAST handshake (master side) AND slot.frozen==0 | WLAST_DONE | stop wstall_count_q |
| W_BEAT_OWED | 1'b1 | wstall_count_q >= WLASTStallTimeout (256 cycles) AND slot.frozen==0 | WLAST_DONE (force) | **L-03: `>=`, `wstall_count_q` `>=9-bit`.** cause=TIMEOUT (WLAST-stall) fatal (`fabric_fatal_cause_o==3'b011`); synthesize SLVERR per §3; latch slot.frozen=1 (RVA-10) |
| W_BEAT_OWED | 1'b1 | slot.frozen==1 (already frozen by the per-slot timeout FSM, §3) | WLAST_DONE (no-op) | **RVA-10 freeze:** the WLAST-stall watchdog MUST NOT emit a second synth terminal once frozen; treat as already-serviced |

The watchdog therefore covers the case where the master accepts AW but then never (or slowly) drives
the corresponding W beats — the fabric does NOT hang indefinitely waiting for WLAST. **The
freeze arc (RVA-10) prevents the WLAST-stall watchdog (256 cyc) and the per-slot timeout (1024 cyc)
from both firing on the same slot and emitting two synth terminals** — whichever fires first latches
`slot.frozen`, and the other becomes a no-op.

## 9. Bindable assertion IDs (consolidated, Round C1)

| ID | Assertion | REQ | Round C1 status |
|---|---|---|---|
| assert_m10_aw_owner_lock_through_wlast_1 | write_owner unique until WLAST handshake | REQ-M10-F02 (SYS-051) | retained |
| assert_m10_no_cross_master_w_interleave_2 | cross-master W during OWNED_W raises first-fault | REQ-M10-F02 | retained |
| assert_m10_bid_rid_route_valid_3 | B/R responses route only by valid BID/RID context | REQ-M10-F03 | retained |
| assert_m10_stale_response_fatal_4 | stale/cross-master OR stale-epoch response = dropped + fatal (cause=PROTOCOL (stale-epoch)) first-fault; not delivered to master | REQ-M10-F03/F06 (C-08) | retained, cause-enum updated |
| assert_m10_denied_write_full_burst_decerr_5 | denied write absorbs full W burst then single DECERR | REQ-M10-F04 | retained |
| assert_m10_rr_bounded_fp_6 | LEGACY ALIAS (Round C3B RA-10/11/12) — formerly "RR + bounded FP within Q_HIGH=4 + force-grant opportunity bound"; now an alias cross-ref pointing at the canonical `assert_m10_opportunity_bound_safety` (same-class RR sub-property: `lost_opp[N] <= SAME_CLASS_MAX=1`). One canonical assertion, one proof obligation. | REQ-M10-F01/F11 (SYS-047) | alias — canonical is `assert_m10_opportunity_bound_safety` |
| assert_m10_timeout_bounded_7 | timeout within 1024 cycles raises first-fault (cause=TIMEOUT (service-timeout)) | REQ-M10-F05 | retained, cause-enum updated |
| assert_m10_no_combinational_ready_loop_8 | arbiter grant registered; no comb READY loop (SYS-055) | REQ-M10-F01 (SYS-055 WPB-03) | retained |
| assert_m10_epoch_stamped_on_alloc_9 | every scoreboard entry gets {owner, axi_id, epoch, kind, frozen=0} stamped at alloc | REQ-M10-F06 (C-08/C-09) | retained, frozen field added |
| assert_m10_epoch_mismatch_drops_fatal_10 | response epoch != entry epoch -> drop + cause=PROTOCOL (stale-epoch) fatal + first-fault; master observes no valid response | REQ-M10-F06 | retained, cause-enum updated |
| assert_m10_synth_terminal_unique_per_slot_13 | a slot produces at most one of {real response, synthetic response} (RVA-10) | REQ-M10-F07 (C-10) | retained, RVA-10 freeze enforces |
| assert_m10_synth_decerr_on_decode_or_deverr_15 | synthetic terminal on decode-miss or firewall_decision=DENY_DEVERR is DECERR (resp=3); cause=PROTOCOL (decode-miss / firewall-DENY) or TIMEOUT (service-timeout) | REQ-M10-F07/F09 (C-10) | retained, cause-enum updated |
| assert_m10_synth_slverr_on_service_timeout_16 | synthetic terminal on service-timeout or firewall_decision=DENY_SLVERR is SLVERR (resp=2); cause=TIMEOUT (service-timeout) or PROTOCOL (firewall-DENY) | REQ-M10-F07/F09 (C-10) | retained, cause-enum updated |
| assert_m10_synth_read_single_beat_rlast_17 | synthetic terminal for a timed-out READ is a single beat, RLAST=1, poison=1 | REQ-M10-F07 (C-10) | retained |
| assert_m10_late_real_after_synth_is_fatal_no_double_18 | real late B/R after SYNTH_SENT is cause=PROTOCOL (late-real-after-synth integrity violation) fatal first-fault AND produces no second completion | REQ-M10-F07 (C-10) | retained, cause-enum updated |
| ~~assert_m10_orphan_w_poison_decerr_14~~ | ~~orphan W -> DECERR B + fatal + first-fault~~ | ~~REQ-M10-F08~~ | **WITHDRAWN Round C1 (RVA-06/07)** |
| assert_m10_firewall_enum_reserved_is_fatal_19 | firewall_decision_i==2'b11 -> cause=SECURITY fatal + no forward + slot frozen (only the firewall `2'b11` reserved encoding is SECURITY; deterministic DENY_DEVERR/DENY_SLVERR is PROTOCOL) | REQ-M10-F09 | retained, cause-enum updated |
| assert_m10_decode_miss_is_decerr_20 | unmapped-address / decode-miss -> DECERR (M10 address-decode LUT, not firewall) | REQ-M10-F10 | retained |
| assert_m10_wlast_stall_starts_at_aw_accept_21 | wstall_count_q starts at AW-accept, not at slave-W-request | REQ-M10-F12 | retained |
| assert_m10_wlast_stall_timeout_to_synth_22 | wstall_count_q >= 256 (L-03 `>=`, `>=9-bit`) AND slot.frozen==0 -> cause=TIMEOUT (WLAST-stall) + SLVERR synth + slot release + frozen latch | REQ-M10-F07/F12 | retained, RVA-10 freeze added, cause-enum updated, L-03 `>=`+width |
| assert_m10_arb_bounded_service_23 | LEGACY ALIAS (Round C3B RA-10/11/12) — formerly the Round-C1 canonical fairness assertion with the `eventually[0:OPP_BOUND_*]` SVA; now an alias cross-ref pointing at the canonical `assert_m10_opportunity_bound_safety` (the inductive-safety rewrite, NO `eventually`). The `eventually` form is WITHDRAWN (RA-02). | REQ-M10-F11 (SYS-047) — formal-proof OBLIGATION OI-M10-ARB-BSV-01 (NOT yet proven) | alias — canonical is `assert_m10_opportunity_bound_safety` |
| **assert_m10_opportunity_bound_safety** | CANONICAL inductive-safety fairness assertion (Round C3B RA-02/RA-10/11/12). `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR — both-HIGH or both-EQUAL); on reaching the bound, the next accepted-grant-opportunity MUST accept N (`forced_grant_pending[N]`). NO `eventually` — BMC + k-inductible directly. SVA template in MAS §5.3. | REQ-M10-F11 (SYS-047) — formal-proof OBLIGATION OI-M10-ARB-BSV-01 (NOT yet proven; HONEST) | **NEW Round C3B (RA-02/RA-10/11/12)** |
| **assert_m10_forced_reservation_cancelled_on_withdrawal** | RA-05 deadlock fix: when `forced_grant_pending[N]==1` AND requester N de-asserts VALID or loses grant-eligibility, within 1 cycle `forced_grant_pending[N]` clears AND `lost_opp[N]` resets to 0 AND the HIGH-quota re-arms — a HIGH requester is NOT permanently blocked. | REQ-M10-F11 (SYS-047, RA-05) | **NEW Round C3B (RA-05)** |
| assert_m10_aw_before_w_owner_gate_24 | every W beat forwarded by the W mux has w_gate_for_owner[N]==1 (matching AW scoreboard entry exists); WREADY_N is registered (SYS-055, RVA-08); see §10 | REQ-M10-F13 (SYS-051, L-02) | rewritten Round C1 (registered-output form) |
| **assert_m10_timeout_count_freezes_on_synth_27** | once slot.frozen==1 (latched on the first terminal — real or synthetic — for that slot), neither count_q nor wstall_count_q may increment AND no second synth terminal of any kind may be emitted | REQ-M10-F07/F12 (RVA-10) | **NEW Round C1 (RVA-10)** |
| **assert_m10_wready_n_registered_28** | WREADY_N is a registered output (no combinational READY loop on the W channel); SYS-055 WPB-03 | REQ-M10-F13 (SYS-055) | **NEW Round C1 (RVA-08)** |
| **assert_m10_fatal_cause_enum_mutex_29** | fabric_fatal_cause_o is one-hot within the G3 Round C1 reconciliation 2026-07-12 canonical 5-value enum {NONE=000, SECURITY=001, PROTOCOL=010, TIMEOUT=011, RESERVED=100} with 3'b101/3'b110/3'b111 reserved-illegal (no bit reuse, RVA-11; Decision 1) | REQ-M10-F09/F13 (RVA-11) | **NEW Round C1 (RVA-11)** |
| **assert_m10_no_synth_b_without_aw_30** | every synthesized B (C-10 or firewall-deny path) has a matching accepted AW scoreboard entry at synth time (BID == AW ID + epoch); no fabricated BID, no B-without-AW | REQ-M10-F07/F13 (RVA-06) | **NEW Round C1 (RVA-06)** |
| **assert_m10_first_fault_payload_hold_until_ack** | **C3G H-01.A**: while `m10_first_fault_valid_o` is high, the payload bundle `{m10_first_fault_code_o, m10_first_fault_reqid_o, m10_first_fault_addr_o, m10_first_fault_syndrome_o}` is bit-stable until the LEG_MEM/CDC-05 ack; one un-ACKed event; `m10_first_fault_code_o` = frozen `fabric_fatal_cause_o`→code map (SECURITY→0x40, PROTOCOL→0x32, TIMEOUT→0x6A, RESERVED→0x40); reqid = offending slot AXI ID (txn) / 0xF6 (non-txn) | REQ-M10-F15 (C3G H-01.A) | **NEW C3G (H-01.A)** |
| **assert_m10_count_q_no_wrap** | **L-03 (C3G)**: `count_q` (`>=11-bit`) counter-from-0, terminal `count_q >= FABRIC_TIMEOUT (1024)` (`>=`, not `==`), never wraps past 2047 before freeze/clear (2^11 > 1024) | REQ-M10-F05/F07 (L-03) | **NEW C3G (L-03)** |
| **assert_m10_wstall_count_q_no_wrap** | **L-03 (C3G)**: `wstall_count_q` (`>=9-bit`) counter-from-0, terminal `wstall_count_q >= WLASTStallTimeout (256)` (`>=`, not `==`), never wraps past 511 before freeze/clear (2^9 > 256) | REQ-M10-F07/F12 (L-03) | **NEW C3G (L-03)** |

## 10. L-02 AW-before-W w_gate — registered-output form (REQ-M10-F13, RVA-08/09)

> **Round C1 form.** The Round B w_gate FSM (GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED) is WITHDRAWN.
> The w_gate is no longer an FSM — it is a single **registered-output gate** plus a small monitor
> counter for the AW-priority-boost trigger. (RVA-08/09.)

### 10.1 w_gate signal definition

`w_gate_for_owner[N]` (per master, N ∈ {M0, M1}) is a **combinational wire** that is a pure
function of the AW scoreboard state:

```
w_gate_for_owner[N] = ∃ slot : slot.owner==N ∧ slot.kind==W ∧ slot.state ∈ {ALLOC_ISSUED, ALLOC_DONE}
```

The W mux only forwards `WVALID_N & WREADY_N` when `w_gate_for_owner[N]==1`. Therefore every W beat
that crosses into the fabric downstream has, by construction, a matching live AW entry — closing
L-02.

### 10.2 WREADY_N — registered output (RVA-08, SYS-055)

`WREADY_N` is a **registered output** (driven by a flip-flop, NOT by a combinational decode of
WVALID/slave-WREADY). On each clk_mem edge:

```
WREADY_N <= w_gate_for_owner[N]                  // registered form
         AND (downstream W FIFO not full)         // registered skid-buffer full flag
         AND (write_owner == N OR write_owner == X)  // owner-lock respecting
```

This guarantees there is **no combinational WVALID/WREADY loop** on the W channel (SYS-055 WPB-03,
RVA-08). The bindable form is `assert_m10_wready_n_registered_28` (§9). The 1-cycle register
latency is already budgeted in datapath.md §1 (1-cycle AW/W/B/AR/R mux register per channel).

### 10.3 w_wait_cnt[N] monitor + AW-priority-boost (RVA-07)

A small per-master counter `w_wait_cnt[N]` (4-bit) increments on each cycle that
`WVALID_N==1 AND w_gate_for_owner[N]==0` (i.e., a W is waiting and no AW context exists yet). When
`w_wait_cnt[N] >= W_AW_BOOST_THRESHOLD` (frozen = 1 cycle — the boost fires as soon as a W is
observed without context, so that the AW-accept for N is priority-advanced into the next free
slot), the w_gate asserts `aw_boost_req[N]=1` to the arbiter. The arbiter then:

1. Reserves the next free scoreboard slot for N's pending AW (HIGH cannot refill it — §11 reserve rule).
2. Force-advances N's AW-accept on the next cycle so the AW lands and creates the context.

Once the AW slot exists, `w_gate_for_owner[N]==1`, `WREADY_N` can rise (registered), and the W
advances. `w_wait_cnt[N]` clears on the WLAST handshake that closes the AW owner lock.

> **No terminal, no 8-cycle timeout, no orphan-W handoff.** The monitor counter exists ONLY to
> drive the AW-priority-boost trigger — it never synthesizes a B, never classifies the W as
> orphan, and has no maximum-value terminal arc. WVALID-before-AW is a progress path, not a fault
> (RVA-06/07).

### 10.4 Invariants (revised Round C1)

- `WREADY_N` is a registered output (no comb READY loop, SYS-055).
- `w_gate_for_owner[N]` is a pure function of the AW scoreboard state.
- A W beat forwarded downstream always has a live AW slot for its master (L-02 closed).
- A W with no matching AW slot is backpressured (registered WREADY_N=0) AND triggers
  AW-priority-boost; it is never absorbed, dropped, or synth-terminated.
- There is no `W_GATE_ORPHAN_THRESHOLD` and no `ORPHAN_FORCED` state in Round C1.

Bindable: `assert_m10_aw_before_w_owner_gate_24`, `assert_m10_wready_n_registered_28`,
`assert_m10_no_synth_b_without_aw_30` (§9).

> **Canonical no-B-without-AW invariant cross-ref (RVDr-03 unification 2026-07-12).**
> The canonical architectural invariant is **"no B is ever generated without an accepted
> AW context; no BID is ever fabricated or reserved outside the master's real ID pool."**
> It is expressed as two PAIRED bindable assertion IDs (same invariant, two angles) that
> MUST stay byte-consistent:
>   - `assert_m10_no_synth_b_without_aw_30` — the synth-path-specific form (every
>     synthesized B on the C-10 or firewall-deny path matches an accepted AW scoreboard
>     entry at synth time; no fabricated BID, no B-without-AW). Canonical reference:
>     **FSM.md §9 (table row) + §10.4 (this section)**.
>   - `assert_m10_no_b_without_aw_context_14b` — the pure master-observable invariant
>     (the fabric NEVER asserts BVALID without a live AW context for that BID; no BID is
>     ever fabricated). Canonical reference: **verification.md §1**.
> Both files cross-reference the SAME canonical invariant; the two IDs are deliberately
> paired, not renamed, to avoid disturbing the Round C1 assertion tables. If either file
> is edited, the other MUST be kept consistent (see verification.md §1 for the mirror
> cross-ref).

## 11. fabric_fatal_cause_o — mutually-exclusive enum (RVA-11; canonical 5-value form, G3 Round C1 reconciliation 2026-07-12 Decision 1)

The Round B shared `fabric_fatal_o[3]` cause bitmap (security / orphan-W / timeout / late-real
sharing bits) is **WITHDRAWN**. Round C1 introduces a single 3-bit mutually-exclusive fatal-cause
enum port `fabric_fatal_cause_o[2:0]` (alongside the 1-bit sticky `fabric_fatal_o` pulse). **The
G3 Round C1 reconciliation 2026-07-12 (Decision 1) freezes the canonical 5-value form below** —
the earlier Round C1 wider 8-value form (STALE_EPOCH / DECODE_OR_FIREWALL / SERVICE_TIMEOUT /
WLAST_STALL) is collapsed into the PROTOCOL and TIMEOUT buckets. Each distinct cause has a distinct
enum value — **NO bit reuse**. The enum values are frozen as:

| `fabric_fatal_cause_o[2:0]` | Symbolic | Source FSM section | Meaning |
|---|---|---|---|
| `3'b000` | NONE | — | no fatal cause captured (reset value; sticky-cause register reads NONE before any fatal); NO cause maps to NONE except "no fatal" |
| `3'b001` | SECURITY | §5 firewall-reserved arc; SYS-008/009 | firewall_decision_i==2'b11 (reserved/illegal firewall encoding) / strap-invalid / security-class; the firewall is the security owner (SYS docs). Only the firewall reserved encoding is SECURITY; deterministic DENY_DEVERR/DENY_SLVERR is PROTOCOL (not SECURITY). |
| `3'b010` | PROTOCOL | §6 + §3 epoch-mismatch arc, §3 synth arc, §5 decode-miss, REQ-M10-F09/F10; late-real-after-synth | stale-epoch response (response.epoch != entry.epoch, C-08); decode-miss; firewall-DENY (DEVERR or SLVERR) terminal-cause; late-real-after-synth (integrity violation); any B-without-accepted-AW-context integrity violation. (Formerly split across the Round C1 STALE_EPOCH + DECODE_OR_FIREWALL + late-real buckets — all collapsed to PROTOCOL by Decision 1.) |
| `3'b011` | TIMEOUT | §3 timeout arc; §8 WLAST-stall arc | per-slot count_q >= 1024 (C-10 service-timeout synthetic terminal; L-03 `>=`, `count_q` `>=11-bit`) OR wstall_count_q >= 256 (C-10 WLAST-stall synthetic SLVERR; L-03 `>=`, `wstall_count_q` `>=9-bit`). (Formerly split across the Round C1 SERVICE_TIMEOUT + WLAST_STALL buckets — both collapsed to TIMEOUT by Decision 1.) |
| `3'b100` | RESERVED | — | illegal encoding → FATAL fail-closed |
| `3'b101 / 3'b110 / 3'b111` | reserved (illegal) | — | illegal — never emitted by Round C1 logic; if observed, treat as RESERVED and fail-closed. |

**Cause→enum MAPPING (byte-identical across every M10 + SYS file):** stale-epoch→PROTOCOL;
decode-miss→PROTOCOL; firewall-DENY (DEVERR or SLVERR)→PROTOCOL; late-real-after-synth→PROTOCOL;
B-without-AW→PROTOCOL; service-timeout→TIMEOUT; WLAST-stall→TIMEOUT;
firewall-`2'b11`-reserved→SECURITY. NO bit reuse. NO cause maps to NONE except "no fatal." Orphan-W
is withdrawn entirely (Decision 2) — there is NO orphan-W cause and NO orphan-W terminal path.

### 11.1 Stick / first-fault semantics

- `fabric_fatal_o` (1-bit) is the sticky OR of "any cause != NONE has been latched".
- `fabric_fatal_cause_o` (3-bit) is the first-fault cause: latched on the FIRST fatal event after
  reset (or after an M05 authorized clear), held until the next authorized clear. Subsequent
  fatal events still pulse `fabric_fatal_o` but do NOT overwrite the first-fault cause (M05
  first-fault contract).
- All fatal events also produce the M05 first-fault tag `{owner, axi_id, epoch}`.

### 11.2 Bindable

`assert_m10_fatal_cause_enum_mutex_29` — at every cycle, `fabric_fatal_cause_o` is one-hot within
the canonical 5-value table above (i.e., it takes exactly one of the listed values; no two causes
share a bit). `assert_m10_firewall_enum_reserved_is_fatal_19` (§9) is restated:
`firewall_decision_i==2'b11` implies `fabric_fatal_cause_o==SECURITY` within 1 cycle.

## 12. Arbiter FSM detail (opportunity-bounded forced-grant — Round C3B inductive-safety form)

> The Round B `cbb_fixed_priority_arbiter + aging_override` is WITHDRAWN. Round C1 used a single
> `cbb_round_robin_arbiter` wrapped by a Q_HIGH=4 quota + force-grant wrapper with an
> `eventually[0:N]` SVA. **Round C3B (RA-02/03/04/05/09) rewrites the fairness claim as an inductive
> SAFETY property (no `eventually`)** and splits the window into both-HIGH / single-HIGH / none-HIGH.
> See MAS §5 for the bound proof obligation.

### 12.1 State / counters

- `rr_pointer` (1 bit, alternating M0/M1 for same-class RR — both-HIGH or both-EQUAL window).
- `high_quota_cnt` (3-bit saturating, 0..Q_HIGH=4): counts consecutive grants to the SINGLE HIGH
  requester in a single-HIGH window (does NOT increment in the both-HIGH or none-HIGH windows —
  those use same-class RR with `SAME_CLASS_MAX=1`).
- `lost_opp[N]` (per-requester counter, RA-02): the safety-property state variable. Increments on
  accepted-grant-opportunities where N is continuously grant-eligible AND the registered grant
  accepts a DIFFERENT requester; resets to 0 the cycle N itself is granted.
- `forced_grant_pending[N]` (1 bit per requester): asserted when `lost_opp[N] == HIGH_RIVAL_MAX`
  (non-HIGH vs single-HIGH window); reserves the next free slot for N. Clears on the forced-grant
  handshake OR on the §12.5 withdrawal escape.
- `aw_boost_req[N]` (1 bit per master): asserted by the w_gate monitor (§10.3) to force-advance N's
  AW-accept into the next free slot.

### 12.2 Grant decision — frozen priority order (RA-09)

A cycle is an **accepted-grant-opportunity** (`eligible_opp`) IFF ALL of (MAS §5.5):
(i) at least one requester has AWVALID/ARVALID asserted AND is grant-eligible (firewall OK, epoch OK,
not outstanding-response-saturated, has an allocatable scoreboard slot this cycle);
(ii) a free slot is actually allocatable this cycle (FREE OR a slot's terminal-handshake frees it);
(iii) the arbiter's REGISTERED grant decision commits an accepted grant this cycle.

On an accepted-grant-opportunity the arbiter selects the winner by the **frozen priority order
(high→low, RA-09)**:

1. **Security / fatal-cause handling** — a requester the fabric is already committing a fatal or
   security arc on (e.g. `firewall_decision_i==2'b11` reserved SECURITY, fatal-cause in-flight commit)
   is serviced first.
2. **Forced-slot reservation** — `forced_grant_pending[N]==1` for the non-HIGH waiter whose
   `HIGH_RIVAL_MAX=4` has been reached. The non-HIGH waiter is granted this opportunity.
   `high_quota_cnt` re-arms to 0 on the forced-grant handshake. `forced_grant_pending[N]` clears.
   The slot reserved for the forced-grant winner CANNOT be refilled by a HIGH request (eliminates
   the Round-B refill race, RVA-04).
   **RA-09 conflict resolution:** if BOTH `forced_grant_pending[N]` AND `aw_boost_req[M]` are
   asserted, the **forced reservation wins** and `aw_boost_req[M]` **stays asserted**, claiming the
   NEXT free slot after the forced reservation is consumed. aw_boost is NOT lost and NOT reordered
   behind normal RR/quota.
3. **W-before-AW `aw_boost_req[N]`** — a W beat is backpressured waiting for an AW context (§7/§10.3).
   The arbiter reserves the next free slot for that master's AW so the AW lands. Bounded by the W
   backpressure invariants in §10.4 — the boost cannot create a deadlock because it produces a slot
   context that releases the W.
4. **Normal quota / RR**:
   - **Both-HIGH window** (both requesters HIGH): same-class RR with `SAME_CLASS_MAX=1`. The 1-bit RR
     pointer alternates. `Q_HIGH=4` does NOT apply (both are HIGH; neither is "the HIGH rival").
   - **Single-HIGH window** (exactly one requester HIGH): if the HIGH requester is VALID AND
     `high_quota_cnt < Q_HIGH`, grant the HIGH request and increment `high_quota_cnt` on the
     handshake. If `high_quota_cnt == Q_HIGH` and the non-HIGH requester is continuously eligible,
     §12.2.2 forced-grant fires. (This is the only window in which `Q_HIGH` is consumed.)
   - **None-HIGH window** (both EQUAL): same-class RR with `SAME_CLASS_MAX=1` (same as both-HIGH).

The opportunity-counting instant (RA-09) is the cycle the REGISTERED grant decision commits —
`lost_opp[N]` observes the post-registration accepted grant, NOT the raw combinational request.

### 12.3 Bound (inductive-safety form, MAS §5)

- **Non-HIGH requester in a single-HIGH window**: `lost_opp[N] <= HIGH_RIVAL_MAX = 4`.
- **Same-class RR requester (both-HIGH or both-EQUAL window)**: `lost_opp[N] <= SAME_CLASS_MAX = 1`.
- On reaching the bound, the next accepted-grant-opportunity MUST accept N
  (`forced_grant_pending[N]` + priority order §12.2.2).
- Slot-full cycles are NOT accepted-grant-opportunities (no grant, no quota consumption).
- Formal proof: OBLIGATION `OI-M10-ARB-BSV-01` (NOT yet proven, HONEST — do not cite as proven).
- **NO `eventually` in any SVA.**

### 12.4 Forced-waiter withdrawal escape (RA-05)

If the forced waiter (the non-HIGH requester owing a reserved slot under `forced_grant_pending[N]`)
**de-asserts VALID** OR **loses grant-eligibility** (firewall, epoch, saturation) before its reserved
slot is consumed, the reservation is CANCELLED and the quota re-arms safely:

- `forced_grant_pending[N]` clears within 1 cycle.
- `lost_opp[N]` resets to 0 within 1 cycle.
- The HIGH requester is NOT permanently blocked — on the next accepted-grant-opportunity the
  priority order §12.2 re-evaluates and a HIGH requester with `high_quota_cnt < Q_HIGH` may be
  granted again.

Bindable: `assert_m10_forced_reservation_cancelled_on_withdrawal` (§9).

### 12.5 Withdrawn

- `AGE_MAX=3` aging counter and `cbb_aging_override` wrapper: WITHDRAWN (RVA-03/RVA-05 — under
  forced-grant the aging override has no independent derivable role).
- 24583/24576/7 cycle math: WITHDRAWN from the FSM (MAS §5 carries the historical note).
- Round-C1 `eventually[0:OPP_BOUND_*]` SVA form: WITHDRAWN (RA-02 — replaced by the inductive-safety
  forbidden-state form).
- Round-C1 duplicate fairness assertion IDs as canonical (`_6`, `_23`): aliases only (RA-10/11/12 —
  canonical is `assert_m10_opportunity_bound_safety`).
