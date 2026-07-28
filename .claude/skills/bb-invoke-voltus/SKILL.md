---
name: bb-invoke-voltus
description: "调用当前服务器可用的 Cadence Innovus rail-analysis 做功耗 / IR drop / current-density evidence（static 或 dynamic）。standalone voltus 在 Chiplet_Server 上未发现；skill 名称保留为 bb-invoke-voltus 以兼容 workflow。Workflow: (1) render Innovus rail TCL; (2) run via Innovus wrapper; (3) parse IR/power/current-density evidence。触发场景：(1) bba-guru-pd routed 后做 rail/power closure；(2) 时序崩怀疑 IR；(3) 显式 /bb-invoke-voltus。"
user-invocable: true
---

# bb-invoke-voltus

## 职责
Cadence 功耗 / IR drop / current-density leaf 工具。当前 `Chiplet_Server` 的执行引擎是
**Innovus 25.12 rail-analysis**，不是 standalone `voltus`：
- **静态 IR drop** — 电源网格电阻压降（无开关活动）
- **动态 IR drop** — 基于开关活动（VCD/FSDB）的瞬态压降
- **功耗拆解** — switching + internal + leakage
- **current-density / EM evidence** — 通过 `report_power_rail_results -plot jpeak|jrms` 等 rail 报告提供；若无法解析明确违例数，不能把缺失证据当成 0

**ASAP7 V_DD=0.7V 对 IR drop 极其敏感** → rail-analysis 是 research-flow 必跑项，开源 Babel 完全没有这类 IR evidence。

> 2026-07-07 通过 `ssh Chiplet_Server` 实测：`voltus` 不在 PATH；`report_em` 在 Innovus
> 中无 help/unknown；`analyze_rail` 签名为 `analyze_rail <name> -type {domain net}
> -output <dir>`。因此本 skill 生成的是 Innovus rail-analysis Tcl。standalone Voltus 是后续
> license/安装到位后的升级路径。

调用方：`bba-guru-pd`（post-route）。**禁止使用**：Task / Agent / Skill。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| innovus_enc | path | yes | — | Innovus `saveDesign` 产出的 `<name>.enc`（含 DEF + 网表 + 约束）|
| spef | path | yes | — | bb-invoke-quantus 产出的 SPEF（寄生，IR 计算必需）|
| liberty | glob | yes | — | ASAP7 NLDM liberty（多 V_T，按 corner 选 TT/SS/FF）|
| top_module | string | yes | — | 顶层模块名 |
| design_name | string | yes | — | path key `designs/<name>/pd/power/` |
| mode | enum | yes | — | `static` / `dynamic` |
| activity_file | path | no | — | VCD/FSDB（**mode=dynamic 必需**）|
| corner | enum | no | `tt_0p77v_25c` | 单角分析（IR 选 worst 即 SS）|
| vdd | float | no | 0.7 | ASAP7 nominal VDD（IR 阈值基准）|
| power_net | string | no | `VDD` | `set_rail_analysis_domain -pwrnets` / `create_power_pads -net` |
| ground_net | string | no | `VSS` | `set_rail_analysis_domain -gndnets` |
| rail_domain | string | no | `core_power` | `analyze_rail <domain> -type domain` |
| accuracy | enum | no | `xd` | Innovus `set_rail_analysis_mode -accuracy xd|hd` |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

## Output Contract

写入 `designs/<name>/pd/power/`：

| 字段 | 说明 |
|------|------|
| `report_path` | `power_<stamp>.txt`（Innovus `report_power` 摘要报告）|
| `script_path` | `voltus_<stamp>.tcl` |
| `log_path` | `voltus_<stamp>.log` |
| `engine` | `innovus_rail_analysis` |
| `mode` | `static` / `dynamic` |
| `ir_drop_mv` | worst IR drop（mV，越低越好；门限见收敛）|
| `em_violations` | EM/current-density 违例数（int）；无法解析时为 `null`，不得当作 0 |
| `em_evidence_status` | `parsed` / `unparsed` |
| `power_mw` | dict：`{switching, internal, leakage, total}`（mW）|
| `rail_report_paths` | `rail_ir_<stamp>.rpt` / `rail_jpeak_<stamp>.rpt` / `rail_jrms_<stamp>.rpt` 等 |
| `valid` | bool — innovus exit 0 且报告存在 |
| `error` | `null` 或 `VERSION_MISMATCH` / `VOLTUS_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / `ACTIVITY_FILE_MISSING` / `RAIL_REPORT_MISSING` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_voltus_tcl.py` 生成 `voltus_<stamp>.tcl`：
`restoreDesign <enc>` → `read_lib <liberty>` → `read_spef` → (dynamic: `read_activity_file <file> -format VCD/FSDB`) →
`set_rail_analysis_domain -pwrnets {VDD} -gndnets {VSS}` →
`set_rail_analysis_mode -method static|dynamic -accuracy xd` →
`create_power_pads -net {VDD} -auto_fetch` →
`analyze_rail <domain> -type domain -output rail_<stamp>` →
`report_power` / `report_power_rail_results -plot ir|jpeak|jrms`。纯字符串拼接。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_voltus.py`
1. `source $BB_CAD_ENV`
2. 版本校验：`innovus -version` 含 `25.12`（当前执行引擎），否则 `error=VERSION_MISMATCH`
3. mode=dynamic 但无 activity_file → 直接 `error=ACTIVITY_FILE_MISSING`（不浪费 license）
4. license：捕获失败 → `LICENSE_CHECKOUT_FAILED`
5. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_VOLTUS innovus -no_gui -files <tcl> > <log> 2>&1`
6. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_voltus.py` 正则提取 worst IR drop（mV）、EM/current-density 违例、power 拆解 → `voltus_<stamp>.json`。解析器不会把缺失 EM 证据默认为 0。

## 收敛 / 失败（供 bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `ir_drop_mv` < 35mV (5%×0.7V), `em_violations == 0`, `power_mw.total` 是数值 | 接受，IR soft budget clean |
| `valid=true`, `ir_drop_mv` ≥ 35mV, `em_violations == 0` | 可进入 research-flow gate，但必须记录 warning；返回 IR hotspot evidence + PDN change_request（floorplan owner）。iteration policy 归 bba-guru-pd 统一（§13.2），skill 不自定 iter 上限。|
| `em_violations is null` | hard fail：EM/current-density 未解析，不能当成 clean |
| `em_violations` > 0 | hard fail：违例 net 加宽或加 buffer；EM/current-density 规则见 Gotcha |
| `error=ACTIVITY_FILE_MISSING` | dynamic 模式缺 VCD → 跑 bb-invoke-xcelium 生成波形，或降级用 `mode=static` |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user` |
| `error=VOLTUS_TIMEOUT` | 大设计：拆分层次 IR，或加大超时 |

## 资源索引
- scripts：`render_voltus_tcl.py` / `run_voltus.py` / `parse_voltus.py`
- references：`voltus_flow.md`（TCL 结构 + static/dynamic 区别 + standalone voltus 升级路径）
- Gotcha：`voltus_pitfalls.md`（activity file、VDD 0.7V 敏感性、EM 规则、电源网格迭代）
