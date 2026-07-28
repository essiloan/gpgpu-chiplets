---
name: bb-collect-coverage
description: "解析 Xcelium cov_work/ 覆盖率证据；当前 Chiplet_Server 未发现 IMC，run_cov.py 会 fail-closed 返回 IMC_NOT_FOUND，直到 IMC 安装或补 PATH。触发场景：(1) bb-invoke-xcelium 后；(2) 每次回归后；(3) 显式 /bb-collect-coverage。"
user-invocable: true

---

# bb-collect-coverage

## 职责

读 Xcelium `cov_work/`（由 `bb-invoke-xcelium -coverage all` 产出），在 IMC 可用时调用 **IMC**（Integrated Metrics Center）运行覆盖率报告 TCL，输出 line/branch/toggle/functional 百分比与未覆盖 bin 列表。当前 `Chiplet_Server` 上 `imc` 不在 PATH 且浅层安装树搜索未发现，因此本 skill 当前会返回 `IMC_NOT_FOUND`，不得静默生成通过的 coverage。

- 调用者：`bba-guru-verification`
- 上游：`bb-invoke-xcelium`（必须以 `-coverage all` 编译）
- 禁止使用：Task / Agent / Skill

> 这是 cadence_harness 的开源 `bb-collect-coverage`（`verilator_coverage --annotate`）等价位置。目标引擎是 **IMC**，数据源是 Xcelium 的 `cov_work/` 目录而非 Verilator 的 `coverage.dat`。但当前服务器缺 IMC，verification gate 必须 fail-closed。

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| cov_work | path | true | — | `designs/<name>/sim_results/cov_work/`（Xcelium 产出） |
| sim_log | path | true | — | `designs/<name>/sim_results/<stamp>.log`（功能覆盖率交叉校验） |
| design_name | string | true | — | — |
| target_pct | float | false | `100.0` | functional & line 阈值 |
| branch_floor | float | false | `95.0` | branch 阈值（defensive code 容忍） |
| toggle_floor | float | false | `90.0` | toggle 阈值 |
| stamp | string | false | `<auto>` | — |

## Output Contract

写到 `designs/<name>/coverage.json`（中间文件）和 `designs/<name>/test_report.json`（按 `.claude/schemas/test_report.schema.json` 的**嵌套**结构）。

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/test_report.json` |
| `coverage_json` | `designs/<name>/coverage.json` |
| `script_path` | `designs/<name>/sim_results/parse_cov_<stamp>.sh` |
| `log_path` | `designs/<name>/sim_results/cov_<stamp>.log` |
| `functional_coverage` | float（0..100） |
| `code_coverage` | `{line: float, branch: float, toggle: float}` (NESTED, fix C-01) |
| `meets_target` | bool（`functional == 100` AND `line == 100` AND `branch >= 95` AND `toggle >= 90`，与 test gate 一致） |
| `tests` | `[{name, status, log}]`（test_report.schema 必填；逐用例结果） |
| `iteration_count` | int 0..8（test_report.schema 必填） |
| `uncovered_bins` | `[{group, bin, hits}]` |
| `valid` | bool |

## 4-Phase 执行

### Phase 1 — render_cov_tcl

`scripts/render_cov_tcl.py` 渲染 IMC 报告 TCL：

```tcl
# cov_report_<stamp>.tcl
load_coverage -domain {line branch toggle functional} cov_work/
report_summary  -metric {line branch toggle functional} -overwrite > cov_summary_<stamp>.rpt
report_bins     -metric functional -uncovered -overwrite > uncovered_bins_<stamp>.rpt
report_instance -metric {line branch toggle} -overwrite > code_cov_<stamp>.rpt
exit
```

### Phase 2 — run_cov

`scripts/run_cov.py`：

```bash
source $BB_CAD_ENV
imc -covdir cov_work -exec cov_report_<stamp>.tcl > cov_<stamp>.log 2>&1
```

- 版本校验：`imc -version` 与 Xcelium 同源（`26.03`）
- 当前服务器若 `imc` 不存在，直接返回 `error=IMC_NOT_FOUND`
- `timeout $BB_CAD_TIMEOUT_BB_COLLECT_COVERAGE`

### Phase 3 — parse_cov

`scripts/parse_cov.py`：

- 解析 `cov_summary_<stamp>.rpt`（IMC summary 含 line/branch/toggle/functional 百分比）
- 解析 `uncovered_bins_<stamp>.rpt` → `uncovered_bins[]`（functional bins hits==0）
- sim_log 中 covergroup `Coverage: <pct>%` 交叉校验 functional_coverage
- `meets_target = functional_coverage >= target_pct AND code_coverage.line >= target_pct AND code_coverage.branch >= 95 AND code_coverage.toggle >= 90`
  - 100% branch/toggle coverage is often unreachable due to defensive error-handling code. Targets of 95%/90% allow for documented unreachable bins while maintaining high quality.
- 写 `coverage.json`（含 `inputs[]:{path,sha256}` 引用 sim_log + rtl_artifact.json）
- 同时**生成 `test_report.json`**，遵循 `.claude/schemas/test_report.schema.json` 嵌套结构（fix C-01）；必须填齐 schema required 字段：`functional_coverage`、`code_coverage{line,branch,toggle}`、`tests[]:{name,status,log}`（逐用例结果，由 verification 汇总）、`inputs[]:{path,sha256}`、`iteration_count`（fix M-03）

### Phase 4 — return

返回 JSON。`bba-guru-verification`：
- `meets_target=true` → signoff，开 `ready-for-synth`
- `meets_target=false` → 把 `uncovered_bins` 反馈，追加 corner-case 用例重 sim

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| meets_target=true | 进 synth |
| meets_target=false | optimization loop（追加 seed / corner test） |
| cov_work/ 不存在 | `error="COV_WORK_MISSING"`（bb-invoke-xcelium 未以 -coverage all 编译） |
| IMC 不在 PATH | `error=IMC_NOT_FOUND` → 安装/补 PATH 后重跑；不可静默放行 |
| IMC license 失败 | `error=IMC_LICENSE_FAILED` → escalate-user |
| 解析失败 | 重试 1 次 |
| iter > 10 | escalate `arch-needs-fix`（不可达 bin） |

## 资源索引

- `scripts/render_cov_tcl.py`、`scripts/run_cov.py`、`scripts/parse_cov.py`
- `references/imc_coverage_format.md` — IMC 报告格式 + Xcelium cov_work 结构
- `Gotcha/coverage_pitfalls.md` — unreachable code / dead branch（开源版共享）
- `Gotcha/imc_pitfalls.md` — IMC license / cov_work / bin 解析陷阱
