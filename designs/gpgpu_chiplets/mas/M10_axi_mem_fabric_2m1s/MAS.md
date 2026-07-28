---
title: "M10 axi_mem_fabric_2m1s — MAS"
module_id: M10
module_name: axi_mem_fabric_2m1s
clock_domain: clk_mem
status: complete
revision: "mas-v5-g3-round-c1-2026-07-12-opp-bound-fairness-fatal-enum"
parent_authority: "../../arch_spec/SYS/dual_axi_fabric_contract.md, ../../arch_spec/SYS/axi_channel_ownership_and_burst_contract.md"
---

# M10 axi_mem_fabric_2m1s — MAS

1024-bit AXI4 2-master × 1-slave data fabric. Masters: (0) gpgpu_memory_adapter via M09 (ID 0x00..0x0F, ≤16 OS, single-beat); (1) hipi_bulk_adapter via M12 (ID 0x10..0x17, ≤8 OS, INCR ≤16). Slave: M14 dram_stack_controller. Arbiter = **opportunity-bounded forced-grant fairness written as an INDUCTIVE SAFETY property** (Round C3B 2026-07-12, RA-02 — supersedes the Round-C1 `eventually[0:N]` SVA form): exactly one class policy — a requester is HIGH for an arbitration window iff it carries a marked security/management-urgent (TC_RAS/secure) transaction, otherwise both requesters are EQUAL. **Three windows** (RA-03/04): both-HIGH (both carry TC_RAS) → same-class RR with `SAME_CLASS_MAX=1`; single-HIGH (exactly one HIGH) → HIGH-quota `Q_HIGH=4` caps the single HIGH's consecutive grants, then force-grants the non-HIGH (`HIGH_RIVAL_MAX=4`); none-HIGH (both EQUAL) → same-class RR with `SAME_CLASS_MAX=1`. The fairness contract is the **forbidden-state** invariant: per-requester `lost_opp[N]` (RA-02 counter) NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR); on reaching the bound, the next accepted-grant-opportunity MUST accept N (`forced_grant_pending[N]`). **NO `eventually` in any SVA** — the property is BMC + k-inductible directly. Forced-waiter withdrawal escape (RA-05): if the forced waiter de-asserts VALID or loses eligibility, the reservation cancels and the HIGH requester is NOT permanently blocked. Frozen priority (RA-09, high→low): security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` (stays asserted for the next free slot on conflict) → normal quota/RR. **bounded-service TARGET; formal proof is the HONEST OBLIGATION `OI-M10-ARB-BSV-01`, NOT yet proven.** AW owner lock through WLAST; W admitted only after a matching AW scoreboard entry exists (L-02, §7).

> **`withdrawn_2026_07_12_round_c1` (historical note, NOT active):** Round B 2026-07-12 specified the fairness bound as a wall-clock cycle count: `W_max_awar = 7` cycles (unsaturated) and `W_max_awar + 24*1024 = 24583` cycles (saturated), with an EQUAL-class aging counter saturating at `AGE_MAX=3` and a `W_GATE_ORPHAN_THRESHOLD=8` derived from `W_max_awar`. That construction was re-audited (RVA-01..RVA-05, RVA-12) and found internally contradictory, unprovable, and deadlock-prone under scoreboard saturation (the 8-cycle orphan threshold is shorter than the 24583-cycle saturated bound it was derived from). Round C1 **withdraws** `W_max_awar=7`, the `24583`-cycle total, the `24576`-cycle `OS_drain_bound`, the `7`-cycle HIGH-service term, and `AGE_MAX` as the active arbitration bound, and replaces them with the opportunity-count bound in §5. `AGE_MAX` is withdrawn because under forced-grant the aging override has no independent derivable role (the forced grant already bounds EQUAL wait). These withdrawn values appear ONLY in this historical note; any out-of-character occurrence outside this note is a documentation bug.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_mem | rst_mem_n | M02 | |
| m0_axi_*_i/_o | in/out | AXI4 master bundle (1024-bit, from M09, ID 0x00..0x0F) | clk_mem | rst_mem_n | M09 | master 0 = GPGPU |
| m1_axi_*_i/_o | in/out | AXI4 master bundle (1024-bit, from M12, ID 0x10..0x17) | clk_mem | rst_mem_n | M12 | master 1 = HIPI bulk |
| s_axi_*_o/_i | out/in | AXI4 slave bundle (1024-bit, to M14) | clk_mem | rst_mem_n | M14 | slave |
| firewall_decision_i[1:0] | in | 2 | clk_mem | rst_mem_n | M04 | firewall decision enum (see §6); allow/deny-DECERR/deny-SLVERR/reserved-FATAL |
| **m0_epoch_i[15:0]** | **in** | **16** | **clk_mem** | **rst_mem_n** | **M02 epoch bus (C-08/C-09)** | **GPGPU (master 0) current_epoch, 2ff-synced into clk_mem; stamped into scoreboard entries** |
| **m1_epoch_i[15:0]** | **in** | **16** | **clk_mem** | **rst_mem_n** | **M02 epoch bus (C-08/C-09)** | **HIPI bulk (master 1) current_epoch, 2ff-synced into clk_mem; stamped into scoreboard entries** |
| current_epoch_i[15:0] | in | 16 | clk_mem | rst_mem_n | M02 epoch bus | **C3H F-03** clk_mem current_epoch (the fabric's own reset-epoch stamp, distinct from the per-master m0/m1 transaction epochs); M10 stamps this into m10_first_fault_event_epoch_o ATOMICALLY at fault detection for the aggregator's stale-epoch drop. |
| fabric_timeout_o[1:0] | out | 2 | clk_mem | rst_mem_n | to M05 | per-master timeout |
| fabric_fatal_o | out | 1 | clk_mem | rst_mem_n | to M05 | sticky fatal pulse (first-fault tagged with epoch); rose iff a fatal cause is captured in `fabric_fatal_cause_o` |
| **fabric_fatal_cause_o[2:0]** | **out** | **3** | **clk_mem** | **rst_mem_n** | **to M05** | **mutually-exclusive fatal-cause enum (RVA-11, §6; G3 Round C1 reconciliation 2026-07-12 canonical 5 values): each cause a distinct value, NO bit reuse. Values: `3'b000`=NONE, `3'b001`=SECURITY (firewall reserved `2'b11` / strap-invalid / security-class), `3'b010`=PROTOCOL (stale-epoch response / decode-miss / firewall-DENY(DEVERR or SLVERR) / late-real-after-synth / any B-without-accepted-AW-context integrity violation), `3'b011`=TIMEOUT (per-slot service-timeout / WLAST-stall), `3'b100`=RESERVED (illegal encoding → FATAL fail-closed); `3'b101 / 3'b110 / 3'b111` reserved (illegal → FATAL). Sticky with `fabric_fatal_o`; the machine-readable cause behind the §8 first-fault payload leg.** |
| m10_first_fault_valid_o | out | 1 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3G H-01.A** M10 first-fault event VALID — asserted with the payload bundle below; hold-until-ack toward the M05 aggregator (over CDC-05 clk_mem→clk_sys req/ack mailbox; LEG_MEM member). Replaces the bare "read via M05 first-fault" of `fabric_fatal_o`/`fabric_fatal_cause_o`. See §8. |
| m10_first_fault_code_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3G H-01.A** M10-derived fault_code (M05 MAS §12). Frozen `fabric_fatal_cause_o`→code map: SECURITY→`0x40` FIREWALL_APERTURE_DENY, PROTOCOL→`0x32` AXI_ORDERING_VIOLATION, TIMEOUT→`0x6A` FABRIC_SERVICE_TIMEOUT, RESERVED→`0x40` (fail-closed to security). M10 owns `0x32` and `0x6A`; `0x40` is shared with M04 (disambiguated by requester_id/leg). |
| m10_first_fault_reqid_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3G H-01.A** requester_id (M05 MAS §13): transaction faults (stale-epoch / decode-miss / firewall-deny / service-timeout / WLAST-stall tied to a scoreboard slot) → the offending master's real AXI ID (`0x00`–`0x17`, from the slot's `axi_id[5:0]`). Non-transaction fabric faults → reserved log code `0xF6` (fabric). |
| m10_first_fault_addr_o[63:0] | out | 64 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3G H-01.A** faulting AXI address (the AW/AR address of the offending scoreboard slot, zero-extended to 64). `0` for non-address fabric faults (e.g. strap-invalid security). |
| m10_first_fault_syndrome_o[31:0] | out | 32 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3G H-01.A** fabric syndrome: `{fabric_fatal_cause[2:0], owner[0], axi_id[5:0], slot_index[4:0], firewall_decision[1:0], reserved}` — the mutually-exclusive cause + offending scoreboard-slot context. `0` when no slot context applies. |
| m10_first_fault_event_epoch_o[15:0] | out | 16 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05, LEG_MEM) | **C3H F-03** per-producer event epoch: M10 stamps current_epoch_i[15:0] into envelope[167:152] ATOMICALLY at fault detection; NOT back-filled at aggregation time. |
| m10_first_fault_ack_i | in | 1 | clk_mem | rst_mem_n | from M05 LEG_MEM sub-aggregator (via CDC-05) | **C3H F-05/F-01** hold-until-ack: M10 holds m10_first_fault_valid_o + the payload bundle + m10_first_fault_event_epoch_o stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). Crosses clk_mem↔clk_sys via the existing CDC-05 req/ack mailbox (no multi-bit 2FF of the raw fields). |

## 2. Protocol / backpressure / error / reset-epoch
- AW grant locks write_owner through WLAST (SYS-051); cross-master W interleaving forbidden.
- B/R responses routed by BID/RID scoreboard (no stale/cross-master response).
- Denied write (firewall/decode): absorb full W burst then emit exactly one DECERR (SYS-051).
- Forced-grant arbiter with opportunity-bounded fairness **as an inductive safety property** (Round C3B 2026-07-12, RA-02 — supersedes the Round-C1 `eventually[0:N]` SVA); the starvation bound is the forbidden-state invariant `lost_opp[N] <= {HIGH_RIVAL_MAX=4, SAME_CLASS_MAX=1}`, frozen in §5 of this MAS as a TARGET, formal proof is the HONEST OBLIGATION `OI-M10-ARB-BSV-01` (NOT yet proven).
- **Fabric timeout (RVA-10, Round C1 2026-07-12)**: per-slot watchdog bounded at 1024 cycles (frozen RTL constant per OI ledger re-audit). On a slot's **first** watchdog terminal the slot **latches terminal-latched and FREEZES all other watchdogs** (per-slot and WLAST-stall) for that slot — there is no path by which a second synth terminal can be produced for the same slot. The first-fault is raised. This is the architectural side of `assert_m10_synth_terminal_unique_per_slot_13` and the new `assert_m10_timeout_count_freezes_on_synth_27`; Domain B implements the latch+freeze in FSM.md §5/§8.
- **C-08/C-09 epoch-stamped scoreboard (G3 Round A 2026-07-12)**: every outstanding AXI transaction entry in the 24-entry scoreboard stores `{owner (M0/M1), AXI ID[5:0], epoch[15:0], state, kind (W/R)}`. On any returned B/R: if `response.epoch != entry.epoch` (the master's current epoch as carried in AXI sideband differs from the stamped epoch at issue) -> **drop the response + raise fatal + first-fault** (`assert_m10_stale_response_fatal_4`); the stale response is NOT delivered to the master. See FSM.md §6.
- **C-10 synthetic-terminal + slot release (G3 Round A 2026-07-12, refined Round C1)**: on scoreboard timeout, M10 synthesizes a UNIQUE terminal response to the original master so its scoreboard frees (decode-miss/firewall-deny -> DECERR (BRESP/RRESP=3); service-timeout -> SLVERR (resp=2)). For a timed-out READ: a single beat, RLAST=1, poison=1. The first-terminal latches the slot and freezes its other watchdogs (RVA-10, previous bullet). After the synthetic response is accepted by the master, the scoreboard slot is RELEASED. A subsequent real late B/R for that slot is logged as fatal (first-fault) but MUST NOT produce a second completion. See FSM.md §5.
- **Decode-miss DECERR source (G3 Round A 2026-07-12)**: unmapped-address / decode-miss -> DECERR (distinct from firewall-deny which can be either DECERR or SLVERR per the §6 enum). Decode-miss is owned by M10's address-decode LUT, NOT by the M04 firewall.
- **AW/W independent arrival is NOT an error (RVA-06, Round C1 2026-07-12)**: AW and W arrive on independent CDC FIFOs and may show in either order with arbitrary skew. W arriving before its AW is backpressured (`WREADY=0`) by the registered W-gate (§7) and the AW-accept for that master is priority-boosted (`aw_boost_req[N]`) so the AW lands and creates the scoreboard context — a **progress path, NOT a terminal**. The fabric NEVER generates a B without an accepted AW context, and NEVER fabricates or reserves a BID (RVA-06). M10 never terminates on W-before-AW; it backpressures + boosts AW. Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10.
- **Orphan-W policy — WITHDRAWN entirely (G3 Round C1 reconciliation 2026-07-12, Decision 2; supersedes the refined Round C1 policy that previously lived here)**: M10 has **NO orphan-W path at all** — no orphan-W FSM, no orphan-W terminal, no `assert_m10_orphan_w_poison_decerr_14`, no fabricated BID, no B-without-AW. WVALID-before-AW is a progress path (registered `WREADY_N=0` backpressure + `aw_boost_req[N]` priority-boost/reserve of that master's AW so the AW lands and creates the context). Master abandonment is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The pure invariant `assert_m10_no_b_without_aw_context_14b` ("the fabric NEVER generates a B without an accepted AW context") is RETAINED as an invariant, not a positive orphan-W terminal.

## 3. Key parameters / dependencies
- GPGPU OS=16 (single-beat), HIPI OS=8 (INCR ≤16).
- total_data_fabric_outstanding_budget = 24 (16+8).
- Scoreboard entry width: `{owner[0], axi_id[5:0], epoch[15:0], state[2:0], kind[0], terminal_latched[0]}` = **1+6+16+3+1+1 = 28 bits** × 24 entries (G3 Round C3B RA-01 reconciliation 2026-07-12: the real field sum is 28; the earlier "26" (Round C1) and "25" (Round A) counts were both miscounts and are WITHDRAWN — see `withdrawn_round_c3b_scoreboard_width_provenance` below). The `terminal_latched` bit is set by the slot's first synth terminal and freezes the slot's other watchdogs (RVA-10).

> **`withdrawn_round_c3b_scoreboard_width_provenance` (historical, NOT active):** Round A 2026-07-12 reported the scoreboard entry width as **25** and Round C1 2026-07-12 reported it as **26**; both were miscounts of the same field set `{owner[0], axi_id[5:0], epoch[15:0], state[2:0], kind[0], terminal_latched[0]}` = **28 bits**. Round C3B (RA-01, 2026-07-12) froze the count at **28** and tombstoned 25/26. Any out-of-character 25/26 occurrence in the live M10/M09/M12/SYS text is a documentation bug to be cleared to 28 (the main agent adds the mas.json tombstone).
- **Arbiter (Round C3B 2026-07-12, frozen — see §5 for the full contract)**: `Q_HIGH=4` (single-HIGH consecutive-handshake quota, force-grant after exhaustion), `HIGH_RIVAL_MAX=4` (bound on `lost_opp[N]`, non-HIGH vs single-HIGH), `SAME_CLASS_MAX=1` (bound on `lost_opp[N]`, same-class RR — both-HIGH or both-EQUAL). The fairness contract is an inductive SAFETY property (forbidden-state) with NO `eventually`.
- Dependencies: M02 (clk_mem + epoch bus), M09, M12, M14, M04 (firewall).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M10-F01 | SYS-047 | forced-grant fairness between GPGPU and HIPI; total OS budget 24 |
| REQ-M10-F02 | SYS-051 | AW owner lock through WLAST; no cross-master W interleave |
| REQ-M10-F03 | SYS-051 | B/R route by valid BID/RID context; stale/cross-master = fatal |
| REQ-M10-F04 | SYS-051 | denied write absorbs full W burst then single DECERR |
| REQ-M10-F05 | SYS-012 | data-plane saturation must not block control (delegated to M07) |
| REQ-M10-F06 | SYS-015 | C-08/C-09: epoch-stamped scoreboard; stale-epoch response dropped + fatal |
| REQ-M10-F07 | SYS-051 | C-10: scoreboard timeout -> single synthetic DECERR/SLVERR terminal that latches the slot + freezes other watchdogs (RVA-10) + slot release; late real response = fatal not second-completion |
| REQ-M10-F08 | SYS-009 | **orphan-W is WITHDRAWN entirely (G3 Round C1 reconciliation Decision 2)**. W-before-AW is a **progress path**: registered `WREADY_N=0` backpressure + `aw_boost_req[N]` AW-priority-boost/reserve so the AW lands and creates the context. NO orphan-W terminal, NO fabricated BID, NO B-without-AW. Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The pure invariant "no B without accepted AW context" (`assert_m10_no_b_without_aw_context_14b`) is retained as an invariant, not as a positive orphan-W terminal. |
| REQ-M10-F09 | SYS-051 | B-1 firewall enum: ALLOW/DENY_DEVERR/DENY_SLVERR/RESERVED-FATAL (consistent with C-10); fatal causes reported through the mutually-exclusive `fabric_fatal_cause_o[2:0]` enum (RVA-11, §6) |
| REQ-M10-F10 | SYS-051 | decode-miss -> DECERR (M10 address-decode LUT, distinct from firewall) |
| REQ-M10-F11 | SYS-047 | forced-grant composition: HIGH class = a requester carrying a marked TC_RAS/secure txn for that arbitration window. **Three windows (RA-03/04):** both-HIGH → same-class RR (`SAME_CLASS_MAX=1`); single-HIGH → HIGH-quota `Q_HIGH=4` caps the single HIGH then force-grants the non-HIGH; none-HIGH (both EQUAL) → same-class RR (`SAME_CLASS_MAX=1`). Fairness is an **INDUCTIVE SAFETY property** (forbidden-state, no `eventually`): per-requester `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR); on reaching the bound, the next accepted-grant-opportunity MUST accept N. Forced-waiter withdrawal escape (RA-05). Frozen priority (RA-09, high→low): security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` → normal quota/RR. See §5 + §5.1..§5.5. **Formal proof is the HONEST OBLIGATION OI-M10-ARB-BSV-01, NOT yet proven.** |
| REQ-M10-F12 | SYS-055 | WLAST-stall watchdog starts at AW-accept (when W beat owed), not at slave-request; frozen by the slot's `terminal_latched` once a synth terminal fires (RVA-10) |
| REQ-M10-F13 | SYS-051 | L-02 AW-before-W ordering across the 5 CDC FIFOs: W admitted only after the matching AW owns a scoreboard entry; W-before-AW is a **progress path** — backpressured by the registered W-gate AND priority-boosted via `aw_boost_req[N]` so the AW lands and creates the context (§7). NEVER timer-reclassified. NO orphan-W terminal of any kind (REQ-M10-F08 withdrawn, Decision 2); master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02) |
| REQ-M10-F14 | SYS-055 | W-gate is a single registered form: `WREADY_N` is a registered output that is a pure function of the AW-scoreboard state (combinational scoreboard read -> registered WREADY); NOT a separate FSM state; no combinational READY loop (RVA-08/09) |
| REQ-M10-F15 | SYS-062/014 | **C3G H-01.A** M10 first-fault producer leg: `m10_first_fault_valid_o` + `{m10_first_fault_code_o, m10_first_fault_reqid_o, m10_first_fault_addr_o, m10_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 aggregator (via CDC-05, LEG_MEM). Frozen cause→code map: SECURITY→0x40, PROTOCOL→0x32, TIMEOUT→0x6A, RESERVED→0x40 (fail-closed). reqid = real AXI ID / 0xF6 fabric. See §8. + m10_first_fault_event_epoch_o[15:0] (F-03, stamped from current_epoch_i) + m10_first_fault_ack_i (F-05 hold-until-ack); 168-bit envelope frozen atomically, held until ack. |

## 5. Arbiter composition (SYS-047 / REQ-M10-F11) — opportunity-bounded forced-grant fairness (Round C3B 2026-07-12, safety-property form)

> This section REPLACES the Round-B "bounded-service proven 24583" construction entirely AND supersedes the Round C1 `eventually[0:N]` SVA form. **Round C3B (RA-02/03/04/05/09/10/11/12, 2026-07-12) rewrites the fairness claim as an INDUCTIVE SAFETY PROPERTY with NO `eventually`** so a BMC + k-induction proof can discharge it directly. The withdrawn values (`W_max_awar=7`, `24583`, `24576`, `AGE_MAX=3`, `7`-cycle HIGH-service term, `8`-cycle orphan-W synthetic terminal, and the Round-C1 `eventually[0:OPP_BOUND_*]` SVA) appear ONLY in the `withdrawn_2026_07_12_round_c1` note in the header.

The fabric uses a **single arbitration point at AW/AR accept**. There is exactly ONE class policy. The arbiter's grant decision is **registered** (1-cycle latency); the fairness unit is the cycle on which that **registered grant decision commits an accepted grant**.

1. **Class designation.** A requester is **HIGH for that arbitration window** iff it carries a marked security/management-urgent (TC_RAS / secure) transaction that is outstanding in that window; otherwise it is **EQUAL**. For this 2-requester fabric the windows are:
   - **Both-HIGH (RA-03/04):** when BOTH requesters are HIGH (TC_RAS from both masters), the arbiter applies **same-class round-robin** with `SAME_CLASS_MAX = 1` per rival (each is capped at 1 consecutive grant before the other must be granted). The HIGH-quota `Q_HIGH=4` does NOT apply in the both-HIGH window — `Q_HIGH` applies ONLY when **exactly one** requester is HIGH (that HIGH is then capped at 4 consecutive grants before forced-grant to the non-HIGH).
   - **Single-HIGH window:** exactly one requester is HIGH; `Q_HIGH=4` caps its consecutive grants; after exhaustion the non-HIGH (EQUAL) requester is force-granted (bound `HIGH_RIVAL_MAX=4`).
   - **Neither-HIGH (both EQUAL):** plain same-class round-robin with `SAME_CLASS_MAX=1`.
2. **HIGH-quota + forced-grant (single-HIGH window only).** A running counter `high_handshake_cnt` counts consecutive HIGH-handshakes (accepted AW/AR grants to the SINGLE HIGH requester). When `high_handshake_cnt == Q_HIGH (=4)`, the quota is **exhausted** and the arbiter raises `forced_grant_pending[non-HIGH]` and **force-grants** a continuously-eligible non-HIGH requester on the next accepted-grant-opportunity. **The quota counter re-arms ONLY after the forced-grant handshake completes** — not after a fixed cycle count, not when the non-HIGH requester idles. (Frozen re-arm rule.)
3. **Same-class round-robin (both-HIGH or both-EQUAL window).** A 1-bit RR pointer alternates grants between the two requesters; `SAME_CLASS_MAX=1` bounds how many accepted grants to the RR-rival may accumulate before the waiter must be granted.
4. **Frozen priority order (high→low, RA-09).** On each accepted-grant-opportunity the arbiter selects the grant winner by:
   1. **Security / fatal-cause handling** — a requester the fabric is already committing a fatal/security arc on is serviced first (e.g. `firewall_decision_i==2'b11` reserved SECURITY arc; fatal-cause in-flight commit).
   2. **Forced-slot reservation** — `forced_grant_pending[N]==1` for the continuously-eligible non-HIGH waiter whose HIGH_RIVAL_MAX has been reached. **The forced reservation WINS over `aw_boost_req`.**
   3. **W-before-AW `aw_boost_req[N]`** — a W beat is backpressured waiting for an AW context (§7/§10.3). The arbiter reserves the next free slot for that master's AW so the AW lands. **RA-09 conflict resolution:** if BOTH `forced_grant_pending[N]` AND `aw_boost_req[M]` are asserted, the forced reservation wins and `aw_boost_req[M]` stays asserted, claiming the NEXT free slot after the forced reservation is consumed (aw_boost is NOT lost — it stays at the head of the queue for the subsequent free slot).
   4. **Normal quota / RR** — the §5.1/§5.2/§5.3 logic above.
   The opportunity-counting instant (RA-09) is the cycle the **registered grant decision commits** an accepted grant — `lost_opp[N]` observes the post-registration accepted grant, NOT the raw combinational request.
5. **Accepted-grant-opportunity (eligible_opp) — full definition (RA-02).** A cycle counts as an accepted-grant-opportunity IFF **ALL** of:
   (i) at least one requester has VALID asserted on AW or AR AND is grant-eligible (meets firewall + epoch check, is not blocked by outstanding-response saturation, AND has an allocatable scoreboard slot this cycle);
   (ii) a free scoreboard slot is actually allocatable this cycle (a slot is FREE OR a slot's terminal-handshake frees it on this cycle);
   (iii) the arbiter's REGISTERED grant decision (post-1-cycle registration) ACCEPTS one requester this cycle.
   NOT merely `any_valid && !slot_full`. A slot-full cycle is an environment stall and is NOT an accepted-grant-opportunity. A cycle on which no requester is VALID-asserting is NOT an accepted-grant-opportunity. A cycle on which the registered grant does NOT commit (e.g. downstream refuses READY) is NOT an accepted-grant-opportunity.
6. **Per-requester `lost_opp[N]` counter (RA-02 — the safety-property state variable).**
   - `lost_opp[N]` increments on each accepted-grant-opportunity where (a) requester N is **continuously grant-eligible** that cycle, AND (b) the arbiter's registered grant decision accepts a **DIFFERENT** requester.
   - `lost_opp[N]` resets to 0 on the cycle N itself is granted (its registered grant commits).
   - `lost_opp[N]` is held (does NOT increment) on cycles that are not accepted-grant-opportunities, and on cycles where N is not continuously grant-eligible.
7. **Inductive SAFETY property (RA-02, NO `eventually`).** The fairness contract is the **forbidden-state** invariant:
   - `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX = 4` (case: N is the non-HIGH requester and a HIGH rival is present in a single-HIGH window). On reaching `HIGH_RIVAL_MAX`, the NEXT accepted-grant-opportunity MUST accept N (`forced_grant_pending[N]==1` is asserted and the priority order §5.4 forces the grant).
   - `lost_opp[N]` NEVER exceeds `SAME_CLASS_MAX = 1` (case: N and the winner are same-class RR rivals — both-HIGH or both-EQUAL). On reaching `SAME_CLASS_MAX`, the NEXT accepted-grant-opportunity MUST accept N (RR pointer has flipped to N).
   This is a **safety** property (a reachable `lost_opp[N] > bound` state IS the counterexample JasperGold searches for). It is **k-inductible**: the base case is "no requester reaches the bound from reset", and the inductive step is "if no requester is at the bound this cycle, the next-cycle update (increment-on-rival-grant, reset-on-self-grant, hold-on-no-opp) cannot push any requester over the bound". **There is NO `eventually` in any SVA in this section** (the `eventually[0:N]` form is WITHDRAWN — see §5.5).
8. **Slot reservation for the forced winner (refill-race elimination, RA-04).** When the HIGH quota is exhausted and a non-HIGH requester is waiting, the **next slot that frees is reserved for that non-HIGH requester**; a HIGH requester cannot refill it. This eliminates the Round-B refill race (RVA-04) at the architectural source.
9. **Forced-waiter withdrawal escape (RA-05 deadlock fix).** If the forced waiter (the non-HIGH requester owed a reserved slot under `forced_grant_pending[N]`) **de-asserts VALID** OR **loses grant-eligibility** (epoch rollback, outstanding-response saturation, etc.) before its reserved slot is consumed, the reservation is **CANCELLED** and the quota re-arms safely: `lost_opp[N]` resets to 0 and `forced_grant_pending[N]` clears. A HIGH requester is therefore NOT permanently blocked by an absent waiter. Bindable: `assert_m10_forced_reservation_cancelled_on_withdrawal`.
10. **Backpressure assumptions (must be `assume`d in the SVA, RVA-02).**
    - **VALID-stable (AMBA):** once a master asserts AWVALID/ARVALID, it is held high until the matching AWREADY/ARREADY (RVALID-stable applies symmetrically to the slave). Withdrawal (§5.9) is therefore an ENVIRONMENT condition (VALID drop before READY) — if it occurs the AMBA contract has already been violated by the master and the §5.9 escape is the architectural response.
    - **Registered grant:** the arbiter's grant decision is registered (1-cycle latency); no combinational READY loop on either AW/AR or W (the W-gate `WREADY_N` is registered per REQ-M10-F14, §7).
    - **Scoreboard-capacity model:** the scoreboard has 24 slots and frees a slot on the terminal-handshake of the occupying transaction.

### 5.1 Stable assertion IDs (Round C3B, RA-10/11/12 merge)

- **`assert_m10_opportunity_bound_safety`** — CANONICAL inductive-safety fairness assertion (Round C3B RA-10/11/12 merge of the duplicate Round-C1 IDs `assert_m10_forced_grant_fairness_6` and `assert_m10_rr_bounded_fp_6` / `_23` into ONE canonical). `lost_opp[N]` NEVER exceeds the frozen bounds (`HIGH_RIVAL_MAX=4` non-HIGH-vs-single-HIGH; `SAME_CLASS_MAX=1` same-class RR). Formal proof is the OBLIGATION **`OI-M10-ARB-BSV-01`**, NOT yet proven (HONEST OBLIGATION — never cite as "proven"). The legacy IDs `_6` and `_23` are kept ONLY as cross-reference aliases pointing at this canonical ID; ONE canonical assertion, ONE proof obligation. Bindable SVA text in §5.3.
- **`assert_m10_forced_reservation_cancelled_on_withdrawal`** — RA-05 deadlock fix: when `forced_grant_pending[N]==1` AND requester N de-asserts VALID or loses grant-eligibility, then within 1 cycle `forced_grant_pending[N]` clears AND `lost_opp[N]` resets to 0 AND the HIGH-quota re-arms (a HIGH requester is NOT permanently blocked).

### 5.2 Frozen arbitration parameters (Round C3B 2026-07-12)

| Parameter | Value | Meaning |
|---|---|---|
| `Q_HIGH` | **4** | Max consecutive single-HIGH-handshake grants before `forced_grant_pending` raises and the non-HIGH waiter is force-granted (single-HIGH window only) |
| `HIGH_RIVAL_MAX` | **4** | Bound on `lost_opp[N]` when N is non-HIGH and a HIGH rival is present (single-HIGH window). On reaching it, the NEXT accepted-grant-opportunity MUST accept N. |
| `SAME_CLASS_MAX` | **1** | Bound on `lost_opp[N]` when N and the winner are same-class RR rivals (both-HIGH OR both-EQUAL). On reaching it, the NEXT accepted-grant-opportunity MUST accept N. |
| `NumReq` | 2 | Arbiter width (M0 + M1) |
| Forced-reservation priority | **wins over aw_boost_req** | RA-09: on conflict, forced reservation takes the next free slot; `aw_boost_req` stays asserted and claims the NEXT next free slot |
| Counting instant | **registered grant commit** | `lost_opp[N]` observes the post-registration accepted grant (the registered 1-cycle-latency decision) |
| Quota re-arm trigger | **forced-grant handshake** | `high_handshake_cnt` re-arms ONLY after the forced-grant to the non-HIGH waiter completes (not on a cycle count, not on waiter idle) |
| Slot reservation | **next free slot reserved for the forced winner** | a HIGH requester cannot refill a slot freed while a non-HIGH waiter is force-eligible (refill-race elimination, RVA-04) |
| Withdrawal escape | **reservation CANCELLED** | RA-05: forced waiter de-asserts VALID / loses eligibility → `forced_grant_pending[N]` clears, `lost_opp[N]` resets, quota re-arms; HIGH is NOT permanently blocked |

**Withdrawn (Round C3B):** the Round C1 `eventually[0:OPP_BOUND_*]` SVA form (RA-02 — replaced by the inductive-safety form); the Round C1 duplicate IDs `assert_m10_forced_grant_fairness_6`, `assert_m10_rr_bounded_fp_6` as CANONICAL (RA-10/11/12 — merged into `assert_m10_opportunity_bound_safety`, legacy IDs kept only as aliases).

**Withdrawn (Round C1, still withdrawn):** `AGE_MAX=3`; `W_max_awar=7`; `OS_drain_bound=24576`; total `24583`; `7`-cycle HIGH-service term; `8`-cycle orphan-W synthetic-terminal threshold; scoreboard-width "25" (Round A) and "26" (Round C1) — see RA-01 / `withdrawn_round_c3b_scoreboard_width_provenance` in §3.

### 5.3 Executable SystemVerilog Assertion template (bindable to arbiter FSM) — Round C3B inductive-safety form, NO `eventually`

```systemverilog
// assert_m10_opportunity_bound_safety — bindable into the M10 arbiter FSM.
// CANONICAL inductive-safety fairness assertion (Round C3B RA-02/RA-10/11/12).
// Formal proof is the OBLIGATION OI-M10-ARB-BSV-01, NOT yet proven.
// Do NOT cite as proven until OI-M10-ARB-BSV-01 closes.
//
// This is a SAFETY property (forbidden-state), NOT a liveness property.
// The counterexample is a reachable state with lost_opp[N] > bound.
// BMC + k-induction discharge it directly.
// There is NO `eventually` in this SVA. The `eventually[0:OPP_BOUND_*]` form
// from Round C1 is WITHDRAWN (RA-02).
//
// An accepted-grant-opportunity (eligible_opp) is a cycle on which ALL of:
//   (i)  >=1 requester has AWVALID/ARVALID asserted AND is grant-eligible
//        (firewall OK, epoch OK, not outstanding-response-saturated, has an
//        allocatable scoreboard slot this cycle);
//   (ii) a free slot is actually allocatable this cycle (slot FREE OR a slot's
//        terminal-handshake frees it this cycle);
//   (iii) the arbiter's REGISTERED grant decision ACCEPTS one requester this cycle.
// NOT merely any_valid && !slot_full.
localparam int M10_Q_HIGH             = 4;
localparam int M10_NUM_REQ            = 2;
localparam int M10_HIGH_RIVAL_MAX     = 4;  // bound on lost_opp[N], non-HIGH vs single-HIGH
localparam int M10_SAME_CLASS_MAX     = 1;  // bound on lost_opp[N], same-class RR rivals

// ---------------- Environment assumptions (RVA-02) ----------------
// AMBA VALID-stable: once VALID asserted, held until READY. (Withdrawal §5.9 is
// an environment condition — if the master drops VALID before READY, AMBA is
// already violated and the §5.9 escape is the architectural response.)
assume property (@(posedge clk_i) disable iff (!rst_ni)
  $rose(m0_aw_valid_i) |-> m0_aw_valid_i throughout m0_aw_valid_i [->1] ##1 m0_aw_ready_o);
assume property (@(posedge clk_i) disable iff (!rst_ni)
  $rose(m0_ar_valid_i) |-> m0_ar_valid_i throughout m0_ar_valid_i [->1] ##1 m0_ar_ready_o);
assume property (@(posedge clk_i) disable iff (!rst_ni)
  $rose(m1_aw_valid_i) |-> m1_aw_valid_i throughout m1_aw_valid_i [->1] ##1 m1_aw_ready_o);
assume property (@(posedge clk_i) disable iff (!rst_ni)
  $rose(m1_ar_valid_i) |-> m1_ar_valid_i throughout m1_ar_valid_i [->1] ##1 m1_ar_ready_o);
// Registered grant: no combinational READY loop on AW/AR.
assume property (@(posedge clk_i) disable iff (!rst_ni)
  ##1 m0_aw_ready_o == $past(m0_aw_ready_o) || $past(!m0_aw_valid_i));
// Scoreboard capacity: 24 slots. slot_full is an input from the scoreboard FSM.

// ---------------- accepted-grant-opportunity (eligible_opp) ----------------
// Full definition (RA-02): ALL of (i) >=1 grant-eligible VALID requester,
// (ii) a free slot allocatable this cycle, (iii) registered grant commits.
wire slot_full          = (occupied_slots == M10_OS_BUDGET);
wire any_valid          = (m0_aw_valid_i || m0_ar_valid_i || m1_aw_valid_i || m1_ar_valid_i);
wire m0_grant_eligible  = (m0_aw_valid_i || m0_ar_valid_i) && m0_firewall_ok
                          && m0_epoch_ok && !m0_resp_saturation;
wire m1_grant_eligible  = (m1_aw_valid_i || m1_ar_valid_i) && m1_firewall_ok
                          && m1_epoch_ok && !m1_resp_saturation;
wire slot_allocatable   = !slot_full;   // FREE OR a terminal-handshake frees it this cycle
wire registered_grant_commits = registered_gnt_valid;  // post-1-cycle-registration accepted grant
wire eligible_opp_this  = any_valid && slot_allocatable
                          && (m0_grant_eligible || m1_grant_eligible)
                          && registered_grant_commits;

// ---------------- Per-requester lost_opp[N] counter (RA-02) ----------------
// lost_opp[N] = # accepted-grant-opportunities on which N was continuously
// grant-eligible AND the registered grant accepted a DIFFERENT requester.
// Resets to 0 the cycle N itself is granted. Held on non-opportunity cycles
// and cycles where N is not continuously grant-eligible.
reg [31:0] lost_opp_m0, lost_opp_m1;
wire m0_granted_this = registered_grant_commits && registered_gnt_is_m0;
wire m1_granted_this = registered_grant_commits && registered_gnt_is_m1;
always_ff @(posedge clk_i or negedge rst_ni)
  if (!rst_ni) begin lost_opp_m0 <= 0; lost_opp_m1 <= 0; end
  else begin
    // m0
    if (m0_granted_this)                                  lost_opp_m0 <= 0;
    else if (eligible_opp_this && m0_grant_eligible && m1_granted_this)
                                                           lost_opp_m0 <= lost_opp_m0 + 1;
    // m1
    if (m1_granted_this)                                  lost_opp_m1 <= 0;
    else if (eligible_opp_this && m1_grant_eligible && m0_granted_this)
                                                           lost_opp_m1 <= lost_opp_m1 + 1;
  end

// ---------------- Class / window decoder ----------------
wire both_high_window   = m0_class_is_high && m1_class_is_high;
wire single_high_window = m0_class_is_high != m1_class_is_high;  // exactly one HIGH
wire none_high_window   = !m0_class_is_high && !m1_class_is_high;  // both EQUAL
wire m1_rival_is_high   = m0_class_is_high && !m1_class_is_high;  // m1 is non-HIGH waiter
wire m0_rival_is_high   = m1_class_is_high && !m0_class_is_high;
wire same_class_rr      = both_high_window || none_high_window;

// ---------------- forced_grant_pending[N] (bound-reached, force next) ----------------
wire forced_grant_pending_m0 = (lost_opp_m0 == M10_HIGH_RIVAL_MAX) && m0_rival_is_high;
wire forced_grant_pending_m1 = (lost_opp_m1 == M10_HIGH_RIVAL_MAX) && m1_rival_is_high;

// ---------------- INDUCTIVE SAFETY PROPERTY (NO eventually) ----------------
// lost_opp[N] NEVER exceeds the bound. On reaching the bound, the NEXT
// accepted-grant-opportunity MUST accept N (forced_grant_pending[N] + priority).
M10_OPPORTUNITY_BOUND_SAFETY_M0_HIGH_RIVAL:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  lost_opp_m0 <= M10_HIGH_RIVAL_MAX);  // non-HIGH vs single-HIGH window

M10_OPPORTUNITY_BOUND_SAFETY_M1_HIGH_RIVAL:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  lost_opp_m1 <= M10_HIGH_RIVAL_MAX);

M10_OPPORTUNITY_BOUND_SAFETY_M0_SAME_CLASS:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  same_class_rr |-> lost_opp_m0 <= M10_SAME_CLASS_MAX);

M10_OPPORTUNITY_BOUND_SAFETY_M1_SAME_CLASS:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  same_class_rr |-> lost_opp_m1 <= M10_SAME_CLASS_MAX);

// On reaching HIGH_RIVAL_MAX, the next accepted-grant-opportunity MUST accept N
// (priority order §5.4: forced reservation wins over aw_boost_req and normal RR).
M10_FORCED_GRANT_NEXT_OPP_M0:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  (lost_opp_m0 == M10_HIGH_RIVAL_MAX && m0_grant_eligible) |-> forced_grant_pending_m0);
M10_FORCED_GRANT_NEXT_OPP_M1:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  (lost_opp_m1 == M10_HIGH_RIVAL_MAX && m1_grant_eligible) |-> forced_grant_pending_m1);

// ---------------- RA-05 forced-waiter withdrawal escape ----------------
// If the forced waiter de-asserts VALID or loses grant-eligibility, the
// reservation is CANCELLED and the quota re-arms within 1 cycle. A HIGH
// requester is NOT permanently blocked.
M10_FORCED_RESERVATION_CANCELLED_ON_WITHDRAWAL_M0:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  (forced_grant_pending_m0 && (!m0_aw_valid_i && !m0_ar_valid_i || !m0_grant_eligible))
  |-> ##1 (!forced_grant_pending_m0 && lost_opp_m0 == 0));
M10_FORCED_RESERVATION_CANCELLED_ON_WITHDRAWAL_M1:
assert property (@(posedge clk_i) disable iff (!rst_ni)
  (forced_grant_pending_m1 && (!m1_aw_valid_i && !m1_ar_valid_i || !m1_grant_eligible))
  |-> ##1 (!forced_grant_pending_m1 && lost_opp_m1 == 0));
```

### 5.4 Why the bound holds — k-induction argument (≤20 lines)

```
Round C3B — the fairness claim is an INDUCTIVE SAFETY property (forbidden-state).
State variable: per-requester lost_opp[N] (RA-02). Bound: HIGH_RIVAL_MAX=4
  (non-HIGH vs single-HIGH window) or SAME_CLASS_MAX=1 (same-class RR window).

BASE CASE (reset): lost_opp[N] == 0 <= bound for all N. ✓

INDUCTIVE STEP: assume lost_opp[N] <= bound at cycle T. Show lost_opp[N]_T+1 <= bound.
  Case 1: N is granted this cycle (registered grant accepts N).
          lost_opp[N]_T+1 = 0 <= bound. ✓
  Case 2: a DIFFERENT requester is granted this cycle (eligible_opp), and N is
          continuously grant-eligible.
          Sub-case 2a (single-HIGH window, N is non-HIGH):
            lost_opp[N] can increment at most up to HIGH_RIVAL_MAX=4. At
            lost_opp[N]==4, forced_grant_pending[N] asserts; the priority order
            §5.4 forces the NEXT accepted-grant-opportunity to accept N. So
            lost_opp[N] cannot reach 5. ✓
          Sub-case 2b (same-class RR window — both-HIGH or both-EQUAL):
            lost_opp[N] can increment at most up to SAME_CLASS_MAX=1. The RR
            pointer has flipped to N; the next accepted-grant-opportunity
            accepts N. So lost_opp[N] cannot reach 2. ✓
  Case 3: not an eligible_opp this cycle (slot-full, no VALID, or registered
          grant does not commit). lost_opp[N]_T+1 = lost_opp[N]_T <= bound. ✓
  Case 4: N is not continuously grant-eligible (withdrew, §5.9).
          lost_opp[N]_T+1 = 0 (RA-05 escape). ✓

Therefore lost_opp[N] is bounded for all reachable states. The bound is tight
  (HIGH_RIVAL_MAX=4 = Q_HIGH consecutive single-HIGH grants; SAME_CLASS_MAX=1
  = one RR-rival grant). The property is k-inductible (k=1 base step suffices
  given the registered grant registration) and BMC-dischargeable.
```

This bound is **tight** in the accepted-grant-opportunity sense. It is **not** a wall-clock-cycle bound and is **not** affected by scoreboard-saturation drain time (slot-full cycles are not accepted-grant-opportunities). The three mechanisms that keep the bound finite are (i) the single-HIGH quota `Q_HIGH=4` + force-grant, (ii) the RR pointer flip in same-class windows (both-HIGH or both-EQUAL), and (iii) the slot reservation + RA-05 withdrawal escape for the forced winner.

### 5.5 Reference-model note (spec-consistency evidence ONLY, RA-02)

A two-requester executable reference model is built (by the main agent) that exhausts the state space across {both-HIGH, single-HIGH, none-HIGH} × {slot-full, slot-free} × {aw_boost asserted, not} × {forced waiter withdraws, does not} and checks that `lost_opp[N]` never exceeds `HIGH_RIVAL_MAX=4` / `SAME_CLASS_MAX=1` for any reachable state. **This reference model is SPEC-CONSISTENCY EVIDENCE ONLY — it is NOT an RTL formal proof.** The RTL formal proof remains the HONEST OBLIGATION `OI-M10-ARB-BSV-01` (BMC + k-induction on the arbiter + scoreboard FSM under the §5.3 environment assumptions). The §5.3 SVA form is precise enough that such a reference model can be built directly against it.

**Formal-proof OBLIGATION (NOT yet proven, HONEST):** `OI-M10-ARB-BSV-01` — prove `assert_m10_opportunity_bound_safety` (the four lost_opp[N]-bound sub-properties + the forced-grant-next-opportunity sub-properties + the withdrawal-escape sub-properties) by BMC + k-induction on the arbiter + scoreboard FSM under the §5.3 environment assumptions. Tracked in the M10 verification plan; NOT citable as "proven" until OI closes.

## 6. Fatal-cause enum + B-1 firewall decision enum (RVA-11, REQ-M10-F09)

### 6.1 Fatal-cause enum `fabric_fatal_cause_o[2:0]` (mutually exclusive — NO bit reuse)

Round C1 (RVA-11) replaces the Round-A shared `fabric_fatal_o[3]` bitmap with a mutually-exclusive fatal-cause enum reported alongside the sticky `fabric_fatal_o` pulse. **G3 Round C1 reconciliation 2026-07-12 (Decision 1) freezes the canonical 5-value form below** — collapsing the wider Domain-B 8-value form (STALE_EPOCH/DECODE_OR_FIREWALL/SERVICE_TIMEOUT/WLAST_STALL) and folding the Domain-A NONE/SECURITY/PROTOCOL/TIMEOUT/RESERVED into ONE byte-identical enum across every M10 + SYS file. Each fatal cause is a distinct enum value; M05 first-fault reads `fabric_fatal_cause_o` to distinguish security / protocol / timeout causes without bit-reuse ambiguity.

| `fabric_fatal_cause_o[2:0]` | Value | Cause class | Source events (each maps to exactly one cause) |
|---|---|---|---|
| `M10_FF_NONE`         | `3'b000` | none (no fatal captured this cycle) | idle; NO cause maps to NONE except "no fatal" |
| `M10_FF_SECURITY`     | `3'b001` | security | firewall RESERVED `2'b11` / strap-invalid / security-class; the firewall is the security owner (SYS-008/009) |
| `M10_FF_PROTOCOL`     | `3'b010` | protocol | stale-epoch response (response.epoch != entry.epoch, C-08); decode-miss (M10 LUT); firewall-DENY (DEVERR or SLVERR) terminal-cause; late-real-after-synth (integrity violation); any B-without-accepted-AW-context integrity violation |
| `M10_FF_TIMEOUT`      | `3'b011` | timeout | per-slot service-timeout watchdog (1024-cycle terminal, C-10); WLAST-stall watchdog (256-cycle terminal) |
| `M10_FF_RESERVED`     | `3'b100` | reserved | illegal encoding → FATAL fail-closed |
| —                     | `3'b101 / 3'b110 / 3'b111` | reserved (illegal) | illegal — never emitted; if observed, treat as `M10_FF_RESERVED` and fail-closed |

**Cause→enum MAPPING (must be byte-identical in every M10 + SYS file):** stale-epoch→PROTOCOL; decode-miss→PROTOCOL; firewall-DENY (DEVERR or SLVERR)→PROTOCOL; late-real-after-synth→PROTOCOL; B-without-AW→PROTOCOL; service-timeout→TIMEOUT; WLAST-stall→TIMEOUT; firewall-`2'b11`-reserved→SECURITY. NO bit reuse. NO cause maps to NONE except "no fatal." Orphan-W is withdrawn entirely (Decision 2) — there is NO orphan-W cause and NO orphan-W terminal path.

`fabric_fatal_o` (1-bit) is the sticky fatal pulse: it is asserted and latched iff any non-`NONE` cause is captured; `fabric_fatal_cause_o` is sticky with it and records the first-fault cause. The cause enum is consumed by M05 (first-fault aggregation → M03 LOCKED_FAIL_STOP). Cause values are disjoint: a security event can NEVER be reported as protocol or timeout, and vice versa. The first-fault-cause is frozen at the first non-`NONE` cycle and is not overwritten by later causes (M05 first-fault policy).

### 6.2 B-1 firewall decision enum `firewall_decision_i[1:0]` (REQ-M10-F09; consistent with C-10)

| `firewall_decision_i[1:0]` | Value | Meaning | M10 action on AW/AR | Fatal cause reported |
|---|---|---|---|---|
| `2'b00` | ALLOW | transaction allowed | forward to slave; normal scoreboard lifecycle | NONE (not a fault) |
| `2'b01` | DENY_DEVERR (DECERR) | firewall deny -> DECERR terminal | absorb full W burst (write) then synthesize DECERR (BRESP/RRESP=3); single terminal completion; matches C-10 decode-miss path | `M10_FF_PROTOCOL` (deterministic firewall-deny terminal-cause — not a timeout) |
| `2'b10` | DENY_SLVERR | firewall deny -> SLVERR terminal | absorb full W burst (write) then synthesize SLVERR (BRESP/RRESP=2); matches C-10 service-timeout path semantics | `M10_FF_PROTOCOL` (deterministic firewall-deny terminal-cause — not a timeout) |
| `2'b11` | reserved / illegal | undefined firewall encoding | FATAL: do NOT forward; poison slot; raise `fabric_fatal_o=1` with `fabric_fatal_cause_o=M10_FF_SECURITY`; M03 LOCKED_FAIL_STOP via M05 | `M10_FF_SECURITY` |

The firewall enum is consumed at AW-accept (write) and AR-accept (read). DECERR vs SLVERR mapping is held consistent between the firewall path (§6.2) and the C-10 synthetic-terminal timeout path (FSM.md §5). The reserved-encoding fatal is a SECURITY cause (the firewall is a security structure). Deterministic firewall-deny terminals (DEVERR/SLVERR) and decode-miss terminals are PROTOCOL causes (the M04 firewall is the security owner for `2'b11` only; deterministic deny is a protocol-terminal category).

## 7. L-02 AW-before-W ordering across the 5 independent CDC FIFOs (REQ-M10-F13 / REQ-M10-F14, RVA-06/07/08/09)

The M09/M12 CDC bridges each expose 5 independent per-channel FIFOs (AW/W/B/AR/R) to the fabric. Because AW and W arrive on independent FIFOs there is **no architectural ordering** between a master's AW and its W beats at the fabric input. M10 establishes AW-owner context before admitting W beats via the **single registered W-gate** form (Round C1, RVA-08/09).

- **W-gate is a single registered form (RVA-08/09, REQ-M10-F14).** `WREADY_N` per master is a **registered output** that is a pure function of the AW-scoreboard state. The scoreboard read is combinational (a one-cycle-stable fact: does a live AW slot with `owner==N` and `kind==W` exist?); the resulting `WREADY_N` is registered. The W-gate is **NOT a separate FSM state** — there is no `GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED` W-gate FSM in the Round-C1 fabric. (The Round-B W-gate FSM and the `assert_m10_*_w_gate_fsm_*` references are withdrawn; the W-channel no-combinational-loop invariant is covered by `assert_m10_no_combinational_ready_loop_8` extended to the W mux, and the AW-before-W invariant by `assert_m10_aw_before_w_owner_gate_24`.)
- **W-gate signal** (monitoring-only wire, derived combinationally from scoreboard state; the registered output is `WREADY_N`): `w_gate_for_owner[N]` is high iff there exists a scoreboard slot in state `ALLOC_ISSUED` or `ALLOC_DONE` with `owner==N` AND `kind==W`. The W-channel mux forwards W beats from master N only when `w_gate_for_owner[N]==1` AND the registered `WREADY_N==0` (READY asserted).
- **AW/W independent arrival is NOT an error (RVA-06).** A W beat arriving before its matching AW is backpressured (`WREADY=0`) by the registered W-gate for as long as the AW is delayed, AND simultaneously the W-gate monitor counter `w_wait_cnt[N]` asserts `aw_boost_req[N]` to the arbiter, which force-advances master N's AW-accept into the next free slot (reserved; HIGH cannot refill it) so the AW lands and creates the scoreboard context. This is a **progress path, NOT a terminal** — there is NO timer that reclassifies a W as orphan-W, and NO terminal that fires when a W is observed without AW context. (The Round-B `W_GATE_ORPHAN_THRESHOLD=8` and the 8-cycle orphan-W synthetic terminal are **withdrawn** — RVA-07.) The fabric NEVER generates a B without an accepted AW context, and NEVER fabricates or reserves a BID (RVA-06): a synthetic terminal B (C-10 timeout or firewall-deny only) always carries a BID drawn from the owning master's real ID pool and only after an AW context exists for that slot.
- **Orphan-W — WITHDRAWN entirely (G3 Round C1 reconciliation 2026-07-12, Decision 2).** M10 has **NO orphan-W path at all**: no orphan-W FSM, no orphan-W terminal, no `assert_m10_orphan_w_poison_decerr_14`, no fabricated BID, no B-without-AW. The earlier "refined Round C1" policy that reclassified a W as orphan-W on observed epoch-rollback abandonment is **withdrawn by Decision 2** — master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The pure invariant "the fabric NEVER generates a B without an accepted AW context" (`assert_m10_no_b_without_aw_context_14b`) is RETAINED as an invariant, not as a positive orphan-W terminal.
- **Ordering invariant assertion ID**: `assert_m10_aw_before_w_owner_gate_24` — every W beat forwarded by the fabric W mux has, at the same cycle, `w_gate_for_owner[w_beat.master]==1` AND the registered `WREADY` asserted, which requires a live AW scoreboard entry for that master. See FSM.md §10. The companion W-channel no-loop assertion is `assert_m10_no_combinational_ready_loop_8` (extended to the W mux): `WREADY_N` is a registered output, so no input-to-output combinational path exists on the W channel.

This closes L-02 at the architecture altitude: the registered W-gate + AW-priority-boost reserve holds W until the matching AW owns a scoreboard entry; AW/W independent arrival is normal backpressure + a progress path, NEVER fatal, NEVER a terminal. There is no W-gate FSM (RVA-08/09), no timer-based orphan-W reclassification (RVA-07), and no orphan-W terminal of any kind (Decision 2).

## 8. First-fault producer leg (C3G H-01.A)

M10 sources a first-fault EVENT (valid + full payload bundle) to the M05 fault
aggregator through the LEG_MEM domain sub-aggregator (CDC-05 clk_mem→clk_sys
req/ack hold-until-ack mailbox). This REPLACES the prior bare "read via M05
first-fault" of `fabric_fatal_o`/`fabric_fatal_cause_o` — M10 now presents the
record fields it owns rather than exposing only a sticky pulse the aggregator has
to interrogate. The aggregator merges this leg with the other LEG_MEM members
(M14, M09-memside, M12-memside) into the single 152-bit
`first_fault_evt_payload_i[151:0]` (M05 MAS §11.3; fault_code = M05 MAS §12;
requester_id = M05 MAS §13).

| Field | M10 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | frozen `fabric_fatal_cause_o[2:0]`→code map (§6.1): SECURITY→`0x40` FIREWALL_APERTURE_DENY, PROTOCOL→`0x32` AXI_ORDERING_VIOLATION, TIMEOUT→`0x6A` FABRIC_SERVICE_TIMEOUT, RESERVED→`0x40` (fail-closed to security). M10 owns `0x32` + `0x6A`; `0x40` is shared with M04 (disambiguated by requester_id/leg). | never 0 on a real M10 fatal |
| `requester_id[7:0]` | transaction faults (stale-epoch / decode-miss / firewall-deny / service-timeout / WLAST-stall tied to a scoreboard slot) → the offending master's real AXI ID (`0x00`–`0x17`, from the slot's `axi_id[5:0]`). Non-transaction fabric faults (strap-invalid security) → reserved log code `0xF6` (fabric). | — |
| `address[63:0]` | the AW/AR address of the offending scoreboard slot, zero-extended to 64. | `0` for non-address fabric faults |
| `syndrome[31:0]` | `{fabric_fatal_cause[2:0], owner[0], axi_id[5:0], slot_index[4:0], firewall_decision[1:0], reserved}` — the mutually-exclusive cause + offending scoreboard-slot context. | `0` when no slot context applies |
| `launch_sequence[31:0]` | M10 does not own launch sequence; the aggregator fills it (0 for a pure-fabric fault). | M10 contributes 0 |
| `reset_cause[7:0]` | M10 does not own reset-cause; the aggregator fills it from the M02/M04 reset leg. | M10 contributes 0 |

The frozen code map is derived directly from the mutually-exclusive
`fabric_fatal_cause_o[2:0]` enum (§6.1): SECURITY (`3'b001`) → `0x40`; PROTOCOL
(`3'b010`) → `0x32`; TIMEOUT (`3'b011`) → `0x6A`; RESERVED (`3'b100`) → `0x40`
(fail-closed to security). NONE (`3'b000`) never sources a first-fault event.

**Hold-until-ack toward the aggregator**: M10 holds `m10_first_fault_valid_o` high
AND holds the payload bundle stable (bit-frozen) — including `m10_first_fault_event_epoch_o`
— from assert until the LEG_MEM sub-aggregator / CDC-05 mailbox acknowledges via
`m10_first_fault_ack_i` (held until `m10_first_fault_ack_i`). The full 168-bit envelope
`{event_epoch[15:0]=current_epoch_i, launch_sequence=0, fault_code, requester_id, address,
syndrome, reset_cause=0}` is frozen ATOMICALLY at fault detection (single write-enable);
`event_epoch` is sampled from `current_epoch_i` at capture (F-03), NOT back-filled at
aggregation time. At most one un-ACKed first-fault
event; a second distinct fabric fault is held off until the current one is
consumed (consistent with the `fabric_fatal_cause_o` first-fault-cause-frozen
policy, §6.1). The payload crosses clk_mem→clk_sys as a mailbox (stable-while-valid)
— NO free-running multi-bit 2FF of the raw fields.

**Bindable assertion (C3G H-01.A)**: `assert_m10_first_fault_payload_hold_until_ack`
— while `m10_first_fault_valid_o` is high, the four payload fields AND
`m10_first_fault_event_epoch_o` are held stable
until the aggregator ack (`m10_first_fault_ack_i`); the emitted `m10_first_fault_code_o` matches the frozen
`fabric_fatal_cause_o`→code map; a transaction fatal drives
`m10_first_fault_reqid_o` = the offending slot's AXI ID and a non-txn fatal drives
`0xF6`.

**Fairness note**: the M10 arbiter fairness bound remains the HONEST OBLIGATION
`OI-M10-ARB-BSV-01` (G4 JasperGold, §5.5) — NOT proven. This first-fault leg does
NOT change that status.
