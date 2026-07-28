---
title: "M14 dram_stack_controller — FSM"
module_id: M14
status: complete
revision: "mas-v6-g3-fix-round-c3b-2026-07-12-thermal-cumulative-l2-residency-rc11"
---

# M14 dram_stack_controller — FSM

## 1. FSMs

| FSM | Owner | States | Notes |
|---|---|---|---|
| sch_32ctx FSM | scheduler | IDLE/ISSUE/WAIT_RESP/RETIRE | 24R/8W with RR + bounded FP; 8W-cap backpressure (RVB-01) |
| write_completion FSM | wr_rsp_engine | AW_ACCEPT/W_BEATS/WR_ISSUE/WR_WAIT_RSP/B_EMIT | per-AW; emits AXI B only after matching wr_rsp_tag; gated by 8W capacity (RVB-01) |
| open_row_cache FSM | per-bank | HIT/MISS/REFRESH_PENDING | 64 banks |
| refresh_scrub FSM | refresh_scrub_engine | IDLE/CHARGE/ISSUE/REPAIR | per-bank refresh |
| ecc FSM | ecc_engine | ENCODE/CHECK/CORRECT/FAULT | per 128-bit slice (CE: correct-and-pass; UCE: poison + first-fault) |
| dram_init FSM | dram_init_fsm | POR/BISR/REPAIR_APPLY/BIST_FAIL/READY | BISR reload + repair + explicit FAIL path |
| thermal FSM | thermal_throttle | NORMAL/WARN_L1/**THROTTLE_L2_ACTIVE**/**THERMAL_FATAL_LATCHED** (Round C2 — RVC-08: split overloaded THROTTLE_L2_FATAL into recoverable throttle vs latched fatal; Round C3B — RC-11: add cumulative L2-residency budget trigger to THERMAL_FATAL_LATCHED, closing the 94-96 °C oscillation hole) | per-die comparison at 85/95 °C |

## 2. dram_init transition table (with explicit BIST/REPAIR FAIL path)

Encoding: 3-bit `init_state[2:0]`. Entry on rst_mem_n release. Timeout: BISR runs no longer than `BISR_TIMEOUT_CYCLES = 100_000`; exceeding → BIST_FAIL (no fabricated READY).

| Current | Entry action | Event | Next | Exit action | Timeout / rollback | Assertion ID |
|---|---|---|---|---|---|---|
| POR | hold dram_init_done_o=0; assert init_busy | por_n deassert + clk_mem alive + init_start | BISR | start BIST March-C across 4 data dies | n/a | assert_m14_dram_init_entry_1 |
| BISR | run March-C; collect repair decisions | bist_done & repair_decisions_valid & no_unrecoverable | REPAIR_APPLY | apply row/column remap | BISR_TIMEOUT_CYCLES → BIST_FAIL; rollback = re-run BISR once, then latched FAIL | assert_m14_bisr_reload_on_init_7 |
| BISR | (running) | bist_done & any_unrecoverable_row | BIST_FAIL | latch fail_code; raise first_fault | latched; requires por_n toggle to clear | assert_m14_dram_init_fail_path_9 |
| REPAIR_APPLY | write remap table; verify | remap_complete & verify_ok | READY | dram_init_done_o=1 (sticky) | verify fail → BIST_FAIL | assert_m14_dram_init_done_monotonic_8 |
| BIST_FAIL | hold dram_init_done_o=0; drive fail_code on perf_counters_o[7:0]; assert first_fault | por_n toggle only | POR | cold restart | latched until POR | assert_m14_dram_init_fail_path_9 |
| READY | continuous refresh loop | periodic refresh tick | READY | per-bank refresh | n/a | assert_m14_refresh_bounded_4 |

Rollback rule: BISR may be re-run at most once on transient timeout; a second failure latches BIST_FAIL until POR.

## 3. write_completion transition table (C-02 closure — gates AXI B; 8W capacity RVB-01)

Encoding: 3-bit `wr_state[2:0]`. One instance per in-flight AW (max 8 W-contexts; multiplexed by AW tag). Entry: AW_ACCEPT on AW valid/ready. Timeout: WR_RSP_TIMEOUT_CYCLES = 4096.

**8W capacity gate (RVB-01 G3 Round C1 2026-07-12)**: AW_ACCEPT is only entered when `w_pending_count < 8`. When all 8 W contexts are occupied (`w_pending_count == 8`), the scheduler holds `s_axi_awready=0` — M14 does NOT accept a 9th AW. This is legal AXI4 backpressure (AWVALID/READY may be deasserted at any time). The 9th-AW issuer (M10, then GPGPU/HIPI masters) stalls until a W context frees on the next B_EMIT. Because each accepted AW has a bounded lifetime (`WR_RSP_TIMEOUT_CYCLES = 4096`), the 8 contexts always drain in bounded time — backpressure cannot deadlock.

| Current | Entry action | Event | Next | Exit action | Timeout / rollback | Assertion ID |
|---|---|---|---|---|---|---|
| AW_ACCEPT | capture AW addr+tag; assign cmd_tag; increment w_pending_count | AW valid & AW ready (M14 accepts) AND w_pending_count<8 | W_BEATS | start W-beat counter; map addr[29:0] → canonical DPA; assert addr[47:30]==0 (else → fault) | n/a | assert_m14_wr_addr_canonical_10; **assert_m14_awready_low_at_8w_full** (RVB-01) |
| (scheduler, all states) | — | w_pending_count == 8 AND AW valid asserted | (hold) | drive s_axi_awready=0 (legal AXI backpressure; do NOT accept 9th AW) | bounded: w_pending_count decrements on next B_EMIT (≤ WR_RSP_TIMEOUT_CYCLES) | **assert_m14_awready_low_at_8w_full** (RVB-01) |
| W_BEATS | accept AXI W beats; encode SECDED; drive tsv wdata/wmask/wvalid | all W beats accepted (wlast) & wdata fully issued to TSV (wvalid&wready) | WR_ISSUE | push tagged wr-entry into pending table | AW/W timeout (1024c) → drop + first_fault | assert_m14_wr_wbeats_progress_11 |
| WR_ISSUE | assert cmd_valid with write opcode + cmd_tag | cmd_valid & cmd_ready (TSV accepted the write cmd) | WR_WAIT_RSP | start wr_rsp timeout counter | cmd never accepted (2048c) → first_fault, stay | assert_m14_wr_cmd_progress_12 |
| WR_WAIT_RSP | await wr_rsp_valid with matching wr_rsp_tag | wr_rsp_valid & wr_rsp_ready & wr_rsp_tag==pending & wr_rsp_code∈{OKAY,EXOKAY} | B_EMIT | clear pending entry; compose B resp from wr_rsp_code | WR_RSP_TIMEOUT_CYCLES → first_fault; no fabricated B (stay until recovery or reset) | assert_m14_wr_completion_by_tag_13 |
| WR_WAIT_RSP | (waiting) | wr_rsp_valid & matching tag & (wr_rsp_code==SLVERR or wr_rsp_poison==1) | B_EMIT | compose B=SLVERR; raise first_fault; record first-failing slice from ecc_status | as above | assert_m14_wr_poison_propagates_14 |
| WR_WAIT_RSP | (waiting) | wr_rsp_valid & matching tag & wr_rsp_code==SLVERR | B_EMIT | compose B=SLVERR; raise first_fault (refresh-collision; RC-13 Round C3B — collision is SLVERR+poison both directions, DECERR reserved for decode-miss only) | as above | assert_m14_wr_completion_by_tag_13 |
| B_EMIT | drive AXI B valid with resp from wr_rsp_code; BID = pending tag | B valid & B ready | AW_ACCEPT | free the W-context (decrement w_pending_count); the freed slot unblocks the 9th-AW stall (if any) | n/a | assert_m14_wr_b_only_after_wr_rsp_15; **assert_m14_no_completion_lost** (RVB-01); **assert_m14_tag_b_one_to_one** (RVB-01) |

Invariants:
- **No speculative B**: B valid is asserted in B_EMIT only, and B_EMIT is reachable solely via WR_WAIT_RSP on a matching `wr_rsp_tag`. There is no edge from AW_ACCEPT/W_BEATS/WR_ISSUE to B_EMIT.
- **Poison propagation**: `wr_rsp_poison==1` OR `wr_rsp_code==SLVERR` → AXI B resp SLVERR + `first_fault`.
- **Timeout**: WR_RSP_TIMEOUT_CYCLES expiry raises `first_fault` and leaves the AW outstanding; no fabricated B beat.
- **RVB-01 8W capacity + deadlock-freedom**: `w_pending_count` is bounded by 8 (one per W context). `s_axi_awready` is held low while `w_pending_count==8` (no 9th-AW acceptance). Every accepted AW eventually exits via B_EMIT (matching wr_rsp) or wr_rsp_timeout (first_fault + W-context reclamation), so `w_pending_count` monotonically returns below 8 in bounded time (`≤ WR_RSP_TIMEOUT_CYCLES = 4096` per context). Therefore the 9th-AW backpressure cannot deadlock.
- **RVB-01 tag one-to-one**: every accepted AW is assigned exactly one `cmd_tag` (from the free-tag pool); each `cmd_tag` receives exactly one `wr_rsp_tag` matching response; each `wr_rsp_tag` produces exactly one AXI B beat (BID = tag). No completion is lost, duplicated, or synthesized speculatively.

## 4. ecc transition table (per 128-bit slice; 8 parallel instances)

Encoding: 2-bit `ecc_state[1:0]` per slice.

| Current | Entry action | Event | Next | Exit action | Timeout / rollback | Assertion ID |
|---|---|---|---|---|---|---|
| ENCODE | compute 9 check bits over 128-bit data | encode_done | (issue write) | attach check bits to wdata slice | n/a | assert_m14_ecc_encode_16 |
| CHECK | recompute syndrome over rdata slice | syndrome==0 | (clean path) | mark slice clean (ecc_status slice = 00) | n/a | assert_m14_ecc_correctable_logged_2 |
| CHECK | (checking) | syndrome single-bit (CE) | CORRECT | flip the single erroneous bit | n/a | assert_m14_ecc_correctable_logged_2 |
| CHECK | (checking) | syndrome multi-bit (UCE) | FAULT | mark slice UCE (ecc_status slice = 10); set rpoison or wr_rsp_poison per direction | n/a | assert_m14_ecc_uncorrectable_fault_3 |
| CORRECT | apply correction; log syndrome in ECC CSR | done | (clean path) | forward corrected slice; mark slice CE (ecc_status slice = 01) | n/a | assert_m14_ecc_correctable_logged_2 |
| FAULT | raise first_fault; record first-failing slice index in CSR | first_fault observed by M05 / scheduler drains | FAULT | latch first-fault sticky until reset | n/a | assert_m14_ecc_uncorrectable_fault_3 |

Encoding map (H-03): slice status in `ecc_status[2s+1:2s]` = {00 clean, 01 CE, 10 UCE, 11 reserved}. UCE on read asserts `rpoison`; UCE on write asserts `wr_rsp_poison` (propagated through the write_completion FSM to AXI B SLVERR).

## 5. thermal transition table (M-01; Round C2 — RVC-08: split THROTTLE_L2_FATAL into THROTTLE_L2_ACTIVE vs THERMAL_FATAL_LATCHED; Round C3B — RC-11: cumulative L2-residency budget closes the 94-96 °C oscillation hole)

Encoding: 3-bit `thermal_state[2:0]` (was 2-bit; the Round C2 split requires a third bit to distinguish the recoverable throttle from the latched fatal). Operates over the 40-bit `thermal` field (5 dies × 8-bit signed °C). Compares max across all 5 dies.

**Round C3B (RC-11) additions:**
- A **cumulative L2-residency counter** `l2_residency_accum_q[31:0]` accumulates each cycle spent in `THROTTLE_L2_ACTIVE`. It does NOT reset on the `THROTTLE_L2_ACTIVE → WARN_L1` recovery edge — it only accumulates. It is cleared to 0 ONLY when temperature is sustained < 85 °C for the FULL recovery window (100_000 continuous cycles in NORMAL/WARN_L1 with `max_die_temp < 85 °C`). This means short oscillations (94-96 °C with period < the recovery window) that previously kept resetting the consecutive-persist counter on each THROTTLE_L2_ACTIVE exit now still make `l2_residency_accum_q` climb.
- A frozen cumulative budget `THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` (= a cumulative budget; ≈ 1 ms-equivalent window at the design's nominal operating frequency). When `l2_residency_accum_q` reaches `THERMAL_FATAL_L2_RESIDENCY_BUDGET` the FSM transitions to `THERMAL_FATAL_LATCHED` (cold-POR only) regardless of any intermediate WARN_L1 recoveries.
- The Round C2 consecutive-persist path (`persistent max_die_temp >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES = 10_000 cycles while in THROTTLE_L2_ACTIVE`) REMAINS as a SECONDARY trigger. **Both triggers** (consecutive-persist AND cumulative-residency) reach `THERMAL_FATAL_LATCHED`; either one firing is sufficient.

> **Superseded wording (RC-11, withdrawn, kept as a `>`-quoted record per contract):**
> > The Round C2 §5 table reached `THERMAL_FATAL_LATCHED` SOLELY via the consecutive-persist arc (`persistent max_die_temp >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES = 10_000 cycles while in THROTTLE_L2_ACTIVE`). The `THROTTLE_L2_ACTIVE → WARN_L1` recovery edge (max_die_temp < 85 °C sustained 100_000 cycles) implicitly reset the consecutive-persist counter on each oscillation. A workload oscillating 94-96 °C with period < 10_000 cycles (or any period that exits THROTTLE_L2_ACTIVE before the persist window completes) never tripped the consecutive-persist arc and therefore NEVER reached `THERMAL_FATAL_LATCHED` — an infinite thermal oscillation with no fatal latch.
>
> Round C3B fixes this by adding the `l2_residency_accum_q` cumulative counter (which does NOT reset on oscillation out of THROTTLE_L2_ACTIVE) plus the `THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` cumulative trigger. The consecutive-persist arc remains as a SECONDARY trigger (faster to fatal for a sustained-hot workload); the cumulative-residency arc is the PRIMARY closure of the oscillation hole. No Round C2 invariant (the THROTTLE_L2_ACTIVE/THERMAL_FATAL_LATCHED observability split, the cold-POR-only clear of `thermal_fatal_o`) is reverted.

> **Superseded wording (RVC-08, withdrawn, kept as a `>`-quoted record per contract):**
> > The prior §5 thermal table used a single 2-bit encoding with one overloaded state `THROTTLE_L2_FATAL` that conflated "throttle active awaiting recovery" with "latched fatal". The latch was not observable (no dedicated output), and the same state served as both the recoverable throttle and the terminal sink, making the recoverable-vs-fatal distinction untestable. Round C2 splits the overloaded state into `THROTTLE_L2_ACTIVE` (recoverable throttle; observable via `thermal_throttle_o=level 2` with `thermal_fatal_o=0`) and `THERMAL_FATAL_LATCHED` (latched fatal; observable via `thermal_fatal_o=1`). The previously-overloaded `THROTTLE_L2_FATAL` name is withdrawn; both new states retain the entry conditions of the old state, partitioned by persist-duration. No other § of M14 (write_completion, sch_32ctx, ecc, dram_init, invariants beyond the thermal line) is touched by this Round C2 scope.

| Current | Entry action | Event | Next | Exit action | Timeout / rollback | Assertion ID |
|---|---|---|---|---|---|---|
| NORMAL | sample thermal periodically (every 1024 cycles) | max_die_temp >= 85 °C | WARN_L1 | thermal_throttle_o = level 1 (QoS downshift); raise warn (non-fatal) | n/a | assert_m14_thermal_throttle_5 |
| WARN_L1 | continue sampling; QoS downshift active | max_die_temp >= 95 °C | **THROTTLE_L2_ACTIVE** (Round C2 — RVC-08) | thermal_throttle_o = level 2 (stall new issues); thermal_fatal_o=0 (RECOVERABLE — awaiting recovery) | n/a | assert_m14_thermal_throttle_5; **assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24** (Round C2 — RVC-08) |
| WARN_L1 | (monitoring) | max_die_temp < 80 °C (hysteresis) | NORMAL | thermal_throttle_o = level 0 | n/a | assert_m14_thermal_throttle_5 |
| **THROTTLE_L2_ACTIVE** (Round C2 — RVC-08; recoverable throttle) | stall new scheduler issues; only in-flight may complete; `thermal_throttle_o=level 2`, `thermal_fatal_o=0`; **accumulate `l2_residency_accum_q <= l2_residency_accum_q + 1` each cycle in this state (RC-11)** | **PRIMARY (RC-11 cumulative-residency): `l2_residency_accum_q >= THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000`** OR **SECONDARY (Round C2 consecutive-persist): persistent (max_die_temp >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES = 10_000 cycles while in THROTTLE_L2_ACTIVE)** | **THERMAL_FATAL_LATCHED** (Round C2 — RVC-08; latched fatal) | assert `thermal_fatal_o=1` (latched); raise first_fault to M05 (latched); `thermal_throttle_o` stays at level 2 (new issues remain stalled) | latched; only cold-POR clears `thermal_fatal_o` | assert_m14_thermal_throttle_5; **assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24** (Round C2 — RVC-08); **assert_m14_thermal_oscillation_reaches_fatal_25** (Round C3B — RC-11) |
| **THROTTLE_L2_ACTIVE** (Round C2 — RVC-08; recoverable throttle) | (throttling; `l2_residency_accum_q` continues to accumulate per RC-11) | max_die_temp < 85 °C sustained 100_000 cycles | WARN_L1 | thermal_throttle_o = level 1 (resume limited issue); thermal_fatal_o REMAINS 0 (was never latched); **`l2_residency_accum_q` is NOT reset on this edge (RC-11) — it continues to hold its accumulated value across the WARN_L1 excursion; it clears only on the full 100_000-cycle < 85 °C sustained NORMAL/WARN_L1 recovery window (see dedicated row below)** | n/a | assert_m14_thermal_throttle_5 |
| WARN_L1 or NORMAL (recovery window) | (monitoring temperature) | max_die_temp < 85 °C sustained for 100_000 CONTINUOUS cycles with NO entry into THROTTLE_L2_ACTIVE during the window (RC-11) | (stay in WARN_L1/NORMAL) | **clear `l2_residency_accum_q <= 0` (RC-11 cumulative counter reset condition — sustained cool recovery window, NOT on every oscillation)** | n/a | **assert_m14_thermal_oscillation_reaches_fatal_25** (Round C3B — RC-11: confirms the counter only clears on the sustained-cool window, NOT on short oscillation exits) |
| **THERMAL_FATAL_LATCHED** (Round C2 — RVC-08; latched fatal) | `thermal_fatal_o=1` held; first_fault latched; new issues permanently stalled | cold-POR only (`por_n_i==0`) | NORMAL (via cold-POR re-boot) | cold-POR clears `thermal_fatal_o`, clears first-fault latch, re-enters NORMAL | latched; cold-POR only | assert_m14_thermal_throttle_5; **assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24** (Round C2 — RVC-08) |
| **THERMAL_FATAL_LATCHED** | (latched; any non-POR event) | any non-POR event (incl. max_die_temp < 85 °C) | THERMAL_FATAL_LATCHED (hold) | `thermal_fatal_o=1` unchanged; first-fault latch unchanged; temperature recovery does NOT clear the latch (only cold-POR clears) | n/a | assert_m14_thermal_throttle_5 |

Threshold map: die 0 (base/interface), dies 1–4 (data dies); each occupies `thermal[8d+7 : 8d]`.

**Port addition (mirror to M14 MAS.md, main-agent-owned integration — RVC-08):**
- `thermal_fatal_o` — 1-bit latched fatal indicator. Asserted when the thermal FSM transitions from `THROTTLE_L2_ACTIVE` to `THERMAL_FATAL_LATCHED` via EITHER trigger: (PRIMARY, RC-11) `l2_residency_accum_q >= THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000`, OR (SECONDARY, Round C2) persistent >= 95 °C for > THERMAL_FATAL_PERSIST_CYCLES = 10_000 cycles while throttling. Stays high until cold-POR. DISTINCT from `thermal_throttle_o` (which is the level indicator: 0=normal, 1=warn, 2=throttle). The two outputs are observable as: `THROTTLE_L2_ACTIVE` ⇒ `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`; `THERMAL_FATAL_LATCHED` ⇒ `thermal_throttle_o=level 2` AND `thermal_fatal_o=1`. This port note lives in FSM.md §5; the main agent will mirror it into M14/MAS.md during integration (this Domain C scope does NOT own MAS.md).

**Internal register + param additions (RC-11; mirror to M14 MAS.md §params, main-agent-owned integration):**
- `l2_residency_accum_q[31:0]` — internal accumulator. Increments each cycle in `THROTTLE_L2_ACTIVE`. Does NOT reset on `THROTTLE_L2_ACTIVE → WARN_L1`. Clears to 0 ONLY on (a) cold-POR, or (b) `max_die_temp < 85 °C` sustained for 100_000 CONTINUOUS cycles without any THROTTLE_L2_ACTIVE entry during the window.
- `THERMAL_FATAL_L2_RESIDENCY_BUDGET = 100_000` — frozen cumulative-budget param (≈ 1 ms-equivalent window at the design's nominal operating frequency). Reach this budget while in `THROTTLE_L2_ACTIVE` → `THERMAL_FATAL_LATCHED` (PRIMARY trigger).

## 6. sch_32ctx transition table (32 contexts, each independently)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | AXI AW request decoded AND w_pending_count<8 (8W gate, RVB-01) | ISSUE | allocate W context; increment w_pending_count; issue TSV write cmd via write_completion FSM |
| IDLE | AXI AR request decoded AND r_pending_count<24 | ISSUE | allocate R context; issue TSV read cmd (with assigned cmd_tag) |
| IDLE | AXI AW request decoded AND w_pending_count==8 | IDLE (hold) | hold s_axi_awready=0 (legal AXI backpressure, RVB-01); do NOT accept 9th AW |
| ISSUE | TSV cmd accepted (cmd_valid & cmd_ready) | WAIT_RESP | await RDATA / wr_rsp |
| WAIT_RESP | read: rdata + ecc check ok | RETIRE | forward R to AXI |
| WAIT_RESP | read: ECC CE | RETIRE | log correction; forward corrected R |
| WAIT_RESP | read: ECC UCE | RETIRE | rpoison + first_fault; AXI R SLVERR |
| WAIT_RESP | write: AW/W handled by write_completion FSM (see §3) | RETIRE | AXI B emitted only on matching wr_rsp_tag |
| RETIRE | AXI B/R ready | IDLE | free context (write: decrement w_pending_count; read: decrement r_pending_count) |

## 7. Invariants
- 32 contexts total (24R/8W); RR + bounded FP override (no starvation).
- Open-row cache hit fast-path; miss triggers row-close + activate.
- Refresh interval bounded (7.8 µs per bank).
- Thermal throttle reduces QoS gracefully (level 1 → level 2 → fatal).
- Reset drains all 32 contexts (or timeout-poisons) before assert.
- **No speculative B**: AXI B is reachable only through the write_completion FSM on a matching `wr_rsp_tag`.
- **Address canonicality**: `addr[47:30] == 0` enforced as fatal; no alias.
- **RVB-01 8W-capacity + deadlock-freedom**: `w_pending_count ≤ 8` always; `s_axi_awready=0` whenever `w_pending_count==8` (legal AXI backpressure; no 9th-AW acceptance); every accepted AW drains in `≤ WR_RSP_TIMEOUT_CYCLES = 4096` so the 8W-full backpressure is bounded and cannot deadlock.
- **RVB-01 tag one-to-one (no completion lost)**: every accepted AW → exactly one `cmd_tag` → exactly one matching `wr_rsp_tag` → exactly one AXI B beat (BID = tag). No completion lost, duplicated, or synthesized.
