---
title: toggle-handshake CDC mailbox that flips only once is a permanent one-shot
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-21T15:01:35.136996+00:00"
---

# A toggle-handshake CDC mailbox that flips only once is a permanent one-shot

## Context
gpgpu_chiplets M13 HIPI ctrl-CDC bridge (`rtl/ctrl/hipi_ctrl_cdc_bridge.sv`), RTL-C-0020,
verification run-1784633805, Lane A adjudication.

## Symptom
The AXI-Lite control plane delivered exactly ONE transaction after reset, then hung permanently from
the 2nd transaction. Dynamic sim showed the destination valid pulse firing exactly once.

## Root cause
The inline `cbb_req_ack_sync` toggle-handshake source arm guarded the flip with
`src_valid && !toggle_src` and did `toggle_src <= ~toggle_src;`. Because the guard requires
`toggle_src==0`, the signal transitions `0 -> 1` exactly once and can never return to 0. The
destination edge-detector (`dst_valid = (sync[N-1] != prev)`) therefore fires exactly once → the
req/rsp mailboxes are one-shot.

## Rule
A toggle-handshake CDC mailbox must flip on EVERY accepted transaction — i.e. the source toggles when
the previous round-trip has been acknowledged (`src_valid && toggle_src == src_ack_synced`), never
gated on a fixed level like `!toggle_src`. A `!toggle`/`==0` guard on a toggle flip is a permanent
one-shot bug. Each transaction must produce a fresh destination edge.

## Related
Companion defect in the same module: an FSM `INFLIGHT` state with no explicit normal-completion
transition (only a drain-timeout exit) serializes/hangs normal traffic — when a `rsp_received` signal
is already computed but never used to advance the FSM, wire it to the IDLE transition.

## Detection
A single-write-then-read AXI-Lite stimulus is enough to expose both. Watch the destination valid pulse
count and the FSM state trace, not just the first-transaction result.
