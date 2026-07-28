---
name: bb-gate
description: "统一质量门禁（cadence_harness）：RTL / 测试 / 综合 / PD 四阶段验收。调用共享 _gate_common/gate_runner.py 参数化。Cadence 工具链产物（Genus/Innovus/Xcelium/JasperGold/Conformal/rail-analysis）字段直接消费。触发：(1) bba-guru-* 在阶段结束时调用；(2) 显式 /bb-gate <domain>。"
user-invocable: true
arguments:
  - name: domain
    type: "enum<rtl,synth,pd,test>"
    required: true
    description: "Quality gate 类型"
  - name: artifact
    type: path
    required: true
    description: "上游 artifact JSON 路径 (如 designs/<name>/synth_report.json)"
  - name: design_name
    type: string
    required: true
    description: "Design slug"
  - name: output
    type: path
    required: false
    description: "输出 JSON 路径；默认 designs/<name>/<stage>/quality_gate_<stamp>.json"
---

# bb-gate (cadence_harness)

## 职责
统一质量门禁。参数化 `_gate_common/gate_runner.py` 对 RTL / 测试 / 综合 / PD 四阶段 artifact 做签核验收。
单一 skill（取代 Babel 历史上 4 个从未落地的 `bb-gate-*-quality`）。调用方恒为 `bb-gate <domain>`。

**禁止使用**：Task / Agent / Skill — leaf 工具。

字段名严格对齐 `.claude/schemas/*.schema.json`（耦合契约：schema ↔ gate 谓词 ↔ render 三处原子一致）。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| domain | enum | yes | — | `architecture` \| `rtl` \| `test` \| `synth` \| `pd` |
| artifact | path | yes | — | 上游 artifact JSON（见下表） |
| design_name | string | yes | — | design slug |
| output | path | no | `designs/<name>/<stage>/quality_gate_<stamp>.json` | pass=true 才写盘 |

| domain | artifact | schema |
|--------|----------|--------|
| architecture | `architecture_static_report.json` | architecture_static_report.schema.json |
| rtl | `rtl_artifact.json` | rtl_artifact.schema.json |
| test | `test_report.json` | test_report.schema.json |
| synth | `synth_report.json` | synth_report.schema.json |
| pd | `pd_report.json` | pd_report.schema.json |

## 各 domain 检查项

| domain | check | 通过条件 | 数据来源 |
|--------|-------|---------|---------|
| architecture | status_pass | `status == pass` | architecture_static_gate 聚合 |
| architecture | gate_pass_true | `gate_summary.gate_pass == true` | architecture_static_gate（§9.2 判定） |
| architecture | zero_critical | `gate_summary.critical == 0` | AC-Gn check_evidence |
| architecture | zero_high | `gate_summary.high == 0`（`high<=2` 宽限已废止，§9.2） | AC-Gn check_evidence |
| architecture | reverse_coverage_all_pass | 每个适用 check 的 `reverse_coverage == pass`（§3.1/§4.4 逆向发现分母） | AC-Gn check_evidence |
| architecture | no_unknown_partial_toolerror | `gate_summary.has_unknown_partial_toolerror == false` | 类型化状态不得聚合为 pass |
| architecture | candidate_identity_consistent | 所有 check 绑定同一 `architecture_candidate_id` | 密封候选 |
| architecture | every_check_has_denominator | 每条 check_evidence 带 `population_definition` + `reverse_coverage` | 分母非空证明 |
| architecture | mutation_demonstrated_grade | warning：`evidence_grade` 低于 mutation-demonstrated（变异套件未跑/未咬住） | architecture_mutation_runner |
| rtl | lint_clean | `lint_clean == true` | JasperGold checklint / xrun -lint |
| rtl | modules_nonempty | `len(modules[]) > 0` | rtl_artifact |
| rtl | file_list_valid | file_list 非空 | bb-find-module-deps |
| rtl | lesson_captured | `lessons[]` 至少一条带非空 `path`，或 `lessons_declined.reason` 非空 | /bb-capture-lesson 写回（本地学习闭环） |
| test | functional_coverage_target | `functional_coverage >= profile.coverage_targets.functional` (legacy floor 100 when profile absent) | Xcelium/Verilator coverage evidence; profile is the single threshold authority |
| test | line_coverage_target | `code_coverage.line >= profile target` (legacy floor 100) | Xcelium/Verilator coverage evidence |
| test | branch_coverage_target | `code_coverage.branch >= profile target` (legacy floor 95) | Xcelium/Verilator coverage evidence |
| test | toggle_coverage_target | `code_coverage.toggle >= profile target` (legacy floor 90) | Xcelium/Verilator coverage evidence |
| test | all_tests_pass | 所有 test.status == pass | Xcelium sim log |
| test | lesson_captured | `lessons[]` 至少一条带非空 `path`，或 `lessons_declined.reason` 非空 | /bb-capture-lesson 写回（本地学习闭环） |
| synth | timing_met | `wns_ns >= 0` 且所有 `corners[].timing_met == true` | Tempus (via Innovus) |
| synth | area_reasonable | `area_um2 > 0` | Genus + Innovus report_qor |
| synth | cells_exist | `cell_count > 0` | Genus |
| synth | cdc_clean | `cdc_clean == true`（缺失即 fail） | JasperGold CDC |
| synth | lec_match | `lec_match == true`（缺失即 fail） | Conformal LEC |
| synth | lesson_captured | `lessons[]` 至少一条带非空 `path`，或 `lessons_declined.reason` 非空 | /bb-capture-lesson 写回（本地学习闭环） |
| pd | drc_clean | `drc_violations == 0` | Innovus verify_drc |
| pd | logical_equivalence_clean | `lec_match == true`（Stage-0 canonical；`lvs_match` 为兼容别名，aggregator 强制相等。语义为 Conformal LEC + verifyConnectivity，不是 foundry physical LVS） | Conformal LEC + Innovus verifyConnectivity |
| pd | timing_met | 所有 `timing_corners[].timing_met == true` | Tempus (via Innovus MMMC) |
| pd | gds_exists | gds_path 非空 | Innovus streamOut |
| pd | physverify_clean | `physverify_ok == true` | Innovus verify_drc / verifyGeometry / verifyConnectivity |
| pd | ir_evidence_present | `ir_drop_mv` 是数值 | Innovus rail-analysis / standalone Voltus upgrade |
| pd | power_evidence_present | `power_mw` 是数值，或 `power_mw.total` 是数值 | Innovus `report_power` / rail-analysis |
| pd | em_clean | `em_violations == 0` **且** `em_evidence_status == parsed`（Stage-0：未解析/缺失不能编码为 0；显式 unparsed/not_evaluated 即使计数为 0 也 fail） | Innovus current-density rail reports / standalone Voltus upgrade |
| pd | lesson_captured | `lessons[]` 至少一条带非空 `path`，或 `lessons_declined.reason` 非空 | /bb-capture-lesson 写回（本地学习闭环） |
| pd | ir_drop_soft_budget | `ir_drop_mv < 35` 是 warning；字段本身由 `ir_evidence_present` 硬检查 | Innovus rail-analysis |
| pd | lvs_lec_match_drift | warning：`lvs_match` 与 `lec_match` 都在但不等 | 兼容别名漂移（aggregator 应强制相等）|

## Output Contract

`pass=true` → 写 `quality_gate_<stamp>.json` 到 stage 目录，下游可推进。
`pass=false` → **不写盘**，返回 detail，上游须修复重试。

```json
{
  "pass": true,
  "gate_type": "synth",
  "gate_name": "Synthesis Quality Gate",
  "timestamp": "<UTC ISO8601>",
  "checks": { "timing_met": {"pass": true}, "area_reasonable": {"pass": true}, ... },
  "warnings": { "ir_drop_soft_budget": {"pass": false, "detail": "..."} },
  "summary": "4/4 checks passed"
}
```

## 3-Phase 执行

1. **Phase 1 — render（no-op）**：gate_runner.py 直接消费 artifact JSON。可选调 `_gate_common/render_gate_config.py` 取人话描述。
2. **Phase 2 — run**：
   ```bash
   $BB_CAD_PYTHON .claude/skills/_gate_common/gate_runner.py <domain> <artifact> --output <output>
   ```
   退出码 0=pass / 1=fail / 2=error。
3. **Phase 3 — return**：stdout 即结果 JSON。pass=false 时上游（bba-guru-*）按 Escalate-user / `*-needs-fix` 处理。

## 收敛 / 失败

| 结果 | 消费方动作 |
|------|-----------|
| pass=true | 写 quality_gate_*.json，下游 handoff 可创建 |
| pass=false + 缺字段 | 上游 artifact 未生成 → 重跑该阶段 skill |
| pass=false + 谓词红 | 按 SKILL 收敛策略迭代（lint 3 / cov 8 / timing 6 / pd 8） |
| exit 2 (error) | artifact 损坏 → `escalate-user`，不要静默放行 |

## 资源索引
- scripts（共享于 `_gate_common/`）：`gate_runner.py`（引擎）、`render_gate_config.py`（描述器）
- references：`asap7_cadence_signoff_list.md`（三角签核策略）
- Gotcha：`gate_field_coupling.md`（schema↔gate 耦合契约）
