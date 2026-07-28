---
name: bb-invoke-jaspergold
description: "调用 Cadence JasperGold 2026.03 做形式验证：SVA 性质证明（prove/falsify/unknown）、CDC 跨时钟域违例扫描、RTL lint。开源 Babel 完全没有形式验证能力（bb-check-cdc 只是 pyverilog AST 启发式）。Workflow: (1) render SGL/TCL; (2) run jaspergold; (3) parse proven/falsified/unknown + CDC violations。触发场景：(1) bba-guru-verification 跑 SVA 性质证明；(2) bb-check-cdc 用 JasperGold CDC 引擎替代 AST 启发式；(3) RTL lint；(4) 显式 /bb-invoke-jaspergold。"
user-invocable: true
---

# bb-invoke-jaspergold

## 职责
Cadence 形式验证 leaf 工具。用数学方法证明 RTL 满足某性质（SVA assert/cover），**不需要激励** —— 这是开源 Babel 完全没有的能力。三个模式：
- **property** — SVA assert 性质证明（proven/falsified/unknown），cover 性质可达性
- **cdc** — 跨时钟域违例扫描（取代 bb-check-cdc 的 pyverilog AST 启发式，作为正式引擎）
- **lint** — RTL lint（也可由 bb-check-lint 的 JasperGold `-checklint` 路径触发）

调用方：`bba-guru-verification`（property/cdc）+ `bb-check-cdc`（cdc 引擎）。**禁止使用**：Task / Agent / Skill。

> 这是 cadence_harness 相对开源 Babel 的 **3 个新增商业工具能力之一**（另两个：Conformal LEC、Innovus rail-analysis IR/current evidence）。形式验证能在仿真前几周发现死锁 / 总线协议违规 / 安全信息泄漏。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| file_list | path | yes | — | `file_list.f`（bb-find-module-deps 产出）|
| top_module | string | yes | — | 顶层模块名（`elaborate -top`）|
| design_name | string | yes | — | path key `designs/<name>/formal/` |
| mode | enum | yes | — | `property` / `cdc` / `lint` |
| sva_file | path | no | — | SVA 性质文件（mode=property 时必需）|
| clock_domains | path | no | — | MAS `clock_domains` 派生的 CDC 配置（mode=cdc 时必需）|
| worker_threads | int | no | auto（nproc）| `-worker_thread` 并行 |
| prove_timeout | int | no | 1800 | 单性质证明超时（秒），超时 → unknown |
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

## Output Contract

写入 `designs/<name>/formal/`：

| 字段 | 说明 |
|------|------|
| `report_path` | `formal/proof_<stamp>.txt`（proof/CDC report 摘要）|
| `script_path` | `jg_<stamp>.tcl`（SGL/TCL）|
| `log_path` | `jg_<stamp>.log` |
| `mode` | `property` / `cdc` / `lint` |
| `proven_count` | 已证明性质数（property 模式）|
| `falsified[]` | 被证伪性质（含 counterexample 摘要）|
| `unknown[]` | 未决性质（超时 / 抽象过度）|
| `covered_count` / `cover_total` | cover 性质可达性 |
| `cdc_violations[]` | CDC 违例（cdc 模式）|
| `lint_count` | lint 命中数（lint 模式）|
| `valid` | bool — jaspergold exit 0 |
| `error` | `null` 或 `VERSION_MISMATCH` / `JG_TIMEOUT` / `LICENSE_CHECKOUT_FAILED` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_jaspergold_tcl.py` 按 mode 生成 `jg_<stamp>.tcl`：
- 共同头：`clear` → `read_file -sv -f <file_list>` → `elaborate -top <top>`
- property：`include <sva>` → `check_cov` → `prove -all -time_limit <s>` → `report`
- cdc：`set_clocks ...`（从 clock_domains 解析）→ `check_cdc` → `report_cdc`
- lint：`checklint` → `reportlint`

纯字符串拼接，不调用工具。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_jaspergold.py`
1. `source $BB_CAD_ENV`（默认 `.claude/scripts/cadence_env.sh`）
2. 版本校验：`jaspergold -version` 含 `2026.03`，否则 `error=VERSION_MISMATCH`
3. license：捕获 license 失败 → `LICENSE_CHECKOUT_FAILED`
4. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_JASPERGOLD jaspergold -worker_thread <N> -tcl <tcl> > <log> 2>&1`（file_list 由 TCL 内部 `read_file -f` 读入，确保版本无关）
5. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_jaspergold.py` 正则提取 `proven`/`falsified`/`unknown`/`covered`/`CDC violation`/`lint` → `jg_<stamp>.json`。

## 收敛 / 失败（供 bba-guru-verification / bb-check-cdc 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `falsified=[]`, `unknown=[]` | 性质全部证明，进下游 |
| `falsified[]` 非空 | **RTL bug**。带 counterexample 回 `rtl-needs-fix`（每条 falsified 带 waveform 路径）|
| `unknown[]` 非空 | 抽象过度 / 超时。加 `abstraction`（寄存器切片）、提高 `prove_timeout`、或拆分性质（max 3 iter）|
| `cdc_violations[]` 非空 | 缺 2ff-sync CBB → `bb-check-cdc` 根因分析 → RTL 加同步器 |
| `error=LICENSE_CHECKOUT_FAILED` | `escalate-user` |
| `error=JG_TIMEOUT` | 降低 worker_threads 抢资源冲突，或拆分性质文件 |

## 资源索引
- scripts：`render_jaspergold_tcl.py` / `run_jaspergold.py` / `parse_jaspergold.py`
- references：`jaspergold_sgl.md`（SGL/TCL 结构 + property/cdc/lint 命令）
- Gotcha：`jaspergold_pitfalls.md`（抽象、CDC clock/reset 设置、证明收敛、license）
