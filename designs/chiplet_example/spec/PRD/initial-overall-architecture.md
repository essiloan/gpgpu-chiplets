---
confidence: medium
source_links: [../axi_bus_protocol_summary.md, ../HIPI/GBT+46280.1-2025.pdf, ../HIPI/GBT+46280.2-2025.pdf, ../HIPI/GBT+46280.3-2025.pdf, ../HIPI/GBT+46280.4-2025.pdf, ../HIPI/GBT+46280.5-2025.pdf, ../HIPI/HIPI_protocol_summary.md, ../Lecture/notes/from-isa-to-csa-chiplet-system-architecture.md, ./dram-rtl/DRAM_AXI_VIP_config.json, ./dram-rtl/DRAM_AXI_VIP.sv, ./gpgpu-rtl/L2cache/Scheduler.sv, ./gpgpu-rtl/L2cache/SourceA.sv, ./gpgpu-rtl/top/cluster2L2Arbiter.sv, ./gpgpu-rtl/top/GPU.sv, ./gpgpu-rtl/top/l2Distribute.sv, ./gpgpu-rtl/top/SM_wrapper.sv, ./gpgpu-rtl/top/SM2clusterArbiter.sv, ./overview.jpg, "../Ventus GPGPU/ventus_gpgpu_comprehensive_technical_document.md", https://3dfabric.tsmc.com/english/dedicatedFoundry/technology/cowos.htm, https://developer.nvidia.com/blog/nvidia-hopper-architecture-in-depth/, https://github.com/THU-DSP-LAB/ventus-gpgpu, https://opencomputeproject.github.io/ODSA-BoW/bow_specification.html, https://openstd.samr.gov.cn/, https://std.samr.gov.cn/, https://www.amd.com/content/dam/amd/en/documents/instinct-tech-docs/white-papers/amd-cdna-3-white-paper.pdf, https://www.arm.com/architecture/system-architectures/amba/amba-specifications, https://www.businesswire.com/news/home/20250416843598/en/JEDEC-and-Industry-Leaders-Collaborate-to-Release-JESD270-4-HBM4-Standard-Advancing-Bandwidth-Efficiency-and-Capacity-for-AI-and-HPC, https://www.opencompute.org/chiplets/26/bunch-of-wires-bow-phy-specification-20, https://www.opencompute.org/documents/fcsa-1-0-0-pdf, https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric, https://www.uciexpress.org/specifications]
status: draft
supplemental_source_links_2026_07_07: [https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/, https://developer.arm.com/documentation/den0145/eac0/, https://www.cadence.com/en_US/home/tools/silicon-solutions/design-ip/chiplet-and-d2d-connectivity/ucie-phy-and-controller.html, https://www.synopsys.com/designware-ip/interface-ip/ucie.html]
topic_tags: [area/chiplet, area/computer-architecture, area/digital-ic-design, area/rtl, area/verification, concept/die-to-die-interconnect, concept/gpgpu, concept/hbm, concept/hipi]
type: design-note
title: Chiplet AI 推理加速系统初始整体架构规划分析
aliases: [Chiplet AI 推理加速系统初始整体架构规划, Chiplet AI 推理加速系统初始整体架构规划分析, HIPI 约束下的 GPGPU/DRAM Chiplet 架构分析]
tags: []
created: 2026-07-06T00:00:00
updated: 2026-07-07T10:00:32
---

# Chiplet AI 推理加速系统初始整体架构规划分析

## 0. 文档定位

本文是 `Research/Chiplet/arch` 目录下 `overview.jpg`、`gpgpu-rtl`、`dram-rtl` 与 `Research/Chiplet/HIPI` 资料的初始整体架构规划分析。输出目标不是最终规格书，也不是可直接 tapeout 的微架构冻结文档，而是把当前可见证据整理成可继续细化的系统架构框架、接口边界、协议约束、验证重点和未决问题。

证据边界：

- 架构图证据来自 `overview.jpg`。图中表达了上方 `Stacked DRAM`、下方 `AI推理加速芯粒`、`Inner-Die 互联总线`、`Die2Die 互联接口`，以及计算单元在 `开源GPGPU` 与 `自研NPU` 二选一之间取舍。
- RTL 证据来自当前目录的 `gpgpu-rtl` 和 `dram-rtl`。其中 `gpgpu-rtl` 更接近开源 Ventus GPGPU 的生成 RTL 快照，`dram-rtl` 是 AXI DRAM VIP/模型，不是完整 DRAM controller PHY。
- Chiplet 间连线协议强约束来自用户新增要求：**Chiplet 之间的连线架构协议必须采用 HIPI 协议**。本文据此把 `Research/Chiplet/HIPI` 下 `GB/T 46280.1~.5-2025` 和 `HIPI_protocol_summary.md` 作为 D2D 主证据。
- 外部资料仅用于定位行业实践和生态背景。UCIe、BoW、AIB 在本文中不再作为本项目 D2D 协议候选项，只作为分层、DFx、训练、互操作和封装协同的对照来源。

结论先行：

1. 当前最可落地的初始路线是：保留 GPGPU RTL 作为第一版 compute tile，构建 `TileLink-like/GPGPU memory port -> AXI/width adapter -> HIPI Protocol Layer -> HIPI Data Link -> HIPI PHY` 的 D2D 出口，并在远端 memory-side chiplet 或 memory controller proxy 上反向解包到 AXI/HAI/DRAM 控制路径。
2. `Stacked DRAM` 若指 JEDEC HBM 类堆叠存储，不能把 DRAM 裸 die 原生接口直接称为 HIPI。HIPI 应终结在具备 HIPI controller/PHY 的逻辑芯粒、I/O 芯粒或 HBM base/proxy 逻辑侧；再由该逻辑侧连接真实 HBM/DRAM 接口。这一点来自 GB/T 46280 总则中关于逻辑裸芯片与堆叠存储裸芯片接口适用边界的提示，详见 `../HIPI/HIPI_protocol_summary.md` 的场景边界整理。
3. 当前 RTL 的 1024 bit/128 Byte 数据拍宽与 `dram-rtl` VIP 宽度一致，但 HIPI AXI 适配在本地总结中明确以 128 bit AXI 数据粒度进入协议层，支持 256/512/1024 bit 时需要拆分/合并。因此第一版必须规划明确的 width adapter、ID/source 映射、burst 拆分、strobe 保持和端到端 scoreboard。
4. 当前地址宽度不足以支撑 250 GB 级堆叠存储容量：GPGPU 外部口为 32 bit address，DRAM VIP 默认 `MEM_SIZE_B=268435456` 且 `ADDR_WIDTH=28`，配置文件中只保留 `user_specified_gb=250` 的意图字段。系统架构层必须定义 48/64 bit 全局物理地址或通过 IOMMU/窗口映射扩展。

2026-07-07 增量审核结论：

1. 整体架构应从单一 " 数据通路 " 提升为三平面规划：`data plane` 承载 GPGPU/NPU 到 memory proxy 的高带宽访问，`control/management plane` 承载 boot、配置、链路训练、功耗和系统控制，`debug/DFx plane` 承载 JTAG/TAP、loopback、trace、BIST/MBIST、错误注入和 bring-up 观测。OCP FCSA 的公开系统架构资料明确把 chiplet system control、power management、debug access 和可信/安全代理纳入系统设计视角；Arm CSA 公开规格入口也表明 chiplet system architecture 已被作为独立规格主题处理。因此本文不能只规划主数据链路。
2. 第一阶段最关键的 RTL 风险不是 SM 内部计算，而是 `TL-like -> AXI -> HIPI -> memory proxy` 的语义桥接、宽度转换、outstanding 映射和反压闭环。该桥应被视为独立 IP，并拥有自己的接口规格、状态机、CSR、断言、scoreboard 和性能计数器。
3. HIPI link 的 bring-up 不能依赖正常数据面已可用。必须规划独立 sideband/低速配置路径、复位释放顺序、link training、参数一致性检查、失败重训和 debug 捕获点。Cadence/Synopsys/Siemens 等 UCIe IP/VIP 资料虽然不是 HIPI 规范依据，但它们反复强调 link initialization、training、lane repair、sideband、scrambling、power state、CRC/retry 和 protocol-aware debug，说明这些属于 D2D 工程实现的共性风险。
4. 性能目标必须从 " 接上 HBM/Stacked DRAM" 细化为可验算的带宽预算。当前 1024 bit local beat 在 1 GHz 下理论峰值约为 `128 GB/s`。如果目标接近单栈 HBM3E `>1.2 TB/s` 或 HBM4 公开资料中的 `2 TB/s` 级别，必须通过更高频率、多端口、多 HIPI link、多 memory proxy 或多个 HBM stack 聚合实现，不能只靠单条当前 GPGPU 外部口。
5. 当前文档应把 `memory proxy` 明确为必需架构块，而非可选实现细节。它负责把 HIPI transaction 转换为真实 HBM/DRAM controller 事务，并承载 ECC/RAS、refresh/timing/power、thermal throttling、QoS 和性能计数。没有 memory proxy，`Stacked DRAM` 的工程边界无法闭合。

## 1. 总体架构解读

### 1.1 从 `overview.jpg` 抽取的架构意图

`overview.jpg` 表达的是一个计算芯粒与堆叠存储紧耦合的 AI 推理加速系统。图中至少包含四类边界：

| 边界                 | 图中信号                  | 架构含义                                                     | 初始规划                                                           |
| ------------------ | --------------------- | -------------------------------------------------------- | -------------------------------------------------------------- |
| Compute chiplet 内部 | `Inner-Die 互联总线`      | 计算单元、L1/shared memory、L2、DMA/NoC、配置寄存器之间的片内互联            | 初期复用 GPGPU RTL 内部的 SM、arbiter、L2 连接；后续抽象为 compute tile fabric。 |
| Compute chiplet 对外 | `Die2Die 互联接口`        | 跨芯粒数据和控制面接口                                              | 强制采用 HIPI/GB/T 46280 栈，不再在 UCIe/BoW/AIB 间选型。                   |
| 存储芯粒侧              | `Stacked DRAM`        | 高带宽容量存储，可能是 HBM 类 stack 或带逻辑 base/proxy 的 memory chiplet | HIPI 终结在 memory proxy/controller 逻辑侧；DRAM/HBM 原生接口另行定义。        |
| 计算微架构选择            | `开源GPGPU 或自研NPU（二选一）` | 计算芯粒可采用 SIMT/GPGPU，也可采用矩阵/张量 NPU                         | 第一阶段建议以 GPGPU RTL 打通内存和 HIPI 链路，同时保留 NPU 插拔式 tile contract。    |

推荐的初始系统分层：

```text
Host Runtime / Driver
  -> Command Queue / Doorbell / CSR / Interrupt
  -> Workgroup Scheduler or NPU Task Scheduler
  -> Compute Tile(s)
       GPGPU path: CTAinterface -> SM cluster -> ICache/DCache/SharedMemory
       NPU path: DMA/Scratchpad/Matrix Engine, future optional
  -> Inner-Die Fabric
       SM/NPU request arbitration
       L2 slice/cache/coalescer
       address decode and MMIO routing
  -> Memory/D2D Bridge
       GPGPU TileLink-like A/D -> AXI4 transaction model
       width adapter 1024 bit local beat <-> 128 bit HIPI AXI payload granularity
       source/ID/outstanding mapping
  -> HIPI D2D Stack
       Protocol Layer: AXI/HAI/UDI/custom adapter
       PAIF
       Data Link Layer: Packet/Flit, CRC/ECC, ARQ, low power, lane binding
       CPIF
       Logic PHY / Electrical PHY / sideband / training / repair
  -> Memory-Side Chiplet or Controller Proxy
       HIPI RX/TX
       AXI/HAI bridge
       DRAM/HBM controller and memory model
  -> Stacked DRAM / HBM stack
```

### 1.2 HIPI 作为强制 D2D 协议后的边界变化

在未限定 D2D 协议时，架构可把 UCIe、BoW、AIB 或自定义 NoC-over-parallel-link 作为候选。用户已明确要求 Chiplet 之间连线必须采用 HIPI，因此本文做如下边界冻结：

- **D2D 主协议**：HIPI/GB/T 46280，覆盖协议层、数据链路层、物理层、PAIF、CPIF、sideband、训练、低功耗、CRC/ECC/ARQ 和 2D/2.5D PHY profile。
- **片内协议**：仍可保留 GPGPU RTL 现有 TileLink-like A/D 字段，或在 NPU 方案中使用 AXI/NoC/scratchpad 协议。片内协议不是跨芯粒协议。
- **存储原生协议**：HBM/DRAM 侧仍由 JEDEC HBM 或具体 DRAM controller 决定。HIPI 不应被误写为 HBM 原生接口。
- **外部生态对照**：UCIe/BoW/AIB 只用于对照分层和工程关注点，不能被用于推断 HIPI 未定义字段，也不能作为本项目 D2D 备选协议。

## 2. 本地 RTL 事实抽取

### 2.1 GPGPU 顶层接口和实例组织

`gpgpu-rtl/top/GPU.sv` 是当前 GPGPU 顶层。关键事实如下：

- Host request 接口包含 workgroup/wavefront、start PC、kernel ASID、3D kernel size、VGPR/SGPR/LDS/PDS/GDS 资源和 base address 等字段，见 `GPU.sv:85-105`。这说明顶层已经具备 kernel/workgroup 启动语义，不是单纯裸计算阵列。
- 对外 memory-like 接口使用 `io_out_a_0_*` 和 `io_out_d_0_*` 两组 ready/valid channel，字段包括 opcode、size、source、address、mask、data、param，其中 address 为 32 bit，data 为 1024 bit，mask 为 128 bit，source 为 16 bit，见 `GPU.sv:109-126`。字段命名和 A/D 通道形态接近 TileLink，但当前证据只支持称为 **TileLink-like**，不能宣称完整 TileLink 合规。
- 顶层实例包含 `CTAinterface`、两个 `SM_wrapper`、`Scheduler`、`SM2clusterArbiter`、`l2Distribute`、`cluster2L2Arbiter`，见 `GPU.sv` 中 `CTAinterface`、`SM_wrapper`、`Scheduler` 及 arbiter/distribute 实例连接。
- 当前结构是 `2 x SM -> SM2clusterArbiter -> l2Distribute -> cluster2L2Arbiter -> L2 Scheduler -> external memory`。`l2Distribute` 和 `cluster2L2Arbiter` 当前可见为单目标/单 cluster 展开点，不应误判为已经完成多 cluster、多 L2 slice 的 NoC。

对架构规划的含义：

- 第一版 compute chiplet 可以按 `2 SM + 1 L2 scheduler + 1 external memory port` 建模，作为功能打通版本。
- 后续扩展到多 SM cluster、多 L2 slice 或多 compute chiplet 时，应把 `SM2clusterArbiter`、`l2Distribute`、`cluster2L2Arbiter` 替换或参数化为可扩展 fabric，而不是继续串接单点 arbiter。
- `source` 字段是所有 outstanding request/response 路由的核心，后续跨 HIPI/AXI 时必须保序或建立 source-ID remap 表。

### 2.2 SM wrapper 与 L1/shared memory

`gpgpu-rtl/top/SM_wrapper.sv` 显示单个 SM 对外有 CTA request/response 与 memory request/response 两类接口。关键事实：

- SM memory request 以 32 个 32-bit data lane 和 32 个 4-bit mask lane 展开，总数据宽度为 1024 bit，总 byte mask 为 128 bit，见 `SM_wrapper.sv:140-210`。
- SM 内部实例包括 `L1Cache2L2Arbiter`、`InstructionCache`、`DataCache`、`SharedMemory`，分别见 `SM_wrapper.sv:1744`、`2074`、`2134`、`2584`。
- `L1Cache2L2Arbiter` 把 ICache 与 DCache memory request 汇聚到 SM 外部 memory request，见 `SM_wrapper.sv:1744-1827`；DCache 数据路径保持 32 x 32 bit 的宽数据 beat。

对架构规划的含义：

- 当前 GPGPU 已有明确的 per-SM instruction/data/shared memory 层次。HIPI 不应直接接入每个 SM，而应接在 L2/memory bridge 之后。
- 若未来替换为 NPU，建议保留同等层次：tile-local scratchpad/L1、tile memory request、cluster fabric、shared L2/memory bridge，而不是让每个 MAC array 直接访问 D2D。

### 2.3 L2 scheduler、cache line 和 MSHR 线索

`gpgpu-rtl/L2cache/Scheduler.sv` 与 `SourceA.sv` 提供 L2 级关键信息：

- L2 scheduler 输入/输出均为 A/D channel 风格，输入 request address 32 bit、mask 128 bit、data 1024 bit，输出 request 同样包含 1024 bit data 和 128 bit mask，见 `Scheduler.sv:85-110`。
- RTL 中存在 `mshrs_0` 至 `mshrs_31` 展开信号和实例，说明当前生成配置包含 32 个 MSHR，见 `Scheduler.sv` 中 `_mshrs_31_*` 以及 `MSHR_4 mshrs_31` 实例。
- 目录/请求字段中可见 19 bit tag、6 bit set、7 bit offset、4 bit way。`SourceA.sv:88-94` 输入 tag/offset/set，`SourceA.sv:112` 用 `{tag,set,offset}` 组成 32 bit address。
- 7 bit offset 对应 128 Byte cache line；1024 bit data beat 也正好是 128 Byte。

对架构规划的含义：

- GPGPU L2 到外部内存天然以 128 Byte line/beat 为核心粒度。这有利于高带宽 DRAM/HBM 访问，但与 HIPI AXI 适配的 128 bit 数据粒度存在显式拆分需求。
- HIPI bridge 需要能把一个 128 Byte L2 line request 映射为 8 个 128 bit AXI data beat，或在 AXI bridge 内部保留 1024 bit local beat 再进入 HIPI protocol layer 前拆分。
- MSHR 数量、source ID 宽度和 AXI/HIPI outstanding 深度必须统一预算，否则会出现 GPGPU 侧可发但 HIPI/memory-side 无法承载的反压链路。

### 2.4 DRAM AXI VIP 的能力与限制

`dram-rtl/DRAM_AXI_VIP.sv` 是当前 memory-side 验证模型。关键事实：

- 默认参数为 `DATA_WIDTH=1024`、`STRB_WIDTH=128`、`ID_WIDTH=8`、`MEM_SIZE_B=268435456`、`READ_LATENCY=50`、`WRITE_LATENCY=20`、`BURST_MAX=256`，见 `DRAM_AXI_VIP.sv:12-29` 和 `DRAM_AXI_VIP_config.json:8-15`。
- 模型实现 AXI 写地址、写数据、写响应、读地址、读数据通道，端口见 `DRAM_AXI_VIP.sv:40-76`。
- 内部 memory storage 以 `DATA_WIDTH/8` 即 128 Byte 为索引块，见 `DRAM_AXI_VIP.sv:88-89`、写路径 `DRAM_AXI_VIP.sv:181-206`、读路径 `DRAM_AXI_VIP.sv:314-321`。
- 配置文件中记录了 `user_specified_gb=250`，但实际 `MEM_SIZE_B=268435456`，即 256 MB，见 `DRAM_AXI_VIP_config.json:11`、`:23`。
- testbench 中 `aw_size=5` 和 `ar_size=5` 的注释写作 `1024 bits = 128 bytes`，见 `tb_DRAM_AXI_VIP.sv:146`、`:195`。按照 AXI AxSIZE 常规编码，size 表示每 beat 字节数的 `log2(bytes)`，128 Byte 应为 7，不是 5。此处需要作为 VIP/测试问题复核。

对架构规划的含义：

- 这个 VIP 适合第一阶段功能级内存响应和 backpressure 验证，但不能代表真实 HBM/DRAM controller、PHY、refresh、bank/channel timing、ECC/RAS 或功耗状态。
- 当前 GPGPU 外部口与 DRAM VIP 在 1024 bit beat 上对齐，适合先打通 `GPGPU -> bridge -> DRAM VIP` 的端到端功能。
- 引入 HIPI 后，不能把 1024 bit AXI VIP 直接视为 HIPI protocol layer 的标准输入。需要在 HIPI AXI adapter 前后定义 1024/128 bit width conversion。

## 3. HIPI/GB/T 46280 约束抽取

### 3.1 标准族和证据等级

`Research/Chiplet/HIPI` 中包含 `GB/T 46280.1-2025` 至 `GB/T 46280.5-2025` 五份 PDF，以及 `HIPI_protocol_summary.md`。本地总结记录这些标准均为 `2025-08-19 发布，2026-03-01 实施`，提出单位为工业和信息化部，归口单位为全国集成电路标准化技术委员会 `SAC/TC599`。截至本文创建日 `2026-07-06`，这些标准已经处于实施日期之后。

标准族结构：

| 部分 | 标题 | 对本架构的作用 |
|---|---|---|
| GB/T 46280.1-2025 | 芯粒互联接口规范 第 1 部分：总则 | 定义术语、分层架构、互联场景、封装类型和适用边界。 |
| GB/T 46280.2-2025 | 第 2 部分：协议层技术要求 | 定义 AXI/HAI/自定义协议适配、Packet、CN/VC 和配置一致性。 |
| GB/T 46280.3-2025 | 第 3 部分：数据链路层技术要求 | 定义 Flit、CRC/ECC、ARQ、链路状态、低功耗、PAIF 和配置。 |
| GB/T 46280.4-2025 | 第 4 部分：基于 2D 封装的物理层技术要求 | 定义 2D PHY 逻辑/电气子层、sideband、CPIF、训练和 bumpmap。 |
| GB/T 46280.5-2025 | 第 5 部分：基于 2.5D 封装的物理层技术要求 | 定义 2.5D PHY、Lane/macro、sideband、CPIF、电气和封装约束。 |

证据使用规则：

- 本项目 D2D 字段、状态机、报文格式、CRC/ECC/ARQ、PAIF/CPIF、sideband、PHY 训练、bumpmap 和封装 profile，应以 GB/T 46280 PDF 正文为主证据。
- `HIPI_protocol_summary.md` 是本仓库已经整理过的综合笔记，可作为工程实现索引，但正式规格实现仍需回查 PDF 原文。
- 讲义中关于双层 Credit、UDI、Loopback、Logic PHY 子模块、Auto/Manual/Lite training、Debug/DFT 等内容，按本地总结标注为实现建议或工程扩展，不直接等同于标准强制条款。

### 3.2 HIPI 分层栈

根据 `HIPI_protocol_summary.md`：

- HIPI/GB/T 46280 采用协议层、数据链路层、物理层三层主栈。
- 发送方向为：应用数据进入协议层，协议层通过 `PAIF` 交给数据链路层，数据链路层转换为 Flit，经 `CPIF` 分发到物理层，最终通过封装连线传输到对端芯粒。
- 接收方向反向执行：物理层接收，经过 `CPIF` 到数据链路层，再经 `PAIF` 返回协议层和上层应用。
- 数据链路层负责可靠传输，包括 CRC/ECC、重传、链路状态、低功耗和多 Lane 绑定。
- 物理层分逻辑子层与电气子层，涉及 Lane 数据分发、冗余修复、加解扰、初始化训练、随路时钟 NRZ 传输、电气约束、sideband 和 bumpmap。

对本项目的 D2D IP 分解：

```text
hipi_controller
  hipi_protocol_layer
    axi_adapter
    hai_adapter (optional)
    udi/custom_adapter (optional)
    packetizer / depacketizer
    packet_buffer / arbitration / optional packet credit
  paif
  hipi_link_layer
    flit_formatter / flit_parser
    crc9_or_ecc10
    arq_replay_buffer
    link_state / low_power_state
    lane_binding / optional flit credit
  cpif
  hipi_logic_phy
    tx_dispatch / scramble / repair / reversal
    rx_deskew / descramble / reorder / check
    sideband_controller
    training_fsm
  hipi_electrical_phy_or_model
  csr_debug_dft
```

### 3.3 HIPI 协议层与当前 RTL 的匹配问题

本地 HIPI 总结显示，P2 的 AXI 适配有几个直接影响当前 RTL 的约束：

- AXI 适配覆盖 AW、AR、WDATA、RDATA、WRSP 五个业务通道。
- AXI Packet 长度为 32 Byte，即 256 bit，CN 为 5 bit。
- AXI 写/读数据统一按 128 bit 数据粒度定义。支持 256/512/1024 bit AXI 数据总线时，需要在协议适配前后做 beat 拆分/合并、`WSTRB`/`WLAST`/`RLAST` 保持，以及 ID/response 顺序一致性检查。
- 协议层到数据链路层的 `TXdata` 宽度为 `N x P_Len`，其中 `P_Len=256 bit`，`N` 最小为 3。讲义中的一个高并行 profile 是 `PAIF=768 bit = 3 x 256 bit Packet = 6 x 128 bit 16B Flit`，但这是实现 profile，不是唯一标准位宽。

当前 RTL 匹配结论：

| 当前接口 | 当前属性 | HIPI 约束 | 必要桥接 |
|---|---|---|---|
| GPGPU L2 external port | 32 bit address，16 bit source，1024 bit data，128 bit mask | HIPI AXI adapter 按 AXI 五通道和 128 bit 数据粒度打包 | 需要 TileLink-like A/D 到 AXI 五通道语义桥、source->ID 映射、1024->128 bit 数据拆分。 |
| DRAM AXI VIP | 1024 bit AXI-like data，128 bit strobe，8 bit ID | 可作为 memory-side AXI 模型，但不等价于 HIPI protocol layer | HIPI RX 后再转回本地 1024 bit AXI VIP，或把 VIP 改成 128 bit 粒度模型。 |
| Stacked DRAM | 架构图概念，RTL 只有 VIP | HIPI 不替代 JEDEC HBM/DRAM 原生接口 | 需要 memory controller/proxy chiplet 边界定义。 |

### 3.4 HAI 与 Stacked DRAM 的边界

HIPI P2 包含 `HAI` 路径，面向高带宽存储访问。本地总结显示 HAI 使用 70 bit 数据包、180 bit Payload、10 bit Tail/FEC 等机制。但同一份总结也明确记录：P1 对适用边界有说明，逻辑裸芯片与堆叠存储裸芯片之间的接口互联不适用本规范。

因此本项目对 `Stacked DRAM` 的两种可解释路径如下：

| 解释 | HIPI 使用方式 | 风险 |
|---|---|---|
| `Stacked DRAM` 是 HBM 类 DRAM stack，compute chiplet 直接面对 HBM base/interface | HIPI 不应直接替代 HBM 原生接口。应在 compute chiplet 内或旁边放置 memory controller/HBM PHY，再连接 HBM。 | 与用户 "chiplet 间必须 HIPI" 可能表述冲突，需要确认这里的 "chiplet 间 " 是否包括 DRAM stack 原生接口。 |
| `Stacked DRAM` 包含 memory controller/base logic/proxy chiplet，compute chiplet 与该 proxy chiplet 互联 | Compute chiplet 到 memory proxy 使用 HIPI；proxy 到 DRAM core 使用 HBM/DRAM 内部接口。 | 需要定义 memory proxy 的地址映射、队列、ECC、refresh/timing 和 HAI/AXI 适配。 |

初始建议：采用第二种解释作为系统架构基线。也就是说，架构图中的 `Stacked DRAM` 在系统模型中拆成：

```text
Compute Chiplet
  -> HIPI D2D Link
  -> Memory Controller / HBM Proxy Logic
  -> JEDEC HBM-like Stacked DRAM Interface
  -> DRAM Stack
```

这样既满足用户要求的 Chiplet 间连线采用 HIPI，又不把 HIPI 错当成 DRAM 裸接口。

## 4. 行业资料对本架构的支撑与限制

### 4.1 高质量来源分类

| 来源 | 类型 | 使用方式 | 证据限制 |
|---|---|---|---|
| GB/T 46280.1~.5-2025 本地 PDF | 国家标准文本 | D2D/HIPI 主证据 | PDF 字段实现需逐条回查，本文只做初始抽取。 |
| 全国标准信息公共服务平台、国家标准全文公开系统 | 官方标准状态 | 核对标准号、发布日期、实施日期、归口信息 | 网页状态可能更新，版本敏感内容需复核。 |
| Ventus GPGPU GitHub 与本地 Ventus 技术笔记 | 官方/社区开源项目和本地总结 | 解释 GPGPU RTL 来源和编程模型 | 当前 `gpgpu-rtl` 没有附带源 Chisel commit hash。 |
| Arm AMBA AXI specifications 页面与本地 AXI 总结 | 官方协议生态 | 支撑 AXI 字段、burst、AxSIZE、通道语义 | 完整合规需查 ARM IHI 0022 具体版本。 |
| JEDEC HBM/HBM4 发布资料 | 标准组织/新闻稿 | 支撑堆叠高带宽存储独立标准生态 | 不替代 HBM 正式标准文本。 |
| TSMC 3DFabric/CoWoS 官方资料 | 公司官方封装资料 | 支撑 2.5D interposer/HBM/chiplet 封装方向 | 公司资料偏产品平台介绍，不是本项目工艺承诺。 |
| AMD CDNA 3 white paper、NVIDIA Hopper 官方架构博客 | 公司官方架构资料 | 作为 " 高性能计算芯粒/加速器 + HBM + 多级缓存/片上互联 " 的行业参照 | 厂商实现不可直接移植，性能和结构数值不作为本项目目标。 |
| UCIe、OCP BoW、AIB | 标准组织/社区 | 仅作分层和工程关注点对照 | 已被用户要求排除为本项目 D2D 协议选项。 |

### 4.2 行业资料对初始规划的启发

行业高性能 AI/HPC 加速器常见组合是：计算阵列/SM/矩阵引擎、较大 L2/cache/scratchpad、多 HBM stack、先进封装和 chiplet/interposer 互联。AMD CDNA 3、NVIDIA Hopper、TSMC CoWoS 和 JEDEC HBM 资料可支撑这个大方向：高带宽存储不是附属外设，而是计算芯粒性能上限的一部分。

但这些资料不能替代本项目的 HIPI 决策：

- AMD/NVIDIA 资料只能说明成熟加速器需要 HBM、L2、多级互联和封装协同，不能推出本项目应采用其私有互联。
- TSMC CoWoS 资料说明 2.5D interposer/HBM/chiplet 集成是可用产业路线，不能决定本项目 HIPI PHY 的 lane profile、bumpmap 和 SI/PI 预算。
- JEDEC HBM 资料说明 HBM 是独立内存接口标准，不能被 HIPI 包含或替换。
- UCIe/BoW/AIB 资料可以提供 debug、link training、lane repair、sideband、CRC/retry、KGD 和 interoperability 的工程对照，但本项目 D2D 字段必须以 GB/T 46280 为准。

### 4.3 2026-07-07 补充检索来源评估

本次补充检索把资料分成 " 规范约束、系统架构方法、工程实现参考、行业产品参照、社区 RTL/文档 " 五类。使用原则是：规范约束可转化为本项目要求；系统架构方法可转化为规划维度；公司资料只用于观察成熟产品和 IP 实现关注点；社区资料用于理解可复用 RTL 和开源工具链边界。

| 来源 | 类型 | 关键内容 | 对本文档的新增影响 | 证据强度 |
|---|---|---|---|---|
| GB/T 46280.1~.5-2025，本地 PDF 与 `HIPI_protocol_summary.md` | 国家标准/本地标准整理 | HIPI 三层栈、AXI/HAI/自定义协议、Packet/Flit、CRC/ECC/ARQ、PAIF/CPIF、2D/2.5D PHY、sideband、训练和封装约束 | 冻结 D2D 协议为 HIPI；要求新增 HIPI profile、boot/training、链路错误恢复和验证矩阵 | 高 |
| 全国标准信息公共服务平台、国家标准全文公开系统 | 官方标准状态 | 标准号、发布日期、实施日期、主管/归口信息 | 支撑 HIPI 标准状态和版本敏感性说明 | 高 |
| OCP FCSA 1.0、Arm CSA 公开规格入口 | 机构/生态架构方法 | chiplet system architecture、system control、management、安全/可信代理、debug、功耗和活动状态规划 | 促使本文增加三平面架构、boot/config/control plane、安全/DFx 管理要求；具体条目主要依据 OCP FCSA | 中高 |
| UCIe Consortium specifications | 标准组织 | die-to-die adapter、protocol adapter、管理、测试、3D/advanced package 演进 | 仅作 D2D 分层和可测性对照，不能替代 HIPI | 中 |
| OCP ODSA BoW、CHIPS Alliance AIB | 社区/开放规范 | 并行 D2D PHY、source synchronous 思路、开放协作生态 | 只用于 PHY/社区生态对照；不作为本项目协议候选 | 中 |
| Cadence/Synopsys/Siemens UCIe IP/VIP 资料 | 公司资料 | link initialization/training、sideband、power states、lane repair/reversal、scrambling、CRC/retry、VIP 错误注入和 debug | 转化为 HIPI 工程风险清单：训练、repair、sideband、错误注入、可观测性必须早规划 | 中 |
| Arm AMBA AXI/ACE specifications 页面与本地 AXI 总结 | 官方协议生态 | AXI/ACE 作为独立主协议，通道、burst、ID、AxSIZE、ordering 语义需要准确实现 | 强化 `TL-like -> AXI -> HIPI` bridge 不能字段硬连，必须有协议转换与 checker | 高 |
| Berkeley/Chipyard TileLink 文档、Ventus GPGPU 仓库与本地 Ventus 笔记 | 社区/开源项目 | GPGPU RTL 可能来源、RISC-V/OpenCL/SM/warp/workgroup 模型、TileLink-like A/D 线索 | 要求追溯 Ventus 源 commit 和生成参数；当前只能称 TileLink-like | 中 |
| JEDEC HBM4 发布资料、Micron/SK hynix 等 HBM 产品资料 | 标准组织/公司资料 | HBM 是独立高带宽堆叠内存标准生态，HBM3E/HBM4 面向 TB/s 级带宽 | 明确 HIPI 不能替代 HBM 原生接口；memory proxy 必须存在 | 中高 |
| TSMC 3DFabric/CoWoS | 公司官方封装资料 | 2.5D/CoWoS、interposer、HBM 与 chiplet 集成 | 支撑 HIPI 2.5D profile 优先，但具体 bump/lane/SI/PI 仍需封装团队冻结 | 中 |
| AMD CDNA 3 white paper、NVIDIA Hopper 官方架构资料 | 公司官方架构资料 | 成熟 AI/HPC GPU 使用多级缓存、HBM、chiplet/advanced packaging 和复杂 memory hierarchy | 用作高层架构参照，不能作为本项目性能或实现目标 | 中 |

资料审核后的取舍：

- 本项目 " 应当如何连接 Chiplet" 只由 HIPI/GB/T 46280 和用户约束决定。
- 本项目 " 应当如何组织系统级规划 " 可借鉴 OCP FCSA 的 control、management、security、DFx 和 power 维度，并把 Arm CSA 作为公开规格生态背景。
- 本项目 " 应当如何做 D2D IP 工程实现 " 可借鉴 UCIe IP/VIP 厂商资料中的共性关注点，但字段、状态机、编码和寄存器以 HIPI 为准。
- 本项目 " 应当如何理解堆叠内存 " 应以 JEDEC HBM/DRAM 生态为边界，不把 HBM 原生接口合并进 HIPI。

## 5. 初始整体架构规划

### 5.1 基线架构

建议第一版基线如下：

```text
host_side
  driver/runtime
  command_queue + doorbell + CSR
  interrupt/error/status

compute_chiplet
  host_frontend
  CTAinterface / kernel scheduler
  SM0 + SM1
    ICache
    DataCache
    SharedMemory
  SM2clusterArbiter
  L2 scheduler/cache
  memory_d2d_bridge
    tl_like_a_d_slave
    request coalescer / source tracker
    axi_master_model
    width_adapter_1024_to_128
    outstanding_id_remap
  hipi_endpoint_0
    HIPI PL/DL/PHY/sideband/debug

package_d2d
  HIPI 2.5D link profile
  sideband
  lane repair/training

memory_chiplet_or_proxy
  hipi_endpoint_1
  axi_or_hai_target_adapter
  dram_controller_or_dram_vip
  hbm_or_stacked_dram_interface
```

第一版不建议同时实现 GPGPU 与 NPU 两套完整计算路径。建议先用 GPGPU 打通数据面和 HIPI 链路，再把 NPU 约束抽象成同一组 compute tile contract：

```text
compute_tile_contract
  command: task/kernal descriptor, base address, size, resource config
  memory_req: read/write/atomic optional, address, data, mask, source/tag, ordering class
  memory_rsp: data, response, source/tag, error
  csr: status, performance counter, interrupt, debug
  local_mem: scratchpad/shared memory management
```

这样后续从 GPGPU 切到 NPU 时，不需要重写 HIPI/D2D 和 memory-side 逻辑。

### 5.2 片内互联

当前 `Inner-Die 互联总线` 在 RTL 中更像多级 arbiter/distributor，而不是成熟 NoC。初始策略：

- 保留 `SM2clusterArbiter`、`l2Distribute`、`cluster2L2Arbiter` 作为功能路径。
- 把它们在架构文档中抽象成 `compute_inner_fabric`，明确这是后续可替换模块。
- 对多 SM、多 cluster、多 L2 slice 扩展，不建议继续线性堆叠单点仲裁器；应规划 crossbar、mesh NoC 或 banked L2 interconnect。
- 第一阶段所有跨芯粒请求必须通过 L2/memory bridge，不允许 SM 旁路直接接 HIPI。

### 5.3 Memory/D2D bridge

当前最关键的新模块是 `memory_d2d_bridge`。职责：

| 子模块 | 职责 | 关键风险 |
|---|---|---|
| TL-like A/D front-end | 接收 GPGPU L2 外部 A channel request，返回 D channel response | 当前接口类似 TileLink，但没有完整协议说明，需要本地化定义。 |
| Operation decoder | 根据 opcode/param/size/address/mask/data 区分 read/write/atomic/flush 等 | opcode 语义必须从 Ventus/TileLink 源头确认，不能凭字段名猜测。 |
| AXI transaction mapper | 把 read/write request 映射为 AXI AW/W/B/AR/R | source->ID、ordering、burst、response 合并。 |
| Width adapter | 1024 bit/128B local beat 与 128 bit HIPI AXI payload 粒度转换 | WSTRB、WLAST、RLAST、partial write、unaligned address。 |
| Outstanding tracker | 管理 source、AXI ID、burst beat、HIPI Packet/Flit 之间的关联 | 16 bit source 到 8 bit VIP ID 会压缩，需要 remap 表。 |
| Backpressure controller | 把 HIPI PAIF/DL/PHY 反压传回 GPGPU ready | 防止 MSHR、bridge FIFO、HIPI replay buffer 死锁。 |
| Error mapper | 把 AXI/HIPI CRC/ECC/ARQ failure、timeout、decode error 映射到 GPGPU response/interrupt | 当前 GPGPU D channel error 字段不明显，需定义 sideband CSR/interrupt。 |

推荐的初始数据路径：

```text
GPGPU L2 request
  1024 bit line / 128 bit mask / 32 bit addr / 16 bit source
  -> bridge request table alloc
  -> AXI AW/AR + WDATA/RDATA beats
  -> 8 x 128 bit data sub-beats for HIPI AXI adapter
  -> HIPI Packet CN mapping
  -> HIPI Flit stream
  -> remote HIPI RX
  -> AXI/HBM proxy request
  -> DRAM response
  -> reverse mapping to GPGPU D response
```

### 5.4 HIPI D2D link profile 初始选择

`overview.jpg` 表达了堆叠 DRAM 和 compute chiplet 的紧耦合，工程上更接近 2.5D interposer、silicon bridge、fanout bridge 或带中介层的先进封装。因此 HIPI PHY 建议以 GB/T 46280.5 的 2.5D 物理层为主 profile，2D profile 仅作为低成本封装备选。

初始建议：

- `hipi_profile = 2.5D`，除非封装团队明确选择 2D substrate 互联。
- 数据链路层必须实现 Flit Header/Tail、Payload 长度配置、CRC/ECC 选择、ARQ replay、U0/U1/U2 和 lane binding。
- Logic PHY 必须实现 sideband、CPIF event、训练 FSM、Lane repair、scrambling/descrambling、deskew/reorder、PRBS/BIST 和 loopback。
- Credit 机制作为工程增强项：协议层 Packet credit 与链路层 Flit credit 可配置开启，但不能把它写作 GB/T 46280 必选条款。
- Debug/DFT 必须从第一版进入寄存器和信号规划，至少覆盖 training state、lane_status、CRC/ECC error、ARQ counter、BER/error_count、sideband opcode、PAIF/CPIF ready/valid、bridge FIFO level。

### 5.5 Memory subsystem

当前 `dram-rtl` 只能作为 memory model。真实系统需要拆分：

```text
memory_subsystem
  memory_side_hipi_endpoint
  memory_request_scheduler
  hbm_or_dram_controller
  hbm_phy_or_stack_interface
  ecc_ras
  refresh/timing/power management
  performance counters
```

对于推理加速，内存子系统应支持：

- 大连续读带宽，服务 weights/activation streaming。
- 小粒度写回，服务 intermediate activation、KV cache 或 partial sum。
- 多 outstanding read，覆盖 HBM latency。
- QoS/priority，区分 instruction fetch、data load/store、DMA、prefetch 和 host control。
- ECC/RAS 与错误上报，不能只依赖 HIPI link-level CRC/ECC。

### 5.6 Address map 初始规划

当前 RTL 的 32 bit 地址空间与 250 GB 需求冲突。建议系统级地址至少采用 48 bit，内部模块可按窗口映射裁剪。

初始地址空间建议：

| 区间 | 用途 | 属性 |
|---|---|---|
| `0x0000_0000_0000` 起 | Global DRAM/HBM | cacheable or streaming，支持大页/连续 DMA。 |
| high window 0 | Compute chiplet CSR | non-cacheable，doorbell、status、interrupt、perf counter。 |
| high window 1 | HIPI endpoint CSR | non-cacheable，training、link state、error counter、loopback。 |
| high window 2 | Memory proxy CSR | non-cacheable，DRAM timing、ECC、thermal、refresh、RAS。 |
| local window | Shared memory/scratchpad | tile-local，可由 runtime 分配。 |
| debug window | trace/capture buffer | non-cacheable，可由 host dump。 |

必要决策：

- GPGPU 当前 `io_out_a_0_bits_address[31:0]` 是虚拟/物理/窗口地址，需要确认。
- 若保持 GPGPU 内部 32 bit，则 bridge 必须提供 base window remap，把 32 bit local address 扩展为 48/64 bit global physical address。
- ASID/IOMMU 语义需从 host request 的 `kernel_asid` 与 `asid` 字段继续追踪。

### 5.7 三平面系统架构

补充检索后，建议把整体系统从 " 计算 + 内存 + D2D" 扩展为三平面结构。这种拆分来自 chiplet system architecture 资料中的系统控制、功耗、debug、安全和可管理性思路，也符合 HIPI 链路训练和 sideband 在主数据路径可用前必须先工作的工程现实。

```text
data_plane
  GPGPU/NPU memory request
  L1/shared/scratchpad
  L2/cache/coalescer
  TL-like/AXI bridge
  HIPI protocol/data-link payload
  memory proxy and DRAM/HBM controller

control_management_plane
  host command queue / doorbell
  compute CSR and memory proxy CSR
  HIPI endpoint configuration
  sideband link bring-up
  power/reset/clock sequencing
  interrupt and error reporting
  firmware-visible status registers

debug_dfx_plane
  JTAG/TAP or equivalent debug access
  protocol loopback / remote loopback
  scan/MBIST/LBIST/BIST
  trace/capture buffer
  error injection
  performance counters
  silicon bring-up hooks
```

三平面之间的关键边界：

| 边界 | 规则 |
|---|---|
| control -> data | 数据面使能必须等 HIPI 训练、协议配置一致性、memory proxy 初始化和地址窗口配置完成后才开放。 |
| debug -> data | Debug trace 可以观测数据面，但默认不应改变数据面行为；错误注入和 loopback 必须由受控 CSR 显式使能。 |
| debug -> control | Debug 可以读取 link state、training state、error counter；量产安全模式下应支持锁定或降权。 |
| control -> debug | Firmware/driver 需要能配置 capture trigger、清除错误计数、触发 retrain 或 loopback self-test。 |

### 5.8 端到端 Transaction Class 规划

当前文档只描述了宽数据读写路径，但真实推理系统至少需要区分以下 transaction class。每一类的 ordering、QoS、错误处理和是否允许缓存都不同。

| Class | 来源 | 目标 | HIPI 映射建议 | Ordering / QoS | 验证关注 |
|---|---|---|---|---|---|
| Instruction fetch | GPGPU ICache | Global memory / code segment | AXI read，经 HIPI AXI adapter | 高优先级，小 burst，不能长期被 data stream 饿死 | ICache miss under data pressure |
| Global load | DCache / load-store | DRAM/HBM | AXI read，支持多 outstanding | 高吞吐，允许跨 source 并发；同 source 顺序需定义 | read reorder、source/ID remap |
| Global store | DCache / store | DRAM/HBM | AXI write | 写响应必须返回；partial mask 正确 | WSTRB、WLAST、write response |
| Atomic / synchronization | GPGPU runtime 或未来 NPU runtime | Memory proxy or atomic unit | 第一阶段建议禁止或在 bridge 中 trap；后续定义 AXI atomic/lock 或 remote atomic | 强 ordering | deadlock、retry、idempotency |
| DMA / prefetch | runtime/NPU DMA | DRAM/HBM | AXI read/write 或 HAI，取决于 profile | 低 CPU/GPGPU 干预，高 burst | descriptor、completion、abort |
| CSR/MMIO | host/control | compute/HIPI/memory proxy CSR | AXI-lite-like 或独立 CSR plane，不建议混入高带宽路径 | strongly ordered, non-cacheable | side effect、timeout、decode error |
| Interrupt / message | HIPI/memory proxy/compute | host_frontend | sideband/message CSR 或 interrupt line | 低带宽，高可靠 | error escalation、clear-on-read |
| Debug trace dump | trace/capture buffer | host memory | AXI DMA 或 debug master | 低优先级，可限速 | debug 不破坏主数据 QoS |

初始建议：

- Phase 1 只实现 Instruction fetch、Global load/store、CSR/MMIO 和 error interrupt。
- Atomic、DMA/prefetch、HAI、高级 QoS 和 trace DMA 进入 Phase 2/3。
- 每个 transaction class 必须在 bridge 中有明确 `ordering_class`、`qos_class`、`error_policy` 和 `timeout_policy`。

### 5.9 性能预算与带宽模型

当前 RTL 和 VIP 的天然粒度是 `1024 bit = 128 Byte`。若按 1 GHz 估算，单端口理论数据宽度峰值为：

```text
peak_local_bw = data_width_bytes * frequency
              = 128 Byte/cycle * 1 GHz
              = 128 GB/s
```

该数值只表示本地接口理论峰值，不包含 L2 miss rate、bridge 转换、HIPI Packet/Flit overhead、ARQ replay、PHY idle、memory timing、DRAM bank conflict 和软件访问模式。对于 HBM3E/HBM4 公开资料中 TB/s 级别的单栈或多栈带宽，本项目必须通过下列手段之一或组合才能接近：

- 提高本地接口频率。
- 多个 1024 bit memory port 并行。
- 多个 L2 slice / memory bridge 并行。
- 多条 HIPI link 或多个 macro/lane bundle 聚合。
- 多个 memory proxy / HBM stack 并行。
- NPU/GPGPU 侧提高 data reuse，减少外部流量。

建议从以下公式开始建模：

```text
effective_bw = min(
  compute_tile_request_bw,
  l2_miss_or_dma_bw,
  bridge_issue_bw,
  hipi_payload_bw * hipi_efficiency,
  memory_proxy_sched_bw,
  dram_or_hbm_sustained_bw
)

hipi_efficiency =
  useful_payload_bytes /
  (useful_payload_bytes + packet_padding + flit_header_tail + arq_replay + idle_training_lp_overhead)

required_external_bw =
  workload_ops_per_second / operational_intensity_ops_per_byte
```

必须记录的性能参数：

| 参数 | 第一阶段默认 | 说明 |
|---|---:|---|
| `local_data_width` | 1024 bit | 来自 GPGPU 外部口和 DRAM VIP。 |
| `local_line_size` | 128 Byte | 7 bit offset 与 1024 bit data 对齐。 |
| `hipi_axi_data_granule` | 128 bit | 来自本地 HIPI P2 总结。 |
| `beats_per_line` | 8 | 1024 bit line 拆成 8 个 128 bit data beat。 |
| `gpgpu_addr_width` | 32 bit | 当前 RTL。 |
| `system_addr_width` | >= 48 bit | 架构建议，用于大容量 DRAM/HBM。 |
| `source_width` | 16 bit | GPGPU 外部口。 |
| `vip_axi_id_width` | 8 bit | 当前 DRAM VIP。 |
| `l2_mshr_count` | 32 | 从 `Scheduler.sv` 展开信号推断。 |

早期性能验收不应使用最终 TOPS 或 TB/s 指标，而应使用可仿真的微指标：

- bridge 连续读吞吐是否达到本地接口的指定百分比。
- 128B aligned read/write 与 partial write 的转换开销。
- HIPI Packet/Flit padding 造成的有效载荷损失。
- 在 read latency 50 cycles、write latency 20 cycles 的 VIP 下，32 MSHR 是否能覆盖延迟。
- source/ID table 满时 backpressure 是否稳定且无死锁。

### 5.10 Memory hierarchy 与一致性策略

当前 GPGPU RTL 已有 ICache、DCache、SharedMemory、L2 Scheduler 和外部 memory port。初始规划应明确一致性边界：

- Phase 1 默认采用非全系统硬件一致性。Host、compute chiplet、memory proxy 之间通过显式 `flush/invalidate/fence`、doorbell 和 completion 同步。
- GPGPU 内部 L1/L2 行为以现有 RTL 为准，不在初始阶段引入跨 chiplet cache coherence。
- Host 可见内存与 device local memory 要区分：host coherent window 可以较小，用于 descriptor、doorbell、completion；大容量 weights/activation 区域按 device local / streaming 管理。
- SharedMemory/scratchpad 是 tile-local，不能被 HIPI 远端直接访问，除非未来定义 debug 或 DMA window。
- Memory proxy 侧需要定义 write combining、read merge、prefetch 和 QoS，但这些优化不能改变 architectural ordering。

建议的 memory ordering 起点：

| 访问类型 | Ordering 建议 | 原因 |
|---|---|---|
| 同一 GPGPU source 的普通读写 | 保持请求可追踪，必要时同 source 顺序返回 | 简化 D channel source 匹配。 |
| 不同 source 的 global load | 允许乱序返回 | 提高 HBM 利用率。 |
| MMIO/CSR | 强顺序、不可合并、不可缓存 | 避免 side effect 错乱。 |
| Fence/flush | drain bridge + HIPI + memory proxy 相关队列 | 明确 host/device 同步点。 |
| Error response | 不吞错，必须映射到 CSR/interrupt/response | 支撑 bring-up 和 RAS。 |

### 5.11 `memory_d2d_bridge` 微架构细化

建议把 bridge 作为独立可验证 IP，而不是散落在 top-level glue logic 中。桥接微架构至少包括以下队列和状态表：

```text
memory_d2d_bridge
  a_channel_decoder
  request_merge_split
  source_id_table
  axi_aw_ar_scheduler
  axi_wdata_pack_unpack
  axi_b_r_response_collector
  hipi_axi_adapter_if
  timeout_error_manager
  perf_counter_block
  csr_block
```

`source_id_table` 建议字段：

| 字段 | 位宽/类型 | 说明 |
|---|---|---|
| `valid` | 1 | 表项是否占用。 |
| `gpgpu_source` | 16 bit | 原始 GPGPU source。 |
| `axi_id` | >= 8 bit, configurable | 送往 HIPI/AXI 的 ID，可复用但不能丢失映射。 |
| `txn_class` | enum | read/write/mmio/prefetch/debug。 |
| `ordering_class` | enum | relaxed / same-source / strong。 |
| `addr_global` | 48/64 bit | window remap 后地址。 |
| `addr_local` | 32 bit | 原始 RTL 地址，便于 debug。 |
| `line_offset` | 7 bit | 128B line 内 offset。 |
| `beat_mask` | 8 bit | 1024->128 bit 拆分后的有效 sub-beat。 |
| `byte_mask` | 128 bit or compressed | partial write/strobe 信息。 |
| `remaining_beats` | counter | response 合并或 write data 发送进度。 |
| `timeout_counter` | counter | 防止远端或 HIPI 静默挂起。 |
| `error_status` | enum/bitmask | AXI/HIPI/timeout/decode/ECC 等错误。 |

请求路径建议：

1. 接收 GPGPU A-like request，检查 address window、alignment、mask、opcode。
2. 分配 `source_id_table`，若满则反压。
3. 对 1024 bit line 做 128 bit beat 拆分；对 partial write 生成对应 `WSTRB`。
4. 生成 AXI AW/W 或 AR，并送入 HIPI AXI adapter。
5. 根据 HIPI/AXI ready、内部 FIFO level、source table 空间联动反压。

响应路径建议：

1. 收集 AXI B/R response。
2. 对 read response 合并 8 个 128 bit beat 为 1024 bit line，或按原始 request size 返回。
3. 查表恢复 GPGPU source。
4. 对 error/timeout/ARQ failure 设置 CSR sticky bit，并按策略返回 D-like response 或触发 interrupt。
5. 释放 source table 表项。

必须避免的设计错误：

- 直接截断 16 bit source 到 8 bit AXI ID。
- 把 1024 bit WDATA 当作 HIPI P2 的原生 AXI data granule。
- 忽略 partial write 的 byte mask。
- 对 MMIO/CSR 与 high-bandwidth data 使用同一 relaxed ordering。
- 在 HIPI link retrain 或 U2 退出期间丢失 bridge FIFO 内容。

### 5.12 HIPI D2D Profile 需要冻结的配置项

本文建议把 HIPI profile 单独成文，但初始整体规划需要先列出冻结项。

协议层配置：

| 配置项 | 初始建议 | 说明 |
|---|---|---|
| `ptl_mode` | AXI first | Phase 1 优先 AXI，HAI 后置。 |
| `axi_user_width` | 待定，建议先用最小可用值 | 两端必须一致。 |
| `packet_len` | 256 bit | 来自本地 HIPI P2 总结。 |
| `paif_width` | 先建模 768 bit profile，可参数化 | 3 x 256 bit Packet，匹配讲义实现建议；需标注非唯一规范值。 |
| `credit_en` | 仿真中可配置 | Credit 是讲义实现建议，不写成规范必选。 |
| `custom/UDI` | Phase 1 disabled | 避免过早绕开标准 AXI adapter。 |
| `HAI` | Phase 3 evaluate | 与 HBM/memory proxy 架构一起评估。 |

数据链路层配置：

| 配置项 | 初始建议 | 说明 |
|---|---|---|
| `flit_payload_len` | 覆盖 16/32/48/60 Byte，性能模型选一种主 profile | 需要验证短包和长包。 |
| `chk_mode` | CRC first, ECC evaluate | CRC/ARQ 便于错误注入；ECC 模式后续评估。 |
| `arq_enable` | enable in link model | 训练 replay buffer、timeout、retry。 |
| `replay_buffer_depth` | 按 `RTT x bandwidth + margin` 建模 | 不能只按平均 latency。 |
| `low_power` | U0 必须，U1/U2 可抽象 | U1/U2 进入退出需验证。 |
| `link_width` | 参数化 | 由封装 lane/macro 决定。 |

PHY/封装配置：

| 配置项 | 初始建议 | 说明 |
|---|---|---|
| `package_profile` | 2.5D first | 符合 compute + stacked memory 的高带宽封装假设。 |
| `sideband` | 必须建模 | training 前可用，支撑配置、状态和 retrain。 |
| `lane_repair` | 必须有抽象模型 | 2.5D profile 下尤其关键。 |
| `training_fsm` | Auto + debug manual hooks | 自动量产路径和 bring-up 单步观测都需要。 |
| `loopback` | protocol + remote | 支撑 IP bring-up、DFT 和误码定位。 |
| `electrical_phy` | Phase 1 behavioral, later SI/PI co-sim | 早期不做电气 signoff，但不能忽略接口边界。 |

### 5.13 Memory Proxy 细化

Memory proxy 是 compute chiplet 与真实 Stacked DRAM/HBM 之间的逻辑代理。它既可以在 memory chiplet/base die 中，也可以在 I/O chiplet 或 compute chiplet 内部靠近 HBM controller 的位置。只要跨 chiplet 连接使用 HIPI，就需要明确 proxy 边界。

建议模块：

```text
memory_proxy
  hipi_endpoint
  axi_or_hai_target
  request_scheduler
  address_decoder
  reorder_buffer
  write_data_buffer
  read_return_buffer
  dram_hbm_controller_if
  ecc_ras_manager
  refresh_power_thermal_manager
  qos_throttle
  csr_perf_debug
```

Memory proxy 必须承担的职责：

- 接收 HIPI 解包后的 AXI/HAI transaction。
- 把 128 bit HIPI AXI data granule 聚合/调度到 DRAM/HBM controller 的原生数据宽度。
- 管理 read reorder 与 write response，确保返回顺序符合 bridge 约束。
- 暴露 memory capacity、channel count、stack count、latency、ECC/RAS、temperature/throttle 等 CSR。
- 在 HIPI link error、DRAM ECC error、refresh/power state transition 中提供清晰错误码。
- 为仿真提供可配置 latency、bandwidth、bank conflict、thermal throttling 和 error injection。

`dram-rtl/DRAM_AXI_VIP.sv` 在 Phase 1 只能替代 `dram_hbm_controller_if + simple memory array`，不能替代完整 memory proxy。建议下一步把 VIP 包一层 `memory_proxy_model`，而不是直接从 HIPI endpoint 连到 VIP。

### 5.14 Boot、Firmware 与配置序列

建议的 bring-up 顺序：

1. Package power good、POR assert。
2. Clock source、PLL、reset controller 初始化。
3. Debug/sideband/control plane 可用，主数据路径保持 disabled。
4. HIPI electrical/logic PHY reset release。
5. Sideband 读取远端 presence、版本、capability 和 profile。
6. 双端配置协议层参数：AXI/HAI/UDI mode、USER width、Packet profile、CRC/ECC/ARQ、lane/macro profile。
7. 执行 HIPI training、deskew、repair、scrambling、loopback self-test。
8. Memory proxy 初始化 DRAM/HBM controller、容量、ECC、refresh、thermal sensor。
9. 配置 address window 和 source/ID table 深度。
10. 清除 sticky error，打开 data plane。
11. Host driver 写 command queue/doorbell，启动第一个 diagnostic kernel。

必须定义的 firmware/driver 可见状态：

| 状态 | 用途 |
|---|---|
| `HIPI_LINK_DOWN/TRAINING/READY/DEGRADED/ERROR` | 驱动判断是否可提交 workload。 |
| `MEM_PROXY_INIT/READY/THROTTLED/ERROR` | 区分链路错误和内存侧错误。 |
| `BRIDGE_IDLE/BUSY/BACKPRESSURE/TIMEOUT` | 定位 data plane 卡顿。 |
| `ERROR_FATAL/RECOVERABLE/CORRECTED` | 支撑 RAS 策略。 |
| `DEBUG_LOCKED/UNLOCKED` | 支撑量产安全模式。 |

### 5.15 软件栈与运行时契约

GPGPU 路线需要的最小软件契约：

- Host driver 负责分配 global memory、写 kernel descriptor、配置 ASID/address window、写 doorbell、处理中断。
- Runtime 负责 workgroup/wavefront 映射、VGPR/SGPR/LDS/PDS/GDS resource 设置。
- Link firmware 或 boot ROM 负责 HIPI training、profile negotiation 和 memory proxy init。
- Debug tool 负责读取 HIPI/bridge/memory proxy trace 和 performance counters。

建议的 descriptor 字段：

| 字段 | 说明 |
|---|---|
| `kernel_start_pc` | 对应当前 host request。 |
| `grid_size_3d` | 对应当前 host request。 |
| `wg_count/wf_count/wf_size` | 工作组和 wavefront 配置。 |
| `asid` | 地址空间隔离。 |
| `global_base/window_id` | 32 bit local address 到 48/64 bit global address 的映射窗口。 |
| `scratch/shared allocation` | LDS/shared memory 分配。 |
| `completion_addr` | kernel 完成写回地址。 |
| `error_policy` | timeout、ECC、link degraded 时的处理策略。 |

### 5.16 安全、隔离与 RAS

当前 RTL 中已经出现 `kernel_asid` 和 `asid` 字段，但文档尚未规划安全和隔离。初始建议：

- ASID 必须进入 bridge 或 IOMMU/window remap 决策，不能只作为 host request 装饰字段。
- Host-visible CSR 分为 privileged control、debug control、status/perf 只读三类。
- Debug/loopback/error injection 在量产模式下默认锁定，需要安全解锁流程。
- Memory proxy 应支持 address range check，防止 compute tile 越界访问 host 或保留区域。
- HIPI link error 分为 corrected、recoverable、fatal。Corrected error 更新计数；recoverable error 可触发 retry/retrain；fatal error 停止 data plane 并中断 host。
- DRAM/HBM ECC/RAS 与 HIPI CRC/ECC/ARQ 分层上报，不把链路错误和内存阵列错误混成一个 `SLVERR`。

错误分类建议：

| Error class | 示例 | 初始处理 |
|---|---|---|
| `BRIDGE_DECODE` | 地址窗口未命中、opcode 未支持、unaligned illegal | 返回错误响应，记录 CSR。 |
| `BRIDGE_TIMEOUT` | source table 等待返回超时 | 停止相关 source，触发 interrupt。 |
| `HIPI_CORRECTED` | ECC corrected、ARQ replay success | 计数，超过阈值告警。 |
| `HIPI_FATAL` | training fail、ARQ retry exhausted、link down | data plane quiesce，host interrupt。 |
| `MEM_ECC_CORRECTED` | DRAM corrected ECC | 计数，可能触发 page retirement。 |
| `MEM_ECC_FATAL` | uncorrectable ECC | error response + interrupt + poison 标记。 |
| `SECURITY_FAULT` | ASID/window violation、debug locked access | block transaction，记录 fault。 |

## 6. GPGPU 与 NPU 路线取舍

### 6.1 开源 GPGPU 路线

优势：

- 当前已有可读 RTL 和清晰 memory path，可快速连接 DRAM VIP 和 HIPI behavioral model。
- Host request 已包含 kernel/workgroup/wavefront/resource 字段，便于用 OpenCL/RISC-V GPGPU 软件栈做功能驱动。
- L1/L2/shared memory 层次已经存在，适合探索 memory hierarchy、MSHR、outstanding 和 D2D backpressure。

风险：

- 当前 RTL 是生成 SV，缺少本目录内源 Chisel/SBT 工程和 commit hash，参数修改成本较高。
- 外部口是 TileLink-like，而 `dram-rtl` 是 AXI-like，HIPI 协议层也主要用 AXI/HAI/自定义适配，需要桥接。
- 现有地址宽度、source/ID 宽度、AXI size 编码、VIP 容量均需整理。

推荐定位：第一阶段主线。

### 6.2 自研 NPU 路线

优势：

- 可针对 AI 推理定制矩阵/张量数据流、scratchpad、DMA 和权重复用，比 GPGPU 更容易做确定性性能和功耗优化。
- 与 HIPI 的接口可直接设计为 AXI/HAI/UDI-friendly，不必继承 TileLink-like 桥接复杂度。

风险：

- 需要完整定义 ISA/API、compiler/runtime、DMA descriptor、scheduling、scratchpad allocation、verification workload。
- 若直接走 HIPI 自定义透传，需要自行定义端到端 CRC/retry/ordering/timeout，容易绕开标准 AXI 路径的可验证性。

推荐定位：第二阶段替换或并行探索，不阻塞第一阶段 D2D/memory bring-up。

### 6.3 共同 compute tile contract

为了避免二选一导致架构重写，建议冻结如下共用边界：

| 边界 | GPGPU 实现 | NPU 实现 |
|---|---|---|
| Command | workgroup/kernel descriptor | inference task/tensor descriptor |
| Memory request | L2 external A channel | DMA/load-store engine |
| Local memory | SharedMemory/L1 | scratchpad/register file |
| L2/fabric | Scheduler/L2 | optional L2 or DMA coalescer |
| D2D | bridge to HIPI AXI/HAI | native AXI/HAI to HIPI |
| CSR/debug | host_req/status/perf | task status/perf/trace |

## 7. 初始模块拆解

| 模块 | 初始职责 | 输入/输出 | 证据来源 | 状态 |
|---|---|---|---|---|
| `host_frontend` | 接收 kernel/task descriptor、doorbell、CSR | host req/rsp, interrupt | `GPU.sv:85-105` | GPGPU 已有部分字段，CSR 需补。 |
| `gpgpu_compute_tile` | 执行 workgroup/wavefront | CTA req/rsp, memory req/rsp | `GPU.sv`, `SM_wrapper.sv` | 第一阶段复用。 |
| `compute_inner_fabric` | 汇聚 SM/NPU request 到 L2 | SM memory req/rsp | `SM2clusterArbiter`, `l2Distribute`, `cluster2L2Arbiter` | 当前为单配置展开点。 |
| `l2_cache_slice` | 缓存、MSHR、外部内存调度 | A/D-like memory | `Scheduler.sv`, `SourceA.sv` | 当前 1 slice、32 MSHR 线索。 |
| `tl_like_to_axi_bridge` | 协议语义转换 | TL-like A/D <-> AXI AW/W/B/AR/R | GPGPU RTL + AXI/HIPI 资料 | 待实现。 |
| `width_adapter` | 1024 bit beat 与 128 bit sub-beat 转换 | data/mask/strobe/last | GPGPU RTL + HIPI P2 | 待实现，关键模块。 |
| `hipi_controller` | HIPI PL/DL 控制器 | AXI/HAI/UDI <-> CPIF | GB/T 46280.2/3 | 待实现或引入 IP。 |
| `hipi_logic_phy` | Lane dispatch、training、sideband、repair | CPIF <-> electrical PHY | GB/T 46280.4/5 | 待实现或引入 IP/model。 |
| `memory_proxy` | HIPI 远端转 DRAM/HBM 控制 | HIPI <-> AXI/HAI/DRAM | overview + DRAM VIP + HBM 资料 | 初期用 AXI VIP 代理。 |
| `dram_axi_vip` | 功能级 DRAM 响应模型 | AXI-like | `DRAM_AXI_VIP.sv` | 已有，但需修正/增强。 |
| `ras_debug_dft` | error counter、trace、loopback、BIST/MBIST | CSR/debug/trace | HIPI 讲义实现建议 | 第一阶段应规划寄存器。 |

## 8. 关键架构要求草案

以下要求是初始规划要求，不等同于已经批准的设计规格。状态均为 `proposed`。

| ID | Requirement | Source | Rationale | Verification |
|---|---|---|---|---|
| REQ-D2D-001 | Chiplet 间逻辑互联必须采用 HIPI/GB/T 46280 协议栈。 | 用户约束；`../HIPI` 标准资料 | 满足项目协议约束。 | 架构审查、接口清单审查。 |
| REQ-D2D-002 | HIPI endpoint 至少包含协议层、PAIF、数据链路层、CPIF、PHY/PHY model、sideband、配置寄存器。 | GB/T 46280.1~.5；HIPI summary | HIPI 不是单纯 PHY。 | RTL hierarchy review、寄存器和接口覆盖。 |
| REQ-PL-001 | AXI 进入 HIPI 协议层前必须按 HIPI P2 的 AXI Packet/CN/128 bit 数据粒度约束处理。 | GB/T 46280.2；HIPI summary | 当前 GPGPU/DRAM VIP 为 1024 bit，需要拆分。 | AXI Packet scoreboard、width conversion tests。 |
| REQ-BRG-001 | GPGPU TileLink-like A/D 与 AXI/HIPI 之间必须有显式 bridge，不允许字段级硬连。 | `GPU.sv`, `Scheduler.sv`, AXI/HIPI 资料 | 协议语义不同，source/ID/ordering 需管理。 | Protocol checker、formal/scoreboard。 |
| REQ-ID-001 | 16 bit GPGPU source 到 AXI/HIPI ID 的映射必须支持可配置 outstanding 深度，并检测 overflow/underflow。 | `GPU.sv:113-124`, `DRAM_AXI_VIP.sv:17` | 当前 VIP ID 只有 8 bit，直接截断不安全。 | Constrained random outstanding tests。 |
| REQ-ADDR-001 | 系统架构地址宽度必须扩展到至少 48 bit，或定义 32 bit local window 到 48/64 bit global address 的映射。 | GPGPU 32 bit address；250 GB memory intent | 32 bit 最大 4 GB，无法覆盖 250 GB。 | Address decode tests、window remap tests。 |
| REQ-MEM-001 | 若 Stacked DRAM 为 HBM 类堆叠 DRAM，HIPI 只连接到 memory proxy/controller 逻辑侧，DRAM 原生接口另行定义。 | HIPI P1 场景边界；JEDEC HBM 生态 | 避免把 HIPI 错当作 HBM 接口。 | 架构边界审查、memory subsystem spec。 |
| REQ-DL-001 | HIPI data link 必须覆盖 Flit header/tail、CRC/ECC、ARQ、低功耗状态和错误恢复。 | GB/T 46280.3；HIPI summary | 支撑可靠 D2D。 | Error injection、ARQ timeout/retry tests。 |
| REQ-PHY-001 | 2.5D profile 下必须规划 sideband、lane repair、training、deskew、CPIF event 和 loopback。 | GB/T 46280.5；HIPI summary | 封装内高速链路 bring-up 需要。 | PHY model tests、training FSM regression。 |
| REQ-VIP-001 | `DRAM_AXI_VIP` 的 AxSIZE 编码和 250 GB 容量意图必须在使用前复核。 | `tb_DRAM_AXI_VIP.sv:146`, config | 避免 testbench 与 AXI 规范冲突。 | AXI protocol checker、unit tests。 |

### 8.1 增补架构要求

| ID | Requirement | Source | Rationale | Verification |
|---|---|---|---|---|
| REQ-PLANE-001 | 系统必须显式区分 data plane、control/management plane 和 debug/DFx plane。 | OCP FCSA 架构方法；HIPI sideband/training 需求 | 主数据链路未训练完成前仍需配置和 debug。 | 架构审查、reset/boot sequence test。 |
| REQ-BOOT-001 | HIPI training、profile 配置一致性、memory proxy init 和 address window 配置完成前，GPGPU/NPU data plane 不得发起外部 memory transaction。 | HIPI training/sideband；D2D IP 工程资料 | 防止未初始化链路吞包或误写内存。 | Boot FSM assertion、negative tests。 |
| REQ-BRIDGE-002 | `memory_d2d_bridge` 必须包含 source/ID table、timeout、error mapping、FIFO level/perf counter 和 CSR。 | RTL source mismatch；AXI/HIPI bridge 需求 | 该桥是独立 IP 风险点。 | Unit tests、CSR tests、timeout tests。 |
| REQ-WIDTH-001 | 1024 bit local beat 到 128 bit HIPI AXI granule 的转换必须保持 byte mask、beat order、last/response 和 partial write 语义。 | GPGPU RTL；HIPI P2；AXI 资料 | 数据损坏风险高。 | Random mask tests、read-after-write scoreboard。 |
| REQ-QOS-001 | Instruction fetch、global load/store、CSR/MMIO、debug DMA 至少应有可区分的 QoS/order class。 | GPU/HBM 行业架构资料；系统规划 | 防止高带宽流量饿死控制/取指。 | Traffic mix tests、starvation monitors。 |
| REQ-COH-001 | Phase 1 默认非全系统硬件一致性，必须定义 host/device 同步、flush/invalidate/fence 和 completion 语义。 | 当前 RTL 未显示 coherency fabric | 避免误用缓存一致性假设。 | Driver/runtime contract review、litmus tests。 |
| REQ-PERF-001 | 架构文档必须给出本地接口、HIPI link、memory proxy、DRAM/HBM 的独立带宽/延迟预算，不得用 HBM 峰值替代系统可持续带宽。 | JEDEC/HBM、厂商架构资料 | 性能瓶颈可能在 bridge/link/proxy。 | Performance model、microbench regression。 |
| REQ-MPROXY-001 | Stacked DRAM 路径必须包含 memory proxy/controller 逻辑边界，负责 ECC/RAS、timing、refresh、QoS、thermal/power 和 CSR。 | HIPI/HBM 边界；TSMC/JEDEC 资料 | HIPI 不替代 HBM controller。 | Memory proxy spec review、error injection。 |
| REQ-RAS-001 | HIPI link error、bridge error、memory ECC/RAS error 必须分层编码和上报。 | HIPI CRC/ECC/ARQ；HBM/RAS 工程需求 | 错误定位和恢复策略不同。 | Error taxonomy tests、interrupt tests。 |
| REQ-SEC-001 | ASID/address window/debug lock 必须进入安全隔离规划。 | RTL ASID 字段；OCP FCSA 安全管理思路 | 防止越权访问和 debug 滥用。 | Access control tests、security review。 |
| REQ-DFX-001 | HIPI endpoint、bridge、memory proxy 必须支持至少 protocol loopback、remote loopback、training state capture、error counter 和 trace trigger。 | HIPI 讲义实现建议；D2D IP/VIP 厂商资料 | D2D bring-up 依赖可观测性。 | Loopback tests、trace trigger tests。 |

## 9. 验证与建模规划

### 9.1 第一阶段验证目标

第一阶段目标不是完整 PHY signoff，而是证明：

```text
GPGPU request
  -> L2 external port
  -> TL-like to AXI bridge
  -> width adapter
  -> HIPI behavioral PL/DL model
  -> memory-side AXI/DRAM VIP
  -> response back to GPGPU
```

能够在 backpressure、burst、partial mask、outstanding、error 注入下保持数据一致和响应路由正确。

### 9.2 Scoreboard

建议建立端到端 scoreboard：

| 层级 | 观测对象 | 期望检查 |
|---|---|---|
| GPGPU L2 external | opcode/address/source/data/mask | request 合法性、source 唯一性、mask 对齐。 |
| Bridge input | decoded read/write/burst | TL-like 到 AXI 操作转换正确。 |
| Width adapter | 1024 bit -> 8 x 128 bit | byte lane、WSTRB、beat index、last 保持。 |
| HIPI PL | AXI channel -> Packet/CN | CN 映射、padding、跨 Packet 拼接。 |
| HIPI DL | Packet -> Flit | payload length、CRC/ECC、ARQ replay buffer。 |
| Remote RX | Flit -> Packet -> AXI | 重组正确、错误处理正确。 |
| DRAM VIP | memory read/write | data integrity、read-after-write、partial write。 |
| Return path | AXI R/B -> GPGPU D | source/ID remap、response merge、error report。 |

### 9.3 必测场景

- 基础读写：单 beat、multi beat、aligned 128B line、partial mask write、read-after-write。
- 宽度转换：1024 bit line 拆为 8 个 128 bit AXI data beat，跨 Packet/跨 Flit 重组。
- Outstanding：多 source、多 AXI ID、乱序返回允许性、同 ID 顺序保持。
- Backpressure：GPGPU L2 ready 拉低、bridge FIFO full、HIPI PAIF ready 拉低、DRAM VIP 延迟。
- AXI 边界：burst length、AxSIZE、4KB boundary、WSTRB/WLAST/RLAST。
- HIPI 错误注入：CRC error、ECC single/double bit、ARQ request/ack/done、timeout、retry 次数上限。
- HIPI PHY model：lane skew、lane repair、sideband retrain、U1/U2 进入退出、CPIF event clock 保活。
- Debug/DFT：protocol loopback、remote loopback、training stuck trigger、capture buffer dump。

### 9.4 当前已发现的高优先级验证问题

| 问题 | 证据 | 影响 | 建议 |
|---|---|---|---|
| AXI AxSIZE 注释/编码疑似错误 | `tb_DRAM_AXI_VIP.sv` 中 `aw_size=5` 注释为 1024 bit | 可能导致 AXI checker 报错或 burst 地址步进错误 | 按 AXI `AxSIZE=log2(bytes)` 复核，128B 应考虑 7；必要时修改 VIP/testbench。 |
| 250 GB 与 256 MB 配置冲突 | config 同时存在 `MEM_SIZE_B=268435456` 和 `user_specified_gb=250` | 性能/容量结论不可用 | 把 VIP 容量、稀疏存储模型和地址宽度分开配置。 |
| 32 bit GPGPU address 不足 | `GPU.sv` 和 `Scheduler.sv` 外部 address 均 32 bit | 无法覆盖大容量 DRAM | 增加 global address remap/IOMMU/window base。 |
| 16 bit source 到 8 bit AXI ID 压缩 | GPGPU source 16 bit，VIP ID 8 bit | outstanding request 丢失区分 | bridge 内建 source table，ID 可复用但必须按返回查表。 |
| HIPI AXI 粒度与 RTL 1024 bit beat 不一致 | HIPI P2 AXI 适配统一 128 bit 数据粒度 | 不能直接把 RTL data 接入 HIPI PL | 增加 width adapter 和 Packet-level scoreboard。 |

### 9.5 分层验证架构

建议采用从单元到系统的四层验证，而不是一次性搭全系统。

| 层级 | DUT/模型 | 目标 | 退出标准 |
|---|---|---|---|
| L0 单元级 | `width_adapter`、source/ID table、timeout/error mapper | 保证桥内关键数据结构正确 | directed + constrained random 全过；mask/partial/timeout 覆盖完整。 |
| L1 协议桥级 | `tl_like_to_axi_bridge + width_adapter` | 验证 A/D-like 到 AXI 五通道转换 | AXI checker 无错误；scoreboard 数据一致；ordering class 覆盖。 |
| L2 HIPI endpoint 级 | HIPI PL/DL behavioral/RTL model | 验证 Packet/Flit/CRC/ECC/ARQ/low-power/sideband | 错误注入、ARQ、U1/U2、retrain、loopback 覆盖。 |
| L3 memory proxy 级 | HIPI endpoint + memory proxy + DRAM/HBM model | 验证远端调度、ECC/RAS、QoS、thermal/throttle | read/write/partial/QoS/error/perf counter 覆盖。 |
| L4 系统级 | GPGPU RTL + bridge + HIPI model + memory proxy | 验证 kernel/traffic 端到端行为 | synthetic workload、stress、reset/retrain、debug dump 通过。 |

每层都应保留独立 checker，系统级不能替代单元级：

- AXI protocol checker：重点检查 AxSIZE、burst、4KB boundary、ID ordering、WSTRB/WLAST/RLAST。
- HIPI Packet/Flit checker：检查 CN、padding、payload length、CRC/ECC、ARQ pointer、control Flit。
- Source/ID scoreboard：检查 GPGPU source 到 AXI/HIPI ID 再回到 D-like response 的全链路映射。
- Memory data scoreboard：检查 byte-level read-after-write，覆盖 partial write 和 unaligned rejection。
- Link state monitor：检查 U0/U1/U2、training、retrain、link down/up 期间 data plane gating。
- RAS checker：检查 corrected/recoverable/fatal error 的 CSR sticky bit、interrupt 和清除流程。

### 9.6 Verification Coverage Matrix 扩展

| Coverage group | 必测点 |
|---|---|
| Boot/config | reset release 顺序、profile mismatch、training success/fail/retry、data plane gating。 |
| Width conversion | 1024->128 拆分、128->1024 合并、byte mask、partial write、address offset、last beat。 |
| Ordering | same-source 顺序、different-source reorder、CSR strong order、fence drain、write response。 |
| Backpressure | GPGPU ready low、bridge FIFO full、source table full、HIPI PAIF ready low、memory proxy throttle。 |
| HIPI reliability | CRC error、ECC corrected/uncorrectable、ARQ request/ack/done、retry exhausted、retrain。 |
| Low power | U1/U2 entry/exit、EventClk 保活、sideband command during low power、wake timeout。 |
| Lane/PHY model | lane skew、deskew fail、repair shift、lane reversal、PRBS/BIST、remote loopback。 |
| Memory proxy | channel conflict、read reorder、write buffer full、ECC corrected/fatal、thermal throttle。 |
| Security/isolation | ASID/window hit/miss、debug locked access、CSR privilege、out-of-range transaction。 |
| Debug/DFx | protocol loopback、remote loopback、trace trigger、capture overflow、counter clear/read。 |

### 9.7 性能验证建议

性能验证必须从 microbenchmark 开始，避免一开始用完整 AI workload 掩盖瓶颈。

| Microbenchmark | 目的 | 主要指标 |
|---|---|---|
| aligned 128B read stream | 测本地 line read 峰值 | GB/s、request/cycle、MSHR occupancy。 |
| aligned 128B write stream | 测 write data + response 路径 | GB/s、B response latency、W FIFO occupancy。 |
| random 128B read | 测 outstanding 和 read latency 覆盖 | average/p99 latency、source table occupancy。 |
| partial write | 测 byte mask/strobe 正确性 | data mismatch count、WSTRB coverage。 |
| mixed IFetch + data stream | 测 QoS 和 starvation | ICache miss latency、data throughput。 |
| link error injection | 测 ARQ replay 对吞吐影响 | replay count、effective BW、recovery time。 |
| memory throttle | 测 memory proxy backpressure | bridge stall cycles、no deadlock。 |

建议每个 microbenchmark 都记录：

- ideal local bandwidth。
- bridge issue bandwidth。
- HIPI payload efficiency。
- memory proxy acceptance bandwidth。
- end-to-end read/write latency。
- stall breakdown：GPGPU、bridge、HIPI、proxy、DRAM。

## 10. 开发阶段规划

### Phase 0: 证据冻结和接口契约

目标：

- 冻结 D2D 采用 HIPI/GB/T 46280。
- 冻结第一阶段 compute 使用当前 GPGPU RTL。
- 写出 `GPGPU external memory port` 本地接口说明。
- 写出 `memory_d2d_bridge` 的请求/响应状态机草案。
- 写出 `HIPI behavioral endpoint` 的最小功能 profile。

交付物：

- `design-note-gpgpu-memory-port.md`
- `design-note-hipi-d2d-profile.md`
- `interface-spec-memory-d2d-bridge.md`
- bridge verification plan

### Phase 1: GPGPU 到 DRAM VIP 功能打通

目标：

- 不引入完整 PHY，先用 HIPI PL/DL behavioral model 或 transactor。
- 完成 TL-like to AXI bridge、width adapter、source/ID tracker。
- 连接 `DRAM_AXI_VIP` 完成基本 read/write。
- 修复或明确 AxSIZE、capacity/address width 问题。

交付物：

- SystemVerilog bridge RTL 或可综合模型。
- UVM/simple SV testbench。
- Scoreboard 和 directed tests。

### Phase 2: HIPI link model 与 2.5D profile

目标：

- 增加 HIPI Flit、CRC/ECC、ARQ、low power、sideband、training abstract model。
- 增加 lane skew/repair/error injection。
- 建立 CPIF/PAIF 接口断言。

交付物：

- HIPI endpoint behavioral/RTL model。
- HIPI assertions。
- Error injection regression。

### Phase 3: Memory proxy/HBM 抽象

目标：

- 把 `DRAM_AXI_VIP` 从简单 AXI memory 扩展为 memory proxy model。
- 引入 bank/channel/timing/latency bandwidth 参数。
- 明确 HBM/stacked DRAM 原生接口不属于 HIPI 的边界。

交付物：

- memory proxy spec。
- HBM timing abstraction model。
- bandwidth/latency sweep report。

### Phase 4: NPU tile 替换评估

目标：

- 定义 NPU tile contract。
- 用同一 memory_d2d_bridge/HIPI/memory proxy 跑 GPGPU 与 NPU 两条路径。
- 比较推理 workload 的带宽需求、scratchpad 需求和 D2D traffic pattern。

交付物：

- NPU interface spec。
- workload traffic model。
- GPGPU vs NPU 架构评估。

### Phase Gate 建议

| 阶段 | Entry Criteria | Exit Criteria |
|---|---|---|
| Phase 0 | 当前 RTL、HIPI 资料、overview 图已归档；D2D 必须 HIPI 已确认 | GPGPU memory port 小规格、HIPI D2D profile 小规格、bridge 接口规格完成初审。 |
| Phase 1 | bridge 接口规格冻结；AXI VIP AxSIZE/容量问题有处理方案 | GPGPU 到 DRAM VIP 基础读写、partial write、multi outstanding、backpressure regression 通过。 |
| Phase 2 | HIPI PL/DL behavioral model 可用；sideband/training CSR 定义完成 | Packet/Flit/CRC/ECC/ARQ/U1/U2/retrain/loopback 覆盖通过，主要断言接入 CI 或固定回归脚本。 |
| Phase 3 | memory proxy spec 完成；HBM/DRAM timing abstraction 参数确定 | memory proxy 支持 QoS、ECC/RAS、throttle、performance counter；bandwidth/latency sweep 形成报告。 |
| Phase 4 | GPGPU 路径性能和瓶颈已量化；NPU tile contract 初稿完成 | NPU/GPGPU 在同一 HIPI/memory proxy scaffold 下可比较流量和性能。 |

优先级建议：

1. 先冻结 `memory_d2d_bridge`，因为它同时决定 RTL 可连通性、协议正确性、性能和可验证性。
2. 再冻结 `HIPI D2D profile`，因为它决定协议层 width、link-layer replay、PHY/sideband 抽象和封装协同参数。
3. 再冻结 `memory_proxy`，因为它决定 Stacked DRAM 的真实系统边界。
4. 最后比较 GPGPU 与 NPU compute tile，因为计算 tile 只有在共享 memory/D2D scaffold 稳定后才有公平比较基础。

## 11. 风险、冲突与未决问题

| 主题 | 当前状态 | 风险 | 下一步 |
|---|---|---|---|
| HIPI 与 Stacked DRAM 适用边界 | 用户要求 Chiplet 间 HIPI；HIPI P1 对逻辑裸芯片到堆叠存储裸芯片接口有适用限制 | 架构图可能被误读为 compute die 直接用 HIPI 接 DRAM die | 明确引入 memory proxy/controller 逻辑芯粒或说明 HBM 原生接口例外。 |
| GPGPU RTL 来源 | 目录中只有生成 SV | 参数修改、bug trace、协议解释困难 | 找到对应 Chisel/Scala 源、commit、配置。 |
| TileLink-like 协议语义 | 字段形态类似 TileLink A/D | opcode/param/size 不能凭名称映射 AXI | 查 Ventus/Rocket Chip 源或生成配置。 |
| HIPI IP 实现来源 | 当前目录是标准 PDF 和总结，无 HIPI RTL | 自研完整 HIPI PL/DL/PHY 工作量大 | 决策自研 behavioral first、购买/引入 IP 或分阶段 RTL。 |
| AXI VIP 正确性 | VIP 为本地模型，存在 AxSIZE 疑点 | protocol checker 可能失败 | 引入 AXI checker 或修正 testbench。 |
| 封装与 PHY 参数 | `overview.jpg` 未给 bump pitch、lane 数、带宽、功耗 | 无法估算真实带宽密度和 SI/PI | 基于 HIPI 2.5D profile 做参数表，向封装团队确认。 |
| 软件栈 | GPGPU host request 存在，但 driver/runtime 不在目录中 | 无 workload 驱动 | 先建 synthetic traffic generator，再接 Ventus runtime。 |
| 可靠性 | HIPI 有 link-level CRC/ECC/ARQ，DRAM/HBM 还需 ECC/RAS | 错误边界混淆 | 定义 error taxonomy 和 CSR/interrupt。 |
| Control plane 缺失 | 当前 RTL 主要体现 data path | HIPI 未训练或 memory 未初始化时 data path 可能错误启动 | 增加 boot/config FSM、CSR 和 data plane gating。 |
| Memory proxy 未定义 | 当前只有 DRAM AXI VIP | 无法表达 HBM timing、ECC、thermal、QoS 和 proxy-side reorder | 建立 `memory_proxy_model` 包装 VIP。 |
| 性能目标未量化 | 当前只有 1024 bit local beat 事实 | HBM 峰值与系统可持续带宽混淆 | 建立 link/proxy/DRAM 分段 bandwidth model。 |
| 安全隔离未定义 | RTL 有 ASID 字段但文档未定义用途 | 多进程/host/device 共享内存时越权风险 | 定义 ASID/window/IOMMU/debug lock 策略。 |
| Bring-up 可观测性不足 | D2D link training、repair、sideband 复杂 | 硅后问题难定位 | 从第一版加入 trace trigger、loopback、error counter。 |

## 12. 检索记录

```yaml
retrieval_log:
  task: "基于 overview.jpg、gpgpu-rtl、dram-rtl 和 HIPI 资料形成初始整体架构规划分析"
  date: "2026-07-06"
  local_queries:
    - "rg --files Research/Chiplet/arch"
    - "rg --files Research/Chiplet/HIPI"
    - "rg -n 'io_host_req|io_out_a_0|SM_wrapper|Scheduler|SM2clusterArbiter|l2Distribute|cluster2L2Arbiter' gpgpu-rtl/top/GPU.sv"
    - "rg -n 'L1Cache2L2Arbiter|InstructionCache|DataCache|SharedMemory|io_memReq' gpgpu-rtl/top/SM_wrapper.sv"
    - "rg -n 'mshrs_31|tag|set|way|offset|io_in_a|io_out_a|1024|128' gpgpu-rtl/L2cache/Scheduler.sv gpgpu-rtl/L2cache/SourceA.sv"
    - "rg -n 'DATA_WIDTH|STRB_WIDTH|ID_WIDTH|MEM_SIZE|READ_LATENCY|WRITE_LATENCY|BURST_MAX|aw_size|ar_size' dram-rtl"
    - "rg -n 'HIPI|协议|PHY|link|flit|packet|credit|CRC|retry|AXI|HAI|PAIF|CPIF' Research/Chiplet/HIPI"
  web_queries:
    - "GB/T 46280.1-2025 芯粒互联接口规范 官方"
    - "HiPi 高性能芯片互联技术联盟 GB/T 46280 芯粒互联接口规范"
    - "UCIe Consortium specifications UCIe 3.0 official"
    - "OCP ODSA BoW PHY Specification 2.0 official"
    - "Arm AMBA AXI protocol specification official"
    - "JEDEC HBM4 JESD270-4 standard release"
    - "TSMC CoWoS official 3DFabric HBM chiplet packaging"
    - "AMD CDNA 3 white paper MI300 chiplet HBM"
    - "NVIDIA Hopper architecture in-depth H100 HBM3"
  sources_checked:
    - title: "GB/T 46280.1-2025 至 GB/T 46280.5-2025 本地 PDF"
      type: "standard"
      status: "used"
      reason: "D2D/HIPI 主证据。"
    - title: "HIPI_protocol_summary.md"
      type: "local-review"
      status: "used"
      reason: "已整理标准结构、协议层、数据链路层、PHY、实现建议和验证矩阵。"
    - title: "gpgpu-rtl"
      type: "rtl"
      status: "used"
      reason: "抽取 GPGPU 顶层、SM、L1、L2、外部 memory port 事实。"
    - title: "dram-rtl"
      type: "rtl-vip"
      status: "used"
      reason: "抽取 AXI VIP 位宽、容量、延迟和潜在 AxSIZE 问题。"
    - title: "Ventus GPGPU repository and local comprehensive note"
      type: "repository/local-note"
      status: "background"
      reason: "理解 GPGPU RTL 可能来源和编程模型。"
    - title: "Arm AMBA specifications"
      type: "official"
      status: "background"
      reason: "AXI 语义和协议生态背景。"
    - title: "JEDEC HBM4 release and HBM ecosystem material"
      type: "standards-organization"
      status: "background"
      reason: "确认堆叠高带宽存储属于独立内存标准生态。"
    - title: "TSMC 3DFabric/CoWoS official material"
      type: "company-official"
      status: "background"
      reason: "确认 2.5D/HBM/chiplet 封装是行业主流方向之一。"
    - title: "AMD CDNA 3 white paper and NVIDIA Hopper official architecture blog"
      type: "company-official"
      status: "background"
      reason: "行业加速器参考，不作为本项目协议或性能目标。"
    - title: "UCIe/OCP BoW/AIB materials"
      type: "standard/community"
      status: "context-only"
      reason: "因用户要求 D2D 必须采用 HIPI，仅作对照，不作候选。"
  gaps:
    - "未取得 gpgpu-rtl 对应的源 Chisel commit 和生成参数。"
    - "未逐页复核 GB/T 46280 PDF 中所有表格字段，本文基于本地综合总结和重点条款引用。"
    - "未搭建仿真，不声明任何 RTL 通过测试。"
    - "未确定 Stacked DRAM 是 JEDEC HBM、定制 DRAM stack 还是带 logic base 的 memory chiplet。"
    - "未确定 HIPI 2.5D lane 数、macro 数、速率、电气 profile、bumpmap 和封装栈。"
```

### 12.1 2026-07-07 补充检索记录

```yaml
retrieval_log:
  task: "审核、精进并扩充 Chiplet AI 推理加速系统整体架构规划"
  date: "2026-07-07"
  objective:
    - "补充官方、公司、机构、社区资料，检查初始规划是否遗漏系统级架构维度。"
    - "在 HIPI 强制约束下，扩展 bridge、memory proxy、boot/config、DFx、RAS、安全和性能规划。"
  web_queries:
    - "Arm Chiplet System Architecture CSA public specification official"
    - "Open Compute Project Foundation Chiplet System Architecture FCSA 1.0 pdf"
    - "UCIe 3.0 Specification official UCIe Consortium features manageability debug 3D"
    - "Cadence UCIe PHY Controller link initialization training lane repair sideband CRC retry official"
    - "Synopsys UCIe IP PHY controller verification debug official"
    - "Siemens UCIe verification IP link training sideband CRC retry official"
    - "JEDEC HBM4 JESD270-4 official 2048-bit interface 2025"
    - "TSMC 3DFabric CoWoS official chiplet HBM 2.5D integration"
    - "NVIDIA Hopper architecture in depth H100 HBM3 official"
    - "AMD CDNA 3 white paper MI300 chiplet HBM official"
    - "Arm AMBA AXI ACE protocol specification official IHI 0022 AXI4 AxSIZE"
    - "Chipyard TileLink diplomacy reference official docs TileLink A D channel source"
  sources_used:
    - title: "Arm Developer: Chiplet Architectures / Chiplet System Architecture"
      url: "https://developer.arm.com/Architectures/Chiplet%20Architectures"
      type: "company-official-architecture"
      status: "checked-blocked"
      reason: "检索到官方入口但网页访问返回 403；不作为本文具体论据。"
    - title: "Arm Chiplet System Architecture specification DEN0145"
      url: "https://developer.arm.com/documentation/den0145/eac0/"
      type: "company-official-specification"
      status: "background"
      reason: "用于确认 CSA 公开规格入口；本文系统级扩展的具体证据主要来自 OCP FCSA PDF。"
    - title: "Open Compute Project: Foundation Chiplet System Architecture 1.0.0"
      url: "https://www.opencompute.org/documents/fcsa-1-0-0-pdf"
      type: "institution-specification"
      status: "used"
      reason: "用于补充 system control、management、debug、安全、boot code image load、interrupt handling 等系统参考维度；PDF 目录中第 5 章按 chiplet interface requirements 展开 Boot Code Image Load、Coherent Memory Traffic、Interrupt Handling、Security、System Control Communication、Debug。本文只抽取架构方法，不采用其协议映射为本项目约束。"
    - title: "UCIe Consortium Specifications"
      url: "https://www.uciexpress.org/specifications"
      type: "standards-organization"
      status: "context-only"
      reason: "用于对照 D2D 分层、管理、测试和演进方向；本项目 D2D 仍强制采用 HIPI。"
    - title: "OCP ODSA BoW PHY Specification"
      url: "https://opencomputeproject.github.io/ODSA-BoW/bow_specification.html"
      type: "community-standard"
      status: "context-only"
      reason: "用于 D2D 并行 PHY 生态对照；不作为本项目协议候选。"
    - title: "Cadence UCIe PHY and Controller IP"
      url: "https://www.cadence.com/en_US/home/tools/silicon-solutions/design-ip/chiplet-and-d2d-connectivity/ucie-phy-and-controller.html"
      type: "vendor"
      status: "background"
      reason: "用于提取 D2D IP 工程共性关注点：link training、lane repair、sideband、power state、CRC/retry、debug。"
    - title: "Synopsys DesignWare UCIe IP"
      url: "https://www.synopsys.com/designware-ip/interface-ip/ucie.html"
      type: "vendor"
      status: "background"
      reason: "用于观察成熟 D2D IP 需要 PHY/controller/VIP/verification 协同。"
    - title: "Arm AMBA specifications"
      url: "https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
      type: "company-official-specification-index"
      status: "used"
      reason: "用于确认 AXI/ACE/CHI 是独立主协议生态，HIPI 只是适配承载，不应字段硬连。"
    - title: "Chipyard TileLink Diplomacy Reference"
      url: "https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/"
      type: "community-documentation"
      status: "background"
      reason: "用于解释当前 GPGPU 外部口只能称 TileLink-like，完整语义需追溯 Ventus/Rocket Chip 源。"
    - title: "JEDEC HBM4 standard release announcement"
      url: "https://www.businesswire.com/news/home/20250416843598/en/JEDEC-and-Industry-Leaders-Collaborate-to-Release-JESD270-4-HBM4-Standard-Advancing-Bandwidth-Efficiency-and-Capacity-for-AI-and-HPC"
      type: "standards-organization-announcement"
      status: "used"
      reason: "用于确认 HBM 是独立高带宽堆叠内存标准生态，并支撑 memory proxy 必要性。"
    - title: "TSMC 3DFabric / CoWoS official material"
      url: "https://3dfabric.tsmc.com/english/dedicatedFoundry/technology/cowos.htm"
      type: "company-official"
      status: "background"
      reason: "用于支撑 2.5D/HBM/chiplet 封装方向；不作为本项目封装参数承诺。"
    - title: "NVIDIA Hopper Architecture In-Depth"
      url: "https://developer.nvidia.com/blog/nvidia-hopper-architecture-in-depth/"
      type: "company-official-architecture"
      status: "background"
      reason: "用于行业参照：AI/HPC GPU 需要 HBM、多级缓存和高带宽互联；不作为本项目目标规格。"
    - title: "AMD CDNA 3 Architecture White Paper"
      url: "https://www.amd.com/content/dam/amd/en/documents/instinct-tech-docs/white-papers/amd-cdna-3-white-paper.pdf"
      type: "company-official-whitepaper"
      status: "background"
      reason: "用于行业参照：chiplet/HBM/compute-memory system co-design；不作为本项目实现约束。"
  architecture_deltas:
    - "新增三平面系统架构：data plane、control/management plane、debug/DFx plane。"
    - "新增 transaction class、ordering/QoS/error policy 规划。"
    - "新增 bridge source/ID table、timeout、CSR、perf counter 和微架构状态表。"
    - "新增 HIPI D2D profile 配置冻结项。"
    - "新增 memory proxy 必需性和模块拆分。"
    - "新增 boot/config/training 序列、软件/固件契约、安全隔离、RAS 分层错误模型。"
    - "新增分层验证架构、coverage matrix、性能 microbenchmark 和 phase gate。"
  limitations:
    - "未下载或逐页解析所有外部 PDF；公司资料仅作背景或工程经验参考。"
    - "未取得 HIPI IP RTL 或厂商 HIPI IP 资料；HIPI 字段仍以本地 GB/T 46280 PDF 和总结为准。"
    - "未确定本项目封装厂、工艺节点、lane 数、bumpmap、功耗和散热约束。"
```

## 13. 下一步建议

1. 新建 `interface-spec-gpgpu-memory-port.md`，逐字段定义 `io_out_a_0_*` / `io_out_d_0_*` 的 opcode、param、size、source、mask、ordering 和 error 语义，并追溯 Ventus/Rocket Chip 源 commit。
2. 新建 `design-note-hipi-d2d-profile.md`，冻结 Phase 1 HIPI profile：2.5D、AXI first、Packet/PAIF width、Flit payload、CRC/ECC、ARQ、U0/U1/U2、sideband、training、loopback、Credit 是否启用。
3. 新建 `interface-spec-memory-d2d-bridge.md`，把 `TL-like -> AXI -> HIPI` bridge 作为独立 IP 定义 source/ID table、width adapter、CSR、timeout、error mapping、perf counter 和 backpressure。
4. 新建 `design-note-memory-proxy-model.md`，明确 memory proxy 与 DRAM/HBM controller 的边界，并把现有 `DRAM_AXI_VIP` 包装成可配置 latency/bandwidth/ECC/error/throttle 的 proxy model。
5. 修正或标注 `DRAM_AXI_VIP` 的 `AxSIZE` 编码和 `250 GB` vs `256 MB` 容量冲突，引入 AXI protocol checker 或最小协议断言。
6. 建立 Phase 1 verification scaffold：bridge unit tests、AXI checker、HIPI behavioral endpoint、source/ID scoreboard、byte-level memory scoreboard 和 backpressure/deadlock assertions。
7. 为 boot/config/control plane 定义 CSR map：HIPI link state、training state、profile register、bridge table status、memory proxy status、error counters、debug lock、loopback control。
8. 对 `Stacked DRAM` 做正式架构澄清：若目标是 JEDEC HBM 类 stack，文档必须明确 HIPI 连接到 memory proxy/controller 逻辑侧，HBM 原生接口不属于 HIPI。
