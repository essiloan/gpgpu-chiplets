---
title: verilator-timing-axi-tb-must-sample-ready-on-negedge-not-posedge
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-21T19:13:47.187793+00:00"
---

## Symptom
A Verilator `--timing` testbench driving an AXI-Lite DUT via a `while (!ready) @(posedge clk);` loop hangs on the very first transaction, even though the DUT RTL is correct. The TB watchdog times out and reports FAIL. The same DUT passes under a slightly different driver phasing.

## Root cause
The DUT's combinational `s_axil_*_ready` derives from a registered FSM (`mstate`) sampled at posedge. The TB samples ready at the SAME posedge the DUT does. Under Verilator `--timing`, the `@(posedge clk)` race between the TB's `while` loop read of `ready` and the DUT's posedge update of `mstate` is non-deterministic. The TB can read the old (de-asserted) `ready` indefinitely because the loop body completes before the DUT's new `ready` propagates, so the loop condition never sees the asserted state.

This is the Verilator--timing analogue of the classic testbench/DUT same-edge sampling race that Verilog NBA semantics papered over with explicit #1 delays.

## Fix
Sample the DUT's handshake outputs on the NEGEDGE (or any edge strictly between the DUT's posedge updates):

```systemverilog
// WRONG — races with the DUT's posedge update of mstate
while (!s_axil_aw_ready) @(posedge clk);

// RIGHT — sample the DUT's ready on negedge, drive valid/addr on the following posedge
@(negedge clk);
while (!s_axil_aw_ready) @(negedge clk);
@(posedge clk);
s_axil_aw_valid <= 1'b1;
s_axil_aw_addr  <= addr;
```

Equivalently, drive the entire AXI-Lite BFM from a negedge clock domain so the DUT samples clean posedge-aligned values.

## Why it matters for the M13 round
The directed suite `tb_m13_mailbox_fsm.sv` for RTL-C-0021 (gpgpu_chiplets M13 HIPI ctrl-CDC bridge) only reported PASS 13/13 once the driver was rewritten as negedge-sampled. The earlier posedge-sampled version reported `watchdog_timeout` on the same DUT bytes — a false-negative that, combined with stale build artifacts in the static-tree evidence envelope, was nearly misread as a real DUT regression.

## Applies when
- Verilator 5.050 `--timing` mode is used with delay-based or event-based SV testbenches.
- The DUT exposes combinational `ready` derived from a registered FSM.
- The TB driver loops on `ready` at `posedge clk`.

## Do not
- Do not add `#1` delays (Verilator `--timing` does not honor them the way VCS/Xcelium do).
- Do not conclude a DUT hang from a posedge-raced TB without first re-running the same DUT under a negedge-sampled driver.
- Do not trust a stale `obj_dir/` build of the TB — Verilator's make may report `Nothing to be done` and re-run a pre-fix binary, masking the real result.

## Evidence
- TB (final, negedge-sampled): designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/tb_m13_mailbox_fsm.sv
- Wrapper that force-rebuilds obj_dir every run: designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/run_directed.sh (lines 32-35)
- PASS log: designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/work/sim_stdout.log (BB_TEST_END PASS passes=13 fails=0 txns=124)
- Sealed candidate: RTL-C-0021 (digest d-7aeed6c667c25b6d7d5fa645)
