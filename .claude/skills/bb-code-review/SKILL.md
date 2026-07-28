---
name: bb-code-review
description: "对抗性代码评审：代码质量 / 可维护性 / 时序风险 / 综合友好度 / MAS 对齐度。默认 ruthless 模式，找 EVERY flaw。触发场景：(1) JasperGold checklint 通过后；(2) 显式 /bb-code-review。"
user-invocable: true
---

# bb-code-review

## 职责

读 RTL + MAS（`mas.json`），对照设计意图做对抗评审，分维度给出 issues + severity + pass 判定。

**Tool-agnostic** — 与开源 Babel harness 共享同一规格。评审基于 RTL 文本与 MAS 内容，不调用任何 EDA 工具。Cadence harness 下的 delta 仅在"综合友好度"维度的下游落地：评审标注的非综合语法会在 `bb-invoke-genus`（Cadence）或 OSS synthesis 综合时报错；本 skill 自身不依赖具体综合器。前置 lint 工具在 Cadence harness 为 JasperGold `-checklint`（OSS 为 verible-verilog-lint）。

- 调用者：`bb-rtl-coder`、用户
- 前置：`bb-check-lint`（JasperGold checklint / `xrun -lint` 通过后）
- 禁止使用：Task / Agent / Skill

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| rtl_dir | path | true | — | `designs/<name>/rtl/` |
| file_list | path | true | — | `file_list.f`（`bb-find-module-deps` 产出）|
| mas_path | path | true | — | `designs/<name>/mas/mas.json`（`.claude/schemas/mas.schema.json`）|
| role | enum | false | `ruthless` | `ruthless` \| `linus` \| `balanced` |
| focus | string | false | `timing,maintainability` | 关注领域 |
| design_name | string | true | — | — |
| stamp | string | false | `<auto>` | — |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/rtl/code_review_<stamp>.md` |
| `issues_found` | int |
| `severity_summary` | `{critical,high,medium,low}` |
| `timing_risks` | list[str] |
| `maintainability_issues` | list[str] |
| `synthesis_friendly` | bool |
| `mas_alignment` | `full` \| `partial` \| `none` |
| `pass` | bool（critical==0 && high≤1）|
| `valid` | bool |

## 角色

| 角色 | 风格 | 适用 |
|------|------|------|
| `ruthless` | 无赞美只挑刺，找 EVERY flaw | **默认**，重大改动前压力测试 |
| `linus` | 直接尖锐，技术导向 | 风格/架构决策 |
| `balanced` | 承认优点+建议 | 常规评审 |

## 4-Phase 执行

### Phase 1 — build_review_prompt

`$PROJECT_SCRIPTS/build_prompt.py`：

```python
ROLE_PROMPTS = {
  "ruthless": "Ruthless reviewer. Find EVERY flaw. No compliments.",
  "linus":    "Linus Torvalds. Direct, no-nonsense, technically harsh.",
  "balanced": "Senior engineer. Constructive, acknowledge strengths.",
}

mas = json.load(open(mas_path))
rtl = {f: open(f).read() for f in cat(file_list)}
prompt = render_prompt(
    role=role,
    rtl=rtl,
    mas=mas,
    dimensions=["timing","maintainability","synthesis","mas_alignment"]
)
```

### Phase 2 — run_review

`claude --print "<prompt>" > <artifact_path>` 或 agent 内部直接生成评审 markdown。

### Phase 3 — parse_review

`$PROJECT_SCRIPTS/parse_review.py`：

- 提取 dimensions 段（`## Timing Risks` / `## Maintainability` / `## Synthesis` / `## MAS Alignment` / `## Traceability` / `## Spec Header` 等）
- 计数 severity 标签 `[CRITICAL] / [HIGH] / [MEDIUM] / [LOW]`
- `pass = (critical == 0 && high <= 1)`

### Phase 4 — return

返回 JSON。`pass=false` → bb-rtl-coder 反馈重生成（≤3 iter）。

## 维度

| 维度 | 检查 |
|------|------|
| timing_risks | 长组合路径 / 无 pipeline / CDC 未处理 |
| maintainability | 深嵌套 / 大模块 / 命名 |
| synthesis_friendly | 非综合语法（initial/#delay/force/wait/递归）/ blackbox |
| mas_alignment | RTL ↔ MAS FSM/datapath 一致性 |
| **traceability** | REQ_ID 覆盖率 / 孤儿代码 / `@requirement` 注释完整性 |
| **spec_header** | Spec Header 完整性 / `@spec_hash` 一致性 / Key Constraints 覆盖 |
| **selective_inline** | 选择性内联合规（FSM/协议/datapath 必须标注，简单赋值不标注）|
| **register_map** | 寄存器定义 → 文档 + SVA 断言完整性 |
| **sdc_traceability** | SDC 约束 → REQ_ID 关联完整性 |

## Traceability 检查（摘要）

扫描 RTL 文件中的 `@requirement` 注释，与 MAS §10 追踪矩阵对比，计算覆盖率、找出 missing/orphan REQ_ID。SVA 断言必须含 `@verifies` 标注（覆盖率目标 == 100%）。

```python
def check_traceability(rtl_files, mas_path):
    declared   = extract_req_ids_from_mas(mas_path)        # MAS §10
    implemented = set()
    for f in rtl_files:
        for line in open(f):
            if "@requirement" in line:
                implemented |= extract_req_ids(line)
    coverage = len(declared & implemented) / len(declared) * 100
    return {"coverage_pct": coverage,
            "missing_reqs": sorted(declared - implemented),
            "orphan_reqs":  sorted(implemented - declared)}
```

Spec Header 完整性 / `@spec_hash` 一致性 / 选择性内联 / 寄存器 traceability / SDC traceability 检查算法详见开源 harness 同名 skill（逻辑一致），agent 据上述维度表直接评审即可。

## 通过标准（追加）

| 标准 | 要求 |
|------|------|
| traceability 覆盖率 | ≥ 90% |
| SVA @verifies 覆盖率 | == 100% |
| 孤儿 REQ_ID | == 0 |
| Spec Header 完整性 | == 100%（每个模块必须有 Spec Header）|
| @spec_hash 一致性 | == 100%（Spec Hash 必须与 spec 文件匹配）|
| 寄存器文档生成 | == 100%（有寄存器的模块必须有 regmap 文档）|
| SDC traceability | ≥ 90%（SDC 约束必须有 @requirement 标注）|

## 基础通过标准

| 级别 | 通过 |
|------|------|
| critical | == 0 |
| high | ≤ 1 |

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| pass=true | 写 `rtl_artifact.json`（`.claude/schemas/rtl_artifact.schema.json`）+ 进下一阶段 |
| pass=false & iter<3 | 反馈 `bb-rtl-coder` 重生成 |
| iter≥3 | 开 `arch-needs-fix` handoff（`bb-create-issue`）|

## Global Paths

```
PROJECT_SCRIPTS   = {{ PROJECT_DIR }}/scripts
```

## 资源索引

以下脚本/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 4-Phase + 维度表 + 通过标准即可执行（脚本缺失时 agent 直接据维度评审并写 markdown）：

- `$PROJECT_SCRIPTS/build_prompt.py`、`$PROJECT_SCRIPTS/run_review.py`、`$PROJECT_SCRIPTS/parse_review.py`
- `references/rtl_review_dimensions.md`
- `references/role_personas.md` — 三角色详细提示词
- 关联 schema：`.claude/schemas/rtl_artifact.schema.json`（pass=true 时写入）、`.claude/schemas/mas.schema.json`（输入）

**项目级 Coding Style 参考**：
- `wiki/codingstyle/systemverilog/systemverilog-style-guide.md` — SystemVerilog Style Guide (systemverilog.io)
- `wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md` — Freescale Verilog HDL Coding Standard SRS V3.2
