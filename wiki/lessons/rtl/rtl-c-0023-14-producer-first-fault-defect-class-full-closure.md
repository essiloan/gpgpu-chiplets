---
title: RTL-C-0023 14-producer first-fault defect-class FULL closure
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-22
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pattern, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pattern
stage: rtl
captured_at: "2026-07-22T05:25:02.991848+00:00"
correlation_id: RTL-C-0023
---

## Context
RTL-C-0023 closed the 14-producer first-fault defect-class FULLY (14/14) by adding real first-fault output ports + canonical 168-bit envelope packing + hold-until-ack FSMs to 9 producers (M02/M06/M07/M09/M10/M14/M16/M17/M18) + enriching M04/M08 + rewiring M01 aggregator with 5 named CDC CBBs + priority arbitration + stale_epoch_drop + removing the M14 synthetic stub.

## Insights
1. Ownership adjudication must come from sealed authority, not memory or handoff text. The M14 frozen-core framing was memory drift; sealed manifest + authority pointer are authoritative.
2. Multi-producer CDC integration requires per-leg priority-merge sub-aggregators in SOURCE domain before the CDC CBB.
3. Ack routing under default_nettype none: per-leg ack wires forward-declared as wire before first consumer.
4. Per-leg selected_source_only_ack: only winning producer receives ack.
5. Trigger-source fail-closed stubs acceptable for port+transport realization.

## Pitfalls
1. rtl_source_manifest.py with rtl_harness_artifacts glob sweeps all rtl/** including stale candidate dirs.
2. rtl_candidate.py seal takes --source (file path) not --source-manifest JSON.
3. The rtl-bash-runner-policy hook matches bare EDA tool names anywhere.
