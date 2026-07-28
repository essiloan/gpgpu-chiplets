---
name: bb-invoke-tempus
description: "Cadence Tempus 签核 STA。⚠️ 本机无独立 tempus 二进制 —— sign-off STA 经 Innovus 集成时序（extractRC + timeDesign + report_timing + MMMC）执行。带 --engine innovus|tempus 开关（默认 innovus）；tempus 引擎渲染标准 tempus.tcl（read_mmmc/read_netlist/init_design/report_timing）作为有 license 时的升级路径。触发场景：(1) bba-guru-synthesis 综合后查 timing；(2) bba-guru-pd 布线后跑三角 signoff；(3) 显式 /bb-invoke-tempus。"
user-invocable: true
---

# bb-invoke-tempus

## 职责
Cadence 签核 STA leaf 工具。把门级网表（synth 模式）或已 route 的 Innovus 设计（post_pd 模式）喂给时序引擎，跨 ASAP7 三角（`ss_0p72v_100c` / `tt_0p77v_25c` / `ff_0p88v_m40c`）跑 setup + hold，产出每角 WNS/TNS 与全局 `timing_met`。

调用方：`bba-guru-synthesis`（synth 模式）、`bba-guru-pd`（post_pd 模式）。**禁止使用**：Task / Agent / Skill。

> **⚠️ 现实约束**：本机 **没有独立 `tempus` 二进制**（见 `.claude/references/cadence_tool_versions.md`）。签核 STA 走 **Innovus 集成时序**（`extractRC` + `timeDesign` + `report_timing` + MMMC）。本 skill 因此带 `--engine innovus|tempus` 开关：
> - **`innovus`（默认）**：渲染 `innovus_timing.tcl`，加载已存的 `<name>.enc` 设计，跨 3 角 `extractRC`+`timeDesign`+`report_timing`，写 `setup.rpt`/`hold.rpt`。**真正能跑的路径。**
> - **`tempus`**：渲染标准 `tempus.tcl`（`read_mmmc mmmc.tcl; read_netlist; init_design; report_timing`）—— 有独立 Tempus license 时的**文档化升级路径**，当前机回退到 `innovus`（`ENGINE_NOT_FOUND` → 自动 fallback 由调用方决定）。
>
> 这是 cadence_harness 对旧开源 STA flow 的 Cadence timing 替代。MMMC recipe 见 `.claude/references/asap7_cadence_corners.md`。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| design_name | string | yes | — | 路径 key + `<name>.enc` 名（`designs/<name>/pd/<name>.enc`）|
| top_module | string | yes | — | 顶层模块名 |
| netlist | path | engine=tempus 必填 | — | 门级网表（Genus `netlist.v`）|
| sdc_path | path | engine=tempus 必填 | — | `constraints/<name>.sdc` |
| enc_dir | path | engine=innovus 必填 | `designs/<name>/pd/<name>.enc` | Innovus 存盘设计 |
| mode | enum | no | `synth` | `synth`（单角 TT，无 SPEF）\| `post_pd`（3 角 + Quantus SPEF）|
| spef_path | path | post_pd 可选 | — | Quantus SPEF（post_pd 强烈建议；缺则告警）|
| engine | enum | no | `innovus` | `innovus`（默认，本机可用）\| `tempus`（升级路径）|
| corners | list | no | synth `["tt_0p77v_25c"]`；post_pd 三角 | PVT 列表（见 MMMC recipe）|
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

## Output Contract

写入 `designs/<name>/synth/`（synth）或 `designs/<name>/pd/`（post_pd）：

| 字段 | 说明 |
|------|------|
| `artifact_path` | post_pd: `designs/<name>/pd/timing_signoff.json` / synth: `designs/<name>/synth/sta_<stamp>.json`；引擎产物另含 `setup.rpt`/`hold.rpt` |
| `tcl_path` | `innovus_timing.tcl` 或 `tempus.tcl`（+ `mmmc.tcl`）|
| `log_path` | `tempus_<stamp>.log`（innovus 引擎即 innovus 日志）|
| `wns_ns` | float — 最差 view 的 **setup** WNS（ns，归一化；负=违例）|
| `tns_ns` | float — 全 view setup TNS 之和 |
| `timing_met` | bool — 所有 view setup **且** hold 均 met |
| `corners` | legacy: `[{corner, wns_ns, tns_ns, timing_met, hold:{wns_ns,tns_ns,violating_paths,parse_ok}}]` |
| **`views`** | **Stage-0（重构计划 §4.3/S0-02）**：`[{mode, corner, setup:{wns_ns,tns_ns,violating_paths,parse_ok}, hold:{...}}]` —— setup 与 hold **分立**。`hold.parse_ok` 必须 true；缺失 hold 不能构造 0-slack pass |
| **`hold_separated`** | bool — 每个 view 都有可解析的 hold 报告（synth gate 检查）|
| **`timing_unit_native` / `timing_unit_normalized`** | **Stage-0**：native 单位（Innovus `WNS (ns)` 头）+ 是否已归一化（未知 → `normalized=false` + `wns_ns=null`，fail-closed，重构计划 §4.22/S0-16）|
| **`engine_actual` / `stage_claim`** | `innovus-integrated` / `pre-layout`（synth 模式）—— 非 routed signoff 语义 |
| `valid` | bool — 引擎 exit 0 且每角 setup slack 可解析（hold 缺失 → `valid` 仍可 true 但 `hold_separated=false`，gate 拒绝）|
| `error` | `null` 或 `VERSION_MISMATCH` / `TEMPUS_TIMEOUT` / `ENGINE_NOT_FOUND` / `TIMING_PARSE_FAILED` / `TIMING_VIOLATED` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_tempus_tcl.py`
- `engine=innovus`（默认）→ 渲染 `innovus_timing.tcl`：`restoreDesign <enc_dir>` → `extractRC`（Quantus）→ 每 MMMC 角 `set_analysis_view` + `timeDesign`（setup）/ `timeDesign -hold` + `report_timing > setup_<corner>.rpt` / `hold_<corner>.rpt`，角间 `puts "=== CORNER <name> ==="`。synth 模式跳过 `extractRC`（无 SPEF）。
- `engine=tempus` → 渲染 `tempus.tcl`（`read_mmmc mmmc.tcl; read_netlist; init_design; report_timing -delay_type max/min`）+ `mmmc.tcl`（嵌入 `references/mmmc_recipe.md` 的 `create_corner`/`update_corner` 块）。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_tempus.py`
1. `source $BB_CAD_ENV`
2. 版本校验：`engine=tempus` → `tempus -version`；`engine=innovus` → `innovus -version` 含 `25.12`。缺二进制 → `ENGINE_NOT_FOUND`（tempus 引擎当前机预期命中）。
3. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_TEMPUS <engine> [-no_gui] -files <tcl> > <log> 2>&1`（tempus 引擎 `tempus -files`；innovus 引擎 `innovus -no_gui -files`）
4. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_sta.py` 按 `=== CORNER <name> ===` 分段，每角**分别**读 `setup_<corner>.rpt` 与 `hold_<corner>.rpt`（Stage-0 setup/hold 分立，不再拼接后只解析第一组）→ 每 view `{mode, corner, setup:{wns_ns,tns_ns,violating_paths,parse_ok}, hold:{...}}`，缺 hold 报告 → `hold.parse_ok=false` → `hold_separated=false`（gate 拒绝）。native 单位（Innovus `WNS (ns)` 头）归一化到 ns，未知 → `timing_unit_normalized=false` + `wns_ns=null`（fail-closed）。输出 `views[]` + legacy `corners[]` + `timing_unit_normalized` + `engine_actual=innovus-integrated` + `stage_claim=pre-layout` → `timing_signoff.json`（post_pd）或 `sta_<stamp>.json`（synth）。

## 收敛 / 失败（供 bba-guru-synthesis / bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `timing_met=true` | 进入下一阶段（PD / sign-off）|
| `valid=true`, `timing_met=false` (synth) | 返回 timing evidence + suggested `failure.class`（逻辑路径→`DESIGN_UPSTREAM_SYNTH`，物理路径→implementation 的 ECO change_request）。iteration policy 归 bba-guru-pd 统一（§13.2），skill 不自定 iter 上限。|
| `valid=true`, `timing_met=false` (post_pd) | 开 `synth-needs-fix`（带 worst corner + critical path）|
| `error=ENGINE_NOT_FOUND` (tempus) | 返回 `CAPABILITY` failure；engine 回退由 coordinator/preflight 决策，**不 silent fallback**（§13.5；见 Gotcha #1）|
| `error=VERSION_MISMATCH` | 修 `cadence_env.sh`（见 Gotcha）|
| `error=TEMPUS_TIMEOUT` | 三角串行太慢 → 拆角并行 / 加超时 |
| `error=TIMING_PARSE_FAILED` | 某角 slack 解析失败 → 视为 timing 不 met（fail-closed）|
| post_pd 缺 SPEF | 仅告警（用 Innovus 内部 RC 估），但精度下降，建议先跑 Quantus |

## 资源索引
- scripts：`render_tempus_tcl.py` / `run_tempus.py` / `parse_sta.py`
- references：`mmmc_recipe.md`（`create_corner`/`update_corner` MMMC TCL）
- Gotcha：`tempus_pitfalls.md`（engine-not-found 回退、SPEF 必需、corner 分隔符约定、Innovus `timeDesign` vs Tempus `report_timing`）
