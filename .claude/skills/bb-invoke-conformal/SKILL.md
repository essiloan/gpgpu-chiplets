---
name: bb-invoke-conformal
description: "调用 Cadence Conformal LEC (`lec`) 做逻辑等价性检查（RTL↔netlist 或 netlist↔netlist），替代开源流程缺失的 LEC 角色（netgen 只做 SPICE-LVS）。Workflow: (1) render do-file; (2) run lec -LPGXL -TCLmode -NOGui -Dofile; (3) parse Equivalent / NON-EQUIVALENT。触发场景：(1) bba-guru-synthesis post-synth 验证 RTL↔综合网表等价；(2) bba-guru-pd post-route 验证综合网表↔post-route 网表等价；(3) ECO 后证明仅改了那一处；(4) 显式 /bb-invoke-conformal。"
user-invocable: true
---

# bb-invoke-conformal

## 职责
Cadence 等价性检查 leaf 工具。用形式化方法证明 **golden**（RTL 或综合网表）与 **revised**（综合网表或 post-route 网表）在组合逻辑上完全等价 —— 这是签核流必须通过的硬门，**开源 Babel 没有等价工具**（netgen 只做 SPICE-vs-netlist 的 LVS，不证明逻辑等价）。

调用方：`bba-guru-synthesis`（post-synth：RTL vs netlist.v）+ `bba-guru-pd`（post-route：netlist.v vs routed.def 导出的网表）。**禁止使用**：Task / Agent / Skill。

> 这是 cadence_harness 相对开源 Babel 的 **3 个新增商业工具能力之一**（另两个：JasperGold 形式验证、Innovus rail-analysis）。Conformal 只证明逻辑等价；它可以与 Innovus `verifyConnectivity` 一起形成 research-flow surrogate，但不能替代 Pegasus/Calibre/foundry deck 物理 LVS。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| **golden_file_list** | path | **Stage-0**（二选一）| — | **多文件 RTL `.f`**（重构计划 §4.2/S0-01）。renderer 有序展开（递归 `-f`、`+incdir`、`-define`），发一行 `read_design -golden -verilog <f1> <f2> …`（TCLmode-safe）+ `set_define` 块；写 sidecar `lec_<stamp>_golden_manifest.json`（`golden_hash`）|
| golden_netlist | path | legacy（二选一）| — | 单文件金参考（RTL `.sv/.v` 或综合网表）。与 `golden_file_list` 互斥 |
| **golden_defines** | csv | no | — | `NAME[=val]` 定义（配合 `golden_file_list`）|
| **golden_top** | string | no | — | 金参考顶层（记入 manifest）|
| revised_netlist | path | yes | — | 待验：综合网表或 post-route 网表 |
| top_module | string | yes | — | 顶层模块名（`elaborate`/`set_top` 用）|
| design_name | string | yes | — | path key `designs/<name>/lec/` |
| golden_format | enum | no | auto（按后缀）| `sv` / `verilog` / `vhdl`；不填按扩展名推断 |
| revised_format | enum | no | auto | 同上 |
| blackbox_list | path | no | — | 黑盒模块清单（FakeRAM2.0 等），每行一个模块名 |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

> **Stage-0 file-list 契约（核心）**：post-synth LEC 的 golden 是**多文件 RTL**，不是单个 `.f`
> 被当成一个 verilog 源。`--golden-file-list rtl/file_list.f` 是 Stage-0 路径；老 caller 用
> `--golden-netlist`（单文件）。重构计划 §4.2/S0-01：旧 renderer 把 `.f` 当 verilog 源是 workflow blocker。

## Output Contract

写入 `designs/<name>/lec/`：

| 字段 | 说明 |
|------|------|
| `report_path` | `designs/<name>/lec/lec_<stamp>.txt`（Conformal verification report）|
| `script_path` | `lec_<stamp>.do`（LEC do-file）|
| `log_path` | `lec_<stamp>.log` |
| `golden_manifest_path` | **Stage-0**：`lec_<stamp>_golden_manifest.json`（展开源清单 + `golden_hash`，供 equivalence report provenance）|
| `match` | bool — `Equivalent` 且无非等价点 且 `revised_hash` == 当前 release candidate netlist sha |
| `equivalent_points` | 等价比较点数（int）|
| `non_equivalent_points` | 非等价比较点数（int，>0 即 mismatch）|
| `unmapped_points` / `aborted_points` | **Stage-0 分立**：未映射/证明中断（通常 setup/blackbox/guidance 问题，非真 mismatch）|
| `golden_hash` / `revised_hash` | **Stage-0**：sha256；`revised_hash` 必须 == release candidate netlist sha（fan-in 校验）|
| `failure_subtype` | **Stage-0 typed**：`setup_modeling_mismatch` / `blackbox_undeclared` / `library_mapping_error` / `true_logic_mismatch`（决定 sole routing owner）|
| `discrepancies[]` | 非等价点 / 未比较点摘要（前 20 条）|
| `valid` | bool — report 已写出 且 非 license/timeout 失败。**NON-EQUIVALENT 也算 valid**（工具跑完、只是发现 mismatch，rc≠0）|
| `error` | `null` 或 `VERSION_MISMATCH` / `LICENSE_CHECKOUT_FAILED` / `CONFORMAL_TIMEOUT` / `LEC_NON_EQUIVALENT` / `LEC_RUN_FAILED_NO_REPORT` / `LEC_UNCLEAN_EXIT` |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_conformal_do.py --golden-file-list rtl/file_list.f --golden-top <top> --golden-defines <...> --revised-netlist <rc_netlist>`（或 `--golden-netlist <single>` legacy）生成 `lec_<stamp>.do`（黑盒 `set_black_box` → `read_design -golden/-revised`（单行无 Tcl 大括号；golden 多文件时一行列全部展开源 + `set_define`）→ `set_system_mode lec` → `add_compared_points -all` → `compare` → Tcl 模式 `redirect <file> { report_verification / report_compare_data / report_statistics }`）+ sidecar `lec_<stamp>_golden_manifest.json`。纯字符串拼接，不调用工具。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_conformal.py`
1. `source $BB_CAD_ENV`（默认 `.claude/scripts/cadence_env.sh`）
2. 版本校验：`lec -version` 含 `25.20`，否则 `error=VERSION_MISMATCH`
3. license：本机 `lec` = AI-STUDIO build，默认 checkout 的 `CFMA_Basic` feature **未授权** → 必须加 `-LPGXL` checkout 已授权的 `Conformal_Low_Power_GXL`；缺它则 rc=127 → `LICENSE_CHECKOUT_FAILED`
4. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_CONFORMAL lec -LPGXL -TCLmode -NOGui -Dofile <dofile> </dev/null > <log> 2>&1`
   - `-LPGXL`：checkout `Conformal_Low_Power_GXL`（绕过缺失的 `CFMA_Basic`）
   - `-TCLmode`：AI-STUDIO build 默认解释器连 `puts` 都 `Unknown command`，必须在 Tcl 模式下 classic LEC 命令才生效
   - `</dev/null`：Tcl 模式 `exit` 会在 stdin 关闭时弹确认框；EOF 干净退出 rc=0（do-file 末尾不放 `exit`）
5. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_conformal.py`
- 先剔除 compare 进度行（`// 100% Comparing … 0 Non-equivalent`），避免把进度误判为 NON-EQUIVALENT 横幅或把 "100" 当作等价点数。
- 用锚定的 verdict-row 扫描（行首 `Equivalent`/`Non-equivalent` + 数字）计数，避开大小写与子串陷阱。
- `valid = report 已写 且 非 license/timeout`（**NON-EQUIVALENT 也算 valid**，rc=18）；`match = valid 且 Equivalent 且 non_equivalent_points==0 且 unmatched_points==0`。

## 收敛 / 失败（供 bba-guru-synthesis / bba-guru-pd 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `match=true` | 接受网表，下游继续（综合→PD，或 PD→signoff）|
| `valid=true`, `match=false`, `error=LEC_NON_EQUIVALENT` | **先看 `failure_subtype` 再路由**（重构计划 §4.12，typed）：`setup_modeling_mismatch`/`blackbox_undeclared`/`library_mapping_error` → **equivalence setup revision**（修 filelist/blackbox/guidance，**非 design iteration**）；`true_logic_mismatch` → 真 mismatch，回上游（post-synth → `synth-needs-fix`/`rtl-needs-fix` joint triage；post-route → `pd-needs-fix`）。附 `discrepancies[]` 取证。**勿当 "工具没跑完" 重试** |
| `unmapped_points>0` / `aborted_points>0` | setup/proof 问题（非真 mismatch）：一次 setup revision（blackbox/guidance/defines），**不加 broad don't-care** |
| `discrepancies[]` 含黑盒未声明 | 补 `blackbox_list`（FakeRAM2.0 / IO cell）后重跑（属 setup revision）|
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user`：`Conformal_Low_Power_GXL` license 失效（正常情况 `-LPGXL` 已 checkout 它；失效即 license-admin 问题，不可自动修复）|
| `error=CONFORMAL_TIMEOUT` | 大设计：关 `-tree` 容器拆分，或加大超时 |
| `error=LEC_RUN_FAILED_NO_REPORT` | `lec` 崩溃未写 report → 查 log，escalate-user |
| `ERROR ... cannot read design` | 格式标志错误（`-sv` vs `-verilog`）→ 改 `--golden-format` |

## 资源索引
- scripts：`render_conformal_do.py` / `run_conformal.py` / `parse_conformal.py`
- references：`lec_do_file.md`（do-file 结构 + 关键 LEC 命令）
- Gotcha：`conformal_pitfalls.md`（golden vs revised 方向、黑盒处理、未比较点、license）
