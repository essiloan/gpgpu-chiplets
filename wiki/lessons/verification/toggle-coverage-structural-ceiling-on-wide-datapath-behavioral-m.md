---
title: Toggle coverage structural ceiling on wide-datapath + behavioral-model chiplet
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784211569/coverage/verif_coverage_report.json"
source_quality: internal-derived
last_verified: 2026-07-17
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-17T03:40:30.694703+00:00"
---

## Context
gpgpu_chiplets RTL-C-0009 system coverage could not reach the toggle>=70% target
(measured 28.9% across all 6 WP + E2E), while line (79.5) and branch (69.0) also missed.

## Lesson (reusable)
Toggle coverage on a chiplet with wide frozen datapaths + behavioral models has a
**structural ceiling far below 70%** that no amount of legal stimulus reaches:
- The toggle denominator (here 45,636 pts) is dominated by wide buses (1024-bit AXI wdata/rdata,
  HIPI flit/CRC), multi-entry transaction/latency arrays (txn_id_q/queue_age/lat_op_q), and
  the M15 dram_stack_blackbox — declared "BEHAVIORAL MODEL — not a product DRAM implementation",
  whose internal storage/pipeline arrays are TB scaffolding, not product logic.
- Genuine best-effort stimulus (walking-1/0 input sweeps + re-asserted reset) lifts input-bus
  toggles (proven: CSR 39%->55%) but cannot flip bits of behavioral-model internal arrays or
  fault-only snapshot buses to both edges.

Rules that held:
- Diagnose with `analyze_toggle.py` (group uncovered toggle points by file::signal-root) BEFORE
  claiming infeasible — distinguish stimulus gaps (fixable) from structural (behavioral-model /
  wide-datapath) points.
- Do NOT lower the threshold, waive, coverage_off, or adjust the denominator to pass.
- A behavioral-model toggle exclusion is legitimate ONLY as an explicit user authorization
  recorded in the report — never a silent waiver. If declined, stay verification-blocked with
  precise per-signal residual evidence.
- All functional tests can PASS (checkers green) while coverage targets remain unmet — these are
  separate gates; a package is "passed" on tests, the release is judged on coverage.
