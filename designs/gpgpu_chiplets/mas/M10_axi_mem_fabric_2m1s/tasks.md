---
title: "M10 axi_mem_fabric_2m1s — tasks.md"
module_id: M10
status: complete
revision: "mas-v5-g3-round-c1-2026-07-12-opp-bound-fairness-fatal-enum"
---

# M10 axi_mem_fabric_2m1s — tasks.md

> **Round C3B 2026-07-12 (RA-01..12)**: the Round-C1 `eventually[0:N]` fairness SVA is **withdrawn**
> and replaced by an **INDUCTIVE SAFETY property** (forbidden-state, no `eventually`). Fairness
> windows split into both-HIGH (same-class RR `SAME_CLASS_MAX=1`), single-HIGH (HIGH-quota `Q_HIGH=4`
> + force-grant `HIGH_RIVAL_MAX=4`), none-HIGH (same-class RR). Per-requester `lost_opp[N]` counter
> is the safety state variable. Forced-waiter withdrawal escape (RA-05). Frozen priority (RA-09):
> security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` → normal
> quota/RR. Duplicate fairness assertion IDs merged into canonical
> `assert_m10_opportunity_bound_safety` (RA-10/11/12). Scoreboard width unfied to **28 bits** (RA-01).
> The Round-C1/C3A control-plane closures (single BRESP owner, no-B-without-AW, fatal enum) are
> REGRESSION-ONLY. The withdrawn Round-B/C1 values (`W_max_awar=7`, `24583`, `24576`, `AGE_MAX=3`,
> `W_GATE_ORPHAN_THRESHOLD=8`, 8-cycle orphan-W synthetic terminal, `eventually[0:OPP_BOUND_*]` SVA,
> scoreboard width 25/26) appear ONLY in historical notes in MAS.md; no RTL/SVA may depend on them.

## 1. Ports (see MAS.md §1)
- **New (G3 Round A 2026-07-12)**: `m0_epoch_i[15:0]`, `m1_epoch_i[15:0]` (C-08/C-09), `fabric_fatal_o` (1-bit sticky pulse).
- **New (G3 Round C1 2026-07-12)**: `fabric_fatal_cause_o[2:0]` — mutually-exclusive fatal-cause enum (RVA-11, MAS §6.1) replacing the Round-A `fabric_fatal_o[3:0]` bitmap. Values: `M10_FF_NONE`/`M10_FF_SECURITY`/`M10_FF_PROTOCOL`/`M10_FF_TIMEOUT`/`M10_FF_RESERVED`.
- **New (C3G H-01.A first-fault payload leg)**: `m10_first_fault_valid_o`, `m10_first_fault_code_o[7:0]`, `m10_first_fault_reqid_o[7:0]`, `m10_first_fault_addr_o[63:0]`, `m10_first_fault_syndrome_o[31:0]` — full payload bundle, hold-until-ack toward the M05 aggregator over CDC-05 (LEG_MEM). Frozen `fabric_fatal_cause_o`→code map: SECURITY→`0x40`, PROTOCOL→`0x32`, TIMEOUT→`0x6A`, RESERVED→`0x40` (fail-closed). reqid = real AXI ID (`0x00`–`0x17`) for transaction faults, `0xF6` (fabric) for non-txn. Bind `assert_m10_first_fault_payload_hold_until_ack` (payload bit-frozen while valid, one un-ACKed event outstanding, code matches the frozen cause→code map). See MAS.md §8.
- **New (C3H F-01/F-03/F-05 first-fault event epoch)**: `current_epoch_i[15:0]` (clk_mem, the fabric's own reset-epoch stamp, distinct from per-master m0/m1 transaction epochs), `m10_first_fault_event_epoch_o[15:0]` (stamped from current_epoch_i ATOMICALLY at fault detection into envelope[167:152], NOT back-filled), `m10_first_fault_ack_i` (hold-until-ack for valid + payload bundle + event_epoch, bounded FIRST_FAULT_ACK_MAX_CYCLES=4, over CDC-05). No M10 top-level instantiation port list exists in this file; at integration wire `.current_epoch_i(current_epoch_i[15:0]),` near the inputs and `.m10_first_fault_event_epoch_o(m10_first_fault_event_epoch_o[15:0]), .m10_first_fault_ack_i,` near the first_fault_* connections. See MAS.md §1/§8.
- **Withdrawn (Round C1)**: the `fabric_fatal_o[3:0]` 4-bit bitmap port — replaced by the 1-bit pulse + 3-bit cause enum.

## 2. Params
- GPGPU_OS=16, HIPI_OS=8, total=24, FABRIC_TIMEOUT=1024 cycles (per-slot watchdog).
- WLASTStallTimeout=256 cycles (G3 Round A); count frozen by `terminal_latched` once a slot's first synth terminal fires (RVA-10).
- **L-03 counter widths (C3G, mirror of the M13/M16 C3F pattern)**: the per-slot service-timeout counter `count_q` MUST be declared `>= 11-bit` (`count_q[10:0]`, max 2047 ≥ FABRIC_TIMEOUT=1024) and the per-slot WLAST-stall counter `wstall_count_q` MUST be declared `>= 9-bit` (`wstall_count_q[8:0]`, max 511 ≥ WLASTStallTimeout=256), so the terminal compare is representable without wrap. Unify BOTH counters to **counter-from-0 + `>=` compare + no-wrap assertion**: each counter resets to 0 on slot allocation, increments while pending, terminates on `count_q >= FABRIC_TIMEOUT` / `wstall_count_q >= WLASTStallTimeout` (`>=`, NOT `==`, so a skipped exact value cannot escape the guard), and carries a no-wrap assertion (`assert_m10_count_q_no_wrap`, `assert_m10_wstall_count_q_no_wrap`) that the counter never rolls over `2^width-1` before it is frozen/cleared. This closes the `count[N:0]==THRESHOLD` dead-guard class (2^(N+1) MUST exceed THRESHOLD AND compare MUST be `>=`).
- Scoreboard entry width = **28 bits** (G3 Round C3B RA-01 2026-07-12: `owner[0] + axi_id[5:0] + epoch[15:0] + state[2:0] + kind[0] + terminal_latched[0]` = 1+6+16+3+1+1 = 28). The `terminal_latched` bit is new in Round C1 (RVA-10). The earlier "25 bits" / "26 bits" counts are WITHDRAWN (miscounts of the same field set; see MAS.md `withdrawn_round_c3b_scoreboard_width_provenance`).
- **Arbiter (G3 Round C3B 2026-07-12, inductive-safety form)**: `Q_HIGH=4` (single-HIGH consecutive-handshake quota — applies ONLY in the single-HIGH window), `HIGH_RIVAL_MAX=4` (bound on `lost_opp[N]`, non-HIGH vs single-HIGH), `SAME_CLASS_MAX=1` (bound on `lost_opp[N]`, same-class RR — both-HIGH or both-EQUAL). Per-requester `lost_opp[N]` counter; `forced_grant_pending[N]` raises on bound-reach. Quota re-arms ONLY on the forced-grant handshake (RVA-05). Slot reservation for the forced winner (RVA-04). Forced-waiter withdrawal escape (RA-05). Frozen priority (RA-09, high→low): security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` → normal quota/RR. NO `eventually` in any SVA.
- **W-gate (G3 Round C1 2026-07-12)**: `WREADY_N` per master is a **registered output** that is a pure function of the AW-scoreboard state (combinational scoreboard read → registered WREADY); the W-gate is NOT a separate FSM state (RVA-08/09). NO timer-based orphan-W reclassification (RVA-07).
- **Withdrawn (Round C1)**: `AGE_MAX=3` (forced-grant subsumes the aging role); `W_max_awar=7`; `OS_DRAIN_BOUND=24576`; TOTAL bound `24583`; `W_GATE_ORPHAN_THRESHOLD=8`; the 8-cycle orphan-W synthetic terminal; the `cbb_aging_override` CBB instance.

## 3. CBB instances
```systemverilog
cbb_round_robin_arbiter #(.NumReq(2)) u_rr (...);   // signature: gpgpu_chiplets_cbb.sv, ports req/mask/consume/gnt; used for same-class (EQUAL-vs-EQUAL) arbitration
cbb_stream_mux   #(.NumInputs(2),  .DataWidth(1024+sideband)) u_mux_w (...);  // interconnect/, gated by w_gate_for_owner[1:0] (registered WREADY_N)
cbb_stream_demux #(.NumOutputs(2), .DataWidth(1024+sideband)) u_demux_r (...); // interconnect/
cbb_skid_buffer  #(.Width(1024+sideband)) u_skid_slave (...);                  // gpgpu_chiplets_cbb.sv
// 2ff epoch sync (consumer side, clk_mem) — instantiate inline using cbb_sync_2ff:
cbb_sync_2ff #(.Width(16), .Stages(2)) u_epoch_sync_m0 (.clk_dst_i(clk_mem), .rst_dst_ni(rst_mem_n), .d_async_i(m0_epoch_raw), .q_sync_o(m0_epoch_i));
cbb_sync_2ff #(.Width(16), .Stages(2)) u_epoch_sync_m1 (.clk_dst_i(clk_mem), .rst_dst_ni(rst_mem_n), .d_async_i(m1_epoch_raw), .q_sync_o(m1_epoch_i));
```
**Withdrawn (Round C1)**: the `cbb_fixed_priority_arbiter` instance (HIGH class is now a designation, not a strict-priority structure — the HIGH-quota + force-grant logic is inline in the arbiter) and the `cbb_aging_override` wrapper (aging subsumed by forced-grant).

## 4. FSM (see FSM.md — Domain B owns)
Forced-grant arbiter — **Round C3B inductive-safety form** (RA-02/03/04/05/09): three windows (both-HIGH same-class RR `SAME_CLASS_MAX=1`; single-HIGH HIGH-quota `Q_HIGH=4` + force-grant `HIGH_RIVAL_MAX=4`; none-HIGH same-class RR); per-requester `lost_opp[N]` safety counter; `forced_grant_pending[N]`; forced-waiter withdrawal escape (RA-05); frozen priority security/fatal → forced-reservation → aw_boost → normal quota/RR (RA-09). write_owner_lock; response_route; timeout (with SYNTH_RESP + `terminal_latched` freeze — RVA-10, regression); WLAST_stall; scoreboard_entry (with `terminal_latched` bit). **The Round-B W-gate FSM (GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED) is withdrawn** (RVA-08/09): the W-gate is a single registered form (`WREADY_N` is a registered output that is a pure function of scoreboard state), not a state machine. **The orphan_W FSM is withdrawn entirely (G3 Round C1 reconciliation 2026-07-12 Decision 2)**: M10 has NO orphan-W FSM, NO orphan-W terminal, NO fabricated BID, NO B-without-AW. W-before-AW is a progress path (registered `WREADY_N=0` backpressure + `aw_boost_req[N]` AW-priority-boost/reserve). Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10.

## 5. RTL
2-master ingress + AW owner lock + B/R response route (epoch-stamped 24-entry scoreboard, **28-bit entry incl. `terminal_latched`** (G3 Round C3B RA-01: 1+6+16+3+1+1=28; earlier 25/26 WITHDRAWN)) + **forced-grant arbiter — Round C3B inductive-safety form (three windows: both-HIGH RR `SAME_CLASS_MAX=1`; single-HIGH HIGH-quota `Q_HIGH=4` + force-grant `HIGH_RIVAL_MAX=4`; none-HIGH RR); per-requester `lost_opp[N]`; `forced_grant_pending[N]`; forced-waiter withdrawal escape (RA-05); frozen priority security/fatal → forced-reservation (wins over aw_boost) → aw_boost → normal quota/RR (RA-09); NO `eventually` in any SVA** + slave-side skid + C-10 synthetic terminal injection (first-terminal latches slot + freezes other watchdogs, RVA-10) + **NO orphan-W poison (Decision 2: withdrawn entirely; W-before-AW is a progress path: registered `WREADY_N=0` backpressure + `aw_boost_req[N]` AW-priority-boost/reserve; master abandonment handled by M09/M12 reset_epoch_handoff drain RVC-01/02)** + WLAST-stall watchdog + **registered W-gate (`WREADY_N` is a registered pure function of scoreboard state, RVA-08/09)** + `fabric_fatal_o` (1-bit sticky) + `fabric_fatal_cause_o[2:0]` mutually-exclusive canonical 5-value enum (NONE/SECURITY/PROTOCOL/TIMEOUT/RESERVED, RVA-11 + Decision 1) to M05.

## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.

## 7. Files to emit
- `rtl/fabric/axi_mem_fabric_2m1s.sv`; update `rtl/file_list.f`.
- **Withdrawn (Round C1)**: `rtl/fabric/cbb_aging_override.sv` — no longer emitted (forced-grant subsumes the aging role; the inline HIGH-quota logic is part of `axi_mem_fabric_2m1s.sv`).

## 8. Formal-proof OBLIGATIONS (NOT yet proven, HONEST; do NOT cite as proven until closed)
- **OI-M10-ARB-BSV-01**: prove `assert_m10_opportunity_bound_safety` (the Round C3B inductive-safety canonical — merges the Round-C1 duplicate `_6`/`_23`, RA-10/11/12) by BMC + k-induction on the forced-grant arbiter + scoreboard FSM under the §5.3 environment assumptions (MAS §5.3 SVA template). The property is `lost_opp[N] <= {HIGH_RIVAL_MAX=4, SAME_CLASS_MAX=1}` (forbidden-state, NO `eventually`). Also prove `assert_m10_forced_reservation_cancelled_on_withdrawal` (RA-05) as a companion. A two-requester executable reference model (main agent) is **spec-consistency evidence only** — NOT an RTL formal proof.
- **OI-M10-AW-W-GATE-01**: prove `assert_m10_aw_before_w_owner_gate_24` by invariant proof on the registered W-gate + scoreboard.
- Companion proofs (verification.md §4): per-slot terminal uniqueness + `terminal_latched` freeze (RVA-10); no-B-without-AW-context + no fabricated BID (RVA-06); fatal-cause enum disjoint + sticky (RVA-11); slot-reservation-for-forced-winner (RVA-04); quota-rearm-only-on-forced-grant (RVA-05 — applies to single-HIGH window only).
