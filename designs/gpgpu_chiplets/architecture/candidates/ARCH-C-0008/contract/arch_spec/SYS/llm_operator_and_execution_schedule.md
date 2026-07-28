---
title: "LLM Operator Inventory & Execution Schedule (Llama-style GQA decoder)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "workload_target_open_llm_profiles.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/llm-workload-dram-ventus-fixed-profile.md §6.1, §6.2, §3.3"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-026, SYS-066"
owning_sys_ids: [SYS-026, SYS-066]
owner_role: workload_architect
verification_method:
  - "operator-level correctness tests"
  - "Spike → Verilator → Xcelium equivalence"
  - "per-layer tensor dump comparison"
implementation_status: authoritative (operator list)
evidence_status: operator list frozen; converter/kernel/runtime not yet demonstrated
---

# LLM Operator Inventory & Execution Schedule

## 1. Operator inventory (Llama-style decoder; P0 + P1 share)

| Category | Operator | SmolLM2-360M HW note |
|---|---|---|
| Embedding | token lookup | 49,152 × 960 tied embedding/LM-head; W8 row dequant |
| Normalization | RMSNorm | FP32 reduction, rsqrt, stability |
| Attention projection | Q/K/V GEMV/GEMM | 15 Q / 5 KV heads; weight streaming; tile dequant |
| Position | RoPE | 1024-token project cap; pairwise rotation |
| KV | append/read | 32 layers × 5 KV heads × 64 head dim |
| Attention score | Q×K, scale, causal mask | context-linear decode traffic |
| Softmax | max/sum/exp/normalize | SFU accuracy; two-pass reduction |
| Attention value | P×V | bandwidth, reduction, layer-local layout |
| Output projection | GEMV/GEMM | weight streaming |
| MLP | gate/up/down + SiLU + multiply | 960/2560 dims; main parameter + FLOP |
| Residual | vector add | bandwidth/fusion |
| LM head | hidden × vocab | 49,152 vocab; decode latency significant |
| Sampling | argmax | deterministic greedy; top-k/top-p/RNG prohibited |

## 2. Prefill vs decode hardware shape (idea/06 §6.2)

| Dimension | Prefill | Decode |
|---|---|---|
| Token parallelism | 256-token prompt forms matrix dim | one new token per step |
| Main kernel | GEMM, tiled attention | GEMV/small GEMM, KV scan |
| Main metric | TTFT | ITL/TPOT, tokens/s |
| Main bottleneck | 185.25 GFLOP weight-only lower bound; tile + attention IO | 366.80 MiB image streaming; launch/control; 80 MiB full-context KV |
| Optimization direction | layer fusion, prompt chunk, shared-memory tiling | persistent kernel, weight packing, GQA KV layout |

## 3. End-to-end inference path (idea/05 §3.3)

```text
Host:
  tokenizer/chat template
  → offline checkpoint conversion and quantization
  → HIPI bulk model provisioning
  → integrity/fence
  → launch descriptor

Device:
  load resident weight tiles
  → prefill(prompt tokens)
  → write KV cache
  → first-token logits/sampling
  → decode loop
       read layer weights
       read historical KV
       append current KV
       produce next token
  → completion/token buffer

Host:
  HIPI token/result readout
  → detokenization
```

## 4. Execution schedule progression

1. **Correctness mode**: host-driven per-operator launches (allowed for validation).
2. **Performance mode**: layer-fused kernels.
3. **Final decode**: one launch loops multiple layers/tokens via persistent inference kernel, OR project-owned lightweight command list. Both require watchdog/fault/preemption verification.

Per-token host launch (one doorbell per Transformer op) is prohibited in performance mode — 32-layer P1 would generate excessive doorbell/completion round-trips.

## 5. Software stack gaps (project-owned, not yet built)

1. Checkpoint converter (parse safetensors/.bin, tensor layout, padding, quantization, revision/size manifest).
2. Device memory image builder (weight/KV/workspace/RoPE/token buffers, deterministic DPA layout).
3. OpenCL kernel library (GEMV/GEMM, RMSNorm/LayerNorm, RoPE, attention, softmax, SwiGLU/GELU, residual, LM head, sampling).
4. Execution schedule (host-driven multi-kernel / persistent kernel / device command list).
5. Numerical reference (CPU FP32 per-layer/per-token diff).
6. Performance harness (TTFT, TPOT/ITL, decode TPS, e2e latency).

Ventus is RVV/SIMT GPGPU with OpenCL C / LLVM / PoCL / Spike / Verilator / driver. NOT a PyTorch/Transformers runtime.

## 6. Claim boundary

Operator inventory frozen. Converter/kernel/runtime NOT demonstrated. Ventus official `tc_dim=Seq(4,8,4)` proves TensorCore matrix unit exists but instruction throughput/occupancy/compiler mapping NOT proven — must not claim KPI from theoretical shape alone.
