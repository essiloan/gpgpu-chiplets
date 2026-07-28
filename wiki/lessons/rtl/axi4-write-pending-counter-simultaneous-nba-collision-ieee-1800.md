---
title: "AXI4 write-pending counter: simultaneous NBA collision (IEEE 1800-2012 sec4.9.3)"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-17
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-17T16:22:04.041835+00:00"
---

## Context
During DRAM M14 dram_stack_controller RTL fix round (gpgpu_chiplets, iterations 1-3), a write-pending
counter (wr_pending_count_q) was added to enforce the AXI4 8W-depth contract (arch_spec §10 RVB-01).

## Defect
The initial implementation (RTL-C-0011) placed two separate always_ff NBA assignments to
wr_pending_count_q at independent program points inside the same always process:
- Assignment A: increment, guarded by the AW-accept condition
- Assignment B: decrement, guarded by the B-channel completion condition

When both conditions were true simultaneously (simultaneous AW-accept and B-completion), both NBAs
scheduled in the same delta step. Per IEEE 1800-2012 §4.9.3, the LAST scheduled NBA to the same
variable wins. Since B-completion (decrement) appeared last in program order, the counter took net -1
instead of net 0, permanently undercounting inflight write contexts.

## Fix Pattern
Factor the event-detection conditions out of the always_ff into a combinational always_comb block,
producing named signals (alloc_wr_this_cycle, free_wr_this_cycle). Then use a single if-else-if
chain in the always_ff, which by construction can only fire one branch per clock edge:

```systemverilog
always_comb begin : wr_count_comb
    alloc_wr_this_cycle = <AW-accept condition>;
    free_wr_this_cycle  = <B-complete condition>;
end

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) wr_pending_count_q <= 0;
    else if (alloc && !free) begin
        if (wr_pending_count_q < CAP) wr_pending_count_q <= wr_pending_count_q + 1;
    end else if (!alloc && free) begin
        if (wr_pending_count_q > 0) wr_pending_count_q <= wr_pending_count_q - 1;
    end
    // simultaneous: no NBA (correct net 0); neither: no NBA
end
```

## Rule
Any counter that tracks a "resource in use" where alloc and free can happen in the same clock cycle
MUST use the single if-else-if pattern with combinational event signals. Two independent always_ff
NBA assignments to the same variable, guarded by non-mutually-exclusive conditions, is a latent
permanent miscount bug (IEEE 1800-2012 §4.9.3).

## Detection
Independent semantic review caught this in RTL-C-0011. Slang and Verilator do not flag simultaneous-NBA
collision as an error — it is legal SV semantics, just counter-intuitive. Static tools are insufficient;
semantic review is required.
