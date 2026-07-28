---
title: "threshold-vs-reachability counter-bug class: deadline param must exceed bring-up latency"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-16
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pattern, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pattern
stage: verification
captured_at: "2026-07-16T07:58:49.946262+00:00"
---

# Pattern: threshold-vs-reachability counter-bug class

## Summary
A recurring design defect where a countdown/counter parameter is set to a value that
cannot be reached given the latency of the guarded operation. The result is a deadlock
(counter saturates before the state machine can act on it) or a liveness violation.

## Canonical instance (this run)
`REFRESH_DEADLINE = 3900` (the parameter governing when a refresh is overdue) vs.
DRAM init threshold `4094` cycles (the latency to reach READY). Since 3900 < 4094,
the refresh_overdue flag fires during INIT before the controller reaches READY,
causing the controller to enter BS_FAILED immediately. OP_REFRESH is unreachable from
INIT, so the deadlock is permanent.

## General form
```
count[N:0] == THRESHOLD  (or count > DEADLINE)
```
where `THRESHOLD` / `DEADLINE` is reachable by counter rollover or saturation
BEFORE the guarded event occurs.

## Check rule
For every `count == THRESHOLD` guard or deadline parameter in RTL:
1. Confirm `DEADLINE > max_bring_up_latency` for the guarded state machine
2. Prefer `count >= THRESHOLD` over `count == THRESHOLD` to survive saturation
3. Gate the countdown so it only runs in states where the deadline is relevant
   (e.g., do not run REFRESH countdown during INIT)
4. Write a `cover property` that the relevant state is reachable, and a
   `assume property` that count saturates — then prove the guard fires correctly.

## Related memory rules
- Memory: gpgpu M13/M16 drain counter dead (epoch_drain_count_q[4:0]==32 bug,
  same family — widened to [5:0]+`>=6'd32` fix in C3F)
- Memory: dont-dismiss-failing-assertions-as-tb-timing

## Evidence
- F-WP-DRAM-INIT-DEADLOCK: designs/gpgpu_chiplets/verification/runs/run-1784175968/
  regression/verif_dynamic_report.json (job-dram-sim rc=1)
- rtl_candidate_id: RTL-C-0008 / verif_candidate_id: VER-C-7B25057F1306

## Recommendation
Add a threshold-vs-reachability audit to every RTL review checklist. Static assertion
(SVA `assume` + `cover`) is the lightweight fix that catches this before simulation.
