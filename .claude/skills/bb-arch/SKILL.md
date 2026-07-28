---
name: bb-arch
description: "从粗略 idea 设计芯片或功能模块架构，输出专业架构文档到 arch_spec 目录。Trigger: 芯片架构设计, IC架构, 电路模块设计, 硬件架构. Generate IC/Chip architecture specification from rough ideas."
user-invocable: true
adaptive: true
self-evolving: true
version: "1.0.0"
arguments:
  - name: idea_dir
    description: "包含 idea 文件的目录路径（markdown 或 drawio 文件）"
    required: true
  - name: project_dir
    description: "项目目录路径，默认自动检测"
    required: false
  - name: scope
    description: "设计范围：chip（整个芯片）或 block（单个IP模块）"
    required: false
    default: "chip"
  - name: auto_approve
    description: "跳过用户批准点，自动继续"
    required: false
    default: "false"
  - name: finetune
    description: "启用详细调试输出模式"
    required: false
    default: "false"
  - name: update
    description: "更新模式：auto（自动检测变更）| full（强制归档+全量重建）| patch（强制就地更新，不归档）"
    required: false
    default: "auto"
handoffs:
  - target: bb-spec-review
    condition: "Architecture spec completed"
    session_note: "建议在新会话中执行对抗性 spec-review"
    transfer_files:
      - "{{OUTPUT_DIR}}/*.md"
evolution:
  enabled: true
  trigger: on_failure
  max_attempts: 3
---

<DEFAULTS>
output_dir: ./arch_spec
scope: chip
language: zh-CN
finetune: false
auto_approve: false
update: auto
</DEFAULTS>

# bb-arch — 芯片架构设计生成器

从粗略 idea 设计芯片或 IP 模块的架构规范文档。

## 职责

**Tool-agnostic** — 本 skill 与开源 Babel harness 共享同一规格：从 PRD + idea 文本生成架构 markdown，不调用任何 EDA 工具。Cadence harness 与 OSS harness 的 arch_spec 产物完全一致（同一套模板与 REQ_ID 分解规则），下游 `bb-mas` 消费方式相同。Cadence 专属差异仅在架构假设的落地工具链（CDC 由 JasperGold 验、综合由 Genus、PD 由 Innovus），这些在 arch_spec 阶段体现为"目标工具/流程"标注，不影响生成逻辑；ASAP7 PDK 假设两套 harness 一致。

- 调用者：`bba-architect`、用户显式 `/bb-arch`
- 下游：`bb-mas`（arch_spec → MAS）、`bb-spec-review`（对抗评审）
- 输入依赖：`bb-prd` 产出的 `PRD.md`（设计根目录，PRD 先行铁律）

> **Canonical path 契约（ARCH-H0 对齐）**：输入 = `designs/<name>/PRD.md`（设计根目录，**不是** `prd/PRD.md`）；输出 = `designs/<name>/arch_spec/`（**不是** `spec_arch/`）。下游 `bb-mas` 从 `arch_spec/` 读取。历史的 `prd/` + `spec_arch/` 布局已废止；本文档全篇以 canonical 为准。

## Self-Adaptive 基础设施（OPTIONAL）

开源 harness 的 `adaptive_init.py`（初始化 `.skills_local/bb-arch/`、收集 project_context、解析路径）在本 harness 中**可选**：

- **若可用**：`$BB_CAD_PYTHON .claude/scripts/adaptive/adaptive_init.py --skill bb-arch --project-dir <PROJECT_DIR>`，成功标志为 `.skills_local/bb-arch/{local,project_context,paths}.json` 存在。
- **若不可用（本 harness 默认）**：agent 直接据下方 Global Paths 解析路径、读 `PRD.md` + `idea_dir/`，按本文档 Phase 流程与模板产出 arch_spec markdown。本 SKILL.md 自包含，足以让 agent 在无 `adaptive_init.py` 时完成生成。

## Pipeline Position

```
PRD.md ──→ [bb-arch] ──→ arch_spec/ ──→ bb-mas ──→ mas/ ──→ bb-spec-review
                            OUTPUT_DIR
```

## 铁律（违反即停止）

> 以下规则不受 auto_approve 影响，任何模式下均不得绕过。

1. **PRD 先行铁律**：无 `PRD.md` 或 `IP_PRD.md`（设计根目录）→ 拒绝执行，架构设计必须有 PRD 作为约束边界
2. **CDC 完整铁律**：时钟域边界未定义同步策略 → Phase 4 不通过；留白 CDC 方案等同于硅片缺陷
3. **电源域边界铁律**：跨域信号缺少 isolation cell 定义 → Phase 5 不通过
4. **DFT 早期铁律**：DFT 策略必须在 Phase 8 完成，禁止推迟到 RTL 阶段
5. **范围锁定铁律**：PRD 未明确提及的功能不纳入架构设计，即使技术上可行

## Global Paths

```
PROJECT_DIR       = {{ project_dir 或 auto-detect }}   (= designs/<name>)
INPUT_DIR         = {{ idea_dir 参数 }}
PRD_DOC           = {{ PROJECT_DIR }}/PRD.md             (canonical PRD 输入 — 设计根目录)
OUTPUT_DIR        = {{ PROJECT_DIR }}/arch_spec
TEMPLATE_DIR      = ~/.claude/skills/bb-arch/templates   (shared with open-source Babel harness)
KNOWLEDGE_DIR     = ~/.claude/skills/bb-arch/knowledge   (shared)
LOG_DIR           = {{ OUTPUT_DIR }}/.logs
```

> 历史 `OUTPUT_DIR = spec_arch` 与输入 `prd/PRD.md` 均已废止。REQ_ID 分配与 traceability 由 architect 阶段的 REQ_ID 规则内联完成（见 Phase 10），不依赖项目侧 `scripts/*.py` + `uv`。

## 输入

- `PRD.md`（或 `IP_PRD.md`，设计根目录）— **必需**（PRD 先行铁律）
- `INPUT_DIR/*.md`：idea 文本描述
- `INPUT_DIR/*.drawio`：架构草图（可选）

## 输出目录结构

### scope=chip

```
arch_spec/
├── chip_overview.md           # 芯片概述与特性表
├── block_diagram.md           # 系统框图（Mermaid）
├── clock_reset_spec.md        # 时钟复位架构
├── memory_map.md              # 存储架构与地址映射
├── power_spec.md              # 电源架构
├── io_pinout.md               # IO 与引脚定义
├── security_spec.md           # 安全架构（可选）
├── dft_spec.md                # 可测试性设计
├── verification_plan.md       # 验证策略
├── ip_blocks/                 # 各 IP 模块详细设计
│   ├── cpu_core.md
│   └── ...
└── design_notes.md            # 设计说明与约束（含 ADR）
```

### scope=block

```
arch_spec/
├── block_overview.md
├── theory_of_operation.md
├── block_diagram.md
├── interface_spec.md
├── register_map.md
├── design_details.md
├── programmer_guide.md
└── verification_checklist.md
```

## Input Args

即 frontmatter `arguments`：`idea_dir`（必填）、`project_dir`、`scope`、`auto_approve`、`finetune`、`update`。

## Output Contract

| field | 值 |
|-------|----|
| `OUTPUT_DIR` | `{{ PROJECT_DIR }}/arch_spec` |
| `chip_overview` / `block_overview` | 存在且非空 |
| `clock_reset_spec` | 所有时钟域含频率 + CDC 同步策略 |
| `power_spec` | 所有电源域边界含 isolation cell 声明 |
| `dft_spec` | Scan coverage target ≥ 95% 已声明 |
| `ip_blocks/*` | 每个含完整接口信号表（无 TBD）|
| `traceability` | `arch_spec/requirements_matrix.arch.csv` |

## 执行流程（生成任务）

> 这是 LLM 生成任务：agent 读 PRD + idea，按下列 Phase 顺序产出 arch_spec markdown。

### 增量更新机制（update=auto 时）

输入 sha256 写入 `{{ OUTPUT_DIR }}/.archive/input_snapshot.json`。PRD 协议列表 / 模块组成 / scope / 章节数 / 字符数 ±30% 任一变更 → MAJOR（归档 + 全量重建）；其他 → MINOR。

### Phase 0: 输入解析

读 `PRD.md`（设计根目录）+ `idea_dir/*.md`（+ 可选 `.drawio`），确定 scope=chip/block，暂存 `parsed_requirements.json`。

### Phase 1: 需求澄清

auto_approve=true 时据文档推断；否则澄清应用场景、性能指标、技术节点、安全等级、外设接口。

### Phase 2: 竞品/基准调研（**local-only 检索**）

> **检索策略铁律（ARCH-H0）**：core flow 是 **local-only**。本阶段只使用 `bb-search-knowledge`（统一本地检索）+ 模型领域知识。**禁止** 并行 Agent / GitHub / WebSearch 出现在 core flow —— 与 harness local-only 知识治理（`.claude/references/knowledge_source_policy.md`）及 architect 工具集（无 Agent/Bash）冲突。

用 `bb-search-knowledge --category design-patterns|physical-design|pdk|tools` 检索类似设计与架构 pattern → `arch_spec/research_report.md`（可选）。本地无命中 → 标注"⚠️ 竞品调研受限（local knowledge 未覆盖）"并继续，不阻塞；不降级到外部 CLI。

### Phase 3: 系统概述设计

据 scope 套 `templates/chip_arch_template.md` 或 `templates/ip_block_template.md`：芯片概述（功能特性表）、Mermaid 系统框图、模块划分与编号（M00X）→ `chip_overview.md` + `block_diagram.md`。

### Phase 4: 时钟与复位架构

加载 `knowledge/clock_reset_design.md`：时钟源、时钟域划分与 CDC 处理、频率规划、复位策略（同步/异步、全局/局部）、上电序列 → `clock_reset_spec.md`。

**验收**：所有时钟域含频率 + CDC 策略；复位源列举完整。

> Cadence delta：CDC 同步策略在后续 `bb-check-cdc` 由 JasperGold CDC 验证，故此处必须明确每个跨域信号的同步器类型（2ff-sync 等）。

### Phase 5: 电源架构

加载 `knowledge/power_design.md`：电源域（Always-on/Main/IO）、电压定义、功耗估算、低功耗策略（clock/power gating、sleep）、电源管理模块 → `power_spec.md`。

**验收**：电源域边界清晰；各域功耗预算已估；跨域信号含 isolation cell。

### Phase 6: 存储与 IO 架构

存储类型（ROM/SRAM/Flash/OTP/RegFile）、Memory Map 地址分配、存储控制器要点、IO 引脚（Fixed/Muxed）、外设接口规格 → `memory_map.md` + `io_pinout.md`。

### Phase 7: 安全架构（可选）

Secure Boot、Crypto IP 选型（AES/SHA/RNG/Key Manager）、Lifecycle Management、Access Control、Physical Security → `security_spec.md`。

### Phase 8: DFT 策略

加载 `knowledge/dft_strategy.md`：Scan Chain（插入策略、覆盖率目标）、BIST（MBIST/LBIST）、JTAG/Debug 接口、ATPG 要求、Test Mode → `dft_spec.md`。

**验收**：Scan coverage target ≥ 95%；Memory BIST 策略已定义；Debug 接口已指定。

### Phase 9: IP 模块详细设计（scope=chip）

对每个主要 IP 模块用 IP Block 模板：Theory of Operation、Block Diagram、Interface Spec（信号列表+时序图）、Register Map、Design Details（数据通路+状态机）、Programmer's Guide → `ip_blocks/*.md`。

### Phase 10: REQ_ID 分解

将 PRD `REQ-SYS-##` / `REQ-ARCH-##` / `REQ-NFR-##` 分解到模块级 `REQ-M##-F##`。**inline 分配规则**（无项目侧脚本、无 `uv` 依赖）：

- 每个模块按其模块号 `M##` + 功能序号 `F##` 生成 ID，如 `REQ-M01-F01`；序号在模块内单调递增，禁止复用、禁止一对多。
- 追溯：在 `arch_spec/requirements_matrix.arch.csv` 记录 `REQ_ID, PRD_Ref, ARCH_Ref, Module, Status` 列；每条模块级 REQ 必须回链到至少一条 PRD REQ。
- 唯一性由 Phase 13 完成前的 inline 检查保证（排序去重，发现重复/断链即停止）。

> ARCH-H1 之后，REQ_ID 分配与唯一性校验将由 architecture deterministic spine（`architecture_authority.py`）接管为机器可判检查；当前阶段 agent 按上述规则 inline 完成。

### Phase 11: 验证策略

加载 `knowledge/verification_strategy.md`：验证层次（Unit/Integration/System/Silicon）、方法（Sim/Formal/Emulation/FPGA）、Coverage 目标、Testbench 架构、关键场景 → `verification_plan.md`。

### Phase 12: 架构自检（**非跨文档 spec-review**）

> **注意（ARCH-H0）**：`bb-spec-review` 是 **MAS 完成后** 由 `bba-architect` 统一调用的跨 PRD/ARCH/MAS 对抗评审 —— 它要求 `mas/` 已存在。在 arch 阶段调用它、并把 `mas_dir` 指向 `arch_spec/` 语义不成立（历史缺陷，已移除）。arch 阶段只做 **架构内部自检**。

据下方维度表逐项自检 arch_spec：CDC 完整性、功耗预算合理性、地址冲突、DFT 可达性、接口一致性、状态机完整性。发现 CRITICAL/HIGH → 就地修正后重检。

> **迭代策略（ARCH-H0 统一）**：**不做无人值守自动多轮修复**。每轮自检发现问题 → 修正 → 若需再评审，**暂停并请示用户**（对齐 `spec_review_iteration_policy` memory 与 `bb-spec-review` 的 pause-and-ask）。历史的"最多 5 次自动修复迭代"已废止（它与 architect agent 的 `max_fix_iter=3` 及 `bb-spec-review` 的策略冲突）。

### Phase 13: 总结与交付

生成 `design_notes.md`（含 ADR），inline 校验 traceability CSV 完整性（排序去重检查 REQ_ID 唯一性 + PRD 回链无断链，见 Phase 10），更新 manifest。

## 设计原则

1. **时钟域隔离**：每个时钟域边界有明确 CDC 策略
2. **复位完整性**：所有寄存器有复位值定义
3. **电源域边界**：跨电源域信号需 isolation cell
4. **DFT 优先**：设计初期规划测试结构
5. **安全纵深**：硬件 + 固件 + 软件多层防护

模块编号便于引用（M00X）；信号命名规范（`clk_sys`/`rst_main_n`/`data_in[31:0]`）；表格优于文字；Mermaid 图代替手绘；寄存器地址对齐 4 字节。

## 常见借口（均无效）

| Agent 的借口 | 为什么错 |
|-------------|---------|
| "PRD 还没完成，但可以先做架构框架" | 无 PRD 的架构必然返工 |
| "CDC 问题可在 RTL 阶段再处理" | CDC bug 是 silicon 缺陷第一大来源 |
| "简单模块不需要 DFT 规划" | 没有 DFT 的模块在量产测试中必成瓶颈 |
| "电源域可先用单一统一域" | 单域无法支持低功耗模式，后期改造是架构级返工 |

## 降级策略

| 工具 / 资源缺失 | 降级方案 |
|---------------|---------|
| 本地知识未覆盖竞品/pattern | `bb-search-knowledge` 无命中 → 用模型领域知识继续，标注"⚠️ 竞品调研受限"；**不**降级到 WebSearch / GitHub / 外部 Agent（core flow local-only）|
| drawio 无法解析 | 要求用户提供文字描述，或从 `.md` 重建架构意图 |
| `knowledge/` 缺失 | 降级为模型领域知识，标注"⚠️ 未加载知识库：{文件名}"|
| `templates/` 缺失 | 据 Phase 章节结构内联渲染 |
| REQ_ID 需分配 | 按 Phase 10 inline 规则手工分配 `REQ-M##-F##`（按模块号 + 序号），无需项目侧脚本/`uv` |

## 最终验证实证（完成标准）

> 以下条件全部满足才可声明 bb-arch 完成，并移交 `bb-spec-review`。缺一不可。

- [ ] `arch_spec/` 中所有 Phase 产物文件均存在且非空
- [ ] `clock_reset_spec.md`：所有时钟域已定义频率 + CDC 同步策略
- [ ] `power_spec.md`：所有电源域边界已定义，含 isolation cell 声明
- [ ] 每个 IP block 文档有完整接口信号表（无 TBD 信号名）
- [ ] `dft_spec.md`：Scan coverage target ≥ 95% 已声明
- [ ] `design_notes.md`：包含全部开放问题和架构决策依据（ADR）
- [ ] 架构自检 **0 CRITICAL 且 0 HIGH**（strict predicate；历史的"仅无 CRITICAL"已废止）

**禁止在上述条件未满足时移交 bb-spec-review / bb-mas。**

## 资源索引

以下模板/知识库/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 Phase 流程即可执行（模板缺失时据 Phase 章节结构内联渲染）：

- `templates/chip_arch_template.md`、`templates/ip_block_template.md`
- `knowledge/clock_reset_design.md`、`knowledge/power_design.md`、`knowledge/dft_strategy.md`、`knowledge/verification_strategy.md`
- `references/ic-terminology.md`、`references/workflow-examples.md`

**项目级 Coding Style 参考**（RTL 设计阶段）：
- `wiki/codingstyle/systemverilog/systemverilog-style-guide.md`
- `wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md`
