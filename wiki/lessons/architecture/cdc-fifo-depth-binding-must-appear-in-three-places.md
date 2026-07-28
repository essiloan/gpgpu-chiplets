---
title: CDC FIFO depth binding must appear in three places
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/mas/mas.json"
source_quality: internal-derived
last_verified: 2026-07-11
flow_stages: [architecture]
topic_tags: [area/digital-ic-design, kind/pattern, stage/architecture]
confidence: high
design: gpgpu_chiplets
kind: pattern
stage: architecture
captured_at: "2026-07-11T12:37:51.335633+00:00"
---

# CDC FIFO depth binding must appear in 3 places

## When
A CDC FIFO depth is recomputed against a worst-case backpressure budget (example: DRAM row-miss 48c + write turnaround 4c + arbiter 6c + Gray-sync 2c + safety 4c → depth 64, single-beat GPGPU path; outstanding×beats dominates for multi-beat HIPI bulk).

## The binding
The recomputed depth MUST be written consistently in ALL THREE of:
1. `arch_spec/SYS/clock_reset_crossing_matrix.yaml` — the CDC-## entry `depth_entries` + `latency_budget.recomputed_depth` + a per-channel proof (AW/W/B/AR/R) whose arithmetic yields that depth.
2. `arch_spec/SYS/wide_datapath_pipeline_budget.yaml` — the matching WPB-## boundary `depth_entries`.
3. `mas/mas.json` — `path_exceptions[WPB-##].depth_entries` AND `modules[M##].depth_entries` AND `modules[M##].cbb.parameters.DEPTH` (the field bb-rtl-coder instantiates).

## Why
bb-rtl-coder reads `mas.json::modules[].cbb.parameters.DEPTH` to instantiate the FIFO. If mas.json carries the old depth (e.g., 16) while arch_spec carries 64, RTL instantiates the wrong FIFO and the backpressure defect that motivated the recompute silently returns. The architect sub-agent has NO Bash, so it cannot diff these three locations — the binding must be enforced by convention and re-checked by the main agent at the gate.

## How to apply
After any CDC depth recompute: grep all three locations for the depth value and the WPB/CDC id; treat any mismatch as a G2/G3 blocking defect. Prove depth per AXI channel (AW/W/B/AR/R), distinguishing single-beat vs multi-beat burst traffic (outstanding×beats dominates multi-beat; the dst_stall window dominates single-beat). Encode the final depth in `mas.json` module `cbb.parameters.DEPTH`, not only in prose.

## Source
designs/gpgpu_chiplets — CDC-02 (clk_gpgpu↔clk_mem) 16→64 and CDC-03 (clk_hipi↔clk_mem) 8→64, recomputed vs the 48-cycle DRAM row-miss budget; bound across clock_reset_crossing_matrix.yaml CDC-02/03 + wide_datapath_pipeline_budget.yaml WPB-02/04 + mas.json modules M09/M12 + path_exceptions WPB-02/04.
