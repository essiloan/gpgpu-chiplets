---
name: bb-invoke-innovus
description: "调用 Cadence Innovus 25.12 执行统一 Place&Route（init/floorplan/place/cts/route/opt/extract/streamout/verify_drc），取代开源 Magic+QRouter+KLayout 三件套；内建 NanoRoute + ccopt + Quantus extractRC，三角 MMMC（ss/tt/ff），产出 saveDesign .enc + routed.def + GDSII + DRC/timing 报告。Workflow: (1) render TCL; (2) run innovus -files; (3) parse DRC/timing/area。触发场景：(1) bba-guru-pd 在综合网表上跑 P&R；(2) DRC/timing fail 后迭代；(3) 显式 /bb-invoke-innovus。"
user-invocable: true
---

# bb-invoke-innovus

## 职责
Cadence 统一 Place&Route leaf 工具（**Innovus 25.12-s079_1**，内含 NanoRoute + ccopt + Quantus extractRC + Voltus 内核）。一次读入 Genus 门级网表 + ASAP7 LEF/QRC + 三角 MMMC，串完 `floorplan → power → place → CTS → route → post-route opt → extractRC → timing/DRC → saveDesign → streamOut` 全流程。**取代**开源 Babel 里的 Magic（floorplan/place/DRC）+ QRouter（detail route）+ KLayout（GDS streamout）三件套；这是 cadence_harness 中**最大的一个 skill**。

调用方：`bba-guru-pd`。**禁止使用**：Task / Agent / Skill。

> Tempus standalone 本盒未装（见 `cadence_tool_versions.md`），签核 STA 走 Innovus 内建 `timeDesign` / `report_timing`（MMMC + SPEF from Quantus）；standalone Tempus 是 documented 升级路径（`bb-invoke-tempus` 共享本 skill 的 MMMC recipe）。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| netlist | path | yes | — | `designs/<name>/synth/netlist.v`（Genus 产出，PD 唯一消费路径）|
| sdc | path | yes | — | `constraints/<name>.sdc` |
| top_module | string | yes | — | 顶层模块名 |
| design_name | string | yes | — | path key `designs/<name>/pd/`、GDS → `gdsii/<name>.gds` |
| tech_lef | path | no | `$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef` | **必须先于 cell LEF**（见 Gotcha）|
| cell_lef | glob | no | `$SC7P5T_28/LEF/*.lef` | cell LEF（scaled）|
| lib_ss/lib_tt/lib_ff | glob | no | `*SS*/*TT*/*FF*.lib` | 三角 NLDM liberty（update_corner 绑定）|
| qrc_ss/qrc_tt/qrc_ff | path | no | ASAP7 qrc tech file | 三角 QRC（`create_rc_corner -qx_tech_file`）|
| corners | csv | no | `ss_0p72v_100c,tt_0p77v_25c,ff_0p88v_m40c` | MMMC 三角（命名见 `asap7_cadence_corners.md`）|
| util | float | no | 0.6 | floorplan utilization 0.0–1.0 |
| core_margin | str | no | `8 8 8 8` | 左 下 右 上，µm |
| site | string | no | `asap7sc7p5t` | floorplan site |
| action | csv | no | 全部 9 个 | 子集过滤：`init,floorplan,place,cts,route,opt,extract,streamout,verify_drc` |
| restore_design | path | no | — | 子集动作时 `restoreDesign` 已有 `.enc`（跳过 init 块）|
| floorplan_tcl | path | no | — | `bb-create-floorplan --fragment` 产出的 FRAGMENT（post-init `create_floorplan` + MAS `editPin` + `ccopt_clock_root`）；给出时在 floorplan 相位 `source` 它替代 auto floorplan/pin-spread，**保留** power planning（addRing/addStripe）；render 阶段 fail-fast 校验存在 |
| cpf | path | no | — | 可选 power intent（`init_design -init_cpf`）；单 VDD/VSS 设计可省 |
| streamout_map | path | no | `$BB_ASAP7_STREAMOUT_MAP` 或 `.claude/references/asap7_streamout.map` | GDS layer map；当 action 包含 `streamout` 时 render 阶段必须存在 |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

## Output Contract

写入 `designs/<name>/pd/` + `gdsii/`：

| 字段 | 说明 |
|------|------|
| `artifact_path` | `designs/<name>/pd/<name>.enc`（`saveDesign` 目录，含 routed DB + view definition）|
| `def_path` | `designs/<name>/pd/<name>.def`（routed.def，`defOut -floorplan -placement -routing`）|
| `gds_path` | `gdsii/<name>.gds`（`streamOut -mapFile … -merge $SC/GDS/*.gds`）|
| `script_path` | `pd/innovus_<stamp>.tcl` |
| `log_path` | `pd/innovus_<stamp>.log` |
| `valid` | bool — innovus exit 0 且 `.enc` + `.def` + `.gds` 三件齐全 |
| `drc_violations` | 整数（`verify_drc` / `timeDesign` Violation 计数；`0` = DRC clean）|
| `wns_ns` | dict per corner setup WNS，如 `{"ss_0p72v_100c": -0.12, "tt_0p77v_25c": 0.05, "ff_0p88v_m40c": 0.20}` |
| `hold_wns_ns` | dict per corner hold WNS（签核角 `ff_0p88v_m40c`）|
| `area_um2` | core cell area（`reportArea`，µm²）|
| `density` | utilization 0–1 |
| `warnings[]` | 非 fatal warning 行 |
| `error` | `null` 或 `VERSION_MISMATCH` / `INNOVUS_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / 具体消息 |

## N-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_innovus_tcl.py` 生成 `innovus_<stamp>.tcl`。`--action` 过滤后只下发请求的相位，但仍按 canonical 顺序拼接（init → floorplan → place → cts → route → opt → extract → streamout → verify_drc）。`--restore-design` 时用 `restoreDesign` 替代 init 块；`--floorplan-tcl` 时在 floorplan 相位 `source` 该 FRAGMENT（注入 MAS IO pin placement + clock root），render 阶段 fail-fast 校验文件存在。纯字符串拼接，不调用工具。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_innovus.py`
1. `source $BB_CAD_ENV`（默认 `.claude/scripts/cadence_env.sh`）
2. 版本校验：`innovus -version` 含 `25.12`，否则 `error=VERSION_MISMATCH`
3. license：捕获 Innovus license checkout 失败 → `LICENSE_CHECKOUT_FAILED`
4. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS innovus -no_gui -files <tcl> > <log> 2>&1`
5. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_innovus.py` 正则提取 `verify_drc` / `timeDesign` Violation、per-corner setup/hold WNS、`reportArea` area/density、GDS 存在性+大小 → `innovus_<stamp>.json`。

## 收敛 / 失败（供 bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, DRC=0, 三角 WNS≥0 | 接受，进 Conformal LEC + Innovus rail-analysis |
| `valid=true`, DRC>0 | `opt` 加 `-fixDRC true -fixFanoutLoad true` 重跑（max 6 iter）|
| `valid=true`, setup WNS<0 @ `ss_0p72v_100c` | `setOptMode -usefulSkew CCC`；路径仍红则回 Genus retiming/重综合 |
| `valid=true`, hold WNS<0 @ `ff_0p88v_m40c` | `optDesign -postRoute -hold`，注入 hold buffer |
| `valid=true`, congestion | 降 `util`、`setPlaceMode -congEffort high`、扩 `core_margin` |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user`（license 不可自修）|
| `error=INNOVUS_TIMEOUT` | 拆层次 / 降 util / 加 `BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS` |
| `streamOut` 缺 GDS | render 阶段先检查 `-mapFile` 是否存在；再查 `-merge $SC/GDS/*.gds` glob 是否命中（见 Gotcha）|

## 资源索引
- scripts：`render_innovus_tcl.py` / `run_innovus.py` / `parse_innovus.py`
- references：`innovus_flow_template.md`（canonical ASAP7 Innovus TCL + per-phase 命令表）、`asap7_pdn.md`（M8/M9 ring+strap 参数）
- Gotcha：`innovus_pitfalls.md`（LEF 加载序、QRC 角绑定、NanoRoute 层范围、ccopt useful skew、streamOut -merge、license）
