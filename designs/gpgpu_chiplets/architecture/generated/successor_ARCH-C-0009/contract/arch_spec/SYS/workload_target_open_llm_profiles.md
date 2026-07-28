---
title: "Workload Target: Open LLM Profiles (P0 stories15M FP32 + P1 SmolLM2-360M W8)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §2.1"
  - "designs/gpgpu_chiplets/idea/llm-workload-dram-ventus-fixed-profile.md §4, §5"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-026, SYS-066, SYS-067"
owning_sys_ids: [SYS-026, SYS-066, SYS-067]
owner_role: workload_architect
verification_method:
  - "parameter manifest checks"
  - "ABI/scheduler negative tests (training/fine-tuning/multi-request disabled)"
  - "banned-mode scan"
  - "converter arithmetic validation"
  - "image-layout validation"
implementation_status: authoritative (frozen)
evidence_status: profile frozen; runtime/converter/kernel not yet demonstrated
---

# Workload Target: Open LLM Profiles

## 1. Execution stage (SYS-066)

batch=1, one active sequence, device-local, forward-only autoregressive inference, greedy argmax. Training/fine-tuning/dynamic batching/paging/multi-request serving = disabled in profile v2.

## 2. P0 functional golden (idea/05 annex)

| Field | Value |
|---|---|
| Model | `karpathy/tinyllamas/stories15M.bin` |
| Revision | `0bd21da7698eaf29a0d7de3992de8a46ef624add` |
| Trainable parameters | 15,191,712 |
| Checkpoint bytes | 60,816,028 |
| Precision | FP32 weights/activations/KV/accumulation |
| Context | 256 tokens |
| Benchmark prompt | 128 |
| Max new tokens | 128 |
| Purpose | functional-golden |

## 3. P1 architecture target (idea/05 annex)

| Field | Value |
|---|---|
| Model | `HuggingFaceTB/SmolLM2-360M-Instruct` |
| Revision | `a10cc1512eabd3dde888204e902eca88bddb4951` |
| Architecture | LlamaForCausalLM |
| Parameters | 361,821,120 |
| Layers | 32 |
| Hidden size | 960 |
| Intermediate size | 2560 |
| Attention heads | 15 |
| KV heads | 5 |
| Head dim | 64 |
| Vocab | 49,152 |
| Official max context | 8,192 |
| Project context cap | 1,024 |
| Benchmark prompt | 256 |
| Max new tokens | 256 |
| Purpose | architecture-target |

## 4. Quantization (P1; SYS-067)

| Field | Value |
|---|---|
| Target | matmul + tied-embedding weights only |
| Format | symmetric signed INT8 per output row, group-64 |
| Range | [-127, 127] |
| Zero point | 0 |
| Group size | 64 |
| Scale | FP32 per group |
| Rounding | round-to-nearest-even |
| Quantized matmul weight count | 361,758,720 |
| FP32 non-matmul parameter count | 62,400 |
| FP32 scale count | 5,652,480 |
| Packed weight image | 384,618,240 bytes (366.80 MiB) |
| Full FP32 model | 1,447,284,480 bytes (over 1 GiB; mirror forbidden) |
| Activation / KV / accumulation | FP32 |
| Native INT8 execution | FALSE |
| Full FP32 mirror in device DRAM | FALSE |

## 5. SmolLM2-360M exact parameter decomposition

```text
Embedding / tied LM head = 49,152 × 960 = 47,185,920
Per-layer matmul weights  = 9,830,400
32-layer matmul total      = 314,572,800
Quantized matmul total     = 361,758,720
RMSNorm/non-matmul total   = 62,400
Model parameter total      = 361,821,120
```

## 6. Evaluation corpus (SYS-026)

`Salesforce/wikitext@b08601e04326c79dfdd32d625aee71d232d685c3`, `wikitext-2-raw-v1/validation`, 262,144 tokens (P1 tokenizer), 1024-token blocks. W8 vs same-revision FP32-dequant reference perplexity increase ≤1.00%.

## 7. Out-of-scope model sizes (idea/05)

`<=33M` = P0/operator bring-up; `~135M` = capacity fits but no longer active target; `~360M` = sole P1; `~0.5B` = W8 over 416 MiB weight region, W4 not approved; `>=1B` = out of scope.

## 8. Verification

- parameter manifest checks (parameter counts, image bytes match)
- converter arithmetic validation
- image-layout validation
- parameter-object assertions
- CPU reference comparison
- ABI/scheduler negative tests (training/fine-tuning/multi-request disabled)
- banned-mode scan
