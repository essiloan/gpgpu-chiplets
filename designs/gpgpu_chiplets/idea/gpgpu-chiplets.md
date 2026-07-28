---
title: "GPGPU Chiplets 全系统架构入口与决策基线"
type: design-entry
status: reviewed
created: 2026-07-08
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_layout_revision: "modular-r8"
document_role: primary-architecture-authority
scope: "Babel harness input for designs/gpgpu_chiplets idea -> PRD -> arch_spec -> MAS"
confidence: medium-high
maturity: architecture-entry-reviewed-with-system-evidence-blockers
implementation_claim: none
profile_id: "gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3"
normative_requirement_range: "SYS-001..SYS-081"
required_architecture_artifact_count: 73
clock_architecture: "four independent-by-default 500 MHz top-level primary functional clock inputs; 25 MHz ancillary reference/monitor"
clock_plan_status: "CLKPLAN_F0_500 selected; 1 GHz and 2 GHz plans evaluated-not-selected"
current_gate: G0_ENTRY
next_gate: G1_PRD
claude_code_entry_id: CC-ENTRY-ARCH
claude_code_load_policy: full-idea-document-set-required
claude_code_selective_reading_allowed: false
---

# GPGPU Chiplets 全系统架构入口与决策基线

> **Claude Code 读取合同 | CC-ENTRY-ARCH | REQUIRED-FIRST。** Claude Code 或 Babel orchestration agent 必须先完整读取本文，再按[CC-LOAD-01..18 强制顺序](#12-文档集与阅读顺序)读取全部 idea Markdown；不得只依赖链接预览、摘要、单一专项 audit 或 parsed JSON。操作入口仅在完成架构输入装载后读取：[CC-ENTRY-OPS](99-workflow-entry-command.md)。

## 0. Claude Code 输入合同与链接路由

### 0.1 强制装载协议

| Claude Code 阶段 | 必须执行的读取动作 | 继续或停止条件 |
|---|---|---|
| `CC-BOOTSTRAP` | 完整读取本文，建立 authority、profile、scope、claim boundary、81 项需求和 73 项产物基线 | 未能复述规范性优先级或 current gate 时停止，不进入下游生成 |
| `CC-SEQUENTIAL-LOAD` | 按[完整清单](#12-文档集与阅读顺序)依次全文读取 `CC-LOAD-01..18`，不能因 token、已有摘要或专项任务而跳过 normative 文档 | 20 篇 Markdown 尚未全部进入上下文时，不得声称已理解完整 idea |
| `CC-MACHINE-CHECK` | 将全文结论与[CC-MACHINE-PROJECTION | parsed_idea.json](parsed_idea.json)、三张 SVG、服务器 parameter/generated manifests 逐字段核对 | 任一 profile、数量、接口、时钟、地址、需求或 claim 冲突时停在 `G0_ENTRY` |
| `CC-ORCHESTRATE` | 仅在上述步骤完成后读取[CC-ENTRY-OPS | Harness 推荐入口](99-workflow-entry-command.md)，再进入 PRD/ARCH/MAS workflow | 旧 PRD/arch_spec/MAS 仍须视为 stale/non-authoritative，直到重新生成和 semantic diff 通过 |

### 0.2 Claude Code 领域检索路由

定向任务也必须先装载 `CC-ENTRY-ARCH`。下表用于定位追加上下文，不授权跳过完整顺序中的其他文件；每个 audit 必须与对应 normative 文档同时读取。

| Claude Code 检索主题 | 必须先读的规范链接 | 随后读取的证据/audit 链接 |
|---|---|---|
| Topology、产品范围、Ventus reuse | [CC-LOAD-02 | 产品范围与计算架构](01-product-scope-and-compute-architecture.md) | [CC-LOAD-11 | 全系统审核](10-full-system-architecture-audit-and-closure-plan.md)、[CC-LOAD-17 | 参数/RTL 一致性审核](16-full-system-integration-consistency-audit-and-closure-plan.md) |
| HIPI、Host ABI、内部 AXI | [CC-LOAD-03 | HIPI、互连与 Host 合同](02-hipi-interconnect-and-host-contract.md) | [CC-LOAD-10 | HIPI 审核](09-hipi-architecture-audit-and-closure-plan.md)、[CC-LOAD-14 | AXI 审核](13-axi-architecture-audit-and-closure-plan.md) |
| DRAM、地址映射、系统控制 | [CC-LOAD-04 | Memory/DRAM 架构](03-memory-and-dram-architecture.md) | [CC-LOAD-13 | DRAM 审核](12-dram-architecture-audit-and-closure-plan.md)、[CC-LOAD-15 | 地址与系统控制审核](14-address-map-and-system-control-audit-and-closure-plan.md) |
| Boot、Security、RAS、DFT/JTAG | [CC-LOAD-05 | Lifecycle/Security/RAS/DFT](04-lifecycle-security-ras-and-dft.md) | [CC-LOAD-16 | DFT/JTAG 审核](15-dft-jtag-test-architecture-audit-and-closure-plan.md) |
| Clock、Reset、CDC/RDC、Physical | [CC-LOAD-06 | Clock/Reset/Physical](05-clock-reset-power-and-physical-closure.md) | [CC-LOAD-12 | 时钟域审核](11-clock-domain-architecture-audit-and-closure-plan.md) |
| Workload、KPI、PPA、模型参数 | [CC-LOAD-07 | Performance/PPA](06-performance-ppa-and-workload-closure.md) | [CC-LOAD-18 | 参数冻结 annex](llm-workload-dram-ventus-fixed-profile.md) |
| Requirements、artifacts、gates、risks | [CC-LOAD-08 | Requirements/Gates/Risks](07-requirements-artifacts-gates-and-risks.md) | [CC-LOAD-09 | Optimization/Change Control](08-optimization-and-change-control.md) |

## 1. 文档定位与权威模型

本文是 `designs/gpgpu_chiplets` 的主架构入口，面向 Babel harness 的 `idea -> PRD.md -> arch_spec -> MAS -> ready-for-rtl` 前端流程，并约束后续 RTL、verification、synthesis 与 physical design。本文独立给出理解全系统所需的目标、冻结决策、顶层拓扑、关键接口、时钟/复位、工作负载、DFT、安全、KPI、门禁与禁止项；领域子文档只展开细节，不得改变本文的系统级结论。

本入口不包含外部资料索引、网页引用、个人工作站路径、检索记录或历史综述。服务器工程路径、模块名、接口名和同目录资产属于可执行工程合同，可以保留。推荐启动方式、交互阶段和失败恢复属于操作信息，已与架构正文分离。

### 1.1 规范性优先级

发生歧义时按下列顺序裁决：

1. `SYS-001..SYS-081` normative requirements 与 `G0_ENTRY..G4_READY_FOR_RTL` gates。
2. 本主文档冻结的 system objective、topology、profile、capacity、frequency、PPA、scope 与 claim boundary。
3. `00..07` 领域规范子文档中的 interface、state、ownership、timing、security、DFx、PPA 与 verification contract。
4. 工作负载/DRAM/Ventus 参数冻结报告中的精确模型、量化、内存与参数推导。
5. `parsed_idea.json` machine-readable projection 与三张 SVG visual projection。
6. `08-optimization-and-change-control.md` 的 informative backlog，以及 `09..16` 八份HIPI、全系统、时钟域、DRAM、AXI、地址映射/系统控制、DFT/JTAG与参数/RTL一致性专项审核。
7. `99-workflow-entry-command.md` 的操作说明；该文件不构成 architecture authority。

同一优先级发生冲突时必须停止在 `G0_ENTRY`，不得自行选取较宽松解释。任何 architecture change 必须先修改规范真值，再同步 JSON、受影响 SVG、需求数量和产物数量；纯行文、导航或文件拆分不要求重绘未受影响的 SVG。

### 1.2 文档集与阅读顺序

| 顺序 | Claude Code 链接标记 | 装载职责 | 权威属性 |
|---:|---|---|---|
| 0 | [CC-ENTRY-ARCH | gpgpu-chiplets.md](gpgpu-chiplets.md) | 建立系统目标、冻结决策、权威顺序和 fail-closed 规则 | primary authority |
| 1 | [CC-LOAD-01 | 00-system-architecture-overview.md](00-system-architecture-overview.md) | 装载三张系统视图、架构评估与证据边界 | normative overview |
| 2 | [CC-LOAD-02 | 01-product-scope-and-compute-architecture.md](01-product-scope-and-compute-architecture.md) | 装载产品定位、logic die partition、GPGPU reuse/wrapper | normative detail |
| 3 | [CC-LOAD-03 | 02-hipi-interconnect-and-host-contract.md](02-hipi-interconnect-and-host-contract.md) | 装载 HIPI、dual AXI fabrics、host ABI 与场景 | normative detail |
| 4 | [CC-LOAD-04 | 03-memory-and-dram-architecture.md](03-memory-and-dram-architecture.md) | 装载 memory hierarchy、地址模型、MEM1G_4H | normative detail |
| 5 | [CC-LOAD-05 | 04-lifecycle-security-ras-and-dft.md](04-lifecycle-security-ras-and-dft.md) | 装载 boot、lifecycle、security、RAS、JTAG/DFT | normative detail |
| 6 | [CC-LOAD-06 | 05-clock-reset-power-and-physical-closure.md](05-clock-reset-power-and-physical-closure.md) | 装载 clock/reset/CDC/RDC、power、package、MMMC | normative detail |
| 7 | [CC-LOAD-07 | 06-performance-ppa-and-workload-closure.md](06-performance-ppa-and-workload-closure.md) | 装载 sizing、traffic、KPI 与 hierarchical PPA | normative detail |
| 8 | [CC-LOAD-08 | 07-requirements-artifacts-gates-and-risks.md](07-requirements-artifacts-gates-and-risks.md) | 装载 SYS requirements、spec split、gates、risk ledger | normative control |
| 9 | [CC-LOAD-09 | 08-optimization-and-change-control.md](08-optimization-and-change-control.md) | 装载最小化策略、推迟项与晋级条件 | informative guidance |
| 10 | [CC-LOAD-10 | 09-hipi-architecture-audit-and-closure-plan.md](09-hipi-architecture-audit-and-closure-plan.md) | 装载 HIPI 证据分级、纠错与关闭计划 | informative audit |
| 11 | [CC-LOAD-11 | 10-full-system-architecture-audit-and-closure-plan.md](10-full-system-architecture-audit-and-closure-plan.md) | 装载 SV 实例证据、跨域一致性与关闭计划 | informative audit |
| 12 | [CC-LOAD-12 | 11-clock-domain-architecture-audit-and-closure-plan.md](11-clock-domain-architecture-audit-and-closure-plan.md) | 装载 clock-source、CDC/RDC、gating、MMMC/CTS 审核 | informative audit |
| 13 | [CC-LOAD-13 | 12-dram-architecture-audit-and-closure-plan.md](12-dram-architecture-audit-and-closure-plan.md) | 装载 DRAM 几何、AXI、ECC/RMW、refresh、RAS 审核 | informative audit |
| 14 | [CC-LOAD-14 | 13-axi-architecture-audit-and-closure-plan.md](13-axi-architecture-audit-and-closure-plan.md) | 装载 AXI 五通道、ID/order、width/error/reset 审核 | informative audit |
| 15 | [CC-LOAD-15 | 14-address-map-and-system-control-audit-and-closure-plan.md](14-address-map-and-system-control-audit-and-closure-plan.md) | 装载 PA/LDS/CSR/system-control 审核 | informative audit |
| 16 | [CC-LOAD-16 | 15-dft-jtag-test-architecture-audit-and-closure-plan.md](15-dft-jtag-test-architecture-audit-and-closure-plan.md) | 装载 JTAG/TAP、scan/OCC/ATPG、MBIST、stack test 审核 | informative audit |
| 17 | [CC-LOAD-17 | 16-full-system-integration-consistency-audit-and-closure-plan.md](16-full-system-integration-consistency-audit-and-closure-plan.md) | 装载 parameters/generated RTL/idea 与软件、aux、power 一致性审核 | informative audit |
| 18 | [CC-LOAD-18 | llm-workload-dram-ventus-fixed-profile.md](llm-workload-dram-ventus-fixed-profile.md) | 装载模型、量化、DRAM 与 Ventus 精确参数证据 | normative parameter annex |

Claude Code 中的 `bba-architect` 必须验证每篇 frontmatter 的 `claude_code_load_id/previous/next` 与本表形成无断点链，并读取整个 `idea/*.md` 文档集，而不是只读取单一文件。主文档足以建立系统基线；生成 PRD、`arch_spec` 和 MAS 时则必须同时落实全部领域子文档与 [CC-MACHINE-PROJECTION | parsed_idea.json](parsed_idea.json)。任何缺失、重复 ID、断链或内容冲突均使 `G0_ENTRY` 失败。

### 1.3 状态与证据语义

| 状态 | 含义 | 下游可用性 |
|---|---|---|
| `authoritative` | 已冻结的目标、边界或合同 | 可具体化，不可静默改写 |
| `target-not-demonstrated` | 已接受但尚无可复现证据的 KPI | 可生成验证计划，不可宣称达成 |
| `modeled` | 仅有行为模型或 policy stub | 只能声明模型语义 |
| `TBD-blocking` | 缺失会改变接口、RTL 或验证空间 | 指定 gate 前必须关闭 |
| `TBD-nonblocking` | 当前可保留且已有 owner/关闭条件 | 可推进不受影响工作 |
| `implemented` | 已存在实现对象 | 不等于 verified |
| `verified` | 已有可复现实验或报告 | 只能在证据边界内声明 |
| `evaluated-not-selected` | 已评估但不属于当前 baseline | 不得成为 build、strap、CSR 或默认约束 |

## 2. 系统目标与产品边界

### 2.1 Product intent

系统是一个 **external-hosted、single-logic-die、HIPI-attached AI inference accelerator chiplet**。它复用唯一的 2-SM Ventus GPGPU，使用 logic die 上方的 1 GiB 3D DRAM stack 作为 device-local memory，在 ASAP7/no-tapeout 环境中完成从 architecture、RTL、verification、synthesis、P&R 到 GDSII/evidence 的数字全流程演练。

| 项目 | 冻结值 |
|---|---|
| P0 functional profile | `stories15M`，15,191,712 parameters，FP32，batch=1，context=256，greedy inference |
| P1 architecture profile | `SmolLM2-360M-Instruct`，361,821,120 parameters，W8 storage + FP32 execute，batch=1，context=1024 |
| 执行模式 | model-resident、device-local、forward-only autoregressive inference；one active sequence |
| Compute | 一个冻结的 Ventus GPGPU subsystem，2 SM、8 warp slots/SM、32-thread warp 对应 32 scalar FP lanes/SM；结构数不等同于持续 occupancy 或吞吐 |
| Memory | `MEM1G_4H`：1 base/interface die + 4 x 256 MiB data dies，1 GiB、64 banks |
| D2D | HIPI-only，AXI protocol profile + 2.5D physical profile |
| PDK/flow | ASAP7 + Cadence，no tapeout |
| PPA planning ceiling | `<=80 mm²`、`<=20 W`；项目预算上限，不是 ASAP7 可实现性或 closure 事实 |
| Implementation planning target | `<=72 mm²`、`<=18 W`，目标保留至少 10% budget margin；等待命名 corner/activity 的报告验证 |

P1 的 W8 仅是权重存储格式：matrix/tied-embedding 使用 group-64 symmetric signed INT8 与 FP32 scale，dequant、activation、KV、accumulation 和 non-matmul parameter 均为 FP32。系统不得宣称 native INT8 execution。

### 2.2 Explicit non-goals

Baseline 禁止或推迟以下内容：training、fine-tuning、backward/optimizer、multi-request serving、dynamic batching、preemption、第二 GPGPU/NPU、独立 SRAM/cache chiplet、片上 host CPU、full IOMMU、PASID/SVM、hardware coherency、PCIe/CXL/UCIe/BoW/AIB/CHI C2C、runtime DVFS、真实 DRAM array/TSV PHY、产品级 secure boot crypto、真实 package/tapeout signoff。

## 3. 冻结架构决策

| 决策域 | Authoritative baseline | 不允许的替代解释 |
|---|---|---|
| Topology | 一个 ASAP7 logic die + 一个垂直堆叠 `MEM1G_4H`；HIPI endpoint 位于 logic die 内 | 不得虚构 compute/memory/I/O hub chiplet 层级 |
| Compute reuse | 服务器端Ventus Chisel source与`parameters.scala`是regeneration authority，`rtl/gpgpu`是受manifest约束的生成投影；current profile v3仍冻结2-SM raw topology/ports | 不得手改生成SV或静默改变SM/scheduler/cache/pipeline/FPU/TensorCore；任何core parameter改变必须新profile、全量影响评审和再生成门禁 |
| DRAM authority | `rtl/dram` 是项目自有、可整体重构的 RTL/behavioral blackbox | 不得继承旧双 VIP 为 authority，也不得把模型称为 ASAP7 memory macro 或 JEDEC HBM/Wide I/O |
| Host/software | 外部 host + non-coherent software-managed device memory + atomic descriptor/doorbell | 不得引入片上 CPU、coherent attach、complex queue/runtime |
| Internal fabrics | 1024-bit AXI4 `2M x 1S` data fabric + 独立 32-bit AXI4-Lite `1M x 2S` control fabric | 不得合并为 `2M x 3S` 宽 crossbar，不得让 control 依赖 DRAM backpressure |
| Address/control | `ADDRMAP_V1`：DRAM system PA `0x0000_0000..0x3FFF_FFFF`，五个 4 KiB CSR 页 `0x4000_0000..0x4000_4FFF`，其余 64-bit PA default-deny；local system controller 是固定功能 hardware FSM/sequencer | 不得运行时重定位 DRAM/CSR、把 32-bit raw GPU address称为32-bit DPA、截断高位后译码、或引入隐式 management CPU/firmware |
| D2D | HIPI AXI/Packet/Flit/2.5D profile，唯一外部传输协议 | 不得增加 fallback/future D2D protocol；HIPI 不用于 logic die 到 DRAM stack |
| Clocking | 四个 independent-by-default 500 MHz 功能域；`CLKPLAN_F0_500` 唯一有效 | 不得暴露 1/2 GHz plan selector、runtime DVFS 或 live clock switching |
| Test/debug | package TAP/eligible boundary scan、authorized project SYSDBG、segmented instrument network、evidence-sized scan/ATPG/OCC、per-instance MBIST与supplier-owned IEEE 1838 target分层 | 不得把JTAG等同完整DFT；LOCKED无AXI ingress owner；无RTL/Modus/collateral时不宣称实现或标准符合性 |
| Claims | architecture/model/target 与 implementation/verification/signoff 严格分级 | 端口、stub、模型或 roadmap 不构成能力已实现证据 |

### 3.1 GPGPU 与 DRAM 变更权限

`ventus-gpgpu/ventus/src/top/parameters.scala`和相关Chisel source是服务器端regeneration authority，`designs/gpgpu_chiplets/rtl/gpgpu`是其受控integration projection。允许在idea与profile共同评审后修改`parameters.scala`，但必须通过Scala compile、profile validation、CIRCT split-Verilog、一模块一文件分区、逐文件hash/source manifest、Verilator full-filelist lint与C++ model compile，再原子覆盖目标树；禁止手改生成SV或绕过warning ledger。Current profile v3不改变2-SM/core raw topology；系统层仍只新增`gpgpu_subsystem_wrapper`、host command/CSR field packer、TL-like A/D-to-AXI4 adapter、source/ID scoreboard及clock/reset/status/debug/security/DFx shell。

`designs/gpgpu_chiplets/rtl/dram` 具有完整架构修改权限。允许重构模块层级、capacity organization、bank/channel/layer mapping、latency/refresh、ECC/scrub/repair、error injection 和 test interface，但必须保持：一个 stack、一个无用户容量的 base/interface die、四个 256 MiB data dies、64 logical banks、1 GiB、3D DRAM Stack + TSV、logic-die controller 与 non-synthesizable storage/PHY/package model 分离。

## 4. 全系统架构视图

三张 SVG 是同一架构的互补 visual projection。图形用于快速建立系统边界，规范语义仍以本文、领域合同和 `SYS` requirements 为准。

### 4.1 详细系统分解

![GPGPU chiplets detailed full-system architecture](assets/chiplet-clean-sheet-detailed-full-system-architecture.svg)

该视图表达 subsystem ownership、四个功能 clock/reset domain、GPGPU/HIPI 两个 data initiator、dual AXI fabrics、DRAM controller/stack blackbox、DFT/JTAG 与 source/ID mapping。

### 4.2 目标边界与 closure gate

![GPGPU chiplets target architecture](assets/chiplet-full-system-target-architecture.svg)

该视图冻结唯一 topology、1 GiB stack、500 MHz baseline、PPA envelope、HIPI 2.5D external link 与 model-only/signoff claim boundary。

### 4.3 生命周期与签核路线

![GPGPU chiplets lifecycle and signoff roadmap](assets/chiplet-lifecycle-and-signoff-roadmap.svg)

该视图表达 POR、clock-alive/reset release、identity/profile gate、data-plane enable、fault recovery、verification depth 和 evidence promotion。图中 stage 名称不表示当前阶段已经完成。

## 5. 顶层组成与数据流

```text
External host/runtime
  -> HIPI 2.5D link
  -> gpgpu_chiplet_top (ASAP7 logic die)
       clk_hipi: HIPI protocol/link, bulk adapter, control adapter
       clk_sys : lifecycle, system CSR/debug, JTAG gateway, control fabric
       clk_gpgpu: frozen GPU + command/memory wrapper
       clk_mem : AXI4 data fabric + dram_stack_controller
       DFT complex: package TAP, scan/ATPG/OCC, MBIST, stack access
  -> project-defined 1024-bit wide-TSV command/data/status boundary
  -> MEM1G_4H
       base/interface die, no user capacity
       data die 0..3, 256 MiB each
```

### 5.1 Module ownership

| Block | Owner and role | Baseline boundary |
|---|---|---|
| `gpgpu_subsystem_wrapper` | command/CSR adaptation、raw source preservation、TL-like-to-AXI conversion、status/debug shell | frozen `GPU` remains unchanged |
| `axi_mem_fabric_2m1s` | GPGPU memory + HIPI bulk -> DRAM controller；1024-bit data、64-bit byte address、8-bit downstream ID | one active W burst；AW allocates owner through expected WLAST；same-ID ordered、cross-ID burst completion reorder allowed、R-beat interleave disabled；B/R routed by live context |
| `axil_ctrl_fabric_1m2s` | authorized HIPI/JTAG ingress -> GPGPU command CSR + system CSR/debug | 32-bit、64-bit byte address、no ID、one global operation、no posted write；full 64-bit decode；`0x4000_1000` 归 GPGPU command slave，其余 implemented CSR 页归 system slave；decode miss=`DECERR`，known-target policy/shape fault=`SLVERR` |
| HIPI endpoint | standard-side AXI unit/Packet/Flit/2.5D adaptation、link lifecycle、retry/replay | project `TC_*` only scheduler classes；electrical PHY modeled |
| `dram_stack_controller` | AXI target、scheduling、refresh、ECC/scrub/repair、QoS/RAS、wide-TSV protocol owner | synthesizable logic-die block |
| DRAM stack blackbox | layer/bank/storage/timing/TSV/test behavior | non-synthesizable memory/package model |
| Local system controller | fixed-function boot/reset/link/memory/GPGPU sequencing、activity state、policy gate、fault containment与CSR event aggregation | 无取指/程序存储器，不是host CPU、firmware processor或product RoT；不作为通用AXI memory master |
| DFT/JTAG complex | TAP/boundary scan、debug gateway、scan/OCC、MBIST、stack access | lifecycle-gated and separately verified |

当前计算实例必须由服务器端Ventus source/`parameters.scala`受控生成到`designs/gpgpu_chiplets/rtl/gpgpu`：`filelist.f`固定为285个唯一、存在且逐文件hash匹配的source entry，对应285个source-level modules；顶层仍为2个`SM_wrapper`、1个`Scheduler`及CTA/cluster/L2 arbiters。Exact filelist/top/source/generation/verification hashes以目标树`manifests/`为准，不在正文复制第二套易漂移digest。任何module count、端口、层级、位宽、reset、实例数量、profile ID或manifest integrity不一致都阻断`G0_ENTRY/G4_READY_FOR_RTL`；修复路径是共同修改idea/Scala并全量再生成，而不是让旧SV或手工patch覆盖regeneration authority。

### 5.2 Data, control and test paths

| Path | Ordered route | Required invariant |
|---|---|---|
| Kernel memory | `GPU A/D -> memory adapter -> AXI CDC -> data fabric -> DRAM controller -> wide TSV` | source/ID/order/backpressure preserved；no combinational input-output path |
| Model provisioning/readback | `host -> HIPI bulk -> AXI CDC -> data fabric -> DRAM` | static aperture firewall + buffer ownership + fence |
| Launch/status | `host -> HIPI control -> AXI-Lite CDC -> control fabric -> command CSR -> GPU host_req/rsp` | shadow descriptor + atomic doorbell + one active launch |
| Debug | `JTAG TCK -> SYSDBG async request/response bridge -> ctrl_ingress_mux -> allowlisted CSR` | one outstanding；TEST/authorized DEV only；LOCKED从不取得bus owner；非RISC-V DTM/DM |
| Safe JTAG status | source-domain snapshot -> one-way mailbox -> optional TAP-local `SAFE_STATUS` | minimal RO、valid/epoch/stale；无AXI request、无AON guarantee |
| Scan/stack test | evidence-sized dedicated scan + `INSTRUMENT_ACCESS` -> OCC/MBIST/provider stack access | test clocks/resets/modes与functional enable隔离；width/FPP/topology未由evidence前不冻结 |

Raw GPGPU每个**实际accepted**的`source[15:0]`必须通过16-entry remap scoreboard映射到AXI ID`0x00..0x0F`并在D response原样恢复；current RTL应满足`source[15]=0`、`source[14]=SM`，read/fill路径可达值进一步受MSHR index限制，opcode-specific source domain在G4前由directed truth table关闭。16 entries限制并发，不限制tag值域。HIPI bulk最多8个outstanding，使用`0x10..0x17`。一个downstream ID在read/write两类中合计最多一个live transaction，terminal response前不得复用、截断或alias。Data fabric同时只允许一个active W burst：AW handshake建立owner和expected-beat context，中央W ingress只对该owner前进，到expected `WLAST` handshake后释放W owner；其ID slot继续保留到B handshake。W可以早于AW出现，但fabric可保持`WREADY=0`，不能把W-before-AW当成协议错误；manager的`AWVALID/WVALID`不得等待`READY`。两个master的W data不得交织。Decode miss的well-formed write由default sink吸收完整W burst后返回一次`DECERR`；known-target policy/shape fault吸收完整burst后返回一次`SLVERR`。冻结`GPU` raw D没有error/poison位且ready恒1，AXI memory error只能由wrapper first-fault、停止新allocation、drain、epoch quarantine与同步core reset闭环，精确opcode/address/mask/D-response truth table在G4前关闭。

Host command 使用 shadow descriptor 和单一 doorbell commit。`HOST_OWNED -> DEVICE_OWNED -> RESULT_READY` 是 baseline buffer ownership 状态；`DEVICE_OWNED` 期间 HIPI bulk read/write 均被拒绝，completion/fault + drain/readback fence 后才恢复 host ownership。标准 ARQ 必须在 PAIF 以下透明完成，不能把重放数据二次交付给 AXI adapter；软件重试或 duplicate doorbell 则由 ABI `launch_sequence` 与 atomic commit 规则抑制。禁止为此在标准 Packet/Flit payload 中插入 project transport sequence。

Wrapper auxiliary contract固定为：`io_cycle_cnt[19:0]`由epoch-local wrapper 64-bit cycle counter低20位驱动，只服务raw trace；`io_icache_invalidate`只能在kernel-text全部write responses与provision fence完成、无active launch且raw/AXI/CDC context全空时产生一周期pulse，并在下一doorbell前由wrapper state确认；`io_host_rsp`的`ready`只在single-entry completion capture slot可用时置1，每次handshake恰捕获一次WG ID并与active `launch_sequence`/expected WG ID关联，duplicate、mismatch、stale epoch均进入first-fault。Raw instruction counters绑零，不能广告为telemetry。

外部software/runtime是可交付架构的一部分，必须包含model converter、versioned image builder/manifest、Ventus/OpenCL kernel set与执行schedule、host driver/runtime、CPU numerical reference和performance harness。Provision顺序固定为：提交全部bulk writes -> 等待每个B terminal response -> 执行provision fence/commit并核对byte count、model/profile/revision、region和memory/ECC validity -> 必要时执行quiescent icache invalidate -> doorbell。Readback顺序固定为：捕获matching completion/fault -> drain相关context -> completion/readback fence -> 转移ownership -> host读取。Baseline没有on-chip cryptographic hash engine；“integrity”只表示上述manifest/byte-count/memory-validity检查，optional digest必须由host计算并通过完整readback或受信生成流程核对，不得广告hardware cryptographic verification。

### 5.3 `ADDRMAP_V1` 与地址路由

全系统地址是 64-bit byte address，所有范围均为半开区间 `[base,end)`；`2^64` 作为顶端数学哨兵，不编码成错误的 `end_exclusive=0xFFFF_FFFF_FFFF_FFFF`。当前版本冻结以下唯一布局：

| System PA range | Size | AXI path / owner | Baseline semantics |
|---|---:|---|---|
| `[0x0000_0000_0000_0000, 0x0000_0000_4000_0000)` | 1 GiB | AXI4 data fabric -> `dram_stack_controller` | `DRAM_SYS_BASE=0`；DPA=`system_pa[29:0]`；再由固定 region、buffer ownership和lifecycle policy收窄。 |
| `[0x0000_0000_4000_0000, 0x0000_0000_4000_1000)` | 4 KiB | AXI4-Lite -> `system_csr` | identity、architecture/profile/ABI/regmap/build/capability；early-management read allowlist。 |
| `[0x0000_0000_4000_1000, 0x0000_0000_4000_2000)` | 4 KiB | AXI4-Lite -> `gpgpu_command_csr_adapter` | launch shadow、wrapper metadata、doorbell；该 slave 独占 write accept、side effect 和 BRESP。 |
| `[0x0000_0000_4000_2000, 0x0000_0000_4000_3000)` | 4 KiB | AXI4-Lite -> `system_csr` | completion、buffer ownership、first-fault与ack/clear；跨域事件先进入coherent mailbox/snapshot。 |
| `[0x0000_0000_4000_3000, 0x0000_0000_4000_4000)` | 4 KiB | AXI4-Lite -> `system_csr` | boot/activity/link/memory/clock/reset/control status和有限action request。 |
| `[0x0000_0000_4000_4000, 0x0000_0000_4000_5000)` | 4 KiB | AXI4-Lite -> `system_csr` | RAS、audit和atomic performance snapshots；只广告实际实现或显式建模项。 |
| `[0x0000_0000_4000_5000, 2^64)` | remainder | no target | default-deny decode hole，返回`DECERR`并记录地址；无side effect。 |

`address_map.yaml` 只拥有global aperture/page base、size、owner和policy；`system_registers.rdl` 只拥有各4 KiB页内的relative register offset、field、access、reset和side effect。生成器将二者链接成RTL decode、software header、RAL和文档并做冲突检查，禁止任一文件复制另一方的权威字段。

Frozen `GPU` 对外 raw A address 是32-bit byte address，不是32-bit DPA。`SourceA.sv` 由tag/set/offset形成完整32-bit地址，而DRAM DPA只有30 bit；wrapper只在`GPU_addr[31:30]==2'b00`、raw request属于allowlist、128-byte alignment成立且整个line位于当前`DEVICE_OWNED` buffer时接受，随后执行`system_pa={34'b0,GPU_addr[29:0]}`。不再保留可配置 `gpgpu_mem_window_base`。任何高位、加法回绕、region/buffer跨界或reserved-hole访问都在AXI issue前触发wrapper first-fault/fail-stop。

Ventus local LDS窗口固定为 `[0x7000_0000,0x7002_0000)`，由core LSU在进入external cache/memory path前选择；它不是system PA、DRAM alias或可配置MMIO。该数值落在`ADDRMAP_V1`的default-deny hole中，因此若错误泄漏到raw A，wrapper必须拒绝。`PDS_BASEADDR`是实际传播并参与external address calculation的32-bit DPA字段；current RTL中的`KERNEL_ASID`、`ASID`和`GDS_SIZE_TOTAL`无消费路径，`GDS_BASEADDR`虽进入CTA queue但未传播到CU，baseline全部常量驱动为零且不生成可写CSR。只有新的RTL/use-path证据与architecture revision才能重新开放。

所有decode先验证完整64-bit地址，再做page/subregister选择，禁止先截断成32 bit。AXI burst end使用至少65-bit中间量计算 `end_exclusive={1'b0,AxADDR}+((AxLEN+1)<<AxSIZE)`，并同时证明无carry、4 KiB不跨界、首尾属于同一aperture/DRAM region/ownership buffer。System register profile固定32-bit little-endian word、4-byte alignment；ordinary RW字段的byte write仅按SystemRDL允许的`WSTRB`生效，doorbell、ack、clear、action和snapshot trigger必须`WSTRB=4'b1111`。

## 6. HIPI 与 Memory 合同摘要

### 6.1 HIPI-only profile

项目按 `GB/T 46280.1-2025` 至 `.5-2025` 分层，baseline 只启用 AXI profile；项目选择 128-bit standard-side AXI data unit、256-bit Packet 以及 AW/AR/WDATA/RDATA/WRSP 到 CN `1/2/3/4/5` 的映射。Endpoint 的 project converter 采用固定 8:1 比例：host write 把按地址递增的八个 16-byte standard-side beats及其 strobes打包为一个 128-byte internal AXI beat，host read把一个 internal beat串行化为八个 standard-side beats。Baseline 只接受128-byte对齐、总字节数为128倍数、standard-side `AxSIZE=4`、8..128 beats的INCR事务，映射为internal `AxSIZE=7`、1..16 beats；任何标准侧长度上限和属性合法性仍须由现行正式文本条款复核，状态为 `selected-with-clause-evidence-blocker`。PAIF `ready=1` 表示 backpressure。Data-link 层选择 CRC9 + 标准 ARQ，ECC10/FEC 关闭；ARQ 从请求指针重放缓冲区窗口，不是“只重传一个错误 Flit”。Physical target 为 `.5` 2.5D NRZ，但不构成 physical compliance claim。

`TC_CTRL/TC_WR/TC_RD/TC_RAS` 只表示项目 scheduler traffic class，不是标准 CN、VC 或 Lane。Packet/Flit credit、UDI、U1/U2 与 product-defined custom data plane 在 baseline 关闭；protocol/remote loopback 不作为 baseline capability。PAIF 宽度、Flit payload、CPIF serialization、replay depth、Lane/macro/IO/rate、sideband mode/frequency、forwarded/recovered clock、bump/package collateral 全部保持 ledgered blocker；行为 PHY 不构成 physical compliance。

HIPI 带宽不得由课程示例的 `4 lanes x 32 IO/lane x 8 Gbit/s/IO` 反向冻结。当前只冻结 `clk_hipi=500 MHz` 的数字功能域；`B_PAIF`、`B_CPIF` 与 `B_PHY_raw` 必须在 PAIF/Flit/CPIF/Lane/rate profile 关闭后分别计算，最终 sustained payload 取三者瓶颈并扣除 Packet/Flit/control/retry/backpressure 开销。冻结 workload 给出的 provision-only 下界为 P0 约 `0.608 GB/s`、P1 约 `0.385 GB/s`，真实目标仍需加入协议开销、裕量和 trace evidence。

### 6.2 MEM1G_4H geometry

| Parameter | Frozen value |
|---|---:|
| Stack/data layers | 1 stack / 4 data dies |
| Capacity | 4 x 256 MiB = 1 GiB |
| Base/interface die | 1，0 user bytes |
| Banks | 2 bank groups/die x 8 banks/group = 16 banks/die；64 total；每个aligned beat选择一个layer/group gang并跨其8个bank条带化 |
| Payload | 1024-bit user data = 8 banks x 128-bit/16-byte contribution；128-byte beat + 128-bit byte mask；ECC check sideband 72 bit |
| Frequency | 500 MHz behavioral controller/model profile |
| AXI transaction slots | 24 shared/dynamic；由 GPGPU 16 + HIPI 8 个唯一 downstream IDs 决定；无 read/write 固定分区 |
| Memory-op queue | depth 32 仅为 G3 实现 seed；read-return 与 maintenance reserve 为 blocker |
| Maximum internal AXI burst | 16 x 128-byte beats = 2048 bytes；HIPI standard-side为8..128 x 16-byte units，最终条款复核前不称标准固有限值 |
| DPA | 30 bit，range `0x0000_0000..0x3FFF_FFFF` |

Address mapping固定为：`ADDRMAP_V1`由全局`address_map.yaml`拥有并选择`DRAM_SYS_BASE=0`；`parameters.scala`只导出profile/base mirror并在不匹配时阻断build。对每个DPA byte，`[3:0]`是128-bit bank slice内byte，`[6:4]`同时是beat内16-byte chunk与bank-within-group，`[8:7]`是layer、`[9]`是bank group、`[19:10]`是column、`[29:20]`是row。一个aligned 128-byte beat覆盖`base+0..127`，因而在所选layer/group gang内遍历全部8个bank，而不是只看`AxADDR[6:0]=0`就认定bank 0。每bank为`1024 rows x 1024 columns x 16 bytes = 16 MiB`；`4 x 2 x 8 x 16 MiB = 1 GiB`。Device regions固定为weight/KV/workspace/token-I/O/runtime+kernel-text/diagnostic-buffer/reserved=`416/96/192/16/16/32/256 MiB`；`START_PC`必须4-byte aligned并落入当前launch授权的kernel-text suballocation。

`DRAM_MODEL_V0_COMPAT`使用read hit/miss`24/48`、write commit`20`、read/write turnaround`4`、refresh interval/block`3900/32` cycles per layer，并导出`4096` idle-cycle scrub-issue **model seed**；这些只服务deterministic smoke regression，不是产品DRAM timing或可靠性目标。产品scrub仍以full-pass deadline、带宽/功耗预算、refresh优先级、暂停/恢复和完成进度定义。每个128-bit bank slice使用9-bit SECDED check metadata；partial`WSTRB`必须做line-locked atomic RMW，初始化必须建立data/ECC validity，未初始化读取返回error。

## 7. 多时钟域、复位与物理边界

### 7.1 唯一选定频率

| Clock | Frequency / period | Ownership and relationship |
|---|---|---|
| `clk_sys` | 500 MHz / 2.0 ns | management、control fabric、CSR/debug |
| `clk_gpgpu` | 500 MHz / 2.0 ns | frozen GPGPU + wrapper |
| `clk_mem` | 500 MHz / 2.0 ns | 1024-bit data fabric + DRAM controller |
| `clk_hipi` | 500 MHz / 2.0 ns | HIPI protocol/link digital logic |
| `ref_clk` | 25 MHz / 40 ns | ancillary reference/clock-health-model input；不通过普通 RTL 产生四个 500 MHz root |
| `clk_hipi_sb` 或并行 sideband | `TBD-blocking` | 由正式 P5 profile、sideband mode 与实现预算共同确定；不得沿用 250 MHz 课程示例 |
| HIPI TX/RX forwarded/recovered | `TBD-blocking` | 由已选 modulation、line rate、gearbox 与 PHY/package contract 推导；仅在 PHY blackbox 建模 |
| JTAG `TCK` | `JTAG_TCK_S0`: 25 MHz nominal，50 MHz planning ceiling | asynchronous package TAP/debug planning profile；target-not-demonstrated，不是器件能力 |
| Scan shift | `SCANPLAN_S0`: <=50 MHz planning ceiling | dedicated DFT planning profile；target-not-demonstrated且最终值由post-insertion evidence sizing；OCC capture uses each 500 MHz functional source |

`CLKPLAN_F0_500` 是唯一 authoritative functional plan。当前 integration baseline把四路 500 MHz clock直接作为 `gpgpu_chiplet_top` primary input；`clock_reset_manager` 不实现 `ref_clk x20`、PLL 或 frequency selector。四个 root 即使同频、共享 future reference或 PLL设想，也在本 revision永久按 independent-by-default/asynchronous处理；任何同步关系收缩都要求新 architecture revision、macro/phase/latency/skew/jitter evidence 与重新签核，不能静默删除 protocol CDC。1 GHz与2 GHz只保留 `evaluated-not-selected` 记录，不得成为 strap、CSR、runtime option、default MMMC view或 regression target。

500 MHz 的选择与冻结 workload 相匹配，但只能形成上界模型：当前 SV 证明 2 SM 和每 SM 32 个 scalar FP lane；若且仅若每 lane 每 cycle 完成一个 vector FP32 FMA，则 arithmetic issue-width ceiling 为 `2 x 32 x 2 x 500 MHz = 64 GFLOP/s`，不含 TensorCore、stall、instruction mix 或 kernel mapping，也不是 achieved throughput。当前 `GPU.io_inst_cnt_0/1` 在 SV 中绑零，`io_cycle_cnt[19:0]` 是只用于 trace 的输入，因此 KPI 必须使用 wrapper-owned 64-bit cycle/transaction counters和可复现实测，不能把这些 raw 端口当作有效计数器。1024-bit memory path 的逻辑峰值为 64 GB/s；`38.4 GB/s` 是选择的 60% synthetic 验证目标，不是已证明 sustained bandwidth。

### 7.2 CDC/RDC and reset

跨域只允许：quasi-static single-bit 2+ stage synchronizer、toggle/pulse-stretch+ack、bounded async command/response FIFO、req/ack mailbox、AXI protocol-aware CDC FIFO或 registered Gray-pointer structure。多 bit payload不得逐 bit同步；AXI五通道可以各用独立异步 FIFO，但每个 channel 的次序、VALID payload稳定性、ID、expected-beat、AW/W association、response context和reset epoch必须端到端保持，不能把相对 AW/W 延迟当作固定关系。每个 crossing必须登记 source/destination clock/reset、primitive/depth、payload/ordering、reset epoch、source toggle rate/MTBF input、Gray-bus skew/max-delay、liveness/assertion、CDC/RDC/reconvergence结果和有 expiry 的 waiver owner。两级是结构下限，不是定量 MTBF证据；`set_clock_groups -asynchronous` 也不构成 CDC signoff。

顶层 `por_n` 与 project-owned domain reset 采用 asynchronous assertion / local synchronous release；所有目标域所需 source clock/blackbox clock 必须先稳定，再按 system -> HIPI management/training -> software compatibility -> memory init -> GPGPU wrapper/core -> command/bulk enable 的顺序释放 reset/enable。冻结 `GPU` 的 `reset` 是 active-high synchronous input，wrapper 必须把 `rst_gpgpu_n` 适配为同步 active-high core reset，不得宣称 raw core register 异步复位。局部 reset 前必须停止新 allocation 并 drain；冻结 GPGPU 错误路径按 fail-stop/reset + epoch quarantine 处置，不写入不存在的 poison 位。

Baseline只有一个logic supply/power domain和fixed-frequency leaf-clock-gated idle：四个top-level root input保持运行，clock/reset/fault/refresh/training等必要control leaf保持可用，bulk leaf只能在quiescence ack后由characterized ICG关闭。当前GPU无internal RTL clock gate；只允许wrapper外coarse gate，wake时先开clock并保持synchronous`GPU.reset`。`clk_sys`不是AON power domain；无UPF power-off state、retention、isolation或level shifter，也无runtime voltage/frequency transition。Thermal critical只能产生bounded-latency **containment request/event**（停止新allocation、throttle/drain/fail-stop并向外部platform请求处置）；在未实现PMIC/power-controller接口前不得称on-die emergency shutdown。`ref_clk` monitor、total clock-loss readout与reset-cause retention仍需independent supervisor/storage evidence。

## 8. Lifecycle、Security、RAS 与 DFT

Security lifecycle 固定为 `TEST/DEV/LOCKED`；system activity 与 HIPI link/link-power state 独立建模。Data plane 只能在clock alive、domain reset released、DRAM data/ECC valid initialization或verified preload完成、optional repair-profile结果明确、HIPI ready、identity/profile/ABI/build compatible、security policy pass且no fatal fault时开放。Mismatch必须fail-closed。

Baseline security 是最小可验证 policy：static aperture firewall、descriptor range/version check、atomic doorbell、debug lifecycle gate、sticky first-fault、build/profile/capability CSR 与 modeled authentication result。不存在真实 RoT、credential store 或 crypto engine 时不得宣称 secure boot/product security。

Local system controller 是`clk_sys`中的fixed-function hardware FSM/sequencer，不运行firmware。其硬件输入为clock/reset qualification、HIPI profile/link、software compatibility latch、DRAM init/valid、wrapper completion/fault、memory/HIPI/RAS/thermal mailbox和modeled lifecycle/auth；输出只包括domain release/request、fixed firewall enable、DRAM init/recovery request、GPGPU launch/release gate、HIPI retrain request、IRQ/alert与snapshot request。软件不得写clock frequency/root mux、lifecycle、DRAM/CSR base/limit、repair mask或任意raw reset bit。

控制寄存器遵循：identity/capability和hardware state为RO；ordinary配置为RW且可由one-way lock保护；sticky event为RO+明确W1C/ack寄存器；命令为WO write-one pulse；clear-on-read禁用。Reserved bits读零写忽略，unmapped register返回`DECERR`；已decode但未授权、read-only write、非法枚举/状态、unaligned或unsupported strobe返回`SLVERR`且无side effect。Implemented wrapper/system counter固定为64-bit saturating，达到全1后保持饱和并设置overflow sticky；counter/address通过显式snapshot sequence或稳定LO/HI pair读取，禁止torn value。Side-effect write只能在AW/W同owner/epoch配对、完整校验且只接受一次后产生；会中断其返回路径的reset/retrain/reinit action须在B handshake后再进入pending execution。

Activity state仍只有`RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY`；不增加与之竞争的`BOOT_STATE`或`S_ERR`编码。`RECOVERY`携带`fatal_latched/recovery_required`状态，若不能有界drain或前置条件失败则保持data plane关闭并等待更高层reset。First-fault clear要求cause已撤销、相关context已drain、sequence/epoch匹配和owner/lifecycle授权；`LOCKED`禁止JTAG system-bus ownership与所有SYSDBG write/read，只有TAP-local `BYPASS/IDCODE`及可选最小RO `SAFE_STATUS`，不得让正常HIPI受权恢复永久失效。Optional single IRQ为pending source的level OR，source通过completion ACK、fault clear或RAS-specific ACK解除，IRQ状态本身不另设重复clear语义。

RAS 至少覆盖 protocol/transport、memory、compute/watchdog、clock/reset、thermal/power、security/access fault；每类错误必须有 severity、containment owner、counter、first-fault record、clear policy 和 recovery result。处置必须按 requester capability 区分：HIPI/AXI requester 可接收标准 AXI error；冻结 GPGPU raw D 无错误位，fatal memory/protocol fault 必须由 wrapper fail-stop、外部 context drain、epoch quarantine 和 core reset闭环，不能虚构 core poison/error completion。

Test architecture 必须同时具备：

- IEEE 1149.1-2013 published-baseline-style package TAP与BSDL-eligible static digital boundary cells；`TRST_n` presence由physical profile选择，TDO有output-enable；
- `SYSDBG_ACCESS`与可选`SAFE_STATUS`分离；前者只在TEST/authorized DEV经TCK/`clk_sys` CDC访问allowlisted system CSR，后者是无bus request的最小RO snapshot；两者都不是RISC-V DTM/DMI/DM；
- 一个TEST-only `INSTRUMENT_ACCESS` gateway与reset-default-closed segmented network；只有真实ICL/PDL/retarget evidence后才称IEEE 1687；
- 按clock/reset/power/floorplan/ATE/test-time/power evidence sizing的hierarchical compressed scan、per-domain OCC、ATPG、test points与denominator；不冻结6/8/16/16:1或99%/90%；
- per-instance memory inventory与MBIST；flop/CSR进入scan而非泛化MBIST，DRAM blackbox只做model BIST，repair需真实spare/delivery evidence；
- memory supplier/package owner提供的IEEE 1838 target、assembly-stage topology、serial/FPP和TSV test；不冻结16-bit FPP或fixed chain，missing die不能执行自身bypass；
- HIPI只保留profile-derived test hook，PRBS/loopback/lane repair/IEEE 1149.6均未选；protocol/remote loopback默认disabled；
- TAP/system/DFT/functional reset独立，destructive test通过quiesce进入并在退出后reset/invalidate/reinit/retrain/epoch/compatibility，不直接回OPERATIONAL。

JTAG 不是完整 DFT 的替代。Architecture intent、RTL reachability、inserted child netlist、DFT DRC、ATPG fault-model denominator/coverage、真实BSDL/CTL/ICL/PDL/provider collateral、ATE与silicon/package result必须分别声明。当前server `MODUS_NOT_ON_PATH`，harness最多给出`architecture-readiness/manufacturing_test_claim=prohibited`；不得由端口、MAS模块、SVG或audit PASS推断production DFT。

## 9. KPI、PPA 与验收边界

| Profile | Functional/quality gate | Performance target | Evidence status |
|---|---|---|---|
| P0 | stories15M FP32 token/logit golden；context 256 | warm TTFT `<=200 ms`；decode `>=100 token/s` | target-not-demonstrated |
| P1 | SmolLM2-360M W8 相对同 revision FP32-dequant perplexity increase `<=1.00%` | warm TTFT `<=5000 ms`；decode `>=10 token/s`；ITL median/p95 `<=100/150 ms` | target-not-demonstrated |
| Provision-only | P0 60,816,028-byte / P1 384,618,240-byte image；含 integrity/status/fence，不含 launch/first output | P0/P1 `<=100/1000 ms`；无开销 payload 下界 `0.608/0.385 GB/s` | target-not-demonstrated |
| Cold end-to-end | 非驻留模型，从 host submit 到 first output | `TBD-blocking: OI-PERF-007`；不得短于 provision-only + warm components | target-not-demonstrated |
| Memory | aligned-line/byte-lane bijection、8-gang/64-bank-slice coverage、ECC/refresh/backpressure | sustained `>=38.4 GB/s` synthetic stream | target-not-demonstrated |
| PPA | selected 500 MHz plan only | target `72 mm²/18 W`，hard `80 mm²/20 W` | target-not-demonstrated |

Warm TTFT 包含 HIPI command、descriptor acceptance、prefill、first decode 与 completion visibility，不包含首次 model provisioning。`PROVISION-ONLY` 与 `COLD-E2E` 必须分别报告，禁止把 model load 与 first output 混成一个更短的“cold provisioning”指标。每个 profile 先 5 次 warmup，再 30 次 measured runs；记录 model revision/size、prompt/output、sampling、clock、DRAM/HIPI model、simulator/build ID，并报告 min/median/p95/max。模型 footprint、KV/activation peak、bytes/token、sustained bandwidth、compute utilization 与 control/CDC stall 必须同时闭合。

PPA 必须按 hierarchy 预算并回收：frozen GPGPU、wrapper/adapters、data/control fabrics、HIPI digital endpoint、DRAM controller shell、management/security/RAS/DFT、clock/reset 与 physical margin。Raw elaboration、generic synthesis、blackbox estimate 或单模块 timing 不能证明 full-chip 500 MHz/PPA closure；最终结论需要 selected-profile SDC/MMMC、post-route timing、area、power、thermal 和 workload evidence。

## 10. 需求、产物与阶段门禁

规范需求范围固定为`SYS-001..SYS-081`，连续且无重复；required architecture artifacts固定为73个。每条requirement必须映射到artifact、implementation object、verification method、evidence path和status。Orphan requirement、无owner的裸`TBD`、stale evidence或capability-without-implementation均为gate failure。

| Gate | Required outcome | 不允许的越级 |
|---|---|---|
| `G0_ENTRY` | 文档集、JSON、SVG、profile v3、81项需求/73项产物与285-entry SV source/generation/verification manifests一致；无规范冲突；旧PRD/arch_spec/MAS已隔离为stale projection | 不得带冲突、不可复现RTL或旧projection authority进入PRD |
| `G1_PRD` | Product scope、KPI、non-goals、acceptance 与 claim boundary 冻结 | 不得直接生成 RTL |
| `G2_ARCH` | SYS/ID/REG、topology、interfaces、states、CDC/RDC、DFT、package/PPA contracts 闭合 | 不得以模块列表代替接口合同 |
| `G3_MAS` | machine-readable modules/interfaces/FSM/datapath/requirements/verification seed 一致 | 不得保留 HIGH+ spec-review issue |
| `G4_READY_FOR_RTL` | PRD/arch_spec/MAS schema-valid、互相一致、handoff 可追溯 | 不得用下游实现反向掩盖上游缺口 |

架构阶段 required outputs 包括但不限于：`arch_spec/{SYS,ID,REG}`、top-level interface inventory、dual-fabric and source/ID contract、HIPI transport profile、DRAM geometry/address/timing/RAS model、clock/reset crossing matrix、multiclock MMMC scenarios、JTAG/DFT/stack-test plan、operational scenarios、workload/PPA budget、open-item ledger、requirement traceability 与 claim/evidence matrix。完整清单和每项 gate 位于需求控制子文档。

## 11. 变更控制与最终边界

以下变化一律建立新 architecture/profile revision：compute topology/core parameter、HIPI profile、fabric width/connectivity、ID/ordering、DRAM capacity/geometry/address map、workload/model/quantization、functional frequency、PPA hard envelope、security lifecycle、DFT claim 或 required artifact set。变更必须给出触发证据、影响分析、verification method、rollback/delete condition，并原子更新所有受影响投影。

优化顺序固定为：先收敛 wrapper/adapter contract、CDC/reset、source/ID、buffer ownership、address/CSR generation、DRAM model、DFT access、workload trace 与 hierarchical PPA；只有证据证明 baseline 不能满足 P0/P1 时，才允许新 revision 讨论更高频率、更多 outstanding、prefetch/QoS 或更复杂 runtime。不得以功能堆叠代替证据闭合。

当前状态是 **architecture-entry-reviewed-with-system-evidence-blockers**，不是RTL complete、performance achieved、DFT inserted、security verified、package signed off或silicon ready。现有`PRD.md`、`arch_spec`与MAS均早于本revision，整体标记为stale/non-authoritative，必须从本入口和73-item source set重新生成并逐字段diff。除HIPI正式条款及physical profile blocker外，GPGPU opcode-specific source/A-D truth table、aux-port/completion mailbox、software converter/image/kernel/runtime/reference/performance harness、provision/readback ordering、DRAM return-buffer/ECC/RMW/init/refresh/scrub、memory technology/PHY、reset adapter、DFT sizing、single-supply/thermal containment、package/clock macro和PPA evidence也必须在对应gate关闭；进入新系统RTL前必须通过`G4_READY_FOR_RTL`，并保持current profile v3的2-SM topology、MEM1G_4H、HIPI-only、four-domain 500 MHz与no-tapeout claim boundary不变。
