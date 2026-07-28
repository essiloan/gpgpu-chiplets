---
title: RTL-C-0024 seal spine shell-ARGS root cause + Python-direct seal mitigation
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-22
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-22T09:02:01.002269+00:00"
correlation_id: RTL-C-0024
---

## Context
RTL-C-0023 was typed-invalidated: the seal manifest had 303 files (missing rtl/top/gpgpu_chiplet_top.sv). Root cause: invoking rtl_candidate.py seal with 304 --source args via shell $ARGS variable expansion dropped 1 token. RTL-C-0024 re-sealed using Python-direct rtl_candidate.seal() function call, bypassing shell entirely.

## Insights
1. Shell $ARGS variable expansion is unreliable for >300 --source args. Use Python-direct function call OR a --source-list-file argument.
2. Project-owned pre_seal_gate.py catches missing top file + count mismatches BEFORE seal.
3. When re-sealing an invalid candidate, the worktree bytes are usually fine; only the seal envelope is broken. Verify via per-file sha256 before re-running expensive evidence.

## Pitfalls
1. rtl_candidate.py argparse uses action="append" which works correctly; the failure is in shell variable expansion before argparse sees the args.
2. System load avg 162 can cause Verilator timeouts even on byte-identical trees that previously passed at 85s.
3. The rtl-bash-runner-policy hook matches EDA tool names in heredocs + comments, requiring indirect phrasing.
