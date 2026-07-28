---
title: "Performance Model (roofline + memory budget + utilization)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/06-performance-ppa-and-workload-closure.md §Performance and sizing model"
  - "designs/gpgpu_chiplets/idea/llm-workload-dram-ventus-fixed-profile.md §6, §10"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-017, SYS-026, SYS-042, SYS-066..SYS-069"
owning_sys_ids: [SYS-017, SYS-026, SYS-042, SYS-066, SYS-067, SYS-068, SYS-069]
owner_role: performance_owner
verification_method:
  - "benchmark schema check"
  - "counter/trace reconciliation"
  - "reproducibility rerun"
  - "bytes/token accounting"
  - "roofline closure vs target"
implementation_status: authoritative
evidence_status: target-not-demonstrated
---

# Performance Model

## 1. First-order equations (idea/06)

```text
B_gpgpu_req = sustained_GPGPU_OPS / operational_intensity
B_dram_sust = B_wide_tsv_model_peak * eta_dram_controller * eta_protocol * eta_thermal
B_axi_sust  = B_axi_peak * eta_adapter * eta_data_fabric * eta_backpressure
B_hipi_sust = B_hipi_raw * eta_phy * eta_link * eta_protocol * eta_vc
```

Constraints:
```text
B_dram_sust >= B_gpgpu_req_for_local_cache_misses
B_axi_sust >= B_gpgpu_req_for_local_cache_misses
B_hipi_sust >= model_load_and_result_readback
latency_tail <= workload_deadline or scheduler_hides_latency
```

## 2. Frozen peaks

| Resource | Ideal peak | Synthetic sustained target | Note |
|---|---|---|---|
| GPGPU FP32 FMA | 64 GFLOP/s | n/a | 2 SM × 32 lane × 1 FMA × 2 FLOP × 500 MHz |
| 1024-bit memory path | 64 GB/s | 38.4 GB/s (60%) | NOT achieved until trace evidence |
| 768-bit PAIF digital | 48 GB/s | n/a | NOT sustained. Ideal over the full 48 B Flit payload field. |
| 768-bit PAIF effective user payload | 46 GB/s | n/a | 48 GB/s × 46/48 — the 48 B Flit payload field carries 2 B transport seq[15:0] (payload[383:368]) + 46 B user payload (payload[367:0]). FROZEN under OI-HIPI-002 (Round B reaffirmation 2026-07-12). |
| HIPI PHY raw (each direction) | 128 GB/s | n/a | 4×32×8/8; NOT equal to payload |

## 3. P0/P1 first-order (idea/06, parameter annex)

| Profile | 2P FLOP/token | Decode target | Weight-only decode | Prefill FLOP | TTFT target → required throughput |
|---|---|---|---|---|---|
| P0 stories15M | 0.0304 GF | 100 token/s | 3.04 GFLOP/s | 3.89 GFLOP (128 prompt) | 19.4 GFLOP/s for 200 ms |
| P1 SmolLM2-360M | 0.7236 GF | 10 token/s | 7.24 GFLOP/s | 185.25 GFLOP (256 prompt) | 37.1 GFLOP/s for 5 s |

P1 5 s TTFT requires ~58% effective utilization of 64 GFLOP/s ideal. Actual includes attention/softmax/RoPE/dequant/LM-head/launch/memory stall. KPIs are frozen targets, not achieved.

## 4. P1 decode DRAM bandwidth first-order

| Profile | TPS | Weight read | Full-ctx KV read | Total | vs 38.4 GB/s |
|---|---|---|---|---|---|
| P1 SmolLM2-360M W8 ctx=1024 | 10 | 3.85 GB/s | 0.84 GB/s | 4.69 GB/s | 12.2% |
| P1 sensitivity | 50 | 19.23 | 4.19 | 23.42 | 61.0% |
| P1 sensitivity | 100 | 38.46 | 8.39 | 46.85 | 122% (over) |

100 token/s exceeds 38.4 GB/s sustained — cannot be inherited from P0.

## 5. Required performance model records (SYS-042)

- Model footprint: P1 384,618,240-byte W8 image + 83,886,080-byte FP32 KV + workspace peak; NO full FP32 mirror.
- DRAM traffic per token: weight + KV R/W + activation R/W.
- Prefill traffic: prompt burst pattern + operator trace + TTFT budget.
- Ventus occupancy: 2 SM warp/wave occupancy + memory stall + SIMT divergence.
- AXI utilization: GPGPU master + HIPI master + DRAM slave bandwidth + backpressure.
- HIPI traffic: model load + host_req/rsp + result readback + debug trace (NOT main per-token weight path).
- Tail latency: measured, not only average.

## 6. Measurement discipline

- Fixed timing boundaries + workload/build metadata.
- TTFT_e2e = t(first_output_visible_to_host) - t(host_submit).
- ITL_i = t(output_i) - t(output_(i-1)), i ≥ 2.
- TPS_decode = (N-1) / (t(last) - t(first)).
- Report min/median/p95/max. NO mean-only claims.
- Fixed: model revision, image size, quant, prompt count, output count, batch=1, sampling, warm/cold, clock, DRAM model, HIPI model, simulator/build ID.

## 7. Closure status

All KPIs `target-not-demonstrated`. Closure requires trace counter + cycle-accurate sim + post-synthesis timing/power evidence. Only when footprint + KV/activation peak + bytes/token + sustained DRAM + 2-SM utilization all close may B-level optimizations (prefetch/outstanding/IRQ/QoS) be promoted.
