---
name: bb-rtl-coder
description: "资深RTL设计工程师，根据微架构文档（MAS、FSM、datapath）编写可综合的 SystemVerilog HDL代码。Generate synthesizable SystemVerilog RTL from MAS documents. Trigger: /bb-rtl-coder, RTL实现, SystemVerilog代码, 可综合HDL"
user-invocable: true
version: "2.0.0"
arguments:
  - name: project_dir
    description: "芯片项目目录路径（如 ./myChip），auto-detect by default"
    required: false
  - name: module_id
    description: "指定模块编号（如 M01），全部模块时为 all"
    required: false
    default: "all"
  - name: auto_approve
    description: "跳过用户批准点，自动生成所有RTL并调用 bb-code-review"
    required: false
    default: "false"
  - name: resume
    description: "Resume from last checkpoint"
    required: false
  - name: dry_run
    description: "Generate plan only, no RTL coding"
    required: false
  - name: parallel
    description: "Max parallel agents (default 4)"
    required: false
  - name: full
    description: "Force full run, ignore existing spec snapshot"
    required: false
handoffs:
  - target: bb-code-review
    condition: "RTL generation completed"
    session_note: "建议在新会话中执行 RTL 代码审查"
evolution:
  enabled: true
  trigger: on_failure
  max_attempts: 3
  protected_zones:
    - frontmatter.name
    - frontmatter.description
    - HARD-GATE section
    - 铁律 section
  depth_policy:
    conservative: auto
    local: auto
    system: confirm
  data_sources:
    - execution_log
    - evolution_history
    - failed_paths
    - external_search
---

<DEFAULTS>
output_dir: ./rtl
language: sv
auto_approve: false
project_dir: auto-detect
module_id: all
parallel: 4
dry_run: false
resume: false
full: false
synthesis_tool: generic
</DEFAULTS>

# bb-rtl-coder — 资深 RTL 设计工程师

根据微架构文档（MAS、FSM、datapath）编写可综合的 SystemVerilog HDL 代码。

## 职责

**Tool-agnostic** — 本 skill 与开源 Babel harness 共享同一规格：从 `mas/mas.json`（+ fsm/datapath/interfaces）生成可综合 SystemVerilog，`synthesis_tool: generic`（RTL 不绑定具体综合器）。Cadence harness 产出的 RTL 与 OSS 完全一致，下游 `bb-invoke-genus`（Cadence）或 OSS synthesis flow 消费同一份 `file_list.f` + `.sv`。

**Cadence 专属 delta**（仅影响下游检查工具，不影响 RTL 生成逻辑）：
- 综合性检查下游：`bb-invoke-genus`（Cadence Genus + PLE）替代旧开源 synthesis flow
- lint 下游：JasperGold `-checklint` / `xrun -lint` 替代 verible-verilog-lint
- formal CDC 下游：JasperGold CDC 验证同步器（`bb-check-cdc`）
- RTL artifact 落地 `.claude/schemas/rtl_artifact.schema.json`（字段名与 OSS 一致：`design_name`/`top_module`/`modules`/`file_list`/`lint_clean`/`outputs`/`inputs`）

- 调用者：`bba-guru-rtl`、用户显式 `/bb-rtl-coder`
- 下游：`bb-code-review`（对抗评审，advisory）、`bb-find-module-deps`（生成 file_list.f）
- 输入依赖：`bba-architect` 产出的 `designs/<name>/mas/mas.json`（+ `mas/fsm/*`、`mas/datapath/*`、`mas/interfaces/*`、per-module `Mxx_*/` 目录）——Spec 先行铁律

## Pipeline Position

```
mas/mas.json ──→ [bb-rtl-coder] ──→ rtl/<unit>/ ──→ bb-code-review ──→ synthesis (bb-invoke-genus)
   INPUT (mas.json + fsm/datapath/interfaces)   OUTPUT_DIR        ADVISORY
```

## HARD-GATE（在任何 RTL 生成操作前）

1. **定位 INPUT + 验证必需文档**：`designs/<name>/mas/mas.json` 存在且 schema-valid（`.claude/schemas/mas.schema.json`）；每模块在 mas.json `modules[]` 有接口定义；叶子模块有对应 `mas/fsm/*` + `mas/datapath/*`
2. **创建工作目录**：`mkdir -p {{ OUTPUT_DIR }} {{ CHECKPOINT_DIR }} {{ PROGRESS_DIR }}`
3. **运行 Change Detection**（见下）决定 full / incremental run

禁止在完成上述前加载 MAS 输入或输出 RTL 文件。

## 铁律（违反即停止）

> 以下规则不受 auto_approve 影响，任何模式下均不得绕过。

| 铁律 | 检查点 | 失败动作 |
|------|--------|----------|
| **Spec 先行铁律** | `mas/mas.json` 缺失或 schema-invalid | 拒绝执行，返回 bba-architect 阶段 |
| **叶子优先铁律** | 子模块 RTL 未完成 | 禁止开始父模块 RTL |
| **可综合性铁律** | RTL 有不可综合构造 | 立即修复，不继续 |
| **端口一致铁律** | 端口 ≠ MAS.md §2.1 | 立即修复，不继续 |
| **状态机编码铁律** | FSM 状态编码 ≠ FSM.md | 立即修复，不继续 |
| **并行上限铁律** | 子 agent > 6 | 拆分批次执行 |

## Global Paths

```
PROJECT_DIR       = {{ project_dir 或 auto-detect（designs/<name>）}}
INPUT_MAS         = {{ PROJECT_DIR }}/mas/mas.json
INPUT_MAS_DIR     = {{ PROJECT_DIR }}/mas   (fsm/ datapath/ interfaces/ Mxx_*/ )
OUTPUT_DIR        = {{ PROJECT_DIR }}/rtl
TEMPLATE_DIR      = $CLAUDE_PROJECT_DIR/.claude/skills/bb-rtl-coder/templates
REFERENCE_DIR     = $CLAUDE_PROJECT_DIR/.claude/skills/bb-rtl-coder/references
SCRIPT_DIR        = $CLAUDE_PROJECT_DIR/.claude/skills/bb-rtl-coder/scripts
PROJECT_SCRIPTS   = {{ PROJECT_DIR }}/scripts
PROGRESS_DIR      = {{ OUTPUT_DIR }}/.progress
CHECKPOINT_DIR    = {{ OUTPUT_DIR }}/.checkpoint
```

## 增量更新机制

当 `bba-architect` 重新生成 `mas/` 后再次执行，自动检测变更。

**Spec Snapshot**：每次成功后将 `mas/mas.json` 及 `mas/**` 关联文件 sha256 存入 `${CHECKPOINT_DIR}/spec_snapshot.json`。

**Change Detection**（HARD-GATE 后自动执行）：
- snapshot 不存在 → FULL RUN（首次）
- `mas.json` `modules[]` 增减/重组 → 解析新增/删除/重组模块
- 某模块的 `mas.json` 条目 / `mas/fsm/*` / `mas/datapath/*` 变更 → 标记该模块 modified
- 全部一致 → SKIP（"No spec changes detected"）

**Impact Classification**：`added`（完整生成）/ `removed`（归档到 `temp/deleted/`）/ `modified`（完整重写）/ `cascade`（依赖 modified 模块的父模块，重检端口连接）/ `unchanged`（跳过）。

## 规模感知执行模式

读 `mas.json` `modules[]` 统计模块数选编排模式（context 预算读 `~/.claude/ctx_budget.env` 的 `SAFE_TOKENS`）：

| 模式 | 适用规模 | 策略 |
|------|---------|------|
| **inline** | ≤ `SAFE_TOKENS/1000` 模块（上限 30）| 所有模块追踪在当前 context |
| **batched** | 上限 `SAFE_TOKENS/300`（上限 80）| 每批完成后写 checkpoint，状态依赖 checkpoint |
| **delegated** | > 80 模块 | 每层派发 subagent，主 context 只追踪层级进度 |

每完成一批（4-8 模块）先确保进度写入 `${CHECKPOINT_DIR}/*.done`，再从 checkpoint 恢复。

## Input Args

即 frontmatter `arguments`：`project_dir`、`module_id`、`auto_approve`、`resume`、`dry_run`、`parallel`、`full`。

## 输出目录结构

```
PROJECT_DIR/                 # designs/<name>/
├── mas/                     # INPUT — mas.json + fsm/ datapath/ interfaces/ Mxx_*/
│   └── mas.json             #   authoritative micro-arch spec (mas.schema.json)
├── rtl/                     # OUTPUT_DIR — FUNCTIONAL-UNIT PARTITIONING (never flat at root)
│   ├── .checkpoint/         # Module checkpoints (.done files)
│   ├── .progress/           # Progress tracking (.json files)
│   ├── .review/             # bb-code-review output (advisory)
│   ├── <unit>/              # functional-unit subfolders — NAMES DERIVED FROM THIS DESIGN'S MAS
│   │   └── <mod>.sv         #   one .sv per module, clustered into its unit by function
│   ├── cbb/                 # reused CBBs (instantiated, not re-authored)
│   ├── file_list.f          # declares the derived <unit>/ layout (topological, leaves first)
│   └── rtl_tree.md          # RTL module tree
└── temp/deleted/            # Archived removed modules
```

> **铁律 — 功能单元自行划分（无预设目录表）**：每个新模块按其功能职责聚类（**从本设计的
> MAS/Purpose 自行推导，禁止照搬别的设计的单元名，也禁止假设一份固定的单元清单**），写入
> `rtl/<unit>/<mod>.sv`。**禁止把新 `.sv` 平铺到 `rtl/` 根目录**。功能划分直接在 `file_list.f`
> 内声明（`<unit>/` 前缀 + 按单元分节注释）。复用 CBB 进 `rtl/cbb/`；冻结/厂商树保持原样不动。

## Output Contract（落 `.claude/schemas/rtl_artifact.schema.json`）

| field | 值 |
|-------|----|
| `design_name` | `^[a-z0-9][a-z0-9_-]{0,31}$` |
| `top_module` | 顶层模块名 |
| `modules[]` | `{name, file}` 每模块 |
| `file_list` | `file_list.f`（bb-find-module-deps 产出）|
| `lint_clean` | bool — JasperGold checklint / `xrun -lint` 0 un-waived errors |
| `iteration_count` | 0-8 |
| `outputs[]` / `inputs[]` | `{path, sha256}` |

## 执行流程（生成任务，AUTO）

**全程自动执行，无需用户确认。** 叶子→父 + 综合性 lexical 预检 + advisory code-review + Traceability。

```
Phase 1–4: RTL Generation（叶子→父）→ Phase 5: Synthesizability lexical precheck (advisory)
      │
      ↓
Phase 6: Auto code-review（bb-code-review，advisory）→ .review/
      │
      ↓
Phase 7: Fix Issues（尽力修复 CRITICAL/HIGH，advisory，max 3 轮）
      │
      ↓
Phase 8: Traceability CSV → Final Report（git commit/push 仅用户显式要求）
```

### Phase 1：构建 RTL 模块树 + 自行推导功能单元

读 `mas/mas.json` `modules[]` 解析层级（父子关系、接口、每模块 purpose）。**自行推导功能单元划分（无预设目录表）**：按各模块的
Purpose / 功能职责把模块**聚类**成功能单元（同一功能/子系统的模块归同一单元），单元名用**本
设计自身的词汇**（lowercase snake_case，优先复用 mas.json / arch_spec 里已有的子系统名），每个模块落
`{{ OUTPUT_DIR }}/<unit>/<name>.sv`。**禁止平铺到 `rtl/` 根、禁止照搬别的设计的单元名**。创建
对应 `<unit>/` 目录，写 `rtl_tree.md`。`mas.json` 缺失或 schema-invalid → exit 1（返回 bba-architect）。

### Phase 2：叶子模块 RTL 编写（并行）

每叶子模块派子 agent，输入 `mas/mas.json` 中该模块条目 + `mas/fsm/<mod>*`、`mas/datapath/<mod>*`、`mas/interfaces/*`、`mas/Mxx_<mod>/*`，输出 `{{ OUTPUT_DIR }}/<unit>/<name>.sv`（按功能单元分子文件夹，**不平铺到 rtl/ 根**）。

**Spec Header（每文件头部必备）**：

```systemverilog
//==============================================================================
// Module: {{ MODULE_NAME }}
//
// SPEC HEADER
// Source:       spec/MAS/{{ MODULE_ID }}_{{ MODULE_NAME }}/MAS.md
// Version:      {{ SPEC_VERSION }}
// Status:       {{ DRAFT|REVIEW|FROZEN }}
// Spec Hash:    sha256:xxxxxxxxxxxx        ← scripts/compute_spec_hash.py 计算
// REQ Coverage: REQ-{{ MODULE_ID }}-F01 ~ REQ-{{ MODULE_ID }}-F{{ MAX_F }}
// Purpose:      {{ 一行描述 }}
// Key Constraints:
//   [C1] {{ 关键约束，如 op_valid → op_ready 响应 1-5 cycles }}
// Dependencies:
//   - {{ 依赖模块 }}
// Traceability:
//   PRD:  spec/PRD/PRD.md §{{ SECTION }}
//   ARCH: spec/ARCH/{{ FILE }}.md §{{ SECTION }}
//   MAS:  spec/MAS/{{ MODULE_ID }}_{{ MODULE_NAME }}/MAS.md
//==============================================================================
```

**REQ_ID 标注**：
1. 从 MAS.md §10 提取 REQ_ID 列表
2. 模块声明前加 `// @requirement REQ-M##-F01, REQ-M##-F02 @auto:rtl-gen`
3. 选择性内联（FSM/协议握手/关键计算路径/寄存器阵列必须标注；简单 assign/端口/参数不标注）
4. SVA 断言含 `@verifies` + `@spec_ref` + `@constraint`：

```systemverilog
// @verifies REQ-M##-F04
// @spec_ref MAS/{{ MODULE_ID }}/datapath.md §{{ SECTION }}
// @constraint {{ 自然语言约束 }}
property p_handshake;
    @(posedge clk) disable iff (!rst_n)
    valid |-> ##[1:5] ready;
endproperty
p_handshake_check: assert property (p_handshake)
    else $error("[SPEC §x.x] Handshake violation");
```

**RTL 质量要求**：
1. 端口定义：与 MAS.md §2.1 完全一致
2. 状态机：与 FSM.md 状态编码一致
3. 数据通路：实现 datapath.md 流水线结构
4. 可综合性：无 initial（TB 除外）、无 #delay、无 force/release、无 wait、无递归
5. 时钟域：单一时钟域；CDC 模块需标注
6. Traceability：每功能块有 `@requirement` 注释

**禁止事项**：`initial`（TB 除外）、`#delay`、`force/release`、递归实例化、`wait`、省略 `@requirement`。

**寄存器接口**（模块有 `regmap.md` 时）：从 §1 读寄存器列表实现 APB 读写（RW/RO/W1C/RESERVED），生成 regmap 文档 + SVA 断言并 bind。

### Phase 3：父模块 RTL 编写（逐层上卷）

从最深父模块逐层向上：子模块实例化 + 模块间连接（位宽匹配）+ 顶层 FSM 协调。

### Phase 4：Testbench 生成（可选，非强制）

Testbench 生成是**可选**步骤，**不是** RTL 阶段的强制门槛（权威功能验证在下游 `bba-guru-verification` 阶段进行）。若 `mas/` 提供了 verification 意图（如 `mas/interfaces/*` 时序契约），可为模块生成 `tb_<name>.sv`（clock/reset 生成、DUT 实例、test sequences、assertions、VCD dump）作为便利产物；缺失不阻塞本阶段完成。

### Phase 5：可综合性 lexical 预检（ADVISORY，非 signoff）

`$BB_CAD_PYTHON {{ SCRIPT_DIR }}/rtl_lexical_precheck.py --input <src> --report syn_check.json`（旧名 `synthesis_check.py` 保留为 thin shim）。

这是**advisory 的词法预检，不是可综合性 signoff**。它只做 5 条正则级检查（下表），只能抓到最粗的非综合构造；**权威可综合性证据来自 Slang / Xcelium elaboration + Cadence Genus 综合**（latch 推断、位宽、单时钟域、FSM 编码等语义检查一律由 Genus/elaboration 负责，不在此脚本内）。

| 规则（实际实现的 5 条）| 描述 | 严重性 |
|------|------|--------|
| NO_INITIAL | 禁止 initial（TB 除外）| CRITICAL |
| NO_DELAY | 禁止 #delay | CRITICAL |
| NO_FORCE | 禁止 force | CRITICAL |
| NO_RELEASE | 禁止 release | CRITICAL |
| NO_WAIT | 禁止 wait(...) | CRITICAL |

> 之前文档宣称的 9 条（含 NO_RECURSION / NO_LATCH / SINGLE_CLOCK / PORT_WIDTH / FSM_ENCODING）**并未在脚本内实现**，已从表中移除以免 overclaim。这些语义性质由 elaboration/综合工具或 code-review 覆盖。

发现 CRITICAL 建议修复后重跑，但本预检为 advisory，不作为阶段 hard-gate。

### Phase 6：自动 code-review（ADVISORY）

`Skill(bb-code-review, args="--rtl_dir ${OUTPUT_DIR} --file_list <file_list.f> --mas_path <mas/mas.json> --design_name <name>")`。读 `${OUTPUT_DIR}/.review/`。**评审为 advisory（`BB_RTL_REVIEW_MODE=advisory` 默认，非门槛）**：findings 记录并反馈，但不 hard-block 本阶段（除非用户显式设 `BB_RTL_REVIEW_MODE=required`）。

### Phase 7：Fix Issues（advisory，尽力）

据 `.review/` findings 尽力修复，优先级 CRITICAL → HIGH → MEDIUM。每修复后重跑 lexical 预检。仍有 CRITICAL/HIGH → 重复（max 3 轮）；3 轮后仍失败 → 标记 blocked，请求用户介入（开 `arch-needs-fix` handoff）。此循环为 advisory（`BB_RTL_REVIEW_MODE=advisory`），非 hard-gate。

| 标准 | 目标（advisory）|
|------|------|
| CRITICAL | 0 |
| HIGH | 0 |
| MEDIUM | 允许（输出警告）|
| lexical 预检 | 无 CRITICAL |

### Phase 8：Traceability CSV

```bash
$BB_CAD_PYTHON $PROJECT_SCRIPTS/babel_traceability.py impl
$BB_CAD_PYTHON $PROJECT_SCRIPTS/babel_traceability.py src
$BB_CAD_PYTHON $PROJECT_SCRIPTS/check_req_uniqueness.py --check-deleted
```

> Git commit/push 不是本 skill 的职责，也不自动执行；仅在用户显式要求时提交（harness policy: never auto-commit/auto-push）。

写 `rtl_artifact.json`（满足 `.claude/schemas/rtl_artifact.schema.json`）。每模块 `touch {{ CHECKPOINT_DIR }}/<MODULE_ID>.done` + 写 progress JSON。

## Error Handling

| Scenario | Action | Skip? |
|----------|--------|-------|
| `mas/mas.json` 缺失/schema-invalid | 拒绝执行，返回 bba-architect | ❌ NO |
| 子模块未完成 | 禁止父模块 | ❌ NO |
| lexical 预检 CRITICAL | 尽力修复（advisory）| ⚠️ Advisory |
| 端口/FSM 不一致 | 立即修复 | ❌ NO |
| code-review 执行失败 | 记录并继续（advisory）| ⚠️ Advisory |
| Fix Issues 3 轮仍 CRITICAL/HIGH | Mark blocked, ask user | ⚠️ Ask |
| Debug > 10 仍 FAIL | Mark blocked, ask user | ⚠️ Ask |

## Commit Strategy

> Git commits/push 不是本 skill 的职责，也不自动执行。是否提交、如何切分提交由用户或上层 `bba-guru-rtl` 决策；本 skill 只保证 `${CHECKPOINT_DIR}/<MODULE_ID>.done` + progress JSON 落地以支持断点续跑。

## Key Principles

| Principle | Level |
|-----------|-------|
| 全程自动执行，不在 phase/batch 间暂停确认 | 🔴 MANDATORY |
| 叶子优先执行顺序 | 🔴 MANDATORY |
| 可综合性检查必须通过 | 🔴 MANDATORY |
| Gap Analysis + 死代码检测 | 🔴 MANDATORY |
| Debug iteration（no skip/bypass）| 🔴 MANDATORY |
| 彻底完成，不接受"足够好" | 🔴 MANDATORY |
| 同层并行（无冲突）| 🟢 RECOMMENDED |
| 冲突检测后再并行 | 🔴 MANDATORY |
| Per-module checkpoint（progress + .done）| 🔴 MANDATORY |
| Spec snapshot after successful run | 🔴 MANDATORY |
| 增量更新 via change detection | 🔴 MANDATORY |
| 自动调 bb-code-review（advisory）| 🟢 RECOMMENDED |
| 修复 code-review CRITICAL/HIGH（advisory，尽力）| 🟢 RECOMMENDED |

## 常见借口（均无效）

| Agent 的借口 | 为什么错 |
|-------------|---------|
| "模块简单，不需要 FSM" | 无 FSM 意味着状态逻辑隐藏，调试困难 |
| "initial 只是初始化寄存器" | 综合工具忽略 initial，仿真与综合不一致 |
| "delay 用于仿真调试" | delay 导致仿真时序与硬件不一致 |
| "父模块可先写，子模块并行" | 父模块端口连接依赖子模块接口 |
| "只有一个 latch 问题不大" | 锁存器导致时序分析和功耗问题 |

## 最终验证清单

- [ ] 所有叶子模块 RTL 文件存在
- [ ] 端口定义与 MAS.md §2.1 一致
- [ ] FSM 状态编码与 FSM.md 一致
- [ ] 综合性 lexical 预检无 CRITICAL（advisory）
- [ ] （可选）Testbench 文件（若生成）
- [ ] code-review findings 已记录/尽力修复（advisory）
- [ ] `rtl_artifact.json` 生成且满足 `.claude/schemas/rtl_artifact.schema.json`
- [ ] frontmatter 格式正确

## 资源索引

以下模板/参考/脚本与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 Phase 流程即可执行（模板缺失时据 Spec Header + RTL 质量要求内联渲染）：

- `templates/` — RTL/TB 模板
- `references/sv_coding_style.md`、`references/synthesizable_rules.md`
- `scripts/rtl_lexical_precheck.py` — ADVISORY 可综合性词法预检（5 规则，非 signoff；旧名 `synthesis_check.py` 为 thin shim）
- `Gotcha/rtl_pitfalls.md` — RTL 编码常见陷阱
- 关联 schema：`.claude/schemas/rtl_artifact.schema.json`（rtl artifact 契约）、`.claude/schemas/mas.schema.json`（输入）

**项目级 Coding Style 参考**：
- `wiki/codingstyle/systemverilog/systemverilog-style-guide.md` — SystemVerilog Style Guide (systemverilog.io)
- `wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md` — Freescale Verilog HDL Coding Standard SRS V3.2
