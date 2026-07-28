# 全流程（非 PD 段）P0/P1/P2 修复记录

- 日期：2026-07-09
- 范围：跳过 Innovus PD（ADN 许可证墙搁置），修复 idea→…→SYNTH 全流程中 verification / synthesis / RTL / 跨切面 infrastructure 的真实缺陷。
- 方法：4 个并行只读审计 agent（按 pipeline 分片）→ 汇总定级 → 逐项修复 + 冒烟验证 → 回归。
- 验证基线：`audit_harness_layout.py` `valid:true failures:0`；`lint_harness` ruff 659→553（净减，重写清掉未用 import），shellcheck 12（无新增）。

---

## 0. 执行摘要

| 阶段 | P0（流程序全断） | P1（真实 bug） | P2（纵深防御/文档） |
|------|------------------|----------------|---------------------|
| Verification（xrun/coverage） | 4（6 个无效 xrun flag + 状态枚举三处不一致） | 3（错误分类 + 文档） | 3 |
| Synthesis（CDC/SDC/LEC） | 3（JG CDC 全虚构 API；SDC 硬编码设计） | 2（CDC 命令行；LEC license 检测） | 2 |
| RTL（lint/coder/MAS） | — | 3（slang fail-open；CLI 不匹配；MAS self-hash） | 7 |
| 跨切面（gates/hooks） | — | — | 5 |

**全部 P0/P1 已修复并冒烟验证**；P2 修了高价值项（synth gate 空 corners、needs-fix 路由、rm 粘连绕过、TOCTOU、policy 违规），低价值项（hook 路径锚定）记录为已知小缺口。

---

## 1. ⚠️ 新增 License Block（需上报）

| Block | 状态 | 说明 |
|-------|------|------|
| **Innovus ADN 墙**（已知，搁置） | 🅿️ 搁置 | ASAP7 触发 IMPLIC-90/IMPLF-253，需 INVS07。**新增影响**：synthesis Step 5 的 Innovus 集成时序（STA/MMMC）同样走 `init_design` → 也被该墙挡住。当前 synthesis timing 证据只能等 INVS07 或改用 OSS PD 工具。 |
| **Conformal LEC license-fail**（新发现，SYN-04） | 🔧 检测已修 | 本机 `lec` 当前 `// License check failed!` + rc=127。该 block 本身是环境/许可证问题；之前 harness **检测不到**（错误字符串不匹配 → error=None 静默）。已修检测，现正确归类 `LICENSE_CHECKOUT_FAILED` → escalate-user。许可证恢复前 LEC 步骤无证据。 |
| **IMC 未安装**（已知） | 🅿️ 已知 | 覆盖率收集 fail-closed（`IMC_NOT_FOUND`）。存在可行的 IMC-free 兜底（xcelium TCL `coverage report`），但未实现（见后续）。 |

> 这三项是当前阻碍 sign-off 的环境/许可证缺口；代码侧已做到正确检测 + fail-closed + 可升级路径。

---

## 2. Verification 阶段修复（bb-invoke-xcelium / bb-collect-coverage）

### P0-V01/02/03 — xrun 渲染了 6 个不存在的 flag（每次仿真都 abort）
- **症状**：`render_xcelium_sh.py` 渲染 `-debug_access+all`、`-covdir`、`-defined_vcd_file`（RTL）；`-sdf_max`、`-sdf_max_file`、`+sdf_verbose`（gate）；`-coverage none`（关覆盖时）。xrun 26.03 全部拒绝（`*SE,BDOPT: Unknown option` / `*F,INVCOT`）。
- **验证手段**：live `xrun -helpall` + 实跑确认 flag 是否被接受（`-sdf max:<inst>=<file>` 被接受，`-sdf_max_file` → BDOPT）。
- **修复**：
  - `-debug_access+all` → 删除（可见性由 `-access +rwc` 提供，已存在）。
  - `-covdir` → `-covworkdir`。
  - `-defined_vcd_file` → 删除（VCD 由 TB `$dumpfile/$dumpvars` 驱动；xrun 无此 flag）。
  - `-sdf_max{,_file}` → `-sdf max:<inst>=<file>`。
  - `-coverage none` → 关覆盖时直接不发 flag。
  - IMC snapshot 块 `-covdir` 保留（IMC 工具确实用 `-covdir`，与 xrun 的 `-covworkdir` 区分）。

### P0-V04 — test_report 状态枚举三处不一致（gate 永不通 + schema 永违）
- **症状**：schema=`pass/fail/skip`，gate 要求 `=="pass"`，但 `parse_cov.py` 只写 `passed/failed/unknown`。→ `all_tests_pass` 恒 False，每个 report 违自身 schema。
- **修复**：`parse_cov.py::_tests_from_sim_log` 改写 `passed→pass`、`failed→fail`、`unknown→skip`。冒烟：`t1 PASSED → pass`、`t2 FAILED → fail`。

### P1-V05 — 错误分类漏掉 `*SE,BDOPT`
- **修复**：`parse_sim_log.py` 错误正则扩到 `*SE,`（`(?:xmvlog|xmsim|xrun|irun|xmelab):\s*\*(?:SE|[EF]),`）；`run_xcelium.py` 增 `XCELIUM_BAD_OPTION` + 通用非零 rc 分类。

### P1-V06/V07 — 文档纠正
- `references/xcelium_flags.md` 全表重写（删 6 个假 flag，写正确 flag + "xrun 不接受这些"警告）。
- `bb-invoke-xcelium/SKILL.md` Phase 1 文本 + Input Args 表对齐。
- `bb-collect-coverage/references/imc_coverage_format.md` cov_work 布局改为真实 UCIS（`<design>/icc_<hash>.u{cm,d}`）。

---

## 3. Synthesis 阶段修复（bb-check-cdc / bb-create-sdc / bb-invoke-conformal）

### P0-SYN01/02/05 — JasperGold CDC 整条虚构（从不运行）
- **症状**：CLI 用不存在的 `-f`（`ESW072 Unrecognized switch`）；TCL 全是假 API（`read_sverilog`、`check_cdc -include`、`check_rdc`、`report_cdc`、`report_rdc`、`cdc_waive`、`reset -signal`、`set_clock_groups`）。
- **验证手段**：读 `doc/example_jasper_apps/CDC/CDC_verilog_example.tcl` + `jasper_cdc_reference.html` 命令频次（`analyze -sv` 140 次、`read_sverilog` 0 次；`check_cdc -extract/-init` 唯一真实子命令）；`jaspergold -help` 确认 `-cdc -batch -tcl`（无 `-f`）。
- **修复（4 文件全改）**：
  - `render_cdc_tcl.py`：`clear/check_cdc -init/analyze -sv/elaborate/config_rtlds -rule -parameter{all_clocks_sync_by_default=false}/clock <clk> -period <ns>（freq_mhz→ns）/config_rtlds -reset -async/check_cdc -extract/check_cdc -list violations|pairs -file <csv> -force`。MAS `cdc_waivers[]` 渲染为 `check_cdc -waiver -add`（整体包 `catch`，语法瑕疵不中断运行）。
  - `run_cdc.py`：删 `-f`、加 `-batch`；增 `CDC_RUN_FAILED` + `"license check failed"` 检测。
  - `parse_cdc.py`：重写为 CSV 解析（`check_cdc -list violations` 产出 CSV，列名按子串匹配兼容版本差异）+ 保留旧 text-block 回退；保留启发式 waiver（sync_2ff/handshake/gray/reset/jtag）。
  - `assets/cdc_waiver.tcl`：`cdc_waive`（虚构）→ `check_cdc -waiver -add`，用 `_cbb_waive` helper 逐行 `catch`。
  - `references/jaspergold_cdc_format.md` + `SKILL.md` 对齐真实 API。
- **冒烟**：渲染出的 TCL 仅含真实命令（analyze/check_cdc -{init,extract,filter,list,waiver}/clock/config_rtlds/elaborate/clear/exit/if/source）；CSV 解析：Warning 行丢弃、`sync_2ff_q` 正确 waived、`bad_q` unwaived、`clean=False`。

### P0-SYN03 — bb-create-sdc 硬编码 tinystories_npu（忽略 MAS）
- **症状**：`render_sdc_py.py`（403 行）全是 `M00_SystolicArray`/`pll_main`/`isa_if`/`por_in`；`run_sdc_gen.py` 调的是简单版 `gen_sdc.py`，MAS-driven renderer 是死代码。
- **修复**：`render_sdc_py.py` 重写为真正 MAS-driven（`clock_domains[].freq_mhz→period`、`io_timing`、`path_exceptions[]`，单时钟回退）；`run_sdc_gen.py` 改调 renderer（无 mas.json 才回退 gen_sdc）。修了一个 `[get_ports [all_inputs]]` 双层括号 bug。
- **冒烟**：双时钟 MAS → `clk_core 1.0ns`/`clk_io 4.0ns` + async groups + false_path/multicycle from path_exceptions；无硬编码名。

### P1-SYN04 — Conformal LEC license 检测缺失（见 §1）
- **修复**：`run_conformal.py` 增 `"license check failed"` + `rc==127` → `LICENSE_CHECKOUT_FAILED`（+ 通用 `CONFORMAL_EXIT_n`）。

---

## 4. RTL 阶段修复（bb-check-lint / bb-rtl-coder / bb-mas）

### P1-RTL1 — `engine=slang` 在 slang 缺失时 fail-OPEN（零 lint 却判 clean）
- **症状**：slang 不在 PATH → `run_slang` 写 `SLANG_SKIP` 不写 log → `slang)` 分支 `ENGINE_USED=""`、`RC=0` → parse_lint `engine=None` 无 finding → `clean=True`。
- **修复**：`render_lint_sh.py` slang 分支 fail-closed（无 SLANG_LOG → 写 `SLANG_UNAVAILABLE`、`ENGINE_USED=slang`、`RC=2`）；`parse_lint.py` 增 `engine=="slang" and (无 log / SLANG_SKIP / SLANG_UNAVAILABLE)` → `status="error"`、`clean=False`，并把 `clean` 整体改为 `status=="ok"` 门控。
- **冒烟**：unavailable → `status=error clean=False`；slang 在 + 干净 → `clean=True`（无误杀）。

### P1-RTL2 — `synthesis_check.py` CLI 与 SKILL 不符（崩溃且 rc=0 掩盖）
- **修复**：改为 argparse `--input/--report`（保留 legacy positional 回退）；缺输入 → exit 2；支持单文件或目录。

### P1-RTL3 — MAS self-hash 约定缺失（drift-check 恒误报 arch-needs-fix）
- **背景**：mas.json `outputs[]` 的 self-entry（`mas.json`）用 Nix blank-field 约定，**不是** raw sha256；naive 逐文件 sha256 必然不匹配 → 每次误报。
- **修复**：新增 `.claude/skills/bb-mas/scripts/verify_mas_outputs.py`（raw-sha256 所有 outputs[]，**跳过** self-entry；exit 0/1）；`bba-guru-rtl.md` drift-check 改为调用它。
- **冒烟**：真实 `chiplet_example/mas/mas.json` → checked 12、skip self、drift 0、ok=true、exit 0。

### P2-RTL（顺手清）
- slang rc 注释更正（rc=5 on error，非 rc=0）。
- `_is_src` 兼容相对路径（slang/xrun 发相对路径）。
- `bb-rtl-coder/SKILL.md` Phase 8：`uv run`→`$BB_CAD_PYTHON`、删无条件 `git push`（policy）；`~/.claude/skills`→`$CLAUDE_PROJECT_DIR/.claude/skills`。
- `bb-search-cbb/SKILL.md` Output Contract 字段名对齐 run_search.py（`status/matches[{name,path,score}]/total/errors`）。

---

## 5. 跨切面修复（gates / hooks）

| # | 修复 | 文件 |
|---|------|------|
| P2.1 | synth gate `timing_met` 空 corners 误 pass → 加 `bool(corners)` 守卫（与 PD gate 一致） | `_gate_common/gate_runner.py` |
| P2.2 | synthesis 的 test_report schema 失败误路由 rtl-needs-fix → 改 `U="verif"` + 加 `verif-needs-fix → /bba-guru-verification` | `validate-input-schema.sh` / `pipeline-advance.sh` |
| P2.3 | rm 禁令可被粘连形式绕过（`rm-rf`）→ 正则 `rm[[:space:]]` 扩为 `rm([[:space:]]\|-)`（仍放行 `rmdir`） | `validate-bash-cmd.sh` |
| P2.5 | change-propagate TOCTOU（文件被删时 sha256sum 失败 + set -e 违反"恒 exit 0"契约）→ `\|\| sha=""` | `change-propagate.sh` |

> P2.4（hook 路径未锚定 `$CLAUDE_PROJECT_DIR`）未做：当前 Claude Code 以项目根为 CWD 调 hook，实践中正确；`common.sh` 已有 `project_root()` 原语，记为已知小缺口，后续可统一锚定。

---

## 6. 改动文件清单（27 文件）

```
verification:  .claude/skills/bb-invoke-xcelium/scripts/{render_xcelium_sh,run_xcelium,parse_sim_log}.py
               .claude/skills/bb-invoke-xcelium/references/xcelium_flags.md
               .claude/skills/bb-invoke-xcelium/SKILL.md
               .claude/skills/bb-collect-coverage/scripts/parse_cov.py
               .claude/skills/bb-collect-coverage/references/imc_coverage_format.md
synthesis:     .claude/skills/bb-check-cdc/scripts/{render_cdc_tcl,run_cdc,parse_cdc}.py
               .claude/skills/bb-check-cdc/assets/cdc_waiver.tcl
               .claude/skills/bb-check-cdc/references/jaspergold_cdc_format.md
               .claude/skills/bb-check-cdc/SKILL.md
               .claude/skills/bb-create-sdc/scripts/{render_sdc_py,run_sdc_gen}.py
               .claude/skills/bb-invoke-conformal/scripts/run_conformal.py
RTL:           .claude/skills/bb-check-lint/scripts/{render_lint_sh,parse_lint}.py
               .claude/skills/bb-rtl-coder/scripts/synthesis_check.py
               .claude/skills/bb-rtl-coder/SKILL.md
               .claude/skills/bb-search-cbb/SKILL.md
               .claude/skills/bb-mas/scripts/verify_mas_outputs.py  (NEW)
               .claude/agents/bba-guru-rtl.md
cross-cut:     .claude/skills/_gate_common/gate_runner.py
               .claude/hooks/{bb-hook-validate-input-schema,bb-hook-validate-bash-cmd,bb-hook-change-propagate,bb-hook-pipeline-advance}.sh
```

## 7. 回归验证
- 全部改动 .py：`ruff --select F,E9` **All checks passed**；`py_compile` OK。
- 冒烟：xrun flag（无假 flag）、status 枚举（pass/fail）、BDOPT 检测、CDC 真实命令 + CSV 解析、SDC MAS-driven（双时钟 + 异步组 + 例外）、slang fail-closed、MAS self-hash verify、synth gate 空 corners fail、synthesis_check CLI。
- `lint_harness`：ruff 659→553（净减），shellcheck 12（无新增）。
- `audit_harness_layout.py`：`valid:true failures:0`（无回归）。

## 8. 后续（优先级）
1. **IMC-free 覆盖率兜底**（V-08）— **已澄清并部分落地**（见 `imc_free_coverage_situation_2026-07-09.md`）：实测 xcelium 26.03 **无** TCL 文本报告路径（`coverage report` → `NEDMOD`），原"TCL `coverage report` dump"假设不成立。已落地诚实兜底：IMC 缺失时 `run_cov.py` surface functional（来自 simlog），`code_coverage=null`，fail-closed。真正解锁 line/branch/toggle 仍需装 IMC（或验证 `pyucis` 能读 Cadence UCIS——未验证）。
2. **PD 段**：装 OpenROAD（或 magic+netgen+klayout）绕 ADN 墙；或等 INVS07。Innovus 集成时序同受影响。
3. **Conformal LEC 许可证**：环境侧恢复 `lec` license（代码侧检测已就绪）。
4. **hook 路径锚定**（P2.4）：统一用 `project_root()` 锚定 `designs/`、`.claude/schemas/` 路径。
5. 迁移稳定后 `lint_harness.py --fix` 清剩余 553 个 F401/F541 + 加 commit-gate。
