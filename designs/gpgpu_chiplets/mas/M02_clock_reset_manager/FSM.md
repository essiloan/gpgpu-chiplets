---
title: "M02 clock_reset_manager — FSM (release sequencer)"
module_id: M02
status: complete
revision: "mas-v10-g3-fix-round-c3h-2026-07-13-seq-counter-ge-nowrap-f12-plus-pll-prose-parity-c3i-f12-recover-retry-3bit"
parent_authority: "cbb_reset_domain_controller @ cbb/rtl/clock_reset/cbb_reset_domain_controller.sv"
---

# M02 clock_reset_manager — FSM

Per-domain release sequencer FSM (4 instances, one per clock domain). State machine is the cbb_reset_domain_controller FSM (reused CBB); M02 wires it.

## 1. State encoding (per-domain; reused from cbb_reset_domain_controller)

| State | Encoding | Meaning |
|---|---|---|
| StateRun | 2'b00 | domain running normally; reset deasserted |
| StateDrain | 2'b01 | drain in progress (waiting for domain_idle_i or DrainTimeoutCycles) |
| StateAsserted | 2'b10 | reset asserted (MinAssertCycles hold) |

## 2. Transition table (per-domain d; event → next state / action)

| Current | Event | Next | Action |
|---|---|---|---|
| StateRun | por_n_i==0 | StateAsserted | assert rst_d_n_o; reset_status_o[d]=1 |
| StateRun | sw_reset_req_i[d] && domain_idle_i[d] | StateDrain | start drain_count_q |
| StateRun | fault_reset_req_i[d] | StateDrain | start drain_count_q |
| StateRun | !alive_o[d] (clock not toggling) | StateAsserted | raise fault to M05 |
| StateDrain | domain_idle_i[d] | StateAsserted | assert rst_d_n_o |
| StateDrain | drain_count_q==DrainTimeoutCycles | StateAsserted | raise drain-timeout fault to M05; force reset |
| StateAsserted | hold_count_q==MinAssertCycles && release-order[d] satisfied | StateRun | deassert rst_d_n_o; reset_status_o[d]=0 |
| StateAsserted | hold_count_q<MinAssertCycles | StateAsserted | hold_count_q++ |

## 3. Reset / alive entry

- Entry to StateAsserted is async (por_n_i==0 or fault); the 4 domains enter together.
- Exit to StateRun is per-domain synchronized (cbb_reset_sync ≥2 stages) AND gated by the fixed release order (sys → hipi → mem → gpgpu).

## 4. Invariants

- rst_d_n_o is async-assert / per-domain sync-release (SYS-073).
- Reset epoch monotonic per domain.
- Drain-before-assert: domain_idle_i must be sampled before voluntary reset (or DrainTimeoutCycles elapses).
- busy_o[d] = (state_q[d] != StateRun); raised to M03 telemetry during drain/assert.
- `current_epoch_q` increments exactly once per cold-POR boot (see §6); never increments on warm/fault per-domain reset.
- The three release-sequencer fault arcs in §5 are all bounded (no infinite wait/retry); each raises fault_cause_o + first-fault to M05 + epoch tag, and M03's C-04 watchdog escalates stuck states to LOCKED_FAIL_STOP. **Round C2 (RVC-07): the `order_blocked` arc ALSO asserts a LOCAL latched `order_blocked_fatal_o[d]` output at timeout — observable directly at M02, independent of M03/M05 — closing the silent-POR-hang failure mode in which the C-04 watchdog itself was jammed.** **Round C3B (RC-09): the local-terminal treatment is EXTENDED to the other two release-sequencer arcs — `fault_during_drain_fatal_o[d]` and `alive_unrecoverable_fatal_o[d]`. All three local latches (`order_blocked_fatal_o`, `fault_during_drain_fatal_o`, `alive_unrecoverable_fatal_o`) clear on COLD-POR ONLY (not warm reset, not fault reset, not sw reset). This closes the silent-POR-hang failure mode for ALL three sequencer arcs, not just `order_blocked`.**
- **Counter-guard convention (F-12 Round C3H; C3I F-12 widen):** the two M02-owned sequencer-extension counters have EXPLICIT width and a `>=` (not `==`) threshold compare with a saturating/no-wrap guarantee: `order_wait_count_q[d][6:0]` (7-bit) fires on `>= ReleaseOrderTimeoutCycles (7'd64)`, and `recover_retry_count_q[d][2:0]` (3-bit) fires on `>= AliveRecoverMaxRetries (3'd3)`. **C3I F-12: `recover_retry_count_q` widened [1:0]→[2:0] / 2'd3→3'd3 so the threshold is strictly below the counter max (`2^3=8>3`, i.e. real headroom above the fire point) — the prior 2-bit form had `2^2=4>3` but only one code of headroom; the 3-bit form matches the hardened-counter headroom convention.** Both are monotonic +1 up-counters that reach the threshold exactly, so a `==` is never wrap-skipped in practice; the `>=`/no-wrap form is adopted for parity with the design's hardened counters (M07 watchdog `[8:0] >= 9'd256`, M10 `>=1024`, M13/M16 `[5:0] >= 6'd32`). Bindable no-wrap asserts: `assert_m02_order_wait_count_no_wrap`, `assert_m02_recover_retry_count_no_wrap` (verification.md §1). NOTE: `drain_count_q`/`hold_count_q` (the `==DrainTimeoutCycles`/`==MinAssertCycles` compares in §2) live INSIDE the frozen reused `cbb_reset_domain_controller` and are out of M02's edit scope — they are not M02-owned registers and are not changed by this round.

## 5. Release-sequencer fault / reset arcs (partial H-04; G3 Round A 2026-07-12)

Per-domain sequencer extensions on top of §2. Each arc has an explicit encoding (the existing 2-bit per-domain state machine + the new `fault_cause_o[2:0]` and `recover_retry_count_q[d][2:0]` registers) and a defined exit. No "TBD" state.

| Arc | Trigger | Pre-state → Post-state | Entry action | Timeout / bound | Exit / rollback | Bindable assertion ID |
|---|---|---|---|---|---|---|
| fault_during_drain | sequencer internal fault while waiting for `domain_idle_i[d]` | `StateDrain → StateAsserted` | `fault_cause_o[0]=1`; first-fault to M05 tagged with `current_epoch_o`; reset `drain_count_q`; **Round C3B (RC-09): ALSO latch `fault_during_drain_fatal_o[d] <= 1` (local bounded terminal, observable INDEPENDENT of M03/M05)** | none (immediate) | proceeds through `StateAsserted → StateRun` only if alive recovers; else stuck→M03 C-04 escalates; **the local `fault_during_drain_fatal_o[d]` latch clears ONLY on cold-POR (`por_n_i==0`), NOT on warm/sw/fault reset** | `assert_m02_fault_during_drain_bounded_8`; **`assert_m02_fault_during_drain_local_terminal_observable_15`** (Round C3B — RC-09) |
| alive_recover | `StateAsserted` waiting for `alive_o[d]==1` for `MinAssertCycles` consecutively | `StateAsserted → StateRun` (success) OR `StateAsserted → StateAsserted` with `recover_retry_count_q[d]++` (retry) | reset hold_count_q if `alive_o[d]` glitches; on `recover_retry_count_q[d] >= AliveRecoverMaxRetries (3'd3)` → `fault_cause_o[1]=1` first-fault; **Round C3B (RC-09): ALSO latch `alive_unrecoverable_fatal_o[d] <= 1` (local bounded terminal, observable INDEPENDENT of M03/M05)** | `AliveRecoverMaxRetries=3` retries (counter `recover_retry_count_q[d][2:0]` 3-bit, compare `>=`, saturating no-wrap — F-12 Round C3H; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3) | after 3 failed retries → `fault_cause_o[1]=1`; M05 first-fault; M03 C-04 escalates to LOCKED_FAIL_STOP; **the local `alive_unrecoverable_fatal_o[d]` latch clears ONLY on cold-POR (`por_n_i==0`), NOT on warm/sw/fault reset.** | `assert_m02_alive_recover_bounded_9`; **`assert_m02_alive_recover_local_terminal_observable_16`** (Round C3B — RC-09) |

> **Round C3B (RC-09) + Round C3C (M-04) — clock-dead asymmetry note for `alive_recover` local terminal (honest disclosure):**
> > **M02 MUST NOT claim that a truly-dead clock domain can self-latch its own local terminal.** A clocked local latch (`alive_unrecoverable_fatal_o[d]`) can ONLY set when its clocking domain is toggling. The three arcs split by whether the clocking domain is alive by construction:
> > - `order_blocked_fatal_o[d]` and `fault_during_drain_fatal_o[d]` are clocked by the domain clock which is **alive by construction** in those arcs (order_blocked is in StateAsserted with the domain clock running; fault_during_drain is in StateDrain with the domain clock running) — the local latch is RELIABLE and these two arcs are **fully closed at M02**.
> > - `alive_recover` fires precisely when the domain clock **may be dead** (that IS the trigger — `alive_o[d]==0`). If the domain clock recovers for at least the latch-set cycle, the local `alive_unrecoverable_fatal_o[d]` latch sets and the arc is closed at M02. **If the domain clock is TRULY dead (never toggles again), the local latch CANNOT set — M02 does NOT and MUST NOT claim otherwise.**
> >
> > **Authoritative closure of the truly-clock-dead sub-case:** it is caught by the **M03 C-04 heartbeat watchdog running in an ALWAYS-ON monitor domain (clk_sys)** — NOT the local M02 latch. The M03 C-04 watchdog counter increments on clk_sys (always-on by construction relative to the per-domain clocks it monitors); a dead domain shows `m02_alive_i[d]==0` / `m02_busy_i[d]` stuck, the C-04 heartbeat/drain timeout expires in clk_sys, and M03 latches **LOCKED_FAIL_STOP** (see M03 FSM §4 + `assert_m03_c04_heartbeat_timeout_to_locked_fail_stop`). This asymmetry is inherent to the trigger (alive_recover IS the "clock may be dead" arc) and cannot be closed at M02 alone; the M03 C-04 always-on backstop is the sole closure for the truly-clock-dead sub-case. The `fault_cause_o` + M05 first-fault + M03 C-04 escalation paths REMAIN belt-and-suspenders on all three arcs.
| order_blocked | `StateAsserted` ready to release but `ready_to_release[d]==0` (prior domain in fixed order not yet `StateRun`) | `StateAsserted → StateAsserted (hold)` with `order_wait_count_q[d]++` UNTIL `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles (7'd64)` AT WHICH POINT post-state = `StateAsserted (hold)` with **`order_blocked_fatal_o[d]` latched=1** (Round C2 — RVC-07, LOCAL bounded terminal; see note below) | none until timeout; at timeout assert local latched fault observable directly at M02 output | `ReleaseOrderTimeoutCycles=64` (counter `order_wait_count_q[d][6:0]` 7-bit, compare `>=`, saturating no-wrap — F-12 Round C3H) | on `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles` → (a) `fault_cause_o[2]=1`; (b) M05 first-fault (belt-and-suspenders); (c) M03 C-04 escalates (belt-and-suspenders); AND (d) **`order_blocked_fatal_o[d] <= 1` LATCHED — independent of whether M03/M05 actually observes/acts on (b)/(c)**. Exit = cold-POR only (latched, `por_n_i==0` clears `order_blocked_fatal_o[d]`), OR the prior domain reaching `StateRun` (which releases `ready_to_release[d]`, drops the per-domain block, and clears the latch since the sequencer proceeds to `StateRun`). The latch NEVER self-clears on a stuck-prior-domain condition — it requires either cold-POR or genuine upstream release. | `assert_m02_order_blocked_bounded_10`; **`assert_m02_order_blocked_local_terminal_observable_14`** (Round C2 — RVC-07) |

> **Superseded wording (RVC-07, withdrawn, kept as a `>`-quoted record per contract):**
> > `| order_blocked | ... | on order_wait_count_q[d]==ReleaseOrderTimeoutCycles → fault_cause_o[2]=1; M05 first-fault; M03 C-04 escalates | assert_m02_order_blocked_bounded_10 |`
> This row relied SOLELY on the M03 C-04 escalation path to make `order_blocked` observable. If M03/M05 was jammed (C-04 watchdog itself stuck, or M05 first-fault channel backpressured), M02 had no LOCAL terminal — silent POR hang. The Round C2 fix ADDS (does not replace) a local latched `order_blocked_fatal_o[d]` output that asserts at timeout independent of M03/M05. The existing `fault_cause_o[2]=1` + M05 first-fault + M03 C-04 escalation paths REMAIN as belt-and-suspenders; only the silent-unobservable failure mode is closed.

**Port addition (mirror to M02 MAS.md, main-agent-owned integration — RVC-07 + RC-09):**
- `order_blocked_fatal_o[(NumDomains-1):0]` — one bit per clock domain (4 bits for NumDomains=4). Latched high when `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles (7'd64)` while in `order_blocked` (counter `[6:0]` 7-bit, `>=` compare, saturating no-wrap — F-12 Round C3H). Stays high until cold-POR (`por_n_i==0`) or the prior domain reaching `StateRun` releases the block. Independent of M03/M05 observability — guarantees a LOCAL bounded terminal at M02 itself. Width parameterized by `NumDomains`. (Round C2 — RVC-07.)
- `fault_during_drain_fatal_o[(NumDomains-1):0]` — one bit per clock domain (4 bits for NumDomains=4). Latched high on the `fault_during_drain` trigger (sequencer internal fault while waiting for `domain_idle_i[d]`). Stays high until cold-POR (`por_n_i==0`) ONLY — NOT cleared by warm/sw/fault reset. Independent of M03/M05 observability. (Round C3B — RC-09.)
- `alive_unrecoverable_fatal_o[(NumDomains-1):0]` — one bit per clock domain (4 bits for NumDomains=4). Latched high on `recover_retry_count_q[d] >= AliveRecoverMaxRetries (3'd3)` exhaustion in the `alive_recover` arc (counter `[2:0]` 3-bit, `>=` compare, saturating no-wrap — F-12 Round C3H; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3). Stays high until cold-POR (`por_n_i==0`) ONLY. Independent of M03/M05 observability — BUT subject to the clock-dead asymmetry noted in §5 (if the domain clock is truly dead, this latch cannot set in that domain and the M03 C-04 watchdog is the backstop). (Round C3B — RC-09.)
- All three latches clear on COLD-POR ONLY (`por_n_i==0`). None of them clear on warm reset, sw reset, or fault reset. This is the unifying RC-09 contract.
- These port notes live in FSM.md §5; the main agent will mirror them into M02/MAS.md during integration (this Domain C scope does NOT own MAS.md).

All three arcs tag the M05 first-fault record with `current_epoch_o` so a post-mortem identifies the epoch at fault onset. None leaves the FSM in an undefined state. **Round C2 (RVC-07): `order_blocked` additionally latches `order_blocked_fatal_o[d]` at M02 itself (local bounded terminal); the latch is cleared only by cold-POR or genuine upstream release.** **Round C3B (RC-09): the local-terminal treatment is EXTENDED to `fault_during_drain` (latches `fault_during_drain_fatal_o[d]`) and `alive_recover` (latches `alive_unrecoverable_fatal_o[d]`, subject to the clock-dead asymmetry noted above). All three latches clear on cold-POR ONLY. The existing `fault_cause_o` + M05 first-fault + M03 C-04 escalation paths REMAIN as belt-and-suspenders on all three arcs; only the silent-unobservable failure mode is closed (for `alive_recover`, only the clock-alive sub-case is fully closed — the truly-clock-dead sub-case still relies on M03 C-04).**

## 6. Epoch increment FSM (C-08/C-09 source side; G3 Round A 2026-07-12)

A 1-bit epoch-increment FSM lives in the clk_sys domain alongside the per-domain release sequencer.

| State | Encoding | Meaning |
|---|---|---|
| EPOCH_POR | 1'b0 | post cold-POR, before clk_sys first reaches StateRun |
| EPOCH_LATCHED | 1'b1 | clk_sys has first reached StateRun; current_epoch_q has been incremented and is now stable until next cold POR |

| Current | Event | Next | Action |
|---|---|---|---|
| EPOCH_POR | clk_sys sequencer reaches StateRun post-POR (cold POR deassert + alive[0] + MinAssertCycles satisfied) | EPOCH_LATCHED | `current_epoch_q <= current_epoch_q + 1` (one-shot; reset value 16'h0001 on cold POR, so first boot sees 0x0002 — epoch 0 reserved "uninitialized") |
| EPOCH_LATCHED | any non-POR event (warm sw_reset, fault_reset, M03 LOCKED_FAIL_STOP) | EPOCH_LATCHED (hold) | current_epoch_q unchanged |
| EPOCH_LATCHED | por_n_i==0 (cold POR) | EPOCH_POR | current_epoch_q <= 16'h0001 (will be re-incremented to 0x0002 on next boot) |

**Invariants**:
- Exactly one increment per cold-POR boot.
- No warm/fault path increments current_epoch_q.
- Bindable: `assert_m02_epoch_increment_only_on_cold_por_boot_11` — rising-edge of `current_epoch_q` change implies `por_n_i` was low in the prior `<= 64` cycles (i.e. only cold-POR-aligned).

## 7. Ref-domain common-mode clock-loss watchdog FSM (M-04 Round C3D 2026-07-12)

A small FSM in the **`ref_clk_i` domain** (25 MHz, always-on, upstream of the PLL). It is deliberately NOT in clk_sys so it survives a total shared-PLL / clk_sys loss (the blind spot that the M03 C-04 clk_sys-domain watchdog cannot cover — see M03 FSM §4.1).

| State | Encoding | Meaning |
|---|---|---|
| WD_DISARMED | 2'b00 | post cold-POR; not yet armed (PLL not locked and/or no heartbeat toggle seen yet) — cannot fire |
| WD_ARMED | 2'b01 | locked observed AND ≥1 heartbeat toggle seen; watchdog live, counting |
| WD_FATAL | 2'b10 | common-mode clock loss latched; sticky terminal; cold-POR-clear only |

| Current | Event | Next | Action |
|---|---|---|---|
| WD_DISARMED | `locked_ref_sync==1` AND first `heartbeat_toggle_seen_ref` | WD_ARMED | load `hb_watchdog_count_q <= 16`; `armed_q<=1` |
| WD_DISARMED | por_n_i==0 | WD_DISARMED | hold disarmed (boot) |
| WD_ARMED | `heartbeat_toggle_seen_ref` | WD_ARMED | reload `hb_watchdog_count_q <= 16` |
| WD_ARMED | no toggle this ref cycle && `hb_watchdog_count_q>0` | WD_ARMED | `hb_watchdog_count_q--` |
| WD_ARMED | `hb_watchdog_count_q==0` (16 ref cycles no toggle) | WD_FATAL | latch `common_clock_loss_fatal_ref_q<=1` |
| WD_ARMED | `locked_ref_sync==0` (PLL lock dropped while armed) | WD_FATAL | latch `common_clock_loss_fatal_ref_q<=1` |
| WD_FATAL | any event except cold-POR | WD_FATAL | hold sticky; drive `common_clock_loss_fatal_ref_o=1` |
| WD_FATAL | por_n_i==0 (cold POR) | WD_DISARMED | clear latch |

**Invariants**:
- Pre-arm the watchdog CANNOT fire (no boot / pre-lock false-fire). Bindable: `assert_m02_common_loss_no_false_fire_pre_arm_17`.
- Once armed, 16 consecutive ref_clk_i cycles with no heartbeat toggle OR a `locked` drop → WD_FATAL. Bindable: `assert_m02_common_loss_fires_on_heartbeat_stall_18`, `assert_m02_common_loss_fires_on_locked_drop_19`.
- WD_FATAL is sticky and cold-POR-clear ONLY (no warm/sw/fault reset clears it). Bindable: `assert_m02_common_loss_sticky_cold_por_only_20`.
- The watchdog is clocked by `ref_clk_i` only; it does NOT depend on clk_sys/PLL being alive to reach or hold WD_FATAL. This is precisely why it covers the common-mode blind spot. Bindable: `assert_m02_common_loss_ref_domain_only_21`.
- `common_clock_loss_fatal_ref_o` ORs clocklessly into the top irq at M01 (bypassing IRQ_MASK) and is 2ff-synced back into clk_sys as `common_clock_loss_fatal_sys` for M05 telemetry on recovery (pad assertion does not depend on the clk_sys sync).

## 8. Ref-domain PLL lock-by-deadline FSM (M-03 Round C3F 2026-07-13)

A small FSM in the **`ref_clk_i` domain** (25 MHz, always-on, upstream of the PLL) that catches **cold-boot never-lock**. It is deliberately distinct from the §7 common-mode watchdog because §7 **arms only AFTER** `locked` is first observed (FSM.md:110) — so §7 structurally CANNOT fire if the shared PLL is DEAD from cold boot and `locked` never asserts. This FSM instead **arms at POR, independent of `locked`**, and enforces a finite lock deadline. Runtime lock-drop AFTER a good lock is NOT handled here — it is already covered by the §7 common-mode watchdog (`locked_ref_sync==0` while WD_ARMED → WD_FATAL); this FSM only covers the pre-first-lock cold-boot window and hands off to §7 once lock is seen.

| State | Encoding | Meaning |
|---|---|---|
| PLL_LOCK_WAIT | 2'b00 | armed at POR (independent of `locked`); counting ref_clk_i cycles toward the deadline; `locked_ref_sync` not yet observed |
| PLL_LOCK_OK | 2'b01 | `locked_ref_sync==1` observed at or before the deadline; deadline timer disarmed; steady (runtime lock-drop handed to §7 common-mode watchdog) |
| PLL_LOCK_TIMEOUT_FATAL | 2'b10 | deadline expired with `locked_ref_sync` still 0; sticky terminal; cold-POR-clear only |

The PLL_LOCK_WAIT out-transitions are a **mutually-exclusive, COMPLETE priority ladder** (Round C3G — M-03). `locked_ref_sync` is tested **BEFORE** the deadline compare, so a lock asserting on the exact boundary cycle (`count == PLL_LOCK_MAX_REF_CYCLES == 130`) resolves to PLL_LOCK_OK, not FATAL — **lock-wins-at-exact-deadline**. There is no undefined `(locked==1 ∧ count>=130)` hole (the pre-C3G table left it uncovered — see §8.1a).

| Current | Event | Next | Action |
|---|---|---|---|
| PLL_LOCK_WAIT | **PRIORITY 0 (async cold POR — dominates all):** `por_n_i==0` | PLL_LOCK_WAIT | re-arm: `pll_lock_deadline_count_q <= 0` (arm is unconditional at POR, does NOT wait for `locked`) |
| PLL_LOCK_WAIT | **PRIORITY 1:** `locked_ref_sync==1` (**ANY** `pll_lock_deadline_count_q`, INCLUDING `== 130` and beyond) | PLL_LOCK_OK | disarm deadline timer; **NO fatal**. Covers normal startup, late-lock, AND lock-at-exact-deadline. **locked is tested before the deadline compare (lock-wins-at-exact-deadline).** |
| PLL_LOCK_WAIT | **PRIORITY 2:** else (`locked_ref_sync==0`) AND `pll_lock_deadline_count_q >= PLL_LOCK_MAX_REF_CYCLES (130)` | PLL_LOCK_TIMEOUT_FATAL | latch `pll_lock_timeout_fatal_ref_q <= 1` (never-lock: deadline reached with lock still absent) |
| PLL_LOCK_WAIT | **PRIORITY 3:** else (`locked_ref_sync==0` AND `pll_lock_deadline_count_q < 130`) | PLL_LOCK_WAIT | `pll_lock_deadline_count_q++` (stay, keep counting) |
| PLL_LOCK_OK | por_n_i==0 (cold POR) | PLL_LOCK_WAIT | re-arm (clear count) |
| PLL_LOCK_OK | any non-POR event | PLL_LOCK_OK | hold (runtime lock-drop is §7's job, not re-armed here) |
| PLL_LOCK_TIMEOUT_FATAL | any event except cold-POR | PLL_LOCK_TIMEOUT_FATAL | hold sticky; drive `pll_lock_timeout_fatal_ref_o=1` |
| PLL_LOCK_TIMEOUT_FATAL | por_n_i==0 (cold POR) | PLL_LOCK_WAIT | clear latch |

### 8.1a PLL_LOCK_WAIT completeness enumeration (Round C3G — M-03; no undefined case, no inferred latch)

The priority ladder above covers EVERY `(locked_ref_sync, pll_lock_deadline_count_q)` combination exactly once (POR is the async dominant that pre-empts all sync events):

| `locked_ref_sync` | `pll_lock_deadline_count_q` | Matched priority | Next state | Note |
|---|---|---|---|---|
| 1 | `< 130` | PRIORITY 1 | PLL_LOCK_OK | normal / late-lock |
| 1 | `== 130` | PRIORITY 1 | PLL_LOCK_OK | **lock-wins-at-exact-deadline (was UNDEFINED pre-C3G)** |
| 1 | `> 130` | PRIORITY 1 | PLL_LOCK_OK | lock still wins (was UNDEFINED pre-C3G; unreachable in practice but now defined) |
| 0 | `< 130` | PRIORITY 3 | PLL_LOCK_WAIT | keep counting |
| 0 | `== 130` | PRIORITY 2 | PLL_LOCK_TIMEOUT_FATAL | never-lock deadline hit |
| 0 | `> 130` | PRIORITY 2 | PLL_LOCK_TIMEOUT_FATAL | never-lock (defensive; `>=` cannot skip past) |

**Pre-C3G defect (recorded, superseded):** the prior table gated PRIORITY 1 with `count < 130` and PRIORITY 2 with `locked==0 AND count>=130`, so `(locked==1 ∧ count>=130)` matched NO row → an undefined next-state (synthesis could infer an unintended latch / hold). The C3G ladder makes PRIORITY 1 lock-only (ANY count) and PRIORITY 2 an `else` on `locked==0`, closing the hole and guaranteeing lock at the exact deadline wins. Bindable: `assert_m02_pll_lock_at_exact_deadline_wins` (boundary) + `assert_m02_pll_lock_wait_full_case_complete` (full-case/one-hot completeness — exactly one next-state for every input combination, no inferred latch).

### 8.1 Deadline constant derivation (DERIVED, not invented)

There is no pre-existing `PLL_LOCK_MAX_REF_CYCLES` in the M02 MAS or the arch_spec; only a behavioral **settle** number exists. It is derived here from that settle contract:

- **Nominal settle** = **32 `ref_clk_i` edges** — the fixed `locked_o` settle delay of the Phase-A behavioral `gpgpu_pll_wrapper` model. Source: `arch_spec/SYS/clock_generation_and_test_clock_contract.md` §2a.4 ("locked_o settle delay (e.g. 32 ref_clk_i edges)") + M02 MAS.md §2 (same "32 ref_clk_i edges"). Because the settle is already expressed in `ref_clk_i` edges, `ceil(settle_time × ref_clk_freq) = 32` ref cycles directly (no unit conversion needed).
- **Guard factor ×4** = engineering guard so a *healthy-but-slow* lock (and the eventual real PLL IP under OI-CLK-002, whose lock time will exceed the 32-edge Phase-A placeholder) does NOT false-fire a never-lock fatal. `32 × 4 = 128`.
- **2FF sync/observation margin +2** = `locked_o` is 2FF-synced into the ref domain as `locked_ref_sync` (§9 / datapath), adding 2 ref cycles of observation latency before this FSM can see a real lock. `128 + 2 = 130`.
- **`PLL_LOCK_MAX_REF_CYCLES = 130` ref_clk_i cycles** (= 130 × 40 ns = **5.2 µs** @ 25 MHz).
- Counter `pll_lock_deadline_count_q[7:0]` (8-bit): `2^8 = 256 > 130`, and the compare is `>=` (NOT `==`) — this satisfies the design's count-guard rule (a `count==THRESHOLD` guard is a bug unless `2^(N+1) > THRESHOLD`; here `>=` on an 8-bit counter is safe and cannot skip past the deadline).
- **Phase-A caveat**: `32` is a Phase-A behavioral placeholder, NOT a real PLL electrical spec. When the real PLL IP lock time lands under **OI-CLK-002**, `PLL_LOCK_MAX_REF_CYCLES` MUST be re-derived from the IP's worst-case lock time (`ceil(t_lock_max × 25 MHz) + 2FF margin`), and the counter width re-checked. This is a downstream re-derivation dependency on OI-CLK-002 (does NOT re-open the frozen `gpgpu_pll_wrapper` port interface — see §8.3).

### 8.2 Terminal cases (each with an assertion)

| Case | Behavior | Terminal state | Assertion |
|---|---|---|---|
| **never-lock** (PLL dead from cold boot, `locked` never asserts) | deadline expires with `locked_ref_sync==0` → sticky fatal, in-chip fail-stop via irq | PLL_LOCK_TIMEOUT_FATAL | `assert_m02_pll_never_lock_fatal_by_deadline` |
| **late-lock** (locks just before/at deadline) | `locked_ref_sync==1` seen at `count <= 130` → PLL_LOCK_OK (PRIORITY 1, ANY count), NO false fatal; §7 watchdog then arms normally. Lock at the EXACT deadline `count==130` still wins (lock tested before deadline). | PLL_LOCK_OK | `assert_m02_pll_late_lock_no_false_fatal`, `assert_m02_pll_lock_at_exact_deadline_wins` |
| **normal startup** (locks well within deadline, ~32 edges) | `locked_ref_sync==1` early → PLL_LOCK_OK | PLL_LOCK_OK | `assert_m02_pll_late_lock_no_false_fatal` (same invariant: any lock at `count<=130` ⇒ no fatal, lock tested before deadline) |
| **runtime lock-drop** (locks fine, drops later) | NOT handled here — cross-reference §7 common-mode watchdog (`locked_ref_sync==0` while WD_ARMED → `common_clock_loss_fatal_ref_o`). This FSM stays in PLL_LOCK_OK; no duplication. | PLL_LOCK_OK (this FSM) | (§7 `assert_m02_common_loss_fires_on_locked_drop_19`) |

Sticky/clear invariant: `pll_lock_timeout_fatal_ref_o` clears ONLY on cold-POR (`por_n_i==0`); no warm/sw/fault reset clears it. Bindable: `assert_m02_pll_lock_timeout_sticky_por_clear_only`.

### 8.3 Observability, boundary, and OI references

- **Clockless irq (NO new pad)**: `pll_lock_timeout_fatal_ref_o` ORs into the **existing** clockless/unmaskable top-level `irq` OR term at M01 — the SAME path as `common_clock_loss_fatal_ref_o` (M01 MAS.md:31,39: `irq = irq_masked_clk_sys | common_clock_loss_fatal_ref | pll_lock_timeout_fatal_ref`, all ref-domain terms combinationally ORed at the pad, bypassing IRQ_MASK). This adds **NO new top-level pad** (`aggregate_top_level_pin_count` stays 2645). The M01-side OR-term addition is main-agent-owned integration (M01 is out of this Domain's edit scope); this FSM only drives the M02 output.
- **ref_clk_i-itself-dying boundary (explicit)**: this FSM is clocked by `ref_clk_i`. If the external 25 MHz `ref_clk_i` reference ITSELF dies, this FSM (and every on-chip synchronous element) stops — nothing clocks, so on-chip synchronous logic CANNOT detect or fail-stop a dead reference input. Detecting a dead `ref_clk_i` is the responsibility of **external board/host monitoring** (e.g. a board-level clock-fail detector or host heartbeat timeout). This boundary is registered here as the acknowledged limit of on-chip coverage; it is NOT a defect and is NOT closable by M02 logic.
- **OI-M02-BOOTSTRAP**: the Round-B closure of this OI documented the bootstrap *escape* (PLL runs pre-lock, `por_n` is the sole async POR, the sequencer samples `clk_sys`) and the three sequencer fault arcs, but it ASSUMED `locked_o` eventually asserts — it did NOT address the PLL-never-locks cold-boot fail-stop. This FSM closes that residual. See the report to the main agent (ledger owner) on the OI status.
- **OI-CLK-002**: unaffected by this FSM — no new `gpgpu_pll_wrapper` port is added (this FSM consumes the EXISTING `locked_o` output via the already-defined `locked_ref_sync` 2FF). OI-CLK-002 carries the downstream re-derivation of `PLL_LOCK_MAX_REF_CYCLES` from the real IP lock spec (§8.1 Phase-A caveat).
