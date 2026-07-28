---
title: HIPI Protocol Agent Reference
type: agent-knowledge-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2646756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "area/packaging"
  - "area/verification"
  - "concept/die-to-die-interconnect"
  - "concept/protocol-stack"
confidence: high
created: 2026-07-09
updated: 2026-07-14
aliases: [HIPI protocol agent reference, GB/T 46280 agent reference, HiPi 芯粒互联 Agent 知识文档]
---

# HIPI Protocol Agent Reference

## Agent 使用说明

本文是面向 Claude Code、Codex 等本地 Agent AI 的 HIPI protocol 知识参考文档。目标不是替代完整人类阅读版综述，而是把本次 `doc4agent/hipi-protocol.md` 上传资料中的标准信息、讲义实现信息和工程边界，组织为更适合 Agent 检索、问答、代码生成、需求抽取、验证规划和 Debug 推理的知识卡。

使用本文时遵守以下规则：

- 当用户询问合规性、字段编码、状态、接口方向、电气数值、bumpmap 或训练流程时，优先依据 `P1-P5` 标准标签；若需要对外发布、采购、合规认证或产品签核，应回到正式 PDF 标准文本复核。
- 当用户询问 RTL 架构、Controller、Credit、Loopback、Debug、DFT、PI/DCDL、Auto/Manual/Lite training、PAM3 或时序案例时，可使用 `L1/L2` 讲义信息，但必须标注为工程建议、课程 profile 或实现补充，不能默认视为 GB/T 46280 强制项。
- 当用户把 HIPI 与 UCIe、BoW、AIB、HBM、CXL、PCIe、AXI、CHI、ACE 对比时，只能做定位和边界比较，不能把其他标准的字段、寄存器、状态机或训练规则直接迁移到 HIPI。
- 本文是从本机 `Research/Chiplet/Agent workflow/doc4agent/hipi-protocol.md` 上传的 Agent 文档，不是本轮重新审计 PDF 的完整记录；需要完整溯源或合规签核时，应回到授权标准文本、本地原始讲义或正式项目资料复核。
- 本文保留 `P1/P2/P3/P4/P5/L1/L2` 标签作为知识来源锚点。`P` 表示 GB/T 46280 标准部分，`L` 表示讲义来源。

## 来源标签

| 标签 | 来源 | Agent 解释优先级 |
|---|---|---|
| `P1` | GB/T 46280.1-2025 总则 | 最高；术语、分层架构、场景、封装类型。 |
| `P2` | GB/T 46280.2-2025 协议层技术要求 | 最高；Packet、AXI、HAI、自定义协议、协议配置一致性。 |
| `P3` | GB/T 46280.3-2025 数据链路层技术要求 | 最高；Flit、CRC/ECC、ARQ、链路状态、低功耗、PAIF、配置寄存器。 |
| `P4` | GB/T 46280.4-2025 基于 2D 封装的物理层技术要求 | 最高；2D PHY、训练、sideband、CPIF、电气、bumpmap。 |
| `P5` | GB/T 46280.5-2025 基于 2.5D 封装的物理层技术要求 | 最高；2.5D PHY、训练、sideband、CPIF、电气、bumpmap。 |
| `L1` | `HIPI协议与实现.pdf` | 中高；实现视角、Controller、Credit、Logic PHY、Debug/DFT、时钟复位电源。 |
| `L2` | `芯粒互连接口规范.pdf` | 中高；标准背景、编制原则、反压/Credit 解释、物理层技术要点。 |
| 外部资料 | 官方标准平台、UCIe、BoW、AIB、厂商资料 | 辅助定位；不得替代 P1-P5。 |

## 2026-07-14 PDF 复核增量

本轮对用户提供的 `HIPI协议与实现.pdf` 完成 100 个物理页的文本抽取和视觉检查。输入文件 SHA-256 为 `521F85C7F0C5EDBAA52A189A532C7B09073804A60F3045F1F7934A3A34CFEC25`，PDF 元数据未提供作者、正式版本号或发布机构。课件自述 99 页，但文件包含 100 个物理页；新增文档统一使用 PDF 阅读器物理页码。

### 复核后的来源边界

| claim class | treatment |
|---|---|
| GB/T 46280.1-.5 标准状态和范围 | 以全国标准信息公共服务平台和授权标准文本为准。 |
| Packet/CN、Flit、PAIF/CPIF、P4/P5 training | 可由本文定位，但合规需求仍需正式标准条款/表格。 |
| Controller、UDI、双层 Credit、768-bit datapath | PDF p.47-p.65 的实现 profile，不是通用强制项。 |
| Logic PHY PI/DCDL、PAM3、10/50 ms、BER target | PDF p.66-p.84 的课程实例或扩展，不是当前 P4/P5 NRZ 合规能力。 |
| Clock/reset/power/DFT/Debug 和 1 GHz timing case | PDF p.32-p.45、p.85-p.99 的工程参考；需要本项目报告才能形成签核结论。 |

### 关键纠偏

- PDF p.20 定义 16B 为 Flit Payload，完整 Flit 还包含 5-bit Header 和 11-bit Tail，共 18B。PDF p.53 的 `6 x 128 bit Flit = 768 bit` 只能解释为六个 16B payload slices，不能代表六个完整 framed Flit。
- PDF p.27-p.31、p.55-p.58 的 Packet/Flit Credit 属于实现模型；p.56 明确协议层 Credit 为自定义。正式 P3 条款未复核前，不得宣称 HIPI 强制双层 Credit 或强制 `credit_ret/credit_init` 信号。
- PDF p.72/p.75/p.82 把 CRC/ECC 写入 Logic PHY Data Check，与分层定义冲突。项目约定 Link Layer 拥有 Flit CRC/ECC，Logic PHY 只拥有 PRBS/pattern/BER-oriented Data Check。
- PDF p.79 的 PAM3 配置、p.100 的 PAM4/UCIe compatibility 是扩展或展望；Phase A 仍为 HIPI-only、NRZ、无 fallback。
- PDF p.95 的数字 RX capture 只能作为电气问题诊断代理，不能替代模拟 sampler/phase sweep、示波器或正式 eye/BER evidence。
- PDF p.98-p.99 的 SS/high-temperature hold 根因和 LVT 修复表述缺少完整 path/clock/PVT 证据。Slow-corner 组合逻辑深度通常首先影响 setup，LVT 还可能恶化 hold；因此只保留为待复现实例。
- PDF p.44 的 UVM/SVA/SDF 是通用课程方法。本项目动态回归主路径仍为 Verilator + C++，不引入 cocotb，也不因课件 KPI 宣称覆盖率或 DFT closure。

### 新增专题入口

- `hipi-courseware-evidence-and-gap-audit-2026-07-14.md`: PDF 身份、逐章覆盖、缺口和冲突台账。
- `hipi-controller-packet-flit-credit-implementation-contract.md`: Packet parser/assembler、AXI ordering、Credit epoch、ARQ 和负向验证。
- `hipi-logic-phy-datapath-training-and-calibration-contract.md`: TX/RX 可逆数据路径、mapping commit、training/calibration 和 PHY 分层。
- `hipi-top-integration-clock-reset-power-dft-contract.md`: readiness gates、clock/reset/power、CDC/RDC、DFT 和 STA evidence。
- `hipi-security-debug-management-channel-contract.md`: Start_Ctrl、Trigger、Capture、AXI Master、trace security 和 DMA policy。

全国标准信息公共服务平台在本轮还显示 3D PHY 第 6 部分计划 `20262807-T-339` 正在起草，以及芯粒互联兼容性测试、DFT/连通性测试和测试文件格式计划正在审查。这些项目加入 watchlist，但尚不能作为 Phase A 已发布要求或合规声明。

## 一句话模型

HIPI / GB/T 46280 是面向封装内点对点 chiplet 互联的分层接口标准族：协议层把 AXI/HAI/自定义业务适配为 Packet，数据链路层把 Packet 组织为 Flit 并提供 CRC/ECC、ARQ、链路状态和功耗管理，物理层通过 Logic PHY 与 Electrical PHY 完成 Lane 分发、repair、PRBS10、初始化训练、sideband、CPIF、电气约束和 2D/2.5D bumpmap。

```text
业务事务
  -> 协议层：AXI / HAI / 自定义协议适配
  -> Packet：CN 标识业务通道，固定 256 bit AXI Packet
  -> PAIF：Protocol Adapter Interface
  -> 数据链路层：Flit / CRC-ECC / ARQ / U0-U1-U2 / 带宽模式
  -> CPIF：Chiplet PHY Interface
  -> Logic PHY：dispatch / PRBS10 / repair / training / reorder
  -> Electrical PHY：source-synchronous NRZ / TX-RX / clock / eye / SI-PI
  -> 2D 或 2.5D 封装：Lane / macro / sideband / bumpmap
  -> 对端反向重构
```

## 标准族结构

| 部分 | 正式范围 | Agent 应抽取的核心对象 |
|---|---|---|
| P1 总则 | 术语、缩略语、分层架构、互联场景、封装类型。 | chiplet、packet、Flit、Lane、macro、link、bump、2D/2.5D、PAIF/CPIF 数据流。 |
| P2 协议层 | 总线协议通用传输、AXI、HAI、自定义协议、配置一致性。 | Packet、CN、VC、AXI 五通道、USER 宽度、HAI 70 bit 数据包、自定义透传边界。 |
| P3 数据链路层 | 传输报文格式、错误检测纠错、重传、链路状态、功耗管理。 | Header/Tail、Payload、CRC9、ECC10、ARQ Flit、LPW Flit、U0/U1/U2、PAIF、寄存器。 |
| P4 2D PHY | 2D 逻辑子层、电气子层、边带、CPIF、bumpmap。 | 2D Lane、16b 主表 profile、12/20/28b 附录 profile、串行 sideband、CPIF、电气指标。 |
| P5 2.5D PHY | 2.5D 逻辑子层、电气子层、串/并边带、CPIF、bumpmap。 | 32-64b Lane、1/2 个 repair IO、串/并 sideband、36/40/51/64b bumpmap、信道指标。 |

发布和状态：P1-P5 均为推荐性国家标准，发布日期 `2025-08-19`，实施日期 `2026-03-01`，提出单位为中华人民共和国工业和信息化部，归口单位为全国集成电路标准化技术委员会 `SAC/TC599`。标准前言提示可能涉及专利，实施产品需要独立做专利和许可风险审查。

## 术语知识图谱

| 术语 | 层级 | 标准含义 / Agent 解释 |
|---|---|---|
| `die` | 封装基础 | 晶圆划片得到的未封装独立 IC 芯片。 |
| `chiplet` | 系统构成 | 具有系统部分功能，可通过封装内高带宽互联集成的裸芯片或集成裸芯片。 |
| `packet` | 协议层 | 协议适配单元生成的数据单元。P2 中 AXI Packet 为 256 bit。 |
| `Flit` / `flow control unit` | 数据链路层 | 数据链路层传输基本单元，承载数据、CRC/ECC、ARQ、控制 Flit 等机制。 |
| `Lane` | PHY / 封装 | 共享同一差分随路时钟的一组 TX 或 RX 物理通路。 |
| `macro` | PHY / 封装 | 多个 Lane 构成且共享同一组 sideband 的集合。 |
| `link` | 数据传输单元 | 能进行有序、可靠传输并统一管理的数据传输单元；可绑定多个 Lane/macro。 |
| `sideband` | 控制面 | 配合数据通路传输控制信号的低速通路，支撑初始化、训练、低功耗、retrain、RX ready。 |
| `PAIF` | 层间接口 | 协议层和数据链路层接口。 |
| `CPIF` | 层间接口 | 数据链路层和 PHY 接口。 |
| `CN` | 协议层字段 | Channel Number，Packet 内业务通道号。 |
| `VC` | 协议层调度概念 | Virtual Channel，用于区分总线业务通道维度，不等于物理 Lane。 |
| `CRC/ECC/FEC` | 数据完整性 | CRC9 或 ECC10/FEC 用于 Flit 可靠性；HAI Tail 也有 9 bit ECC。 |
| `ARQ` | 数据链路恢复 | Automatic Repeat Request，P3 定义的可选重传机制。 |
| `PRBS10` | PHY 训练/扰码 | 多项式 `1 + x^7 + x^10`，用于加解扰、同步、训练和数据检查。 |

## 禁止混淆表

| 不要混淆 | 正确边界 |
|---|---|
| `Packet` vs `Flit` | Packet 属于协议层，Flit 属于数据链路层。Packet 可被切分或组合进 Flit Payload。 |
| `VC/CN` vs `Lane` | VC/CN 是协议层业务通道标识，Lane 是 PHY 物理通路。 |
| PAIF `ready` vs 常见 valid-ready | P3 的 PAIF ready 语义是 `0=无反压可继续`，`1=反压有效暂停`，与许多总线习惯相反。 |
| PHY Data Check vs Flit CRC/ECC | P4/P5 训练期 Data Check 面向 PRBS/用户 pattern/一致性/BER；Header/Payload/Tail CRC/ECC 属于 P3 数据链路层。 |
| HAI vs HBM | HAI 是高带宽访问适配路径，P1 明确逻辑裸芯片与堆叠存储裸芯片之间的接口互联不适用本规范；不能把 HAI 等同 JEDEC HBM。 |
| HIPI vs UCIe/BoW/AIB | 可比较生态定位和工程关注点，不能直接复用字段、状态机、训练命令或寄存器。 |
| L1 Credit vs P3 明文字段 | L1 用 Credit 建立实现模型；P3 明文规范 Flit、ARQ、PAIF、ready、功耗和配置，未见独立名为 Credit 的规范接口或寄存器字段。 |
| NRZ vs PAM3 | P4/P5 当前通信编码为 NRZ；PAM3 是 L1 扩展讨论或未来演进，不是当前合规配置。 |

## 协议对象层次

| 对象 | 产生者 | 消费者 | 关键字段 / 约束 |
|---|---|---|---|
| AXI 事务 | SoC / 用户逻辑 | 协议层 AXI adapter | AW/W/B/AR/R 五通道，valid/ready，ID、ADDR、DATA、RESP、USER 等。 |
| Packet | 协议层 | 数据链路层 | AXI Packet 为 256 bit；内部按 `[CN + payload + padding]` 拼接；CN 静态决定业务长度。 |
| Flit | 数据链路层 | PHY / 对端链路层 | Header 5 bit，Payload 16/32/48/60 Byte，Tail 11 bit。 |
| Control Flit | 数据链路层 | 数据链路层 | NULL、LPW、ARQ 三类控制 Flit。 |
| Lane Block / IO data | Logic PHY | Electrical PHY / 封装 | 按 Block 和 Lane 分发，LSB 优先，支持 PRBS10、repair、swap/reversal。 |
| Sideband packet | PHY sideband FSM | 近端/远端 PHY 或链路控制 | 串行 16 bit 报文，type/opcode/lid/dp；2.5D 可用并行 REQ/ACK。 |
| Debug trace | Debug capture | CPU/内存/离线分析 | 可覆盖 AXI/UDI、PAIF、Flit、ARQ、CRC、CPIF、sideband、training state、BER。 |

## 协议层 P2 参考

### 通用 Packet 规则

- 协议层把 SoC 总线业务封装成 Packet。每种 SoC 总线定义自己的业务通道，P2 使用 `VC` 标识总线业务通道维度，并通过 `CN` 区分具体业务数据。
- `CN -> 业务通道数据长度` 是固定映射。接收端依赖 CN 识别通道和数据长度，因此通信双方必须在工作前保持协议层配置一致。
- 业务通道数据按 8 bit 边界对齐，非对齐部分填充无效数据，推荐填 0。
- Packet 剩余位宽小于或等于 CN 位宽时，剩余位宽视为 Padding。
- 填充通道 CN 固定为 `0`，接收端收到后丢弃；填充数据推荐为 0。
- Packet 层不携带通用长度字段，不能在接收端动态猜测长度。

### AXI 适配

P2 支持对接 128 bit AXI4.0/3.0，覆盖 AW、AR、WDATA、RDATA、WRSP 五个业务通道。AXI Packet 长度为 32 Byte / 256 bit，CN 为 5 bit。同一个 Packet 内不同 CN 数据推荐按 CN 从小到大排列，填充通道排最后。协议层到数据链路层的报文数据宽度为 `N x P_Len`，其中 `P_Len = 256 bit`，`N >= 3`。

| AXI 通道 | CN | 有效信息位宽范围 |
|---|---:|---:|
| Padding | 0 | 1-251 bit |
| AW | 1 | 107-115 bit |
| AR | 2 | 107-115 bit |
| WDATA | 3 | 149-157 bit |
| RDATA | 4 | 143-151 bit |
| WRSP | 5 | 14-22 bit |

USER 位宽支持 4/8/12/16 bit 档位，由初始化软件配置两端实际使用宽度。P2 对 AXI 字段的工程含义如下：

- AW/AR 包含 ID、ADDR、LEN、SIZE、BURST、LOCK、CACHE、PROT、QOS、REGION、USER 等字段。
- WDATA 固定以 128 bit 数据粒度描述，包含 `WDATA[127:0]`、`WSTRB[15:0]`、`WLAST`、`WUSER`。
- RDATA 固定以 128 bit 数据粒度描述，包含 `RDATA[127:0]`、`RRESP`、`RID`、`RLAST`、`RUSER`。
- WRSP 包含 `BID`、`BRESP`、`BUSER`。
- 若用户侧 AXI 为 256/512/1024 bit，需要在协议适配前后拆分/合并到 128 bit beat，并保持 WSTRB、WLAST、RLAST、ID 和 response 顺序一致。

### AXI 到 Packet 语义图

```text
AXI 五通道：
  AW(CN=1)  AR(CN=2)  WDATA(CN=3)  RDATA(CN=4)  WRSP(CN=5)
       \        |          |            |            /
        \       |          |            |           /
         -> Packet assembler：按 8 bit 对齐插入 [CN + payload]
              |
              v
  256 bit Packet:
  [CN=1 + AW] [CN=2 + AR] [CN=5 + WRSP] [CN=0 + PAD]

关键规则：
  - CN=0 表示填充，接收端丢弃。
  - Packet 内不含通用长度字段。
  - CRC/ECC/ARQ 不在 Packet 内实现，而在数据链路 Flit 层实现。
```

### HAI 与自定义协议

- HAI 用于高带宽存储访问，P2 把 HAI 作为协议层的一部分描述。HAI 数据包为 70 bit，多个 70 bit 数据包构成 HAI 帧；70 bit 包的内部格式不由 P2 规定，可由产品手册说明。
- HAI Flit 由 180 bit Payload 和 10 bit Tail 组成。P2 给出 2 个 HAI Flit 承载 5 个 70 bit 数据包的映射，其中总业务数据为 350 bit，额外添加 10 bit 保留数据。
- HAI Tail 为 10 bit：bit 9 保留，发送端固定 0、接收端忽略；bit 8:0 为 FEC/ECC，对 180 bit Payload 做单 bit 纠错。
- 自定义协议的数据格式不由标准规定。P2 明确自定义协议数据包在数据链路层透传，不做处理；相关 CRC/FEC、纠错和重传由上层业务处理。

Agent 回答自定义协议问题时，应主动提示：若采用自定义透传路径，必须在产品 profile 中定义 sequence、CRC/ECC、retry、timeout、flush、replay buffer 和错误恢复责任，不能默认复用 AXI 路径的 P3 可靠性语义。

## 数据链路层 P3 参考

### Flit 格式

数据链路层以 Flit 为传输、校验、重传和控制的基本单元。Flit 结构为：

```text
Flit = Header(5 bit) + Payload(16/32/48/60 Byte) + Tail(11 bit)

Header:
  bit 0     Type: 0=控制 Flit，1=协议层业务数据 Flit
  bit 1     ACK: 可选，用于重传确认
  bit 2:3   Len: 00/01/10/11 -> 16/32/48/60 Byte Payload
  bit 4     Rsv: 默认 0

Tail:
  CHK       CRC9 或 ECC10/FEC
  Rsv       保留，默认 0
```

Packet 到 Flit 的映射：

- Packet 小于 Flit Payload 时，一个 Flit 承载 Packet，剩余 Payload 全 0 填充。
- Packet 大于 Flit Payload 时，切分到多个 Flit，最后一个 Flit 不足边界时全 0 填充。
- 同一单位传输时间只能使用一种 Flit 长度，不同单位传输时间可使用不同长度。

### 控制 Flit

| 控制 Flit | 用途 | 关键编码 / 字段 |
|---|---|---|
| NULL Flit | 无数据时填充，接收端丢弃。 | `TYPE=0`，`SUB_TYPE=0000`，Payload 和 CHK 全 0。 |
| LPW Flit | 协商低功耗或带宽模式。 | `SUB_TYPE=1001` 低功耗命令，`1010` 带宽选择，`1111` 应答。 |
| ARQ Flit | 重传请求、应答、结束。 | `SUB_TYPE=0001` Request，`0010` ACK，`0100` Done；Pointer 16 bit。 |

LPW 命令包括 U1 请求/接受/拒绝、U2 请求/接受/拒绝、全带宽/半带宽/四分之一带宽。LPW 响应在当前 Flit 完成后应以最高优先级插入。支持重传时，检测到需要重传则插入 ARQ Flit 发起流程。

### CRC/ECC/ARQ

P3 定义两类可靠传输方法：`CRC + 重传` 和 `FEC/ECC 纠错`。

| 机制 | 关键点 |
|---|---|
| CRC9 | 适用于物理层错误率小于等于 `1E-15` 的检测场景；多项式 `0x119 = x^9 + x^5 + x^4 + x + 1`；默认种子建议全 1。 |
| ECC10 | SEC-DED 类思路，面向随机单 bit 错误，支持单 bit 纠错、双 bit 检错；两端配置需一致。 |
| ARQ | 可选重传机制；接收端发现错误后发 ARQ Request，发送端 ACK 并从 Pointer 重传，完成后发 ARQ Done。 |

ARQ 重要参数：

| 参数 | 含义 | 范围 / 约束 |
|---|---|---|
| `ARQ_TX_NUM` | 连续发送 ARQ Flit 数量 | 最小 1 |
| `ARQ_DET_NUM` | 判定有效接收 ARQ Flit 的数量阈值 | 最小 1 |
| `ARQ_TIMEOUT` | 从发送 ARQ 请求到收到响应的超时时间 | 最大 500 ns |
| `ARQ_MAX_NUM` | 单个 ARQ 进程最大连续协商次数 | 最大 3 |

ARQ 异常推理：

```text
接收端发现 Flit Tail CRC 错误或 Header Type 错误
  -> 进入错误丢弃模式：除 ARQ Flit 外丢弃所有 Flit
  -> 连续发送 ARQ Request(pointer=P)
  -> 发送端收到足够 Request 后停止发送新数据
  -> 发送 ARQ ACK(pointer=P)
  -> 从 ARQ buffer 的 P 位置重传数据
  -> 发送 ARQ Done(pointer=write_pointer)
  -> 接收端比较 Done pointer 与本地读指针，不一致则报错

异常：
  - ARQ_TIMEOUT 内未收到足够 ACK：重新发起 ARQ。
  - 超过 ARQ_MAX_NUM：链路异常或重训。
  - 重传期间再次错误：结束当前 ARQ 并重新发起。
```

### Lane 翻转、数据分发和对齐

- 标准允许 TX Link 与 TX Lane 做序号重映射，以支持芯粒不同放置方向。不重映射时 `TXLink0 -> TXLane0`，重映射时 `TXLink0 -> TXLaneN-1`。
- 数据分发按 N 个 bit 为一组分发到 Lane。全带宽使用所有 Lane，半带宽使用前半 Lane，四分之一带宽仅使用 Lane0。
- Lane 对齐训练使用 3 bit 有效标志，训练阶段 3 bit 中任意 2 bit 有效即可判定标志有效。
- Lane 间 skew 最大范围为 8 个数据链路层工作时钟周期。例：16 Gbps IO、串并比 16 时，链路层时钟约 1 GHz，容限约 8 ns。

### 链路状态、低功耗和带宽模式

链路状态包括配置、测试模式、物理层初始化、训练、正常模式、低功耗模式、带宽模式和重新训练。

| 模式 | 含义 | Agent 解释 |
|---|---|---|
| U0 | 正常模式 | 协议层和物理层正常收发。 |
| U1 | 空闲模式 | 短时间空闲；协议层反压应用，物理层关闭内部数据通路，退出时延较小。 |
| U2 | 挂起模式 | 长时间空闲；物理层停止收发并关闭数据通路电源，退出时延较大。 |

U1 最大时延：

| IO 速率 | 进入 | 退出 |
|---|---:|---:|
| 0.05-0.1 Gbps | 2 us | 5 us |
| 0.1-2 Gbps | 1 us | - |
| 0.1-5 Gbps | - | 3 us |
| 2-16 Gbps | 0.5 us | 2 us |

U2 最大时延：

| IO 速率 | 进入 | 退出 |
|---|---:|---:|
| 0.05-0.1 Gbps | 20 us | 50 us |
| 0.1-2 Gbps | 10 us | - |
| 0.1-5 Gbps | - | 30 us |
| 2-16 Gbps | 5 us | 20 us |

半带宽或四分之一带宽下未使用的物理 Lane 可进入 U2。退出低功耗、连续重传失败、物理信号异常恢复、修改 PHY 速率模式等情况应触发链路重训。

### PAIF

PAIF 是协议层和数据链路层之间的接口。Agent 在生成 RTL 或验证建议时必须记住 P3 的 PAIF ready 反压语义。

```text
TX 方向：
  PL -> LINK: TXdata, TXvalid
  LINK -> PL: TXready
  TXready=0: 无反压，可继续发送
  TXready=1: 反压有效，暂停发送

RX 方向：
  LINK -> PL: rxdata, rxvalid
  PL -> LINK: rxready
  rxready=0: 无反压，可继续接收
  rxready=1: 反压有效，暂停接收

低功耗控制：
  PL -> LINK: lp_sw_cmd, lp_sw_req
  LINK -> PL: lp_sw_ack, lp_sw_sts
```

关键 PAIF 信号：

| 信号 | 方向 | 语义 |
|---|---|---|
| `TXdata` | `PL -> LINK` | 协议层发送 Packet 数据，宽度 `N x P_Len`。 |
| `TXvalid` | `PL -> LINK` | `1` 表示 TXdata 有效。 |
| `TXready` | `LINK -> PL` | `1` 表示链路层反压有效。 |
| `rxdata` | `LINK -> PL` | 链路层输出接收数据。 |
| `rxvalid` | `LINK -> PL` | `1` 表示 rxdata 有效。 |
| `rxready` | `PL -> LINK` | `1` 表示协议层反压有效。 |
| `lp_sw_cmd` | `PL -> LINK` | 低功耗命令。 |
| `lp_sw_req` | `PL -> LINK` | 低功耗请求有效。 |
| `lp_sw_ack` | `LINK -> PL` | 低功耗应答有效。 |
| `lp_sw_sts` | `LINK -> PL` | 低功耗状态。 |

### P3 配置寄存器锚点

| 寄存器 | 字段 | 含义 |
|---|---|---|
| `PHY_MODE@0x00` | `tran_mode[1:0]` | PHY 编解码，`0=NRZ`。 |
| `PHY_MODE@0x00` | `s2p_mode[7:2]` | 串并比模式：`1:4/1:6/1:9/1:10/1:15` 等。 |
| `PHY_MODE@0x00` | `scramb_en[8]` | PRBS 加解扰使能。 |
| `PHY_MODE@0x00` | `repair_en[9]` | PHY IO repair 使能。 |
| `LINK_MODE@0x10` | `chk_mode[1:0]` | `0=CRC`，`1=ECC`。 |
| `LINK_MODE@0x10` | `rty_mode[3:2]` | `0=不使能重传`，`1=使能重传`。 |
| `LINK_APP@0x14` | `ptl_mode[7:0]` | `0=透传`，`1=AXI`，`2=CHI`，其他保留。 |
| `LINK_APP@0x14` | `usr_width[11:8]` | AXI USER 宽度：`0=4 bit`，`1=8 bit`，`2=12 bit`，`3=16 bit`。 |

两端实际工作前必须保持配置一致，包括 CRC/ECC 类型、是否重传、速率/串并比、加扰、repair、协议类型和 AXI USER 位宽。

## 物理层 P4/P5 参考

### Logic PHY 共性

P4 和 P5 的逻辑子层功能基本一致：

- 数据分发：按 Block 把数据分发到各 IO。每个 Block 默认 8 bit，其他设置由双方协商；高带宽访问支持 10 bit Block。Block 内 LSB 先发送。
- 冗余修复：2D 可选，2.5D 应支持。2D 每 Lane 可设 1 个备用 IO；2.5D 数据 IO 少于 48 用 1 个备用 IO，大于等于 48 用 2 个备用 IO。
- 加解扰：同步 PRBS10，多项式 `1 + x^7 + x^10`；每 IO 独立处理，初始值可配置。
- 初始化：上电解复位、软件静态配置、EPHY 初始化、RX Lane Ready、TX/RX Lane 使能、TX 时钟初始化、RX 初始化、进入训练。
- 训练：Offset、Vref、RX deskew、CDA、reorder、datacheck；每一步可选，双方支持步骤和 pattern 需在初始化前协商一致。

PRBS10 翻转频率支持 9 档：`1`、`1/2`、`1/4`、`1/8`、`1/16`、`1/32`、`1/64`、`1/128`、`1/256`。同一工作模式下不支持动态调整，修改后需要重新同步。

### 训练流程

全训练流程：

| 顺序 | TX 请求 | Pattern | RX 动作 |
|---:|---|---|---|
| 1 | `REQ_OFST` | `00 00 00 00 00` | Offset Cancellation。 |
| 2 | `REQ_VREF` | `11 11 11 11 11` | Vref Calibration。 |
| 3 | `REQ_DESKEW` | `01 01 01 01 01` | Data Lane Deskew。 |
| 4 | `REQ_CDA` | `prbs10` | Clock-to-Data Alignment。 |
| 5 | `REQ_REORDER` | `00 00 00 00 01` | Reorder。 |
| 6 | `REQ_DA_CHK` | `prbs10` | Data check。 |
| 7 | `REQ_DA_CHK` | user define | Data check。 |
| 8 | `END Training` | - | 训练结束。 |

简化训练流程：

| 顺序 | TX 请求 | Pattern | RX 动作 |
|---:|---|---|---|
| 1 | `REQ_RST` | Clkp 全 0、Clkn 全 1 | RX Reset for Deskew。 |
| 2 | `REQ_DESKEW` | Data `00 00 00 11 11`，Clkp `01...`，Clkn `10...` | Data Lane Deskew。 |
| 3 | `REQ_RST` | 同第 1 步 | RX Reset for CDA。 |
| 4 | `REQ_CDA` | Data `prbs10` | CDA。 |
| 5 | `REQ_DA_CHK` | Data `prbs10` | Data check。 |
| 6 | `REQ_DA_CHK` | user define | Data check。 |
| 7 | `END Training` | - | 训练结束。 |

训练 FSM 工程模型：

```text
START -> INIT -> TRAINING -> DATA_READY
            ^        |              |
            |        v              v
            +----- ERROR <----------+

INIT:
  reset release + sideband handshake + parameter load

TRAINING:
  Offset -> Vref -> PI/DCDL -> Deskew -> Reorder -> Data/PRBS Check
  fail / timeout / over-iteration -> ERROR

DATA_READY:
  数据通道正式启用
  retrain_req 或 low-power exit -> TRAINING

ERROR:
  上报 CPU/固件，自动重试或回 INIT
```

L1 给出的 `Auto/Manual/Lite` training 是实现控制策略：Auto 用于量产默认 bring-up，Manual 用于调试逐步触发，Lite 用于运行中 PVT 漂移后的短重训。它不是 P4/P5 强制模式名。

### 2D 与 2.5D 差异

| 项目 | 2D / P4 | 2.5D / P5 |
|---|---|---|
| bump pitch | 130-180 um | 40-80 um |
| 每 Lane 数据 IO | P4 主表 16；P1 范围 12-28；P4 附录示例 12/20/28 | 32-64 |
| macro Lane 数 | P1：1-8 | P1：1-16；P5 macro 图可由 1 个 sideband 支持最多 15 TX + 15 RX Lane |
| repair | 可选；每 Lane 可 1 个备用 IO，时钟不 repair | 应支持；少于 48 数据 IO 用 1 个备用 IO，大于等于 48 用 2 个备用 IO |
| sideband | 宜使用串行；2D sideband repair 表述需 profile 锁定 | 串行或并行；应支持冗余设计 |
| 速率 | 0.05-16 Gbps | 0.05-16 Gbps |
| 眼图 | `<16 Gbps` 眼高 70 mV，眼宽 0.45 UI | `<16 Gbps` 眼高 160 mV，眼宽 0.45 UI |

注意：L1 用课程 profile 提到 2D `8-16 Gbps/Lane`、2.5D `16-32 Gbps/Lane` 的典型讨论，但 P4/P5 当前规范速率上限是 `0.05-16 Gbps`。Agent 不应把 L1 的 32 Gbps 讨论写成当前标准支持上限。

### 随路时钟和电气锚点

| 工作模式 | 速率 | 时钟频率 | 相位 | 模式 |
|---|---:|---:|---|---|
| 上电即通 | 0.05-0.1 Gbps | 0.05-0.1 GHz | (0, 180) | SDR |
| 低速模式 | 0.1-5 Gbps | 0.1-5 GHz | (0, 180) | SDR |
| 高速模式 | 2-16 Gbps | 1-8 GHz | (0, 180) 或 (90, 270) | DDR |

关键电气参数：

- 非扩频模式下发射机时钟精度约束为 `±300 ppm`。
- 同一 macro 内不同 Lane 高速时钟 skew 最大 60 ps，定义在 RX 随路时钟输入节点。
- TX 单端时钟/数据高电平 0.38-0.85 V，低电平典型 0 V。
- TX/RX PAD 电容上限分别为 250 fF / 200 fF。
- RX 输入阻抗 `Rodt` 为 50-400 ohm，可高阻；RX 电压灵敏度最大 40 mV。
- IO 电源 DC 偏差为 `-2%` 到 `+2% VDDIO`，AC 噪声为 `-3%` 到 `+3% VDDIO`，AC 噪声定义为 20 MHz 以上积分噪声。

### Sideband

Sideband 是训练前和低功耗下也应可用的控制通道。2D 宜用串行，2.5D 支持串行或并行。

串行 sideband：

- 最高频率 500 MHz。
- SDR，每时钟周期 1 bit。
- 连续 16 bit 组成一个 packet。
- 报文间隔至少 8 个时钟周期。
- 间隔期间时钟保持低电平，数据 IO 可进入低功耗。
- 输入高电平 `0.7VDD`，输入低电平 `0.3VDD`，建立/保持 0.5 ns。

串行 16 bit 报文字段：

| 字段 | 语义 |
|---|---|
| `type[2:0]` | `010` 物理层请求，`011` 完成应答，`111` 数据链路层其他控制信息。 |
| `opcode[7:0]` | 操作命令。 |
| `lid[3:0]` | Lane ID；0 表示所有 Lane，1-15 表示单 Lane。 |
| `dp` | 对除 dp 外的 15 bit 做偶校验。 |

常用 opcode：

| opcode | 命令 |
|---|---|
| `01000000` | RX ON |
| `01000001` | RX OFF |
| `01000010` | RXICG |
| `01000011` | RXBIST |
| `01000100` | RX 初始化 |
| `01000101` | RX OFFSET |
| `01000110` | RX VREF |
| `01000111` | RXDESKEW |
| `01001000` | RXCDA |
| `01001001` | RXREORDER |
| `01111111` | RXREADY |
| `10000000` | retrain 请求 |
| `10000001` | deskew 完成指示 |
| `10000100` | 进入 U2 请求 |
| `10000101` | 接受进入 U2 |
| `10001000` | 拒绝进入 U2 |
| `10001001` | 退出低功耗请求 |
| `10001010` | 退出低功耗完成 |
| `11111111` | SBC_SYNC_IND 数据同步指示 |

2.5D 并行 sideband 使用异步四相握手：发送端输出 `SBC_TX_OPCODE` 并拉高 `SBC_TX_REQ`，接收端采样后拉高 `SBC_TX_ACK`，发送端拉低 REQ，接收端看到 REQ 低后拉低 ACK。并行只用 `OPCODE[7:0]` 传 opcode，其他预留；`OPCODE[13]` 可作为可选 repair 信号。

2D sideband repair 边界：P4 6.5 说 2D sideband 不支持冗余设计，但 P4 接口表又列出可选 `SBC-TXR/RXR` repair IO。Agent 遇到 2D sideband repair 问题时，应回答“需由项目 profile 明确”，不能默认启用或删除。

### CPIF

CPIF 是本端数据链路层和本端 PHY 的接口。它不是封装 IO 上的 sideband，但 CPIF EventCmd 的 opcode 复用 sideband opcode。

```text
LINK <-> CPIF <-> 本端 PHY <-> sideband/Lane/bump <-> 对端 PHY <-> CPIF <-> 对端 LINK

CPIF:
  - 本端 LINK-PHY 并行数据和事件接口
Sideband:
  - 跨 Die 或近远端 PHY 控制面
EventCmd:
  - 16 bit，bit15 Type，bit7:0 opcode
```

CPIF 五组接口：

| 接口组 | 代表信号 | 关键语义 |
|---|---|---|
| 公共控制 | `ResetN` | `LINK -> PHY`，低有效复位。 |
| TX 数据 | `TXData`、`TXDataVld`、`TXDataClk`、`TXClk` | LINK 向 PHY 发送每 Lane 并行数据，LSB 优先；`TXClk` 可作为 `TXDataClk` 源。 |
| TX 控制 | `TXMode`、`TXResetN`、`TXLPC`、`TXReady`、TX Event 组 | `TXMode=1110` 表示 NRZ；`TXReady=1` 表示发射器可发送；`TXLPC` 控制动态低功耗。 |
| RX 数据 | `RXData`、`RXDataVld`、`RXDataClk` | PHY 向 LINK 输出每 Lane 并行数据，LSB 优先。 |
| RX 控制 | `RXMode`、`RXResetN`、`RXReady`、RX Event 组 | `RXReady=1` 表示接收器准备好；RX Event 可由 PHY 向 LINK 发起。 |

Event Interface 要点：

- `EventCmd` 为 16 bit：bit 15 `Type`，`0` 控制本端 PHY 事件，`1` 控制对端数据链路层事件；bit 7:0 为 opcode。
- `EventStatus=0x00` 表示事件命令正常执行完成。
- `TXEventClk` 和 `RXEventClk` 由 LINK 给 PHY，即使数据时钟关闭也应保持活动。
- `EventReq` 保持 1 个 EventClk 周期，并与 EventCmd 同周期有效。
- 必须实现 TX 和 RX 方向命令、ACK、Status 闭环，不能只实现 LINK 发起 TX 事件路径。

### 封装和 bumpmap Profile

接口冻结前，Agent 应建议形成至少以下 profile：

| Profile 项 | 说明 |
|---|---|
| 封装类型 | 2D 或 2.5D；bump pitch；stagger/inline。 |
| Lane 组织 | TX/RX Lane 数、每 Lane 数据 IO 数、macro 数、link 聚合/拆分关系。 |
| repair | 是否启用、备用 IO 数、修复方向、BIST 检测、不可修复上报。 |
| low power | 是否启用 LPC，`TXLP/RXLP` 是否复用为数据或低功耗控制。 |
| sideband | 串行或并行，repair 是否连接，opcode 支持集合，报文间隔。 |
| 编号方向 | TX/RX 数据编号、Lane reverse mapping、swap/reversal 表。 |
| P/G 插入 | 电源/地列插入规则、SI/PI 预算。 |
| 速率 / 串并比 | NRZ 速率、SDR/DDR、随路时钟相位、`s2p_mode`。 |

## L1/L2 工程实现参考

### HIPI Controller 工作集

L1 把 HIPI Controller 定义为协议层 + 数据链路层的 RTL 工作集，承担 `AXI4/UDI -> PAIF -> Link -> CPIF` 转换。Agent 在生成设计说明时应至少覆盖：

| 模块 | 职责 |
|---|---|
| AXI4 Adapter | 五通道握手、位宽转换、burst、WLAST/RLAST、ID/response 顺序、USER 宽度配置。 |
| UDI Adapter | 非 AXI 入口，用户可直送已封装 Packet；需定义与 AXI 的仲裁和流控关系。 |
| Packet Assembler / Parser | CN 注入、8 bit 对齐、Padding、跨 Packet 残余缓存、解拼。 |
| Protocol Credit Manager | 每 VC/通道 Packet Credit，保护 Packet buffer；讲义实现建议，非 P2 明文强制。 |
| Flit Splitter / Reassembler | Packet 与 Flit Payload 的切分、填充、重组。 |
| CRC/ECC | CRC9/ECC10 生成和检查，与寄存器配置联动。 |
| ARQ / Retry Buffer | Request/ACK/Done、Pointer、timeout、Go-Back-N 风格实现、replay window。 |
| Link State / LPW | U0/U1/U2、低功耗协商、带宽模式、retrain。 |
| CPIF Wrapper | DATA、CTRL、Event、Ready、ResetN。 |
| Debug / Loopback | Protocol Loopback、Remote Loopback、Debug Flit、trigger/capture。 |

L1 PDF p.53 示例 profile：`PAIF = 768 bit`，可视为 `3 x 256 bit Packet` 或 `6 x 128 bit 16B payload slices`。根据 PDF p.20，16B Payload 加 5-bit Header 和 11-bit Tail 后完整 Flit 为 18B，因此不能把 `6 x 128` 直接解释成六个完整 framed Flit。这是讲义实现 profile，不是标准唯一实现。

### Credit 与反压

L2 认为系统级反压需要由系统设计补充。L1 用 Credit-Based Flow Control 解释 HIPI 工程实现，但需分层标注。

| Credit 层级 | 粒度 | 用途 | 标准边界 |
|---|---|---|---|
| 协议层 Packet Credit | Packet / VC / AXI 通道 | 保护协议层 Packet buffer，避免单通道堵塞扩散。 | L1 明确为自定义，可配置关闭；不是 P2 明文规范。 |
| 链路层 Flit Credit | Flit / link / PHY buffer | 与 ARQ replay、deskew/reorder buffer、CPIF ready 配合防止溢出。 | L1 课程实现模型；P3 明文是 Flit、ARQ、PAIF ready、状态和配置。 |
| 链式反压 | PHY buffer -> Link -> Protocol -> AXI/UDI | 端到端无丢包背压。 | 必须与 P3 PAIF ready、LPW、CPIF Event 和低功耗状态一致。 |

Credit 计数工程规则：

```text
reset:
  credit_cnt = CREDIT_INIT

send && !return:
  credit_cnt--

return && !send:
  credit_cnt++

send && return:
  credit_cnt unchanged

credit_cnt == 0:
  deassert upstream ready or assert backpressure

需要补充：
  underflow / overflow 检测
  threshold warning
  初始化同步
  credit_en=0 旁路模式
  credit 丢失后的恢复策略
```

容量估算：

```text
buffer capacity >= RTT x bandwidth + replay margin + CDC margin
```

其中 RTT 应覆盖数据传播、错误检测、Credit/ARQ/ready 返回、CPIF/PHY 处理、跨时钟域同步和固件介入；replay margin 覆盖 ARQ buffer、连续控制 Flit 和最大带宽；CDC margin 覆盖异步 FIFO 水位与同步延迟。

### Logic PHY 实现拆分

| 子模块 | 功能 |
|---|---|
| TX | Flit 分发到 Lane，PRBS10 加扰，bit swap，IO reversal，IO repair，BIST pattern，训练数据源切换。 |
| RX | 去扰，bit swap 逆变换，Offset/Vref，PI/DCDL，reorder，PRBS/Data check，BER/error_count。 |
| CPIF | Flit 数据和 Event 命令接口。 |
| Sideband | opcode、ACK/status、寄存器访问、训练、低功耗、retrain、Loopback、复位。 |
| Training FSM | 复位释放、握手、参数加载、训练步骤、ERROR、DATA_READY、retrain。 |

L1 的 PI/DCDL 是实现手段，不是 P4/P5 强制结构：

- PI：相位插值，典型分辨率 `1/32-1/64 UI`，范围 `0-1 UI`。
- DCDL：数字控制延迟链，典型分辨率 `1/256 UI`，范围约 `+-1/4 UI`。
- Offset 校准课程 profile：DAC bits `6-8`，阈值 `+-1 LSB`，迭代 `10-20` 次。
- Vref/BER 课程 profile：NRZ 单阈值，目标 BER 示例 `<1e-12`。

### Clock / Reset / Power / DFT

时钟架构工程抽象：

```text
XTAL 25 MHz
  -> PLL / VCO / LC oscillator
  -> Divider:
       /2       CPU / AXI ~1 GHz
       /4       sideband / sb_clk ~500 MHz
       /2 or /3 aPHY TX/RX ~1.5 GHz
       /N.M     fractional domain
  -> ICG clock gating
  -> CTS clock tree
  -> CPU, Link, Protocol, aPHY TX/RX, Lane0..LaneN
```

Agent 生成 STA/CDC 建议时必须包含：

- CPIF EventClk、sideband 控制时钟、低功耗唤醒时钟不能被错误门控。
- ICG 会引入 clock gate latency，需在真实 CTS/ICG 后检查 skew、setup/hold、gating check。
- scan/DFT 模式需要 ICG bypass 或 test enable。
- LPHY/EPHY 边界、AXI 到 link clock、link 到 aPHY clock、Debug trace 汇聚路径必须纳入 CDC 和 STA。
- 复位采用异步触发、同步释放；每个时钟域本地两级同步后释放。
- 电源域至少包含核心域、IO 域和 PHY 模拟域；跨域需要 isolation、level shifter 和关断钳位策略。

LPHY/EPHY 时序案例给出的约束建模：

```text
Max delay check:
  max_delay = 1T - (1T + Latency_logicphy_clock_tree - Latency_phy_data)

Min delay check:
  min_delay = Latency_phy_data - Latency_logicphy_clock_tree

Data skew budget:
  Logicphy_reg_clock_skew + Logicphy_reg_data_skew < 100 ps
```

这些式子是讲义 STA 建模思路，不是 GB/T 46280 标准时序参数。若训练在 SS corner / 高温卡在 `OFFSET_CAL`，应检查 generated clock、相位关系、max/min delay、data skew、多角 PVT、SDF、状态跳转组合逻辑深度和 clock tree latency。

DFT / Debug 锚点：

| 项 | 目标 |
|---|---|
| Scan | 覆盖数字控制逻辑；L1 目标 stuck-at `>99%`、transition `>90%`。 |
| MBIST | 覆盖 ARQ buffer、retry slot、async FIFO、debug FIFO、packet/flit buffer。 |
| ATPG | 约束多时钟、多复位、低功耗隔离和 scan bypass。 |
| Loopback | Protocol Loopback 做本端协议/链路自测；Remote Loopback 做端到端链路、PHY 训练和误码测试。 |
| D2D Debug | Start_Ctrl、Trigger、Capture、AXI Master；支持训练卡死、CRC error、BER 异常、lane_status 异常定位。 |

## Verification Agent Checklist

| 层级 | 必测对象 | 关键覆盖点 |
|---|---|---|
| 协议层 | AXI Adapter | `CN=1..5`，Padding `CN=0`，USER 4/8/12/16，跨 Packet，宽 AXI 转 128 bit。 |
| 协议层 | HAI | 5 个 70 bit 包映射到 2 个 180 bit Payload，10 bit Tail，FEC 注入。 |
| 协议层 | 自定义透传 | 上层 CRC/FEC/retry 是否存在，透传错误责任边界，profile 一致性。 |
| 数据链路 | Flit formatter | Header `Type/ACK/Len/Rsv`，Tail `CHK/Rsv`，4 档 Payload，NULL/LPW/ARQ。 |
| 数据链路 | CRC/ECC | CRC9 `0x119`、全 1 seed、ECC10 单 bit 纠错/双 bit 检错、两端配置不一致。 |
| 数据链路 | ARQ | Request/ACK/Done，Pointer，错误丢弃，`ARQ_TIMEOUT <= 500 ns`，`ARQ_MAX_NUM <= 3`。 |
| 数据链路 | 低功耗 | U0/U1/U2，进入/退出时延，全/半/四分之一带宽，未用 Lane 进 U2，退出后重训。 |
| PHY | Training | 全训练/简化训练，PRBS10，用户 pattern，3 bit vld 中 2 bit 有效，8 个链路时钟 skew。 |
| PHY | repair/scramble | 2D 可选 repair，2.5D 必选 repair，1/2 备用 IO，双方向 shift，PRBS10 9 档频率。 |
| 电气抽象 | source synchronous | SDR/DDR，随路时钟相位，60 ps Lane clock skew，jitter/skew，眼图，电源噪声。 |
| Sideband | 串口/并口 | 16 bit 报文，type/opcode/lid/dp，500 MHz，8 周期间隔，并口 REQ/ACK，U2/retrain。 |
| CPIF | LINK-PHY | ResetN、TX/RX data、TX/RX control、EventReq/Cmd/Ack/Status、EventClk 保活、RXEvent 发起。 |
| 流控 | Credit | Packet/Flit Credit、send/return 同拍、underflow/overflow、credit_en、buffer 满反压传播。 |
| 顶层 | Clock/Reset/Power | CDC，异步复位同步释放，ICG latency/gating check，max/min delay，data skew，isolation。 |
| Debug/DFT | Trigger/Capture | 训练卡死、CRC error、BER 超阈值、lane_status 异常，前后窗口，AXI DMA，Scan/MBIST/Loopback。 |

## Requirements Extraction Template

当需要从本文抽取需求时，Agent 可使用以下格式。不要把 `讲义实现建议` 写成 `shall`，除非用户明确要求作为项目 profile。

```markdown
- REQ-HIPI-XXX
  Statement: "The implementation shall ..."
  Source: "P2/P3/P4/P5 or L1/L2; include section/page if available from source note"
  Normativity: normative | optional | recommended | implementation-profile | open
  Rationale: "Why this matters for interoperability / correctness / debug"
  Verification: "simulation | assertion | formal | STA | CDC | SI/PI | inspection"
  Notes: "Configuration assumptions, profile dependencies, unresolved ambiguity"
```

推荐 normativity 映射：

| 词 / 来源 | 写需求时的处理 |
|---|---|
| P1-P5 明确规定 | 可写 `shall` 或 `must`，但仍需具体条款。 |
| P1-P5 推荐 / 宜 / 可选 | 写 `should` 或 `may`，并标出 profile 选择。 |
| L1/L2 工程建议 | 写 `implementation-profile`，除非项目明确采纳。 |
| 外部生态资料 | 写 `background` 或 `comparison`，不得直接形成 HIPI 需求。 |
| 冲突或未明确 | 写 `open`，列出需要 PDF/标准解释/项目 profile 确认的问题。 |

## Agent 推理流程

### 回答协议字段问题

1. 判断字段属于 Packet、Flit、PAIF、CPIF、sideband、bumpmap 还是工程 profile。
2. 若字段属于 Packet，优先查 P2；若属于 Flit/ARQ/PAIF/功耗，优先查 P3；若属于 Lane/sideband/CPIF/电气/bumpmap，优先查 P4/P5。
3. 若用户问 `Credit`、`UDI`、`Loopback`、`Debug`、`PI/DCDL`、`PAM3`，默认回答为讲义实现建议或扩展，除非用户给出项目 profile。
4. 若存在 2D/2.5D 差异，必须先问或假设封装 profile，并把假设写明。

### 回答 RTL 设计问题

优先组织为：

```text
业务入口 -> 协议适配 -> Packet buffer/Credit -> PAIF
  -> Flit formatter -> CRC/ECC -> ARQ/retry -> link state/LPW -> CPIF
  -> Logic PHY TX/RX -> sideband/training -> EPHY/Lane
  -> Debug/DFT/CDC/STA support
```

必须同时列出：

- 时钟域和 CDC。
- 复位释放策略。
- 反压/ready/Credit 传播链。
- 配置一致性检查。
- 错误恢复和重训路径。
- Debug 可观测点。
- 验证覆盖点。

### 回答 bring-up / debug 问题

按层定位：

| 症状 | 优先检查 |
|---|---|
| Packet 解不开 | CN 映射、USER 位宽、Padding、Packet 跨界、AXI 宽度拆分。 |
| CRC/ECC 错误 | Flit Tail、CRC seed、多项式、ECC mode、配置一致性、Lane reorder、PRBS/deskew。 |
| ARQ 无法恢复 | Pointer、ARQ buffer 深度、错误丢弃模式、timeout、ARQ_TX_NUM/DET_NUM、Done pointer。 |
| 训练卡死 | sideband opcode、RXREADY、Offset/Vref/deskew/CDA/reorder/datacheck、ERROR 路径、timeout。 |
| 低功耗退出失败 | LPW Flit、PAIF low-power、CPIF TXLPC/RXReady、sideband U2 opcode、EventClk 保活。 |
| 高温/SS 角失败 | LPHY/EPHY timing、generated clock、max/min delay、data skew、ICG latency、SDF。 |
| 偶发 lane 错位 | Lane reverse、swap_table、repair_map、deskew vld、8 cycle skew、bumpmap 编号方向。 |

## 常用检索锚点

Agent 在本地 vault 或代码库搜索时可使用这些关键词：

```text
HIPI GB/T 46280 P1 P2 P3 P4 P5
PAIF TXready rxready lp_sw_cmd lp_sw_req
CPIF EventCmd EventStatus TXEventClk RXEventClk TXLPC
Flit Header Tail CRC9 ECC10 ARQ Request ACK Done Pointer
LPW Flit U0 U1 U2 bandwidth mode
CN VC Packet AXI AW AR WDATA RDATA WRSP USER width
HAI 70 bit 180 bit Payload 10 bit Tail
PRBS10 x^10 x^7 1 deskew CDA reorder datacheck
sideband opcode lid dp RXREADY retrain U2 SBC_SYNC_IND
2D 2.5D bumpmap Lane macro repair TXLP RXLP LPC
Credit packet credit flit credit backpressure
LPHY EPHY Offset Vref PI DCDL DATA_READY ERROR
ICG latency generated clock max delay min delay data skew
D2D Debug Trigger Capture AXI Master Loopback
```

## Caveats / Open Items

- 本文用于 Agent 学习和本地参考，不替代正式 PDF 标准。合规、专利、认证、采购和对外发布必须回查正式标准文本。
- P2 未展开 CHI/ACE Packet 格式，尽管 P1/P2 缩略语和场景中提到相关协议生态。
- 自定义协议透传路径的可靠性责任必须由上层或项目 profile 定义，不能默认套用 AXI 路径。
- 2D 数据 IO 数存在 P1 架构范围、P4 主表和 P4 附录 profile 的层级差异，设计引用时必须指定 profile。
- 2D sideband repair 在 P4 中存在需要 profile 锁定的表述差异。
- Credit、UDI、Loopback、PI/DCDL、PAM3、具体 PAIF 768 bit profile 和 D2D Debug 细节来自讲义实现资料，除非项目采纳，不作为 GB/T 46280 必选项。
- PDF 的 `credit_ret/credit_init`、初始化/训练耗时、BER、覆盖率、频率、电压、Debug buffer/outstanding 和 timing closure 数字均是课程 profile 或案例，不是本项目已验证参数。
- Logic PHY PRBS/Data Check 与 Data Link CRC/ECC 必须保持分层，数字 Debug capture 不构成模拟 eye/BER 合规证据。
- 3D PHY 和芯粒测试系列目前是标准计划/watchlist；发布前不得写入当前 compliance claim。
- UCIe、BoW、AIB、CXL、HBM 等外部生态只能用于定位和比较，不证明 HIPI 与其兼容。

## 最小可回答摘要

如果 Agent 只允许读取极短上下文，可保留以下摘要：

```text
HIPI/GB/T 46280 是封装内 chiplet 点对点互联标准族，P1 总则，P2 协议层，P3 数据链路层，P4 2D PHY，P5 2.5D PHY。协议层把 AXI/HAI/自定义业务变为 Packet；AXI Packet 为 256 bit，CN=0 Padding，CN=1 AW，2 AR，3 WDATA，4 RDATA，5 WRSP。数据链路层以 Flit 为基本单元：Header 5 bit，Payload 16/32/48/60 Byte，Tail 11 bit；支持 NULL/LPW/ARQ 控制 Flit、CRC9 多项式 0x119、ECC10、可选 ARQ，ARQ_TIMEOUT <= 500 ns，ARQ_MAX_NUM <= 3。PAIF ready 语义反常：ready=1 表示反压。PHY 分 Logic PHY 和 Electrical PHY；Logic PHY 做数据分发、repair、PRBS10、多步骤训练；P4/P5 当前编码为 NRZ，不是 PAM3。2D bump pitch 130-180 um，2.5D 40-80 um；2D repair 可选，2.5D repair 应支持。Sideband 是低速控制通道，串行 16 bit packet，500 MHz，type/opcode/lid/dp；2.5D 还支持并行 REQ/ACK。CPIF 是 LINK-PHY 接口，含 TX/RX Data、Control、Event，EventClk 在数据时钟关闭时仍需活动。L1 的 Credit、UDI、Loopback、PI/DCDL、D2D Debug 和 768 bit PAIF 是工程实现建议，不能默认当作标准强制项。
```
