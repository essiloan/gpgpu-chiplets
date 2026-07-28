---
name: bb-spec-review
description: "对规格文档（PRD + arch_spec + MAS）做对抗性评审：完整性 / 一致性 / 可实现性 / 验证覆盖。默认 role=ruthless（规格阶段错误成本最高）。在 MAS frozen 前调用。触发场景：(1) bba-architect 写完 MAS；(2) 显式 /bb-spec-review。"
user-invocable: true
---

# bb-spec-review

## 职责

跨文档检查 PRD ↔ arch_spec ↔ MAS 一致性、可实现性、验证覆盖；输出按严重程度分级的 issues 清单。

**Tool-agnostic** — 与开源 Babel harness 共享同一规格。评审逻辑纯基于规格文档内容，不调用任何 EDA 工具。Cadence harness 下唯一 delta：可实现性维度会参考 ASAP7 PDK 能力（7nm 标准单元 + 多 V_T + Conformal LEC/JasperGold 可用性），与 OSS harness 的 PDK 假设一致（均基于 ASAP7），故 gate 谓词不变。

- 调用者：`bba-architect`
- 关联：`bb-code-review`（RTL 阶段的对抗评审）
- 禁止使用：Task / Agent / Skill

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| prd_path | path | true | — | PRD.md |
| arch_spec_dir | path | true | — | arch_spec 目录 |
| mas_dir | path | true | — | `mas/`（含 MAS markdown + `mas.json` 的目录）|
| role | enum | false | `ruthless` | `ruthless`\|`linus`\|`balanced` |
| focus | string | false | `feasibility,consistency,coverage` | — |
| design_name | string | true | — | — |
| stamp | string | false | `<auto>` | — |

> **Canonical path 契约（ARCH-H0）**：`prd_path = designs/<name>/PRD.md`、`arch_spec_dir = designs/<name>/arch_spec/`、`mas_dir = designs/<name>/mas/`。历史的 `spec_arch/` / `spec_mas/` 已废止。

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/spec_review_<stamp>.md` |
| `issues_found` | int |
| `severity_summary` | `{critical,high,medium,low}` |
| `consistency_issues` | list[str] |
| `feasibility_issues` | list[str] |
| `coverage_issues` | list[str] |
| `input_coverage` | `{files_discovered,files_included,files_truncated,total_bytes,complete}`（见 Phase 1）|
| `pass` | bool（**critical==0 且 high==0 且 input_coverage.complete==true**）|
| `valid` | bool |

## 4-Phase 执行

### Phase 1 — build_prompt（**无静默截断 + 真实 coverage**）

```bash
$BB_CAD_PYTHON scripts/build_prompt.py \
  --prd <prd_path> --arch-spec-dir <arch_spec_dir> --mas-dir <mas_dir> \
  --role <role> --focus <focus> [--max-bytes-per-file N]
```

铁律（§26.5 stop-the-line：*reviewer input 有未声明截断或未读文件* → 停止）：

- 发现的规格文件 **全集** 都要计入 `input_coverage.files_discovered`（PRD.md + arch_spec 全类型：`.md/.csv` + mas 全类型：`.md/.json`），不再只 glob markdown。
- 默认 **不截断**。仅当显式传 `--max-bytes-per-file` 且某文件超限时才截断，且必须在 `input_coverage.files_truncated[]` 记录 `{path, original_bytes, included_bytes}` 并在 prompt 头部标注 `⚠️ TRUNCATED`。
- `input_coverage.complete = (files_included==files_discovered AND len(files_truncated)==0)`。`complete==false` → 该次评审 **不得** 声明 `pass=true`（截断/漏读的输入不能产生绿灯）。

### Phase 2 — run_review

`claude --print "<prompt>" > <artifact_path>`，或 agent 内部直接生成评审 markdown。15 min timeout（文档可能很长）。评审 markdown 必须使用 Phase 3 可解析的 severity 标签（`[CRITICAL]`/`[HIGH]`/`[MEDIUM]`/`[LOW]`）。

> **ARCH-H0 范围说明**：本次变更只修合同、路径、predicate、coverage 与 iteration policy（§26.3）。`run_review.py` 当前仅产出 review 输入清单、`parse_spec_review.py` 的 severity 解析强化属 **ARCH-H5**（review manifest/fan-in）阶段的深度改造（见 baseline KC-09/KC-10）。在 H5 落地前，Phase 3 的严重度判定由本 skill 的解析脚本 + agent 依据维度表兜底。

### Phase 3 — parse_spec_review（severity + strict verdict）

`scripts/parse_spec_review.py <artifact_path> --input-coverage <coverage.json>`：

- 提 `## Consistency` / `## Feasibility` / `## Coverage` 段
- 计 severity：统计 `[CRITICAL]` / `[HIGH]` / `[MEDIUM]` / `[LOW]` 标签数
- **strict verdict**：`pass = (critical == 0 AND high == 0 AND input_coverage.complete == true)`

### Phase 4 — return

返回 JSON。`pass=false` → **暂停并请示用户**（对齐 `spec_review_iteration_policy` memory），不做无人值守自动多轮修复；用户确认后 bba-architect 修 PRD/ARCH/MAS 再重评。

## 维度

| 维度 | 检查 |
|------|------|
| consistency | PRD FR ↔ arch module ↔ MAS FSM 三层一致；REQ_ID 追溯无断链 |
| feasibility | 频率/面积/功耗与 ASAP7 PDK 能力匹配；多 corner 可达 |
| coverage | `verif_plan_seed` 完整、corner 覆盖、CDC crossing 全部有同步方案 |
| ambiguity | 模糊描述（"大约/较快/适当"）、边界缺失、TBD 指标 |

## 通过标准（strict predicate）

| 级别 | 通过 |
|------|------|
| critical | == 0 |
| high | == 0 |
| input_coverage.complete | == true（无静默截断/漏读）|

> 三者同时满足才 `pass=true`。这是 baseline `frozen_decisions.strict_release_predicate = "CRITICAL==0 AND HIGH==0"` 的强制体现；历史的 `high ≤ 2` 已废止（`retire_high_le_2`）。

## 收敛 / 失败（统一 iteration policy）

| 状态 | 行动 |
|------|------|
| pass=true | frozen MAS + 开 `ready-for-rtl` handoff（`bb-create-issue`）|
| pass=false | **暂停并请示用户**，说明 blocking issues；不自动多轮修复；用户确认后 bba-architect 修 PRD/ARCH/MAS 再重评（对齐 `spec_review_iteration_policy`）|

> 历史的"≤2 iter 自动修复 → escalate"已废止（与 memory pause-and-ask 及 architect `max_fix_iter` 冲突，见 KC-06）。

## 资源索引

以下脚本/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 4-Phase + 维度表即可执行（脚本缺失时 agent 直接据维度表手工评审并写 markdown）：

- `scripts/build_prompt.py`、`scripts/run_review.py`、`scripts/parse_spec_review.py`
- `references/spec_review_dimensions.md`
