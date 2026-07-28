---
title: "M03 local_system_controller — Verification"
module_id: M03
status: complete
revision: "mas-v5-g3-round-c3k-2026-07-13-recovery-drain-9bit-ge-nowrap-g1"
---

# M03 local_system_controller — Verification

## 1. Stable assertion IDs

| ID | Assertion | Maps to REQ |
|---|---|---|
| assert_m03_boot_done_only_in_operational_1 | sys_boot_done_o==1 only when csr_system_activity_state_o==OPERATIONAL | REQ-M03-F01/F02 |
| assert_m03_reset_cause_retained_2 | reset_cause_o retained through RECOVERY→RESET until next OPERATIONAL | REQ-M03-F03 |
| assert_m03_locked_blocks_data_plane_3 | m04_lifecycle_i==LOCKED prevents OPERATIONAL entry | REQ-M03-F01 |
| assert_m03_telemetry_free_run_4 | telemetry_counters_o cycle_cnt increments each clk_sys when not RESET | REQ-M03-F04 |
| assert_m03_recovery_drains_all_domains_5 | RECOVERY requires all m02_busy_i==0 before RESET re-entry | REQ-M03-F03 (SYS-015) |
| assert_m03_locked_fail_stop_only_cold_por_exit_6 | (state==LOCKED_FAIL_STOP && por_n_i) |-> state==LOCKED_FAIL_STOP && fail_stop_locked_o==1; (state==LOCKED_FAIL_STOP && !por_n_i) |-> next_state==RESET. Warm sw_reset_req, fault_reset_req, CSR write all FAIL to exit. | REQ-M03-F05 (SYS-014, C-03) |
| assert_m03_security_violation_to_fail_stop_7 | rising(m06_security_violation_i) from OPERATIONAL/DEGRADED/RECOVERY |-> within 1 cycle state==LOCKED_FAIL_STOP && fail_stop_locked_o==1 | REQ-M03-F05 (C-03) |
| assert_m03_recovery_drain_timeout_to_failstop_8 | (state==RECOVERY && recovery_drain_count_q >= RecoveryDrainTimeoutCycles && (\|m02_busy_i)) |-> next_state==LOCKED_FAIL_STOP | REQ-M03-F05 (C-04) |
| assert_m03_recovery_drain_progress_or_timeout_9 | in RECOVERY, either (\|m02_busy_i)==0 before RecoveryDrainTimeoutCycles (→ RESET) or LOCKED_FAIL_STOP entered — no other exit at watchdog boundary | REQ-M03-F05 (C-04) |
| assert_m03_fail_stop_drops_boot_done_10 | entry to LOCKED_FAIL_STOP |-> sys_boot_done_o==0 within 1 cycle | REQ-M03-F05 (C-03) |
| assert_m03_fail_stop_no_sw_reset_11 | state==LOCKED_FAIL_STOP |-> sw_reset_req_o==4'b0 | REQ-M03-F05 (C-03) |
| assert_m03_c04_heartbeat_timeout_to_locked_fail_stop_12 | (C3C M-04; scope narrowed C3D) a dead **per-domain** clock (`m02_alive_i[d]==0` while expected running, **clk_sys alive**, `m02_busy_i[d]==1` through RECOVERY) drives the clk_sys C-04 watchdog to `recovery_drain_count_q >= RecoveryDrainTimeoutCycles` \|-> `next_state==LOCKED_FAIL_STOP && fail_stop_locked_o==1`. Proven in the clk_sys monitor domain, so it holds even when the monitored PER-DOMAIN clock never toggles again — the per-domain truly-clock-dead backstop for M02 §5 alive_recover. **SCOPE (C3D M-04): this covers per-domain loss ONLY; the shared-PLL / clk_sys common-mode loss (clk_sys itself dead) is OUT OF SCOPE and is covered by M02 `common_clock_loss_fatal_ref_o` (M02 FSM §7 ref-domain watchdog) — C-04's counter stops when clk_sys dies.** | REQ-M03-F05 (C-04) |
| assert_m03_recovery_drain_no_wrap_13 | **G1 Round C3K** — `recovery_drain_count_q[8:0]` never wraps 511→0 while state==RECOVERY: once it reaches RecoveryDrainTimeoutCycles (9'd256) it saturates/holds (never rolls to 0 or continues past 256). Guarantees the timeout compare cannot be skipped by a counter wrap. 9-bit counter: `2^9=512>256`. | REQ-M03-F05 (C-04) |
| assert_m03_recovery_drain_fires_at_256_14 | **G1 Round C3K** — with a domain held busy through RECOVERY, `recovery_drain_count_q` counts 0→256 and the FSM transitions RECOVERY→LOCKED_FAIL_STOP at `>= 9'd256` with `fail_stop_locked_o==1`. Proves the escape is REACHABLE (non-vacuous) — closing the dead-escape class bug where an 8-bit `[7:0]` counter (max 255) can never equal the power-of-two threshold 256. | REQ-M03-F05 (C-04) |
| assert_m03_recovery_clean_drain_wins_15 | **G1 Round C3K** — if `!(\|m02_busy_i)` (drain complete) in the same cycle `recovery_drain_count_q` would reach 9'd256, the clean-drain success exit wins (state→RESET), NOT LOCKED_FAIL_STOP — clean-drain is evaluated before the timeout compare (fixed RECOVERY next-state priority). | REQ-M03-F05 (C-04) |

## 2. Coverage points
- FSM coverage on all 7 states + all transitions (RESET→EARLY_MGMT→INITIALIZING→OPERATIONAL→DEGRADED→RECOVERY→RESET; OPERATIONAL/DEGRADED/RECOVERY→LOCKED_FAIL_STOP; LOCKED_FAIL_STOP→RESET via cold POR only).
- Toggle on sys_boot_done_o + reset_cause_o + telemetry_counters_o + fail_stop_locked_o + recovery_drain_watchdog_o.
- Cross: state==LOCKED_FAIL_STOP × fail_stop_locked_o==1 (must be 100%).
- recovery_drain_count_q boundary: hit RecoveryDrainTimeoutCycles (255, ==256, and held/saturated ≥256) with stuck domain — prove reachability of the fire point AND no-wrap.

## 3. Directed tests
- `m03_normal_boot`: POR → ref_clk → expect full RESET→...→OPERATIONAL within ~32 cycles.
- `m03_locked_lifecycle`: lifecycle==LOCKED → expect EARLY_MGMT hold, no data plane.
- `m03_degraded_on_clock_loss`: m02_alive_i[d]==0 in OPERATIONAL → expect DEGRADED.
- `m03_recovery_drain_timeout_to_failstop` (was: `_escalation`): trigger RECOVERY with stuck domain → expect recovery_drain_count_q to count 0→256 and fire at `>= 9'd256`, then state→LOCKED_FAIL_STOP, fail_stop_locked_o=1, first-fault=RECOVERY_DRAIN_TIMEOUT with epoch tag. **(G1 Round C3K)** Confirm the FSM fires (NOT that it silently never fires — regression guard on the closed 8-bit `==256` dead-escape). Then hold the stuck domain well past 256 → confirm `recovery_drain_count_q[8:0]` saturates/holds at 256 and does not wrap (assert_m03_recovery_drain_no_wrap_13 / assert_m03_recovery_drain_fires_at_256_14).
- `m03_recovery_clean_drain_wins` **(G1 Round C3K)**: arrange `!(|m02_busy_i)` (drain completes) on the exact cycle recovery_drain_count_q would reach 256 → expect state→RESET (clean-drain success), NOT LOCKED_FAIL_STOP (assert_m03_recovery_clean_drain_wins_15).
- `m03_security_violation_from_operational`: pulse m06_security_violation_i in OPERATIONAL → expect LOCKED_FAIL_STOP within 1 cycle; sys_boot_done_o=0; warm sw_reset_req pulse ignored; only cold POR exits.
- `m03_security_violation_from_recovery`: pulse during RECOVERY → LOCKED_FAIL_STOP preempts drain.
- `m03_locked_fail_stop_warm_reset_ignored`: in LOCKED_FAIL_STOP, drive sw_reset_req_i, fault_reset_req_i, CSR lifecycle write → all stay locked; assert state unchanged.
- `m03_locked_fail_stop_cold_por_exits`: in LOCKED_FAIL_STOP, pulse por_n_i low → state→RESET, fail_stop_locked_o=0, reset_cause=POR.

## 4. Formal targets
- Prove sys_boot_done_o cannot assert outside OPERATIONAL (inductive).
- Prove reset_cause_o monotonicity through RESET cycle.
- Prove `assert_m03_locked_fail_stop_only_cold_por_exit_6` by induction (no sequence of non-POR inputs escapes LOCKED_FAIL_STOP).
- Prove RECOVERY is bounded (G1 Round C3K): from any RECOVERY state, within RecoveryDrainTimeoutCycles+1 the FSM is in {RESET, OPERATIONAL, LOCKED_FAIL_STOP} — always exits to success (RESET/OPERATIONAL via clean-drain) or fatal (LOCKED_FAIL_STOP via watchdog); no infinite RECOVERY. This is non-vacuous because the `recovery_drain_count_q[8:0]` 9-bit `>= 9'd256` escape is REACHABLE (assert_m03_recovery_drain_fires_at_256_14) and saturating (assert_m03_recovery_drain_no_wrap_13).
- Prove LOCKED_FAIL_STOP is reachable from RECOVERY via the drain watchdog (non-vacuous antecedent): there exists a run where `state==RECOVERY && |m02_busy_i` held long enough that `recovery_drain_count_q >= 9'd256` and the FSM enters LOCKED_FAIL_STOP.
