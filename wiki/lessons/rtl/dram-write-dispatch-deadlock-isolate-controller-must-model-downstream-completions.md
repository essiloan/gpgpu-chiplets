---
title: "DRAM AXI write-dispatch deadlock: isolate-controller TB must model downstream tagged completions; advance cmd tag at dispatch not accept"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl/candidates/RTL-C-0016/manifest.json"
source_quality: internal-derived
last_verified: 2026-07-18
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-18T22:15:00+00:00"
---

## Context
gpgpu_chiplets M14 `dram_stack_controller` went through five failed fix candidates
(RTL-C-0009 → RTL-C-0015) for an AXI write-path slot-leak / `awready` deadlock. Two
reusable defects survived multiple rounds because the directed TB hid them.

## Defect 1 — a single register carrying two roles with different lifetimes
`aw_pend_q` was used BOTH as "AW accepted, awaiting slot alloc" (cleared at allocation)
AND implicitly as "write data pending for dispatch" (the write-demand TSV branch gated on
`aw_pend_q && w_valid_q`). Because allocation fires before W data arrives, the dispatch
branch was unreachable for writes. Reads survived only because AR metadata is available at
the alloc cycle (alloc + dispatch fire the same cycle via NBA), while W data is not.

**Fix shape (RTL-C-0016):** give each accepted write its OWN per-slot write ownership
(`txn_wdata/wstrb/wready/disp`) and a bounded AW-order FIFO for W↔AW association (W carries
no ID). Dispatch from a per-slot `wready && !disp` selector — NEVER from the AW-accept
register. Rule: a handshake/register that clears at one pipeline stage must not gate logic
at a later stage.

## Defect 2 — isolate-controller TB that omits the downstream's tagged completions
A directed TB that drives ONLY the AXI side and leaves `tsv_rvalid=0` can never observe a
B/R retire (the controller does not self-generate completions). Such a TB false-fails EVEN
CORRECT RTL, and — combined with a TB-side occupancy counter computed from port-cycle
proxies (`bvalid&&bready` edges) — produced a full false-positive 13/13 PASS that masked
the deadlock for two verification rounds (the proxy undercounted when `b_valid` oscillated
on autonomous refresh/scrub traffic).

**Fix shape:** the directed TB must model the downstream responder (capture each accepted
TSV WRITE/READ command's tag, drive `tsv_rvalid`+`tsv_rtag` after the latency). Observe
REAL in-DUT state via `--public-flat-rw` (`txn_valid_q[]`, dispatch/retire flops), never
port-cycle proxies, on a DUT with autonomous traffic.

## Defect 3 — tag advances at accept, not dispatch
Incrementing `tag_q` on `tsv_cmd_valid_q && tsv_cmd_ready` (accept) let two back-to-back
dispatches (≥2 commands pending, M15 ready each cycle) read the SAME `tag_q` → same
`lat[tag[5:0]]` index → the second overwrote the first's `lat_slot_q` → only one
completion issued (mixed read/write leak). Advance `tag_q` at DISPATCH time (a
combinational `cmd_dispatching` flag mirroring the dispatch priority).

## How to apply
- When a controller-under-test has a tagged completion handshake, the directed TB MUST
  model the downstream's responses — otherwise retire paths are untestable in isolation.
- A register cleared at an early pipeline stage must not gate a later stage; use per-slot
  state + an order FIFO for ID-less channels (AXI W).
- Per-command tags must be consumed at DISPATCH, not accept, to stay unique under
  back-to-back issue.
- Prefer `--public-flat-rw` in-DUT observation over port-cycle proxy counters whenever the
  DUT has autonomous/background traffic that toggles the observed ports.
