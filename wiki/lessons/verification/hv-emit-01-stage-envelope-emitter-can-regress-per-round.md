---
title: hv-emit-01-stage-envelope-emitter-can-regress-per-round
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784907886/release/release_decision.json"
source_quality: internal-derived
last_verified: 2026-07-24
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-24T17:15:08.210463+00:00"
---

# HV-EMIT-01 stage-envelope emitter can regress per-round — release worker must refuse to hand-assemble

## Symptom
Round run-1784907886 reached the release worker with the dynamic + formal stage envelopes NEVER EMITTED: `regression/verif_dynamic_report.json` and `formal/verif_formal_report.json` were both absent, while the per-WP and per-partition raw evidence was present. The predecessor rounds (run-1784833792, run-1784662084) emitted both envelopes via `assemble_verification_stage_report.py`. So the deterministic spine contract held in some rounds and silently regressed in this one.

## Pitfall
When the spine flow-join builder (`build_release_flow_join.py`) refuses with FileNotFoundError on a missing required stage report, the temptation is for the release worker to hand-assemble the missing envelope from the per-WP evidence to "unblock" the round. This is FORBIDDEN by DETERMINISTIC_RELEASE and would defeat the candidate-binding + evidence-grade guarantees the emitter enforces. The correct response is a typed `BLOCKED_TOOL` blocker naming the missing artifact path and the §10.4/§10.5 worker that did not emit it.

## Pattern
- Release worker runs `build_release_flow_join.py` first. If it raises, that is itself a typed blocker; the worker does NOT fabricate a joined flow dict.
- The blocker names: (a) the missing required stage report path(s), (b) the worker stage that owns the emitter, (c) a predecessor round that did emit it (proof of regression, not a missing feature).
- The round is `blocked` regardless of other findings — but the release worker STILL records every other independent disqualification (coverage, waiver, candidate binding, RTL_BUG) so the next round has the full typed-blocker list to address.

## Detection
- Compare the current round's `regression/` and `formal/` dirs against the predecessor's; the absence of `verif_<stage>_report.json` is the signature.
- Run `build_release_flow_join.py` and capture RC + the FileNotFoundError line as blocker refs.

## Source
- run-1784907886 (RTL-C-0031 verification round, gpgpu_chiplets) — HV-EMIT-01 emitter regression; spine flow-join RC=1; release worker refused to hand-assemble.
