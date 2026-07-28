---
name: bb-mas
description: "生成芯片功能模块微架构文档（MAS、FSM、数据通路、验证计划、DFT）。Generate microarchitecture specification for chiplet modules. Trigger: /bb-mas, 微架构文档, MAS, FSM, datapath, verification plan, DFT"
user-invocable: true
self-adaptive: true
version: "1.0.0"
arguments:
  - name: project_dir
    description: "芯片项目目录路径（如 ./myChip），auto-detect by default"
    required: false
  - name: module_type
    description: "模块类型：compute|storage|interconnect|io|all"
    required: false
    default: "all"
  - name: auto_approve
    description: "跳过用户批准点，自动生成所有文档"
    required: false
    default: "false"
  - name: finetune
    description: "Enable finetune mode for detailed intermediate output"
    required: false
  - name: update
    description: "更新模式：auto（自动检测变更）| full（强制归档+全量重建）| patch（强制就地更新，不归档）"
    required: false
    default: "auto"
handoffs:
  - target: bb-spec-review
    condition: "MAS documents completed"
    session_note: "必须执行对抗性 spec-review 才能进入 RTL 实现"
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
output_dir: ./mas
language: zh-CN
finetune: false
auto_approve: false
project_dir: auto-detect
module_type: all
update: auto
</DEFAULTS>

# bb-mas — 芯片功能模块微架构文档生成器

## 职责

从 `arch_spec/` 生成每个模块的微架构文档（MAS.md / FSM.md / datapath.md / verification.md / DFT.md / tasks.md）+ 全局 `mas.json`。

**Tool-agnostic** — 本 skill 与开源 Babel harness 共享同一规格：从 arch_spec 生成微架构 markdown 与 `mas.json`，不调用任何 EDA 工具。markdown 产物（MAS/FSM/datapath/...）Cadence 与 OSS 完全一致，下游 `bb-rtl-coder` 消费方式相同。

**Cadence 专属 delta**：`mas.json` schema 输出供 `bb-create-sdc` / `bb-create-floorplan` / `bb-check-cdc` 消费，字段名与本 harness 的 `.claude/schemas/mas.schema.json` 一致（`design_name` / `top_module` / `modules` / `clock_domains` / `io_timing` / `io_ring` / `path_exceptions` / `cdc_waivers` / `outputs` / `inputs`）。这些字段名与开源 Babel harness 保持稳定（keeps bb-create-sdc / bb-create-floorplan / bb-check-cdc consumers stable），故本 skill 生成逻辑无 Cadence 改动，仅约束 `mas.json` 落地到本 harness 的 schema 路径。

- 调用者：`bba-architect`、用户显式 `/bb-mas`
- 下游：`bb-spec-review`（对抗评审）、`bb-rtl-coder`（MAS → RTL）、`bb-create-sdc`/`bb-create-floorplan`/`bb-check-cdc`（消费 `mas.json`）
- 输入依赖：`bb-arch` 产出的 `arch_spec/`（Spec 先行铁律）

> **Canonical path 契约（ARCH-H0 对齐）**：输入 = `designs/<name>/arch_spec/`（**不是** `spec_arch/`）；输出 = `designs/<name>/mas/`（markdown + `mas.json` **同一目录**，消除历史的 `spec_mas/` markdown ↔ `mas/mas.json` split-brain）。下游一律从 `mas/` 读取。历史 `spec_arch/` + `spec_mas/` 布局已废止。

## Self-Adaptive 基础设施（OPTIONAL）

开源 harness 的 `adaptive_init.py`（初始化 `.skills_local/bb-mas/`、收集 project_context、解析路径）在本 harness 中**可选**：

- **若可用**：`$BB_CAD_PYTHON .claude/scripts/adaptive/adaptive_init.py --skill bb-mas --project-dir <PROJECT_DIR>`，成功标志为 `.skills_local/bb-mas/{local,project_context,paths}.json` 存在。
- **若不可用（本 harness 默认）**：agent 直接据下方 Global Paths 解析路径、读 `arch_spec/*.md`，按本文档阶段流程与模板产出 MAS markdown + `mas.json`。本 SKILL.md 自包含，足以让 agent 在无 `adaptive_init.py` 时完成生成。

## Pipeline Position

```
arch_spec/ ──→ [bb-mas] ──→ mas/ ──→ bb-spec-review ──→ bb-rtl-coder
                  OUTPUT_DIR   (markdown + mas.json 同目录)
                               (schemas/mas.schema.json)
```

## 铁律（违反即停止）

> 以下规则不受 auto_approve 影响，任何模式下均不得绕过。

1. **Spec 先行铁律**：`arch_spec/` 中有效文档少于 2 份 → 拒绝执行，返回 bb-arch 阶段
2. **叶子优先铁律**：子模块未完成 → 禁止开始父模块；违反此顺序父模块内容必然不准确
3. **六文件完整铁律**：每个模块必须有 MAS.md + FSM.md + datapath.md + verification.md + DFT.md + tasks.md，缺一不可；"简单模块不需要 FSM" 是借口。（此前 prose 声称"五文件"而 tree/templates 实为六文件 —— ARCH-H0 已统一为 **6 文件**，`tasks.md` 是正式产物，承载实现任务分解与 REQ 追踪落地）
4. **Frontmatter 状态铁律**：`status: pending` 的文件不计入完成统计，不触发后续流程
5. **并行是可选优化，非契约**：`bba-architect` agent 的默认工具集**无 Agent 工具**，按叶子优先**顺序**处理模块即可满足所有铁律。仅当调用方确有 Agent 工具（如用户直接 `/bb-mas` 且授予）时，才可 fan-out，且同时运行子 agent ≤ 6 个。顺序执行与并行执行的产物完全一致；并行只影响吞吐，不影响完成标准。
6. **mas.json schema 铁律**：产出的 `mas.json` 必须满足 `.claude/schemas/mas.schema.json` 的 `required` 字段（含 `outputs`/`inputs` 的 sha256）

## Global Paths

```
PROJECT_DIR       = {{ project_dir 或 auto-detect }}   (= designs/<name>)
INPUT_DIR         = {{ PROJECT_DIR }}/arch_spec
OUTPUT_DIR        = {{ PROJECT_DIR }}/mas               (markdown + mas.json 同目录 — canonical)
TEMPLATE_DIR      = ~/.claude/skills/bb-mas/templates   (shared with open-source Babel harness)
PROGRESS_DIR      = {{ OUTPUT_DIR }}/.progress
CHECKPOINT_DIR    = {{ OUTPUT_DIR }}/.checkpoint
MAS_JSON          = {{ OUTPUT_DIR }}/mas.json           (= designs/<name>/mas/mas.json，落本 harness schema 路径)
```

> 历史 `OUTPUT_DIR = spec_mas` 与输入 `spec_arch/` 均已废止。markdown 与 `mas.json` 现在同处 `mas/`，消除 split-brain。REQ_ID/traceability 由 architect 阶段 inline 规则完成（见阶段 5），不依赖项目侧 `scripts/*.py` + `uv`。

## 模块类型分类

| 类型 | 典型模块 | MAS 重点章节 |
|------|---------|-------------|
| **compute** | ALU、CPU Core、MAC、DSP | 数据通路、FSM、流水线 |
| **storage** | Cache、SRAM、DRAM Controller | 访存协议、替换策略、一致性 |
| **interconnect** | NoC、Bus、Crossbar、Router | 路由算法、仲裁、带宽 |
| **io** | GPIO、PCIe、DDR、SerDes | 协议适配、CDC、时序 |

## 增量更新机制（update=auto 时）

输入 sha256 写入 `{{ OUTPUT_DIR }}/.archive/input_snapshot.json`。arch_spec 文件数 / 模块数 / 协议列表 / 时钟域 / 字符数 ±30% 任一变更 → MAJOR；其他 → MINOR（仅重生成哈希变化的模块）。

## 前置检查

1. 定位 `arch_spec/` 目录（用户路径或自动检测最新子目录）
2. 验证必需文档（至少 2 份）：`chip_overview.md`/`block_overview.md`、`block_diagram.md`、`clock_reset_spec.md`、`memory_map.md`、`power_spec.md`、`io_pinout.md`、`ip_blocks/*.md`
3. 创建输出目录 `mas/`、`mas/.progress`、`mas/.checkpoint`（agent 用 Write 落文件即隐式建目录；无 Bash 时不依赖 `mkdir`）

## 输入

`arch_spec/` 下 bb-arch 的实际输出文档。

## 输出目录结构

```
{{ OUTPUT_DIR }}/
├── module_tree.md              # 模块树
├── plan.md                     # 全局实现计划
├── verif_plan_seed.md          # 设计级验证计划种子（下游 bb-create-verif-plan / bba-guru-verification 消费）
├── dft_plan_seed.md            # 设计级 DFT 计划种子
├── traceability.csv            # REQ_ID → ARCH → Module → VPlan 追踪矩阵
├── M01_<name>/
│   ├── MAS.md                  # 微架构文档（frontmatter status: complete）
│   ├── FSM.md                  # 状态机（状态列表 + 转移表 + Mermaid）
│   ├── datapath.md             # 数据通路（Mermaid + 流水线 + 关键路径）
│   ├── verification.md         # 验证计划（覆盖点 + 断言 + 场景）
│   ├── DFT.md                  # 可测性设计（scan/BIST/JTAG）
│   └── tasks.md                # 实现任务
├── M01a_<sub>/ ...             # 嵌套子模块
├── mas.json                    # 机器可读契约（同目录，见下）
└── .archive/input_snapshot.json
```

另在 **同目录** `{{ OUTPUT_DIR }}/mas.json`（= `designs/<name>/mas/mas.json`）产出机器可读契约（见下）。markdown 与 json 同处 `mas/`，无 split-brain。

## Input Args

即 frontmatter `arguments`：`project_dir`、`module_type`、`auto_approve`、`finetune`、`update`。

## Output Contract

### markdown 产物（每模块 6 文件）

| field | 值 |
|-------|----|
| `OUTPUT_DIR` | `{{ PROJECT_DIR }}/mas` |
| `module_tree.md` | 存在，列出所有叶子模块 |
| `M*/{MAS,FSM,datapath,verification,DFT,tasks}.md` | frontmatter `status: complete`（6 文件）|
| `plan.md` | 含模块依赖图（Mermaid）+ 并行实现矩阵 |
| `verif_plan_seed.md` | 设计级验证种子（下游 `bb-create-verif-plan` / `bba-guru-verification` 消费）|
| `dft_plan_seed.md` | 设计级 DFT 种子 |
| `traceability.csv` | `REQ_ID, ARCH_Ref, Module, VPlan_Ref, Status`（阶段 5.3）|
| `mas.json` | 落 `{{ OUTPUT_DIR }}/mas.json`，满足 `.claude/schemas/mas.schema.json` |

### mas.json（机器可读契约，落 `.claude/schemas/mas.schema.json`）

```json
{
  "design_name": "<name>",
  "top_module": "<top>",
  "target_pdk": "asap7",
  "modules": [{"name": "<mod>", "interface": "<proto>"}],
  "clock_domains": [{"name": "<clk>", "freq_mhz": <n>}],
  "io_timing": {...},
  "io_ring": [{"side": "N|S|E|W", "pads": [...]}],
  "path_exceptions": [{"type": "false_path|multicycle", "from": "...", "to": "...", "cycles": n}],
  "cdc_waivers": [{"from_clk": "...", "to_clk": "...", "signal": "...", "justification": "..."}],
  "outputs": [{"path": "...", "sha256": "<64hex>"}],
  "inputs":  [{"path": "...", "sha256": "<64hex>"}]
}
```

> `mas.json` 由 `bb-create-sdc`（派生 SDC）、`bb-create-floorplan`（io_ring/pad_list/clock_plan）、`bb-check-cdc`（clock_domains 比对）消费；字段名与开源 harness 一致。

## 执行流程（生成任务）

> 这是 LLM 生成任务：agent 读 arch_spec，按下列阶段产出每模块 5 文件 + 全局 `mas.json`。叶子优先，逐层上卷。

### 阶段 1：构建模块树

**1.1 输入规模检测**：`arch_spec/*.md` 总字节 <100KB → full read；<300KB → section read；否则分段读取（有 Agent 工具时可 chunked subagent，否则顺序分段）。

**1.2 构建嵌套模块树**（拆分判据：模块职责覆盖 3+ 独立子功能 → 拆分）：
- L1：`M01_模块名/`（如 `M01_ALU/`）
- L2：`M01a_子模块名/`
- L3：`M01a1_原子模块/`
- Chiplet 标注：`@D2D` / `@CDC` / `@PWR`

**1.3** 写 `module_tree.md`；**1.4** 为每模块创建子目录 + 6 文件占位（frontmatter `status: pending`）。

### 阶段 2：填充叶子模块文档（顺序或并行）

每个叶子模块套 `templates/MAS-template.md`，读 `INPUT_DIR` 上下文，填充（有 Agent 工具时可每模块派一个子 agent 并行，否则顺序处理 —— 见铁律 5）：

- §2.1 接口定义：信号名、位宽、方向、协议（AXI/APB/自定义）
- §2.2 时序规格：cycle 延迟、吞吐、带宽
- §3 数据通路：流水线级数、关键路径、Mermaid/WaveDrom
- §4 状态机：FSM 定义、状态编码、转移条件
- §5 验证策略：功能覆盖点、断言、仿真场景
- §6 DFT 方案：扫描链、BIST、JTAG 接口
- §10 需求追踪矩阵：REQ_ID + 验收标准

frontmatter：
```yaml
---
module: M[0-9]{2}[a-z]?
type: MAS
status: complete
parent: <父模块编号>
module_type: compute|storage|interconnect|io
chiplet_features: [D2D, CDC, PWR]   # 可选
generated: <ISO 8601>
---
```

**REQ_ID 分配**：从 arch_spec 的 REQ-SYS/ARCH 分解到模块级 REQ-M##-F##（**inline 规则**：模块号 `M##` + 功能序号 `F##`，模块内单调递增，禁止复用、禁止一对多；无项目侧脚本/`uv`）。每功能点对应一个 REQ_ID。在 §10 生成追踪矩阵表，章节标题下加 HTML 注释 `<!-- REQ-M##-F01, REQ-M##-F02 -->`。

### 阶段 3：填充 FSM/Datapath/Verification/DFT（顺序或并行）

每叶子模块依次填 4 文件（并行策略同阶段 2），质量要求：

- **FSM.md**：状态列表表（状态/编码/描述）+ 转移表（当前/条件/目标/输出）+ Mermaid `stateDiagram-v2`
- **datapath.md**：Mermaid 框图 + 流水线结构表（级/操作/延迟）+ 关键路径分析
- **verification.md**：功能覆盖点表 + 断言表（断言/条件/严重性）+ 仿真场景（正常/边界/异常）
- **DFT.md**：扫描链配置（链数/长度/接口）+ BIST（类型/范围）+ JTAG（TCK/TMS/TDI/TDO/指令）

### 阶段 4：逐层上卷父模块

从最深父模块逐层向上：MAS（子模块编排表+数据流图+聚合接口）、FSM（顶层协调）、datapath（模块间连接）、verification（集成场景）、DFT（顶层测试访问）。

### 阶段 5：生成全局计划 + mas.json + Traceability

**5.1** 汇总 tasks → `plan.md`（模块依赖 Mermaid + 实现阶段 + 并行矩阵 + 验证里程碑）。

**5.1b** 汇总每模块 `verification.md` → 设计级 `mas/verif_plan_seed.md`（功能检查点清单 + 覆盖率目标 + 边界/异常场景 + 随机约束草案，供下游 `bb-create-verif-plan` 展开）；汇总每模块 `DFT.md` → 设计级 `mas/dft_plan_seed.md`（scan 链规划 + BIST 范围 + JTAG/1838 访问）。这两个 seed 是下游必备输入（`bba-guru-verification` 消费 `verif_plan_seed.md`），不是可选项。

**5.2** 生成 `mas.json`（满足 `.claude/schemas/mas.schema.json`）：
- `modules[]`：每模块 name + interface
- `clock_domains[]`：从 `clock_reset_spec.md` 提取 name + freq_mhz
- `io_ring[]`：从 `io_pinout.md` 提取 side + pads
- `path_exceptions[]` / `cdc_waivers[]`：从 MAS/CDC 章节提取
- `outputs[]` / `inputs[]`：用 `scripts/hash_outputs.py`（见下）计算 sha256

**5.3** Traceability：inline 生成 `mas/traceability.csv`（`REQ_ID, ARCH_Ref, Module, VPlan_Ref, Status`），排序去重校验 REQ_ID 唯一性 + arch 回链无断链（无 `uv`、无项目侧脚本；ARCH-H1 之后由 `architecture_authority.py` 接管为机器可判检查）。

**5.4 mas.json 新鲜度哈希（CR-5）**：bba-architect 无 Bash 时，用 `scripts/hash_outputs.py` 填 `mas.json` 的 `inputs[]`（消费的 idea/arch 文件）与 `outputs[]`（产出的 PRD/arch_spec/MAS 文档），两者均为 schema 必填项；下游 RTL 重算 `outputs[]` 哈希检测 MAS 漂移。脚本 fail-closed（缺失文件 → 退出码 1，不伪造哈希）。canonical 路径示例：

```bash
# inputs[]：本阶段消费的上游产物
$BB_CAD_PYTHON scripts/hash_outputs.py --base designs/<name> \
  designs/<name>/idea/*.md designs/<name>/PRD.md designs/<name>/arch_spec/*.md

# outputs[]：本阶段产出（PRD + arch_spec + mas markdown）
$BB_CAD_PYTHON scripts/hash_outputs.py --base designs/<name> \
  designs/<name>/PRD.md designs/<name>/arch_spec/*.md \
  designs/<name>/mas/**/MAS.md designs/<name>/mas/module_tree.md designs/<name>/mas/plan.md
```

## Chiplet 特定章节

涉及 D2D 接口的模块，MAS.md 必须含 D2D 接口规范（协议类型 UCIe/BoW/AIB、信号表、时序参数、CDC 方案+MTBF）+ 电源域（域划分表 + 电源序列）。

## 常见借口（均无效）

| Agent 的借口 | 为什么错 |
|-------------|---------|
| "模块简单，FSM.md 可留空" | 无 FSM 文档则 RTL 工程师在无规范下写状态机，必然引入缺陷 |
| "DFT.md 是 DFT 工程师的事" | DFT 影响模块端口（scan_en），MAS 未定则 RTL 返工接口 |
| "父模块可先写，子模块并行填" | 父模块依赖子模块接口，子模块未完成则父模块必然不准确 |
| "verification.md 列几个代表性的就行" | 不完整的验证计划等于不完整的测试 |
| "先标 status: complete，内容后续补" | 错误的 complete 标记让 spec-review 跳过未完成模块 |

## 降级策略

| 场景 | 降级方案 |
|------|---------|
| 子 agent 超时（仅并行模式）| 重试一次；再失败记录 `.progress/failed_modules.md` 并继续其他模块；或退回顺序模式 |
| `templates/` 缺失 | 用各阶段"质量要求"小节内联最小化模板 |
| 输入规模超单次读取能力 | 切分 300KB chunks 依次读取（有 Agent 工具则可分派子 agent），结果合并 |
| `bb-spec-review` 不可用 | 用阶段 5 `plan.md` 内联质量检查清单，写 `.checkpoint/manual_check.md` |
| `arch_spec/` 缺某类文档 | 从已有文档推断，标注"⚠️ 基于推断，需人工确认：{缺失文档}"|
| `scripts/hash_outputs.py` 缺失 | 该脚本随 skill 分发，正常不缺失；若确缺失且 agent 无 Bash → 报 blocker 请示（不手工伪造哈希，`sha256sum` 依赖 Bash，与 architect 工具集冲突）|

## 最终验证实证（完成标准）

> 以下条件全部满足才可声明 bb-mas 完成，并触发 `bb-spec-review` handoff。缺一不可。

- [ ] `module_tree.md` 存在且所有叶子模块已列出
- [ ] 每个叶子模块目录包含 6 个文件（MAS/FSM/datapath/verification/DFT/tasks）
- [ ] 所有文件 frontmatter 中 `status: complete`（无 `pending`）
- [ ] 每个 MAS.md 中接口信号表完整（无空行、无 TBD 信号名）
- [ ] 每个 FSM.md 含状态列表 + 转移表 + Mermaid 状态图
- [ ] `plan.md` 存在，含模块依赖图和并行实现矩阵
- [ ] `verif_plan_seed.md` 与 `dft_plan_seed.md` 存在于 `mas/` 根（下游必备输入）
- [ ] `traceability.csv` 存在，REQ_ID 唯一且 arch 回链无断链
- [ ] `mas.json` 生成于 `mas/mas.json` 且满足 `.claude/schemas/mas.schema.json`（所有 required 字段 + outputs/inputs sha256）
- [ ] MAS 自检 **0 CRITICAL 且 0 HIGH**（strict predicate；历史的"仅无 CRITICAL"已废止）

**禁止在上述条件未满足时触发 bb-spec-review / bb-rtl-coder handoff。**

## 资源索引

以下模板/脚本/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述阶段流程即可执行（模板缺失时据质量要求内联渲染）：

- `templates/MAS-template.md`、`FSM-template.md`、`datapath-template.md`、`verification-template.md`、`DFT-template.md`、`tasks-template.md`
- `scripts/progress_check.sh`、`scripts/checkpoint_manager.sh`、`scripts/analyze_spec.sh`、`scripts/hash_outputs.py`（CR-5 新鲜度哈希）
- 关联 schema：`.claude/schemas/mas.schema.json`（mas.json 契约）
