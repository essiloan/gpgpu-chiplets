---
title: "CDC/short-lived-state TB observability race: extend stub hold-time or bounded-poll, do not blame RTL"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-16
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-16T13:51:12.762136+00:00"
---

## Context
Re-verification of RTL-C-0009 (WP-COMPUTE, fixes B/C). The busy-STATUS CDC check and
the duplicate-doorbell-fire SLVERR check both FAILED on the first run, and the naive
reading was "stuck-at-zero busy regression" + "dup fire not rejected" — i.e. RTL defects.

## Root cause
Both were TESTBENCH OBSERVABILITY RACES, not RTL defects. The GPU stub's execution
latency (EXEC_CYCLES=8 clk_gpgpu ≈ 4 clk_sys) made the launch/busy window shorter than
one AXI-Lite read round-trip. A single-snapshot STATUS poll issued at wait_sys(12/20)
always landed AFTER the busy window closed and the launch FSM returned to L_IDLE. The
duplicate fire was likewise issued after the guard (`!gpu_busy_sync[1] && !db_req_vld`)
had already released. The 2nd back-to-back dup caught db_req_vld and correctly returned
SLVERR — the tell that the guard logic was fine and the observation timing was wrong.

## Rule
When verifying a short-lived state that crosses a clock domain (busy through a 2-FF
synchronizer, in-flight flags), the TB must make the state DETERMINISTICALLY OBSERVABLE:
1. Extend the stub/DUT-driver hold time so the state persists clearly longer than the
   observation path's own latency (here: EXEC_CYCLES 8 → 128; busy window ≫ AXI read RTT).
2. Poll with a BOUNDED LOOP that early-exits on first observation, and record the MAX
   observed value across the window — never a single snapshot at a guessed instant.
3. Issue the "while-busy" stimulus (dup fire) inside the now-guaranteed window.

## Anti-pattern (the trap)
Do NOT relabel the failing check as PASS to make it green, and do NOT immediately blame
the RTL. Prove which it is by making the state observable with a long, deterministic
window and re-running. Only if the state STILL mis-behaves under a guaranteed-observable
window is it a real RTL defect. Extending a TB stub's latency is a legitimate
observability fix; it does not mask RTL behavior.

## Evidence
Second run (EXEC_CYCLES=128, bounded polling): C_BUSY_NONZERO PASS (busy=1 observed),
B_DUP_FIRE_SLVERR PASS (BRESP=0x2 while gpu_busy_sync[1]=1), 11/11 checks, 0 RTL defects.
CDC-sim proves 2-FF PROTOCOL only — metastability/STA closure remains a downstream obligation.
