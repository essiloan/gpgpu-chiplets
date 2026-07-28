---
title: Stale normalized formal files inherit across runs — re-bind canonical sha on every candidate
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-24
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-24T17:19:52.416674+00:00"
---

# Stale normalized formal files inherit across runs — re-bind canonical sha on every candidate

## Context
- Stage: verification (RTL-C-0031 release audit, run-1784907886)
- Design: gpgpu_chiplets
- Source artifact: designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json

## What happened
The LAUNCH_GATE formal partition was falsified against an M08 normalized model whose
bytes were inherited from the RTL-C-0030 run (paths still referenced
`rtl/candidates/RTL-C-0030/...`). The CEX reported under RTL-C-0031 was therefore
meaningless for the C31 candidate — it was a counter-example to a *predecessor's*
RTL bytes, not the active bytes. The fan-in set-level validator did not catch this
because the partition name was still "present" (it only checks names, not the sha
binding of the underlying normalized source).

## Why it matters
- A falsified partition from stale bytes can either mask a real defect on the
  current candidate (CEX happens to not reproduce) or manufacture a false
  blocker (CEX does not exist on the current bytes). Both are release-audit
  poison.
- The candidate identity is only meaningful if **every** artifact that feeds a
  partition is re-bound to the canonical candidate sha, including normalized /
  pre-processed / rendered files.

## The rule
When a fix is applied on top of an already-validated candidate, treat **all**
prior normalized / rendered / pre-processed formal and coverage artifacts as
stale. Re-bind them to the canonical candidate sha before re-running any
partition. Do not trust a partition-level "present" verdict in fan-in — re-check
the source sha of every normalized input.

## Reproduction / detection
- `find <run>/formal -name '*.sv' -o -name '*.v' | xargs grep -l 'RTL-C-[0-9]*'`
  (any reference to a different candidate_id inside a normalized file is a stale
  file).
- For each formal partition, assert the normalized file sha matches the
  canonical candidate's source_set digest.

## Minimum-fix surface (for the harness)
- assemble_verification_stage_report.py and the formal stage emitter should
  record a `normalized_source_sha` per partition and the fan-in should reject
  any partition whose normalized_source_sha does not match the active candidate.
- A pre-partition hook should diff the candidate's source manifest against the
  normalized file paths and fail-closed on stale references.

## Source
- designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json
- designs/gpgpu_chiplets/verification/runs/run-1784907886/release/release_decision.json (VB-003)
