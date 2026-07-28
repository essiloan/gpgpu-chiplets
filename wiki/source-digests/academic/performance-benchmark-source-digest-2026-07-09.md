---
title: Performance Benchmark Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: performance modeling, roofline, MLPerf, TinyStories workload context
source_links:
  - "https://dl.acm.org/doi/10.1145/1498765.1498785"
  - "https://crd.lbl.gov/assets/pubs_presos/parlab08-roofline.pdf"
  - "https://mlcommons.org/benchmarks/inference/"
  - "https://arxiv.org/abs/1911.02549"
  - "https://arxiv.org/abs/2305.07759"
  - "local:/home/s8/Babel/wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [idea, architecture, verification]
topic_tags: [area/computer-architecture, concept/performance-model, concept/benchmark]
confidence: high
---

# Performance Benchmark Source Digest

## Purpose

This digest identifies performance-model and benchmark sources suitable for architecture discussions. These sources help define metrics, workloads, baselines, and reporting discipline; they do not prove Babel RTL performance.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| Roofline model paper/materials | Operational intensity, bandwidth/compute roof thinking, bottleneck framing | Requires local workload counts, memory bandwidth assumptions, and implementation data. |
| MLPerf Inference | Benchmark reporting discipline and industry workload framing | MLPerf results are not Babel results unless a compliant run exists. |
| TinyStories paper | Small-language-model workload context for lightweight inference experiments | Workload relevance must be justified against project goals. |
| Local TinyStories/Roofline note | Babel-specific model assumptions and constraints | Update when local architecture or workload changes. |

## Babel-Specific Application

| Question | Source use |
|---|---|
| "Is this design memory-bound or compute-bound?" | Use Roofline as modeling framework; require local ops/byte estimates. |
| "What benchmark discipline is expected?" | Use MLPerf as reporting-quality reference; do not claim MLPerf compliance. |
| "Why use TinyStories?" | Use TinyStories as workload-context source for small models; state limitations. |
| "What metric should a note report?" | Include baseline, batch/sequence/model size, precision, bandwidth, frequency, utilization, and tool/simulator context. |

## Required Reporting Fields

- Workload name and version.
- Model/input shape where applicable.
- Precision and data layout.
- Batch/sequence size.
- Clock/frequency assumption if hardware-timed.
- Memory bandwidth and capacity assumption.
- Simulator/emulator/RTL/ASIC context.
- Baseline and metric definition.
- Source of operation count and bytes moved.

## Non-Substitution Rules

- Academic or benchmark sources do not validate local RTL correctness.
- Do not compare results unless workloads, baselines, precision, and platforms are visible.
- Do not use benchmark marketing summaries as signoff evidence.

## Search Keywords

`Roofline`, `operational intensity`, `performance model`, `MLPerf Inference`, `benchmark reporting`, `TinyStories`, `workload`, `baseline`, `throughput`, `latency`, `ops per byte`.

