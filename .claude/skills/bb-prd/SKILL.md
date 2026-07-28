---
name: bb-prd
description: "生成芯片/IP 产品需求文档（PRD），从市场需求和技术约束输出专业 PRD 规范。Generate Product Requirements Document for chip/IP design projects. Trigger: /bb-prd, PRD生成, 产品需求文档, 芯片立项, IP需求, chiplet specification"
user-invocable: true
self-adaptive: true
self-evolving: true
version: "1.0.0"
arguments:
  - name: input_dir
    description: "包含市场需求文档或 idea 文件的目录路径（markdown 格式）"
    required: true
  - name: project_dir
    description: "项目目录路径，默认自动检测"
    required: false
  - name: scope
    description: "设计范围：chip（芯片级/Chiplet）或 ip（IP模块级）"
    required: false
    default: "chip"
  - name: auto_approve
    description: "跳过用户批准点，自动生成所有章节"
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
  - target: bb-arch
    condition: "PRD document completed and approved"
    session_note: "PRD 完成后可进入架构设计阶段，调用 bb-arch"
    transfer_files:
      - "{{PROJECT_DIR}}/PRD.md"
evolution:
  enabled: true
  trigger: on_failure
  max_attempts: 3
  protected_zones:
    - frontmatter.name
    - frontmatter.description
    - HARD-GATE section
    - Self-Adaptive 初始化 section
  depth_policy:
    conservative: auto
    local: auto
    system: confirm
  data_sources:
    - execution_log
    - evolution_history
    - failed_paths
---

<DEFAULTS>
output_dir: .          # canonical: PRD.md lives at designs/<name>/PRD.md (repo root of the design), NOT under a prd/ subdir
scope: chip
language: zh-CN
finetune: false
auto_approve: false
update: auto
</DEFAULTS>

# bb-prd — 芯片/IP 产品需求文档生成器

从市场需求和技术约束生成专业的 PRD（Product Requirements Document），为后续架构设计提供规范输入。

## 职责

**Tool-agnostic** — 本 skill 与开源 Babel harness 共享同一规格：从市场需求/idea 文本生成 PRD markdown，不调用任何 EDA 工具。Cadence harness 与 OSS harness 的 PRD 产物完全一致（同一套模板与 REQ_ID 规范），下游 `bb-arch` 消费方式相同。Cadence 专属差异仅在 PRD 的 PDK/工艺假设（本 harness 默认 ASAP7 7nm，与 OSS 一致），以及后续综合/PD 阶段会落到 Genus/Innovus — 这些在 PRD 阶段仅作为"目标工艺"字段出现，不影响 PRD 生成逻辑。

- 调用者：`bba-architect`、用户显式 `/bb-prd`
- 下游：`bb-arch`（PRD → 架构规范）
- 输出消费方：`bb-arch` 读 `PRD.md`（设计根目录，canonical）作约束边界

> **Canonical path 契约（ARCH-H0 对齐）**：本 skill 的主文档产物是 `designs/<name>/PRD.md`（设计根目录，**不是** `prd/PRD.md` 子目录）。可选附录（market/competitor/cost/timeline/traceability）落 `designs/<name>/prd_aux/`。下游 `bb-arch`、`bb-mas`、`bb-spec-review` 与 `bba-architect` agent 均以此为准；历史的 `prd/PRD.md` 布局已废止。

## Self-Adaptive 基础设施（OPTIONAL）

开源 harness 的 `adaptive_init.py`（初始化 `.skills_local/bb-prd/`、收集 project_context、解析路径）在本 harness 中**可选**：

- **若可用**：`$BB_CAD_PYTHON .claude/scripts/adaptive/adaptive_init.py --skill bb-prd --project-dir <PROJECT_DIR>`，成功标志为 `.skills_local/bb-prd/{local,project_context,paths}.json` 存在。
- **若不可用（本 harness 默认）**：agent 直接据下方 Global Paths 解析路径、读 `input_dir/*.md`，按本文档 Phase 流程与模板产出 PRD markdown。本 SKILL.md 自包含，足以让 agent 在无 `adaptive_init.py` 时完成生成。

铁律与完成标准不受 adaptive 基础设施是否存在的影响。

## Pipeline Position

```
市场需求/idea ──→ [bb-prd] ──→ PRD.md ──→ bb-arch ──→ arch_spec/ ──→ bb-mas ──→ mas/
                     (设计根目录)
```

PRD 是芯片设计流程的第一个正式文档，定义产品目标、功能需求、性能指标、成本约束。

## 铁律（违反即停止）

> 以下规则不受 auto_approve 影响，任何模式下均不得绕过。

1. **输入先行铁律**：`INPUT_DIR` 无有效 `.md` 文件 → 拒绝执行，提示用户提供需求文档
2. **SMART 铁律**：需求含"大约/适当/较好/尽量"等模糊词 → 停止，要求澄清为可量化指标
3. **Margin 铁律**：Power/Area budget 未预留 ≥10% margin → 不输出 PRD（PVT corner + IR drop + aging 通常消耗 15%+；ASAP7 @0.7V 的 Voltus IR 分析会进一步吃掉余量）
4. **REQ ID 铁律**：需求 ID 重复或缺失 → 不进入 Phase 14 对抗评审
5. **追溯完整铁律**：每条 REQ 无后续文档追溯列 → 不声明 PRD 完成

## Global Paths

```
PROJECT_DIR       = {{ project_dir 参数 或 auto-detect }}   (= designs/<name>)
INPUT_DIR         = {{ input_dir 参数 }}
MAIN_DOC          = {{ PROJECT_DIR }}/PRD.md                 (canonical 主文档 — 设计根目录)
AUX_DIR           = {{ PROJECT_DIR }}/prd_aux                (可选附录：market/competitor/cost/timeline/RTM)
TEMPLATE_DIR      = ~/.claude/skills/bb-prd/templates   (shared with open-source Babel harness)
REFERENCE_DIR     = ~/.claude/skills/bb-prd/references  (shared)
LOG_DIR           = {{ AUX_DIR }}/.logs
```

> 历史 `OUTPUT_DIR = {{PROJECT_DIR}}/prd` 已废止。主 PRD 落设计根目录 `PRD.md`；只有可选附录落 `prd_aux/`。

## 设计范围分类

| Scope | 适用场景 | 文档重点 |
|-------|---------|---------|
| **chip** | Chiplet、SoC、ASIC | 系统级需求、Chiplet 组合、D2D 互连 |
| **ip** | IP 模块（CPU、Memory、Interconnect）| IP 级功能、接口规范、集成要求 |

## 输入

- `INPUT_DIR/*.md`：市场需求文档、产品定义、技术备忘录、初步 idea 描述
  - 市场分析报告（目标市场、竞争分析）
  - 技术可行性分析（性能目标、成本预算）
  - 初步 idea 描述（功能构想、应用场景）

## 输出目录结构

### scope=chip

```
designs/<name>/
├── PRD.md                    # 主 PRD 文档（canonical — 设计根目录）
└── prd_aux/                  # 可选附录（不是 canonical 主文档）
    ├── market_analysis.md        # 市场分析附录（可选）
    ├── competitor_matrix.md      # 竞品对比矩阵（可选）
    ├── cost_model.md             # 成本模型（可选）
    ├── timeline.md               # 项目时间线
    ├── traceability_matrix.md    # 需求追溯矩阵
    └── .logs/                    # 执行日志
```

### scope=ip

```
designs/<name>/
├── IP_PRD.md                 # IP 级 PRD 主文档（canonical — 设计根目录）
└── prd_aux/
    ├── interface_requirements.md # 接口需求详解
    ├── integration_spec.md       # 集成规范
    ├── verification_requirements.md # 验证需求
    └── .logs/
```

## Input Args

即 frontmatter `arguments`：`input_dir`（必填）、`project_dir`、`scope`、`auto_approve`、`finetune`、`update`。

## Output Contract

| field | 值 |
|-------|----|
| `main_doc` | `PRD.md`（scope=chip）或 `IP_PRD.md`（scope=ip）— 设计根目录 |
| `aux_dir` | `{{ PROJECT_DIR }}/prd_aux`（可选附录）|
| `traceability` | `prd_aux/traceability_matrix.md` |
| `sections_complete` | bool（所有章节非空，无 TODO 占位）|
| `req_ids_unique` | bool |
| `margins_ok` | bool（Power/Area budget margin ≥ 10%）|

## 执行流程（生成任务）

> 这是 LLM 生成任务：agent 读 idea/市场输入，按下列 Phase 顺序产出 PRD markdown。Phase 间无需用户确认（除非 auto_approve=false 的澄清点）。

### 增量更新机制（update=auto 时）

每次成功完成后，将输入文件 sha256 写入 `{{ AUX_DIR }}/.archive/input_snapshot.json`。下次执行前比对：design_name / protocols / target_pdk / target_freq_mhz ±20% / scope 任一变更 → MAJOR（归档 + 全量重建）；其他 → MINOR（就地更新受影响 Phase）。

### Phase 0: 输入解析

读 `INPUT_DIR/*.md`，分类为市场需求 / 技术需求 / 约束条件，暂存为 `parsed_requirements.json`。

### Phase 1: 需求澄清

auto_approve=true 时据文档推断；否则用 AskUserQuestion 澄清：产品定位、性能目标、技术节点、成本预算、时间约束、安全等级。

### Phase 2: 市场与竞品调研（**local-only 检索**）

> **检索策略铁律（ARCH-H0）**：core flow 是 **local-only**。本阶段只使用 `bb-search-knowledge`（统一本地检索 wiki/references/PDF cache）+ 模型领域知识。**禁止** WebSearch / GitHub / `uv run parallel-search` / 并行 Agent 网络检索出现在 core flow —— 这些与 harness 的 local-only 知识治理（`.claude/references/knowledge_source_policy.md`）和 architect 的工具集（无 Agent/Bash）冲突。

用 `bb-search-knowledge --category design-patterns`（或 agent 领域知识）总结市场规模、竞品矩阵、Chiplet/封装/内存技术趋势 → `prd_aux/market_analysis.md`（可选）。本地无命中时标注"⚠️ 竞品分析待补充（local knowledge 未覆盖）"，不阻塞。可选的外部检索必须由用户显式启用的独立 retrieval worker 承担，不进 core flow。

### Phase 3: Executive Summary

据 scope 套 `templates/chip_prd_template.md` 或 `templates/ip_prd_template.md`，填产品定位、目标市场、关键差异化 → `PRD.md §1`。

### Phase 4: Use Cases & User Stories

定义 UC-01..UC-N，关联目标工作负载与定量 KPI → `PRD.md §2`。

### Phase 5: Functional Requirements

- scope=chip：REQ-COMPUTE-xxx / REQ-MEM-xxx / REQ-IO-xxx（含 D2D 互连 UCIe 带宽）
- scope=ip：REQ-FUNC-xxx / REQ-INTF-xxx（信号列表、协议 AXI/APB、时序规格）

→ `PRD.md §3`

### Phase 6: Non-Functional Requirements

REQ-PERF / REQ-PWR / REQ-THERM / REQ-COST / REQ-AREA / REQ-REL（min/typ/max 三值，无 TBD）→ `PRD.md §4`。

### Phase 7: Chiplet/IP 组成（仅 scope=chip）

加载 `references/chiplet-standards.md`：Die Inventory、Process Node 分配、D2D Interconnect（UCIe 规格）、Package（封装类型、bump pitch）→ `PRD.md §5-7`。

### Phase 8: 软件与生态需求

ISA、OS、Framework、Driver stack → `PRD.md §10`。

### Phase 9: 功能安全需求（可选，汽车/工业场景）

加载 `references/functional-safety.md`：ASIL 等级、Safety mechanisms（lockstep/ECC/DMR）、SPFM/LFM/PMHF 目标 → `PRD.md §11`。

### Phase 10: 安全需求（可选）

加载 `references/security-requirements.md`：Root-of-Trust、Secure Boot、Side-channel 防护、Supply-chain 威胁模型 → `PRD.md §12`。

### Phase 11: 标准合规与里程碑

Standards Compliance（UCIe/IEEE/JEDEC）、Milestones（PRR/Arch Sign-off/RTL Freeze/Tape-out）、Timeline → `PRD.md §13-14`。

### Phase 12: Quality Checklist 验证

```markdown
- [ ] 所有 REQ-xxx 有唯一 ID
- [ ] 每条需求符合 SMART
- [ ] 性能指标有 min/typ/max
- [ ] Chiplet/IP 需求分层清晰
- [ ] UCIe 合规等级明确
- [ ] Power budget ≤ TDP（含 ≥10% margin）
- [ ] Area budget ≤ target
- [ ] Variability 已标注（corner/temp/voltage）
```

→ `PRD.md §16`

### Phase 13: Traceability Matrix

生成 RTM，关联 REQ ID 与后续 ARCH/MAS/VPlan 文档列 → `prd_aux/traceability_matrix.md`：

```markdown
| REQ ID | ARCH Ref | MAS Ref | VPlan Ref |
|--------|----------|---------|-----------|
| REQ-COMPUTE-001 | §3.1 | M01-MAS | VP-COMP-01 |
```

### Phase 14: 对抗性评审

> **注意**：PRD 阶段的评审是 **PRD 内部质量自检**（用 Phase 12 内置 Checklist），**不是**跨 PRD/ARCH/MAS 的 `bb-spec-review`。后者要求 arch_spec 与 mas 已存在，在 PRD 阶段调用它（把 arch/mas dir 指向不存在或错误的目录）语义不成立 —— 这是历史缺陷，现已移除。跨文档对抗评审统一由 `bba-architect` 在 MAS 完成后调用 `bb-spec-review`（见该 skill）。

本阶段只做 PRD 自检：需求完整性、指标合理性（min/typ/max 无 TBD）、约束一致性、标准合规性、REQ_ID 唯一性、margin ≥10%。任一 CRITICAL 或 HIGH 未解决 → 不声明 PRD 完成。

## 设计原则

1. **SMART 需求**：每条需求 Specific/Measurable/Achievable/Relevant/Time-bound
2. **量化优先**：避免"约""大约""最好"等软指标
3. **分层需求**：系统级 vs 模块级清晰区分
4. **Margin 预留**：Power/Area budget ≥ 10%
5. **Variability 标注**：所有指标标注 corner/temperature/voltage

## 常见借口（均无效）

| Agent 的借口 | 为什么错 |
|-------------|---------|
| "需求不完整，但可以先出 PRD 框架" | 空框架比没有更危险——下游 bb-arch 会基于错误假设展开 |
| "Margin 5% 应该够" | PVT + IR drop + aging 通常吃掉 15%+ |
| "追溯矩阵事后补" | 事后补几乎必然漏项 |
| "性能指标用 TBD" | TBD 会传播到 bb-arch 的 timing budget |

## 降级策略

| 工具 / 资源缺失 | 降级方案 |
|---------------|---------|
| 本地知识未覆盖竞品数据 | `bb-search-knowledge` 无命中 → 标注"⚠️ 竞品分析待补充"并继续；**不**调用 WebSearch / `uv run` / 外部 CLI（core flow local-only）|
| `templates/` 缺失 | 据上述 Phase 章节结构内联渲染 |
| `references/*` 缺失 | 降级为模型领域知识，标注"⚠️ 未加载知识库：{文件名}"|
| 市场数据不完整 | 保守估计，标注数据来源与置信度（High/Medium/Low）|

## 最终验证实证（完成标准）

> 以下条件全部满足才可声明 PRD 完成，并触发 `bb-arch` handoff。缺一不可。

- [ ] `PRD.md`（或 `IP_PRD.md`）存在于设计根目录且所有章节非空（无 TODO 占位）
- [ ] 所有 REQ-xxx 有唯一 ID，无重复，无缺号
- [ ] 所有性能指标有 min/typ/max 三值（无 TBD）
- [ ] Power/Area budget 均预留 ≥ 10% margin
- [ ] `prd_aux/traceability_matrix.md` 存在且覆盖全部 REQ（100%）
- [ ] Phase 12 Quality Checklist 全部通过
- [ ] PRD 自检 **0 CRITICAL 且 0 HIGH**（strict predicate；历史的"仅无 CRITICAL"已废止）

**禁止在上述条件未满足时声明 PRD 完成或触发 bb-arch。**

## 资源索引

以下模板/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 Phase 流程 + 模板即可执行（模板缺失时据 Phase 章节结构内联渲染）：

- `templates/chip_prd_template.md` — Chiplet/SoC PRD 模板
- `templates/ip_prd_template.md` — IP 模块 PRD 模板
- `references/ic-terminology.md` — IC 专业术语
- `references/chiplet-standards.md` — UCIe / IEEE 1838 等标准
- `references/functional-safety.md` — ISO 26262 功能安全
- `references/security-requirements.md` — 安全需求模板
