---
name: bb-invoke-genus
description: "Cadence Genus 25.12 逻辑综合 → ASAP7 NLDM 门级网表（多 V_T、PLE）。Stage-0 candidate-first：写 run-local logic candidate（不覆盖 canonical），可验证 strategy levers（dont_use/clock-gating，retiming 默认禁用），native 单位归一化（ps→ns），native power report 指针。Workflow: (1) render TCL (--candidate-dir + strategy); (2) run genus -files; (3) parse (--time-unit 1ps --build-id --candidate-netlist-sha)。触发：(1) bba-guru-synthesis 需生成 netlist；(2) PD 反馈 area/path 超标重综合；(3) 显式 /bb-invoke-genus。"
user-invocable: true
---

# bb-invoke-genus

## 职责
Cadence 逻辑综合 leaf 工具。把 SystemVerilog RTL 翻译成 ASAP7 NLDM 门级网表，开 **PLE**（物理版图估计），多 V_T 全读（SLVT/LVT/RVT），产出 **run-local logic candidate** 的门级网表 + SDF + timing/area/power QoR。

调用方：`bba-guru-synthesis`。**禁止使用**：Task / Agent / Skill。

> **Stage-0 candidate-first（核心）**：Genus 不再写 canonical `designs/<name>/synth/netlist.v`。
> 它写 run-local `--candidate-dir`（`designs/<name>/synthesis/candidates/logic/SYN-LCxxxx/genus/`）。
> canonical `synth/netlist.v` 仅由 `promote_synth_candidate.py` 在 fan-in 通过后 exact-byte 提升。
> 这消除了"每轮覆盖 canonical、`lec_match`/`wns_ns`/`netlist.v` 可能来自三个不同 candidate"的 P0 缺陷（重构计划 §4.1/S0-03）。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| file_list | path | yes | — | `file_list.f`（bb-find-module-deps 产出，一行一个 RTL 路径）|
| sdc_path | path | yes | — | `constraints/<name>.sdc`（时序参考）|
| top_module | string | yes | — | 顶层模块名 |
| **candidate_dir** | path | **Stage-0 yes** | — | `synthesis/candidates/logic/SYN-LCxxxx/genus/`。所有 Genus 输出写此目录；canonical `synth/` 不被触碰 |
| out_dir | path | legacy | — | 老 caller 用（canonical `designs/<name>/synth/`）；`candidate_dir` 优先 |
| tech_lib / lib_glob | glob | no | `$SC7P5T_28/LIB/NLDM/*TT*.lib` | ASAP7 NLDM liberty（多 V_T 自动全读）|
| tech_lef | path | no | ASAP7 tech LEF | PLE 用（`techlef_misc/asap7_tech_*.lef`）|
| cell_lef / cell_lef_glob | glob | no | `$SC7P5T_28/LEF/*.lef` | PLE cell LEF |
| enable_ple | bool | no | true | ASAP7 理想开 PLE。renderer 在 `catch` 下 best-effort 设置并打印 `BB_PLE_STATUS`（0=成功）。bba-guru-synthesis 必须验证 `ple_enabled==true`；请求了但失败（`false`）属缺陷，重综合或 escalate |
| corner | enum | no | `tt_0p77v_25c` | 综合单角；post-route 用 Tempus 三角 |
| effort | enum | no | medium | `low`/`medium`/`high` → `syn_opt` 努档 |
| **vt_allowed** | csv | no | `SLVT,LVT,RVT` | 记入 strategy provenance；`read_lib` 始终全读多 V_T |
| **vt_dont_use** | csv | no | — | cell 名清单，`syn_map` 前发 `set_db / dont_use`（真实 lever，catch-wrapped）|
| **clock_gating** | enum | no | `preserve` | `preserve`=不动；`approved_insert`=发 `lp_clock_gating_insertion`（真实 lever）|
| **retiming** | enum | no | **`disabled`** | 默认禁用（重构计划 §4.6：equivalence SEC capability 验证前不发 retiming）；`approved` 时发 + 标注需 Conformal SEC guidance |
| **build_id** | string | Stage-0 | — | `candidate_build_id`（来自 `synth_candidate.py build-id`）—— RTL/SDC/lib/strategy/Vt/PLE/blackbox 输入向量 hash，透传进 candidate report |
| **time_unit** | string | no | `1ps` | 来自 `synth_preflight` 的 `pdk.time_unit`（ASAP7=1ps）。parse 据此把 native ps slack 归一到 ns |
| **candidate_netlist_sha** | sha256 | Stage-0 | — | sealed logic candidate 的 netlist sha，写入 report 供 fan-in 校验 |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

> **Strategy 契约（重构计划 §4.6/S0-05）**：renderer 只发**可证明**的 lever（`effort`/`vt_dont_use`/
> `clock_gating`，均 catch-wrapped 不阻塞 netlist）。retiming 默认禁用。**没有** "leakage budget"
> 之类不可执行的 lever。

## Output Contract

写入 `--candidate-dir`（Stage-0）或 `--out-dir`（legacy）：

| 字段 | 说明 |
|------|------|
| `artifact_path` | **candidate** netlist（`<candidate_dir>/netlist.v`）—— 非 canonical；canonical 由 promote 提升 |
| `sdf_path` | `<candidate_dir>/<top>.sdf` |
| `script_path` | `genus_<stamp>.tcl` |
| `log_path` | `genus_<stamp>.log` |
| `valid` | bool — genus exit 0 且 netlist 存在 |
| `cell_count` | 整数，>0（schema 必需，不得为 0）|
| `area_um2` | 综合 cell 面积（µm²）+ `area_raw_unit` |
| `wns_ns` / `tns_ns` | **归一化到 ns**（ASAP7 native ps ÷1000）；`wns_raw`/`tns_raw` 保留原值 |
| `timing_unit_native` / `timing_unit_normalized` | 单位来源 + 是否已证实归一化（未知 → `normalized=false` + `wns_ns=null`，fail-closed）|
| `ple_enabled` | True=engaged（`BB_PLE_STATUS 0`）；False=requested-but-failed（缺陷）；None=未请求 |
| `candidate_build_id` | 透传的 build_id（provenance）|
| `candidate_netlist_sha256` | 透传的 candidate netlist sha |
| `power_native` | native `report_power` 指针 + 解析字段（internal/switching/leakage/total + unit；缺=null）；**verdict 归 `bb-analyze-synth-power`**，本 skill 不出 power 结论 |
| `warnings[]` | 非 fatal warning 行 |
| `error` | `null` 或 `VERSION_MISMATCH` / `GENUS_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / 具体消息 |

> 不再输出 `partial:true` 的 synth_report 片段（重构计划 §4.4/S0-04）。parse 输出的是
> `synth_implementation_report` 形状（candidate-side）；final `synth_report.json` 由
> `assemble_synth_report.py` 装配。

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_genus_tcl.py --candidate-dir <cand> --vt-dont-use <...> --clock-gating <...> --retiming disabled`
生成 `genus_<stamp>.tcl`（`read_lib` 多 V_T → `read_physical -lefs`（PLE tech+cell LEF）→ `read_hdl`/`elaborate`
→ `read_sdc` → PLE（`catch`+`BB_PLE_STATUS`）→ **strategy 块**（dont_use/clock-gating/retiming）→
`syn_gen`/`syn_map`/`syn_opt` → `write_hdl`/`write_sdf`/`report_*` 全写 `--candidate-dir`）。纯字符串拼接，不调用工具。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_genus.py --tcl <tcl> --log <log> --stamp <s> [--design <d> --run-tag <t>]`
1. `source $BB_CAD_ENV`（默认 `.claude/scripts/cadence_env.sh`）
2. 版本校验：`genus -no_gui -version` 含 `25.12`，否则 `error=VERSION_MISMATCH`
3. license：捕获 `Checking out license: Genus_Synthesis`；失败 → `LICENSE_CHECKOUT_FAILED`
4. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_GENUS genus -files <tcl> > <log> 2>&1`
5. 日志尾追加 `exit:<rc>`；`--design/--run-tag` 时写 run-manifest（`outputs[]` 指向 candidate netlist，best-effort）

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_genus.py --log <log> --out-dir <candidate_dir> --stamp <s> --top-module <top>
--design-name <name> --time-unit 1ps --build-id <b> --candidate-netlist-sha <sha> [--inputs <rtl,sdc>]`
正则提取 `Number of cells` / `Chip area` / native slack / `BB_PLE_STATUS` / `power_*` → 归一化单位 +
candidate 字段 + power_native 指针。

## 收敛 / 失败（供 bba-guru-synthesis 决策 — Stage-0 typed）

| 结果 | 动作 |
|------|------|
| `valid=true`, `timing_unit_normalized=true`, WNS≥0 (TT) | seal logic candidate（`synth_candidate.py seal-logic`）→ derive release → 进 LEC/STA/power |
| `valid=true`, WNS<0 / area 超 | **新 candidate（typed strategy diff）**：`effort=high`、`vt_dont_use` 收 SLVT、`clock_gating=approved_insert`；**retiming 保持 disabled** 直到 equivalence capability 验证（重构计划 §4.6）。消耗 design_iteration（上限 6）|
| `timing_unit_normalized=false` | fail-closed：不信任该 run 的 timing；查 report/lib 单位头，不靠文件名 `_ns` 猜 |
| `ple_enabled=false`（请求了但失败）| 缺陷：用正确 `set_db` attribute 路径重综合或 escalate；**不得**静默放行 non-PLE 网表 |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user`（license 不可自动修复；**不消耗 design_iteration**）|
| `error=GENUS_TIMEOUT` | 层次综合或加超时（setup revision，非新 candidate）|
| `ERROR ... [LINT]/unresolved` | RTL 问题 → `rtl-needs-fix`（带 genus log 行号）|
| `ERROR ... cannot find library` | 检查 Liberty 是否存在且 `BB_GENUS_LIB_GLOB` 命中（见 Gotcha）|
| parser 失败 | parser-only retry（不重跑 EDA）|

> canonical `synth/netlist.v` **永远**由 `promote_synth_candidate.py` 在 fan-in 后 exact-byte 提升 —— Genus/parse 不写 canonical。

## 资源索引
- scripts：`render_genus_tcl.py`（candidate-dir + strategy）/ `run_genus.py`（candidate-aware manifest）/ `parse_genus.py`（单位归一化 + power_native + candidate 字段）
- references：`genus_tcl_template.md`、`asap7_libs.md`
- Gotcha：`genus_pitfalls.md`（PLE 缺失、license、Liberty 缺失/未准备、多 V_T 读法、candidate-dir 不写 canonical）
