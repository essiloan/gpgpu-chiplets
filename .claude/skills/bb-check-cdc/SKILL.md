---
name: bb-check-cdc
description: "调用 JasperGold CDC（formal，亦覆盖 RDC）：对比 MAS clock_domains 找跨域信号，检查是否被 wiki/cbb/sync/2ff-sync 同步器保护（含 waiver）。触发场景：(1) bba-guru-synthesis 综合前；(2) 显式 /bb-check-cdc。"
user-invocable: true

---

# bb-check-cdc

## 职责

读 MAS.clock_domains + RTL file_list，渲染 JasperGold CDC TCL（formal 跨时钟域 + 复位域分析），运行 `jaspergold -cdc -batch -tcl <tcl>`，解析 CDC 报告识别未同步的跨域 register-to-register 路径，按 `2ff-sync` CBB 签名 + waiver 文件标注 waived/unwaived，输出 violation 报告。

- 调用者：`bba-guru-synthesis`
- 下游：`bb-invoke-genus`（clean=true 才允许进综合）
- 禁止使用：Task / Agent / Skill

> 这是 cadence_harness 的开源 `bb-check-cdc`（pyverilog/verible AST 启发式）等价物。引擎换为 **JasperGold CDC**（sign-off 级 formal CDC + RDC），取代不可靠的 AST 启发式。waiver 来自 `wiki/cbb/sync/2ff-sync` 同步器签名。

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| file_list | path | true | — | `file_list.f`（bb-find-module-deps 产出） |
| mas_path | path | true | — | `designs/<name>/mas/mas.json`（提供 `clock_domains`） |
| top_module | string | true | — | JasperGold elaborate 顶层 |
| design_name | string | true | — | — |
| waiver_file | path | false | 内置 `assets/cdc_waiver.tcl` | 2ff-sync CBB / handshake waiver |
| sync_cbb_sig | path | false | `wiki/cbb/sync/2ff-sync.md` 接口签名 | 用于识别合法同步器实例 |
| stamp | string | false | `<auto>` | — |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/cdc/cdc_report.json` |
| `tcl_path` | `designs/<name>/cdc/cdc_<stamp>.tcl` |
| `script_path` | `designs/<name>/cdc/check_cdc_<stamp>.sh` |
| `log_path` | `designs/<name>/cdc/cdc_<stamp>.log` |
| `violations` | `[{type,from_clk,to_clk,signal,line,waived:bool,rule,severity,waiver_reason}]` |
| `clean` | bool（legacy 别名 = `cdc_clean AND rdc_clean`；unwaived violations==[]）|
| **`cdc_clean`** | bool — **Stage-0 分立**：零 unwaived **CDC**（时钟域）findings（重构计划 §4.14/S0）|
| **`rdc_clean`** | bool — **Stage-0 分立**：零 unwaived **RDC**（复位域）findings。独立于 `cdc_clean` |
| `cdc_unwaived_count` / `rdc_unwaived_count` | 分立计数 |
| **`waivers`** | `[{id,owner,source,validation,expiry,kind}]` —— **Stage-0 waiver registry**。`validation=syntax_error` → fail-closed（waiver TCL 语法错不聚合为 clean）|
| `clock_reset_intent_hash` | MAS clock/reset 域 intent hash（变更 → invalidate report）|
| `valid` | bool |
| `error` | string\|null |

## 4-Phase 执行

### Phase 1 — render_cdc_tcl

`scripts/render_cdc_tcl.py` 从 `mas.clock_domains`（freq_mhz→period_ns）+ `mas.cdc_waivers` + file_list 渲染 JasperGold CDC TCL（命令已对齐 2026.03 实际 API）：

```tcl
clear -all
check_cdc -init
analyze -sv <rtl files>            ;# 不是 read_sverilog
elaborate -top <top>
config_rtlds -rule -parameter {all_clocks_sync_by_default = false}
clock <clk> -period <ns>           ;# 每个 clock 独立异步域
config_rtlds -reset -async <rst> -polarity low   ;# MAS 复位（若有）
check_cdc -extract                 ;# 运行分析（无 check_rdc；RDC 由 config_rtlds -reset 覆盖）
# waiver：MAS cdc_waivers[] + 启发式 CBB deck，整体包在 catch 里（语法瑕疵不中断运行）
source cdc_waiver.tcl
check_cdc -list violations -file cdc_findings_<stamp>.csv -force   ;# 不是 report_cdc
check_cdc -list pairs       -file cdc_pairs_<stamp>.csv -force
```

### Phase 2 — run_cdc

`scripts/run_cdc.py`：
1. `source $BB_CAD_ENV`
2. 版本校验：`jaspergold -version` 含 `2026.03`，否则 `error=VERSION_MISMATCH`
3. license：捕获 JasperGold license 失败 → `error=CDC_LICENSE_FAILED`
4. `timeout $BB_CAD_TIMEOUT_BB_CHECK_CDC jaspergold -cdc -batch -tcl <tcl> > <log> 2>&1`（顶层 CLI 无 `-f`；RTL 由 tcl 内 `analyze -sv` 读入）
5. 日志尾追加 `exit:<rc>`

### Phase 3 — parse_cdc

`scripts/parse_cdc.py`（Stage-0：CDC/RDC 分立 verdict + waiver registry）：
- 解析 JasperGold `check_cdc -list violations` 写出的 `cdc_findings_<stamp>.csv`（列名按子串匹配，兼容版本差异）；非 CSV 报告回退到旧 finding-block 解析
- 用 waiver + 2ff-sync 签名匹配 → `waived=true`
- **按 rule/signal 分类 CDC vs RDC**（reset/rdc/rst → RDC，否则 CDC）→ 分别计 `cdc_unwaived_count`/`rdc_unwaived_count`，`cdc_clean`/`rdc_clean` **分立**（重构计划 §4.14）
- waiver registry：每条 waiver 带 `{id,owner,source,validation,expiry}`；waiver TCL 语法错 → `validation=syntax_error`，**fail-closed**（不聚合为 clean）
- `clean = cdc_clean AND rdc_clean`（legacy 别名）
- 写 `cdc_report.json`

### Phase 4 — return

返回 JSON。`cdc_clean=false` 或 `rdc_clean=false` → bba-guru-synthesis 开 `rtl-needs-fix`（CDC/RDC unwaived 不允许进综合）。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| `cdc_clean=true` 且 `rdc_clean=true` | 进 `bb-invoke-genus` |
| `cdc_clean=false`（unwaived CDC） | 开 `rtl-needs-fix`（CBB 同步器未覆盖），退出 |
| `rdc_clean=false`（unwaived RDC） | 开 `rtl-needs-fix`（复位同步器未覆盖），退出 —— **不得**用 CDC clean 掩盖 RDC miss |
| waiver `validation=syntax_error` | fail-closed：本地 setup revision（修 waiver TCL），不重跑 EDA 掩盖 |
| JasperGold license 失败 | `error=CDC_LICENSE_FAILED` → escalate-user（formal 工具不可降级） |
| `elaborate` 失败 | `error=CDC_ELABORATE_FAIL`（RTL 缺模块/语法错）→ 先过 `bb-check-lint` |
| Phase 2 timeout（600s） | `error="CDC_TIMEOUT"` |

## 资源索引

- `scripts/render_cdc_tcl.py`、`scripts/run_cdc.py`、`scripts/parse_cdc.py`
- `assets/cdc_waiver.tcl` — 2ff-sync / handshake / gray-code 已知安全 waiver
- `references/jaspergold_cdc_format.md` — JasperGold CDC 报告格式 + 2ff-sync 识别规则
- `references/2ff_sync_pattern.md` — 同步器签名（与开源版共享）
- `Gotcha/cdc_false_positives.md` — handshake / gray code / 准同步域误报
- `Gotcha/jaspergold_cdc_pitfalls.md` — license / elaborate / waiver 陷阱
