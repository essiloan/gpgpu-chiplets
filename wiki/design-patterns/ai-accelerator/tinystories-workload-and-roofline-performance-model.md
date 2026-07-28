---
title: TinyStories Workload and Roofline Performance Model
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets performance architecture
source_links:
  - "https://arxiv.org/abs/2305.07759"
  - "https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
  - "https://mlcommons.org/benchmarks/inference/"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [idea, architecture, mas, verification]
topic_tags: [area/computer-architecture, concept/ai-accelerator, concept/performance-model, status/design-relevant]
confidence: high
---

# TinyStories Workload and Roofline Performance Model

## Project Target

The local idea authority sets a small LLM inference target: TinyStories 15M, `>=100 token/s` decode, `TTFT <= 50 ms` for prompt `<=256 tokens`, INT8/FP16-oriented implementation, single reused GPGPU and about 512 MiB local stacked DRAM target.

## Source Basis

TinyStories is a small-language-model workload family useful for constrained inference. Roofline modeling relates attainable performance to operational intensity and memory bandwidth. MLPerf Inference provides discipline for reporting latency/throughput rather than only peak compute.

## Required Sizing Fields

```yaml
workload_model:
  model_name: TinyStories-15M-class
  parameter_count: 15000000
  prompt_tokens_max: 256
  decode_target_tokens_per_second: 100
  ttft_target_ms: 50
  precision_policy:
    weights: int8_preferred
    activations: fp16_or_bf16_where_required
  memory_footprint:
    weight_bytes:
    kv_cache_bytes:
    activation_peak_bytes:
    runtime_workspace_bytes:
  traffic_per_token:
    dram_read_bytes:
    dram_write_bytes:
    host_link_bytes:
  roofline:
    ops_per_token:
    operational_intensity_ops_per_byte:
    required_sustained_dram_gbs:
```

## Performance Views

| View | Purpose | Required evidence |
|---|---|---|
| Footprint | Prove model/buffers fit local memory. | Weight, KV, activation and workspace estimates. |
| Bandwidth | Prove decode/prefill do not require host streaming. | DRAM traffic per token and sustained bandwidth. |
| Latency | Prove TTFT target has phase budget. | Host load, launch, prefill, first decode breakdown. |
| Utilization | Prove bottleneck is compute, memory or control. | GPGPU cycles, memory stalls, AXI backpressure counters. |
| Variability | Prove tail latency is understood. | Worst-case burst/backpressure/fault injection results. |

## Budget Template

```yaml
latency_budget_ms:
  host_descriptor_submit:
  hipi_command_transport:
  gpgpu_launch_pack:
  model_or_prompt_dma:
  prefill_compute:
  first_token_decode:
  completion_visibility:
  total_ttft:

bandwidth_budget_gbs:
  gpgpu_dram_read_sustained:
  gpgpu_dram_write_sustained:
  host_model_load:
  host_result_readback:
  management_debug_margin:
```

## Enterprise Review Rules

- Report sustained values, not only peak width times frequency.
- State efficiency assumptions for memory controller, arbitration, backpressure and retry.
- Keep host/HIPI traffic out of the per-token critical path unless proven unavoidable.
- Do not add hardware prefetch, cache-coherence or extra compute until counters prove the minimal design cannot meet target.
- Tie every performance counter to a bottleneck hypothesis.

## Minimal Microbenchmarks

1. `dram_stream_read_1024b`: measure sustained read path through wrapper and DRAM VIP.
2. `dram_stream_write_1024b`: measure write strobes and backpressure.
3. `host_load_readback`: model load and result readback via HIPI host path.
4. `launch_latency`: descriptor write to GPGPU host_req observation.
5. `kernel_memory_stall`: synthetic memory-heavy kernel or wrapper traffic generator.

