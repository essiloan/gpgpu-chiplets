---
title: "HIPI Courseware Evidence and Gap Audit 2026-07-14"
type: review
status: reviewed
scope: "Babel/cadence_harness HIPI protocol knowledge"
source_links:
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf"
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2646756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, synthesis, physical-design]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/hipi"
  - "concept/protocol-stack"
  - "concept/source-provenance"
  - "status/design-relevant"
confidence: high
created: 2026-07-14
updated: 2026-07-14
---

# HIPI Courseware Evidence and Gap Audit 2026-07-14

## Audit Objective

本审计逐页检查用户提供的 `HIPI协议与实现.pdf`，并与 `wiki/protocols/chiplet` 现有知识进行对照。目标是回答三个问题：

1. 现有 wiki 是否遗漏会影响架构、RTL、验证、bring-up 或签核的关键信息。
2. PDF 中哪些内容可以作为 HIPI 工程参考，哪些只能视为课程示例或项目 profile。
3. 哪些表述存在内部矛盾、分层漂移或缺少正式标准依据，因而不得直接形成合规需求。

结论：基础协议字段覆盖已经较完整，但工程契约和证据治理存在实质缺口。缺口主要集中在 Controller 微架构、Logic PHY 数据路径与训练、顶层时钟复位电源/DFT、Debug 数据通路、逐页来源定位和冲突控制。

## Source Identity

| item | value |
|---|---|
| 文件 | `D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf` |
| SHA-256 | `521F85C7F0C5EDBAA52A189A532C7B09073804A60F3045F1F7934A3A34CFEC25` |
| 大小 | `5,454,983` bytes |
| PDF 物理页数 | 100 |
| 课件自述页数 | 99 |
| PDF 创建时间 | 2026-07-02 11:11:27 +08:00 |
| PDF Creator | Acrobat PDFMaker 26 PowerPoint 版 |
| 作者/版本字段 | 未提供 |

本文统一使用 PDF 阅读器的物理页码，例如 `PDF p.53`。课件页脚编号与物理页码并不总是一致，必要时同时写成 `PDF p.53, footer P51/99`。

该 PDF 没有可验证作者、发布机构、正式版本号和参考文献表，因此分类为 `internal-courseware`。它适合说明实现思路，不具备替代 GB/T 46280.1-.5-2025 正式文本的权威性。

## Authority Model

| tier | source | allowed use | prohibited use |
|---|---|---|---|
| A | GB/T 46280.1-.5-2025 正式标准及全国标准信息公共服务平台元数据 | 标准状态、分层范围、规范字段、合规边界 | 不可用课程页替代具体条款和表格 |
| B | `HIPI协议与实现.pdf` | Controller、Credit、Logic PHY、Debug、DFT、STA 的工程启发和候选 profile | 不得把示例宽度、时延、BER、覆盖率、频率或模块名写成标准 `shall` |
| C | `designs/gpgpu_chiplets/idea` 与 MAS/architecture notes | Phase A 项目决策、HIPI-only、内部 AXI、冻结 IP 边界 | 不得反向宣称为 HIPI 标准要求 |
| D | Arm/AMD/Intel/Cadence 等官方工程资料 | AXI、CDC/RDC、STA、DFT、工具证据方法 | 不得把其他生态的协议字段并入 HIPI |

规范性需求必须同时具备：标准部分、条款或表格定位、适用 profile 和验证方法。只有 PDF 页码而没有标准条款时，`normativity` 只能是 `implementation-profile`、`background` 或 `open`。

## Official Status Check

全国标准信息公共服务平台在 2026-07-14 显示：

| standard | status | release | effective | authority |
|---|---|---:|---:|---|
| GB/T 46280.1-2025 总则 | 现行、推荐性 | 2025-08-19 | 2026-03-01 | TC599 / 工业和信息化部（电子） |
| GB/T 46280.2-2025 协议层 | 现行、推荐性 | 2025-08-19 | 2026-03-01 | TC599 / 工业和信息化部（电子） |
| GB/T 46280.3-2025 数据链路层 | 现行、推荐性 | 2025-08-19 | 2026-03-01 | TC599 / 工业和信息化部（电子） |
| GB/T 46280.4-2025 2D PHY | 现行、推荐性 | 2025-08-19 | 2026-03-01 | TC599 / 工业和信息化部（电子） |
| GB/T 46280.5-2025 2.5D PHY | 现行、推荐性 | 2025-08-19 | 2026-03-01 | TC599 / 工业和信息化部（电子） |

标准平台还列出 `20262807-T-339` 3D PHY 第 6 部分正在起草，以及 `20260745-T-339` 互联接口兼容性测试、`20260746-T-339` DFT/连通性测试和 `20260747-T-339` 测试文件格式正在审查。它们是标准计划，不是 Phase A 当前可宣称满足的已发布要求。

## Page Coverage Matrix

| PDF physical pages | subject | previous wiki coverage | verified gap | disposition |
|---:|---|---|---|---|
| 1-14 | 标准定位、五层架构、场景和术语 | `hipi-protocol.md` 已覆盖 | 缺少 PDF 身份、官方状态复核和课程/标准分界 | 本审计补齐 |
| 15-23 | AXI、VC/CN、Packet、Flit、PAIF/CPIF | 主文档覆盖字段与格式 | 缺少可执行 parser/assembler 错误策略和 768-bit profile 边界 | 新增 Controller contract，扩充 PAIF/CPIF contract |
| 24-31 | 双层 Credit 和反压传播 | 主文档已有概念说明 | Credit 是否为标准接口存在课件自相矛盾；缺少 reset/reconcile/invariant | 新增 Controller contract，并标记为实现 profile |
| 32-45 | 模块化、ICG、STA、CDC、reset、UVM/SVA/SDF | 分散在 codingstyle/verification/physical-design | 课件数字和 UVM 方法与项目工具链不能直接继承 | 顶层集成 contract 只保留可验证工程原则 |
| 46-65 | Controller、AXI/UDI、Packet、Credit、Loopback | 主文档只有职责表 | 缺少模块边界、队列、顺序、错误原子性、计数器和负向验证 | 新增 Controller contract |
| 66-84 | Logic PHY TX/RX、PRBS、repair、calibration、training | 主文档覆盖概念和标准训练表 | 缺少可逆数据路径、寄存器提交、训练门槛、失败回退和分层纠偏 | 新增 Logic PHY contract，扩充 lifecycle contract |
| 85-91 | SoC、clock/reset/power/DFT | 主文档为简要清单 | 缺少顺序、keepalive、isolation、CDC/RDC/STA signoff artifacts | 新增 top integration contract |
| 92-96 | Start_Ctrl、Trigger、Capture、AXI Master、场景 | 原 Debug 文档只覆盖权限 | 缺少数据通路、CDC、环形缓存、DMA、overflow 和审计 | 扩充 Debug contract |
| 97-100 | 时序案例和展望 | 主文档引用部分公式 | 案例存在时序因果疑点；UCIe/PAM4 展望冲突 Phase A | 加入 claim-control ledger，不采纳为需求 |

## Critical Gap Findings

### G1 - Page-Level Provenance

原文档使用 `L1` 标签，但没有把关键实现主张定位到具体 PDF 页，后续 Agent 很难区分标准事实和课程推演。本轮为关键主张增加物理页码，并记录 SHA-256，防止同名 PDF 更新后静默漂移。

### G2 - Packet/Flit/Datapath Type Safety

PDF p.20 定义 16B 为 Flit Payload，完整 Flit 还包含 5-bit Header 和 11-bit Tail，总计 18B。PDF p.53 又把 `6 x 128 bit` 称为六个 16B Flit。两者只能在“PAIF/CPIF 内部并行 payload 面”解释下同时成立，不能把 768 bit 直接视为六个完整 wire-format Flit。

RTL、MAS 和文档必须分开命名：

```text
packet_bits          = 256
flit_payload_bits    = 128 / 256 / 384 / 480
flit_header_bits     = 5
flit_tail_bits       = 11
internal_parallel_w  = project profile, for example 768
```

### G3 - Credit Authority and Reset Semantics

PDF p.27-p.31、p.55-p.58 描述 Packet/Flit 双层 Credit；p.56 同时承认协议层 Credit 是自定义。现有标准摘要没有确认 P3 存在 PDF 所示的 `credit_ret/credit_init` 独立接口。因此：

- 双层 Credit 只能作为 Controller 实现 profile。
- PAIF 的规范反压语义和课程 Credit 扩展必须分开建模。
- 必须定义 reset epoch、初始 Credit 同步、underflow/overflow、return 丢失和 retrain 后重建，不能只写加减计数器。

### G4 - Controller Transaction Integrity

PDF p.47-p.65 说明了功能块，但没有完整定义 AXI AW/W 关联、ID/response 顺序、Packet assembler 原子提交、未知 CN、截断段、跨 Packet 残余、ARQ replay ownership 和 reset during outstanding。原 wiki 也缺少这些可执行契约。

### G5 - Logic PHY Transform Invertibility

PDF p.69-p.72 提供 TX/RX 流水线，但没有说明 lane map、bit swap、reversal 和 repair 配置何时原子生效。若通信中更新任一映射，接收端的逆变换不再成立。项目需要 active/shadow 配置、训练期提交和版本/摘要匹配。

### G6 - Training and Calibration Boundary

PDF p.79、p.82 给出约 10 ms 初始化和约 50 ms 全训练，p.73-p.74 给出 DAC/PI/DCDL 示例参数。这些是课程 profile，不是 GB/T 46280 的通用时限。数字 Controller 只应管理请求、完成、失败、迭代和 timeout；Offset/Vref/PI/DCDL 的模拟算法由 EPHY contract 定义。

### G7 - Top-Level Readiness Gates

原 wiki 没有把 POR、domain reset release、always-on sideband、PLL/clock stable、EPHY init、profile commit、training、link ready 和 traffic enable 串成完整 gate。缺失这一链条会导致 link-up 之前接受事务、门控 EventClk 或 reset 期间产生孤儿 response。

### G8 - Debug Data Governance

PDF p.92-p.95 给出四块 Debug 架构，但原文档主要讨论权限。实际还需要：多时钟采样协议、时间戳、触发原子性、环形缓存冻结、overflow policy、DMA 4 KiB boundary、outstanding 限额、敏感数据清零和 trace schema/version。

### G9 - Verification Evidence

PDF p.44 的 UVM/SVA/SDF 是通用课程建议，不是本项目工具决策。当前项目的动态验证主路径仍是 Verilator + C++；SVA、CDC/RDC、STA、formal 和 gate-level evidence 按阶段补齐。不得因为课件给出覆盖率目标就宣称已完成覆盖闭环。

### G10 - Standards Horizon

PDF 只覆盖 P1-P5。当前官方平台已经出现 3D PHY 和芯粒测试系列计划。它们应加入 watchlist，但在发布前不得用于 `compliant`、`certified` 或 Phase A 需求声明。

## Claim-Control Ledger

| PDF claim | page | assessment | project handling |
|---|---:|---|---|
| 课件 99 页 | 1 | PDF 实际 100 个物理页 | 引用物理页码并记录 footer 页码 |
| 协议层和链路层双层 Credit | 27-31, 55-58 | 工程模型；协议层 Credit 明确为自定义，链路 Credit 接口仍需标准条款复核 | `implementation-profile`, not normative |
| PAIF/CPIF 768 bit，3 Packet/6 Flit | 53 | 课程 profile；6 x 128 只能视为 payload slices，不能代表六个带 Header/Tail 的完整 Flit | MAS 显式区分 payload 和 framed Flit，未冻结前为 TBD |
| PAIF conventional `valid/ready` | 58 | 与现有 P3 摘要中的 `ready=1` 表示反压语义可能冲突 | wrapper 采用 `stop/backpressure` 内部命名并以正式条款复核 |
| LPHY Data Check 包含 CRC/ECC | 72, 75, 82 | 与数据链路层 CRC/ECC 所有权冲突 | LPHY 仅拥有 PRBS/pattern/BER；Flit CRC/ECC 留在 Link Layer |
| PAM3 mode、PAM3 decode | 72-79 | 课程扩展；当前 P4/P5 profile 为 NRZ | Phase A 禁用，寄存器不得暴露为已支持能力 |
| 初始化约 10 ms、全训练约 50 ms | 79, 82 | 示例时限，缺少 PVT/profile 条件 | 作为默认仿真参数候选，不作为合规上限 |
| BER `<1e-12` | 73, 82 | 课程目标，非当前项目已测数据 | 仅可写目标，必须有 BERT/仿真统计证据 |
| Debug 数字采样可绘制电气眼图 | 95 | 数字 RX capture 只能作为症状代理，不能替代 EPHY sampler/phase sweep 或示波器 | 不作为眼图合规证据 |
| SS/high-temperature hold 由组合逻辑过深导致，LVT 修复 | 98-99 | 时序因果不完整；慢角和更深数据路径通常不直接解释 hold 退化，LVT 还可能恶化 hold | 只保留为待复现实例，必须检查 path、clock skew、PVT、OCV 和 ECO 报告 |
| UVM 功能覆盖率、DFT 覆盖率、1 GHz slack | 44, 91, 99 | 课程 KPI 或案例结果，无本项目日志 | 不导入项目签核状态 |
| UCIe compatibility、PAM4 outlook | 100 | 展望，不是当前能力；与 HIPI-only Phase A 决策冲突 | reference-only，禁止生成 fallback 实现 |

## Accepted Additions

以下内容在保留来源等级后纳入 wiki：

- Controller 的模块边界、Packet parser/assembler 不变量、Credit 账本、reset/retrain 行为和验证矩阵。
- Logic PHY TX/RX 可逆流水线、lane mapping 原子提交、training FSM、calibration ownership 和 retrain policy。
- 顶层 clock/reset/power/DFT readiness gates、CDC/RDC/STA evidence contract。
- Debug Start_Ctrl/Trigger/Capture/AXI Master 数据流、安全、overflow、DMA 和 trace schema。
- PDF 身份、页码、官方标准状态和冲突台账。

## Explicitly Not Adopted

- 不新增 UCIe/CXL/PCIe/BoW/AIB fallback。
- 不把 PAM3/PAM4 标记为 Phase A 支持。
- 不把 768 bit、10 ms、50 ms、BER、DFT coverage 或 1 GHz timing 数字写成标准要求。
- 不把 LPHY PRBS/Data Check 与 Link Layer CRC/ECC 合并。
- 不把 UVM 设为项目动态验证主路径，也不引入 cocotb。
- 不宣称已通过 HIPI compliance、chiplet test、CDC/RDC、formal、synthesis、STA、SI/PI 或 silicon signoff。

## Resulting Knowledge Set

- `hipi-controller-packet-flit-credit-implementation-contract.md`
- `hipi-logic-phy-datapath-training-and-calibration-contract.md`
- `hipi-top-integration-clock-reset-power-dft-contract.md`
- `hipi-paif-cpif-adapter-boundary-contract.md`
- `hipi-link-lifecycle-training-error-recovery-contract.md`
- `hipi-security-debug-management-channel-contract.md`
- `hipi-protocol.md`

## Remaining Open Items

- 从授权的 GB/T 46280.2/.3 正式 PDF 核对 PAIF `ready` 极性、Credit 相关字段和 768-bit profile 的条款/表号。
- Phase A 必须冻结 2D 或 2.5D profile、Lane/macro、速率、repair、sideband、串并比和 PAIF/CPIF width。
- 需要可执行的 HIPI protocol checker、Packet/Flit golden model、training/sideband behavioral model 和 fault-injection regression。
- 需要 CDC/RDC、STA、synthesis、formal、SI/PI 和 package/bumpmap 证据后，才能提升成熟度或合规状态。
