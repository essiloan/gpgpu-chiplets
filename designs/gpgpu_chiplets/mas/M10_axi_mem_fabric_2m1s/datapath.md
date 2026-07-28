---
title: "M10 axi_mem_fabric_2m1s — Datapath"
module_id: M10
status: complete
revision: "mas-v5-g3-round-c1-2026-07-12-datapath-rewrite-rva06-rva11"
---

# M10 axi_mem_fabric_2m1s — Datapath

> **Round C1 2026-07-12 rewrite.** Live rewrite (not patch-marked) to close G3 spec-review
> findings **RVA-06, RVA-07, RVA-08, RVA-09, RVA-10, RVA-11** on the datapath surface:
> - **RVA-06:** no fabricated orphan-W BID; every synthesized B has a matching accepted AW (BID ==
>   AW ID + epoch). No synthetic-BID datapath mux.
> - **RVA-07:** the 8-cycle `W_GATE_ORPHAN_THRESHOLD` is removed; W backpressure is paired with an
>   AW-priority-boost reserve path.
> - **RVA-08/09:** the w_gate is a registered-output gate (not an FSM). `WREADY_N` is registered;
>   `w_gate_for_owner[N]` is a pure scoreboard-state wire; only a small `w_wait_cnt[N]` monitor
>   counter remains for the AW-priority-boost trigger.
> - **RVA-10:** per-slot `frozen` latch added; on first terminal the per-slot `count_q` AND
>   `wstall_count_q` freeze (no second synth).
> - **RVA-11:** shared `fabric_fatal_o[3]` bitmap replaced by a 3-bit mutually-exclusive
>   `fabric_fatal_cause_o[2:0]` enum (see FSM §11).
>
> Round B `cbb_aging_override` and the fabricated orphan-W BID-mux datapath are **withdrawn**.

## 1. Pipeline / latency

- Arbiter grant: 1 cycle registered (no combinational READY loop, SYS-055 WPB-03).
- AW/W/B/AR/R mux: 1-cycle register per channel.
- **`WREADY_N` is a registered output** (RVA-08, SYS-055): driven by a flip-flop that is a
  combinational read of `w_gate_for_owner[N]` (scoreboard-state wire) AND downstream-skid-not-full
  AND owner-lock-respecting. The WREADY→WVALID return path therefore has a 1-cycle register cut —
  no combinational WVALID/WREADY loop. The 1-cycle register latency is already budgeted in the
  per-channel 1-cycle mux register above (no new latency added by Round C1).
- Total master->slave latency: ~2 cycles per channel.
- Synthetic terminal (C-10): injected at the master-facing response mux; 1-cycle latency from
  SYNTH_RESP state to master B/R valid. **Every synthesized B carries the BID of the accepted AW
  it terminates** (RVA-06 — no fabricated BID, no synthetic BID pool).

## 2. Critical path

- 1024-bit AW/W data mux from 2 masters -> 1 slave; WPB-03 multicycle (1 cycle same-domain).
- 16-bit epoch compare per response (24-entry scoreboard XOR); adds <0.1 ns.
- **Round C1 (RVA-10):** the per-slot `frozen` latch is a single flip-flop per slot that gates the
  count_q/wstall_count_q increment enables; timing-neutral (gate-enable, not in the data path).
- **Round C1 (RVA-11):** the `fabric_fatal_cause_o[2:0]` enum is a 3-bit registered priority-encode
  of {SECURITY, PROTOCOL, TIMEOUT} into a first-fault-hold register; adds <0.05 ns over the Round B
  4-bit bitmap. (Under the G3 Round C1 reconciliation 2026-07-12 canonical 5-value enum — Decision 1
  — the priority-encode source set is {firewall_reserved→SECURITY, stale_epoch / decode_miss /
  firewall_deny_deverr / firewall_deny_slverr / late_real_after_synth /
  b_without_aw_context→PROTOCOL, service_timeout / wlast_stall→TIMEOUT}; enum values 3'b100 /
  3'b101 / 3'b110 / 3'b111 are RESERVED and never emitted.)

## 3. Queue/buffer ownership

- BID/RID + epoch response scoreboard: 24 entries × **28 bits** (G3 Round C3B RA-01 2026-07-12: real field sum) =
  `{owner[0], axi_id[5:0], epoch[15:0], state[2:0], kind[0], frozen[0]}` = 1+6+16+3+1+1 = 28.
  - (C-08/C-09 epoch field added G3 Round A 2026-07-12; **`frozen[0]` field added Round C1 2026-07-12 (RVA-10)**. The earlier "25 bits" (Round A) and "26 bits" (Round C1) counts are WITHDRAWN — see `withdrawn_round_c3b_scoreboard_width_provenance` in MAS.md §3.)
- Output skid at slave boundary (cbb_skid_buffer Width=1024+sideband).

## 4. CDC FIFO params

- None inside M10 (CDC handled by M09 at GPGPU side and M12 at HIPI side; M10 is purely clk_mem).
- m0_epoch_i / m1_epoch_i are 2ff-synced into clk_mem at the M10 boundary (consumer side; per M02
  MAS §7 distribution table).

## 5. CBB instances (Round C1)

- `cbb_round_robin_arbiter` @ cbb/rtl/gpgpu_chiplets_cbb.sv (NumReq=2) — wrapped by the Round C1
  **Q_HIGH=4 quota + force-grant wrapper** (rtl/fabric/, new — replaces the withdrawn
  `cbb_aging_override`). The wrapper exposes `high_quota_cnt`, `force_grant_pending`, and
  `aw_boost_req[N]` to the arbiter decision (FSM §12.2).
- `cbb_stream_mux` / `cbb_stream_demux` @ cbb/rtl/interconnect/ (per-master ingress + response demux).
- `cbb_skid_buffer` @ cbb/rtl/gpgpu_chiplets_cbb.sv (slave-side output skid).
- **WITHDRAWN (Round C1):**
  - `cbb_fixed_priority_arbiter` with the HIGH-class FP override (replaced by the Q_HIGH quota wrapper).
  - `cbb_aging_override` (RVA-03/RVA-05 — under forced-grant the aging override has no independent
    derivable role; the forced grant already bounds EQUAL wait).
  - Fabricated-BID datapath mux (RVA-06 — every synth B now reuses the accepted AW's BID + epoch;
    no separate synthetic-BID pool).

## 6. Data/control/test

Data plane only, with:

- epoch-tagged scoreboard (C-08/C-09)
- synthetic terminal injection (C-10) — B reuses AW's BID + epoch (RVA-06)
- fatal cause enum to M05 (RVA-11: `fabric_fatal_cause_o[2:0]` + 1-bit sticky `fabric_fatal_o`)
- arbiter Q_HIGH=4 quota + force-grant wrapper (Round C1, opportunity-bound)
- per-slot `frozen` latch (RVA-10)
- L-02 W-gate as a registered-output gate (RVA-08/09, no FSM, §7 below).

## 7. L-02 W-gate datapath — registered-output form (REQ-M10-F13, RVA-08/09, Round C1)

> **Round C1 form.** The Round B w_gate FSM + `W_GATE_ORPHAN_THRESHOLD=8` datapath is WITHDRAWN.
> The w_gate is now a single registered-output gate plus a small `w_wait_cnt[N]` monitor counter
> that drives the AW-priority-boost trigger. Full transition semantics in FSM §10.

### 7.1 Signals

- `w_gate_for_owner[1:0]` (per master, 1 bit each) — **pure combinational function of the AW
  scoreboard state** (a wire, not an FSM state):
  `w_gate_for_owner[N] = ∃ slot : slot.owner==N ∧ slot.kind==W ∧ slot.state ∈ {ALLOC_ISSUED, ALLOC_DONE}`.
- `WREADY_N` (per master, 1 bit each) — **registered output** (RVA-08, SYS-055 WPB-03). On each
  clk_mem edge:
  `WREADY_N <= w_gate_for_owner[N] AND (downstream W skid not full) AND (write_owner==N OR write_owner idle)`.
  No combinational WVALID/WREADY loop.
- `w_wait_cnt[N][3:0]` — 4-bit per-master wait monitor counter for the AW-priority-boost trigger.
  Increments each cycle that `WVALID_N==1 AND w_gate_for_owner[N]==0`; clears on the WLAST
  handshake that closes the AW owner lock. **Has NO maximum-value terminal arc** (RVA-07) — the
  counter exists ONLY to assert `aw_boost_req[N]`.
- `aw_boost_req[1:0]` (per master, 1 bit each) — asserted to the arbiter when
  `w_wait_cnt[N] >= W_AW_BOOST_THRESHOLD` (frozen = 1 cycle, so the boost fires as soon as a W is
  observed without AW context). The arbiter force-advances N's AW-accept into the next free slot
  (reserved; HIGH cannot refill it, FSM §12.2).

### 7.2 Hot-path latency

No new latency on the hot path: when the AW scoreboard already has a slot (the normal case),
`w_gate_for_owner[N]` is asserted combinationally from scoreboard state and `WREADY_N` rises on
the next clk_mem edge (1-cycle registered) — the W mux advances in the same 1-cycle budget as the
other channel muxes (§1).

### 7.3 Withdrawn (Round C1)

- `W_GATE_ORPHAN_THRESHOLD = 8 cycles` (RVA-07) — removed; no orphan-W terminal path.
- The GATE_CLOSED/GATE_OPEN/ORPHAN_FORCED FSM states (RVA-08/09) — removed; the gate is a
  registered output, not an FSM.
- The fabricated-orphan-BID datapath mux (RVA-06) — removed; every synth B reuses the AW's BID.

## 8. Per-slot `frozen` latch datapath (RVA-10)

Each of the 24 scoreboard slots carries a 1-bit `frozen` latch (added to the scoreboard entry,
§3). On the FIRST terminal event for a slot (real slave response OR synthetic terminal OR
WLAST-stall synth), the latch is set. While `slot.frozen==1`:

- the per-slot `count_q` (timeout FSM, FSM §3) increment-enable is forced to 0 (count_q freezes).
- the per-slot `wstall_count_q` (WLAST-stall FSM, FSM §8) increment-enable is forced to 0.
- the synth-emission mux for that slot is gated off (no second synth terminal of any kind).

This makes the per-slot 1024-cyc timeout and the per-slot 256-cyc WLAST-stall watchdog
**mutually exclusive** per slot (RVA-10): whichever fires first latches `frozen` and the other
becomes a no-op. Bindable: `assert_m10_timeout_count_freezes_on_synth_27` (FSM §9).

## 9. `fabric_fatal_cause_o[2:0]` datapath (RVA-11)

- The Round B 4-bit shared `fabric_fatal_o[3]` cause bitmap is **withdrawn**.
- Round C1 introduces (under the G3 Round C1 reconciliation 2026-07-12 canonical 5-value form — Decision 1):
  - `fabric_fatal_o` (1 bit, sticky, to M05) — OR of "any cause != NONE latched".
  - `fabric_fatal_cause_o[2:0]` (3 bits, first-fault-hold, to M05) — mutually-exclusive canonical
    5-value enum (FSM §11): NONE=000, SECURITY=001, PROTOCOL=010, TIMEOUT=011, RESERVED=100;
    3'b101 / 3'b110 / 3'b111 reserved-illegal (never emitted by Round C1 logic).
- The cause is latched by a priority-encoder over the per-event one-hot sources
  `{firewall_reserved→SECURITY, stale_epoch→PROTOCOL, decode_miss→PROTOCOL,
  firewall_deny_deverr→PROTOCOL, firewall_deny_slverr→PROTOCOL, late_real_after_synth→PROTOCOL,
  b_without_aw_context→PROTOCOL, service_timeout→TIMEOUT, wlast_stall→TIMEOUT}` into a
  first-fault-hold register (authorized-clear by M05 only). (Under Decision 1, the earlier Round
  C1 wider 8-value form (STALE_EPOCH / DECODE_OR_FIREWALL / SERVICE_TIMEOUT / WLAST_STALL) is
  collapsed into PROTOCOL and TIMEOUT; late-real-after-synth is now PROTOCOL, not SECURITY.)
- No bit reuse: each cause is a distinct enum value (RVA-11). The firewall decision
  (ALLOW/DENY_DEVERR/DENY_SLVERR/RESERVED) maps into this enum consistently (see SYS contracts
  `memory_ownership_and_firewall_contract.md` §8 and `minimal_address_firewall_contract.md` §8):
  ALLOW→NONE, DENY_DEVERR/DENY_SLVERR→PROTOCOL, RESERVED `2'b11`→SECURITY.

## First-fault leg envelope register (C3H F-01/F-03/F-05)

The first-fault producer leg (MAS §8) carries a single **envelope hold register** that latches
the full 168-bit first-fault envelope `{event_epoch[15:0], launch_sequence[31:0]=0, fault_code[7:0],
requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]=0}` on the FIRST non-`NONE`
fatal-detection cycle. The register is loaded ATOMICALLY with a single write-enable (F-01) — all
fields are captured on the same cycle so no field can skew relative to another:

- `event_epoch[15:0]` (envelope[167:152]) is sampled directly from `current_epoch_i[15:0]` (the
  clk_mem fabric reset-epoch stamp, distinct from the per-master m0/m1 transaction epochs) at the
  capture cycle (F-03). It is NOT back-filled at aggregation time and is NOT updated while
  `m10_first_fault_valid_o` is high.
- `launch_sequence` and `reset_cause` are M10-contributes-0 (the aggregator fills them).
- `fault_code` / `requester_id` / `address` / `syndrome` are the §8 producer fields.

Once loaded, the register and `m10_first_fault_valid_o` are HELD stable (bit-frozen) until
`m10_first_fault_ack_i` from the M05 LEG_MEM sub-aggregator (F-05, bounded FIRST_FAULT_ACK_MAX_CYCLES=4).
At most one un-ACKed event is outstanding; a second distinct fabric fault is held off until the
current one is consumed. The envelope crosses clk_mem→clk_sys through the existing CDC-05 req/ack
mailbox (stable-while-valid) — NO free-running multi-bit 2FF of the raw fields. Bindable:
`assert_m10_first_fault_payload_hold_until_ack` (hold-until-ack incl. event_epoch) and
`assert_m10_first_fault_event_epoch_stamped_at_capture` (event_epoch == current_epoch_i sampled at
the capture cycle, no back-fill).
