---
title: 2ff-sync
type: cbb-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/sync/2ff-sync.md"
  - "url:https://docs.altera.com/r/docs/683323/18.1/intel-quartus-prime-standard-edition-user-guide-design-recommendations/metastability-analysis-in-the-intel-quartus-prime-software"
  - "url:https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/cdc, concept/metastability]
confidence: medium
name: 2ff-sync
content_hash: PLACEHOLDER_HASH
version: 0.1.0
---

# 2FF Synchronizer (Two Flip-Flop Synchronizer)

## Overview

The 2FF synchronizer is the default CBB for a **single-bit level signal** crossing from an asynchronous or unrelated source domain into a destination clock domain. It samples the signal with two cascaded destination-domain flops so the second flop is less likely to observe a metastable output from the first flop.

This block is not a general CDC solution. It is a small primitive used only when the signal can remain stable long enough to be sampled, the destination logic can tolerate two or more destination cycles of latency, and no multi-bit correlation is required.

## Source Anchors

| source | classification | relevance |
|---|---|---|
| Intel Quartus metastability analysis documentation | vendor primary | Describes synchronizer chains, MTBF-oriented reasoning, and common two/three-register practice. |
| AMD Vivado `ASYNC_REG` property documentation | vendor primary | Defines tool intent annotation for synchronizing registers and preservation through the flow. |
| OpenTitan hardware primitives documentation | open silicon project | Shows primitive-library treatment for technology-independent and technology-dependent reusable blocks such as synchronizers. |

## Interface

| name | direction | width | description |
|------|-----------|-------|-------------|
| clk_dst | input | 1 | Destination clock |
| rst_ni | input | 1 | Destination-domain reset, active low |
| d_async | input | 1 | Source-domain signal (free-running) |
| q_sync | output | 1 | Synchronized signal in dst domain (2 cycles latency) |

## Parameters

| name | default | description |
|---|---:|---|
| ResetValue | 0 | Reset value driven into all synchronizer stages. |
| Stages | 2 | Minimum 2. Use 3 only when MTBF, frequency, or implementation guidance requires extra resolution time. |

## Required RTL Shape

```systemverilog
(* async_reg = "true" *) logic [Stages-1:0] sync_q;

always_ff @(posedge clk_dst or negedge rst_ni) begin
  if (!rst_ni) begin
    sync_q <= {Stages{ResetValue}};
  end else begin
    sync_q <= {sync_q[Stages-2:0], d_async};
  end
end

assign q_sync = sync_q[Stages-1];
```

For ASIC flows, the exact attribute spelling is tool- and library-dependent. The design contract is that the flops are marked as a CDC synchronizer chain and are not retimed, merged, converted to shift-register memory, or optimized through in a way that destroys the chain.

## Behavioral Contract

- `q_sync` may change only on `clk_dst`.
- `q_sync` latency is `Stages` destination cycles for a stable input level.
- The source must not rely on the synchronizer capturing a pulse shorter than the destination sampling opportunity.
- The destination must treat `q_sync` as a synchronized **level**, not as an exactly-once event.
- The block must not include combinational logic between synchronizer stages.

## When to Use

- Static or slowly changing one-bit mode, enable, error, interrupt, or status level.
- Configuration bits that change only while the destination block is idle or after a protocol fence.
- As one component inside a higher-level CDC CBB such as a pulse synchronizer, handshake synchronizer, or asynchronous FIFO pointer synchronizer.

## When Not to Use

- Multi-bit data, encoded state, one-hot buses, counters, or sideband vectors.
- Single-cycle pulses unless converted to a level/toggle protocol first.
- Reset deassertion sequencing; use a reset synchronizer CBB so reset assertion/deassertion semantics are explicit.
- Ready/valid, credit, request/ack, full/empty, or queue ownership protocols by themselves.
- Any path that can reconverge with another independently synchronized copy of the same source event.

## Timing and Physical Constraints

- Mark the launch-to-first-stage CDC path as asynchronous or false-path according to the project SDC policy.
- Keep stage-to-stage timing constrained and physically close; do not false-path between stages unless the CDC tool/library methodology explicitly requires it.
- Do not allow retiming across synchronizer stages.
- Do not allow scan replacement or clock gating insertion to break the destination-domain chain.
- For ASAP7/no-tapeout harness use, record the synchronizer instance name and clock pair in the CDC waiver/intent file rather than relying on ad hoc pattern matching only.

## Verification Requirements

| check | method |
|---|---|
| Chain has at least two destination flops and no logic between stages | lint or structural CDC |
| Source is single bit and does not reconverge unsafely | CDC analysis |
| Destination logic tolerates latency | directed test or assertion at consumer |
| Pulse-like use is absent | review, assertion, or CDC rule |
| Reset behavior is deterministic | reset test and X-prop simulation |

Example consumer-side assertion:

```systemverilog
assert property (@(posedge clk_dst) disable iff (!rst_ni) !$isunknown(q_sync));
```

## GPGPU Chiplet Guidance

Use this CBB for single-bit wrapper status crossing into the CSR/debug shell, HIPI sideband mode bits entering the AXI/control domain, and static bring-up straps. Do not use it for GPGPU memory requests, AXI channels, command queue descriptors, interrupt event pulses, or multi-bit fault syndromes.

## Reuse Tag

Set `mas.modules[i].reuse = "2ff-sync"` in MAS.
