---
title: "M11 hipi_endpoint — FSM (G3 closure: C-07/C-11/C-12 + A.2/A.4/A.5 + RVB/RVC Round C2 2026-07-12 + RC Round C3B 2026-07-12)"
module_id: M11
status: complete
revision: "mas-v6-g3-round-c3b-2026-07-12"
---

# M11 hipi_endpoint — FSM

## 1. FSMs

| FSM | Owner | States | Notes |
|---|---|---|---|
| hipi_link FSM | link top | RESET/SIDEBAND_ALIVE/PROFILE_CHECK/TRAINING/READY/RETRAIN/LINK_DOWN/FATAL | SYS-037 link state; FATAL arcs C-07 FROZEN 2026-07-12; **RC-06 FROZEN 2026-07-12**: `retrain_success` input = `&phy_lanes_trained_i` AND `phy_retrain_done_i` (clk_hipi, level, PHY blackbox OI-HIPI-001 source); **RC-04 FROZEN 2026-07-12**: `link_down_recovery_count_q` is in clk_hipi (was clk_sb); **RC-03 FROZEN 2026-07-12**: `link_epoch_q` is owned/written by this FSM (not M02-sourced); **RC-05 FROZEN 2026-07-12**: FATAL escalation has global priority over RETRAIN/recovery in all DRAIN-exit cases |
| hipi_link_power | link top | U0 only (baseline) | orthogonal to link FSM; U1/U2 not-advertised |
| arq FSM | arq_engine | IDLE/TX_WAIT_ACK/REPLAY/DRAIN | bounded ARQ; replay profile FROZEN; retry semantics A.4 FROZEN; DRAIN watchdog-bounded |
| rx_dedup cache controller | rx_dedup_engine | PRIME/ACTIVE/INVALIDATE_ALL | C-12 FROZEN 2026-07-11; evict-per-ACK-and-window-advance |
| tc_scheduler FSM | tc_scheduler | ARB_RAS / ARB_RR_CTRL / ARB_RR_WR / ARB_RR_RD | A.5 FROZEN: strict-priority TC_RAS, RR over (TC_CTRL/TC_WR/TC_RD) |
| width_conv FSM | width_converter_1024_to_128 | FILL/EMIT | 8× 128-bit standard-side per 1024 internal beat |

## 2. hipi_link transition table (3-bit encoding extended with LINK_DOWN)

| Current | Event | Next | Action | Bindable assertion |
|---|---|---|---|---|
| RESET | clk_sb_i alive + sideband handshake | SIDEBAND_ALIVE | start profile exchange; stamp initial link_epoch | assert_m11_link_epoch_stamp_on_reset |
| SIDEBAND_ALIVE | profile_match | PROFILE_CHECK | verify AXI-only profile | assert_m11_link_state_transitions_1 |
| SIDEBAND_ALIVE | sideband_lost | FATAL | poison in-flight (none expected); raise first-fault; bind: C-07(c) | assert_m11_fatal_sideband_lost |
| PROFILE_CHECK | profile_ok | TRAINING | start per-lane training | assert_m11_link_state_transitions_1 |
| PROFILE_CHECK | profile_mismatch | FATAL | raise first-fault; gate data plane; bind: C-07(b) | assert_m11_fatal_profile_mismatch |
| TRAINING | all_lanes_trained | READY | enable data plane; bump link_epoch | assert_m11_link_epoch_stamp_on_ready |
| TRAINING | lane_loss beyond tolerance | FATAL | drain/poison; raise first-fault; bind: C-07(d) | assert_m11_fatal_lane_loss |
| READY | crc_error_threshold OR ack_timeout | RETRAIN | drain/poison outstanding | assert_m11_retrain_drains_outstanding_10 |
| READY | data Flit received while link_state != READY | FATAL | poison in-flight; raise first-fault; bind: C-07(a) | assert_m11_fatal_flit_not_ready |
| READY | sideband_lost | LINK_DOWN | poison in-flight; raise first-fault; start `link_down_recovery_count_q` (in clk_hipi per RC-04); attempt sideband-driven retrain; bind: C-07(c). Vacuous "transition to FATAL if not recovered" qualifier SUPERSEDED by the explicit bounded recovery arc below (RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12 counter in clk_hipi). | assert_m11_link_down_entry_starts_recovery |
| READY | **arq_drain_complete** (M11-INTERNAL one-cycle pulse from arq_engine on retry-exhaustion; NOT a chip top-level port) | LINK_DOWN | poison in-flight; raise first-fault; this arc has **priority over the crc_error_threshold/ack_timeout → RETRAIN path** (retry exhaustion is fatal-leaning; normal crc-retrain does not exhaust retries). **RC-05 FROZEN 2026-07-12**: FATAL escalation via arq_drain_complete has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just this branch). RVC-04 FROZEN 2026-07-12. | assert_m11_arq_drain_complete_drives_link_down |
| RETRAIN | retrain_success (RC-06: = `&phy_lanes_trained_i` all-asserted AND `phy_retrain_done_i` pulse; clk_hipi, level-held; no synchronizer; source = PHY/package blackbox OI-HIPI-001) | READY | resume; bump link_epoch; re-prime dedup cache | assert_m11_link_state_transitions_1; assert_m11_retrain_success_phy_source |
| RETRAIN | retrain_fail | LINK_DOWN | poison in-flight; raise first-fault; start `link_down_recovery_count_q` (in clk_hipi per RC-04) | assert_m11_link_state_transitions_1 |
| LINK_DOWN | sideband re-alive + retrain success within `LINK_DOWN_RECOVERY_TIMEOUT` (=8192 clk_hipi cycles = 16.384 µs @ 500 MHz, ~16.4 µs; RC-04 FROZEN 2026-07-12 — counter moved to clk_hipi, was 4096 clk_sb @ 250 MHz; derived = 2× worst-case SIDEBAND_ALIVE→PROFILE_CHECK→TRAINING→READY bringup) | TRAINING | normal bringup resumes; bump link_epoch; re-prime dedup cache. RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12: LINK_DOWN has a bounded recovery arc, it is NOT a FATAL-only state, and the entire arc runs in clk_hipi. | assert_m11_link_down_recovery_bounded |
| LINK_DOWN | `link_down_recovery_count_q >= LINK_DOWN_RECOVERY_TIMEOUT` (`>= 14'd8192` clk_hipi per RC-04; G-C3L-1 CLOSED 2026-07-14 — counter widened 13→14 bit `[13:0]`, comparator `==`→`>=`; was a dead counter, the old 13-bit `==8192` was unrepresentable and could never fire) without sideband re-alive + retrain success | FATAL | raise first-fault; cold-POR only. RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12. | assert_m11_link_down_timeout_to_fatal |
| FATAL | cold-POR (rst_hipi_n) | RESET | flush replay buffer; invalidate dedup cache; bump link_epoch | assert_m11_fatal_cold_por_only |

### C-07 FATAL arcs (FROZEN 2026-07-12) — FATAL is cold-POR-recoverable only

Each FATAL arc is explicit, has a trigger condition, an entry action, and a bindable assertion ID. FATAL means: poison all in-flight Flits (TC queues + replay buffer), raise `first_fault_o`, gate the data plane, and require a cold-POR (`rst_hipi_n`) to clear; on the cold-POR the replay buffer is flushed, the dedup cache is fully invalidated, and `link_epoch` bumps so any stale Flit from before the FATAL is rejected at RX.

| # | Trigger condition | Entry action | Bindable assertion |
|---|---|---|---|
| (a) | data Flit received while link_state != READY | poison in-flight; raise first-fault; gate data plane; require cold-POR | `assert_m11_fatal_flit_not_ready` |
| (b) | profile_mismatch during bringup (PROFILE_CHECK fail) | raise first-fault; gate data plane; require cold-POR | `assert_m11_fatal_profile_mismatch` |
| (c) | sideband_lost while link_state != RESET | poison in-flight; raise first-fault; require cold-POR | `assert_m11_fatal_sideband_lost` |
| (d) | lane_loss beyond tolerance (lane repair cannot cover) | drain/poison; raise first-fault; require cold-POR | `assert_m11_fatal_lane_loss` |

## 3. arq transition table (replay profile FROZEN 2026-07-11 + A.4 semantics 2026-07-12)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | TX Flit emitted | TX_WAIT_ACK | store replay copy in 512-entry replay buffer indexed by sequence[15:0]; set arq_deadline = now + 250 cycles |
| TX_WAIT_ACK | ACK received for seq | IDLE | free replay slot for that seq; RX-side dedup cache marks that seq "completed" |
| TX_WAIT_ACK | ack_timeout (250 clk_hipi cycles) | REPLAY | re-emit Flit (replay re-sends Flits ONLY; NEVER reissue DRAM/CSR/launch) |
| TX_WAIT_ACK | CRC_NACK received (RX detected per-Flit CRC9 failure) | REPLAY | re-emit the failed Flit (per-Flit ARQ; NO ECC correction on HIPI — CRC fail => retransmit) |
| REPLAY | Flit re-emitted (retry_count < 3) | TX_WAIT_ACK | increment retry_count (limit = **3 retransmit attempts per Flit** — A.4 FROZEN) |
| REPLAY | retry_count == 3 AND ACK still missing | DRAIN | poison all in-flight Flits; raise first-fault; on entering DRAIN-exit the arq FSM raises `arq_drain_complete` for one cycle (RVC-04 FROZEN 2026-07-12 — M11-INTERNAL signal, NOT a chip top-level port) which drives the link FSM READY→LINK_DOWN with priority over crc_error_threshold/ack_timeout→RETRAIN |
| any | link==RETRAIN or FATAL | DRAIN | drain replay buffer |
| DRAIN | drain-complete watchdog (arq_timeout_cycles × 2 = 500 cycles) elapsed AND replay buffer empty | LINK_DOWN (via link FSM, driven by the one-cycle `arq_drain_complete` pulse) | exit DRAIN; the `arq_drain_complete` pulse transitions the link FSM to LINK_DOWN; LINK_DOWN then follows the RVC-03/06 bounded recovery arc (**RC-04**: 8192 clk_hipi → TRAINING-or-FATAL). **RC-05 FROZEN 2026-07-12**: any subsequent FATAL-eligible condition from this DRAIN-exit has GLOBAL priority over a simultaneous RETRAIN/recovery trigger. |
| DRAIN | drain-complete watchdog elapsed AND replay buffer NOT empty | FATAL (via link FSM) | escalate to FATAL; DRAIN is NOT a sink state. **RC-05 FROZEN 2026-07-12**: this FATAL escalation has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch). |

### A.4 retry semantics (FROZEN 2026-07-12)

`arq_max_negotiations = 3` means **3 RETRANSMIT ATTEMPTS per Flit after the first TX** (4 total transmissions). The original transmission does NOT count against the counter. On exhaustion (retry_count reaches 3 with no ACK) → DRAIN (poison in-flight Flits) → LINK_DOWN → FATAL. DRAIN is bounded by a drain-complete watchdog (`arq_timeout_cycles × 2` = 500 clk_hipi cycles); if DRAIN is not empty at watchdog expiry, the FSM escalates to FATAL. DRAIN has an exit and is NOT a sink state.

## 4. rx_dedup cache controller (C-12 FROZEN 2026-07-11; RVB-02/03 Round C2 2026-07-12)

**Same-cycle priority (RVB-02 FROZEN 2026-07-12): query/hit-before-evict.** On any cycle, the dedup-cache lookup (query/hit) is resolved BEFORE any eviction for that cycle. A duplicate Flit whose entry is eligible-for-eviction this cycle still HITs (returns cached completion, suppresses re-execute). This makes `assert_m11_dedup_query_before_evict` provable.

**Depth = 528 entries (RVB-02/03 FROZEN 2026-07-12, DERIVED; supersedes the underived "≥512" minimum; RC-01 FROZEN 2026-07-12 ack_lag decomposed).** Derivation: worst-case live occupancy = replay_window (512, the max in-flight TX seqs the other side could re-send) + ack_lag_guard (16, **RC-01 per-component decomposition**: width_converter=8 clk_hipi + ack_process_pipeline=4 clk_hipi + eviction_writeback=2 clk_hipi + safety_margin=2 clk_hipi = 16). 512 + 16 = 528. Eviction condition is UNCHANGED (only after ACK sent for seq AND TX replay window advanced past seq).

**Storage primitive (RC-02 FROZEN 2026-07-12):** 1R1W dual-port (register-file or dual-port SRAM) with read-before-write same-cycle semantics realizes the query/hit-before-evict priority. Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is later substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used; a duplicate arriving in the 1-cycle window is held by the ARQ hold-until-ack contract (the original TX's completion path owns the side effect for that window).

| Current | Event | Next | Action |
|---|---|---|---|
| PRIME | link RESET → SIDEBAND_ALIVE → READY transition | ACTIVE | clear cache; allocate **528-entry** table keyed `link_epoch[15:0] + sequence[15:0]` (depth derived under RVB-02/03 Round C2; was underived "≥512" minimum) |
| ACTIVE | first arrival of (link_epoch, seq) | ACTIVE | execute side effect via M12/M13; store completion in cache keyed (link_epoch, seq); return completion |
| ACTIVE | in-flight duplicate (seq in active replay window, not yet completed) | ACTIVE | SUPPRESS duplicate Flit at RX (drop without re-executing side effect); the original TX's completion path owns the side effect |
| ACTIVE | completed duplicate (link_epoch, seq) has cached completion | ACTIVE | return cached completion to host; SUPPRESS (do NOT re-execute side effect) |
| ACTIVE | TX replay window advanced past seq AND ACK sent for seq | ACTIVE | evict that entry (eviction is never time-based). **Same-cycle priority RVB-02**: a query/hit for this entry earlier in the same cycle still HITs before this eviction applies. |
| ACTIVE | stale link_epoch (epoch mismatch at RX) | ACTIVE | drop the Flit as a soft error (no side-effect) |
| ACTIVE | RETRAIN that survives to READY | ACTIVE | bump link_epoch; entries with old epoch become stale and are eligible for eviction as the window advances |
| ACTIVE | FATAL | INVALIDATE_ALL | invalidate all entries; await cold-POR |
| INVALIDATE_ALL | cold-POR (rst_hipi_n) | PRIME | ready for next link bringup |

## 5. tc_scheduler FSM (A.5 FROZEN 2026-07-12; RC-16 FROZEN 2026-07-12 order frozen)

**RC-16 FROZEN 2026-07-12**: the scheduler order is frozen across all artifacts — **TC_RAS = strict-highest; TC_CTRL = round-robin BELOW TC_RAS** (competes equally with TC_WR/TC_RD); TC_WR/TC_RD = round-robin. The prior `d2d_traffic_class_and_cn_mapping.md` text that said "TC_CTRL highest priority" was WRONG and is corrected (revision bumped + supersede note added). This FSM table already encodes the correct order (TC_RAS strict-preempt; TC_CTRL/TC_WR/TC_RD round-robin).

| Current | Event | Next | Action |
|---|---|---|---|
| ARB_RR_CTRL / ARB_RR_WR / ARB_RR_RD | TC_RAS queue non-empty | ARB_RAS | strict-preempt: TC_RAS always wins arbitration when it has any entry |
| ARB_RAS | TC_RAS queue drained | ARB_RR_CTRL (or next non-empty of CTRL/WR/RD) | fall back to round-robin among (TC_CTRL, TC_WR, TC_RD) |
| ARB_RR_CTRL | emitted one Flit from TC_CTRL | ARB_RR_WR (if non-empty) else ARB_RR_RD | round-robin advance among (TC_CTRL/TC_WR/TC_RD) |
| ARB_RR_WR | emitted one Flit from TC_WR | ARB_RR_RD (if non-empty) else ARB_RR_CTRL | round-robin advance |
| ARB_RR_RD | emitted one Flit from TC_RD | ARB_RR_CTRL (if non-empty) else ARB_RR_WR | round-robin advance |

**A.5 independence proof**: TC_RAS is strict-priority over TC_CTRL/TC_WR/TC_RD. Therefore TC_RAS only needs a free slot in its own 8-entry FIFO to make forward progress; TC_WR/TC_RD saturation cannot deny TC_RAS a slot. This is the sole mechanism by which TC_RAS independence is provable (no reliance on standard VCs, which TC names do not redefine).

## 6. width_conv FSM (unchanged)

| Current | Event | Next | Action |
|---|---|---|---|
| FILL | 8 × 128-bit standard-side units accumulated | EMIT | emit one 1024-bit internal beat |
| EMIT | beat emitted | FILL | reset accumulator |

## 7. Invariants
- **C-11 FROZEN**: transport sequence[15:0] is on-wire in payload[383:368]; user payload is the 368-bit (= 46-byte) remainder; CRC9 covers header+sequence+user_payload = 389 non-CRC bits.
- **CRC9 profile — RVB-05 FROZEN 2026-07-12 (project-defined HIPI profile; no external standard specifies these params); RC-08 FROZEN 2026-07-12 (RX = DIRECT recompute, clean-check claim WITHDRAWN); H-01 FROZEN 2026-07-12 Round C3C (poly-notation correction + golden vectors regenerated)**. Width=9; Poly numeric mask=**0x119** (9-bit register XOR mask; **the numeric mask 0x119 is authoritative over any prose gloss**); poly algebra = **x^9+x^8+x^4+x^3+1** (taps at bit positions 8,4,3,0; full generator G(x)=0x319); Init=0x000; RefIn=False (no input reflection); RefOut=False (no output reflection); XorOut=0x000. Input bit order: MSB-first over the 389-bit field = header[4:0] (5b, MSB first) ++ sequence[15:0] (16b, MSB first) ++ user_payload[367:0] (368b, MSB first). The 9-bit CRC value is placed in the 11-bit Flit tail (tail carries CRC9[8:0] + 2 reserved/check bits). This is the project's `HIPI_AXI_ONLY_2P5D` profile CRC; it does NOT adopt an external standard's CRC9. **generator: arch_spec/SYS/hipi_crc9_reference_generator.md (authoritative)** — the single source of the register-update equation, the polynomial-long-division statement, and the V1..V5 golden vectors. **RC-08 RX check rule (FROZEN 2026-07-12)**: the RX check is EXACTLY ONE rule — recompute CRC9 over the frozen 389-bit field (header[4:0]+seq[15:0]+user_payload[367:0], MSB-first) and DIRECT-compare to received `tail[8:0]`. The prior "clean_check = 0x000 / residue-after-append" claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits. No residue-after-append property is claimed or required. **Golden vectors (field-CRC values the RX compares against; produced by two independent implementations — bitwise MSB-first LFSR + polynomial long division — that agree; H-01 Round C3C regeneration):**
  - V1: header=0b00000, seq=0x0000, payload=all-zero(368b) → CRC9 = 0x000
  - V2: header=0b00001, seq=0x0001, payload[367:0] only bit[0]=1 rest 0 → CRC9 = 0x18C
  - V3: header=0b11111, seq=0xABCD, payload=all-ones(368b) → CRC9 = 0x1B1
  - V4: header=0b10101, seq=0xFFFF, payload=all-zero(368b) → CRC9 = 0x00D
  - V5: header=0b00000, seq=0x0001, payload bits[367:304]=1 (64 ones) rest 0 → CRC9 = 0x07F

  > **WITHDRAWN — not reproducible from the frozen generator (Round C3C 2026-07-12).** The prior values ~~V2=0x03B~~ / ~~V3=0x1D3~~ / ~~V4=0x107~~ / ~~V5=0x167~~ and the prior prose gloss "x^9+x^4+x^3+1" (numeric 0x019) were never reproducible from the stated convention and are recorded here only as a provenance tombstone; never as live values. See arch_spec/SYS/hipi_crc9_reference_generator.md §6.
- **C-12 FROZEN (RVB-02/03 depth update Round C2 2026-07-12)**: RX dedup/completion cache (**528 entries DERIVED, keyed `link_epoch[15:0]+sequence[15:0]`**; supersedes underived "≥512" minimum) is the SOLE mechanism enforcing SYS-053 exactly-once above the ARQ engine. ARQ re-sends Flits ONLY. Depth derivation: replay_window (512) + ack_lag_guard (16) = 528. **Same-cycle priority (RVB-02): query/hit-before-evict** — a lookup is resolved before any eviction eligible this cycle.
- **A.2 FROZEN**: replay buffer = 512 full-Flit (400-bit) entries, indexed by sequence[15:0]; TX inserts on emit; RX-driven ACK evicts; wraparound safe (512 << 32768 half-space); TX MUST backpressure when in-flight == 512.
- **A.4 FROZEN**: `arq_max_negotiations=3` = 3 retransmit attempts per Flit (4 total transmissions). DRAIN is watchdog-bounded and is NOT a sink state.
- **A.5 FROZEN**: TC scheduler = strict-priority TC_RAS + round-robin (TC_CTRL/TC_WR/TC_RD). TC_RAS provably never blocked by TC_WR/TC_RD.
- **C-07 FROZEN**: 4 explicit FATAL arcs (Flit-not-READY, profile_mismatch, sideband_lost, lane_loss); FATAL cold-POR-recoverable only.
- **Sequence-wrap invariant — RVB-04 FROZEN 2026-07-12**: TX never transmits a sequence value that is still present in any live replay-buffer or dedup-cache entry. Sequence 0x0000 is RESERVED ("null/sentinel"); no live data Flit ever carries seq==0. The first transmitted seq after (re)train or wrap is 0x0001. At seq==0xFFFF (next would wrap): the arq FSM enters DRAIN (bounded by the existing 500-cyc drain watchdog), waits until replay buffer empty AND dedup cache empty for the current link_epoch, then bumps link_epoch by +1, then resets sequence to 0x0000 (next live seq = 0x0001). This is the UNIQUE wrap flow.
- **link_epoch invariant — RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 (M11-owned)**: link_epoch is monotonic and never takes value 0x0000 as a live epoch (0x0000 = "uninitialized/invalid"; RX rejects any Flit with link_epoch==0x0000). link_epoch starts at 0x0001 after cold-POR (**RC-03**: M11 link-local epoch first live value; NOT sourced from M02). FATAL→RESET bumps link_epoch by +1; if the increment would produce 0x0000 (wrap of the 16-bit epoch space), that is treated as a link-lifetime-exhausted FATAL requiring cold-POR (the epoch space is large enough that this is a never-in-practice event, but it is DEFINED, not silent). **RC-03 FROZEN 2026-07-12**: `link_epoch_q` is OWNED BY M11 (the link FSM is the writer); it is NOT sourced from M02's `current_epoch`. M02's `current_epoch` = SYSTEM reset epoch (cold-POR first boot = 0x0002); M11's `link_epoch_q` = LINK-local epoch (starts 0x0001, bumps on RETRAIN/FATAL-recovery). Different registers, different reset/increment rules — do not conflate them.
- **RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12 (counter in clk_hipi @ 8192)**: LINK_DOWN has a bounded recovery arc (`LINK_DOWN_RECOVERY_TIMEOUT`=**8192 clk_hipi cycles = 16.384 µs @ 500 MHz**, ~16.4 µs — RC-04: counter moved to clk_hipi, was 4096 clk_sb @ 250 MHz; same wall time, FSM's own domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears); the recovery arc (TRAINING-or-FATAL) runs entirely in clk_hipi. clk_sb→clk_hipi sideband signals (sideband_alive, retrain triggers — all single-bit level/toggle) cross via an EXPLICIT 2FF synchronizer (CDC matrix ref: CDC-11); no multi-bit signal crosses this path. It is NOT a FATAL-only state. The prior vacuous "transition to FATAL if not recovered" qualifier on the READY→LINK_DOWN arc is SUPERSEDED.
- **RVC-04 FROZEN 2026-07-12; RC-05 FROZEN 2026-07-12 (global FATAL priority)**: arq_engine → link coupling via the M11-INTERNAL signal `arq_drain_complete` (one-cycle pulse on DRAIN-exit; NOT a chip top-level port — it is a module-internal wire between the two M11 sub-engines). The link FSM READY→LINK_DOWN arc on `arq_drain_complete` has priority over the crc_error_threshold/ack_timeout → RETRAIN path. **RC-05 FROZEN 2026-07-12**: FATAL escalation (arq_drain_complete → FATAL branch via LINK_DOWN timeout) has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch).
- Replay re-sends Flits ONLY; never reissues DRAM write, CSR write, or GPGPU launch (SYS-053).
- 4 independent TC queues (TC_CTRL / TC_RAS / TC_WR / TC_RD), 8 entries each.
- Link state READY required for bulk adapter data plane.
- U0 baseline only; no U1/U2 advertisement.
