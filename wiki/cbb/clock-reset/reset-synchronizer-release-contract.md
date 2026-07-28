---
title: Reset Synchronizer Release Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/clock-reset/reset-synchronizer-release-contract.md"
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "url:https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/reset, concept/cdc]
confidence: high
name: reset-synchronizer
version: 0.1.0
---

# Reset Synchronizer Release Contract

## Overview

`reset-synchronizer` is the CBB for asserting reset asynchronously but releasing reset synchronously inside a destination clock domain. Its purpose is to prevent local flops from leaving reset on different clock edges or from observing a metastable reset release.

This CBB is not a reset controller. It does not decide reset ordering, power-good policy, debug halt behavior, or transaction drain. It only converts an incoming reset request into a clean destination-domain reset release.

## Interface

| name | direction | width | description |
|---|---|---:|---|
| clk_i | input | 1 | Destination clock. |
| rst_async_ni | input | 1 | Active-low reset request that may assert asynchronously. |
| scan_rst_ni | input | 1 | Optional scan/test reset override. Tie through DFT plan if unused. |
| rst_sync_ni | output | 1 | Active-low reset released synchronously to `clk_i`. |

## Parameters

| name | default | description |
|---|---:|---|
| Stages | 2 | Number of release synchronizer stages. Minimum 2. |
| ResetValue | 0 | Reset value of internal chain. |
| TestBypass | 0 | Allows controlled DFT bypass only when approved by scan methodology. |

## Behavioral Contract

- Assertion of `rst_sync_ni` low may be asynchronous and must dominate all other behavior.
- Deassertion of `rst_sync_ni` must occur only on `clk_i` edges after `Stages` stable cycles.
- Internal synchronizer flops must be preserved and recognized as synchronizer flops.
- No functional data signal may be sampled before the local reset release cycle defined by this CBB.
- If `clk_i` is stopped, reset release must not complete until the clock resumes and the chain shifts.

## Required RTL Shape

```systemverilog
(* async_reg = "true" *) logic [Stages-1:0] rst_sync_q;

always_ff @(posedge clk_i or negedge rst_async_ni) begin
  if (!rst_async_ni) begin
    rst_sync_q <= '0;
  end else begin
    rst_sync_q <= {rst_sync_q[Stages-2:0], 1'b1};
  end
end

assign rst_sync_ni = rst_sync_q[Stages-1];
```

Exact attribute spelling may differ by flow. The contract is preservation and CDC/RDC recognition, not a specific vendor string.

## Reset-Domain Rules

- One reset synchronizer instance must belong to exactly one destination clock domain.
- Do not fan out a synchronized reset into unrelated clocks.
- Do not use data-path synchronizers for reset release.
- Do not gate `clk_i` off permanently while expecting reset release.
- A reset release crossing between domains is an RDC problem and must be reviewed separately.

## GPGPU Chiplet Guidance

Use one reset synchronizer per wrapper/control domain: `clk_sys`, optional HIPI link clock, optional GPGPU wrapper clock, and optional DRAM VIP wrapper clock. The frozen GPGPU and DRAM cores should receive resets through wrapper-level reset ports without changing their internal reset strategy.

## Verification Requirements

| check | method |
|---|---|
| asynchronous assertion forces output reset low | simulation and assertion |
| release occurs only on `clk_i` edge | assertion |
| release latency equals `Stages` cycles | directed test |
| no X after reset release | X-prop or reset test |
| reset is not shared across clock domains | RDC structural check |

Example release assertion:

```systemverilog
assert property (@(posedge clk_i)
  $rose(rst_sync_ni) |-> rst_async_ni);
```

## Common Pitfalls

- Using a plain 2FF data synchronizer and calling the output reset without asynchronous assertion semantics.
- Resetting only the first stage and leaving later stages uninitialized.
- Driving one synchronized reset into two clocks.
- Treating reset deassertion as a software-visible event without defining the stabilization window.

## Reuse Tag

Set `mas.modules[i].reuse = "reset-synchronizer"`.
