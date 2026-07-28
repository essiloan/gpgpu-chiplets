---
name: bb-check-lint
description: "调用 slang --lint-only（license-free 快速预检）+ JasperGold check_superlint（Superlint structural lint，primary）+ xrun -lint -elaborate fallback 检查 SV 源码。src 必须可综合（零 syntax error），tb 允许 verification constructs。三层 render→run→parse 对所有引擎 fail-closed（typed_status，只有真正 pass 才 clean=true）。发现 src error 时通过 bb-rtl-coder 自动修复重检（max 3 iter）。触发：(1) bba-guru-rtl 生成后；(2) RTL 修复重检；(3) 显式 /bb-check-lint。"
user-invocable: true

---

# bb-check-lint

## 职责

对 HDL 源码执行 lint 检查，提取所有 error / warning 至 JSON。**src 代码必须可综合**，零 error 才通过；tb 代码允许 verification constructs（covergroup 等）。不允许 waive src 错误。

- 调用者：`bba-guru-rtl`
- 禁止使用：Task / Agent / Skill

> 这是 cadence_harness 的开源 `bb-check-lint`（verible-verilog-lint）等价物。主引擎为 **JasperGold `check_superlint`**（Jasper 2026.03 Superlint API，formal 级 structural lint；**旧的 `checklint`/`report_checklint` 命令在 2026.03 已不存在**），并保留 **`xrun -lint -elaborate`** 作为 fallback（语法/可综合性 + elaboration 完成度检查）。**新增 `slang --lint-only`**（v11，license-free 的顶级 SV 前端）作为 **auto 模式下的快速 advisory 预检**（毫秒级，不耗 license，先抓 syntax/type 错），并作为独立 `slang` 引擎（CI / 无 license 时用）。

> **关键正确性契约（fail-closed，见开发规划 §4.5/§10.5）**：本 skill 的 render→run→parse 三层对**所有引擎**一律 fail-closed。渲染器**直接生成**带具体 `analyze -sv "<path>"` / `elaborate -top <top>` 行的 per-run Jasper deck（`jg_superlint_<stamp>.tcl`，路径 Tcl-safe 双引号），**不再**通过 `$env(SRC_FILES)`/`$env(TOP_MODULE)` 传源码（那是旧版把 0 份 RTL 喂给工具却报绿的 bug 根因）。JasperGold 调用为 `jaspergold -batch -tcl "$LINT_TCL"`（`-batch` 用于 headless，并在调用前清除 http(s)/all proxy 以免 session-server 无法启动）。解析器输出 typed status（`pass|fail|tool_error|not_run|partial|unknown`），**只有真正的 `pass` 才令 `clean=true`**；rc≠0 / timeout / 报告缺失或空 / analyzed≠expected / top 未 elaborate / fatal setup / 报告格式不识别 → 一律非 pass。**没有 diagnostic ≠ clean**：必须有完成证据（CSV 存在且非空 + `BB_*` completion markers + elaboration 完成）才判 pass。

> **Gate mode**：`BB_RTL_SUPERLINT_MODE=structural`（默认、必需）= structural lint + setup-complete `check_superlint -extract`，**不做 formal proof**。此模式下 auto-formal properties 为 `Unprocessed` 是预期的、不计为 error；`ERROR (ERS033): Reset information is not defined` 亦为预期 note、不判 tool_error。`BB_RTL_SUPERLINT_MODE=formal` 才对已处理 properties 做 bounded proof。

> **slang 引擎说明**：`slang --lint-only` 即使有 error 也返回 rc=0，故 gating 按**解析的 error 数**（见 parse_lint），不看 rc。auto 模式下 slang 总是先跑一次（advisory，记录 `slang_lint_<stamp>.log`），结果落在 `slang_*` 字段，不覆盖主引擎的 gate；仅当 `engine=slang` 时 slang 结果为权威 gate。engine=slang 但 slang 缺失/无文件 → `tool_error`（绝不报绿）。

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| target_dir | path | false | — | 目标目录（自动扫描所有 `.sv/.v/.vh` 文件） |
| file_list | path | false | — | `file_list.f`；显式指定检查文件列表 |
| lint_tcl | path | false | 内置 `assets/jaspergold_lint.tcl`（REFERENCE） | 渲染器据此生成 per-run 具体 Superlint deck；显式给出则作为 deck 写出路径 |
| top_module | string | false | — | JasperGold `elaborate` 顶层（提供则启用完整 Superlint；缺失则无 elaboration 完成证据，不判 full pass） |
| design_name | string | false | `<target_dir或file_list_basename>` | 设计名称 |
| stamp | string | false | `<auto>` | 时间戳 |
| lint_mode | string | false | `src_only` | `src_only` / `src_and_tb` / `tb_only` |
| engine | enum | false | `auto` | `auto` / `jaspergold` / `xrun` / `slang`。auto = slang 预检 → JasperGold Superlint（setup 失败降级 xrun）；`slang` = 仅 license-free 快速 lint（无 top 也能跑） |

**输入优先级**：
1. 若提供 `file_list` → 使用 file_list 中列出的文件
2. 若提供 `target_dir` → 自动扫描目录下所有 HDL 文件
3. 若两者都未提供 → 报错 `valid=false`

### 自动发现 HDL 文件逻辑

```bash
# src_only mode: 仅检查可综合代码
find <target_dir> -path "*/src/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort

# src_and_tb mode: 分开检查 src 和 tb
src_files=$(find <target_dir> -path "*/src/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)
tb_files=$(find <target_dir> -path "*/tb/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)

# tb_only mode: 仅检查 testbench
find <target_dir> -path "*/tb/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort
```

### 合规标准

| 代码类型 | 要求 | 允许的 constructs |
|----------|------|-------------------|
| **src（RTL）** | ✅ 必须可综合，零 syntax error | 仅 synthesizable SV |
| **tb（验证）** | ⚠️ 允许 verification constructs | covergroup, coverpoint, bins, class, program |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/rtl/lint_<stamp>.json` |
| `script_path` | `designs/<name>/rtl/lint_<stamp>.sh` |
| `log_path` | `designs/<name>/rtl/lint_<stamp>.log` |
| `errors` | `[{file,line,col,rule,msg}]` — 仅 src 文件的 syntax errors |
| `warnings` | `[{file,line,col,rule,msg}]` |
| `src_clean` | bool（src_errors==[]） |
| `tb_clean` | bool（tb 无 blocking issues） |
| `clean` | bool（src_clean && tb_clean） |
| `typed_status` | `pass\|fail\|tool_error\|not_run\|partial\|unknown`（权威判定）|
| `clean` | bool（**仅 typed_status==pass 时为 true**）|
| `status` | 兼容旧调用：`ok`（仅 pass 时）/ `error`（其余）|
| `engine` | `jaspergold` / `xrun` / `slang`（实际执行的引擎） |
| `slang_clean` | bool（slang 预检 0 error；engine=slang 时即 gate） |
| `slang_errors` | `[{file,line,col,rule,msg}]`（slang 预检发现，advisory 除非 engine=slang） |
| `valid` | bool |
| `iteration` | int（修复迭代次数，max=3） |

## 5-Phase 执行（含修复迭代）

### Phase 0 — 收集文件列表（按 lint_mode）

```bash
case "$lint_mode" in
  src_only)
    lint_files=$(find "$target_dir" -path "*/src/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)
    ;;
  src_and_tb)
    src_files=$(find "$target_dir" -path "*/src/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)
    tb_files=$(find "$target_dir" -path "*/tb/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)
    ;;
  tb_only)
    lint_files=$(find "$target_dir" -path "*/tb/*" -type f \( -name "*.sv" -o -name "*.v" \) | sort)
    ;;
esac
```

### Phase 1 — render_lint_sh

`render_lint_sh.py` 渲染三件产物到 run dir：(1) 驱动 `.sh`；(2) **具体的** per-run Jasper deck `jg_superlint_<stamp>.tcl`（内联 `analyze -sv "<path>"` + `elaborate -top <top>`，Tcl-safe 引号）；(3) `lint_meta_<stamp>.json`（expected file count / expected CSV report path / top / completion markers — parser fail-closed 依据）。

```bash
#!/bin/bash
set -uo pipefail
source $BB_CAD_ENV                       # 默认 .claude/scripts/cadence_env.sh
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY  # headless session-server

# primary: JasperGold Superlint（check_superlint，2026.03；-batch headless）
jaspergold -batch -tcl "$LINT_TCL" > jg_lint_<stamp>.log 2>&1
# deck: check_superlint -init → analyze -sv "<f>"… → elaborate -top <top>
#       → check_superlint -extract → check_superlint -report -violation -property
#         -csv -file "<csv>" -detailed → exit -force

# fallback: 若 jaspergold setup 失败（license/display/bad option）→ xrun -lint -elaborate
xrun -lint -sv -64 -elaborate -xmlibdirname xrun_cache_<stamp> -f flist_<stamp>.f -top <top> > xrun_lint_<stamp>.log 2>&1
```

### Phase 2 — run_lint

`timeout 300 bash <script_path> > <log> 2>&1`，追加 `exit:<rc>`。

### Phase 3 — parse_lint

**Fail-closed typed-status 判定（所有引擎，见 §4.5/§10.5）**。输出 `typed_status ∈ {pass,fail,tool_error,not_run,partial,unknown}`，`clean` 仅在 `pass` 时为 true：
- **JasperGold**：读 `JASPERGOLD_EXIT` + `BB_*` markers + native CSV。rc≠0/timeout/fatal setup → `tool_error`；无 `BB_ANALYZE_DONE` → `tool_error`；analyzed≠expected → `partial`；有 top 但无 `BB_ELABORATE_DONE` → `fail`；CSV 缺失或空 → `tool_error`；CSV 格式不识别 → `unknown`；`VIOLATIONS DETAILS` 有 Error 行 → `fail`；0 violation + 完整完成证据 → `pass`。structural 模式下 auto-formal `Unprocessed` properties 与 ERS033 reset note 不计 error。
- **xrun fallback**：`xmvlog: *E,<ID> (file,line) msg` → errors；rc≠0 且无可解析诊断 → `tool_error`；rc==0 无 error → `pass`。
- **slang**：clang-style `file:line:col: error: msg`；缺失/无文件 → `tool_error`；非空 log 无诊断且无 `Build succeeded` → `unknown`。
- 区分 src 和 tb 文件来源；backward-compat `src_clean/tb_clean/clean/status` 均由 typed_status 派生。

### Phase 4 — fix_and_iterate

```python
# 若 src_clean=false，调用修复
if not src_clean and iteration < 3:
    # 提取 src errors 详情
    src_errors = [e for e in errors if '/src/' in e['file']]

    # 调用 bb-rtl-coder 修复
    fix_result = fix_rtl_errors(src_errors)

    # 重新 lint
    iteration += 1
    rerun_lint()
```

### Phase 5 — return

返回 JSON。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| src_clean=true | ✅ src 合规，进 `bb-find-module-deps` |
| src_clean=false & iter<3 | 🔧 调用 `bb-rtl-coder` 修复，重新 lint |
| iter≥3 & src_clean=false | ❌ `error="lint persistent after 3 iter"`，开 `arch-needs-fix` issue |
| tb 有 verification constructs | ⚠️ 记录但不阻塞流程 |
| JasperGold setup 失败（license/display/proxy/bad option）| 自动降级到 `xrun -lint`（engine=xrun）；解析器对失败日志判 `tool_error`，绝不报绿 |
| 两引擎均失败 | `typed_status=tool_error`，`error="LINT_ENGINE_UNAVAILABLE"`，escalate-user |

## 资源索引

- `scripts/render_lint_sh.py`、`scripts/run_lint.py`、`scripts/parse_lint.py`
- `assets/jaspergold_lint.tcl` — JasperGold **Superlint** REFERENCE deck（`check_superlint` API；渲染器据此生成 per-run 具体 deck，非直接执行）
- `references/jaspergold_lint_format.md` — JasperGold finding 报告格式 + xrun xmvlog 语法
- `Gotcha/jaspergold_lint_pitfalls.md` — license / elaborate / xmvlog fallback 陷阱

**项目级 Coding Style 参考**：
- `wiki/codingstyle/systemverilog/systemverilog-style-guide.md` — SystemVerilog Style Guide (systemverilog.io)
- `wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md` — Freescale Verilog HDL Coding Standard SRS V3.2
