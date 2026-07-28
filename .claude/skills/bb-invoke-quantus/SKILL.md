---
name: bb-invoke-quantus
description: "通过 Innovus wrapper 调用 Cadence Quantus QRC/extractRC 做寄生参数提取（RC/RC*C），产出 SPEF 供 Innovus timing/rail-analysis 使用。Chiplet_Server 上 direct quantus 不在 PATH，安装树内 binary 直接运行缺 wrapper 库环境；本 skill 必须走 `innovus -no_gui -files`。Workflow: (1) render TCL; (2) run via Innovus; (3) parse SPEF + RC summary。触发场景：(1) bba-guru-pd routed 后做 post-route SPEF；(2) timing/rail-analysis 需要独立 SPEF；(3) 显式 /bb-invoke-quantus。"
user-invocable: true
---

# bb-invoke-quantus

## 职责
Cadence 寄生提取 leaf 工具。从 routed DEF/GDS 提取 R/C/RC 网表（`.spef`），给 Innovus timing、Innovus rail-analysis、以及 future standalone Tempus/Voltus 用。

**两条路径**：
- **Innovus 内部** `extractRC` —— PD 流程中用，结果与 sign-off 一致（ASAP7 PDK 直接给了 qrcTechFile，目的就是让两者一致）
- **本 skill（post-route QRC）** —— 每 corner 绑定独立 qrcTechFile，产出独立 SPEF，作为 timing/rail-analysis 的输入

> 2026-07-07 实测：`quantus` 不在 PATH；安装树内 direct `quantus` 因缺少 wrapper library path（`libzmq.so.5`）失败。必须通过 `/data/eda_tools/z_cadence/bin/innovus` wrapper 运行 `setExtractRCMode` / `extractRC` / `write_spef`。standalone `quantus` 是升级路径。

调用方：`bba-guru-pd`（post-route）。**禁止使用**：Task / Agent / Skill。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| innovus_enc | path | yes* | — | Innovus `saveDesign` 产出的 `<name>.enc`（优先）|
| def_path | path | no | — | 备选：routed DEF（enc 不可用时）|
| lef_files | glob | no | ASAP7 LEF | 配合 def_path 用 |
| qrc_tech_file | path | yes | — | server r28 default: `$BB_ASAP7_QRC_TECH_FILE` (`qrcTechFile_typ03_scaled4xV06`); override per corner only when calibrated QRC files exist |
| top_module | string | yes | — | 顶层模块名 |
| design_name | string | yes | — | path key `designs/<name>/pd/` |
| corner | enum | yes | — | `tt_0p77v_25c` / `ss_0p72v_100c` / `ff_0p88v_m40c` |
| effort | enum | no | medium | `low`/`medium`/`high` |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

*`innovus_enc` 与 `def_path` 二选一，前者优先。

## Output Contract

写入 `designs/<name>/pd/`：

| 字段 | 说明 |
|------|------|
| `spef_path` | `<design_name>_<corner>.spef`（签核 SPEF）|
| `rc_summary` | dict：`{net_count, total_caps_pf, total_res_kohm, extraction_engine, effort}` |
| `report_path` | `qrc_<stamp>.txt`（extractRC 摘要）|
| `script_path` | `quantus_<stamp>.tcl` |
| `log_path` | `quantus_<stamp>.log` |
| `corner` | 提取角 |
| `valid` | bool — innovus exit 0 且 SPEF 存在且 size > 0 |
| `error` | `null` 或 `VERSION_MISMATCH` / `QUANTUS_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / `QRC_TECH_FILE_MISSING` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_quantus_tcl.py` 生成 `quantus_<stamp>.tcl`：
`restoreDesign <enc>`（或 `read_def` + `read_lef`）→ `setExtractRCMode -engine postRoute -effortLevel <effort>` → `set_qrc_tech_file <qrc>` → `extractRC` → `write_spef <out>`。纯字符串拼接。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_quantus.py`
1. `source $BB_CAD_ENV`
2. 版本校验：`innovus -version` 含 `25.12`（QRC via Innovus）
3. `qrc_tech_file` 不存在 → `error=QRC_TECH_FILE_MISSING`
4. license：捕获失败 → `LICENSE_CHECKOUT_FAILED`
5. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_QUANTUS innovus -no_gui -files <tcl> > <log> 2>&1`
6. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_quantus.py` 检查 SPEF 存在 + size，正则提取 net/cap/res 摘要 → `quantus_<stamp>.json`。

## 收敛 / 失败（供 bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, SPEF size 合理 | 接受，喂给 Innovus timing/rail-analysis |
| SPEF size 异常小（< 1KB） | extractRC 没读到网表 → 检查 enc/def |
| `error=QRC_TECH_FILE_MISSING` | 按 corner 重选 qrcTechFile（见 references）|
| Tempus 用本 SPEF 与 Innovus-internal extractRC 结果差 > 5% | qrcTechFile 绑定 corner 不一致 → 见 Gotcha |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user` |
| `error=QUANTUS_TIMEOUT` | 大设计：降低 effort 或拆分层次提取 |

## 资源索引
- scripts：`render_quantus_tcl.py` / `run_quantus.py` / `parse_quantus.py`
- references：`qrc_setup.md`（TCL 结构 + 每 corner qrcTechFile 绑定 + MMMC 一致性）
- Gotcha：`quantus_pitfalls.md`（qrcTechFile per-corner、sign-off vs Innovus-internal、effort 取舍）
