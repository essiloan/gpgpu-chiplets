# IMC-free 覆盖率兜底 — 状况分析（如实记录）

- 日期：2026-07-09
- 目的：落实"IMC-free 覆盖率兜底"，并**如实记录**实际可性（纠正此前 P2 fix record §8 / 审计 V-08 的乐观假设）。
- 方法：在 Chiplet_Server 上用真实 xcelium 26.03-a081 逐项实测（非纸面推断）。所有结论附 live 证据。

---

## 0. 结论先行（honest）

**已解决（2026-07-09 追加）**：采用 **Verilator 5.050 + C++ testbench**（OSS，license-free）作为 xcelium+IMC 的备选 —— `bb-invoke-verilator` 产出**真实测量**的 line/branch/toggle/expr/fsm 覆盖率（无 IMC、无 Xcelium license、无 UCIS 解析器）。这是当前**可用的 IMC-free sign-off 路径**。见 §6。

下面的 §1–§5 记录了此前的探查（xcelium TCL/pyucis 均不可行），保留作为"为何选 verilator"的依据。

---

## 0.（原结论，已被 §6 解决方案取代）

**xcelium 26.03 在本机没有 TCL 文本覆盖率报告路径。** 此前审计 V-08 推测的"在 xcelium TCL 里跑 `coverage report ...` 拿文本百分比"的兜底**不存在**——实测 `coverage report` 任何形式都报 `*E,NEDMOD: missing modifier`，因为 `report` 根本不是合法子命令。

仅就 **xcelium+IMC** 路径而言，无 IMC 时唯一可得的是 functional %（testbench `$display`，`parse_cov.py` `SIM_COV_RE` 已能读）；line/branch/toggle 在该路径下不可测。已据此做诚实兜底：`run_cov.py` 在 IMC 缺失时 surface functional、`code_coverage=null`、fail-closed。**该兜底仍保留**（IMC 真正装上前的最小诚实行为），但不再是唯一选择 —— §6 的 verilator 路径给出真 line/branch/toggle。

---

## 1. 实测过程与证据

测试设计：3-bit counter（含 if/else 分支 + toggle），`-coverage all -covoverwrite -covworkdir <dir>`。

### 1.1 `coverage report` 全部失败（NEDMOD）
```
catch {coverage report -summary}            → *E,NEDMOD: missing modifier for the coverage command.
catch {coverage report -summary -all}       → *E,NEDMOD
catch {coverage report -line -all}          → *E,NEDMOD
catch {coverage report -branch -all}        → *E,NEDMOD
catch {coverage report -toggle -all}        → *E,NEDMOD
catch {coverage report -functional -all}    → *E,NEDMOD
catch {coverage report -summary -metric {line branch toggle}} → *E,NEDMOD
catch {coverage report -by summary}         → *E,NEDMOD
catch {coverage report -by instance -metric {line branch toggle}} → *E,NEDMOD
catch {coverage report line}                → *E,NEDMOD
```
→ `report` 不是合法子命令（不是"少修饰符"，是命令不存在）。

### 1.2 `help coverage` 真实子命令面
```
coverage
   -analyze .......... To dump the coverage database and invoke IMC   ← 调 IMC
   -code ............ Code coverage controls (-reset)
   -dump <testname> . To dump the coverage databases intermittently ... ← 二进制 UCIS
   -fsm ............. FSM coverage controls
   -functional ...... functional coverage controls
   -vplan_analyze ... Obsolete command to invoke vM. Use coverage -analyze ...
```
→ 无 `-report`/`-text`/`-summary` 子命令。唯一产出文本/百分比的路径是 `-analyze`，而它**调起 IMC**（本机未装）。

### 1.3 其它 xrun flag 实测
- `-covdatadump <cbv|onlycbv|cucd>` + `-write_metrics <vsof>` → `*SE,FILEMIS: Cannot find .../metrics.vsof`（`-write_metrics` 要求目标文件**已存在**，不是独立文本 dump）。无文本产出。
- `-write_metrics` 单独 → rc=1，无 vsof。
- `coverage -dump mytest`（TCL）→ rc=0，但只产出 `cov_work/scope/mytest/icc_<hash>.ucd`（**二进制 UCIS**），非文本。

### 1.4 UCIS 二进制解析路径？
cov_work 里是 `icc_<hash>.u{cm,d}`（UCIS 二进制）。venv 检查：
```
pyucis → no ; ucis → no ; coco → no
```
→ 没有可解析 UCIS DB 的 python 库。要走此路需 `pip install pyucis`（联网安装，且 pyucis 不一定认 Cadence 的 icc 格式）——**未做**（属外部安装，且不确定可行）。

### 1.4-bis  pyucis 实测（2026-07-09，用户授权联网安装）

`uv pip install pyucis` 成功（pyucis 0.1.4，含 `lxml`/`python-jsonschema-objects`/`inflection`，导入名为 `ucis`）。逐层验证：

1. **CLI `pyucis report`**：默认走 xml reader，把 Cadence 二进制当 XML 解析 → 失败。`--libucis` flag **只在 `merge` 子命令上**，`report` 没有；且 CLI 根本没把 `--libucis` 接到库加载（`cmd_merge` 没调 `load_ucis_library`）。
2. **lib 后端 stub**：`DbFormatIfLib._get_lib()` 是 `pass`（恒返回 None）→ 任何 read 都抛 "No UCIS library is available"。**pyucis 0.1.4 的 libucis 后端未完成。**
3. **CDLL 直加载 Cadence `libucis.so`**（设 `LD_LIBRARY_PATH=$XT/lib/64bit:$XT/lib`）：成功加载。pyucis `fspec` 只要 **22** 个符号，Cadence 导出 **17/22**；缺 5 个：`ucis_CreateHistoryNode`/`ucis_SetTestData`（写）/`ucis_HistoryIterate`/`ucis_HistoryScan`/`ucis_GetTestData`（history-read）。核心 read 符号 `ucis_Open`/`ucis_ScopeIterate`/`ucis_ScopeScan`/`ucis_FreeIterator`/`ucis_GetScopeSourceInfo` **都在**。
4. **跳过缺失符号后 `ucis_Open` 被成功调用**（无符号错），但 Cadence 库返回 **UCIS error 25**（cov_work 目录）/ **error 13**（单 `.ucd`）——即 Open 拿不到可用 DB handle。
5. **关键缺陷**：pyucis `fspec`（22 个）**没有** `ucis_GetIntProperty`/`ucis_GetStringProperty`/`ucis_CoverIterate`/`ucis_CoverScan`/`ucis_GetCoverData`，但 pyucis 自己的 `lib_ucis.py`/`lib_scope.py` **调用了** `ucis_GetIntProperty` → 直接 "No such function"。手动绑定 `GetIntProperty` 后，`.ucd` Open 返回 handle 但 `GetIntProperty(NUM_TESTS)` 返回 -1（error 13）。

**pyucis 结论（honest）**：
- Cadence `libucis.so` 导出了完整 UCIS read API（`nm -D` 210 个 `ucis_*`，含 `GetIntProperty`/`GetStringProperty`/`CoverIterate`/`CoverScan`/`GetCoverData`）——**理论上可读**。
- 但 **pyucis 0.1.4 太不完整**：`fspec` 漏绑 read 符号、`_get_lib` 是 stub、CLI `--libucis` 未接线。
- 即便手动补绑，**Cadence cov_work 的 `ucis_Open` 调用方式不明**（目录/单文件都返回 error 25/13）——可能需要 `.ucm`+`.ucd` 协同打开或 Cadence 专有入口，pyucis 未处理。
- 要走通需：(a) 按 `ucis.h` 补 ~15+ 个 ctypes read 绑定；(b) 摸清 Cadence cov_work 的正确 Open 语义；(c) 写 coverage walk + 百分比计算。**非小修，且 Open 步骤失败提示可能有 Cadence UCIS ABI 怪癖。**
- **状态**：pyucis 已装在 `.venv`（用户授权），但**不可用**；line/branch/toggle 仍需 IMC。建议保持 functional-only 兜底，pyucis 留作未来攻关起点（或卸载以保持 venv 干净）。

---


### 1.5 functional-from-simlog —— 唯一真实可得
```
SIM_COV_RE = /Coverage:\s*(\d+(?:\.\d+)?)\s*%/i
simlog 含 "Coverage: 87.5 %" → functional = 87.5   ✓ 实测通过
```
testbench 里 covergroup 用 `$display` 打印覆盖率即可被读到。

---

## 2. 已落地的诚实兜底（代码）

| 文件 | 改动 | 行为 |
|------|------|------|
| `bb-collect-coverage/scripts/parse_cov.py` | 新增 `functional_from_simlog()` + `parse_simlog_only()` | 从 simlog 取 functional；产出 partial 报告（`code_coverage=null`，`valid=false`） |
| `bb-collect-coverage/scripts/run_cov.py` | 新增 `--sim-log` / `--coverage-json` + `_emit_absent()` | IMC 缺失 / cov_work 缺失时 surface functional、写 partial report、保持 fail-closed |
| `bb-collect-coverage/references/imc_coverage_format.md` | 记录实测真相 | 无 TCL 文本报告；functional-only 为唯一 IMC-free 路径 |

实测（`/tmp/bb_imc_fb`，simlog 含 `Coverage: 87.5 %`）：
- `COV_WORK_MISSING` → `functional_coverage=87.5, code_coverage=null, valid=false` ✓
- `IMC_NOT_FOUND` → `functional_coverage=87.5, code_coverage=null, valid=false` ✓
- `coverage_engine="simlog-functional-only (IMC absent)"` ✓
- ruff `F,E9`：All checks passed；py_compile OK。

**gate 行为不变**：默认仍 fail-closed（`code_coverage=null` → line/branch/toggle 检查不通过）。要放行需**显式 authorized `coverage_waiver`**（gate 已支持的机制，记 debt）。functional 真实参与判定，未放宽。

---

## 3. 真实可选项（honest，按成本排序）

| 方案 | 可得指标 | 成本/风险 | 状态 |
|------|---------|-----------|------|
| **装 IMC**（或补 license） | line/branch/toggle/functional 全 | 环境/许可证侧；代码已就绪（`-covdir -exec`） | 🅿️ 待环境 |
| **pip install pyucis** 解析 UCIS 二进制 | line/branch/toggle（若格式兼容） | 联网安装 + 写 UCIS 解析器；pyucis 不一定认 Cadence `icc` 格式 | ❓ 未验证，未做 |
| **functional-only + waiver** | 仅 functional（来自 simlog） | 已实现；gate 需显式 waiver 放行结构覆盖率（debt） | ✅ 已落地 |
| **从零写 UCIS 二进制解析器** | line/branch/toggle | 大工程、脆弱（私有格式） | ❌ 不推荐 |

---

## 4. 纠正此前记录

- `p2_flow_fix_record_2026-07-09.md` §8 第 1 条原写"IMC-free 兜底……用 xcelium TCL `coverage report -summary ...`"——**该路径实测不存在**，已在本文纠正。functional-only 兜底已替代落地。
- 审计 V-08 称"`coverage report` is a recognized xcelium command (no 'unknown command')"——**不准确**：它返回的是 `*E,NEDMOD`（解析层报错），并非"识别但需修饰符"的可用命令。

---

## 5. 给 agent / 后续的明确结论

1. **不要**再尝试 xcelium TCL `coverage report` 拿文本覆盖率——本机不存在该路径（见 §1.1/1.2）。
2. IMC 缺失时，`run_cov.py` 会自动 surface functional（simlog）；结构覆盖率 `null`，gate fail-closed。
3. 要让某设计在无 IMC 时仍推进 verification：TB 必须用 covergroup + `$display "Coverage: NN%"` 打印 functional，并提供 authorized `coverage_waiver`（显式记录 line/branch/toggle 为 IMC-pending debt）。
4. 真正解锁 line/branch/toggle 的唯一稳妥路径仍是**装 IMC**（或验证 `pyucis` 能读 Cadence UCIS——未验证）。

---

## 6. 解决方案：Verilator + C++ testbench（2026-07-09 落地）

放弃 pyucis 方向（§1.4-bis 证伪）后，改用 **OSS Verilator 5.050 + `verilator_coverage`**（native s8 二进制）作为 xcelium+IMC 的备选 —— 这是一条**真正可用**的 IMC-free 覆盖率路径，给出真实测量的 line/branch/toggle。

### 实测（3-bit counter，`/tmp/bb_vskill`）
```
verilator --cc --exe --build --top-module counter --coverage counter.sv tb.cpp
./obj_dir/Vcounter          # TB 自驱 + VerilatedCov::write("coverage.dat")
verilator_coverage coverage.dat   # → summary
```
`verilator_coverage` 输出（parse_verilator.py 直接消费）：
```
Coverage Summary:
  line      : 100.0% ( 6/ 6)
  toggle    : 75.0% (12/16)
  branch    : 50.0% ( 1/ 2)
  expr      : 100.0% ( 2/ 2)
```
→ test_report.json：`code_coverage={line:100, branch:50, toggle:75}`（**真实测量**）、`functional_coverage=75`（来自 TB printf）、`sim_engine=verilator`、`meets_target=false`（branch 50<95，honest）。test gate 据此正确判定（line 通过、branch/toggle/functional 不过）。

### 新增 skill：`bb-invoke-verilator`
| 文件 | 作用 |
|------|------|
| `skills/bb-invoke-verilator/scripts/render_verilator_sh.py` | 渲染 `verilator --cc --exe --build --coverage` + 跑 sim + `verilator_coverage` 的 bash 脚本 |
| `…/run_verilator.py` | Phase 2：version-check(5.050) → timeout → 分类 `VERILATOR_TIMEOUT`/`VERILATOR_BUILD_FAILED`（OSS 无 LICENSE 类）|
| `…/parse_verilator.py` | Phase 3：解析 `verilator_coverage` summary（line/branch/toggle）+ simlog functional → `test_report.json`（同 bb-collect-coverage schema，drop-in；fail-closed）|
| `…/assets/tb_template.cpp` | C++ testbench 模板（含 `VerilatedCov::write("coverage.dat")` 约定）|
| `commands/bb-invoke-verilator.md` | 命令 trampoline（满足 surface 审计的 command↔skill 对齐）|

### 约束（honest）
- Verilator 用 **C++ testbench**（非 SV/UVM）。`bb-generate-tb --engine verilator` 现在正式生成 `tb/tb_<top>.cpp`（按 MAS 接口自动特化 `dut-><port>` 驱动、tick、Coverage/SMOKE printf、`dut->final()+VerilatedCov::write`；Phase-3 为 C++ 结构检查 + `slang --lint-only` advisory）—— `bba-guru-verification` 选 verilator 引擎时直接调用，**不再手抄** `bb-invoke-verilator/assets/tb_template.cpp`。生成器产出**可编译骨架**（real line/branch/toggle），agent 仅需专门化 stimulus + functional accounting。大型 UVM 设计改写 C++ TB 成本较高 —— 适合**中小型可综合模块 / CI 回归**；UVM-heavy 设计仍宜等 IMC。
- Verilator 仅支持**可综合**子集（非可综合构造会被拒或需 `--Wno-*`），与 xcelium 的全 SV 支持有差距。slang advisory 在 `bb-generate-tb` 阶段提前预测可综合性，减少 `VERILATOR_BUILD_FAILED`。

### 现在的覆盖率路径优先级
1. **xcelium + IMC**（首选，functional + 全 code coverage）—— 待 IMC 装上。
2. **Verilator + C++ TB**（`bb-invoke-verilator`）—— **当前可用**的 IMC-free sign-off，真 line/branch/toggle。
3. **functional-only + waiver**（`run_cov.py --sim-log`）—— IMC 真缺失且 Verilator 不适用时的最小诚实兜底。

回归：surface audit `valid:true`（skills 32 / commands 37 / missing []）；新 skill 3 脚本 ruff `F,E9` clean；3-phase 端到端实测通过。

