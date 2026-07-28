---
title: LLM Inference Dataflow KV Cache and Batching Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets llm inference
source_links:
  - "local:wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
  - "local:wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md"
  - "url:https://mlcommons.org/benchmarks/inference/"
  - "url:https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
  - "url:https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [idea, architecture, mas, verification]
topic_tags:
  - "area/computer-architecture"
  - "concept/ai-accelerator"
  - "concept/llm-inference"
  - "concept/kv-cache"
  - "concept/performance-model"
confidence: high
---

# LLM Inference Dataflow KV Cache and Batching Pattern

## Purpose

This pattern adds dataflow structure around the existing TinyStories/Roofline note. It keeps workload planning tied to buffer placement, command descriptors, memory traffic and verification.

## Inference Phases

| phase | dominant work | architecture implication |
|---|---|---|
| model load | host writes weights and metadata | large host-to-device transfer, aperture and ownership checks |
| prefill | process prompt tokens | high compute and memory traffic; TTFT-sensitive |
| decode | one or more output tokens | KV-cache read/write and low-latency command/completion path |
| result readback | host reads generated tokens/status | completion ordering and cache invalidation |
| recovery | fault/reset/retry | result validity and buffer ownership must be explicit |

## Buffer Classes

| buffer | lifetime | access pattern | placement rule |
|---|---|---|---|
| weights | session | mostly read | preloaded into device-local DRAM if capacity allows |
| tokenizer/input | request | host write, device read | command aperture or input region |
| KV cache | sequence | device read/write, grows over decode | separate region with explicit size limit |
| activations/workspace | layer/token | temporary read/write | scratch/workspace region, no host visibility required |
| logits/output | token/request | device write, host read | completion-ordered result region |
| profile trace | optional | device write, debug read | lifecycle/debug gated |

## Descriptor Additions

```yaml
llm_launch:
  model_id:
  sequence_id:
  phase: load | prefill | decode | combined
  batch_size:
  prompt_tokens:
  max_decode_tokens:
  precision:
    weights:
    activations:
  regions:
    weights:
    kv_cache:
    workspace:
    input:
    output:
  performance_targets:
    ttft_ms:
    decode_tokens_per_second:
```

## Metrics

| metric | meaning | required context |
|---|---|---|
| TTFT | time to first token | prompt length, batch size, model size and precision |
| tokens/s | decode throughput | batch size and steady-state interval |
| bytes/token | memory traffic estimate | weights, KV and activation traffic |
| ops/token | compute estimate | layer count, hidden width and precision assumptions |
| utilization | ratio to modeled peak | clock, bandwidth and sustained efficiency |

## Guardrails

- Do not quote throughput without prompt length, batch size and precision.
- Do not treat model-load bandwidth as decode bandwidth.
- Do not place KV cache in host memory under the current non-coherent Phase A contract.
- Do not add batching unless command ABI, memory capacity and completion ordering support it.
- Treat TinyStories as a sizing workload, not proof of general LLM coverage.
