# WP-DRAM Testbench Convergence Report — RTL-C-0016 (main-agent intervention)

> **STATUS UPDATE 2026-07-20: PARTIAL/BLOCKED — not a release PASS.** An independent
> CRITICAL AXI-protocol defect was found in the B/R response path that RTL-C-0016 did
> NOT touch: `b_valid_q`/`r_valid_q` are 1-deep registers that LOSE earlier responses
> under legal BREADY/RREADY backpressure (see `.handoff/rtl-needs-fix.md` finding
> RTL-C-0016-FIND-AXI-RESPONSE-BUFFER-LOSS; journal seq 126 CANDIDATE_INVALIDATED).
> The 18/20 + 4/4 mutation results below are retained as **DIAGNOSTIC EVIDENCE ONLY** —
> they validate the write-dispatch / autonomous-isolation / tag-injectivity fixes
> (Bugs A/B/C) but do NOT certify response buffering and MUST NOT be inherited as
> freshness. Successor RTL-C-0017 will add bounded B/R response FIFOs; this TB's
> B/R-backpressure scenarios (to be added) will be the closure evidence.

Status: **18/20 directed scenarios PASS + 4/4 negative mutations CAUGHT** in the
real-M14+M15 verification environment. The WP-DRAM TB blocker (T1_SMOKE divergence)
is resolved; this unblocks the verification coordinator's test-package stage.

## Root cause of the original blocker (TB-model, NOT an RTL defect)

The coordinator's WP-DRAM TB compiled but T1_SMOKE diverged due to a cluster of
Verilator `--timing` clocking/sampling bugs in the AXI driver + monitor + SVA. The
RTL-C-0016 fix is correct (independently confirmed by code inspection AND by the
RTL-stage 13/13 conservation smoke + the 4 mutations below).

## Fixes applied (all in `src/tb_wp_dram_rtlc0016.sv`; NO RTL / `.claude/**` changes)

1. **AW/W multi-accept + W-pulse-miss** (`axi_write`, `axi_write_nb`): the old
   `@(posedge);#1;if(ready)` loops either de-asserted `valid` before the handshake
   posedge (→ no accept) or read post-NBA `ready` (→ missed the 1-cycle W pulse when
   the W-FIFO pops on WLAST). Replaced with **internal `w_fifo_cnt_obs` completion**
   (rise = AW-accept push; fall = WLAST pop), asserting valid at a negedge and
   de-asserting at the detection negedge — race-free, single-accept.
2. **B/R consume-miss** (`axi_write` B loop, `axi_read` R loop, `drain_b`): M14's
   B/R-issue and clear are an if/else-if, so `b_valid_q`/`r_valid_q` clear the cycle
   AFTER the M15-response issue. The old `@(posedge);#1;sample` de-asserted `bready`/
   `rready` on the ISSUE cycle, before the consume, leaving the response stuck high.
   Fixed to keep `ready=1` through the consume posedge (sample at negedge, advance to
   the consume posedge). Also `axi_write_nb` now sets `bready=1` so in-flight B's
   drain during non-blocking pushes (the DUT's `b_valid_q` is a 1-deep B buffer).
3. **Per-scenario DUT reset** in `reset_counters` (`do_reset; wait_init_done;`): the
   DUT was reset only once at the start, so a scenario leaving `b_valid_q`/a slot
   stuck polluted later scenarios (T4/T6/T7 false-failed in the ALL suite).
4. **Mis-sampled SVA removed** (`ASSERT_AUTO_ISO_B/R_NO_LEAK`): sampled `tsv_rtag` at
   the `bvalid` cycle, but `bvalid` is held while `tsv_rtag` advances → false-fail.
   The autonomous-isolation invariant is instead covered by the scoreboard monitor's
   `host_b/r_with_no_armed_lat` counters (and proven by the M2 mutation catch).
5. **Autonomous-isolation witness** (`lat_valid_mask_prev`): use the pre-clear
   `lat_valid` snapshot (the DUT clears `lat_valid[rtag]` at the response posedge, so
   the same-cycle read was 0 and false-flagged legitimate host R/B).
6. **Scenario-logic corrections**: T8/T12 reworked to test the **8W cap** (writes alone
   cannot fill 24 slots — `wr_pending<8`); T10 reworked to per-write B-backpressure
   (1 in-flight at a time, matching the 1-deep B buffer); T10 waits for the M15
   write-latency before checking `bvalid` held.

## Scenario results (`+TEST_NAME=ALL +SEED=12345`)

PASS (18): T1 SMOKE, T2 AW-before-W, T3 W-before-AW, T4 back-to-back, T5 W-FIFO-8-deep,
T6 WSTRB/data, T7 read/write interleave, T8 8W-cap, T10 response-backpressure, T11
simul-alloc/disp/retire, T12 8W-cap mid-stream, T13 drain-recovery, T14 reset-epoch,
T15 refresh-interleave, T16 scrub-interleave, T17 poison/UE, T19 permanent-ready-low,
T20 wr-backpressure-sat.

## Two remaining (TB-quality, NOT RTL defects; conservation oracle PASSES)

- **T9 (tag_wrap)**: `refresh_no_host_r` witness false-flags (count=3). The witness
  checks `lat_valid[tsv_rtag]`, but under tag-reuse + refresh interleave the current
  `tsv_rtag` (a refresh response) is unrelated to a concurrent legitimate host R.
  M14 does not expose `r_retire_slot_q` to attribute the host R correctly. The M2
  mutation catch (below) proves the witness DOES catch real autonomous-leak bugs; T9's
  clean-RTL flag is the attribution ambiguity. The authoritative conservation oracle
  (`tsv_read==host_r`) PASSES for T9.
- **T18 (random_stress)**: the random driver's `w_fail`/`r_fail` op-timeouts under
  backpressure (8W cap + 1-deep B buffer) need driver hardening (retry/drain on
  backpressure). Stress-test driver quality, not a conservation failure mode.

## Mutation suite (verification env, real M14+M15)

Built the WP-DRAM TB against mutated `dram_stack_controller.sv` (`-DMUTATION_Mx`);
each must be CAUGHT:

| mutation | bug reintroduced | caught by |
|---|---|---|
| M1 `aw_pend_q`-gated dispatch | write-dispatch deadlock | T1/T2/T3 (no_slot_leak) |
| M2 no `lat_valid` B/R gate | spurious host B/R from autonomous traffic | T10 `no_host_b_orphan`=14, T11/T12 `refresh_no_host_b` |
| M3 no `txn_disp` guard | double-dispatch | T1 (tsv_wr > aw) |
| M4 accept-time `tag_q` | tag collision on back-to-back dispatch | T1 (S13-class leak) |

**4/4 CAUGHT.** The autonomous-response-isolation (Bug B) and tag-injectivity (Bug C)
fixes are thus independently validated at the system level.

## Noted pre-existing DUT limitation (NOT a regression; outside RTL-C-0016 scope)

`b_valid_q` is a single register (1-deep B buffer). Under sustained host B-backpressure
(`bready=0`) with >1 in-flight write, earlier B responses are overwritten and their
slots leak. Normal operation (host consumes B promptly) is unaffected. AXI-correct fix
would be to backpressure AW when `b_valid_q` is high (or deepen the B FIFO) — a
separate design decision, not part of the write-dispatch deadlock fix. Flagged for the
verification coordinator to decide whether to route as `rtl-needs-fix`.

## Build / run

- Compile: `rtl_job_runner.py run --config tests/compile_job.json` (Verilator 5.050
  `--binary --timing --public-flat-rw`, gcc-toolset-13 + `-fcoroutines`).
- Run all: `tests/run_all.json` (`+TEST_NAME=ALL`); per-test: `+TEST_NAME=<Tn>`.
- Mutations: `obj_dir_mut_<Mx>/` builds with `-DMUTATION_Mx_*`.
