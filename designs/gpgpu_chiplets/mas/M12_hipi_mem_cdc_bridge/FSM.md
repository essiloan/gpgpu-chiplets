---
title: "M12 hipi_mem_cdc_bridge — FSM (Option A FROZEN; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M12 hipi_mem_cdc_bridge — FSM

## 1. FSMs

| FSM | Owner | States | Notes |
|---|---|---|---|
| reset_epoch_handoff | M12 top | SRC_RESET/EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL | bounded drain with timeout -> FATAL (RVC-02 + Round C3D H-03 dimensional + implementation margin); mirrors M13 reference shape; M10-scoreboard-driven timeout (NOT deepest-FIFO-driven — the withdrawn Round C1 `128 × 58 + 4 = 7428` assumed serial drain; the bound is `1024 + 23 + 4 + 4 = 1055` modeled worst case + 33 implementation margin = 1088, same as M09 because both bridges drain into the same M10 scoreboard) |
| epoch_check | M12 top (combinational check + first-fault latch) | MATCH/MISMATCH_FATAL | compares stamped epoch[15:0] in the CDC payload against the destination-side current_epoch; on mismatch drops the beat, raises fatal, latches first-fault |

> Option B's `admission_credit_shaper` FSM is WITHDRAWN 2026-07-11 (Option A
> FROZEN — no credit shaper).
>
> Prior revision (Round A) used an unbounded SRC_RESET/DRAIN/SYNC_EPOCH/RUN
> shape with NO timeout and NO FATAL arc — that permitted a stuck DRAIN to hang
> the bridge forever (RVC-02). The Round C1 shape below replaces it with the
> M13-reference EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL pattern: every DRAIN terminates
> finitely (normal -> EPOCH_OK, OR timeout -> poison + stale-drop + EPOCH_FATAL,
> cold-POR-only exit).

## 2. reset_epoch_handoff FSM (RVC-02 G3 Round C1 2026-07-12)

Per-side instance (one FSM on the clk_hipi side, one on the clk_mem side; identical structure). Each FSM owns an epoch register `local_epoch_q[15:0]` that tracks `current_epoch_<side>_i` and a drain counter `epoch_drain_count_q[15:0]`.

### 2.1 State encoding (per side; 2-bit)

| State | Encoding | Meaning |
|---|---|---|
| SRC_RESET | 2'b00 (entry) | por_n_i==0 held; both-side drain asserted; cold-start / POR only |
| EPOCH_OK | 2'b01 | local_epoch_q matches current_epoch_<side>_i; data flow enabled; FIFOs active |
| EPOCH_DRAIN | 2'b10 | epoch changed mid-flight OR reset requested; FIFOs being drained + outstanding B/R retired; drain counter running |
| EPOCH_FATAL | 2'b11 | drain timed out OR unrecoverable drain stall; terminal until cold POR |

### 2.2 DrainTimeoutCycles derivation (RVC-02 + G3 Round C3D H-03 2026-07-12; per-side; DIMENSIONAL re-derivation + implementation margin)

> **WITHDRAWN (Round C3B RA-07/08 2026-07-12):** the Round C1 formula `M12_DRAIN_TIMEOUT_CYCLES = (MAX_FIFO_DEPTH 128) × (M10_SERVICE_WINDOW 58) + (CDC_2STAGE_MARGIN 4) = 7428` is **dimensionally wrong** and is withdrawn. It conflated FIFO **beats** with **transactions**, assumed a SERIAL drain (`depth × per-entry-latency`), and let the bridge FIFO depth (128) dominate a bound that is actually set by the M10 scoreboard capacity (24 transactions, draining in parallel). The actual drain is PARALLEL — the M10 scoreboard serves up to 24 outstanding transactions concurrently. See `withdrawn_drain_formula_provenance` below.

> **WITHDRAWN (Round C3C H-03 2026-07-12):** the Round C3B value `1032` (= `1024 + 4 + 4`) is **withdrawn** — 1032 omitted the serial B/R egress term (RESPONSE_EGRESS_SERIALIZATION=23); a 24-slot same-cycle service-timeout would spuriously trip EPOCH_FATAL at 1032 while a normal drain completes ~1055 — withdrawn Round C3C 2026-07-12 H-03. The interim re-frozen bound `1056` (= `1024 + 23 + 4 + 4 = 1055`, merely rounded up by 1) is itself **SUPERSEDED (Round C3D H-03 2026-07-12)** — the 1-cycle round-up rested on unpinned counter/compare semantics and gave no true implementation margin. The frozen bound is now **1088 = 1055 (modeled worst case) + 33 implementation margin**, IDENTICAL to M09 (see §2.2 below).

The drain must flush all in-flight TRANSACTIONS across the bridge's 5 channels, INCLUDING serial egress of their B/R terminals. The bound is DIMENSIONAL:

```
M12_DRAIN_TIMEOUT_CYCLES (Round C3D H-03, dimensional + implementation margin)
  = (MAX_PARALLEL_OUTSTANDING_DRAIN_TIME)      [transactions, parallel]
  + (RESPONSE_EGRESS_SERIALIZATION)            [cycles, serial B/R egress]
  + (CHANNEL_CONTENTION_SERIALIZATION)         [cycles, serial extra]
  + (CDC_2STAGE_MARGIN)                         [cycles, CDC round-trip]
  + (IMPLEMENTATION_MARGIN)                     [cycles, drain-empty observe reg + compare edge]

  = (M10_MAX_SINGLE_SLOT_LIFETIME 1024)         [parallel: max single-slot lifetime]
  + (RESPONSE_EGRESS_SERIALIZATION 23)          [OS_BUDGET-1 same-direction serial B/R backlog]
  + (CHANNEL_CONTENTION_AT_M10   4)             [≤ 4 rival grants × 1c registered commit]
  + (CDC_2STAGE_MARGIN            4)             [2 stages × 2 directions]
  = 1024 + 23 + 4 + 4
  = 1055 cycles                                 [MODELED WORST CASE]
  + 33 implementation margin                     [drain-empty observation register stage + compare edge]
  = 1088 cycles frozen constant                  (2.176 us @ 500 MHz), IDENTICAL to M09
```

**Counter / compare semantics (PINNED, Round C3D H-03):** the drain counter enters DRAIN at **0**. Each cycle it evaluates `drain_empty` **FIRST** (all 5 FIFOs empty AND no outstanding B/R → EPOCH_OK, drain complete); EPOCH_FATAL is entered **only** on `!drain_empty && epoch_drain_count_q >= M12_DRAIN_TIMEOUT_CYCLES (1088)` (compare is `>=`). The **33-cycle implementation margin** (1088 = 1055 + 33) covers the `drain_empty` observation register stage (the empty condition is registered before the compare, not combinationally forwarded) and the compare-edge, so a drain that genuinely completes at the modeled worst case of ~1055 is never spuriously fataled by an off-by-one on the observe/compare pipeline. Round C3C's `1056` (a 1-cycle round-up) left this margin unpinned; C3D pins counter-from-0, drain_empty-evaluated-before-compare, and `>=` compare, and sizes the margin to 33.

Where each term is:
- **`MAX_PARALLEL_OUTSTANDING_DRAIN_TIME = M10_MAX_SINGLE_SLOT_LIFETIME = 1024 cycles`** — the M10 scoreboard has 24 slots and serves up to 24 outstanding transactions **in parallel** (concurrently, NOT serially). The drain time for N parallel transactions is the MAX single-slot lifetime, NOT the SUM. The single-slot lifetime is bounded by the M10 per-slot **service-timeout watchdog = 1024 cycles** (M10 FSM.md §3, REQ-M10-F05/F07, frozen RTL constant). The WLAST-stall watchdog (256c, M10 FSM.md §8) is strictly less. This term is INDEPENDENT of the bridge FIFO depth — the M10 scoreboard capacity (24) caps the outstanding-set; once a transaction is in the M10 scoreboard, its drain time is bounded by 1024c regardless of how deep the bridge FIFO is.
- **`RESPONSE_EGRESS_SERIALIZATION = 23 cycles` (NEW TERM, H-03)** — up to `OS_BUDGET = 24` slots can hit the M10 service-timeout in the SAME cycle, each synthesizing a B/R terminal, but B and R are separate channels that each retire at most ONE terminal per cycle. The last of 24 near-simultaneous same-direction terminals is therefore not observed as "no outstanding B/R" until `OS_BUDGET − 1 = 23` cycles after the parallel single-slot-lifetime edge. B and R CAN drain in parallel WITH EACH OTHER (they are separate channels), but each single channel retires ≤1 terminal/cycle; the 23 term is the busiest-single-channel serial backlog. The return FIFO must hold each master's max outstanding and stay ready-to-accept throughout DRAIN (requirement). The Round C3B `1032` omitted this term and would spuriously fatal a full-scoreboard same-cycle-timeout drain at 1032 while the real completion is ~1055.
- **`CHANNEL_CONTENTION_AT_M10 = 4 cycles`** — the M10 RR arbiter serializes AW/AR accept among the grant points (2 masters × {AW, AR} = up to 4 grant points). For a channel whose grant is pending while rival channels are granted, the extra wait is ≤ (4 − 1) rival grants × (per-grant registered commit latency = 1c) = 3c, plus 1c margin = 4c.
- **`CDC_2STAGE_MARGIN = 4 cycles`** — the actual 2-stage Gray-code synchronizer round-trip latency, measured from the `cbb_async_fifo_gray` instance params (`SyncStages=2`): 2 stages × 2 directions = 4 cycles. NOT a magic +4.

**Why the FIFO depth does NOT appear (and why M12 = M09 = 1088, NOT 4× M09; and why the +23 egress term does appear):** the M12 per-channel FIFO depth (W/R=128) bounds how many BEATS can be buffered, but the drain is bounded by the TRANSACTION outstanding-set (≤24, capped by the M10 scoreboard) draining in PARALLEL. The 128-beat W FIFO corresponds to ≤8 outstanding write transactions (8 OS × 16 beats); those ≤8 transactions drain in parallel into the M10 scoreboard and each is bounded by the 1024c single-slot lifetime. The deeper W/R FIFO does NOT proportionally extend the drain because the M10 scoreboard is the bottleneck on outstanding transactions, not the bridge FIFO. (The withdrawn Round C1 formula `128 × 58` assumed serial drain of 128 beats at 58c each, which conflated beats with transactions and over-counted by the FIFO depth.) What the parallel single-slot lifetime alone MISSES, however, is the **serial egress of terminals**: even though the ≤24 slots' lifetimes overlap, their B/R terminals must each leave through a single-per-cycle channel, so the busiest same-direction channel adds `OS_BUDGET − 1 = 23` cycles of serial backlog beyond the parallel lifetime edge. B/R drain in parallel across channels, but each single channel retires ≤1 terminal/cycle; the return FIFO holds each master's max outstanding and stays ready-to-accept throughout DRAIN.

This is **NOT** M13's 32 (1-OS AXI-Lite mailbox). It is also **NOT** the withdrawn Round C1 `7428` nor the withdrawn Round C3B `1032` nor the superseded Round C3C `1056` — the Round C3D H-03 freeze yields **1088** (= `1055` modeled worst case `+ 33` implementation margin), IDENTICAL to M09 because both bridges drain into the same M10 scoreboard (the M10 single-slot lifetime + shared serial-egress term dominate, not the bridge FIFO depth). The main agent syncs the new constant into mas.json.

> **`withdrawn_drain_formula_provenance` (historical, NOT active):** (1) Round C1 2026-07-12 derived `M12_DRAIN_TIMEOUT_CYCLES = (MAX_FIFO_DEPTH 128) × (M10_SERVICE_WINDOW 58) + (CDC_2STAGE_MARGIN 4) = 7428`. This was dimensionally wrong for the same reasons as M09's withdrawn `1860`: it treated the W/R FIFO depth (128 beats) as a count of independent serial drain steps; and it used a per-entry M10 service window of 58c as the per-step latency. (2) Round C3B RA-07/08 2026-07-12 replaced 7428 with `1024 + 4 + 4 = 1032`, but 1032 omitted the serial B/R egress term (RESPONSE_EGRESS_SERIALIZATION=23); a 24-slot same-cycle service-timeout would spuriously trip EPOCH_FATAL at 1032 while a normal drain completes ~1055 — withdrawn Round C3C 2026-07-12 H-03. (3) Round C3C H-03 re-froze the bound at `1024 + 23 + 4 + 4 = 1055 → 1056` (1-cycle round-up). (4) Round C3D H-03 2026-07-12 **supersedes 1056** with **1088 = 1055 (modeled worst case) + 33 implementation margin**: the 1056 round-up rested on unpinned counter/compare semantics; C3D pins counter-from-0, drain_empty-evaluated-before-compare, `>=` compare, and sizes 33 cycles of margin for the drain-empty observation register stage and the compare-edge. The main agent tombstones 7428, 1032, and 1056 in mas.json.

### 2.3 Transition table (per side; abstracted — "the other side" is the remote clock domain)

| Current | Event | Next | Action |
|---|---|---|---|
| SRC_RESET | por_n_i==0 held | SRC_RESET | assert both-side drain; hold reset_epoch (module-internal `reset_epoch_q`) |
| SRC_RESET | por_n_i==1 (cold POR release) AND both sides synced | EPOCH_OK | local_epoch_q <= current_epoch_<side>_i; clear epoch_drain_count_q; release drain; enable data flow |
| EPOCH_OK | current_epoch_<side>_i changed (no in-flight traffic) | EPOCH_OK | local_epoch_q <= current_epoch_<side>_i (silent epoch rollover while idle) |
| EPOCH_OK | current_epoch_<side>_i changed AND in-flight traffic present (FIFOs non-empty OR outstanding B/R) | EPOCH_DRAIN | stop accepting new beats whose stamped_epoch != local_epoch_q; start epoch_drain_count_q; first-fault tagged {side, old_epoch, new_epoch} |
| EPOCH_OK | sw_reset_req OR fault_reset_req (from M05) | EPOCH_DRAIN | same drain entry; drain counter running |
| EPOCH_DRAIN | all 5 FIFOs empty AND no outstanding B/R AND local_epoch_q updated | EPOCH_OK | local_epoch_q <= current_epoch_<side>_i; clear epoch_drain_count_q; resume accepting beats |
| EPOCH_DRAIN | !drain_empty AND epoch_drain_count_q >= M12_DRAIN_TIMEOUT_CYCLES (1088) | EPOCH_FATAL | **poison all in-flight beats** (mark them as stale; do NOT deliver to master); **stale-drop** any beats remaining in the 5 FIFOs (esp. the deep W/R FIFOs); assert epoch_handoff_fatal_o pulse; **C3H F-05: drive THIS side's dedicated first-fault bundle** — the hipi-side FSM asserts `m12_first_fault_valid_hipi_o` + latches the hipi-side 168-bit envelope (event_epoch=`current_epoch_hipi_i`, syndrome.side=0, crossing via the dedicated `u_ff_cdc_hipi` NOT the M13 data mailbox); the mem-side FSM asserts `m12_first_fault_valid_mem_o` + latches the mem-side envelope (event_epoch=`current_epoch_mem_i`, syndrome.side=1, crossing via CDC-05). Each is held until its own `m12_first_fault_ack_<side>_i`. NO cross-domain scalar. |
| EPOCH_FATAL | any non-POR event (incl. new beat arrivals, sw_reset_req) | EPOCH_FATAL (hold) | stay fatal; deassert all FIFO r_valid (downstream sees legal backpressure); raise first-fault on every blocked beat attempt |
| EPOCH_FATAL | cold POR (por_n_i==0) | SRC_RESET -> EPOCH_OK | cold restart; flush FIFO storage; local_epoch_q reset; epoch_drain_count_q cleared |

> Warm `sw_reset_req` / `fault_reset_req` from M05 do NOT clear EPOCH_FATAL —
> only `por_n_i==0` (cold POR) clears it. This matches M13's
> `assert_m13_epoch_handoff_fatal_only_cold_por_exit_9` invariant.

### 2.4 Entry / exit / timeout / rollback per state

- **SRC_RESET**: entry = assert both-side drain. Exit = cold POR release. Timeout = none. Rollback = none.
- **EPOCH_OK**: entry action = `local_epoch_q <= current_epoch_<side>_i`. Exit action = none. Timeout = none.
- **EPOCH_DRAIN**: entry action = stop accepting stale-epoch beats; start `epoch_drain_count_q` (from 0). Exit action (normal) = update local_epoch_q. **Timeout = `M12_DRAIN_TIMEOUT_CYCLES = 1088` cycles** (Round C3D H-03: 1055 modeled worst case [1024 + 23 + 4 + 4 — the depth-128 W/R FIFOs do NOT dominate because the M10 scoreboard caps outstanding at 24 transactions draining in parallel; the +23 serial B/R egress term is the busiest-single-channel terminal backlog] + 33 implementation margin; drain_empty evaluated before the `>=` compare). Rollback = dropped/stale-dropped beats are NOT retried by M12; the upstream M11 HIPI bulk master will see `s_axi_*ready` deasserted (legal AXI backpressure, SYS-021/031) throughout DRAIN and must itself retry once the new epoch is latched; if M11 retries a stale-epoch beat, M12 drops it again. For mid-burst W/R traffic, the entire outstanding burst is quiesced (not just the single mismatched beat).
- **EPOCH_FATAL**: entry action = poison in-flight + stale-drop remaining (including deep W/R FIFO contents) + `epoch_handoff_fatal_o` pulse; raise first-fault to M05 tagged with side + both-side epochs + stuck_epoch + channel_last_drained. Exit = ONLY cold POR (`por_n_i==0`). Timeout = none (terminal). Rollback = none; M03 LOCKED_FAIL_STOP escalation via M05 first-fault is the system-level response.

### 2.5 Bindable assertion IDs (RVC-02)

- `assert_m12_drain_bounded_enters_on_epoch_change` — current_epoch change while in-flight traffic present -> FSM enters EPOCH_DRAIN within 1 cycle; new stale-epoch beats are NOT forwarded to the FIFO write side (incl. mid-burst W/R beats).
- `assert_m12_drain_bounded_normal_completes` — in EPOCH_DRAIN, all 5 FIFOs empty AND no outstanding B/R -> EPOCH_OK within M12_DRAIN_TIMEOUT_CYCLES (1088) under normal downstream service.
- `assert_m12_drain_timeout_fatal_1088` — (renamed from `_1056` in Round C3D H-03; chain `_7428`→`_1032`→`_1056`→`_1088`) EPOCH_DRAIN + `!drain_empty && epoch_drain_count_q >= 1088` -> EPOCH_FATAL + `epoch_handoff_fatal_o` pulse + first-fault latched.
- `assert_m12_drain_timeout_poisons_inflight` — at the DRAIN->FATAL transition, every beat still resident in the 5 FIFOs (esp. the deep W/R FIFOs at up to 128 entries) is stale-dropped (forward) / never delivered to master (return); the master NEVER observes a beat whose stamped_epoch != the post-timeout local_epoch.
- `assert_m12_drain_fatal_cold_por_only_exit` — EPOCH_FATAL cannot transition to EPOCH_OK without `por_n_i==0`; warm sw_reset_req / fault_reset_req do NOT clear FATAL.
- **`assert_m12_first_fault_dual_domain_split` (C3H F-05)** — at the per-side DRAIN→FATAL transition the SAME-domain first-fault bundle is driven (hipi-side FSM → `m12_first_fault_valid_hipi_o`, mem-side FSM → `m12_first_fault_valid_mem_o`); no first-fault scalar is shared across clk_hipi/clk_mem; each side's valid+envelope+event_epoch is held until that side's `m12_first_fault_ack_<side>_i`.
- **`assert_m12_first_fault_hipi_escape_independent_of_m13_mailbox` (C3H F-07)** — the hipi-side first-fault crossing is the dedicated `u_ff_cdc_hipi` req/ack, bounded even when the M13 ctrl data mailbox is busy/EPOCH_DRAIN/EPOCH_FATAL.

## 3. epoch_check behavior (C-09 share)
- Every CDC FIFO payload carries epoch[15:0] (part of the 25-bit sideband) in BOTH directions.
- The request/source side stamps the payload with its current_epoch.
- The response/destination side checks the stamped epoch against its own current_epoch.
- MATCH: deliver the beat normally.
- MISMATCH_FATAL: drop the beat (do NOT deliver to the master), raise fatal interrupt to M05, latch first-fault (requester_tag + aperture_id + channel + stamped epoch + expected epoch). Holds first-fault until explicitly cleared by M05.
- current_epoch is monotonic within a reset epoch and wraps ONLY on cold POR.

> The epoch_check MISMATCH_FATAL path is DISTINCT from the drain-timeout FATAL
> path: epoch_check fires per-beat on a stamped-epoch mismatch during normal
> operation; the drain-timeout FATAL fires only when the FSM is in EPOCH_DRAIN
> and cannot complete within M12_DRAIN_TIMEOUT_CYCLES. Both raise
> `epoch_handoff_fatal_o` and both latch first-fault, but the first-fault
> `cause` field distinguishes them (`cause=epoch_payload_mismatch` vs
> `cause=drain_timeout`). For W/R, an epoch-mismatch mid-burst quiesces the
> entire outstanding burst.

## 4. Invariants
- reset_epoch monotonic per side.
- No combinational clk_hipi→clk_mem path.
- Each cbb_async_fifo_gray Depth is power-of-2 (Option A: AW/B/AR=16, W/R=128). Depth basis corrected 2026-07-12: W/R depth 128 = exactly the worst-case live beat count (8 OS × 16); AW/B/AR depth 16 = conservative pow2 capacity with margin over the 8-token context-channel bound. The Gray synchronizer adds latency, NOT storage tokens.
- Standard AXI VALID/READY backpressure only; no credit shaper.
- A mismatched-epoch response is NEVER delivered to the master (drop + fatal + first-fault).
- **RVC-02 + Round C3D H-03**: every DRAIN entry terminates finitely — normal (FIFOs empty + no outstanding B/R) -> EPOCH_OK, OR timeout (1088c = 1055 modeled worst case [1024 + 23 + 4 + 4] + 33 implementation margin; the depth-128 W/R FIFOs do NOT dominate because the M10 scoreboard caps outstanding at 24 draining in parallel; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare) -> poison + stale-drop + EPOCH_FATAL. EPOCH_FATAL is terminal until cold POR (warm sw/fault reset do NOT clear it).
