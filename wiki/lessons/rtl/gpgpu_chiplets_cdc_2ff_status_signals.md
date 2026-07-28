---
title: "Multi-bit status signals crossing clock domains require 2-FF synchronizer on a single-bit qualifier"
kind: pitfall
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784195316
date: 2026-07-16
---
# Multi-bit status signals crossing clock domains require 2-FF synchronizer on a single-bit qualifier

## Context
gpgpu_chiplets RTL-C-0008 defect F-COMPUTE-STATUS-CDC (HIGH), found by WP-COMPUTE
verification run VERIF-gpgpu_chiplets-1784175968.
M08 (gpgpu_subsystem_wrapper) sampled gpu_busy directly from the frozen GPU core
(clk_gpgpu domain) into the clk_sys domain with no synchronizer. This produced
metastability on the AWREADY/ARREADY gating logic, causing spurious duplicate-fire
(F-COMPUTE-DUP-FIRE-NO-REJECT) when a doorbell write was accepted while the GPU
was mid-dispatch.

## Root cause
Direct sampling of a CDC signal without synchronization. Because gpu_busy fed
combinational ready logic, a metastable sample caused a second ACK to be issued
before the SLVERR guard was evaluated.

## Rule
Any signal that crosses a clock domain boundary MUST be synchronized before use
in the destination domain. For a single-bit control/status signal, use a 2-FF
synchronizer:

  // Correct: 2-FF synchronizer for gpu_busy (clk_gpgpu → clk_sys)
  logic gpu_busy_s1, gpu_busy_sync;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      gpu_busy_s1   <= 1'b0;
      gpu_busy_sync <= 1'b0;
    end else begin
      gpu_busy_s1   <= gpu_busy_raw;   // raw from clk_gpgpu domain
      gpu_busy_sync <= gpu_busy_s1;
    end
  end

For multi-bit buses (e.g., status codes, addresses), use a qualified handshake
(pulse sync + Gray code) — never sample a multi-bit bus directly across domains.

## Secondary finding
The duplicate-fire defect (F-COMPUTE-DUP-FIRE-NO-REJECT) was a downstream
consequence of the CDC bug: once gpu_busy_sync was correctly stable, the SLVERR
guard fired reliably on the second doorbell, and no duplicate dispatch occurred.
Fixing the CDC root cause also fixed the duplicate-fire symptom.

## Review check
In every module that instantiates a sub-module from a different clock domain:
grep for direct port-to-logic assignments where the source clock differs from
the destination clock. Any such assignment without a _sync/_s1/_s2 pipeline is
a mandatory CDC finding. Formal property P_STATUS_BUSY_READS must verify that
gpu_busy_sync is 2-FF stable before any ready assertion in the sys domain.
