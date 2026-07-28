---
title: "gpgpu_chiplets 开源大模型工作负载、DRAM 与 Ventus 参数冻结设计分析报告"
type: design-note
status: accepted
decision_status: fixed-server-architecture-baseline-v3-mem1g-4h
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
confidence: high
authority: "normative workload, model-image, DRAM and Ventus profile for designs/gpgpu_chiplets"
document_role: normative-parameter-annex
parent_authority: "gpgpu-chiplets.md"
read_order: 18
claude_code_load_id: CC-LOAD-18
claude_code_load_class: required-normative-parameter-annex
claude_code_previous: 16-full-system-integration-consistency-audit-and-closure-plan.md
claude_code_next: parsed_idea.json
profile_id: "gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3"
scope: "gpgpu_chiplets open-model inference workload, memory sizing, DRAM stack, current Ventus SystemVerilog instance and regeneration profile"
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - area/gpgpu
  - area/llm-inference
  - concept/model-sizing
  - concept/kv-cache
  - concept/quantization
  - concept/3d-dram
  - concept/ventus
  - status/design-relevant
server_sources:
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/idea/parsed_idea.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/filelist.f"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/top/GPU.sv"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala"
  - "Chiplet_Server:/home/s8/Babel/wiki/design-patterns/gpgpu/ventus-gpgpu.md"
  - "Chiplet_Server:/home/s8/Babel/wiki/design-patterns/ai-accelerator/llm-inference-dataflow-kv-cache-and-batching-pattern.md"
  - "Chiplet_Server:/home/s8/Babel/wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
companion_parameter_file:
  - "/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala"
---

# gpgpu_chiplets 开源大模型工作负载、DRAM 与 Ventus 参数冻结设计分析报告

> **Claude Code load marker | CC-LOAD-18 | REQUIRED-NORMATIVE-PARAMETER-ANNEX。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-17 | Parameter/RTL Consistency Audit](16-full-system-integration-consistency-audit-and-closure-plan.md) · next: [CC-MACHINE-PROJECTION | parsed_idea.json](parsed_idea.json)。读取动作：全文装载 workload、model image、MEM1G_4H 与 Ventus 精确参数推导；完成后执行 machine projection/schema/manifest cross-check，再读取[CC-ENTRY-OPS](99-workflow-entry-command.md)。

## 0. 文档定位与强制边界

本文是 `designs/gpgpu_chiplets` 服务器端参数冻结 annex，与同目录模块化 idea 规范文档集、`parsed_idea.json`、三张 SVG、当前 `rtl/gpgpu` SystemVerilog实例以及 Ventus Chisel/`parameters.scala` 再生成来源共同形成 **MEM1G_4H 架构基线 v3**。这里冻结 workload、模型、精度、容量、logical geometry、DPA region、KPI 与 Ventus profile；DRAM controller return-buffer、scrub deadline/budget、physical technology和product repair capability仍按明确 blocker管理。`parameters.scala`中的repair、timing、queue和scrub数值只要带有`ModelSeed`或`Modeled`即仅约束deterministic model/elaboration，不构成产品保证。任何冻结项改变都必须建立新profile ID，并原子更新全部受影响投影。

入口架构目录是：

~~~text
/home/s8/Babel/designs/gpgpu_chiplets/idea
~~~

Ventus 当前集成实例与再生成来源分别位于：

~~~text
/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu
/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala
~~~

服务器端 Chisel/`parameters.scala` 是可参数化设计与再生成的 source authority；受控生成后的 `rtl/gpgpu`、`module_manifest.json`、`source_manifest.json`、`generation_manifest.json` 和 `verification_manifest.json` 共同构成当前 integration-instance projection。端口、层级、位宽、reset与实际单元数量必须从该投影核验，但不得手工修改generated SV来反向覆盖Scala。两者不一致时阻断G0/G4，先联合修正idea与source authority，再经compile、split-Verilog、逐模块hash、full-filelist Verilator lint及C++ model build后原子替换投影。Git HEAD `681172541a8a34ffb43c483a19c075acbc11a4eb` 只标识tracked base；dirty source status、逐输入SHA-256和工具版本必须同时归档。当前285-module tree是单逻辑clock：R0/W0 memory port均绑定本地`clock`，无额外functional domain、async-reset event control或已证明的internal RTL clock gate。本基线不改变2-SM GPGPU core、cache、pipeline、FPU与TensorCore。[Ventus 官方仓库](https://github.com/THU-DSP-LAB/ventus-gpgpu)

### 0.1 结论先行

| 问题 | MEM1G_4H 冻结设计判断 | 决策状态 |
|---|---|---|
| 最适合的大模型阶段 | **batch=1、device-local、forward-only 自回归推理**，包含模型常驻、prefill、decode、KV 更新、deterministic greedy argmax 和结果回读。 | 已固定 |
| 是否适合预训练 | 不适合。1 GiB 只解决模型驻留容量，不提供 backward、optimizer、mixed-precision training、distributed runtime 或所需算力。 | 明确排除 |
| 是否适合微调 | 360M 模型仅 mixed-precision Adam 参数状态约需 6.07 GiB，再加 activation；LoRA/QLoRA 仍缺 backward 与 optimizer kernels。 | 明确排除 |
| 第一可运行模型 | `karpathy/tinyllamas/stories15M.bin`，15,191,712 trainable parameters、FP32、context=256。 | P0 已固定 |
| 第一架构目标模型 | `HuggingFaceTB/SmolLM2-360M-Instruct`，361,821,120 parameters、32-layer Llama/GQA、W8 storage + FP32 execute。 | P1 已固定 |
| 推理模式 | P1 batch=1、context=1024、benchmark prompt=256、max-new-tokens=256、greedy argmax；不启用动态 batching、paging 或多请求 serving。 | 已固定 |
| 精度能力 | P1 仅将 matmul/embedding-LM-head tied weights 存为 group-64 symmetric signed INT8；FP32 scale、dequant、activation、KV、accumulation 和 non-matmul parameters。 | 已固定 |
| DRAM | `MEM1G_4H`：1 GiB、4 x 256 MiB data dies、2 groups/die、8 banks/group、64 banks；每个aligned 128-byte beat选择一个layer/group gang，并跨其8个bank各取128-bit/16-byte contribution形成1024-bit user payload；500 MHz logic/model profile。 | logical geometry已固定；physical open |
| 地址映射 | 30-bit DPA；`[3:0]/[6:4]/[8:7]/[9]/[19:10]/[29:20]`对应byte-in-bank-contribution/bank-within-group及beat chunk/layer/bank-group/column/row。 | 已固定 |
| P1 性能目标 | warm TTFT `<=5000 ms`、decode `>=10 token/s`、median/p95 ITL `<=100/150 ms`。 | 已固定目标，尚未实证 |
| Ventus | 当前285-module SV实例：2 SM、8 warp slots/SM、32-thread warp 对应32 scalar FP lanes/SM、FP32-oriented frozen core；这些是结构事实，不是occupancy/throughput证据，Scala仅用于确定性再生成。 | 已固定，SV/Scala等价性门禁 |

### 0.2 容量扩大后仍存在的核心边界

当前 1 GiB profile 解决的是 **SmolLM2-360M W8 image、FP32 KV 和工作区可同时驻留**，不会自动增加 1024-bit/500 MHz memory path 的理论带宽，也不会为当前 Ventus 增加 native INT8 dot product、FP16/BF16 execution 或更多 SM。

因此本基线采用以下唯一解释：

1. P0 继续使用全 FP32 stories15M，隔离 converter、kernel 和系统 bring-up 风险。
2. P1 升级为 SmolLM2-360M-Instruct，但 W8 仍只是 storage format。
3. W8 tile 在进入现有 datapath 前转换为 FP32，不宣称量化算力加速。
4. 1 GiB DRAM 不授权修改 GPGPU core，不把 0.5B/1B 模型自动纳入目标。
5. 训练、微调、多租户 serving 和长上下文并发继续排除。

Khronos 将 FP16 和 integer dot product 定义为必须显式报告的 capability/extension，不能从普通 integer load 或 half storage 推定执行加速。[OpenCL `cl_khr_fp16`](https://registry.khronos.org/OpenCL/specs/unified/refpages/man/html/cl_khr_fp16.html)、[OpenCL integer dot product](https://registry.khronos.org/OpenCL/specs/unified/refpages/man/html/cl_khr_integer_dot_product.html)

### 0.3 冻结参数总账

| 域 | 冻结值 |
|---|---|
| Profile | `gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3`，parameter schema version `3` |
| Build flavor | `rtl-regression` |
| P0 checkpoint | `karpathy/tinyllamas/stories15M.bin`，repository revision `0bd21da7698eaf29a0d7de3992de8a46ef624add`，60,816,028 bytes |
| P0 execution | FP32 weights/activation/KV/accumulation，batch=1，context=256，prompt=128，max-new-tokens=128，greedy argmax |
| P1 checkpoint | `HuggingFaceTB/SmolLM2-360M-Instruct`，repository revision `a10cc1512eabd3dde888204e902eca88bddb4951`，source safetensors=723,674,912 bytes |
| P1 structure | 361,821,120 parameters，32 layers，hidden=960，intermediate=2560，15 Q heads，5 KV heads，head-dim=64，vocab=49,152 |
| P1 execution | batch=1，context=1024，benchmark prompt=256，max-new-tokens=256，greedy argmax |
| W8 image | 361,758,720 INT8 values；5,652,480 FP32 scales；62,400 FP32 non-matmul parameters；packed image=384,618,240 bytes/366.80 MiB |
| W8 semantics | signed `[-127,127]`；zero-point=0；group-size=64 along input dimension per output row；round-to-nearest-even；separate FP32 scale plane |
| FP32 boundary | activation、KV、accumulation、RMSNorm/non-matmul parameters、dequantized tile 均为 FP32；native INT8=false |
| Stack | `MEM1G_4H`，1 stack，1 base/interface die，4 data dies x 256 MiB |
| Bank geometry | 2 bank groups/die x 8 banks/group =16 banks/die；64 banks total；16 MiB/bank；1024 rows x 1024 columns x 16-byte bank contribution |
| DRAM interface | 每个layer/group gang由8 banks x 128-bit contribution组成1024-bit user payload；128-byte beat，128-bit byte mask，72-bit ECC check metadata，500 MHz logic/model clock |
| DRAM queues | AXI transaction slots=24 shared/dynamic across read/write；memory-op queue depth=32 implementation seed；maximum internal AXI burst=16 x 128-byte beats/2048 bytes |
| DRAM timing model | `DRAM_MODEL_V0_COMPAT` model seeds：read hit/miss=`24/48` cycles，write commit=20，R/W turnaround=4，refresh interval/block=`3900/32` cycles/layer，idle scrub issue interval=4096 cycles；均非product timing/cadence guarantee |
| Device regions | weight/KV/workspace/token-I/O/runtime/diagnostic-buffer/reserved=`416/96/192/16/16/32/256 MiB`，总计1024 MiB |
| Ventus | 2 SM，1 cluster，8 warp slots/SM，32 threads/warp，4 register banks，single issue，core topology 不变；持续occupancy与issue throughput尚未证明 |
| Evaluation corpus | `Salesforce/wikitext@b08601e04326c79dfdd32d625aee71d232d685c3`，`wikitext-2-raw-v1/validation`，按 P1 tokenizer 取前 262,144 tokens |
| Quantization quality | P1 W8 相对同 revision FP32-dequant reference 的 perplexity 增幅 `<=1.00%` |
| Performance target | P0 warm TTFT `<=200 ms`、decode `>=100 token/s`；P1 warm TTFT `<=5000 ms`、decode `>=10 token/s`、median/p95 ITL `<=100/150 ms`；DRAM sustained `>=38.4 GB/s` |

SmolLM2-360M 官方 config 给出 hidden=960、intermediate=2560、32 layers、15 attention heads、5 KV heads、vocab=49,152 和 8192-token 模型上限；本项目主动把 device context 收紧到 1024。[SmolLM2-360M config](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct/blob/a10cc1512eabd3dde888204e902eca88bddb4951/config.json)、[SmolLM2-360M model card](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct)

## 1. 证据体系、术语与计算口径

### 1.1 “开源模型”与“开放权重”的用词

OSI Open Source AI Definition 1.0 要求可研究、修改和复现系统所需的数据说明、代码与模型参数。仅公开 checkpoint 不必然等价于完整 open-source AI。[OSI Open Source AI Definition 1.0](https://opensource.org/ai/open-source-ai-definition)

本文采用以下分级：

| 等级 | 含义 | 本文处理 |
|---|---|---|
| Open-source-oriented | 权重、推理/训练代码、配置和数据来源说明较完整，许可证宽松。 | 优先推荐 |
| Open-weight | 权重可下载，但训练数据、训练代码或许可证存在缺口。 | 可评估，必须标注 |
| Gated/custom-license | 下载需要接受附加条款，或许可证不是 Apache/MIT 等常见开放许可证。 | 不作为首选 |

模型“开源程度”与“硬件可运行性”是两条独立轴。Apache-2.0 checkpoint 若需要当前硬件不存在的算子，同样不能作为可运行结论。

### 1.2 证据优先级

| 等级 | 来源 | 用途 |
|---|---|---|
| S | 当前服务器源码、官方模型 config/model card、官方规范 | 参数值、模型结构、许可证、接口事实 |
| A | 原始论文、官方项目仓库、机构文档 | 算法、性能方法、软件栈与路线 |
| B | Babel wiki、项目 clean-sheet 规划 | 项目上下文与检查清单；必须回到源码核验 |
| C | 社区量化 checkpoint、论坛与二手 benchmark | 只能作为线索，不用于冻结硬件参数 |

### 1.3 容量公式

以下均是**项目侧推导**，不是模型厂商给出的设备需求：

~~~text
RawWeightBytes = ParameterCount * WeightBits / 8

W8EngineeringBytes = ParameterCount * 1.10
  假设 INT8 payload 1.00 byte/parameter，再预留 10% scale、alignment、table 和打包开销。

W4EngineeringBytes = ParameterCount * 0.625
  假设 INT4 payload 0.50 byte/parameter，再预留 25% group scale、zero-point、alignment 和打包开销。

KVBytes = 2 * Batch * Layers * SequenceTokens
          * NumKvHeads * HeadDim * KvElementBytes

HeadDim = HiddenSize / NumAttentionHeads
~~~

KV 公式中的系数 2 分别表示 key 和 value。模型容量表不包含 allocator fragmentation、tokenizer、runtime、activation workspace、logits、trace、ECC/spare 和安全余量。

### 1.4 计算与带宽公式

对 dense decoder-only Transformer，本文用以下一阶工程估算：

~~~text
DecodeWeightOpsPerToken ~= 2 * ParameterCount FLOP
PrefillWeightOps ~= 2 * ParameterCount * PromptTokens FLOP
DecodeWeightBandwidth ~= EngineeringWeightBytes * TokensPerSecond
~~~

这里一个 multiply-add 按 2 FLOP 计。公式尚未加 attention score、softmax、normalization、RoPE、activation、sampling、launch 和数据搬运开销，因此是**乐观下界**，不可作为性能承诺。

当前 1024-bit memory payload 在 500 MHz 下的逻辑峰值是：

~~~text
1024 bit * 500 MHz / 8 = 64 GB/s
~~~

这是单方向、无 refresh、无 turnaround、无 row miss、无 ECC RMW、无仲裁空洞的理论值。本文仅用 `60%` 作为敏感性分析示例，即 `38.4 GB/s` sustained；最终效率必须由 RTL/VIP trace 实测。

Roofline 方法要求同时比较 operational intensity、算力上界和 memory bandwidth 上界，而不能只比较模型文件大小。[Berkeley Roofline 报告](https://www2.eecs.berkeley.edu/Pubs/TechRpts/2008/EECS-2008-134.pdf)

## 2. 当前 gpgpu_chiplets 基线审计

### 2.1 已冻结的系统事实

| 子系统 | 当前正式入口 |
|---|---|
| Workload | P0 stories15M FP32 bring-up；P1 SmolLM2-360M-Instruct W8-storage/FP32-execute inference |
| GPGPU | 单个 Ventus `GPU`，2 SM，8 warp slots/SM，32 threads/warp；结构数不代表持续occupancy |
| Clock | 当前 integration profile以 `clk_sys/clk_gpgpu/clk_mem/clk_hipi` 四个 top-level primary input提供 independent-by-default 500 MHz；`CLKPLAN_F0_500`唯一有效；25 MHz `ref_clk`仅作 ancillary reference/monitor input |
| GPGPU memory beat | 1024 bit / 128 byte |
| DRAM | 1 GiB user capacity，4×256 MiB data dies + 1 base/interface die，64 banks |
| Host | 芯粒内无 CPU；外部 host 经 HIPI 加载权重、提交命令、读取结果 |
| Memory model | device-local、software-managed、non-coherent、静态 aperture |
| Address | GPGPU 32-bit local address 通过 wrapper 映射到 64-bit system PA |
| GPGPU outstanding | 16 |
| HIPI bulk outstanding | 8 |
| DRAM controller admission | 24 shared/dynamic AXI transaction slots；32-entry memory-op queue仅为G3 sizing seed |
| Backend | ASAP7、no-tapeout、synthesis/P&R/STA/DRC/LVS/GDSII evidence |

### 2.2 当前 on-chip memory 推导

根据当前 SystemVerilog 实例结构并由 `parameters.scala` 交叉核对：

| 资源 | 计算 | 每实例容量 |
|---|---:|---:|
| L1D | 256 sets × 2 ways × 32 words × 4 bytes | 64 KiB/SM |
| L1I | 与 DCache 共享 sets/ways/block 参数 | 64 KiB/SM |
| Shared/LDS | 1024 entries × 32 words × 4 bytes | 128 KiB/SM |
| L2 | 64 sets × 16 ways × 32 words × 4 bytes × 1 slice | 128 KiB total |
| Logical cache line | 32 words × 4 bytes | 128 bytes |

这些容量可保存 GEMM/attention tile，但不可能缓存完整 15M 以上模型权重。batch=1 decode 时，大部分 layer weight 仍需逐 token 从 DRAM 读取，因此 decoder 通常首先受 weight bandwidth 和 kernel utilization 约束。

### 2.3 Wiki 版本漂移

服务器 `wiki/design-patterns/gpgpu/ventus-gpgpu.md` 的默认参数卡仍记录 `num_lane=16`、DCache 32 sets、L2 32 sets。当前源码实际为：

~~~text
num_lane       = num_thread = 32
dcache_NSets   = 256
l2cache_NSets  = 64
~~~

本次规划的实例化事实一律以当前 `rtl/gpgpu` SV/filelist和elaborated hierarchy为准，`parameters.scala@6811725...` 用于再生成与交叉核对。旧wiki只能用于概念背景，不能用于容量、PPA、端口或接口宽度计算；Scala与SV不一致时必须停止而不是任选其一。

### 2.4 软件执行缺口

Ventus 官方仓库证明其定位是 RVV/SIMT GPGPU，配套 OpenCL C、LLVM、PoCL、Spike、Verilator 和 driver；它不是可以直接加载 PyTorch/Transformers checkpoint 的 CUDA/ROCm runtime。[Ventus 官方 README](https://github.com/THU-DSP-LAB/ventus-gpgpu)、[Ventus 环境仓库](https://github.com/THU-DSP-LAB/ventus-env)

要真正跑通 LLM，还缺少以下 project-owned 软件：

1. checkpoint converter：解析 `safetensors`/`.bin`，完成 tensor layout、padding、quantization 和 revision/size manifest。
2. device memory image builder：生成 weight/KV/workspace/rope/token buffer 的确定性 DPA 布局。
3. OpenCL kernel library：GEMV/GEMM、RMSNorm/LayerNorm、RoPE、attention、softmax、SwiGLU/GELU、residual、LM head 和 sampling。
4. execution schedule：决定 host-driven 多 kernel、persistent kernel 或 device-side command list。
5. numerical reference：与 CPU FP32 reference 逐 layer/逐 token 比较。
6. performance harness：按 TTFT、TPOT/ITL、decode TPS 和 end-to-end latency 分别计时。

因此，下载一个开放 checkpoint 只解决了模型来源，不代表全系统已经具备执行能力。

## 3. gpgpu_chiplets 最适合大模型流程的哪一阶段

### 3.1 流程适配矩阵

| 流程 | 参数/状态内存 | 计算与软件要求 | 当前适配度 | 结论 |
|---|---|---|---:|---|
| Foundation pretraining | weights、gradients、optimizer、activations；通常多副本 | backward、distributed training、mixed precision、collective、checkpointing | 极低 | 排除 |
| Continued pretraining | 与预训练同类，仅 token 数减少 | 完整训练 runtime 和稳定长时间执行 | 极低 | 排除 |
| Full-parameter SFT | 典型 AdamW mixed precision 约 18 B/parameter + activations | backward、optimizer、dataset pipeline | 低 | 不立项 |
| LoRA/QLoRA | base weights 较小，但仍需 activation、adapter gradient、optimizer | quantized base、backward 和 adapter kernel | 低 | 远期研究 |
| Offline batch inference | 权重 + KV + workspace | forward kernels，可接受较高 latency | 中高 | 可做 |
| Interactive batch-1 inference | 权重 + 单 sequence KV | TTFT/ITL、persistent execution、sampling | **最高** | 主目标 |
| Multi-request serving | 多份 KV、scheduler、paging、fairness | dynamic batching、preemption、memory manager | 低 | 当前排除 |
| Operator/microbenchmark | 单算子 tensor buffers | kernel/compiler/RTL correctness | **最高** | 必须先做 |

Hugging Face 的模型内存说明给出 mixed-precision Adam 训练的典型构成为：6 B/parameter weights、8 B/parameter Adam states、4 B/parameter gradients，再加 activation 和临时张量，即约 18 B/parameter。[Hugging Face model memory anatomy](https://huggingface.co/docs/transformers/en/model_memory_anatomy)

| 模型 | 18 B/parameter，仅参数相关状态 | 1 GiB 判断 |
|---|---:|---|
| 15.2M | 约 261 MiB + activations | 容量上可能勉强，但软件不具备 |
| 33M | 约 567 MiB + activations | 参数状态可容纳，但 activation/software 仍未闭合 |
| 135M | 约 2.26 GiB + activations | 不可行 |
| 361.82M | 约 6.07 GiB + activations | 不可行 |
| 490M | 约 8.21 GiB + activations | 不可行 |

SmolLM2-135M 官方训练使用 64 张 H100、2T tokens；本基线目标 SmolLM2-360M 使用 64 张 H100、4T tokens。这不是说小模型推理必须使用 H100，而是说明“在 gpgpu_chiplets 上重新预训练目标模型”与当前系统量级不匹配。[SmolLM2-135M model card](https://huggingface.co/HuggingFaceTB/SmolLM2-135M-Instruct)、[SmolLM2-360M model card](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct)

采用 dense Transformer training 的常用一阶估算 `TrainingFLOP ~= 6ND`（`N` 为参数量、`D` 为训练 token 数），SmolLM2 官方 token 数对应的数量级为：

| 模型 | `N` | `D` | `6ND` | 按 64 GFLOP/s 连续满载的理想时间 |
|---|---:|---:|---:|---:|
| SmolLM2-135M | 135M | 2T | `1.62e21` FLOP | 约 802 年 |
| SmolLM2-360M | 361.82M | 4T | `8.68e21` FLOP | 约 4300 年 |

64 GFLOP/s 仍是未扣除任何 memory、control、backward、optimizer 和 utilization 损失的乐观上界；即使 TensorCore 把峰值提高 4 倍，数量级结论也不改变。`6ND` 只用于证明 pretraining 不适配，不用于预测真实训练时间。[Training Compute-Optimal Large Language Models](https://arxiv.org/abs/2203.15556)

### 3.2 冻结的执行边界

产品意图固定为：

> `gpgpu_chiplets` 是一个面向开放权重 dense decoder Transformer 的 batch-1、device-local、forward-only 推理研究芯粒。外部 host 完成 tokenizer、checkpoint 转换、模型 provisioning 和会话管理；device 完成 prefill、autoregressive decode、KV 更新以及 deterministic greedy argmax sampling。预训练、全参数微调、多租户 serving 和长上下文并发不属于当前目标。

### 3.3 端到端推理路径

~~~text
Host:
  tokenizer/chat template
  -> offline checkpoint conversion and quantization
  -> HIPI bulk model provisioning
  -> integrity/fence
  -> launch descriptor

Device:
  load resident weight tiles
  -> prefill(prompt tokens)
  -> write KV cache
  -> first-token logits/sampling
  -> decode loop
       read layer weights
       read historical KV
       append current KV
       produce next token
  -> completion/token buffer

Host:
  HIPI token/result readout
  -> detokenization
~~~

性能目标下不应采用“每个 Transformer 小算子都由 host 提交一次 launch”的路径。当前 32-layer P1 模型每 token 会产生大量 doorbell 和 completion 往返。实现顺序固定为：

1. correctness 模式允许 host-driven operator launches。
2. 性能模式采用 layer-fused kernels。
3. 最终 decode 采用一次 launch 内循环多个 layer/token 的 persistent inference kernel，或由 project-owned lightweight command list 驱动；两者需另行验证 watchdog、fault 和 preemption 边界。

## 4. 适合的模型参数量

### 4.1 模型结构与容量表

KV 一律采用 FP32 storage；sequence 是项目 cap，不是模型官方最大上下文。P1 行使用本报告 group-64 W8 的精确 packed image，其余 W8/W4 仍是一阶比较预算。

| 模型 | Params | L/H/Q/KV | 项目 seq | FP32 weights | FP16 weights | W8 | W4 budget | FP32 KV |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| stories15M | 15.19M | 6/288/6/6 | 256 | 58.0 MiB | 29.0 MiB | 15.9 MiB budget | 9.1 MiB | 3.38 MiB |
| TinyStories-33M | 33M | 4/768/16/16 | 512 | 125.9 MiB | 62.9 MiB | 34.6 MiB budget | 19.7 MiB | 12.0 MiB |
| SmolLM2-135M | 134.52M | 30/576/9/3 | 512 | 513.13 MiB | 256.57 MiB | 136.40 MiB exact | 80.5 MiB | 22.5 MiB |
| Pythia-160M | 160M | 12/768/12/12 | 512 | 610.4 MiB | 305.2 MiB | 167.8 MiB budget | 95.4 MiB | 36.0 MiB |
| **SmolLM2-360M P1** | **361.82M** | **32/960/15/5** | **1024** | **1380.24 MiB** | **690.12 MiB** | **366.80 MiB exact** | 215.66 MiB | **80.0 MiB** |
| Qwen2.5-0.5B | 490M | 24/896/14/2 | 1024 | 1869.2 MiB | 934.6 MiB | 514.0 MiB budget | 292.1 MiB | 24.0 MiB |

符号：`L/H/Q/KV = layer count / hidden size / query heads / KV heads`。

SmolLM2-360M 的精确参数拆分为：

~~~text
Embedding / tied LM head = 49,152 x 960 = 47,185,920
Per-layer matmul weights  = 9,830,400
32-layer matmul total      = 314,572,800
Quantized matmul total     = 361,758,720
RMSNorm/non-matmul total   = 62,400
Model parameter total      = 361,821,120
~~~

模型结构来自官方配置：[SmolLM2-135M config](https://huggingface.co/HuggingFaceTB/SmolLM2-135M-Instruct/blob/main/config.json)、[SmolLM2-360M config](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct/blob/a10cc1512eabd3dde888204e902eca88bddb4951/config.json)、[Qwen2.5-0.5B config](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct/blob/main/config.json)、[Pythia-160M config](https://huggingface.co/EleutherAI/pythia-160m/blob/main/config.json)。

### 4.2 参数量分档结论

| 模型规模 | MEM1G_4H 判断 | 主要限制 |
|---|---|---|
| `<=33M` | P0/算子 bring-up 最可信，可全 FP32 驻留 | 软件 kernel 和实际 TensorCore mapping |
| `~135M` | 容量充分，但不再是 active architecture target | 代表性低于 360M |
| `~360M` | **唯一 P1 target**；366.80 MiB W8 image + 80 MiB KV 在 416/96 MiB regions 内闭合 | 2-SM compute、W8 dequant、prefill latency |
| `~0.5B` | W4 可容纳，但 W8 超过 416 MiB weight region；超大 vocab 增加 LM-head 开销 | W4 未批准、compute 与 software maturity |
| `>=1B` | 不纳入当前单 GPGPU/2-SM profile | 低精度 tensor core、更高算力和更大验证空间 |

1 GiB 的意义不是把所有能装入的模型都变成目标，而是让同一 Llama/SmolLM2 operator family 从 15M functional golden 跨越到 361.82M representative target。SmolLM2-360M 是当前 W8、context=1024 与 416 MiB weight region 可以同时满足的最大可信档；0.5B 若坚持 W8 已超过当前 weight region，而切换 W4 会引入新的量化与 unpack 风险。

## 5. 开源/开放权重模型检索与冻结选择

### 5.1 候选比较

| 模型 | 开放性 | 结构与优点 | MEM1G_4H 代价 | 结论 |
|---|---|---|---|---|
| `karpathy/tinyllamas/stories15M` | MIT；reference C inference 完整 | Llama 2-style，6 layers，hidden=288 | FP32 约 58 MiB，最低 bring-up 风险 | **固定为 P0** |
| `roneneldan/TinyStories-33M` | MIT | 适合小模型交叉验证 | operator family 与 SmolLM2 不完全相同 | 不采用 |
| `HuggingFaceTB/SmolLM2-135M-Instruct` | Apache-2.0 | 30-layer Llama/GQA，适配风险较低 | 容量充足但代表性有限 | 不再作为 active target |
| `EleutherAI/pythia-160m` | Apache-2.0 | checkpoints 和训练过程透明 | GPT-NeoX/MHA，不是目标 operator family | 不采用 |
| `HuggingFaceTB/SmolLM2-360M-Instruct` | Apache-2.0 | 32-layer Llama、RMSNorm、RoPE、SwiGLU、15Q/5KV GQA；同 family 且参数量更具代表性 | 366.80 MiB W8 + 80 MiB KV；适配 1 GiB profile | **固定为 P1** |
| `Qwen/Qwen2.5-0.5B-Instruct` | Apache-2.0 | 0.49B、14Q/2KV GQA、中文能力更强 | W8 约 514 MiB，超出 416 MiB weight region；W4 未批准 | 不采用 |
| `google/gemma-3-270m-it` | custom license/gated | 参数量合适 | 治理和适配复杂度较高 | 不采用 |
| `LiquidAI/LFM2-350M` | custom license | edge-oriented | 非标准混合结构扩大 kernel/verification 面 | 不采用 |

`llama2.c` 与 stories15M 继续承担可审计 P0 reference；SmolLM2-360M 则提供与 P0 同属 Llama-style、但包含现代 GQA 和更大 depth/width 的 P1 workload。[karpathy/llama2.c](https://github.com/karpathy/llama2.c/tree/350e04fe35433e6d2941dce5a1f53308f87058eb)、[karpathy/tinyllamas](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add)、[SmolLM2-360M-Instruct](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct)

### 5.2 冻结的双模型验收策略

~~~yaml
P0_FUNCTIONAL_GOLDEN:
  model: karpathy/tinyllamas/stories15M.bin
  repository_revision: 0bd21da7698eaf29a0d7de3992de8a46ef624add
  checkpoint_bytes: 60816028
  architecture: llama2-style
  trainable_parameters: 15191712
  checkpoint_fp32_words: 15204000
  weights_activations_kv_accumulation: fp32
  batch: 1
  context_max: 256
  benchmark_prompt_tokens: 128
  max_new_tokens: 128
  sampling: greedy_argmax
  purpose: functional_golden

P1_ARCHITECTURE_TARGET:
  model: HuggingFaceTB/SmolLM2-360M-Instruct
  repository_revision: a10cc1512eabd3dde888204e902eca88bddb4951
  source_checkpoint_bytes: 723674912
  architecture: LlamaForCausalLM
  operator_family: llama-style-gqa
  parameters: 361821120
  official_max_context_tokens: 8192
  project_context_tokens: 1024
  tied_word_embeddings: true
  matmul_weight_storage: symmetric_signed_int8_group64
  packed_weight_image_bytes: 384618240
  full_fp32_model_bytes: 1447284480
  fp32_kv_bytes_at_context_cap: 83886080
  activation_kv_accumulation: fp32
  native_int8_execution: false
  batch: 1
  context_max: 1024
  benchmark_prompt_tokens: 256
  max_new_tokens: 256
  sampling: greedy_argmax
  purpose: architecture_target

OUT_OF_SCOPE:
  model_sizes: 500M_and_above
  training_or_finetuning: prohibited
  multi_request_serving: prohibited
  native_w8a8_or_w4: prohibited_without_new_architecture_profile
~~~

P0 的 60,816,028-byte checkpoint 由 28-byte header 和 15,204,000 个 FP32 words 构成，其中 15,191,712 是 trainable parameters。P1 source safetensors 为 723,674,912 bytes；其 361,821,120 parameters、384,618,240-byte W8 image 和 83,886,080-byte KV allocation 分别作为模型来源、转换结果与 runtime state 记录，三类尺寸不得混用。

## 6. 模型流程对硬件的具体需求

### 6.1 算子清单

P0 与 P1 均采用 Llama-style decoder，最小完备算子集保持一致：

| 类别 | 算子 | SmolLM2-360M 硬件关注点 |
|---|---|---|
| Embedding | token lookup | 49,152 x 960 tied embedding/LM-head，W8 row dequant |
| Normalization | RMSNorm | FP32 reduction、rsqrt 与稳定性 |
| Attention projection | Q/K/V GEMV/GEMM | 15 Q heads/5 KV heads、weight streaming、tile dequant |
| Position | RoPE | 1024-token project cap、pairwise rotation |
| KV | append/read | 32 layers x 5 KV heads x 64 head-dim |
| Attention score | Q x K、scale、causal mask | context-linear decode traffic |
| Softmax | max/sum/exp/normalize | SFU accuracy、two-pass reduction |
| Attention value | P x V | bandwidth、reduction 与 layer-local layout |
| Output projection | GEMV/GEMM | weight streaming |
| MLP | gate/up/down + SiLU + multiply | 960/2560 dimensions，占主要参数与 FLOP |
| Residual | vector add | bandwidth/fusion |
| LM head | hidden x vocab | 49,152 vocab，decode latency 显著 |
| Sampling | argmax | deterministic greedy；top-k/top-p/RNG 禁止 |

### 6.2 Prefill 与 decode 的不同硬件形态

| 维度 | Prefill | Decode |
|---|---|---|
| Token parallelism | 256-token benchmark prompt 可形成矩阵维度 | 每步一个新 token |
| 主 kernel | GEMM、tiled attention | GEMV/small GEMM、KV scan |
| 主指标 | TTFT | ITL/TPOT、tokens/s |
| 主要瓶颈 | 185.25 GFLOP weight-only 下界、tile 与 attention IO | 366.80 MiB image streaming、launch/control、80 MiB full-context KV |
| 优化方向 | layer fusion、prompt chunk、shared-memory tiling | persistent kernel、weight packing、GQA KV layout |

FlashAttention 说明 attention 优化依赖 IO-aware tiling；本项目 128 KiB LDS/SM 可以承载小 tile，但不能据此声称已实现 FlashAttention。[FlashAttention paper](https://arxiv.org/abs/2205.14135)

### 6.3 一阶算力下界

普通 FMA 理想上界仍按 `2 SM x 32 lanes x 1 FMA/lane/cycle x 2 FLOP x 500 MHz = 64 GFLOP/s`。这是假设满 lane、无 stall 的敏感性上界，不包含 TensorCore 未知吞吐。

| Profile | `2P` FLOP/token | Decode target | Weight-only decode | Benchmark prompt | Prefill FLOP | 64 GFLOP/s 理想时间 | TTFT target 所需吞吐 |
|---|---:|---:|---:|---:|---:|---:|---:|
| P0 stories15M | 0.0304 GF | 100 token/s | 3.04 GFLOP/s | 128 | 3.89 GFLOP | 60.8 ms | 19.4 GFLOP/s for 200 ms |
| P1 SmolLM2-360M | 0.7236 GF | 10 token/s | 7.24 GFLOP/s | 256 | 185.25 GFLOP | 2.89 s | 37.1 GFLOP/s for 5 s |

P1 的 5 s TTFT 仍要求普通 FMA 理想峰值约 58% 的 end-to-end utilization。实际还包含 attention、softmax、RoPE、dequant、LM head、launch 和 memory stall，因此 KPI 只是冻结目标，不是容量扩大后自动成立的结论。`TensorCoreFP32` 的 `tc_dim=4x8x4` 证明矩阵单元存在，但在得到 instruction throughput、occupancy 和 compiler mapping 证据前，不得用理论 shape 宣布 KPI 可达。

### 6.4 一阶 decode DRAM 带宽

| Profile | Target TPS | Weight read | Full-context KV read | 合计下界 | 相对 38.4 GB/s |
|---|---:|---:|---:|---:|---:|
| P0 stories15M FP32, ctx=256 | 100 | 6.08 GB/s | 0.35 GB/s | 6.43 GB/s | 16.8% |
| **P1 SmolLM2-360M W8, ctx=1024** | **10** | **3.85 GB/s** | **0.84 GB/s** | **4.69 GB/s** | **12.2%** |
| P1 sensitivity only | 50 | 19.23 GB/s | 4.19 GB/s | 23.42 GB/s | 61.0% |
| P1 sensitivity only | 100 | 38.46 GB/s | 8.39 GB/s | 46.85 GB/s | 122.0% |

因此：

1. P1 的 10 token/s 在 logical bandwidth 下有余量，主要风险转向 FP32 compute utilization、tile dequant 和 control。
2. 100 token/s 明确超过 38.4 GB/s sustained target，不能从 P0 继承。
3. 1 GiB 容量不会改变 1024-bit x 500 MHz =64 GB/s theoretical peak。
4. 64 banks 增加可调度并行度，但只有 row/bank trace 能证明 sustained efficiency。

### 6.5 KV cache 管理

~~~yaml
kv_policy:
  model: SmolLM2-360M-Instruct
  batch: 1
  layer_count: 32
  kv_heads: 5
  head_dim: 64
  sequence_limit_tokens: 1024
  element_precision: fp32
  allocation_bytes: 83886080
  region_bytes: 100663296
  layout: layer_major_then_token_then_kv_head_then_head_dim
  paging: disabled
  eviction: disabled
  overflow: reject_launch_before_execution
~~~

P1 仍只有单 active sequence，不引入 vLLM 式 PagedAttention、dynamic batching 或 preemption。PagedAttention 主要解决多请求 KV fragmentation；完整引入会与当前无 MMU、静态 aperture 的设计方向冲突。[vLLM/PagedAttention paper](https://arxiv.org/abs/2309.06180)

### 6.6 精度策略

| 策略 | 基线状态 | 说明 |
|---|---:|---|
| P0 FP32 weights/activations/KV/accumulation | **采用** | stories15M functional golden |
| P1 W8 weights + FP32 dequant/activation/KV/accumulation | **采用** | 使 361.82M 模型进入 416 MiB weight region；不声明 native INT8 throughput |
| FP16/BF16 arithmetic | 不采用 | 当前 execution/ISA/compiler capability 未证明 |
| W8A8 native | 不采用 | 需要硬件、ISA、compiler 和 OpenCL exposure 全链路支持 |
| W4 | 不采用 | SmolLM2-360M 已可用 W8 容纳，无需承担额外量化和 unpack 风险 |

P1 量化固定为：只量化参与 matrix multiplication 的二维 weight matrix；每个 output row 沿 input dimension 划分 64-element groups；`scale=max(abs(group))/127`，全零 group scale=`1.0f`；round-to-nearest-even 后 clamp 至 `[-127,127]`，zero-point=0。INT8 payload 按 output-row-major 存放，FP32 scales 使用独立 64-byte aligned plane；RMSNorm 与其他 non-matmul parameters 保持 FP32。

精确 packed image 为：

~~~text
INT8 matmul payload  = 361,758,720 bytes
FP32 scales          = 5,652,480 x 4 = 22,609,920 bytes
FP32 non-matmul      = 62,400 x 4 = 249,600 bytes
Total                = 384,618,240 bytes = 366.80 MiB
Weight region        = 416 MiB
Headroom             = 49.20 MiB
~~~

完整 FP32 model image 约 1380.24 MiB，超过 1 GiB aperture，因此仍禁止在 device DRAM 生成全模型 FP32 mirror。Kernel 只反量化当前 tile 到 register/LDS/workspace。

量化质量 gate 固定为 `Salesforce/wikitext@b08601e04326c79dfdd32d625aee71d232d685c3` 的 `wikitext-2-raw-v1/validation`：采用 P1 tokenizer，按原顺序连接非空文本，截取前 262,144 tokens，切成 256 个不重叠 1024-token blocks。W8 相对同 revision FP32-dequant reference 的 perplexity 增幅必须 `<=1.00%`；失败时不得自动切换 W4、FP16 或另一模型。

SmoothQuant 和 GPTQ 分别说明 W8A8 与低比特 PTQ 的潜力，但它们不证明当前 FP32 Ventus 会获得相同加速。[SmoothQuant](https://arxiv.org/abs/2211.10438)、[GPTQ](https://arxiv.org/abs/2210.17323)

## 7. DRAM 参数、架构与堆叠层数冻结设计

### 7.1 唯一 active profile

| Profile | User capacity | Base die | Data dies | 每 data die | Banks/die | Total banks | 结论 |
|---|---:|---:|---:|---:|---:|---:|---|
| `MEM1G_4H` | **1 GiB** | **1** | **4** | **256 MiB** | **16** | **64** | **唯一active profile** |

未采用的容量/层数候选不保留在active配置表中，避免harness生成多profile mux、额外stack状态和无证据的thermal/DFT分支。冻结logical组织为：

~~~text
1 base/interface die with zero user capacity
4 data dies x 256 MiB
2 bank groups/data die x 8 banks/group = 16 banks/data die
64 addressable banks total, organized as 8 layer/group gangs
8 banks x 128-bit/16-byte contributions operate in lockstep inside the selected gang
1024-bit / 128-byte user beat + 128-bit byte mask + 72-bit ECC metadata
project-defined logical protocol; no HBM/Wide I/O/DFI compliance claim
~~~

垂直装配仍是6个概念silicon dies：1个ASAP7 logic die、1个无容量base/interface die和4个DRAM data dies。ASAP7不提供DRAM bitcell、compiler、TSV/PHY或package technology，因此256 MiB/data die只属于project-owned behavioral capacity，不是可制造性声明。

### 7.2 Geometry 与容量闭合

只观察128-byte aligned line首地址时`dpa[6:0]`恒为零，但一个full beat实际覆盖`base+0..127`。因此`dpa[6:4]`在beat内遍历0..7，既是16-byte chunk index，也是实际bank-within-group；controller用`layer/group=[8:7]/[9]`选择gang，并从8个bank各读写一个128-bit contribution：

~~~text
per bank = 1024 rows x 1024 columns x 16 bytes = 16 MiB
per die  = 2 bank groups x 8 banks x 16 MiB       = 256 MiB
stack    = 4 data dies x 256 MiB                   = 1 GiB
~~~

### 7.3 1 GiB DPA region map

| Region | DPA offset | 容量 | DPA end exclusive | 用途 |
|---|---:|---:|---:|---|
| Weight | `0x0000_0000` | 416 MiB | `0x1A00_0000` | 366.80 MiB P1 image + table/alignment/image-metadata margin |
| KV | `0x1A00_0000` | 96 MiB | `0x2000_0000` | 80 MiB FP32 KV + 16 MiB guard |
| Activation/workspace | `0x2000_0000` | 192 MiB | `0x2C00_0000` | GEMM/attention tile、logits、temporary spill |
| Token/input/output | `0x2C00_0000` | 16 MiB | `0x2D00_0000` | prompt、token IDs、completion、sampling state |
| Runtime/metadata | `0x2D00_0000` | 16 MiB | `0x2E00_0000` | descriptor、tensor table、RoPE table、revision/size manifest，以及当前launch的kernel-text可执行子分配；`START_PC`必须4-byte对齐并落入该子分配 |
| Diagnostic buffer | `0x2E00_0000` | 32 MiB | `0x3000_0000` | 可丢弃trace、BIST scratch、fault snapshot export；不是first-fault authority |
| Reserved/guard | `0x3000_0000` | 256 MiB | `0x4000_0000` | fragmentation、future evidence、capacity guard |
| **Total** | `0x0000_0000` | **1024 MiB** | `0x4000_0000` | DPA aperture |

`ADDRMAP_V1`中`DRAM_SYS_BASE`由全局`address_map.yaml`唯一生成并冻结为`0x0000_0000_0000_0000`；本annex拥有DPA offsets，`parameters.scala`只导出profile/base mirror并在联合生成时校验，不建立第二份PA authority。任何非零base都属于后续address-map profile变更，必须重新完成64-bit decode、容量、软件ABI与验证闭环。完整FP32 P1 image超过aperture，禁止W8/FP32全模型双副本；reserved region也不得被静默当作第二executable model slot。

### 7.4 冻结 DPA mapping

~~~yaml
dram_dpa_mapping:
  dpa_base: "0x0000_0000"
  dpa_bits: 30
  byte_in_1024b_beat: "dpa[6:0]"
  byte_in_bank_contribution: "dpa[3:0]"
  bank_within_group_and_beat_chunk: "dpa[6:4]"
  data_die_layer: "dpa[8:7]"
  bank_group_within_data_die: "dpa[9]"
  column: "dpa[19:10]"
  row: "dpa[29:20]"
  gang_identity_per_aligned_beat: "{data_die_layer, bank_group}"
  bank_identity_per_byte: "{data_die_layer, bank_group, bank_within_group_and_beat_chunk}"
  per_bank_capacity: "1024 rows x 1024 columns x 16 bytes = 16 MiB"
  total_capacity: "4 layers x 2 groups x 8 banks x 16 MiB = 1 GiB"
~~~

Internal AXI address必须128-byte aligned；baseline只支持INCR。GPGPU candidate baseline固定single 128-byte beat。HIPI project converter将128-bit/16-byte standard-side beats按8:1映射到1024-bit/128-byte internal beats：standard side选择`AxSIZE=4`、8..128 beats且beat count为8的倍数，internal side固定`AxSIZE=7`、1..16 beats，总字节数均为128..2048。两侧不得跨4 KiB、DRAM aperture或ownership-buffer boundary；standard-side范围仍需现行HIPI正式条款复核。WRAP、FIXED、narrow、unaligned、exclusive、locked和atomic access均不属于baseline。

Full data AXI attribute固定为`AxCACHE=0010`、`AxLOCK=0`、`AxQOS=0`、`AxREGION=0`、USER absent；GPGPU/HIPI `AxPROT`分别为`001/010`，仅作project label而不是firewall authority。24个transaction slots由numeric downstream ID唯一索引并在read/write间共享；same-ID ordered，different-ID允许burst-level completion reorder，R beat interleave关闭。Write ingress全局one-active-W-burst，W可以先于AW出现但中央入口在无owner时不接受；B不得早于expected WLAST。Decode miss=`DECERR`，known-target policy/shape/DRAM fault=`SLVERR`，error read仍返回完整beat count。

### 7.5 Controller、ECC 与 behavioral profile

| 参数/合同 | 当前值或状态 | 适配说明 |
|---|---|---|
| `CLOCK_MHZ` | 500 | 只驱动logic controller/deterministic model |
| `DATA_DIE_COUNT/BANK_GROUPS/BANKS_PER_GROUP` | `4/2/8` | 8 layer/group gangs，64 addressable banks |
| `ROWS/COLUMNS/BYTES_PER_COLUMN` | `1024/1024/16` | 16 MiB/bank；8-bank gang提供一个128-byte beat |
| `USER_DATA/CHECK/MASK_BITS` | `1024/72/128` | check metadata不计入user capacity或64 GB/s |
| `AXI_TXN_SLOTS/MAX_READ/MAX_WRITE` | `24/24/24` shared/dynamic contexts | 来自GPGPU16 + HIPI8唯一ID；上限共享同一24-entry context pool，不表示可同时存在48笔 |
| `MEM_OP_QUEUE_DEPTH` | 32 sizing seed | beat/RMW/scrub operation queue；G3需用trace验证 |
| Read-return/maintenance reserve | `TBD-blocking: OI-MEM-002` | 防止R backpressure、refresh/scrub starvation |
| `INTERNAL_AXI_MAX_BEATS/BYTES` | `16/2048` | 1024-bit internal side，INCR only；4 KiB与aperture/ownership边界；不得与HIPI standard-side beat count混用 |
| `HIPI_STD_AXI_BEAT_BYTES/BEATS` | `16 / 8..128 in multiples of 8` | project 8:1 width conversion；final HIPI clause evidence blocker；full-line/full-strobe baseline |
| `DRAM_MODEL_V0_COMPAT` | `24/48/20/4/3900/32` cycles | row-hit/row-miss/write/turnaround/refresh interval/block deterministic smoke seeds |
| Scrub | idle issue interval model seed=`4096` cycles；product policy仍deadline/budget driven | model seed只保证回归可复现；产品合同必须另闭合full-pass deadline、bandwidth/power、pause/resume与progress |
| Repair resources | modeled seeds=`2` spare rows/bank、`1` spare TSV path/slice | 仅供repair flow行为覆盖；不冻结product fuse/repair geometry或yield guarantee |
| Physical technology/PHY | `TBD-blocking: OI-MEM-004/OI-PKG-*` | 无clock/strobe/training/SI/PI/thermal/KGD claim |

每个bank的128-bit contribution使用9-bit extended-Hamming SECDED metadata，selected gang合计72 bits/beat。Logical native interface必须携带`wcheck[71:0]`和`rcheck[71:0]`；partial `WSTRB`在full-contribution ECC下执行line-locked atomic RMW，old-data UE时禁止commit。SECDED只保证single-bit correction和double-bit detection，不能宣称检测所有三位以上错误；command/address/tag/queue需要独立保护策略。

Data plane开放前必须建立data/ECC validity：选择full zero-init并计算check bits，或使用带digest/format/validity evidence的preload。未初始化读取返回error，不能静默返回零。`DRAM_MODEL_V0_COMPAT`只用于500 MHz deterministic smoke regression，measurement point由`03-memory-and-dram-architecture.md`定义；它不是任何真实DRAM的tRCD、tCL、retention或PHY claim。Refresh状态至少记录debt、deadline、forced和overdue；baseline不声明self-refresh、power-down或retention。

## 8. `parameters.scala` 全量参数审计

本节“上游兼容值”专指 Ventus `parameters.scala@6811725...`，用于说明生成来源；第9节是项目再生成profile，而当前integration事实仍由reviewed SV决定。表中source值不能单独证明生成后的端口/行为。四类预期差异为`SPIKE_OUTPUT true->false`、`GVM_ENABLED env->false`、`CTA_SCHE_CONFIG.DEBUG true->false`与`depth_icachebuf 0->1`零宽防护；其余topology/cache/resource必须通过Scala-to-SV diff证明，而不能只凭声明视为一致。

### 8.1 执行拓扑、寄存器和前端

| 参数 | 当前值/派生值 | 作用 | LLM 相关判断 |
|---|---:|---|---|
| `num_sm` | 2 | SM/CU 数 | 主要 compute scaling knob；改变会触及冻结边界和 PPA |
| `num_warp` | 8 | 每 SM hardware warp slots | latency hiding 与 register/resource table 大小 |
| `num_thread` | 32 | 每 warp threads/lanes | 与 warp=32、1024-bit line、tensor mapping 对齐 |
| `SINGLE_INST` | false | 单指令注入调试模式 | 正常 inference 必须 false |
| `SPIKE_OUTPUT` | true | 携带/打印 Spike 对比信息 | functional diff 有用；synthesis/perf build 应 false |
| `INST_CNT` | true | source-level生成选项 | 当前 `GPU.sv` 的 `io_inst_cnt_0/1` 均绑零，不能作为性能证据；需要wrapper counter或修复生成源并重新过freeze/equivalence gate |
| `INST_CNT_2` | false | 双分类计数 | 与 `INST_CNT` 语义重叠，保持 false |
| `GVM_ENABLED` | env，默认 false | GVM 差分验证扩展 | 仅 diff build；代码要求 GVM=>SPIKE_OUTPUT |
| `MMU_ENABLED` | false | SV32 MMU/TLB | 当前静态 aperture 正确；不要为 batch=1 inference 打开 |
| `MMU_ASID_WIDTH` | `SV32.asidLen` | ASID width | MMU disabled 时仍影响 host bundle width |
| `wid_to_check` | 2 | 旧 debug filter | 当前注释掉过滤条件，属于 debug debt |
| `num_bank` | 4 | SGPR/VGPR bank count | matrix kernel 可能 bank conflict；不能无证据改为 8 |
| `num_collectorUnit` | 8 | operand collectors=warps | 随 warp 数线性增长 |
| `num_vgpr` | `128×8=1024` slots | physical VGPR resource | CTA occupancy 与 PPA 大项 |
| `num_sgpr` | `256×8=2048` slots | physical SGPR resource | CTA occupancy 与 scalar state |
| `depth_regBank` | `log2Ceil(1024/4)=8` | per-bank address width | 要求 VGPR slots 可被 banks 合法划分 |
| `regidx_width` | 5 | ISA base register index | 32 architectural registers |
| `regext_width` | 3 | Ventus extended register index | scoreboard space 256 entries |
| `num_cluster` | 1 | cluster count | 当前 2 SM 共用一个 cluster |
| `num_sm_in_cluster` | 2 | `num_sm/num_cluster` | 缺少 divisibility require |
| `depth_warp` | 3 | warp ID bits | `num_warp=1` 特判为 1 |
| `widSliceHigh` | 1 | register bank lookup slice | 依赖 bank 与 warp 编码，调 bank 时必须验证 |
| `depth_thread` | 5 | thread ID bits | 32 threads |
| `num_fetch` | 2 | 每次 fetch instruction 数 | 有 power-of-two assert |
| `icache_align` | 8 bytes | fetch alignment | `2×4B` instruction |
| `num_issue` | 1 | issue width | 仅改为 2 不会自动增加执行端口 |
| `size_ibuffer` | 2 | per-warp instruction queue depth | persistent kernel 分支/latency hiding 可受限 |
| `xLen` | 32 | scalar/vector element width | 当前精度事实的核心，FP32/int32 oriented |
| `instLen` | 32 | instruction width | RV32-style |
| `addrLen` | 32 | core address width | 4 GiB local space；wrapper 扩展到 system PA |
| `num_block` | 8 | resident workgroup slots/SM | 注释要求<=num_warp，但没有 assert |
| `num_warp_in_a_block` | 8 | max warps/workgroup | 最大 256 threads/workgroup |
| `num_lane` | 32 | execution lane alias | 当前等于 `num_thread`，wiki 的 16 已过时 |
| `num_icachebuf` | 1 | per-warp blocking I-cache buffer | `depth_icachebuf=0` 存在零宽风险 |
| `depth_icachebuf` | 0 | `log2Ceil(1)` | 应使用 `max(1, log2Ceil(...))` 或去除无效字段 |
| `num_ibuffer` | 2 | instruction buffer count | 与 `size_ibuffer` 容易混淆，应重命名 |
| `depth_ibuffer` | 1 | ibuffer index bits | 派生值 |
| `lsu_num_entry_each_warp` | 4 | 每 warp LSU shift-board entries | memory-level parallelism |
| `lsu_nMshrEntry` | 8 | pipeline LSU MSHR entries | 与 DCache MSHR=4 是不同层级，不应混淆 |

### 8.2 Cache、shared memory、TensorCore 与 TLB

| 参数 | 当前值/派生值 | 作用 | LLM 相关判断 |
|---|---:|---|---|
| `dcache_NSets` | 256 | L1D sets；也被 ICache 复用 | 64 KiB L1D/64 KiB L1I 每 SM |
| `dcache_NWays` | 2 | L1 ways | 调整会同时影响 I/D cache |
| `dcache_BlockWords` | 32 | 128-byte line | 必须>=32 lanes，SharedMem 有 require |
| `dcache_wshr_entry` | 4 | write-status entries | DCache 要求 MSHR>=WSHR |
| `dcache_SetIdxBits` | 8 | set index bits | 派生 |
| `BytesOfWord` | 4 | bytes/word | 由 32-bit 固定，但代码写死 32/8 |
| `dcache_WordOffsetBits` | 2 | byte offset | 派生 |
| `dcache_BlockOffsetBits` | 5 | word-in-line offset | 派生 |
| `dcache_TagBits` | 17 | `32-(8+5+2)` | 32-bit local address tag |
| `dcache_MshrEntry` | 4 | L1D MSHR | LLM streaming 可能不足，先测 stall |
| `dcache_MshrSubEntry` | 2 | secondary miss entries | `HasL1CacheParameters` 另有 hardcoded 4，需清理双源 |
| `num_sfu` | 8 | `num_thread/4` | softmax exp/rsqrt 吞吐关键，但需实测 |
| `sharedmem_depth` | 1024 | shared blocks | 形成 128 KiB/SM |
| `sharedmem_BlockWords` | 32 | shared block words | 与 cache line 耦合过强 |
| `sharemem_size` | 131072 bytes | LDS total/SM | GEMM/attention tile 的主要 on-chip 容量 |
| `l2cache_NSets` | 64 | L2 sets | 128 KiB total L2 |
| `l2cache_NWays` | 16 | L2 ways | 高相联度、较少 sets |
| `l2cache_BlockWords` | 32 | L2 line words | 128-byte beat/line |
| `l2cache_writeBytes` | 1 | internal write granularity parameter | 必须结合 L2 implementation 解读，不能理解成外部 1-byte port |
| `l2cache_memCycles` | 32 | downstream memory latency model | 与当前 DRAM 24/48-cycle model 没有自动一致性 |
| `l2cache_portFactor` | 2 | inclusive cache micro parameter | 需通过 scheduler 源码和 trace解释 |
| `l1cache_sourceBits` | 13 | `3+log2(4)+log2(256)` | source routing 宽度；cache 参数变化会改变接口 |
| `l2cache_cache` | case class | block/beat=128B、1 L2 | 直接决定 TL-like external width |
| `l2cache_micro` | case class | 2SM/8warp/cluster/cache micro | topology single source 的派生物 |
| `l2cache_micro_l` | case class | local cluster view | 强制 local cluster count=1 |
| `l2cache_params` | case class | inclusive cache + MMU flag | 核心接口类型依赖 |
| `l2cache_params_l` | case class | local version | cluster arbitration 依赖 |
| `tc_dim` | 32 thread=>4×8×4 | `TensorCoreFP32` matrix shape | 16 thread 会落入默认 2×2×2，缺显式 profile |
| `sig_length` | 33 | SIMT stack signature | debug/control parameter，与 LLM 无直接关系 |
| `num_cache_in_sm` | 2 | L1I + L1D | 顶层 assert 只支持 2 |
| `num_l2cache` | 1 | L2 slices | 扩为 2 会改变 external ports 和 routing |
| `l1tlb_ways` | 8 | L1 TLB ways | MMU disabled，不进入当前 datapath |
| `LDS_BASE` | `0x70000000` | local/shared half-open window `[0x70000000,0x70020000)` | 由LSU在external path前分流；不是DPA/system PA；若泄漏到raw A必须拒绝 |

### 8.3 CTA scheduler 与资源宽度

| 参数 | 当前值/派生值 | 作用 | 审计意见 |
|---|---:|---|---|
| `NUMBER_CU` | 2 | CTA scheduler CU count | 等于 SM 数 |
| `NUMBER_VGPR_SLOTS` | 1024 | allocator VGPR capacity | host metadata 必须不超限 |
| `NUMBER_SGPR_SLOTS` | 2048 | allocator SGPR capacity | 同上 |
| `NUMBER_LDS_SLOTS` | 131072 | allocator LDS bytes | 注释中的 TODO 应关闭 |
| `WG_ID_WIDTH` | 32 | workgroup ID | 足够大 |
| `WF_COUNT_MAX` | 8 | CU wavefront max | 等于 warp slots |
| `WF_COUNT_PER_WG_MAX` | 8 | per-WG wavefront max | 256 work-items |
| `WAVE_ITEM_WIDTH` | 10 | wavefront size field | 比 32 实需更宽，应说明 ABI 原因 |
| `MEM_ADDR_WIDTH` | 32 | CTA/core raw byte address | external DRAM仅接受高2位为0的30-bit DPA；local LDS另行core内分流 |
| `CU_ID_WIDTH` | 1 | `log2Ceil(2)` | 若 num_sm=1 会变 0，需 min-1 guard |
| `VGPR_ID_WIDTH` | 10 | slot index width | 派生 |
| `SGPR_ID_WIDTH` | 11 | slot index width | 派生 |
| `LDS_ID_WIDTH` | 17 | LDS index width | 128 KiB |
| `WF_COUNT_WIDTH` | 4 | count 0..8 | 派生 |
| `WF_COUNT_WIDTH_PER_WG` | 4 | count 0..8 | 派生 |
| `TAG_WIDTH` | 6 | 3-bit WG slot + 3-bit WF ID | num_block/warp 都必须 power-of-two 或重审 |
| `NUM_WG_DIM` | 1024 | max WG count per dimension | descriptor field upper bound |
| `NUM_WG_X`、`NUM_WG_Y`、`NUM_WG_Z` | 各 1024 | three dimension aliases | 三份重复定义，均直接派生自 `NUM_WG_DIM` |
| `WG_SIZE_X_WIDTH`、`WG_SIZE_Y_WIDTH`、`WG_SIZE_Z_WIDTH` | 各 11 | dimension field widths | 允许数值 0..1024，应保持同源派生 |
| `KNL_ASID_WIDTH` | SV32 ASID width | frozen top port width | 当前SV只声明未消费；MMU disabled时wrapper常量驱动0且不生成可写CSR |
| `CTA_SCHE_CONFIG.GPU.NUM_CU` | 2 | nested topology | 重复外层事实，应纯派生 |
| `NUM_WG_SLOT` | 8 | resident WG slots | 等于 `num_block` |
| `NUM_WF_SLOT` | 8 | resident WF slots | 等于 `num_warp` |
| `NUM_THREAD` | 32 | threads/WF | 等于 `num_thread` |
| `MMU_ENABLE` | false | scheduler MMU flag | 与全局一致 |
| `ASID_WIDTH` | SV32 ASID width | frozen top port width | 当前SV只声明未消费；保留port manifest但ABI不暴露可写字段 |
| `WG.NUM_THREAD_MAX` | 32 | host validation bound | 必须生成 capability |
| `WG.NUM_WF_MAX` | 8 | host validation bound | 同上 |
| `WG.NUM_LDS_MAX` | 131072 | per-WG LDS upper bound | 与 per-SM total 相同，容易使 occupancy=1 |
| `WG.NUM_SGPR_MAX` | 2048 | per-WG upper bound | 资源 validation |
| `WG.NUM_VGPR_MAX` | 1024 | per-WG upper bound | 资源 validation |
| `WG.NUM_PDS_MAX` | 131072 | `4096×32` per-WF private data max | 会消耗 external DRAM，不是 on-chip SRAM |
| `WF_TAG_WIDTH_UINT` | 6 | `{wg_slot,wf_id}` | 非 power-of-two 配置需重审 |
| `WG_BUFFER.NUM_ENTRIES` | 8 | pending workgroup buffer | 可成为 launch burst 上限 |
| `RESOURCE_TABLE.NUM_RESULT` | 2 | allocator 结果候选数 | 冻结为 2；源码只允许 1 或 2 |
| `CTA_SCHE_CONFIG.DEBUG` | true | CTA debug logic | 应进入 build flavor，而非架构常量 |

为保持与 nested object 源码符号逐名可检索，上表涉及的完整 leaf symbol 还包括：`NUM_CU`、`NUM_ENTRIES`、`NUM_THREAD_MAX`、`NUM_WF_MAX`、`NUM_LDS_MAX`、`NUM_SGPR_MAX`、`NUM_VGPR_MAX`、`NUM_PDS_MAX`、`NUM_WG_DIM_MAX`、`WF_TAG_WIDTH`、`NUM_RESULT` 与 `DEBUG`。这些名称必须在未来 manifest 中以 qualified path 导出，避免 `GPU.NUM_CU` 与顶层 `NUMBER_CU` 等近义字段混淆。

### 8.4 JSON 导出实现审计

`ParametersToJson` 与 `ParamPrintApp` 不属于硬件参数本身，但直接影响可复现性：

| 实现 | 当前行为 | 风险 | 配套文件处理 |
|---|---|---|---|
| Scala reflection | 遍历 `parameters` 所有 member | compiler/version 相关；可能导出非预期方法 | 删除 reflection，逐 key 显式编码 |
| Exception handling | 任意异常静默忽略 | 参数缺失不报错，产生不完整 manifest | 不捕获写出异常，fail-closed |
| Nested object | 直接跳过 module | CTA nested 参数不会完整导出 | 使用 qualified path 显式 flatten |
| Complex case class | fallback `toString` | 不是稳定 machine-readable schema | 不导出不稳定 `toString`，只导出构造输入 primitive |
| `var num_warp/thread` | runtime mutable singleton | elaboration 中途变化会产生不一致派生值 | 改为 immutable getter 和 validation |
| Output path | 任意 filename/工作目录 | build artifact 位置不稳定 | 为兼容保留 caller path；构建规则必须传 run manifest canonical path |
| Error output | emoji + print stack | 不适合 EDA machine log | 删除 emoji/吞错；异常交给调用方形成 nonzero exit |

## 9. 独立 `parameters.scala` 冻结设计

### 9.1 设计原则

配套文件 `parameters.scala` 采用以下已执行原则：

1. **系统 profile 与 Ventus core 参数分层。** `GpgpuChipletsFixedProfile` 保存模型、量化、DRAM、region 和 KPI 元数据；`object parameters` 保持 Ventus 既有公开名称。
2. **单一 immutable config。** 删除 `var num_warp/num_thread` 与环境变量控制；同一源码只表达一个 profile 和一个 build flavor。
3. **兼容现有 import surface。** `num_sm`、`dcache_NSets`、`CTA_SCHE_CONFIG`、`ParametersToJson.saveToJson` 和 `ParamPrintApp` 等现有入口全部保留。
4. **显式 validation。** topology、bank、cache、width、DRAM geometry、region sum、模型 head 关系和 build flag 在对象初始化时 fail-fast。
5. **显式、版本化 manifest。** 不再用 Scala reflection 枚举成员；JSON key 逐项编码、稳定排序，I/O 失败直接抛出。
6. **不把 W8 storage 伪装成 native W8 compute。** `NativeInt8Execution=false`，并把反量化模式写入 manifest。
7. **不在 core 参数文件中实现 DRAM。** DRAM 常数是跨资产一致性元数据，真实 controller/blackbox 参数仍应由对应 schema 生成。

### 9.2 冻结 Ventus profile

| 参数组 | 参数 | 冻结值 |
|---|---|---:|
| Identity | `PROFILE_ID` | `gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3` |
| Identity | `BUILD_FLAVOR_ID` | `rtl-regression` |
| Topology | `num_sm/num_cluster/num_sm_in_cluster` | `2/1/2` |
| SIMT | `num_warp/num_thread/num_lane` | `8/32/32` |
| Frontend | `num_fetch/num_issue/size_ibuffer` | `2/1/2` |
| Register | `num_bank/num_vgpr/num_sgpr` | `4/1024/2048` |
| Workgroup | `num_block/num_warp_in_a_block` | `8/8` |
| LSU | per-warp entries / total MSHR | `4/8` |
| L1D | sets/ways/block-words/MSHR/sub-MSHR/WSHR | `256/2/32/4/2/4` |
| LDS | depth/block-words/bytes | `1024/32/131072` |
| L2 | slices/sets/ways/block-words | `1/64/16/32` |
| L2 model | write-bytes/mem-cycles/port-factor | `1/32/2` |
| TensorCore | `tc_dim` | `Seq(4,8,4)` |
| TLB/MMU | `l1tlb_ways/MMU_ENABLED` | `8/false` |
| Address/data | `addrLen/xLen/instLen` | `32/32/32` |
| Cache count | `num_cache_in_sm/num_l2cache` | `2/1` |
| CTA | `WG_BUFFER.NUM_ENTRIES/RESOURCE_TABLE.NUM_RESULT` | `8/2` |

派生容量保持：L1I=64 KiB/SM、L1D=64 KiB/SM、LDS=128 KiB/SM、L2=128 KiB total、cache line=128 bytes。P1 的 W8 storage 只改变 memory image 和 kernel 行为，不改变这些 core 值。

### 9.3 冻结 build flavor

| Flag | 冻结值 | 工程含义 |
|---|---:|---|
| `SINGLE_INST` | false | 正常 instruction stream |
| `SPIKE_OUTPUT` | false | performance/regression 构建不输出 Spike payload |
| `INST_CNT` | true | 保留基本 instruction counter |
| `INST_CNT_2` | false | 不启用语义未冻结的第二 counter |
| `GVM_ENABLED` | false | 不由环境变量改变 elaboration |
| `MMU_ENABLED` | false | 使用固定 device-local aperture |
| `CTA_SCHE_CONFIG.DEBUG` | false | 关闭 CTA debug payload |

需要 Spike/GVM 差分验证时，应由独立、可追踪的验证构建文件产生，不允许在此文件中读取 `RTL_GVM_ENABLED` 后静默改变同一 profile。Icarus Verilog 和 Verilator 若用于后续验证，必须显式解析到服务器用户 `s8` 原生安装的可执行文件；该约束不改变冻结 Scala 参数。

### 9.4 完整文件与兼容边界

完整 source authority 位于服务器 `/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala`。它不是本文内的示例代码片段，包含：

- `GpgpuChipletsFixedProfile` 的执行阶段/模式、模型 revision/size/结构、量化、MEM1G_4H geometry、30-bit DPA、region、KPI 与数据集 revision；
- 完整 `object parameters`，保留当前 Ventus 的全部常用直接参数、派生参数、L2 case-class constructors 和 CTA nested objects；
- `ParametersToJson.extractAllParameters/saveToJson` 与 `ParamPrintApp`；
- 显式 JSON encoder，消除 reflection 对无参方法执行、副作用吞错和编译器成员顺序的依赖；
- `depth_icachebuf=max(1,log2Ceil(1))=1`，避免单 entry buffer 产生零宽 `UInt`；
- unsupported `num_thread` 直接抛错，不再静默落入 `tc_dim=Seq(2,2,2)`。

配套文件故意不加入 native FP16/INT8 capability Boolean 来驱动 RTL，因为 capability 必须来自 execution unit、ISA、compiler、OpenCL exposure 和验证证据的共同闭环。Manifest 中的 `NativeInt8Execution=false` 只是事实声明。

### 9.5 冻结 validation

| 关系 | 冻结断言 |
|---|---|
| Topology | `num_sm==2`；`num_cluster==1`；`num_sm % num_cluster==0` |
| SIMT | `num_warp==8`；`num_thread==32`；warp/thread/bank/fetch 均为 power-of-two |
| Workgroup | `num_block<=num_warp` |
| Execution | `num_issue==1`；`tc_dim==Seq(4,8,4)` |
| Cache/LDS | sets/ways/block-words 为 power-of-two；`dcache_BlockWords>=num_thread` |
| Queue | `dcache_MshrEntry>=dcache_wshr_entry` |
| Register | VGPR/SGPR 数量均可被 register-bank 数整除 |
| Cache topology | `num_cache_in_sm==2`；`num_l2cache==1` |
| Debug | `GVM_ENABLED=>SPIKE_OUTPUT`；全部 build flags 等于第 9.3 节 |
| Execution mode | batch=1、active sequence=1；training/fine-tuning/multi-request serving 全部关闭 |
| Model | 精确 matrix/non-matmul/total parameter count；hidden/head=head-dim；Q heads 可整除 KV heads；project context 不超过官方 8192-token 上限 |
| Quantization | group-size power-of-two；精确 scale count 与 packed image；zero-point=0；range=`[-127,127]` |
| DRAM | `4x256 MiB=1 GiB`；`4x2x8=64 banks`；每个aligned beat在一个layer/group gang内跨`8 banks x 128-bit` contributions |
| DPA | 30-bit aperture；byte-in-bank/bank+chunk/layer/group/column/row位域严格为`0:3/4:6/7:8/9/10:19/20:29`；aligned-line proof与每line 128-byte-lane proof必须同时成立 |
| Queue/refresh/repair | shared AXI contexts/max read/max write=`24/24/24`且总占用不超过24；memory-op queue seed=`32`；refresh debt/deadline/forced/overdue；scrub issue seed=`4096`；modeled repair seeds=`2 rows/bank + 1 TSV path/slice`均不得提升为product guarantee |
| Region | 384,618,240-byte W8 image 和 83,886,080-byte KV 分别装入 416/96 MiB region；七个 region 总和严格等于 1024 MiB，end exclusive=`0x4000_0000` |

### 9.6 Manifest 最小 provenance

每次 Chisel elaboration、Verilog generation、simulation、synthesis 和 P&R evidence 必须同时归档：

~~~yaml
profile_id: gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3
parameter_schema_version: 3
build_flavor_id: rtl-regression
execution_stage: inference
execution_mode: batch1-device-local-forward-only-autoregressive
active_sequences: 1
ventus_source_commit: 681172541a8a34ffb43c483a19c075acbc11a4eb
source_scope_status_sha256: <from-source_manifest.json>
source_scope_tracked_diff_sha256: <from-source_manifest.json>
source_content_aggregate_sha256: <from-source_manifest.json>
generator_script_sha256: <from-source_manifest.json>
parameter_source_sha256: <from-source_manifest.json>
tool_versions: <chisel-scala-mill-java-verilator-make>
generation_tool_artifact_hashes: <chisel-plugin-scala-compiler-firtool-java-from-source_manifest.json>
verification_tool_artifact_hashes: <verilator-make-cxx-from-verification_manifest.json>
module_manifest_sha256: <from-generation_manifest.json>
generated_top_sha256: <from-generation_manifest.json>
verification_manifest_sha256: <release-bundle-index>
p0_revision: 0bd21da7698eaf29a0d7de3992de8a46ef624add
p1_revision: a10cc1512eabd3dde888204e902eca88bddb4951
p1_parameters: 361821120
p1_packed_weight_image_bytes: 384618240
p1_fp32_model_bytes: 1447284480
p1_kv_bytes: 83886080
dram_profile_id: MEM1G_4H
dram_capacity_mib: 1024
dram_data_dies: 4
dram_capacity_per_data_die_mib: 256
dram_total_banks: 64
dram_dpa_bits: 30
clock_mhz: 500
~~~

## 10. 性能 KPI 冻结

MLPerf 将 prompt processing 与 token generation 分别用 TTFT 和 TPOT/ITL 描述；本报告据此分别冻结 warm TTFT、decode TPS 与 ITL。[MLCommons MLPerf Inference](https://docs.mlcommons.org/inference/index_gh/)

### 10.1 测量口径

| 项目 | 冻结定义 |
|---|---|
| Clock | 500 MHz；RTL simulation 用 cycle count 换算 |
| Batch | 1 |
| Sampling | greedy argmax；temperature、top-k、top-p 全部关闭 |
| Warm model | P1 384,618,240-byte image、RoPE table 和 runtime metadata 已驻留，provisioning fence 完成 |
| TTFT start/stop | 完整 launch descriptor 被接受，到第一个有效 output token 写入 completion buffer |
| Decode interval | 第一个 token 后相邻有效 token 的间隔 |
| Decode TPS | P0/P1 分别对 128/256 个新 token 的有效 decode intervals 计算，不含 TTFT |
| Runs | 5 次 warm-up；随后 30 次 measured runs |
| Percentile | nearest-rank；p95 对 30 个样本取排序后第 29 个 |
| Provision-only | 单独测量完整 image load、integrity/status 与 fence；不含 launch/first output；P0/P1 upper bound 分别为 100/1000 ms |
| Cold end-to-end | 非驻留模型，从 host submit 到 first output；目标 `TBD-blocking: OI-PERF-007`，不得短于 provision-only + warm components |
| Failure | ECC uncorrectable、first-fault、watchdog/forward-progress timeout、wrong token、stale/wrong-sequence completion或incomplete output均计failed run，不得删除；当前raw GPGPU port没有poison/error sideband，不得虚构该信号 |

### 10.2 冻结 acceptance matrix

| Profile | Model/precision | Prompt/output | Correctness gate | Performance gate |
|---|---|---:|---|---|
| `KPI-P0-CORRECTNESS` | stories15M FP32 | prompts 1/16/64/128；output<=128 | greedy token 全等；operator `atol<=1e-5, rtol<=1e-4` | 全部 case 通过 |
| `KPI-P0-PERF` | stories15M FP32 | 128/128 | 与 correctness build 同 token sequence | warm TTFT `<=200 ms`；decode `>=100 token/s` |
| `KPI-P1-CORRECTNESS` | SmolLM2-360M W8 storage + FP32 execute | prompts 1/32/128/256；output<=256 | 对同 W8 format CPU reference：greedy token 全等；Wikitext perplexity 增幅 `<=1.00%` | 全部 case 通过 |
| `KPI-P1-PERF` | 同上 | 256/256，context cap=1024 | 与 correctness build 同 token sequence | warm TTFT `<=5000 ms`；decode `>=10 token/s`；median ITL `<=100 ms`；p95 ITL `<=150 ms` |
| `KPI-PROVISION-ONLY` | P0/P1 image + manifest/status/fence | 60,816,028 / 384,618,240 bytes | 全部B terminal response、byte count、model/profile/revision、region、memory/ECC validity与provision fence通过；baseline无on-chip cryptographic hash | P0/P1 `<=100/1000 ms`；无开销 payload 下界 `0.608/0.385 GB/s` |
| `KPI-COLD-E2E` | 非驻留 P0/P1 | 对应冻结 prompt/output | 与 warm correctness gate 相同 | `TBD-blocking: OI-PERF-007`；组成项与 margin 可追踪 |
| `KPI-MEM-SEQ-RD` | 1 GiB/64-bank sequential read | 128-byte aligned、full-line、INCR、init complete、clean thermal/fault state | 30-bit full-range bijection、bank/group/layer、ECC/RAS/ordering通过并报告refresh开销 | sustained user payload `>=38.4 GB/s`；write/mixed/random/RMW/RAS另行报告，不得按64 GB/s peak判pass |

这些门限是已冻结但尚未实证的 design targets。P1 256-token prefill 下界为 185.25 GFLOP，5 s 要求至少 37.1 GFLOP/s effective；10 token/s 的 weight-only compute 下界为 7.24 GFLOP/s，weight+full-context-KV traffic 约 4.69 GB/s。容量和 bandwidth 均具余量不代表 kernel utilization 已满足。

### 10.3 质量与性能失败后的处理

任一 P0 gate 失败，禁止启动 P1 validation；任一 P1 gate 失败，本 profile 判定未达标。允许优化 converter、layout、kernel fusion、software scheduling、64-bank gang arbitration 和顶层 wrapper，但不得自动改变模型 revision、W8 format、context、MEM1G_4H geometry、SM/warp/thread 或 KPI。若冻结参数不可实现，必须建立新 decision record 与新 profile ID，不能无版本迁移地覆盖 v3。

## 11. 冻结决策清单

| Decision ID | 冻结结果 | 明确排除 | 直接后果 |
|---|---|---|---|
| `DEC-LLM-001` 执行阶段 | batch-1、device-local、forward-only autoregressive inference | pretraining、SFT、LoRA/QLoRA、multi-request serving | 只实现 forward operators、单 sequence KV 与 greedy sampling |
| `DEC-LLM-002` 模型层级 | P0 stories15M + P1 SmolLM2-360M-Instruct | 135M active target、0.5B、1B+ | P0 是 bring-up gate，361.82M P1 是唯一 architecture target |
| `DEC-LLM-003` 精度 | P0 FP32；P1 W8 storage + FP32 dequant/activation/KV/accumulation | FP16/BF16 arithmetic、W8A8、W4 | 容量闭合，不声明 native low-precision throughput |
| `DEC-LLM-004` DRAM | `MEM1G_4H`，1 GiB，4x256 MiB、16 banks/die、64 banks、30-bit DPA | 2 GiB、8-high、多 stack | bank-group、region、queue、refresh 与 address mapping 全部联动 |
| `DEC-LLM-005` GPGPU freeze | 2 SM、8 warp slots/SM、32 threads/warp、现有 FP32 core | SM/cache scale-up 与 mixed-precision rearchitecture | 只允许软件/kernel 和外部 wrapper 优化；结构数不作为 sustained occupancy/throughput 证据 |
| `DEC-LLM-006` KPI | 第 10.2 节 P0/P1/MEM 绝对门限 | 把 P0 的 100 token/s 复制到 P1 | 结果必须带 model revision/profile/build/clock provenance |
| `DEC-AUTH-001` Ventus事实源 | server `parameters.scala`/Chisel为source authority；经门禁生成的`rtl/gpgpu`及四类manifest为integration-instance projection | 手改generated SV、忽略dirty-source provenance、继续使用287-module旧投影 | source、idea、parameter manifest、module hashes、hierarchy/port或验证结果不一致时阻断G0/G4；受控联合修正后原子再生成 |

## 12. 冻结设计的实施与证据顺序

~~~text
G0_MODEL_FREEZE
  checkpoint/config/tokenizer/license/revision/size
  exact operator graph and context cap

G1_CPU_REFERENCE
  deterministic greedy decode
  per-layer tensor dumps

G2_KERNEL_CONFORMANCE
  GEMV/GEMM, norm, RoPE, attention, softmax, MLP, argmax
  Spike -> Verilator -> Xcelium equivalence

G3_MEM1G_GEOMETRY
  30-bit DPA full-range bijection
  layer/bank-group/slice/row/column coverage
  64-bank refresh/ECC/RMW/init/scrub and optional repair-profile evidence

G4_P0_END_TO_END
  stories15M FP32 exact-token comparison

G5_P1_NUMERICAL
  SmolLM2-360M W8/FP32 layer and token comparison
  262,144-token perplexity gate

G6_PERFORMANCE_VALIDATION
  P1 256/256 TTFT/ITL/TPS
  1 GiB stream/mixed sustained bandwidth

G7_LOCAL_RELEASE
  report/Scala/manifest consistency
  no server promotion in this change
~~~

每个 gate 必须记录：model revision/size、converter version、weight format、Ventus profile ID、build flavor、compiler revision、kernel build ID、DRAM profile、clock、simulator、prompt/output tokens 和 sampling policy。

## 13. 风险登记

| Risk | 严重度 | 说明 | 关闭证据 |
|---|---:|---|---|
| R-P1-COMPUTE | critical | 360M prefill 下界185.25 GFLOP，2-SM utilization 可能无法满足5 s | FP32/TensorCore microbenchmark 与 end-to-end trace |
| R-PRECISION-GAP | critical | W8 仅存储；当前 core 无 native INT8 dot-product 证据 | converter/dequant/kernel/FP32 reference closure |
| R-SOFTWARE-STACK | critical | 无可直接运行 Transformers 的 device runtime | operator library + converter + scheduler + reference |
| R-KPI-UNPROVEN | critical | P1 5 s TTFT/10 TPS 尚未实证 | measured roofline and P1 trace |
| R-BANK-GROUP-DECODE | high | 新增 `dpa[9]`，错误 decode 会造成 alias | 30-bit bijection 与 boundary tests |
| R-REFRESH-SCALE | high | refresh interval/block=`3900/32`仅是独立deterministic model seeds；尚无product retention/deadline或与bank count的因果模型 | bank-group refresh/debt/overdue/forward-progress tests与physical-memory collateral |
| R-PERSISTENT-KERNEL | high | host per-op launch 难以满足100 ms median ITL | persistent/fused execution evidence |
| R-WEIGHT-BANDWIDTH | high | 每 token 读取366.80 MiB image | bytes/token counters and sustained DRAM |
| R-TENSORCORE-MAPPING | high | TensorCore shape 已知但吞吐和编译映射未知 | instruction-level microbenchmark |
| R-DRAM-PHYSICAL-CLAIM | high | 4x256 MiB stack 仍是 behavioral blackbox | real memory/package collateral |
| R-L2-TOO-SMALL | medium | 128 KiB L2 无法保留 layer weights | cache/tile trace |
| R-ADDR-32BIT | high/controlled | raw A可表达4 GiB而DPA仅30 bit；若截断高位或泄漏LDS `[0x70000000,0x70020000)` 会alias错误target | high-bit reject、LDS isolation、65-bit no-wrap与full-map proof |
| R-QUANT-QUALITY | high | 360M group-64 W8 质量尚未测量 | 262,144-token fixed-corpus delta<=1.00% |
| R-FULL-DOWNSTREAM-STALE | critical/open | 现有PRD/arch_spec/MAS早于2026-07-15 parameter/RTL consistency revision | 从73项source set全量重生成并做SV-port/requirement/clock/reset/software/provenance/DFT semantic diff |

## 14. 检索记录与主要来源

检索日期：2026-07-10 至 2026-07-11。

### 14.1 项目内来源

- 决策前工作负载、模型、精度、DRAM 与 Ventus 参数规划：本冻结说明的研究基础。
- `Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/filelist.f` 与 `top/GPU.sv`：当前实例module closure、端口、层级、常量绑定和reset的直接证据。
- `Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala`：核验可再生成profile；不覆盖当前SV实例事实。
- `Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/idea/*.md`：主文档、领域规范、参数 annex 与操作文档的模块化输入集合；架构合同以主文档、`SYS` requirements 和领域规范为准。
- Babel wiki 的 LLM dataflow、KV、Roofline 笔记：仅作背景，关键值回到源码和官方模型 config。

### 14.2 外部主要来源

- [Ventus GPGPU official repository](https://github.com/THU-DSP-LAB/ventus-gpgpu)
- [Ventus development environment](https://github.com/THU-DSP-LAB/ventus-env)
- [karpathy/llama2.c](https://github.com/karpathy/llama2.c/tree/350e04fe35433e6d2941dce5a1f53308f87058eb)
- [karpathy/tinyllamas](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add)
- [TinyStories paper](https://arxiv.org/abs/2305.07759)
- [SmolLM2-360M-Instruct model card](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct)
- [SmolLM2-360M config](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct/blob/a10cc1512eabd3dde888204e902eca88bddb4951/config.json)
- [SmolLM official repository](https://github.com/huggingface/smollm)
- [Qwen2.5-0.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct)
- [OSI Open Source AI Definition](https://opensource.org/ai/open-source-ai-definition)
- [Hugging Face model memory anatomy](https://huggingface.co/docs/transformers/en/model_memory_anatomy)
- [Training Compute-Optimal Large Language Models](https://arxiv.org/abs/2203.15556)
- [PagedAttention/vLLM](https://arxiv.org/abs/2309.06180)
- [FlashAttention](https://arxiv.org/abs/2205.14135)
- [SmoothQuant](https://arxiv.org/abs/2211.10438)
- [GPTQ](https://arxiv.org/abs/2210.17323)
- [Berkeley Roofline](https://www2.eecs.berkeley.edu/Pubs/TechRpts/2008/EECS-2008-134.pdf)
- [MLPerf Inference documentation](https://docs.mlcommons.org/inference/index_gh/)
- [OpenCL C specification](https://registry.khronos.org/OpenCL/specs/unified/html/OpenCL_C.html)
- [Salesforce/WikiText fixed dataset revision](https://huggingface.co/datasets/Salesforce/wikitext/tree/b08601e04326c79dfdd32d625aee71d232d685c3)

## 15. 最终冻结组合与一致性矩阵

~~~yaml
fixed_design_baseline:
  schema_version: 3
  profile_id: gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3

  execution:
    stage: inference
    mode: batch1-device-local-forward-only-autoregressive
    batch: 1
    active_sequences: 1
    sampling: greedy_argmax
    training_enabled: false
    finetuning_enabled: false
    multi_request_serving_enabled: false

  p0_model:
    id: karpathy/tinyllamas/stories15M.bin
    repository_revision: 0bd21da7698eaf29a0d7de3992de8a46ef624add
    checkpoint_bytes: 60816028
    trainable_parameters: 15191712
    checkpoint_fp32_words: 15204000
    precision: fp32
    context_tokens: 256
    benchmark_prompt_tokens: 128
    max_new_tokens: 128
    purpose: functional_golden

  p1_model:
    id: HuggingFaceTB/SmolLM2-360M-Instruct
    repository_revision: a10cc1512eabd3dde888204e902eca88bddb4951
    architecture: LlamaForCausalLM
    source_checkpoint_bytes: 723674912
    parameters: 361821120
    full_fp32_model_bytes: 1447284480
    layers: 32
    hidden_size: 960
    intermediate_size: 2560
    attention_heads: 15
    kv_heads: 5
    head_dim: 64
    vocab_size: 49152
    official_max_context_tokens: 8192
    tied_word_embeddings: true
    context_tokens: 1024
    benchmark_prompt_tokens: 256
    max_new_tokens: 256
    purpose: architecture_target

  quantization:
    target: matmul_weights_only
    quantized_matmul_weight_count: 361758720
    fp32_non_matmul_parameter_count: 62400
    fp32_scale_count: 5652480
    packed_weight_image_bytes: 384618240
    format: symmetric_signed_int8
    range: [-127, 127]
    zero_point: 0
    group_size: 64
    group_axis: input_dimension_per_output_row
    rounding: round_to_nearest_even
    scale: fp32_per_group
    all_zero_group_scale: 1.0
    layout: output_row_major_int8_payload_separate_fp32_scale_plane
    activation: fp32
    kv_cache: fp32
    accumulation: fp32
    non_matmul_parameters: fp32
    dequantization: tile_wise_before_fp32_execution
    native_int8_execution: false
    full_fp32_weight_mirror_in_device_dram: false

  dram:
    profile: MEM1G_4H
    claim_boundary: project_defined_logical_model_no_hbm_wideio_dfi_compliance
    clock_mhz: 500
    stack_count: 1
    base_interface_dies: 1
    data_dies: 4
    user_capacity_mib: 1024
    capacity_per_data_die_mib: 256
    bank_groups_per_data_die: 2
    banks_per_data_die: 16
    banks_per_group: 8
    total_banks: 64
    capacity_per_bank_mib: 16
    system_pa_profile: ADDRMAP_V1
    system_pa_base_authority: address_map.yaml
    system_pa_base_mirror: "0x0000_0000_0000_0000"
    system_pa_alignment_bytes: 1073741824
    dpa_base: "0x0000_0000"
    dpa_bits: 30
    aperture_end_exclusive: "0x4000_0000"
    byte_in_beat_bits: [0, 6]
    byte_in_bank_contribution_bits: [0, 3]
    bank_within_group_and_beat_chunk_bits: [4, 6]
    data_die_layer_bits: [7, 8]
    bank_group_bit: 9
    column_bits: [10, 19]
    row_bits: [20, 29]
    rows_per_bank: 1024
    columns_per_bank: 1024
    bytes_per_bank_contribution: 16
    lockstep_banks_per_selected_gang: 8
    bank_contribution_bits: 128
    tsv_payload_bits: 1024
    axi_beat_bytes: 128
    byte_mask_bits: 128
    ecc_check_bits_per_slice: 9
    ecc_check_bits_per_beat: 72
    logical_native_check_sideband: { wcheck_bits: 72, rcheck_bits: 72 }
    axi_transaction_slots_shared: 24
    axi_max_read_transactions: 24
    axi_max_write_transactions: 24
    combined_read_write_context_occupancy_max: 24
    hard_read_write_partition: false
    memory_operation_queue_depth_seed: 32
    read_return_buffer_depth: "TBD-blocking: OI-MEM-002"
    maintenance_reserve: "TBD-blocking: OI-MEM-002"
    internal_axi_max_burst_beats: 16
    internal_axi_max_burst_bytes: 2048
    axi_boundary_bytes: 4096
    axi_project_profile:
      burst: INCR_only
      internal_size_encoding: 7
      internal_alignment_bytes: 128
      cache: "0010_normal_noncacheable_nonbufferable"
      lock: 0
      qos: 0
      region: 0
      user_width: 0
      one_live_transaction_per_numeric_id_across_read_write: true
      one_active_write_data_burst_global: true
      read_beat_interleaving: false
      decode_miss_response: DECERR
      known_target_fault_response: SLVERR
    hipi_width_conversion:
      status: selected_with_final_clause_evidence_blocker
      standard_side_beat_bytes: 16
      standard_side_size_encoding: 4
      standard_side_beats_min: 8
      standard_side_beats_max: 128
      standard_side_beats_multiple: 8
      internal_side_beat_bytes: 128
      pack_ratio: 8
      full_write_strobe_required: true
    behavioral_profile:
      id: DRAM_MODEL_V0_COMPAT
      status: deterministic_smoke_seed_not_product_timing
      read_row_hit_cycles: 24
      read_row_miss_cycles: 48
      write_commit_cycles: 20
      read_write_turnaround_cycles: 4
      refresh_interval_cycles_per_layer: 3900
      refresh_block_cycles: 32
      scrub_issue_interval_idle_cycles: 4096
    refresh_state: [debt, deadline, forced, overdue]
    scrub_contract: model_seed_plus_product_deadline_bandwidth_power_pause_resume_progress
    modeled_repair_seeds:
      spare_rows_per_bank: 2
      spare_tsv_paths_per_slice: 1
      product_capability_claim: false
    initialization: data_and_ecc_valid_before_access_uninitialized_read_is_error
    partial_write: atomic_line_locked_rmw_old_data_ue_aborts_commit

  memory_regions:
    weight: { offset: "0x0000_0000", size_mib: 416 }
    kv: { offset: "0x1A00_0000", size_mib: 96 }
    activation_workspace: { offset: "0x2000_0000", size_mib: 192 }
    token_input_output: { offset: "0x2C00_0000", size_mib: 16 }
    runtime_metadata: { offset: "0x2D00_0000", size_mib: 16 }
    diagnostic_buffer: { offset: "0x2E00_0000", size_mib: 32, first_fault_authority: false }
    reserved_guard: { offset: "0x3000_0000", size_mib: 256 }
    total_mib: 1024
    end_exclusive: "0x4000_0000"

  ventus:
    source_commit: 681172541a8a34ffb43c483a19c075acbc11a4eb
    build_flavor: rtl-regression
    sm: 2
    clusters: 1
    warps_per_sm: 8
    threads_per_warp: 32
    register_banks: 4
    issue_width: 1
    dcache_sets_ways_block_words: [256, 2, 32]
    dcache_mshr_submshr_wshr: [4, 2, 4]
    shared_memory_kib_per_sm: 128
    l2_slices_sets_ways_block_words: [1, 64, 16, 32]
    l2_total_kib: 128
    tensorcore_dimension: [4, 8, 4]
    mmu_enabled: false
    core_rearchitecture: not_in_profile_v3_requires_versioned_architecture_change_and_full_regeneration

  build_flags:
    single_inst: false
    spike_output: false
    inst_cnt: true
    inst_cnt_2: false
    gvm_enabled: false
    cta_debug: false

  acceptance:
    p0_warm_ttft_ms_max: 200
    p0_decode_tokens_per_second_min: 100
    p1_warm_ttft_ms_max: 5000
    p1_decode_tokens_per_second_min: 10
    p1_median_itl_ms_max: 100
    p1_p95_itl_ms_max: 150
    p0_provision_only_ms_max: 100
    p1_provision_only_ms_max: 1000
    p0_cold_e2e_ms_max: "TBD-blocking: OI-PERF-007"
    p1_cold_e2e_ms_max: "TBD-blocking: OI-PERF-007"
    dram_sustained_payload_gb_per_second_min: 38.4
    quantized_perplexity_relative_increase_percent_max: 1.00
    measured_runs: 30
    warmup_runs: 5

  evaluation:
    dataset: Salesforce/wikitext
    dataset_revision: b08601e04326c79dfdd32d625aee71d232d685c3
    config: wikitext-2-raw-v1
    split: validation
    tokenizer: p1_fixed_revision
    token_count: 262144
    block_tokens: 1024
~~~

| 一致性对象 | 必须相等的 authority value |
|---|---|
| 本报告与 Scala | profile/execution mode/model revision/size、W8 image、MEM1G geometry、DPA、regions、KPI |
| Scala 与 parameters JSON | schema/profile/build ID 及全部显式导出参数 |
| DRAM geometry 与 address map | 1 GiB、4 layers、2 bank groups/layer、64 banks、30-bit DPA |
| Converter 与 runtime | group-64 signed W8、FP32 scale plane、384,618,240-byte image、80 MiB KV |
| Simulation 与 implementation | source revision、clock、build flavor、model/DRAM profile |
| KPI evidence 与 model artifact | exact revision、prompt/output、sampling、run count |

该组合的本质是：**P0 用 stories15M FP32 证明系统正确性，P1 用 SmolLM2-360M W8-storage/FP32-execute 消化 MEM1G_4H 的容量能力；容量升级不授权修改 GPGPU core，也不把 0.5B/W4、训练或多请求 serving 自动纳入目标。**

## 16. 服务器同步与 RTL 生成验证记录

初始验证日期为2026-07-11；当前source、generated SV与全系统复核日期为2026-07-15。验证对象包括服务器端模块化idea文档集、JSON/SVG、本冻结说明、current SV/filelist、Chisel/Scala source authority、partition/verification scripts与四类生成manifest。2026-07-11和2026-07-14的projection结论只能按各自历史revision解释。

| 检查 | 结果 | 验证事实 |
|---|---|---|
| Architecture projection | SUPERSEDED | 2026-07-11时主入口、profile v2、`SYS-001..SYS-075`和历史63项artifact曾一致；当前revision为profile v3、`SYS-001..SYS-081`和73项artifact，并增加software/aux-port/power/provenance blockers，旧PRD/arch_spec/MAS整体stale |
| SVG source/render | PASS | 三张唯一 SVG 源资产 XML 可解析、`rsvg-convert` 渲染成功，主文档与 overview 的 Markdown asset links 有效，无旧 512 MiB/32-bank 投影 |
| Chisel/Scala 全模块编译 | PASS | 服务器正式工作树执行 `./mill -i ventus[6.4.0].compile` 返回 0 |
| Object initialization | PASS | `ParamPrintApp` 成功；model/quantization/DRAM/DPA/region/Ventus `require` 全部执行 |
| Explicit parameter manifest | PASS | profile v3导出264个稳定排序键；`GpgpuChipletsFixedProfile`公开常量采用显式key编码，I/O或profile不一致fail closed |
| Current SystemVerilog closure | PASS | `filelist.f`为285个unique/existing entry，对应285个unique source module且one module/file；filelist/GPU hashes为`6413c498...50e7`/`553a79a8...1322` |
| Current functional partitioning | PASS | top/scheduler/pipeline/cache/memory/compute/support=`7/28/57/42/13/57/81`；总计285 |
| Generated provenance | PASS | root/per-partition filelists、module/source/size manifest、parameter manifest、完整generation log与verification manifest均归档于`rtl/`；source manifest绑定Scala/Chisel/firtool/Java artifacts，verification manifest绑定Verilator/Make/C++ compiler executables |
| Elaboration warning ledger | OPEN | 26 条 dynamic-index width warning 已保留；不得因生成或 lint 通过而视为关闭 |
| Verilator full-top validation | PASS | 用户`s8`的Verilator 5.050对285-entry filelist、top `GPU`完成`--lint-only`，并用`--cc`生成后以GNU Make `-j2`编译完整C++ model backend；命令与logs进入verification manifest |
| Current raw-port semantics | OPEN/BLOCKING | D无error/poison且ready恒1；A param恒零；D size/param内部未消费；inst counters绑零；cycle count为输入。raw opcode/address/size/mask/D truth table与fault/reset adapter须在G4前关闭 |
| Icarus compile | TOOL-COMPATIBILITY OPEN | 用户 `s8` 原生 `/home/s8/.local/bin/iverilog` 13.0 返回 652 条 packed-array variable-index elaboration error，仅涉及 `CSRFile.sv`、`collectorUnit.sv`、`operandCollector.sv`；未手工改写生成 SV |
| MEM1G/model arithmetic | PASS | 361,821,120 parameters；384,618,240-byte W8 image；83,886,080-byte KV；4 x 256 MiB、64 banks、30-bit DPA、1024 MiB region sum |

这些检查证明profile v3 source可确定性产生285-module分层SystemVerilog tree，逐模块hash/filelist可验证，且该tree可以完整lint/elaborate并编译C++ simulation backend；同时确认MEM1G_4H/SmolLM2算术仍一致。它不证明raw adapter功能、LLM converter/kernel/runtime、DRAM bandwidth、numerical accuracy、TTFT/TPS、synthesis/P&R或silicon behavior。相关项目继续按第12节gate、`10-full-system-architecture-audit-and-closure-plan.md`、`16-full-system-integration-consistency-audit-and-closure-plan.md`与risk ledger产生证据。

### 2026-07-14 HIPI projection 复核附记

2026-07-11 的 `Architecture projection PASS` 是当时版本的历史记录，继续证明 workload、model image、MEM1G_4H、Ventus 参数和生成树在该 revision 内一致；它不再证明 HIPI 设计投影正确。2026-07-14 对现行标准元数据、官方 P3 征求意见稿、课程资料与项目 wiki 的交叉审核发现：PAIF 768 bit、48-byte Flit、4 TX + 4 RX、32+1 IO/Lane、8 Gbit/s/IO、250 MHz sideband、4 GHz DDR，以及 custom transport sequence/per-Flit replay 都缺少足够 authority 或存在语义错误。新入口 revision 将这些项恢复为有 owner 的 blocker，required artifacts 从历史 63 项增至 67 项；旧 `arch_spec`/MAS HIPI projection 必须重新生成和逐字段复核后才能恢复 authority。

### 2026-07-14 full-system/SV projection 复核附记

本轮进一步确认历史287-module记录已不匹配当前285-module tree；raw D无错误位、response ready恒1、raw instruction counters绑零、cycle count为输入、core reset为active-high synchronous。由此，旧PRD/arch_spec/MAS不仅HIPI部分失效，而是整体stale。当前权威边界改为“SV实例事实 + Scala再生成来源 + equivalence gate”；GPGPU AXI error采用wrapper fail-stop/drain/epoch quarantine/synchronous core reset，KPI采用wrapper-owned counters。全系统证据见`10-full-system-architecture-audit-and-closure-plan.md`；single-clock、wrapper ICG、reset/CDC/RDC与MMMC关闭见`11-clock-domain-architecture-audit-and-closure-plan.md`。

### 2026-07-15 parameter/source/generated projection 复核附记

本轮把authority进一步收敛为“server Chisel/`parameters.scala` source authority -> manifest-bound generated integration projection -> byte-identical design release copy”。Profile升级到v3，修复DRAM 8-bank-gang striping、24-entry shared context语义、model-only scrub/repair/timing命名和source provenance；generated SV不得手改。新增software runtime、provision/readback、aux-port/completion、single-supply/thermal/IRQ与完整operational scenarios合同，使required source set达到73项。完整纠错与发布门禁见`16-full-system-integration-consistency-audit-and-closure-plan.md`。

### 2026-07-15 address/system-control projection 复核附记

`SourceA.sv`证明external raw address为完整32-bit byte address，`CSRFile.sv`/`AddrCalculate.sv`证明LDS half-open window是`[0x70000000,0x70020000)`且应在core内终止。当前top/source-use scan还证明`kernel_asid/asid/gds_size_total`无消费路径，`gds_baseaddr`在CTA queue后未传播到CU，只有`pds_baseaddr`实际进入CSR/LSU地址计算。因此`ADDRMAP_V1`由global `address_map.yaml`唯一拥有并选择DRAM base 0；wrapper只接受raw address高2位为0的DPA30，四个未消费host port固定0。旧downstream map/RDL中的runtime GPGPU base、writable ASID/GDS、绑零instruction counter、generic poison/lane-repair和`FABRIC_TIMEOUT`配置不得继续投影。完整证据与关闭计划见`14-address-map-and-system-control-audit-and-closure-plan.md`。
