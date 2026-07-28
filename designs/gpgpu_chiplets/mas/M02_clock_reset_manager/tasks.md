---
title: "M02 clock_reset_manager — tasks.md"
module_id: M02
status: complete
revision: "mas-v9-g3-fix-round-c3h-2026-07-13-seq-counter-ge-nowrap-f12-plus-pll-prose-parity-c3i-f12-recover-retry-3bit"
---

# M02 clock_reset_manager — tasks.md

## 1. Port lists

See MAS.md §1. **New output (G3 Round A 2026-07-12)**: `current_epoch_o[15:0]` — driven from current_epoch_q, distributed per MAS.md §7 table to M03/M08/M09/M10/M11/M12/M13/M16.

**New output (G3 Round C2 2026-07-12 — RVC-07; port-addition note also in FSM.md §5)**: `order_blocked_fatal_o[(NumDomains-1):0]` — 4 bits for NumDomains=4. Per-domain latched fault observable directly at M02; latches high on `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles (7'd64)` (counter `[6:0]` 7-bit, `>=` compare, saturating no-wrap — F-12 Round C3H) while in `order_blocked`, INDEPENDENT of M03/M05 observability. Cleared by cold-POR or upstream-domain release. Closes the silent-POR-hang failure mode when M03 C-04 / M05 first-fault path is jammed. **Main-agent integration will mirror this port note into M02/MAS.md (this Domain C scope does NOT own MAS.md).**

**New outputs (G3 Round C3B 2026-07-12 — RC-09; port-addition note also in FSM.md §5)**:
- `fault_during_drain_fatal_o[(NumDomains-1):0]` — 4 bits. Per-domain latched fault observable directly at M02; latches high on the `fault_during_drain` trigger (sequencer internal fault while waiting for `domain_idle_i[d]`), INDEPENDENT of M03/M05 observability. Cleared by cold-POR ONLY (NOT warm/sw/fault reset).
- `alive_unrecoverable_fatal_o[(NumDomains-1):0]` — 4 bits. Per-domain latched fault observable directly at M02; latches high on `recover_retry_count_q[d] >= AliveRecoverMaxRetries (3'd3)` exhaustion (counter `[2:0]` 3-bit, `>=` compare, saturating no-wrap — F-12 Round C3H; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3) in the `alive_recover` arc, INDEPENDENT of M03/M05 observability. Cleared by cold-POR ONLY. **CLOCK-DEAD ASYMMETRY**: the latch is clocked by the domain whose clock is alive; if the domain clock is truly dead, the latch cannot set and M03 C-04 is the backstop (see FSM.md §5 honest-disclosure block).
- All three local-terminal outputs (`order_blocked_fatal_o`, `fault_during_drain_fatal_o`, `alive_unrecoverable_fatal_o`) clear on COLD-POR ONLY (`por_n_i==0`). This is the unifying RC-09 contract. **Main-agent integration will mirror these port notes into M02/MAS.md (this Domain C scope does NOT own MAS.md).**

**New output (G3 Round C3D 2026-07-12 — M-04; mirrored into MAS.md §1/§9, FSM.md §7)**: `common_clock_loss_fatal_ref_o` (1 bit, `ref_clk_i` domain) — ref-domain common-mode clock-loss watchdog sticky fatal. Latches when the shared PLL / clk_sys common-mode dies (16 ref_clk_i cycles with no clk_sys heartbeat toggle, OR `locked` drops while armed). Cleared by cold-POR ONLY. ORs clocklessly into the top-level irq at M01 (bypassing IRQ_MASK, no new pad) and 2ff-syncs back into clk_sys as `common_clock_loss_fatal_sys` for M05 telemetry on recovery. Covers the common-mode blind spot the M03 clk_sys-domain C-04 watchdog cannot (C-04 dies with clk_sys).

## 2. Param values

- `NumDomains = 4`
- `MinAssertCycles = 4`
- `DrainTimeoutCycles = 16`
- `Stages = 2` (reset sync, per SYS-073 >=2)
- `AliveRecoverMaxRetries = 3` (G3 Round A — partial H-04; counter `recover_retry_count_q[d][2:0]` 3-bit, compare `>=`, saturating no-wrap — F-12 Round C3H; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3, `2^3=8>3`)
- `ReleaseOrderTimeoutCycles = 64` (G3 Round A — partial H-04; counter `order_wait_count_q[d][6:0]` 7-bit, compare `>=`, saturating no-wrap — F-12 Round C3H)
- `EpochWidth = 16` (G3 Round A — C-08/C-09)
- `HEARTBEAT_DIV = 64` (G3 Round C3D — M-04: clk_sys heartbeat divider period)
- `HB_WATCHDOG_REF_CYCLES = 16` (G3 Round C3D — M-04: ref_clk_i cycles of no heartbeat toggle before common-mode fatal)

## 3. CBB instances

```systemverilog
// gpgpu_pll_wrapper — single instance (CLOCK-SOURCE BLACKBOX MACRO)
gpgpu_pll_wrapper u_pll (
  .ref_clk_i(ref_clk_i),
  .rst_n_i(por_n_i),
  .clk_sys_o(clk_sys_o),
  .clk_gpgpu_o(clk_gpgpu_o),
  .clk_mem_o(clk_mem_o),
  .clk_hipi_o(clk_hipi_o),
  .locked_o(locked_pll),
  .alive_o(alive_from_pll)  // internal PLL alive; M02 re-derives per-domain alive_o
);
// signature note: frozen macro per clock_generation_and_test_clock_contract.md §2a.
// Behavioral sim model inside `ifndef SYNTHESIS; blackbox + set_dont_touch for genus/innovus.

// cbb_reset_domain_controller — sequencer
cbb_reset_domain_controller #(
  .NumDomains(4),
  .MinAssertCycles(4),
  .DrainTimeoutCycles(16)
) u_seq (
  .clk_ctrl_i(clk_sys_o),
  .rst_ctrl_ni(rst_sys_n_internal),
  .por_ni(por_n_i),
  .sw_reset_req_i(sw_reset_req_i),
  .fault_reset_req_i(fault_reset_req_i),
  .domain_idle_i(domain_idle_i),
  .clock_ready_i({4{locked_pll}}),
  .clear_status_i(clear_status_i),
  .reset_req_no({rst_mem_n_pre, rst_hipi_n_pre, rst_gpgpu_n_pre, rst_sys_n_pre}),  // ordered before per-domain sync
  .reset_status_o(reset_status_o),
  .sw_cause_o(sw_cause_o),
  .fault_cause_o(fault_cause_o),
  .forced_reset_o(forced_reset_o),
  .busy_o(busy_o)
);
// signature: cbb/rtl/clock_reset/cbb_reset_domain_controller.sv #(NumDomains, MinAssertCycles, DrainTimeoutCycles)

// cbb_reset_sync × 4 — per-domain sync release (≥2 stages)
cbb_reset_sync #(.Stages(2)) u_rstsync_sys   (.clk_i(clk_sys_o),   .rst_async_ni(rst_sys_n_pre),   .rst_sync_ni(rst_sys_n_o));
cbb_reset_sync #(.Stages(2)) u_rstsync_gpgpu (.clk_i(clk_gpgpu_o), .rst_async_ni(rst_gpgpu_n_pre), .rst_sync_ni(rst_gpgpu_n_o));
cbb_reset_sync #(.Stages(2)) u_rstsync_mem   (.clk_i(clk_mem_o),   .rst_async_ni(rst_mem_n_pre),   .rst_sync_ni(rst_mem_n_o));
cbb_reset_sync #(.Stages(2)) u_rstsync_hipi  (.clk_i(clk_hipi_o),  .rst_async_ni(rst_hipi_n_pre),  .rst_sync_ni(rst_hipi_n_o));
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_reset_sync #(Stages)

// cbb_sync_2ff × 4 — clock-alive monitors (toggle detector on each root)
cbb_sync_2ff #(.Width(1), .Stages(2), .ResetValue(1'b0)) u_alive_sync_sys   (.clk_dst_i(clk_sys_o),   .rst_dst_ni(rst_sys_n_o),   .d_async_i(...), .q_sync_o(alive_o[0]));
// ... × 4 (one per root)
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_sync_2ff #(Width, Stages, ResetValue)
```

## 4. FSM

Per FSM.md (reused cbb_reset_domain_controller state machine) **+ release-sequencer fault arcs (FSM.md §5: fault_during_drain / alive_recover / order_blocked — partial H-04) + epoch FSM (FSM.md §6: EPOCH_POR/EPOCH_LATCHED, one increment per cold-POR boot — C-08/C-09) + THREE local bounded terminals (FSM.md §5, Round C2 — RVC-07: per-domain `order_blocked_fatal_o[d]` latched at timeout; Round C3B — RC-09: per-domain `fault_during_drain_fatal_o[d]` latched on the fault_during_drain trigger AND per-domain `alive_unrecoverable_fatal_o[d]` latched on retry-exhaustion, subject to the clock-dead asymmetry — all three INDEPENDENT of M03/M05 and all three cleared by cold-POR ONLY)**.

## 5. What NOT to modify

- **gpgpu_pll_wrapper** port interface — frozen per clock_generation_and_test_clock_contract.md §2a.
- **CBBs** (cbb_reset_domain_controller, cbb_reset_sync, cbb_sync_2ff) — read-only shared library.
- **rtl/gpgpu/**, **rtl/dram/** — frozen cores.
- **Hard rule**: M02 MUST NOT derive 500 MHz from 25 MHz via synthesizable logic.

## 6. Files to emit

- `rtl/clock_reset/clock_reset_manager.sv`
- update `rtl/file_list.f`

## 7. Round C2 deltas (RVC-07 — do NOT revert Round A content)
- `order_blocked` arc gains a LOCAL bounded terminal: new per-domain output `order_blocked_fatal_o[(NumDomains-1):0]` (4 bits) latches high at `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles (7'd64)` (F-12 Round C3H: `>=`, 7-bit, no-wrap) INDEPENDENT of M03/M05 observability. Stays latched until cold-POR or upstream release. Closes the silent-POR-hang failure mode when M03 C-04 watchdog / M05 first-fault path is jammed.
- The existing `fault_cause_o[2]=1` + M05 first-fault + M03 C-04 escalation paths REMAIN (belt-and-suspenders). No change to `fault_during_drain` or `alive_recover` arcs.
- New assertion `assert_m02_order_blocked_local_terminal_observable_14` + directed test `m02_order_blocked_local_fatal_without_m03` (drives the arc with M03/M05 separately jammed to prove the local latch asserts anyway).
- **Port addition (`order_blocked_fatal_o`) is mirrored as a "port addition (mirror to MAS.md)" note in FSM.md §5 — the main agent will sync M02/MAS.md during integration; this Domain C scope does NOT own MAS.md.**

## 8. Round C3B deltas (RC-09 — THREE local terminals, cold-POR-only clear; do NOT revert Round C2 RVC-07 content)
- The Round C2 local-terminal treatment for `order_blocked` is EXTENDED to the other two release-sequencer arcs:
  - `fault_during_drain` gains a LOCAL bounded terminal: new per-domain output `fault_during_drain_fatal_o[(NumDomains-1):0]` (4 bits) latches high on the `fault_during_drain` trigger (sequencer internal fault while waiting for `domain_idle_i[d]`), INDEPENDENT of M03/M05 observability. Cleared by cold-POR ONLY (NOT warm/sw/fault reset).
  - `alive_recover` gains a LOCAL bounded terminal: new per-domain output `alive_unrecoverable_fatal_o[(NumDomains-1):0]` (4 bits) latches high on `recover_retry_count_q[d] >= AliveRecoverMaxRetries (3'd3)` exhaustion (F-12 Round C3H: `>=`, 3-bit, no-wrap; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3), INDEPENDENT of M03/M05 observability. Cleared by cold-POR ONLY. **CLOCK-DEAD ASYMMETRY (honest disclosure in FSM.md §5)**: the latch is clocked by the domain whose clock is alive; if the domain clock is truly dead (the very trigger of the alive_recover arc), the latch cannot set in that domain and the M03 C-04 watchdog is the sole backstop for the truly-clock-dead sub-case. The clock-alive sub-case (alive_o recovers for at least the latch-set cycle on the 3rd retry, then dies again) is fully closed at M02.
- Unifying contract: all THREE local latches (`order_blocked_fatal_o`, `fault_during_drain_fatal_o`, `alive_unrecoverable_fatal_o`) clear on COLD-POR ONLY (`por_n_i==0`). None clear on warm reset, sw reset, or fault reset.
- The existing `fault_cause_o` + M05 first-fault + M03 C-04 escalation paths REMAIN as belt-and-suspenders on all three arcs. Only the silent-unobservable failure mode is closed (for `alive_recover`, only the clock-alive sub-case is fully closed).
- New assertions `assert_m02_fault_during_drain_local_terminal_observable_15`, `assert_m02_alive_recover_local_terminal_observable_16` + directed tests `m02_fault_during_drain_local_fatal_without_m03`, `m02_alive_recover_local_fatal_clock_alive_subcase`, and the unifying `m02_three_local_terminals_cold_por_only_clear`.
- **Port additions (`fault_during_drain_fatal_o`, `alive_unrecoverable_fatal_o`) are mirrored as "port addition (mirror to MAS.md)" notes in FSM.md §5 — the main agent will sync M02/MAS.md during integration; this Domain C scope does NOT own MAS.md.**

## 9. Round C3D deltas (M-04 — ref-domain common-mode clock-loss watchdog; do NOT revert Round C3B RC-09 content)
- Problem: single shared `gpgpu_pll_wrapper` feeds all 4 roots incl clk_sys; the M03 C-04 watchdog on clk_sys dies with the PLL/clk_sys (common-mode blind spot).
- Fix: a watchdog FSM (WD_DISARMED/WD_ARMED/WD_FATAL, FSM.md §7) in the always-on `ref_clk_i` domain. clk_sys emits a `HEARTBEAT_DIV=64` heartbeat toggle → 2ff into ref → armed after locked+first-toggle → `common_clock_loss_fatal_ref_o` latches on 16 ref cycles no-toggle OR locked-drop-while-armed. Sticky, cold-POR-clear only.
- Observability: clockless OR into top irq at M01 (bypassing IRQ_MASK, aggregate_top_level_pin_count stays 2645 — NO new pad); 2ff back into clk_sys for M05 on recovery.
- New param `HEARTBEAT_DIV=64`, `HB_WATCHDOG_REF_CYCLES=16`. New CBB instances: `cbb_sync_2ff` for heartbeat crossing (clk_sys→ref), locked crossing (into ref), and recovery crossing (ref→clk_sys).
- New assertions `assert_m02_common_loss_no_false_fire_pre_arm_17`..`_21` + directed test `m02_common_clock_loss_ref_watchdog`.
- Coverage division: M03 C-04 = per-domain loss; M02 ref-domain watchdog = shared-PLL/clk_sys common-mode loss (M03 §4.1 narrowed accordingly).
- **Port addition (`common_clock_loss_fatal_ref_o`) IS mirrored into MAS.md §1/§9 and FSM.md §7 by this round (Domain 2 owns M02 MAS content per the C3D scope); the main agent owns only mas.json.**

## 10. Round C3G deltas (H-01.A first-fault + M-03 PLL FSM completeness; do NOT revert Round C3D M-04 content)

### 10.1 M-03 PLL_LOCK_WAIT completeness (FSM §8 / §8.1a)
- The PLL_LOCK_WAIT out-transitions are re-expressed as a **mutually-exclusive COMPLETE priority ladder**: P1 `locked_ref_sync==1` (ANY `pll_lock_deadline_count_q`, incl `==130`) → PLL_LOCK_OK; else P2 `count >= PLL_LOCK_MAX_REF_CYCLES=130` → PLL_LOCK_TIMEOUT_FATAL; else P3 `count++`. `locked` is tested BEFORE the deadline compare, so **lock-at-exact-deadline wins** (→ OK, not FATAL). Closes the pre-C3G undefined `(locked==1 ∧ count>=130)` case (no inferred latch). Full enumeration in FSM §8.1a.
- New assertions `assert_m02_pll_lock_at_exact_deadline_wins` (boundary) + `assert_m02_pll_lock_wait_full_case_complete` (full-case/one-hot completeness). Directed test `m02_pll_lock_at_exact_deadline_wins` + `m02_pll_late_lock_no_false_fatal` extended to count==130.

### 10.2 H-01.A M02 reset-sequencer first-fault payload leg (MAS.md §1/§8, mas/interfaces/first_fault_event.yaml producer_legs + arch_spec/ID/error_code.yaml fault_code_numeric_map + requester_id_map.yaml)
- The three release-sequencer fatal arcs (`order_blocked` / `alive_unrecoverable` / `fault_during_drain`) are wired into the M02 first-fault **payload bundle** — a real hold-until-ack leg toward the M05 aggregator, NOT YAML/abstract-only. Payload:
  - `m02_first_fault_code_o = 0x6B` RESET_SEQ_ORDER_BLOCKED (arch_spec/ID/error_code.yaml fault_code_numeric_map).
  - `m02_first_fault_reqid_o = 0xFA` reset_sequencer (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid; reserved non-transaction log code, never an AXI ID).
  - `m02_first_fault_addr_o = 0`.
  - `m02_first_fault_syndrome_o = {which_domain[3:0], fault_during_drain, alive_unrecoverable, order_blocked, ...}`.
  - `reset_cause[7:0]` from M02-owned `m02_reset_cause_o` (§7 enum {cold_POR, warm_sw_reset, fault_reset, drain_timeout, pll_never_lock, clock_loss}); `event_epoch[15:0]` = M02's own `current_epoch_o` stamped at fault time (M02 is the source, M02 MAS §7 epoch distribution).
- The three per-domain LOCAL `*_fatal_o` latches (Round C2/C3B) REMAIN as belt-and-suspenders local terminals; the payload leg is the aggregated escalation into the M05 record. 0x64/0x65 (reqid 0xF0) clock/PLL legs (§9/§10) unchanged.
- **New assertion instantiation `assert_m02_first_fault_payload_hold_until_ack`** (verification.md §1): once `m02_first_fault_valid_o==1`, the full payload bundle {code, reqid, addr, syndrome, reset_cause, epoch-stamp} is HELD STABLE (no field mutates, `valid` does not drop) until the M05 aggregator ack — hold-until-ack, first-observed-wins-sticky, set-dominates-clear. Covers 0x64/0x65 (reqid 0xF0) and 0x6B (reqid 0xFA). Maps to REQ-M02-F09/F10/F11 (C3G H-01.A / M-03).
- **The M02 first-fault leg port bundle (`m02_first_fault_{valid,code,reqid,addr,syndrome}_o` + `m02_reset_cause_o`) already exists in MAS.md §1 (C3F H-01); C3G only ADDS the 0x6B/0xFA reset-sequencer disposition into the existing bundle — no new port, no width change.**

## 11. Round C3H deltas (F-11 PLL-prose parity + F-12 sequencer-counter `>=`/no-wrap; do NOT revert Round C3G content)

### 11.1 F-11 — M02 datapath.md PLL prose re-stamped to the C3G ladder
- `datapath.md` §5 PLL-lock-by-deadline path prose previously reproduced the pre-C3G `count<130`-gated OK transition (leaving `(locked==1 ∧ count==130)` unstated — the exact hole C3G removed). It is now re-worded to the C3G mutually-exclusive COMPLETE priority ladder (P1 lock-ANY-count → OK; else P2 `count>=130` → FATAL; else P3 count++), byte-consistent with FSM.md §8/§8.1a — `locked` tested BEFORE the deadline compare, lock-wins-at-exact-deadline. datapath.md revision bumped c3f→c3h. No FSM/logic change — prose-parity only (FSM.md §8 was already correct per the review §6 PASS note).

### 11.2 F-12 — M02 sequencer counters use `>=` (not `==`) with explicit width + no-wrap
- The two M02-owned release-sequencer counters are hardened to the design's `>=`/no-wrap convention:
  - `order_wait_count_q[d][6:0]` (7-bit) — fires on `>= ReleaseOrderTimeoutCycles (7'd64)` (was `==64`).
  - `recover_retry_count_q[d][2:0]` (3-bit) — fires on `>= AliveRecoverMaxRetries (3'd3)` (was `==3`; C3I F-12 widened [1:0]→[2:0]/2'd3→3'd3 for threshold headroom, `2^3=8>3`).
  - Both are monotonic +1 up-counters that reach the threshold exactly (no wrap-skip in practice), hardened to `>=`/saturating-no-wrap for parity with M07 (`[8:0] >= 9'd256`), M10 (`>=1024`), M13/M16 (`[5:0] >= 6'd32`).
- New no-wrap assertions `assert_m02_order_wait_count_no_wrap` + `assert_m02_recover_retry_count_no_wrap` (verification.md §1). The existing bounded assertions `assert_m02_order_blocked_bounded_10` / `assert_m02_alive_recover_bounded_9` are retained.
- SCOPE NOTE: `drain_count_q` (`==DrainTimeoutCycles`) and `hold_count_q` (`==MinAssertCycles`) in FSM §2 live INSIDE the frozen reused `cbb_reset_domain_controller` CBB — they are NOT M02-owned registers and are OUT of this round's edit scope (left unchanged; the CBB is read-only shared library, §5).
- No new port, no width change to the fatal outputs, no interface change — counter width/compare hardening + PLL prose parity only.
