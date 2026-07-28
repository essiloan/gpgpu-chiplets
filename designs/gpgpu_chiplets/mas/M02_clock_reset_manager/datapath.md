---
title: "M02 clock_reset_manager — Datapath"
module_id: M02
status: complete
revision: "mas-v7-g3-fix-round-c3h-2026-07-13-pll-prose-c3g-parity-plus-seq-counter-ge-f11-f12-c3i-f12-recover-retry-3bit"
---

# M02 clock_reset_manager — Datapath

## 1. Pipeline stages / cycle latency

- No pipeline stages in the functional clock-generation path (clock-source is a blackbox macro; no logic between ref_clk_i and the 4 root outputs).
- Reset sync latency: 2 cycles per domain (cbb_reset_sync 2-stage).
- Release sequencer latency: MinAssertCycles (4) + per-domain sync (2) + fixed-order gating (depends on prior domain reaching StateRun).
- Worst-case full boot latency: ~32 cycles (4 domains × (4 hold + 2 sync) + interleaved idle checks) on top of gpgpu_pll_wrapper lock delay.

## 2. Critical path

- Reset release sequencer: the inter-domain ordering gate (sys must be StateRun before hipi can release; etc.). One comparator + one AND gate per domain; <0.5 ns at ASAP7 500 MHz — not timing-critical.
- Clock-alive monitor: toggle-detector per domain; <0.3 ns.

## 3. Queue/buffer ownership (none)
- M02 has no data FIFOs. Only state registers (4 × cbb_reset_domain_controller) + 4 × cbb_reset_sync + 4 × cbb_sync_2ff + 16-bit current_epoch_q + epoch FSM (1 bit) + per-domain recover_retry_count_q[2:0] + per-domain order_wait_count_q[6:0] + 3-bit fault_cause_q. **(F-12 Round C3H: both sequencer counters use a `>=` threshold compare — `order_wait_count_q >= ReleaseOrderTimeoutCycles (7'd64)` and `recover_retry_count_q >= AliveRecoverMaxRetries (3'd3)` — with an explicit width and a no-wrap/saturate guarantee, matching the design's hardened `>=` convention; see FSM.md §5. C3I F-12: `recover_retry_count_q` widened [1:0]→[2:0] / 2'd3→3'd3 for threshold headroom, `2^3=8>3`.)**
- **Ref-domain watchdog registers (M-04 Round C3D)**: `heartbeat_sys_q` (clk_sys, off a `HEARTBEAT_DIV=64` divider), `heartbeat_ref_sync` (2ff into ref) + prior-state flop for edge detect, `locked_ref_sync` (2ff into ref), `hb_watchdog_count_q[4:0]` (ref, down-counter reloaded to 16 on each heartbeat toggle; [4:0] holds the reload value 16 = 5'b10000, fires at 0 → 16 consecutive no-toggle ref cycles), `armed_q` (ref, set after locked+first-toggle), `common_clock_loss_fatal_ref_q` (ref, sticky, cold-POR-clear), and `common_clock_loss_fatal_sys` (2ff back into clk_sys for M05 telemetry on recovery).
- **Ref-domain PLL lock-by-deadline registers (M-03 Round C3F)**: `pll_lock_deadline_count_q[7:0]` (ref, up-counter from POR; 2^8=256 > deadline 130, compare `>=`), `pll_lock_state_q[1:0]` (ref, PLL_LOCK_WAIT/PLL_LOCK_OK/PLL_LOCK_TIMEOUT_FATAL), `pll_lock_timeout_fatal_ref_q` (ref, sticky, cold-POR-clear). Reuses the C3D `locked_ref_sync` 2ff crossing (no new PLL port, no new crossing). Arms at POR independent of `locked` (distinct from the C3D watchdog which arms only after lock).

## 4. CDC FIFO params (none)
- M02 produces clock roots; it does not consume a dual-clock FIFO. (CDC-09 is the POR sync, which is async-assert/sync-release, not a data FIFO.)

## 5. Data/control/test path summary
- **Clock path**: ref_clk_i -> gpgpu_pll_wrapper -> 4 roots -> top fanout.
- **Reset path**: por_n_i -> cbb_reset_sync × 4 + cbb_reset_domain_controller × 4 -> rst_*_n_o.
- **Control**: M03 sw_reset_req_i + M05 fault_reset_req_i + domain_idle_i -> sequencer decisions.
- **Epoch path (C-08/C-09 source side)**: cold POR -> epoch FSM (EPOCH_POR -> EPOCH_LATCHED on first clk_sys StateRun) -> current_epoch_q one-shot increment -> current_epoch_o[15:0] -> top epoch bus -> 7 consumers (per MAS.md §7 distribution table).
- **Common-mode clock-loss path (M-04 Round C3D)**: clk_sys `HEARTBEAT_DIV=64` divider -> `heartbeat_sys_q` -> 2ff into ref_clk_i domain -> edge-detect `heartbeat_toggle_seen_ref`; ref-domain arm (locked_ref_sync AND first-toggle) -> ref-domain `hb_watchdog_count_q` down-counter -> on 16 ref cycles no-toggle OR locked-drop-while-armed -> latch `common_clock_loss_fatal_ref_q` -> (a) clockless OR into top irq at M01, (b) 2ff back into clk_sys for M05. This path lives entirely upstream of / independent from clk_sys except the heartbeat source, so it survives total clk_sys/PLL loss.
- **PLL lock-by-deadline path (M-03 Round C3F/C3G)**: POR -> ref-domain FSM arms unconditionally -> `pll_lock_deadline_count_q` up-counts on ref_clk_i. The PLL_LOCK_WAIT out-transition is the **C3G mutually-exclusive COMPLETE priority ladder** (identical to FSM.md §8 / §8.1a — `locked` is tested BEFORE the deadline compare): **PRIORITY 1** `locked_ref_sync==1` at **ANY** `pll_lock_deadline_count_q` (INCLUDING `==130` and beyond) -> PLL_LOCK_OK (hand off to §9 watchdog), NO fatal — **lock-wins-at-exact-deadline**; else **PRIORITY 2** `locked_ref_sync==0` AND `count >= PLL_LOCK_MAX_REF_CYCLES(130)` (`>=`, cold-boot never-lock) -> latch `pll_lock_timeout_fatal_ref_q` -> clockless OR into the SAME top irq term at M01 as common_clock_loss_fatal_ref; else **PRIORITY 3** (`locked_ref_sync==0` AND `count<130`) -> stay PLL_LOCK_WAIT, `count++`. This closes the pre-C3G `(locked==1 ∧ count>=130)` undefined hole (no inferred latch / no lock-loses-at-deadline). Fully ref_clk_i-driven, so it fires even when clk_sys never toggles (the case the §9 post-lock-arming watchdog structurally cannot cover). Reference-input (`ref_clk_i`) death itself is out of on-chip synchronous scope (external board/host monitoring).
- **Telemetry**: reset_status_o + busy_o + alive_o + current_epoch_o + fault_cause_o -> M03.
- **Test**: scan_clk/OCC isolated (M17 owns OCC); M02 functional roots are not scan-shifted.
