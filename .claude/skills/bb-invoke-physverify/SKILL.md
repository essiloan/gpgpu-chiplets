---
name: bb-invoke-physverify
description: "物理验证入口（in-design DRC/connectivity；可升级到 Pegasus/Calibre deck）：替代开源 magic-DRC + klayout-DRC + netgen-LVS 的 harness 位置。⚠️ 本机无 standalone Pegasus/Calibre，默认只跑 Innovus 内建 verify_drc + verifyConnectivity + verifyGeometry；逻辑等价委托给 bb-invoke-conformal，不等于 foundry physical LVS。带 --deck innovus|pegasus|calibre 开关（默认 innovus），deck=pegasus/calibre 但二进制缺失时返回 DECK_BINARY_NOT_INSTALLED。Workflow: (1) render Innovus TCL; (2) run via innovus -no_gui -files; (3) parse DRC/连接性。触发场景：(1) bba-guru-pd routed 后做 in-flow DRC/connectivity；(2) streamOut GDS 前查 DRC；(3) 显式 /bb-invoke-physverify。"
user-invocable: true
---

# bb-invoke-physverify

## 职责
Cadence 物理验证 leaf 工具。替换开源 Babel 的 `magic-DRC` + `klayout-DRC` + `netgen-LVS` 三件套在 harness 中的位置，但默认 deck=`innovus` 只表示 in-design DRC/connectivity，不表示 foundry physical LVS/DRC signoff。

**⚠️ 本机现实**：standalone **Pegasus / Calibre / Assura 都没装**。所以：
- **DRC 主引擎 = Innovus 内建** `verify_drc` + `verifyConnectivity` + `verifyGeometry`
- **逻辑等价 = bb-invoke-conformal**（RTL↔netlist 等价）
- **`--deck innovus|pegasus|calibre`** 开关默认 `innovus`；选 `pegasus`/`calibre` 但二进制缺失 → 返回 `valid=false, error=DECK_BINARY_NOT_INSTALLED`，并把升级路径写进 report

调用方：`bba-guru-pd`（post-route，streamOut 前/后）。**禁止使用**：Task / Agent / Skill。

> Innovus `verify_drc` 是 in-flow DRC（检查 Innovus 自己的 routing 是否合规），**不等同于** Pegasus/Calibre 的 GDS-level sign-off DRC（检查最终流片 GDS）。两者差距在 Gotcha 详述。本 skill 跑的是 in-flow DRC；GDS-level sign-off 需 Pegasus/Calibre（未装）。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| innovus_enc | path | yes* | — | Innovus `saveDesign` 产出的 `<name>.enc`（优先）|
| gds_path | path | no | — | GDS（deck=pegasus/calibre 时需要，本机不跑）|
| top_module | string | yes | — | 顶层模块名 |
| design_name | string | yes | — | path key `designs/<name>/pd/verify/` |
| deck | enum | no | `innovus` | `innovus` / `pegasus` / `calibre` |
| mode | enum | yes | — | `drc` / `lvs`（lvs 实际委托 bb-invoke-conformal）|
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

*`innovus_enc` 在 deck=innovus 时必需。

## Output Contract

写入 `designs/<name>/pd/verify/`：

| 字段 | 说明 |
|------|------|
| `drc_report` | `drc_<stamp>.rpt`（Innovus `verify_drc` 报告）|
| `conn_report` | `conn_<stamp>.rpt`（`verifyConnectivity` 报告）|
| `script_path` | `physverify_<stamp>.tcl` |
| `log_path` | `physverify_<stamp>.log` |
| `deck` | 实际跑的 deck（innovus）或拒绝的 deck（pegasus/calibre）|
| `drc_violations` | int — DRC 违例数（`verify_drc` 报告）|
| `connectivity_ok` | bool — `verifyConnectivity` 全连通 |
| `geometry_ok` | bool — `verifyGeometry` 通过 |
| `clean` | bool — `drc_violations==0 && connectivity_ok && geometry_ok` |
| `valid` | bool — innovus exit 0 且报告存在 |
| `error` | `null` / `VERSION_MISMATCH` / `PHYSVERIFY_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / `DECK_BINARY_NOT_INSTALLED` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_physverify_tcl.py`
- deck=innovus：生成 `physverify_<stamp>.tcl`（`restoreDesign <enc>` → `verify_drc -report drc.rpt` → `verifyConnectivity -report conn.rpt` → `verifyGeometry -report geom.rpt`）
- deck=pegasus/calibre：只生成一份文档化的 deck-调用注释块（实际由 run 阶段拒绝）
- mode=lvs：注释标注「逻辑等价委托 bb-invoke-conformal」；TCL 仍跑 connectivity（物理连通性）

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_physverify.py`
1. `source $BB_CAD_ENV`
2. deck=pegasus/calibre：探测二进制（`command -v pegasus` / `calibre`）；缺失 → `error=DECK_BINARY_NOT_INSTALLED`（不调 license）
3. 版本校验：`innovus -version` 含 `25.12`
4. license：失败 → `LICENSE_CHECKOUT_FAILED`
5. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_PHYSVERIFY innovus -no_gui -files <tcl> > <log> 2>&1`
6. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_physverify.py` 数 `verify_drc` 报告违例数、`verifyConnectivity` 状态 → `physverify_<stamp>.json`。

## 收敛 / 失败（供 bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `clean=true` | 接受，进 Innovus streamOut|
| `drc_violations` > 0 | Innovus routing 违规 → 返回 `failure.class=DESIGN_LOCAL` + 路由修复 change_request（implementation owner）。iteration policy 归 bba-guru-pd 统一（§13.2），skill 不自定 iter 上限。|
| `connectivity_ok=false` | 有 dangling net / 未连 port → 查 `conn_<stamp>.rpt` 修 floorplan/pin |
| `error=DECK_BINARY_NOT_INSTALLED` | 用户要 GDS-level sign-off → 需装 Pegasus/Calibre（`escalate-user`），否则接受 Innovus in-flow DRC |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user` |
| `error=PHYSVERIFY_TIMEOUT` | 大设计：分层次 DRC，或加大超时 |
| mode=lvs 且逻辑层有疑问 | 调 bb-invoke-conformal（本 skill 只验物理连通）|

## 资源索引
- scripts：`render_physverify_tcl.py` / `run_physverify.py` / `parse_physverify.py`
- references：`asap7_verify_decks.md`（Innovus verify_* 命令 + Pegasus/Calibre 升级文档）
- Gotcha：`physverify_pitfalls.md`（无 standalone Pegasus → 用 Innovus；in-flow vs sign-off DRC 差异）
