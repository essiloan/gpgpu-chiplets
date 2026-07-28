---
title: "AXI slave B/R response must be a bounded FIFO sized to the outstanding cap, never a 1-deep register; #response-buffer"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv"
  - "local:designs/gpgpu_chiplets/rtl/dram/tb/tb_rtlc0017_response_buffer.cpp"
source_quality: internal-derived
last_verified: 2026-07-20
flow_stages: [rtl, verification]
topic_tags: [area/digital-ic-design, kind/defect, stage/rtl, protocol/axi4]
confidence: high
design: gpgpu_chiplets
kind: defect
stage: rtl
captured_at: "2026-07-20T00:00:00+00:00"
---

## Context
A DRAM-stack AXI4 slave (M14) used a single `b_valid_q`/`b_id_q`/`b_resp_q` register
for the B channel and a single `r_valid_q`/`r_id_q`/`r_data_q` register for R. The
RTL-C-0016 13/13 conservation smoke passed (prompt BREADY/RREADY), so the defect was
invisible until WP-DRAM system verification held BREADY=0 across multiple in-flight
completions.

## Defect
The B/R-issue block was an `if (completion) assert-valid+capture-id/resp/slot; else if
(ready&&valid) clear`. The `if` branch fired on EVERY completion regardless of whether
`valid` was already asserted. So when the host legally held BREADY=0 (AXI4 allows this
— VALID+payload must stay stable until the handshake) and a second in-flight write
completed, the pending B's id/resp/retire-slot were OVERWRITTEN and the first B was
LOST. Its completion was consumed (lat entry cleared), its slot never retired → leak,
or worse the surviving B retired the wrong slot. Transaction conservation broken; the
master could wait forever for a response that was consumed internally.

## Fix (RTL-C-0017)
Replace the 1-deep registers with **bounded response FIFOs**:
- depth = the outstanding cap (B-FIFO depth = wr_pending cap = 8; R-FIFO depth = the
  slot-bounded max outstanding reads = AXI_TXN_SLOTS = 24 when no read cap exists).
- **Credit invariant by construction:** each accepted request reserves exactly one
  FIFO slot (B credit = `wr_pending_count_q` ≤ depth), freed at the handshake. Hence
  `fifo_cnt ≤ outstanding ≤ depth` and the FIFO can NEVER overflow — no extra
  accept/dispatch backpressure beyond the existing outstanding cap is required.
- Each entry carries the originating slot token + AXI BID/RID + BRESP/RRESP (+RDATA).
- Head STABLE while `VALID && !READY`; dequeue ONLY on `VALID && READY`. SVA:
  `BVALID&&!BREADY |=> $stable({BID,BRESP})`.
- Retire clears `txn_valid_q[head.slot]` (unique token). The tag/lat entry is freed at
  completion, so the tag may be reused immediately — the FIFO entry, not the tag, owns
  the retire (preserves tag injectivity under reuse).
- A `(cnt < DEPTH)` gate on the write-only append + count increment is defense-in-depth
  and makes a depth-reduction mutation cleanly observable as peak < expected.

## How to apply
- An AXI slave with multi-outstanding responses MUST size its B/R response buffer to
  the outstanding cap and prove the credit invariant `buffer_occupancy ≤ outstanding
  ≤ depth`. A 1-deep response register is only safe under a sealed single-outstanding
  contract with BREADY/RREADY proved constant-1 — the 8W-cap contract grants no such
  exemption.
- RTL-stage conservation smoke MUST include a sustained-legal-backpressure scenario
  (push N=cap, hold READY=0 until all completions arrive, release, expect exactly N
  responses in completion order). Prompt-READY traffic alone cannot certify response
  buffering.
- Observe via in-DUT FIFO occupancy (`--public-flat-rw`), never a port-difference proxy.
- Negative-mutation-test the buffer: depth-1 (the original bug), overwrite-head,
  early-credit/slot-return, and the symmetric R channel — each must be caught.
