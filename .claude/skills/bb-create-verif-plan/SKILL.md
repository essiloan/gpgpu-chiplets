---
name: bb-create-verif-plan
description: "把 mas/verif_plan_seed.md 扩展为完整验证计划 markdown（功能检查点、覆盖率目标、边界、随机约束、test case 清单）。触发场景：(1) bba-guru-verification 启动时；(2) 显式 /bb-create-verif-plan。"
user-invocable: true
---

# bb-create-verif-plan

## 职责

读 `verif_plan_seed.md` + MAS（`mas.json` 的 interfaces / clock_domains / fsm），输出 `verification_plan.md`，含 6 个必备 section。

**Tool-agnostic** — 与开源 Babel harness 共享同一规格。验证计划是纯 markdown，下游 `bb-generate-tb` 产出的 testbench 主要面向 Xcelium（Cadence），也保留 Verilator（OSS）兼容语义；本 skill 不调用任何仿真器。Cadence harness 下，覆盖率目标字段命名与本 harness `.claude/schemas/test_report.schema.json` 对齐（`code_coverage.{line,branch,toggle}`），由 `bb-invoke-xcelium` + IMC 实测后回填。

- 调用者：`bba-guru-verification`
- 下游：`bb-generate-tb`（生成 Xcelium/SystemVerilog-UVM 或 Verilator/C++ testbench；cocotb 已退役），最终经 `bb-invoke-xcelium` 或 `bb-invoke-verilator` 产出 `test_report.schema.json`
- 禁止使用：Task / Agent / Skill

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| verif_plan_seed | path | true | — | `designs/<name>/mas/verif_plan_seed.md` |
| mas_path | path | true | — | `designs/<name>/mas/mas.json`（消费 `.claude/schemas/mas.schema.json`）|
| design_name | string | true | — | — |
| stamp | string | false | `<auto>` | — |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/verif/verification_plan.md` |
| `script_path` | `designs/<name>/verif/gen_plan_<stamp>.py` |
| `sections` | list[str]（必备 6 段标题）|
| `functional_points` | int（FTP 数）|
| `coverage_bins` | int |
| `valid` | bool |
| `error` | string\|null |

## verification_plan.md 必备 sections

1. **Functional Coverage Groups**（FSM 状态 / 操作模式各一）
2. **Code Coverage Targets**（line / branch / toggle / condition；目标见下表，与 `test_report.schema.json` 字段同名）
3. **Functional Test Points**（编号 `FTP-NNN`，与 PRD FR 对应）
4. **Corner Cases**（边界值 / 溢出 / 复位时序 / CDC crossing）
5. **Random Constraints**（约束随机策略）
6. **Test Case List**（FTP → seq 映射，供 `bb-generate-tb` 用）

### 覆盖率目标（与 `test_report.schema.json` gate 阈值一致）

| 维度 | 目标 | gate 判定（bb-gate verification）|
|------|------|----------------------------------|
| functional | 100% | 必须 == 100 |
| line | 100% | 必须 == 100 |
| branch | ≥ 95% | 必须 ≥ 95 |
| toggle | ≥ 90% | 必须 ≥ 90 |

## 4-Phase 执行

### Phase 1 — render_plan_py

`scripts/render_plan_py.py`：

```python
import json
mas = json.load(open(mas_path))
seed = open(verif_plan_seed).read()
# 1. 从 mas.fsm / mas.modules[].interface 提 FSM 状态与关键信号 → covergroup/coverpoint
# 2. 从 mas.clock_domains 提 CDC crossing → corner cases
# 3. 把 seed 中已列条目编号为 FTP-001..
# 4. 渲染 6-section markdown（套 assets/verif_plan.md.tmpl）
```

### Phase 2 — run_gen_plan

`timeout 180 $BB_CAD_PYTHON <script_path> > <artifact_path> 2> <log>`

### Phase 3 — parse_plan

`scripts/parse_plan.py`：

- 正则查 6 个必备 `## <Section>` 标题 → `sections`
- 统计 `FTP-\d+` 出现次数 → `functional_points`
- 统计 covergroup `bins` 行 → `coverage_bins`
- `valid = (len(sections) == 6)`

### Phase 4 — return

返回 JSON。`bba-guru-verification` 用此初始化 coverage tracker，调 `bb-generate-tb`。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| valid=true | 进 `bb-generate-tb` |
| sections 缺失 | 重生成 1 次 |
| 仍失败 | `error="plan sections incomplete"` |

## 资源索引

以下脚本/模板与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 4-Phase 即可执行（脚本缺失时 agent 直接据 6-section 规范 + mas.json 渲染 markdown）：

- `scripts/render_plan_py.py`、`scripts/run_gen_plan.py`、`scripts/parse_plan.py`
- `assets/verif_plan.md.tmpl`
- `references/coverage_naming.md` — covergroup/bin 命名规范
- 关联 schema：`.claude/schemas/test_report.schema.json`（实测覆盖率字段）、`.claude/schemas/mas.schema.json`（输入）
