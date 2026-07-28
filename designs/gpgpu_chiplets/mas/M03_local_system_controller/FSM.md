---
title: "M03 local_system_controller — FSM"
module_id: M03
status: complete
revision: "mas-v6-g3-round-c3k-2026-07-13-recovery-drain-9bit-ge-nowrap-priority-g1"
---

# M03 local_system_controller — FSM

## 1. State encoding (system_activity; 3-bit)

| State | Encoding | Meaning |
|---|---|---|
| RESET | 3'b000 | por_n asserted or post-POR before clock release |
| EARLY_MGMT | 3'b001 | clk_sys released, M04 lifecycle read |
| INITIALIZING | 3'b010 | HIPI sideband training + DRAM init in progress |
| OPERATIONAL | 3'b011 | data plane enabled, all 4 roots + link ready |
| DEGRADED | 3'b100 | partial fault (one root lost or one interface down); management plane alive |
| RECOVERY | 3'b101 | scoped reset in progress; outstanding drain/cancel/poison |
| LOCKED_FAIL_STOP | 3'b110 | C-03 fatal quiesce; data plane + mgmt plane frozen; ONLY cold POR exits |

> `3'b111` reserved/illegal → first-fault and force into LOCKED_FAIL_STOP (defensive default).

## 2. Transition table (event → next / action)

| Current | Event | Next | Action |
|---|---|---|---|
| RESET | !rst_ni==0 (POR deassert) & m02_alive_i[0] | EARLY_MGMT | capture reset_cause=POR; latch epoch_at_boot=m02_current_epoch_i |
| EARLY_MGMT | m04_auth_result_i & m04_lifecycle_i!=LOCKED | INITIALIZING | telemetry.cycle_cnt start |
| EARLY_MGMT | m04_lifecycle_i==LOCKED | EARLY_MGMT (hold) | gate data plane |
| INITIALIZING | m11_link_state_i==READY & m14_dram_init_done_i | OPERATIONAL | sys_boot_done_o=1 |
| INITIALIZING | m11_link_state_i==FATAL | DEGRADED | raise first-fault; partial plane |
| OPERATIONAL | any m02_alive_i[d]==0 | DEGRADED | disable data_plane_enable for that domain |
| OPERATIONAL | m05_first_fault_i escalation | RECOVERY | drain via M02 sw_reset_req_o; recovery_drain_count_q=0 |
| OPERATIONAL | m06_security_violation_i==1 | LOCKED_FAIL_STOP | C-03; see §3 |
| DEGRADED | operator sw_reset via CSR | RECOVERY | start drain; recovery_drain_count_q=0 |
| DEGRADED | m06_security_violation_i==1 | LOCKED_FAIL_STOP | C-03; see §3 |
| RECOVERY | all m02_busy_i==0 within window (clean-drain success — evaluated BEFORE the timeout compare) | RESET | re-enter boot (system reset); reset_cause retained |
| RECOVERY | recovery_drain_count_q >= RecoveryDrainTimeoutCycles (`>= 9'd256`, C-04 drain watchdog; only if drain NOT complete this cycle) | LOCKED_FAIL_STOP | C-04; see §4 |
| RECOVERY | m06_security_violation_i==1 | LOCKED_FAIL_STOP | C-03; security escalation preempts drain |
| LOCKED_FAIL_STOP | any non-POR event (warm reset, sw_reset_req, fault_reset_req, CSR write) | LOCKED_FAIL_STOP (hold) | stay locked; raise first-fault on every blocked attempt |
| LOCKED_FAIL_STOP | por_n_i==0 (cold POR) | RESET | clear fail_stop_locked_o; capture reset_cause=POR |

> **RECOVERY next-state priority (fixed, explicit — G1 Round C3K):** each RECOVERY cycle the next state is resolved in this strict priority order, so a legitimate just-completed drain always wins over a same-cycle timeout:
> 1. cold POR / reset (`!por_n_i` / async reset) — highest.
> 2. `m06_security_violation_i==1` → LOCKED_FAIL_STOP (C-03 security escalation preempts drain).
> 3. **clean-drain success** (`!(|m02_busy_i)`, drain_empty) → RESET — evaluated BEFORE the timeout compare.
> 4. `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` (`>= 9'd256`, C-04 watchdog, drain NOT complete) → LOCKED_FAIL_STOP.
> 5. otherwise stay in RECOVERY and increment `recovery_drain_count_q` (saturating at the threshold, no wrap) — lowest.

> **NOTE (L-03 Round C3F — non-arc guard clarification):** the `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` (C-04 drain watchdog) guard fires ONLY in the RECOVERY state — the drain counter is armed and increments exclusively in RECOVERY (see the `OPERATIONAL → RECOVERY` arc which resets `recovery_drain_count_q=0`, and the `RECOVERY → LOCKED_FAIL_STOP` C-04 arc). In OPERATIONAL the counter does not run, so `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` cannot be true as an OPERATIONAL transition trigger. A previously-listed OPERATIONAL row for this guard was a permanently-false ("for completeness") arc and was REMOVED (L-03) so a reader / RTL generator does not mistake it for a live transition. It is documented here as a non-arc, not in the live transition table.

## 3. LOCKED_FAIL_STOP entry/exit semantics (C-03)

**Entry action** (on any arc into `3'b110`):
1. `fail_stop_locked_o <= 1'b1` (sticky; drives M01 data_plane_enable=0 and forces M04 lifecycle=LOCKED via the security override path).
2. `sys_boot_done_o <= 1'b0`.
3. `csr_system_activity_state_o <= 3'b110`.
4. Raise first-fault to M05 tagged with `{cause=FAIL_STOP, source_state=<previous>, epoch=m02_current_epoch_i}`.
5. Drop `sw_reset_req_o=4'b0` (do NOT issue further warm resets; they cannot clear fail_stop).
6. Stop telemetry cycle_cnt increments (frozen-state for post-mortem determinism).

**Exit action**: ONLY on cold POR (`por_n_i==0`). Clears `fail_stop_locked_o`, clears `recovery_drain_count_q`, clears `sw_reset_req_o`, re-arms the boot FSM. There is **no** warm/fault/CSR exit — `assert_m03_locked_fail_stop_only_cold_por_exit` binds this (see verification.md).

**Timeout**: none (intended to be terminal until POR).

**Rollback/quiesce**: no rollback (fatal). On entry, M03 quiesces by (a) dropping sys_boot_done_o, (b) dropping sw_reset_req_o, (c) signaling M04 to LOCKED. Outstanding M10/M09/M12 traffic is left to drain via the per-domain M02 forced reset that M04's LOCKED escalation issues — M03 itself does NOT attempt further drain handshakes.

**Bindable assertion**: `assert_m03_locked_fail_stop_only_cold_por_exit` — `(state==LOCKED_FAIL_STOP && !por_n_i) |-> next_state==RESET; (state==LOCKED_FAIL_STOP && por_n_i) |-> state_stable && fail_stop_locked_o==1`.

## 4. RECOVERY drain watchdog (C-04)

**Timer**: `recovery_drain_count_q` (**9-bit, `[8:0]`, declared width** — G1 Round C3K; clk_sys increments by 1 ONLY while `state==RECOVERY && (|m02_busy_i)`, starts at 0 on RECOVERY entry, **saturates/holds at the threshold, no wrap — never rolls 511→0**). A natural `[7:0]` 8-bit counter (max 255) can NEVER equal the power-of-two threshold 256; the 9-bit width (`2^9=512>256`) makes the threshold representable and reachable.

**Threshold**: `RecoveryDrainTimeoutCycles = 256` (param; rationale: 4 domains × M02 per-domain `DrainTimeoutCycles=16` × 4× margin for sequencer inter-domain ordering). The threshold VALUE is unchanged; only the counter width (`[8:0]`), the comparator (`>=`), and the no-wrap/saturate semantics were hardened in G1 Round C3K.

**Event**: `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` (`>= 9'd256`, a `>=` compare, NOT `==`) while any `m02_busy_i[d]==1` AND clean-drain success (`!(|m02_busy_i)`) did NOT occur this cycle (clean-drain is evaluated first — see §2 priority note).

**Action on timeout**:
1. Transition RECOVERY → LOCKED_FAIL_STOP (NOT back to RESET; NOT to DEGRADED — a drain that cannot complete is treated as a fatal security/liveness break).
2. `recovery_drain_watchdog_o` latches `m02_busy_i` snapshot (which domain(s) stuck) into a sticky field readable via M05.
3. `reset_cause_o <= FAULT`.
4. raise first-fault tagged `{cause=RECOVERY_DRAIN_TIMEOUT, stuck_domains=<snapshot>, epoch=m02_current_epoch_i}`.

**Rollback/quiesce**: no rollback (fatal). The stuck domain is left under M02's per-domain forced reset path (which will assert its own rst_d_n_o independently); M03 itself stops issuing sw_reset_req (drops to 0 on entry to LOCKED_FAIL_STOP).

**Bindable assertions**:
- `assert_m03_recovery_drain_timeout_to_failstop` — `(state==RECOVERY && recovery_drain_count_q >= RecoveryDrainTimeoutCycles && |m02_busy_i) |-> next_state==LOCKED_FAIL_STOP`.
- `assert_m03_recovery_drain_progress_or_timeout` — for all RECOVERY cycles, either `|m02_busy_i` eventually deasserts within RecoveryDrainTimeoutCycles (→ RESET) or LOCKED_FAIL_STOP is entered — RECOVERY cannot exit to any other state at the watchdog boundary.
- `assert_m03_recovery_drain_no_wrap` — **G1 Round C3K** — `recovery_drain_count_q[8:0]` never wraps 511→0 while `state==RECOVERY`: once it reaches `RecoveryDrainTimeoutCycles (9'd256)` it saturates/holds (never rolls to 0 or runs past 256), so the timeout compare cannot be skipped by a wrap. 9-bit counter: `2^9=512>256`.
- `assert_m03_recovery_drain_fires_at_256` — **G1 Round C3K** — with a domain held busy through RECOVERY, `recovery_drain_count_q` counts 0→256 and the FSM fires RECOVERY→LOCKED_FAIL_STOP at `>= 9'd256` (proves the escape is REACHABLE — closing the dead-escape class bug where an 8-bit `[7:0]` counter (max 255) can never equal 256).
- `assert_m03_recovery_clean_drain_wins` — **G1 Round C3K** — if `!(|m02_busy_i)` (drain complete) in the same cycle `recovery_drain_count_q` would reach `9'd256`, the clean-drain success exit wins (→ RESET), NOT LOCKED_FAIL_STOP (clean-drain is evaluated before the timeout compare).

### 4.1 C-04 watchdog clock source + truly-clock-dead backstop (C3C M-04; SCOPE NARROWED C3D M-04)

> **SCOPE NARROWING (C3D M-04):** the C-04 watchdog covers ONLY the **per-domain**
> clock-loss sub-case — a per-domain root (clk_gpgpu / clk_hipi / clk_mem) dies
> while **clk_sys survives**. It does NOT and CANNOT cover the **shared-PLL /
> clk_sys common-mode** loss, because the C-04 counter is itself clocked by clk_sys
> and stops counting the instant clk_sys dies. The prior C3C wording that called
> C-04 "the SOLE closure for the truly-clock-dead sub-case" was an OVERCLAIM and is
> SUPERSEDED: the shared-PLL / clk_sys common-mode loss is now covered by the
> **M02 ref_clk_i-domain common-mode watchdog** (M02 MAS §9 + FSM §7,
> `common_clock_loss_fatal_ref_o`), which lives in the always-on 25 MHz reference
> domain upstream of the PLL and therefore survives a total clk_sys/PLL loss.
> The two watchdogs are complementary and non-overlapping:
> - **M03 C-04 (clk_sys domain)** = per-domain loss (one non-sys root dies, clk_sys alive).
> - **M02 ref-domain watchdog** = shared-PLL / clk_sys common-mode loss (clk_sys itself dies).

**Monitor clock (per-domain-loss scope):** the C-04 watchdog counter
`recovery_drain_count_q` increments on **`clk_i` = clk_sys** (see MAS §1 port
table — M03 is entirely in `clock_domain: clk_sys`). Relative to the per-domain
clocks (clk_gpgpu, clk_hipi, clk_mem) that M02 sequences, `clk_sys` is released
first (fixed release order sys → hipi → mem → gpgpu, M02 FSM §3) and is not gated
by any of those per-domain clocks being dead. Therefore the C-04 watchdog keeps
counting when a **per-domain** clock is dead **provided clk_sys itself is alive**.
It does NOT keep counting if clk_sys (or the shared PLL feeding it) dies — that
common-mode case is the M02 ref-domain watchdog's job.

**Per-domain truly-clock-dead backstop (M02 §5 asymmetry closure):** when a
**per-domain** clock is truly dead (clk_sys alive), M02's local
`alive_unrecoverable_fatal_o[d]` latch CANNOT set (it is clocked by the dead
domain — see M02 FSM §5 honest disclosure). The dead domain instead manifests to
M03 as `m02_alive_i[d]==0` and/or `m02_busy_i[d]` stuck. The C-04 heartbeat/drain
watchdog — running in the (alive) clk_sys monitor domain — times out
(`recovery_drain_count_q >= RecoveryDrainTimeoutCycles` with the stuck domain still
busy) and latches **LOCKED_FAIL_STOP**. This is the closure for the **per-domain**
truly-clock-dead sub-case (NOT the common-mode case, which is M02's ref-domain
watchdog). M02 does not (and must not) claim its local latch covers even the
per-domain case.

**End-to-end bindable assertion (C3C M-04; scope = per-domain loss, C3D):**
- `assert_m03_c04_heartbeat_timeout_to_locked_fail_stop` — a dead **per-domain**
  clock (`m02_alive_i[d]==0` while that domain is expected running, clk_sys alive,
  holding `m02_busy_i[d]==1` through RECOVERY) drives the clk_sys C-04 watchdog
  to `recovery_drain_count_q >= RecoveryDrainTimeoutCycles`, which `|->`
  `next_state==LOCKED_FAIL_STOP && fail_stop_locked_o==1`. The property is proven
  in the clk_sys domain (the monitor clock), so it holds even when the monitored
  per-domain clock never toggles again — PROVIDED clk_sys is alive. The
  shared-PLL / clk_sys common-mode loss (clk_sys dead) is out of scope here and is
  covered by M02 `common_clock_loss_fatal_ref_o` (M02 FSM §7).

## 5. Reset / alive entry
- RESET is the async entry on por_n; all counters cleared except reset_cause and epoch_at_boot.
- sys_boot_done_o is registered and only set on OPERATIONAL entry.
- LOCKED_FAIL_STOP is also a legal async-recovery target if por_n re-asserts during LOCKED_FAIL_STOP (clean re-boot).

## 6. Invariants
- sys_boot_done_o can only be 1 in OPERATIONAL.
- reset_cause is sticky until first OPERATIONAL entry (POR cleared, sw/fault retained).
- Telemetry counters do not clear on RECOVERY→RESET transition (reset_cause retained).
- fail_stop_locked_o is monotonic within a cold-POR epoch: once 1, cannot return to 0 without cold POR.
- RECOVERY is bounded: from any RECOVERY state, within a bounded number of cycles the FSM always exits to RESET/OPERATIONAL (clean-drain success) or LOCKED_FAIL_STOP (fatal watchdog timeout) — no infinite RECOVERY. The `recovery_drain_count_q[8:0]` 9-bit counter (`2^9=512>256`) with `>= 9'd256` compare and saturating no-wrap guarantees the LOCKED_FAIL_STOP escape is REACHABLE (the prior 8-bit `==256` dead-escape, which could hang RECOVERY forever, is closed — G1 Round C3K). This invariant is therefore TRUE, not vacuous.
