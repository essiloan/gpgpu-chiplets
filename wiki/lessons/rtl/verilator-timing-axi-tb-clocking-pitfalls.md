---
title: "Verilator --timing AXI TB: drive valid at negedge + detect handshake via internal state; never sample ready at posedge;#1"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784392043/packages/WP-DRAM/src/tb_wp_dram_rtlc0016.sv"
source_quality: internal-derived
last_verified: 2026-07-20
flow_stages: [rtl, verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification, tool/verilator]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-20T00:00:00+00:00"
---

## Context
The WP-DRAM system TB (real M14+M15, Verilator 5.050 `--binary --timing
--public-flat-rw`) diverged on T1_SMOKE despite the RTL being correct. Root cause was
a cluster of clocking/sampling bugs in the AXI driver + monitor + SVA, NOT an RTL
defect. These pitfalls recur in any Verilator `--timing` AXI4 TB.

## Defects + fixes

1. **`@(posedge clk); #1; if (ready) done` is wrong for handshake detection.**
   - It can read the ready value BEFORE the posedge handshake commits, then de-assert
     `valid` before the handshake posedge → no accept (the WP-DRAM AW loop accepted
     nothing → W-FIFO empty → `axi_wready` stayed 0 → `w_timeout`).
   - Or, with `#1` settle, it reads the POST-NBA value — for a 1-cycle-pulse ready
     (e.g. `axi_wready` when a W-FIFO pops on WLAST, or `bready`-gated clears) the
     pulse is gone by `#1` → missed.
   - **Fix:** drive `valid` at a `@(negedge clk)` (stable for the next posedge) and
     detect completion via an INTERNAL DUT signal that is race-free. For the AW/W
     channels the W-FIFO occupancy (`w_fifo_cnt_obs`) is canonical: rise = AW-accept
     push, fall = WLAST pop. De-assert `valid` at the negedge that detects the event.

2. **Issue/clear mutual exclusion → keep `ready` through the CONSUME posedge.**
   When the DUT's response-issue and response-clear are an `if/else-if` (e.g. M14
   `b_valid_q` set on M15-response, cleared the NEXT posedge via `else if (bready &&
   b_valid)`), the clear fires only on the cycle AFTER the issue. A TB that de-asserts
   `ready` upon seeing `valid` (on the issue cycle) prevents the consume → the response
   register sticks high forever. **Fix:** keep `ready=1` through the consume posedge
   (sample `valid&&ready` at negedge, advance one posedge, then de-assert).

3. **`b_valid_q`/`r_valid_q` are often 1-deep buffers.** Holding `bready=0`/`rready=0`
   across multiple in-flight host responses overflows the buffer and LOSES earlier
   responses (their retire-slot token is overwritten). Either keep `ready=1` during
   non-blocking stimulus, or test backpressure with ≤1 in-flight response.

4. **Reset the DUT per scenario.** A single `do_reset` at sim start lets slot/FIFO/
   response-register state leak between tests; a stuck `b_valid_q` from one scenario
   pollutes the next. Call `do_reset; wait_init_done;` at each scenario's start.

5. **Concurrent SVAs that sample a tag at the response cycle mis-fire** when the
   response register is held across cycles while the source tag advances. Prefer a
   scoreboard monitor that samples the source at the ISSUE cycle (or a pre-clear
   1-cycle-delayed snapshot) over a concurrent `assert property` keyed on the held
   response.

## How to apply
- In Verilator `--timing` AXI TBs: drive all DUT inputs from `@(negedge clk)`; detect
  handshakes via internal flops exposed through `--public-flat-rw` (FIFO occupancy,
  valid-bit arrays), never via `posedge;#1;ready` port sampling.
- Keep response `ready` asserted through the consume cycle; never backpressure a
  1-deep response buffer across multiple in-flight transactions.
- Reset the DUT per scenario; gate witnesses on the ISSUE-cycle source value.
