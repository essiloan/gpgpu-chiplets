---
title: Ventus GPGPU Agent AI 知识参考手册
type: design-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/gpgpu/ventus-gpgpu.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/rtl"
  - "area/eda-tools"
  - "concept/gpgpu"
  - "concept/risc-v-vector"
  - "concept/simt"
  - "source/manual"
  - "status/design-relevant"
confidence: medium
aliases: [Ventus Agent Guide, Ventus GPGPU AI Reference, 乘影 GPGPU Agent 知识库]
---

# Ventus GPGPU Agent AI 知识参考手册

## 0. 用途与边界

本文是给 Codex、Claude Code 等本地 Agent AI 读取的 **Ventus GPGPU 快速知识参考手册**。它不是原始综合文档的替代品，而是从 `ventus_gpgpu_comprehensive_technical_document.md`、本地官方仓库和本地 PDF 手册中抽取出的 Agent 工作索引。

Agent 在处理 Ventus 相关任务时，应优先遵循以下规则：

1. 先读本文建立全局框架，再回到原始资料核验细节。
2. 对架构、ISA、RTL、仿真流程的关键结论，必须回链到本地文件、PDF 页码、源码路径或 README。
3. 不要把 PDF 手册、Chisel 源码、split Verilog 快照、Spike fork、软件栈脚本视为同一个版本层级。
4. 不要把 Spike 中存在的扩展指令自动判断为 RTL 已实现。
5. 不要把 `gpgpu-rtl` split Verilog 快照自动判断为当前 Chisel live top 的完整等价输出。
6. `ventus-env/` 中多个 submodule 目录在当前本地副本中为空；本地可直接核验的是顶层 README、脚本、Dockerfile、Makefile、`.gitmodules` 和 regression 脚本。

推荐读取顺序：

```text
1. ventus_gpgpu_agent_ai_knowledge_base.md
2. ventus_gpgpu_comprehensive_technical_document.md
3. doc/乘影指令集架构文档手册v20250321.pdf
4. doc/承影GPGPU架构文档手册v2.01.pdf
5. ventus-gpgpu/README.md
6. ventus-gpgpu/ventus/src/top/parameters.scala
7. ventus-gpgpu/ventus/src/top/GPGPU_top.scala
8. ventus-gpgpu-isa-simulator/README.md
9. ventus-env/README.md
10. 按任务进入具体源码、docs 或仿真目录
```

---

## 1. 一句话定位

Ventus / 乘影 GPGPU 是一个以 RISC-V Vector Extension 为核心语义基础、面向 OpenCL 编程模型、采用 Chisel RTL 主实现并配套 Spike ISA simulator、Verilator RTL backend、cycle simulator、PoCL runtime 和一体化构建环境的开源 GPGPU 研究平台。

更准确地说，Ventus 不是“标准 RVV 处理器直接跑 GPU workload”，而是把 RVV 指令体系裁剪、扩展并映射到 SIMT/GPGPU 执行模型：

```text
OpenCL work-item    -> hardware thread / vector element / lane-visible state
OpenCL work-group   -> CTA / workgroup / one or multiple warps
warp / wavefront    -> one RVV-style vector program instance
SM                  -> OpenCL CU-like compute unit
lane                -> OpenCL PE-like execution element
vGPR row            -> per-thread private scalar value across lanes
sGPR                -> workgroup/warp shared scalar value
CTA scheduler       -> workgroup admission, resource allocation, WF dispatch
warp scheduler      -> warp selection, barrier/endprg lifecycle, PC replay
SIMT stack          -> branch divergence and reconvergence control
```

核心判断：

| 维度 | Agent 应记住的结论 | 主要证据入口 |
|---|---|---|
| 架构定位 | RVV 语义承载 SIMT 执行，不是完整标准 RVV 的通用实现 | `doc/乘影指令集架构文档手册v20250321.pdf`; `doc/承影GPGPU架构文档手册v2.01.pdf` |
| 主 RTL | 当前本地硬件主仓库是 Chisel 项目 `ventus-gpgpu/` | `ventus-gpgpu/README.md`; `ventus-gpgpu/ventus/src/` |
| ISA simulator | Spike fork 模拟 Ventus 自定义 CSR、SIMT stack、warp control 和部分扩展指令 | `ventus-gpgpu-isa-simulator/README.md`; `riscv/encoding.h`; `riscv/ventus_custom.cc` |
| 软件栈 | 典型路径是 OpenCL C -> LLVM/libclc -> PoCL/driver -> backend | `ventus-env/README.md`; `ventus-env/build-ventus.sh`; `ventus-env/env.sh` |
| 仿真 backend | Spike、RTL sim、cycle sim、GVM 等路径能力不同 | `ventus-env/build-ventus.sh`; `ventus-gpgpu/sim-verilator/README.md` |
| 当前默认硬件参数 | 默认 `num_sm=2`、`num_warp=8`、`num_thread=32`、`num_lane=16`、`MMU_ENABLED=false` | `ventus-gpgpu/ventus/src/top/parameters.scala` |
| 重要版本边界 | split Verilog 的 `DataCache.sv` 对应 legacy `DCache.scala`，当前 Chisel live top 使用 `DataCachev2`，且当前 Chisel 有 `AtomicUnit` | `ventus-gpgpu/ventus/src/L1Cache/DCache/README.md`; `GPGPU_top.scala`; `../arch/gpgpu-rtl/L1Cache/DataCache.sv` |

---

## 2. 资料优先级

Agent 在回答事实性问题时，应按下面的优先级取证。

```yaml
evidence_priority:
  S:
    - "doc/乘影指令集架构文档手册v20250321.pdf"
    - "doc/Ventus_Instruction_Set_Architecture_specification_v20250321.pdf"
    - "doc/承影GPGPU架构文档手册v2.01.pdf"
    - "doc/ventus GPGPU architecture whitepaper v2.01.pdf"
  A:
    - "ventus-gpgpu/ventus/src/**/*.scala"
    - "ventus-gpgpu/docs/**/*.md"
    - "ventus-gpgpu-isa-simulator/riscv/**/*.h"
    - "ventus-gpgpu-isa-simulator/riscv/**/*.cc"
    - "ventus-gpgpu-isa-simulator/spike_main/*.cc"
    - "ventus-env/README.md"
    - "ventus-env/build-ventus.sh"
    - "ventus-env/env.sh"
  B:
    - "../arch/gpgpu-rtl/**/*.sv"
    - "ventus-gpgpu/sim-verilator*/README.md"
    - "ventus-gpgpu-isa-simulator/docs/agent_work/*.md"
    - "ventus-gpgpu-isa-simulator/tests/ventus_extra_stage*"
  C:
    - "2022 meetup slides"
    - "external GitHub README and project pages"
    - "conference or journal landing pages"
```

解释：

- PDF ISA 手册负责 ISA、CSR、ABI、软件硬件接口的规范性描述。
- Chisel 源码负责当前本地 RTL 连接、参数、模块层次、默认配置。
- Spike fork 负责软件 reference model 和 ISA simulator 的可见行为。
- split Verilog 快照适合做寄存器级结构分析，但要标注生成快照与当前 Chisel 源码之间可能存在差异。
- `docs/agent_work/` 是开发和 review 记录，可用于了解扩展指令重实现过程和测试边界，但不能替代正式 ISA 规范或 RTL 支持证据。

---

## 3. 项目地图

### 3.1 顶层目录

```text
Research/Chiplet/Ventus GPGPU/
  doc/
    乘影指令集架构文档手册v20250321.pdf
    Ventus_Instruction_Set_Architecture_specification_v20250321.pdf
    承影GPGPU架构文档手册v2.01.pdf
    ventus GPGPU architecture whitepaper v2.01.pdf
    slides/
  ventus-gpgpu/
    README.md
    CHANGELOG.md
    Makefile
    build.sc
    common.sc
    ventus/src/
    docs/cta_scheduler/
    sim-verilator/
    sim-verilator-nocache/
  ventus-gpgpu-isa-simulator/
    README.md
    riscv/
    spike_main/
    gpgpu-testcase/
    tests/
    docs/agent_work/
  ventus-env/
    README.md
    README_zh_cn.md
    build-ventus.sh
    env.sh
    Makefile
    Dockerfile
    regression-test.py
    .gitmodules
  ../arch/gpgpu-rtl/
    top/
    cta/
    pipeline/
    L1Cache/
    L2cache/
```

### 3.2 三个核心项目的职责

| 项目 | 定位 | Agent 首读文件 | 常见任务 |
|---|---|---|---|
| `ventus-gpgpu/` | Chisel RTL 主硬件实现 | `README.md`, `ventus/src/top/parameters.scala`, `ventus/src/top/GPGPU_top.scala` | 架构分析、参数分析、RTL 模块定位、Verilator 后端理解 |
| `ventus-gpgpu-isa-simulator/` | Spike fork 与 ISA reference model | `README.md`, `riscv/encoding.h`, `riscv/processor.cc`, `riscv/ventus_custom.cc` | 自定义 ISA、CSR、SIMT-stack、MMA/custom 指令语义分析 |
| `ventus-env/` | 一体化构建、运行、回归编排 | `README.md`, `build-ventus.sh`, `env.sh`, `regression-test.py` | 软件栈流程、backend 选择、OpenCL/PoCL/Rodinia/CTS 路径分析 |

### 3.3 关键源码入口

```text
ventus-gpgpu/ventus/src/top/
  parameters.scala       默认参数、CTA_SCHE_CONFIG、cache/MMU/GVM/PMU 参数
  GPGPU_top.scala        顶层连接、SM wrapper、L2 scheduler、AtomicUnit、host_req
  GPGPU_SimWrapper.scala RTL sim wrapper
  Mem_SimWrapper.scala   memory sim wrapper

ventus-gpgpu/ventus/src/cta/
  cta_scheduler.scala    CTA scheduler top
  wg_buffer.scala        WG 缓冲、valid/alloc bit、重试
  allocator.scala        CU 选择、RTcache、资源容纳判定、threadIdx base
  resource_table.scala   LDS/sGPR/vGPR 链表式资源分配
  cu_interface.scala     WG 到 WF 拆分、WF 完成计数、host 回报

ventus-gpgpu/ventus/src/pipeline/
  pipe.scala             SM pipeline 顶层
  CTA2warp.scala         WF 到硬件 warp slot 映射
  warp_schedule.scala    warp ready/barrier/endprg/flush
  DecodeUnit.scala       decode、REGEXT/REGEXTI 前缀状态
  ibuffer.scala          per-warp instruction buffer
  issue.scala            issue 路由
  operandCollector.scala operand collector、bank conflict、crossbar
  scoreboard.scala       hazard bit、阻塞条件
  regfile.scala          scalar/vector banked register file
  execution.scala        ALU/vALU/FPU/MUL/SFU/TC
  LSU.scala              地址生成、coalescing、MSHR、fence
  branch_join.scala      SIMT stack 与 reconvergence
  CSR.scala              CSR file、CTA2csr、thread/global/local id CSR

ventus-gpgpu/ventus/src/L1Cache/
  ICache/ICache.scala
  DCache/DCachev2.scala
  DCache/README.md       live DCachev2 与 legacy DCache 边界
  ShareMem/ShareMem.scala
  AtomicUnit/AtomicUnit.scala
  L1Cache2L2Arbiter.scala

ventus-gpgpu/ventus/src/L2cache/
  Scheduler.scala
  MSHR.scala
  BankedStore.scala
  Parameters.scala
```

---

## 4. 架构事实卡

### 4.1 默认参数快照

以本地 `ventus-gpgpu/ventus/src/top/parameters.scala` 为准：

| 参数 | 默认值 | Agent 解读 |
|---|---:|---|
| `num_sm` | 2 | 默认两个 SM wrapper |
| `num_warp` | 8 | 每 SM 8 个硬件 warp slot |
| `num_thread` | 32 | 每 warp 32 个 thread / lane-visible element |
| `num_lane` | 16 | 执行 lane 数为 thread 数一半，说明存在 soft-lane 分拍 |
| `xLen` | 32 | 默认 32-bit scalar datapath |
| `num_fetch` | 2 | fetch/decode 相关并行度 |
| `num_issue` | 1 | 默认单 issue |
| `num_block` | 8 | workgroup/block resident slot 相关默认值 |
| `num_sgpr` | `256*num_warp=2048` | scalar register slots |
| `num_vgpr` | `128*num_warp=1024` | vector register slots |
| `sharemem_size` | `1024*32*4=128 KiB` | 每 SM shared/local memory 容量默认值 |
| `dcache_NSets` | 32 | L1D set 数 |
| `dcache_NWays` | 2 | L1D way 数 |
| `dcache_BlockWords` | 32 | L1/L2 block word 数 |
| `l2cache_NSets` | 32 | L2 set 数 |
| `l2cache_NWays` | 16 | L2 way 数 |
| `num_l2cache` | 1 | 默认单 L2 cache |
| `MMU_ENABLED` | false | 默认不启用 MMU |

调参注意：

- 改 `num_sm` 会牵动 SM wrapper 数量、CTA scheduler CU 数、PMU 聚合、cluster/L2 仲裁宽度。
- 改 `num_thread` 会牵动 CSR `Vec(num_thread)`、SharedMemory bank、LSU coalescing、TC shape、Spike `--varch`、metadata 和 OpenCL mapping。
- 改 `num_l2cache` 需要复核 source bits、cluster2L2Arbiter、L2 scheduler、AtomicUnit 和地址分发。
- 打开 `MMU_ENABLED` 不等于功能已经完整验证；默认路径为 false。

### 4.2 顶层结构

Chisel live top 的核心结构可抽象为：

```text
Host / driver
  -> AXI4-Lite / host_req launch metadata
  -> GPGPU_top
      -> CTA scheduler
          -> SM_wrapper[0]
          -> SM_wrapper[1]
      -> AtomicUnit
      -> cluster2L2Arbiter / L2 distribute
      -> L2 Scheduler
      -> external memory interface

SM_wrapper
  -> CTA2warp
  -> pipeline
      -> fetch / decode / ibuffer / issue
      -> scoreboard
      -> operand collector
      -> scalar/vector regfile
      -> ALU / vALU / FPU / SFU / TC / LSU / branch_join
      -> writeback
      -> warp scheduler
      -> CSR file
  -> InstructionCache
  -> DataCachev2
  -> SharedMemory
  -> L1Cache2L2Arbiter
```

Agent 应特别区分：

```text
current Chisel live top:
  DCache = DataCachev2
  has standalone AtomicUnit

split Verilog snapshot in ../arch/gpgpu-rtl:
  L1Cache/DataCache.sv generated from legacy DCache.scala lineage
  no standalone AtomicUnit module found in the split Verilog snapshot
```

这一区分会影响任何关于 L1D、AMO、LR/SC、cache pipeline 和寄存器级架构图的结论。

### 4.3 CTA scheduler

CTA scheduler 负责把 host/runtime 提供的 workgroup 元数据转换为对 SM/CU 的 wavefront 派发。其局部设计文档在 `ventus-gpgpu/docs/cta_scheduler/` 下。

关键模块：

| 模块 | 作用 | 证据入口 |
|---|---|---|
| WG buffer | 缓存 host 发来的 WG，从候选 WG 中选择一个送往 allocator，接收 alloc 结果并触发 WG RAM2 读取 | `docs/cta_scheduler/wg_buffer.md`; `ventus/src/cta/wg_buffer.scala` |
| Allocator | 选择目标 CU，基于 RTcache 判定资源是否可容纳，向 Resource Table 申请 base | `docs/cta_scheduler/Allocator.md`; `ventus/src/cta/allocator.scala` |
| Resource table | 用链表记录 LDS/sGPR/vGPR 资源片段，处理 alloc/dealloc，扫描空闲片段 | `docs/cta_scheduler/Resouce table.md`; `ventus/src/cta/resource_table.scala` |
| CU interface | 拼合 WG 信息，拆分 WF，发送到 CU，统计 WF 完成，释放资源并回报 host | `docs/cta_scheduler/CU interface.md`; `ventus/src/cta/cu_interface.scala` |

Agent 需要保留的设计细节：

- CTA scheduler 管理五类资源：LDS、sGPR、vGPR、WG slot、WF slot。
- LDS/sGPR/vGPR 由 Resource Table 链表分配 base。
- WG/WF slot 逻辑更简单，但释放时仍需与 Resource Table 协调，避免 WG slot 早于链表项释放。
- Allocator 的 RTcache 是保守估计，目标是保证不超量分配，不要求随时等于真实最大空闲片段。
- base address 采用 lazy 求值，由 Resource Table 在确定目标 CU 后再选择能容纳请求的较小空闲片段，以减少碎片。
- 当前实现还把 per-lane local/global thread id 计算前移到 CTA scheduler 派发路径，并写入 CSR。

### 4.4 SM pipeline

SM 内部流水线可按功能块理解：

```text
CTA2warp
  -> alloc hardware warp slot
  -> write CTA2csr payload
  -> activate warp

warp scheduler
  -> choose ready warp
  -> manage PC, replay, barrier, endprg, DCache flush

fetch / decode / ibuffer
  -> fetch instruction
  -> decode standard and custom instruction
  -> handle REGEXT / REGEXTI prefix state
  -> store per-warp decoded instruction

scoreboard
  -> block RAW/WAW/control/barrier/fence/resource hazard

operand collector
  -> map scalar/vector operands to register banks
  -> arbitrate bank conflicts
  -> prepare operands for execution units

execution
  -> ALU / vALU / FPU / MUL / SFU / TC / LSU / branch_join

writeback
  -> scalar/vector writeback arbitration
  -> release scoreboard bits
```

关键分析点：

- `branch_join.scala` 是 SIMT stack 的当前 Chisel 证据入口。
- `warp_schedule.scala` 是 barrier、endprg、DCache flush、warp lifecycle 的证据入口。
- `DecodeUnit.scala` 是自定义指令 decode 和 REGEXT/REGEXTI 前缀状态的证据入口。
- `LSU.scala` 是地址生成、shared/DCache 分流、coalescing、MSHR、fence shiftboard 的证据入口。
- `CSR.scala` 是 kernel metadata、CTA2csr、global/local id CSR、LDS/PDS/KNL 相关状态的证据入口。

---

## 5. ISA 与 ABI 知识卡

### 5.1 标准 ISA 范围

以 2025 ISA 手册为主证据，Ventus 的 ISA 范围包括：

```text
Base:
  RV32I / M / A
  zfinx
  zve32f
  partial RV64I / RV64A support visible in newer ISA document

Vector:
  RVV subset, not full standard RVV
  VLEN and element count are treated in a GPU/SIMT fixed-configuration style

Custom:
  vector branch and SIMT control
  barrier and endprg
  CSR and metadata ABI
  register/immediate extension
  memory prefix
  custom arithmetic
  MMA / MMA64 descriptions
  async copy / DMA-style instructions
```

Agent 不应从标准 RVV 自动外推以下功能：

- 标准 RVV gather/reduction/shuffle 的完整语义。
- 标准 RVV exception handling。
- 完整可变 VLEN/SEW/LMUL 的通用处理器语义。
- 标准 RVV memory 指令与 Ventus memory space prefix 的等价性。

### 5.2 自定义控制指令

| 指令或机制 | 语义 | 主要硬件/模拟入口 |
|---|---|---|
| VBRANCH | per-lane 条件分支，生成 if/else mask 和 reconvergence 信息 | `branch_join.scala`; Spike SIMT stack |
| JOIN | 到达 reconvergence PC 时恢复 mask 并跳转 | `branch_join.scala`; Spike `simt_stack_t` |
| SETRPC | 设置 reconvergence PC | `DecodeUnit.scala`; ISA 手册 |
| BARRIER | workgroup 内同步，关联 memory scope 和 fence flags | `warp_schedule.scala`; Spike barrier insn |
| BARRIERSUB | subgroup scope barrier | ISA 手册 |
| ENDPRG | warp/kernel 结束，触发资源释放路径 | `warp_schedule.scala`; Spike endprg insn |

Agent 判断 barrier/endprg 时应同时看三层：

```text
ISA layer:
  instruction encoding and intended OpenCL semantics

RTL layer:
  warp_bar_cur / warp_bar_exp / warp_bar_data
  warp_endprg_cnt
  DCache flush request
  CTA scheduler completion response

Software layer:
  compiler/runtime must insert correct barrier/endprg
  metadata must provide correct num_wf and WG information
```

### 5.3 CSR 与 metadata

常见 CSR/启动信息包括：

| 类别 | 示例 | 用途 |
|---|---|---|
| warp/thread | `CSR_TID`, `CSR_WID`, `CSR_NUMW`, `CSR_NUMT` | 标识 warp/thread 布局 |
| memory base | `CSR_LDS`, `CSR_PDS`, `CSR_KNL`, `CSR_GDS` | local/private/kernel/global 数据入口 |
| workgroup id | `CSR_WGID`, `CSR_GIDX/Y/Z` | NDRange 和 workgroup 坐标 |
| global/local id | `global_id_x/y/z`, `local_id_x/y/z`, linear id | OpenCL built-in id 的硬件化支持 |
| print | `CSR_PRINT` | kernel printf buffer 状态 |

Agent 处理 ABI 问题时，应优先核对：

```text
doc/乘影指令集架构文档手册v20250321.pdf
ventus-gpgpu/ventus/src/pipeline/CSR.scala
ventus-gpgpu/ventus/src/cta/cu_interface.scala
ventus-gpgpu-isa-simulator/riscv/processor.cc
ventus-gpgpu-isa-simulator/spike_main/spike_device.cc
```

### 5.4 Spike-only 或未完全核验的扩展

本地 Spike fork 可见以下扩展实现或开发记录：

| 扩展 | Spike 证据 | RTL 证据状态 |
|---|---|---|
| packed FP16/BF16 add/mul/fma | `riscv/ventus_custom.cc`; `ventus_custom_arith.h`; Stage1 tests | 不应自动判定 Chisel RTL 已完整支持 |
| FP32/FP16/BF16 conversion | 同上 | 不应自动判定 Chisel RTL 已完整支持 |
| approximate SFU | 同上 | 不应自动判定 Chisel RTL 已完整支持 |
| shuffle idx/up/down/bfly | `riscv/ventus_shuffle.h` | 需逐项核对 RTL decode/execute |
| eight basic MMA shapes | `riscv/ventus_mma.h`; Stage2 tests | 比 2025 ISA 手册 MMA64 范围窄，需核对 RTL/TC |

Stage1/Stage2 agent_work 的合理使用方式：

```text
can_use_for:
  - understanding Spike extra instruction implementation intent
  - checking static wiring and semantic regression scope
  - identifying residual risk and missing coverage

do_not_use_for:
  - claiming formal ISA completeness
  - claiming Chisel RTL support
  - claiming compiler lowering support
  - claiming OpenCL runtime support
```

---

## 6. 软件栈与仿真流程

### 6.1 端到端路径

```text
OpenCL C kernel
  -> Ventus LLVM / Clang
  -> ELF + kernel metadata
  -> libclc / runtime support
  -> PoCL-based OpenCL runtime
  -> hardware driver
  -> backend selected by VENTUS_BACKEND
      -> Spike ISA simulator
      -> Verilator RTL simulator
      -> cycle simulator
      -> GVM / differential-style path
      -> FPGA or real hardware path, if available
```

软件栈中的典型职责：

| 层 | 作用 | 本地证据 |
|---|---|---|
| LLVM/Clang | 编译 OpenCL C 到 Ventus/RISC-V 目标代码 | `ventus-env/build-ventus.sh` |
| libclc | OpenCL builtin 支持 | `build_libclc` in `build-ventus.sh` |
| PoCL runtime | OpenCL command queue、buffer、event、device backend | `ventus-env/README.md`; `build_pocl` |
| driver | memory alloc/read/write、kernel launch、backend bridge | `build_driver`; submodule 本地为空，需注意 |
| Spike backend | ISA reference execution | `ventus-gpgpu-isa-simulator/` |
| RTL backend | Verilated Chisel hardware model | `ventus-gpgpu/sim-verilator/` |
| cycle sim | SystemC/C++ cycle simulator | `ventus-env/build-ventus.sh` |

### 6.2 ventus-env 构建顺序

`ventus-env/build-ventus.sh` 默认 full build 列表包含：

```text
systemc
llvm
ocl-icd
libclc
spike
rtlsim
cyclesim
gvm
driver
pocl
rodinia
cts
test-pocl
```

Agent 解读：

- `build_llvm` 构建 LLVM/Clang/LLD/libclc，包含 RISCV target。
- `build_libclc` 使用 Ventus target 构建 riscv32 libclc。
- `build_spike` 构建 Spike fork，启用 commit log。
- `build_gpgpu_rtlsim` 进入 `gpgpu/sim-verilator-nocache` 构建 `libVentusRTL.so`。
- `build_gvm` 进入 `gpgpu/sim-verilator` 构建 `libVentusGVM.so`。
- `build_driver` 同时启用 RTLSIM、CYCLESIM、GVM backend。
- `build_pocl` 启用 `ENABLE_VENTUS=ON` 和 ICD。

### 6.3 环境变量

`ventus-env/env.sh` 是运行环境入口。Agent 常见检查项：

```text
VENTUS_INSTALL_PREFIX
PATH
LD_LIBRARY_PATH
POCL_DEVICES
OCL_ICD_VENDORS
VENTUS_BACKEND
```

常见 backend 语义：

| Backend | 用途 | 注意 |
|---|---|---|
| Spike | ISA/reference 调试 | 速度慢，日志可很大 |
| RTL sim | RTL 功能/波形调试 | 需要 Verilator 产物 |
| cycle sim | 周期级模型调试 | 具体实现需查 cyclesim submodule，当前本地为空 |
| GVM | GVM/reference 或 differential 风格辅助 | 普通用户路径不如 Spike/RTL 明确 |

### 6.4 RTL sim 路径

`ventus-gpgpu/sim-verilator/README.md` 把 RTL 仿真目录分为：

```text
1. libVentusRTL.so
   Verilated Chisel hardware + physical memory + kernel function decomposition

2. mini driver
   reads legacy .metadata/.data and ventus_args.txt

3. legacy testcase
   vecadd / matadd and related small cases
```

Agent 判断：

- `.metadata + .data + ventus_args.txt` 是 legacy 兼容入口，不是推荐的新测试主路径。
- 新测试更推荐通过完整 `ventus-env` / PoCL / driver 自动生成 metadata/data 并调用 backend。
- `sim-verilator-nocache/` 是去除 L1D/L2 的临时 core 调试支线，不能用于验证完整 cache hierarchy。

### 6.5 Spike 路径

Standalone Spike 关键参数：

```text
--isa
--varch
--gpgpuarch
--pc
memory region parameters
```

早期 README 示例常见形式：

```text
spike -d -p4 --isa=rv64gv --varch=vlen:256,elen:32 --gpgpuarch numw:4,numt:8,numwg:1 test.riscv
```

当前本地源码中 `--gpgpuarch` 还扩展到 OpenCL NDRange 信息：

```text
kernelx / kernely / kernelz
ldssize / ldsbase
pdssize / pdsbase
knlbase
currwgid
gsx / gsy / gsz
lsx / lsy / lsz
gox / goy / goz
dim
```

Spike debug commands：

```text
simt-stack <core>
warp-barrier
mem-region <hex addr> <hex size>
```

### 6.6 Directed testcase 与 AutoSpike

两类裸机或手写测试入口：

| 入口 | 适用场景 | 文件 |
|---|---|---|
| `gpgpu-testcase/driver` | spike-device bare-metal kernel 调试 | `ventus-gpgpu-isa-simulator/gpgpu-testcase/driver/README.md` |
| `gpgpu-testcase/autospike` | 汇编 directed testcase 自动包装和 log 拆分 | `AutoSpikeUsage.md` |

AutoSpike 注意：

- 汇编文件需要 `.globl {name}, {label...}` 声明入口和 label。
- 预定义 CSR 包括 `CSR_NUMW/NUMT/TID/WID/GDS/LDS`。
- 工具会替换 `CSR_GDS` 操作为加载 `global_data` 地址。
- 数据文件格式和 Chisel 仿真旧数据一致，一行一个 int 的十六进制表示。
- 工具会生成汇编、Makefile，运行 Spike，并把 log 按 warp 拆分。

---

## 7. 架构图与 Verilog 快照边界

当前综合文档中已嵌入：

```text
ventus_gpgpu_rtl_register_level_architecture.svg
```

该图是基于 `../arch/gpgpu-rtl` split Verilog 快照人工综合的寄存器级架构图，包含：

```text
GPU top
  CTAinterface
  SM_wrapper x2
  cta scheduler
  SM pipeline expanded view
  L1 ICache / DataCache / SharedMemory
  L1Cache2L2Arbiter
  cluster/L2 arbitration
  L2 Scheduler
  MSHR_4
  BankedStore
```

Agent 使用该图时必须附带 caveat：

```text
The SVG represents the split-Verilog snapshot, not all current Chisel live-top internals.

Known boundary:
  split Verilog DataCache.sv -> legacy DCache.scala lineage
  current Chisel live top -> DataCachev2.scala
  current Chisel live top -> standalone AtomicUnit
  split Verilog snapshot -> no standalone AtomicUnit module found
```

适合用 SVG 做：

- 顶层寄存器级结构讲解。
- split Verilog 模块阅读路线。
- `GPU.sv`、`SM_wrapper.sv`、`pipe.sv`、`DataCache.sv`、`Scheduler.sv` 的视觉索引。

不适合用 SVG 做：

- 当前 Chisel `DataCachev2` 的完整内部结构说明。
- 当前 Chisel `AtomicUnit` 的寄存器级结构说明。
- 不带版本边界地对比 Chisel live top 和 Verilog 快照。

---

## 8. 常见 Agent 任务路线

### 8.1 回答“Ventus 架构是什么”

优先读取：

```text
ventus_gpgpu_comprehensive_technical_document.md sections 1, 3, 4, 8, 9
doc/承影GPGPU架构文档手册v2.01.pdf
doc/乘影指令集架构文档手册v20250321.pdf
ventus-gpgpu/ventus/src/top/GPGPU_top.scala
ventus-gpgpu/ventus/src/top/parameters.scala
```

回答必须覆盖：

- RVV 与 SIMT 的关系。
- OpenCL mapping。
- CTA scheduler、SM、warp scheduler、SIMT stack。
- L1/L2/cache/shared memory。
- 默认参数与版本边界。

### 8.2 回答“某条指令是否支持”

检索顺序：

```text
1. doc/乘影指令集架构文档手册v20250321.pdf
2. ventus-gpgpu-isa-simulator/riscv/encoding.h
3. ventus-gpgpu-isa-simulator/riscv/insns/*.h
4. ventus-gpgpu-isa-simulator/riscv/ventus_custom.cc
5. ventus-gpgpu-isa-simulator/riscv/ventus_mma.h
6. ventus-gpgpu/ventus/src/pipeline/DecodeUnit.scala
7. ventus-gpgpu/ventus/src/pipeline/execution.scala
8. compiler/runtime evidence, if available
```

回答格式建议：

```text
Instruction: ...
ISA document status: ...
Spike status: ...
Chisel decode status: ...
Execution unit status: ...
Compiler/runtime status: ...
Conclusion: supported / Spike-only / documented-only / unresolved
Evidence: paths and sections
```

### 8.3 回答“如何运行或仿真”

检索顺序：

```text
1. ventus-env/README.md
2. ventus-env/build-ventus.sh
3. ventus-env/env.sh
4. ventus-env/regression-test.py
5. ventus-gpgpu/sim-verilator/README.md
6. ventus-gpgpu-isa-simulator/README.md
```

回答必须区分：

- full OpenCL/PoCL path。
- standalone Spike path。
- RTL sim legacy `.metadata/.data` path。
- nocache RTL debug path。
- regression/Rodinia/CTS path。

### 8.4 回答“RTL 模块在哪里”

优先从 `ventus-gpgpu/ventus/src` 建立索引：

```text
top question:
  top/GPGPU_top.scala
  top/parameters.scala

CTA scheduler question:
  cta/*.scala
  docs/cta_scheduler/*.md

warp scheduling:
  pipeline/warp_schedule.scala
  pipeline/CTA2warp.scala

branch divergence:
  pipeline/branch_join.scala

decode or ISA:
  pipeline/DecodeUnit.scala
  riscv/encoding.h
  riscv/insns/*.h

memory/load-store:
  pipeline/LSU.scala
  L1Cache/DCache/DCachev2.scala
  L1Cache/ShareMem/ShareMem.scala
  L1Cache/L1Cache2L2Arbiter.scala
  L2cache/Scheduler.scala

atomic:
  L1Cache/AtomicUnit/AtomicUnit.scala

CSR/ABI:
  pipeline/CSR.scala
  spike_main/spike_device.cc
```

### 8.5 回答“默认参数下的硬件画像”

必须包含：

```text
num_sm=2
num_warp=8 per SM
num_thread=32
num_lane=16
num_issue=1
xLen=32
SGPR slots=2048
VGPR slots=1024
sharemem_size=128 KiB per SM
L1D=32 sets, 2 ways, 32 words/block
L2=32 sets, 16 ways, 32 words/block, one L2 instance
MMU_ENABLED=false
DataCachev2 live top
AtomicUnit present in current Chisel top
```

不要遗漏：

- 这些是当前本地参数文件默认值，不是 ISA 手册对所有实现的硬性限制。
- 修改参数需要重新 elaboration、Verilator 编译、directed tests、OpenCL testcase 和 backend sanity check。

---

## 9. 常见误判清单

| 误判 | 正确处理 |
|---|---|
| “Ventus 支持 RVV，所以等价于完整标准 RVV” | 错。Ventus 是 RVV subset + GPGPU custom extension + SIMT mapping |
| “Spike 有某条 custom 指令，所以 RTL 一定支持” | 错。需要查 Chisel decode、execute、compiler/runtime coverage |
| “2025 ISA 手册有 MMA64，所以本地 RTL TC 一定完整支持 MMA64” | 错。Spike 中可见的是较窄的基础 MMA shapes；RTL 需另查 |
| “split Verilog DataCache.sv 等价于当前 Chisel DataCachev2” | 错。split Verilog 快照回溯 legacy DCache.scala |
| “没有 MMU 风险，因为默认 MMU_ENABLED=false” | 不完整。默认路径 false，但文档和源码存在 PTBR/SV32/TLB 相关路径 |
| “手写 .metadata/.data 是推荐主流程” | 错。它是 RTL sim legacy 兼容入口，新流程应优先用 ventus-env/PoCL/driver |
| “nocache simulator 可以验证完整内存系统” | 错。nocache 路径移除了 L1D/L2，适合 core 隔离调试 |
| “ventus-env 本地副本包含完整 driver/pocl/llvm 源码” | 当前不成立。本地多个 submodule 目录为空，只能引用顶层脚本和 `.gitmodules` |
| “架构图可作为所有当前 Chisel 内部结构的最终证据” | 错。SVG 是 split Verilog snapshot 的视觉索引 |

---

## 10. Agent 输出模板

### 10.1 架构分析回答模板

```markdown
## 结论

## 证据来源

## 架构层次

## 当前本地实现

## 与文档或快照的差异

## 风险与未决问题
```

### 10.2 指令支持回答模板

```markdown
## Instruction

## ISA 文档状态

## Spike 状态

## Chisel RTL 状态

## Compiler / runtime 状态

## 结论

## 需要继续核验
```

### 10.3 仿真流程回答模板

```markdown
## 推荐路径

## 环境变量

## 构建入口

## Backend 选择

## 日志、波形和调试产物

## 限制
```

### 10.4 源码定位回答模板

```markdown
## 入口文件

## 关键模块

## 信号或数据流

## 参数影响

## 测试或验证入口

## 版本边界
```

---

## 11. 最小 Source Map

| 主题 | 首选文件 |
|---|---|
| 综合说明 | `ventus_gpgpu_comprehensive_technical_document.md` |
| 最新 ISA | `doc/乘影指令集架构文档手册v20250321.pdf` |
| 早期架构手册 | `doc/承影GPGPU架构文档手册v2.01.pdf` |
| 主 RTL README | `ventus-gpgpu/README.md` |
| 默认参数 | `ventus-gpgpu/ventus/src/top/parameters.scala` |
| 顶层连接 | `ventus-gpgpu/ventus/src/top/GPGPU_top.scala` |
| CTA scheduler 文档 | `ventus-gpgpu/docs/cta_scheduler/*.md` |
| CTA scheduler 源码 | `ventus-gpgpu/ventus/src/cta/*.scala` |
| SM pipeline | `ventus-gpgpu/ventus/src/pipeline/*.scala` |
| L1D live cache | `ventus-gpgpu/ventus/src/L1Cache/DCache/DCachev2.scala` |
| L1D 版本边界 | `ventus-gpgpu/ventus/src/L1Cache/DCache/README.md` |
| AtomicUnit | `ventus-gpgpu/ventus/src/L1Cache/AtomicUnit/AtomicUnit.scala` |
| L2 cache | `ventus-gpgpu/ventus/src/L2cache/*.scala` |
| RTL sim | `ventus-gpgpu/sim-verilator/README.md` |
| nocache sim | `ventus-gpgpu/sim-verilator-nocache/README.md` |
| Spike README | `ventus-gpgpu-isa-simulator/README.md` |
| Spike encoding | `ventus-gpgpu-isa-simulator/riscv/encoding.h` |
| Spike custom arithmetic | `ventus-gpgpu-isa-simulator/riscv/ventus_custom.cc` |
| Spike MMA | `ventus-gpgpu-isa-simulator/riscv/ventus_mma.h` |
| Spike device wrapper | `ventus-gpgpu-isa-simulator/spike_main/spike_device.cc` |
| AutoSpike | `ventus-gpgpu-isa-simulator/gpgpu-testcase/autospike/AutoSpikeUsage.md` |
| bare-metal driver testcase | `ventus-gpgpu-isa-simulator/gpgpu-testcase/driver/README.md` |
| integrated env | `ventus-env/README.md` |
| build orchestration | `ventus-env/build-ventus.sh` |
| runtime environment | `ventus-env/env.sh` |
| regression | `ventus-env/regression-test.py` |
| split Verilog snapshot | `../arch/gpgpu-rtl/` |
| RTL architecture SVG | `ventus_gpgpu_rtl_register_level_architecture.svg` |

---

## 12. 后续维护建议

当三个项目或综合文档更新后，Agent 应同步维护本文：

1. 若 `parameters.scala` 默认值变化，更新第 4.1、8.5 节。
2. 若 `GPGPU_top.scala` 顶层实例化变化，更新第 4.2 和 split Verilog caveat。
3. 若 `DCache/README.md` 或 live cache 实现变化，更新 `DataCachev2` 边界说明。
4. 若 Spike 新增或删除 custom 指令，更新第 5.4 和指令支持检索路线。
5. 若 `ventus-env` submodule 源码被补齐，更新软件栈证据强度。
6. 若重新生成 split Verilog，重新核验 SVG、`../arch/gpgpu-rtl/filelist.f` 和当前 Chisel 源码一致性。
7. 若运行了 Verilator、Spike、OpenCL-CTS 或 Rodinia 回归，应在综合文档和本文记录命令、配置、backend、结果和日志位置。

---

## 13. 本文生成依据

本文主要依据：

- [Ventus 综合技术文档](ventus_gpgpu_comprehensive_technical_document.md)
- [2025 中文 ISA 手册](<doc/乘影指令集架构文档手册v20250321.pdf>)
- [2025 英文 ISA 手册](<doc/Ventus_Instruction_Set_Architecture_specification_v20250321.pdf>)
- [2023 中文架构手册](<doc/承影GPGPU架构文档手册v2.01.pdf>)
- [2023 英文架构白皮书](<doc/ventus GPGPU architecture whitepaper v2.01.pdf>)
- `ventus-gpgpu/`
- `ventus-gpgpu-isa-simulator/`
- `ventus-env/`
- `../arch/gpgpu-rtl/`

本文刻意保留不确定性和版本边界，便于 Agent 在后续任务中避免把“文档描述”、“当前 Chisel 实现”、“Spike reference model”、“split Verilog 快照”和“软件栈脚本”混为同一层事实。
