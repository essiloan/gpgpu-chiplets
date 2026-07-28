---
title: stale-evidence-inherited-across-candidate-rounds-rebind-sha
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
captured_at: "2026-07-24T17:15:05.210195+00:00"
---

# Stale evidence inherited across candidate rounds — re-bind sha on every candidate

## Symptom
A verification round bound to RTL-C-0031 silently inherited `package_evidence.json` files from the predecessor RTL-C-0030 round (and one from a third run). The envelope (`verif_test_package_report.json`) was re-stamped to claim the new candidate, but the underlying evidence file kept the old `rtl_candidate_id`, `run_tag`, and `rtl_candidate_digest`. The release worker's independent re-computation caught the contradiction only because it compared BOTH files per WP, not just the envelope.

## Pitfall
The stage envelope (`verif_test_package_report.json`) is the spine-aggregated rollup, but it is NOT sufficient evidence of candidate binding on its own. The per-WP `package_evidence.json` (raw evidence file emitted by the test-package worker) carries the authoritative candidate digest. When a worker re-runs a WP "on the new source" but re-uses an old evidence file (e.g. coverage.dat, package_evidence.json), the envelope can lie about its candidate binding. Always re-bind every evidence file's sha + candidate_id on every candidate, and the release worker must compare envelope-binding vs evidence-binding per WP.

## Also applies
Waiver ledgers: an externally-approved coverage exclusion (`EXC-FROZEN-GPGPU-CORE`) issued against RTL-C-0012 was still being cited in coverage_metric_ledger.json exclusion_ids four candidates later. The external ledger is candidate-bound — a waiver does NOT propagate across successors. Re-authorize (fresh externally-approved, candidate-bound entry) or re-state metrics without the exclusion.

## Detection
- Release worker re-computes both `package_evidence.json:rtl_candidate_id` and `verif_test_package_report.json:candidate.rtl_candidate_id` per WP and flags mismatch.
- `waiver_validator.py --candidate-id <ACTIVE>` is run on the EXTERNAL ledger; a report-internal `authorized: true` flag is ignored.
- Any predecessor-run `run_tag` or stale digest in an evidence file = CANDIDATE_MISMATCH typed blocker; never silently reuse.

## Source
- run-1784907886 (RTL-C-0031 verification round, gpgpu_chiplets) — release audit caught 4 stale/mixed WP evidence bindings + 1 unauthorized waiver.
