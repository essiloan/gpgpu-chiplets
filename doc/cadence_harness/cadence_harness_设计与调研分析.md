# cadence_harness — 调研分析与架构设计报告

> 主题：Babel 项目 Claude Code 数字 IC 全流程 harness 的开源版本调研 → 设计其 **Cadence 工具链**变体
> 工艺：ASAP7 7nm 预测 PDK ｜ 工具链依据：[`ASAP7_Cadence_调研报告.md`](../../ASAP7_Cadence_调研报告.md)
> 日期：2026-07-07 ｜ 更新：2026-07-08 ｜ 当前落地：`/home/s8/Babel/.claude`（运行时）+ `/home/s8/Babel/doc/cadence_harness`（文档）

本报告分五部分：(1) **开源 Babel harness 的详细调研分析**；(2) Cadence 工具链与 ASAP7 流程要点；
(3) 开源→Cadence 工具映射；(4) **cadence_harness 完整架构设计**；(5) 落地与限制。

---

## 第一部分　开源 Babel harness 详细调研分析

Babel 是运行于 Claude Code 之上的 **AI 原生 Chiplet 设计框架**，由 **5 个 Agent + 34 个 Skill +
10 个 Hook + 7 个 JSON Schema** 组成，覆盖 `idea → PRD → ARCH → MAS → RTL → VERIF → SYNTH → PD → GDSII`
全流程，全开源 EDA 工具链（Yosys/OpenSTA/Magic/QRouter/KLayout/Netgen/Verilator/ABC），固定 ASAP7 PDK。
原开源 harness 配置曾位于 `Babel/.claude/`；当前已按用户要求备份至 `/home/s8/Babel/.claude-opensourses`，active `/home/s8/Babel/.claude` 由 Cadence harness 接管。

### 1.1 总体架构（5-Agent 流水线）

```
用户需求 → [bba-architect] → bba-guru-rtl → bba-guru-verification → bba-guru-synthesis → bba-guru-pd → signoff
              ↑___________________________ *-needs-fix 回流 ___________________________|
```

- **Agent 间通过 labeled issue / 文件 handoff 协作**：`designs/<name>/.handoff/<label>.md`。
- 正向 label：`ready-for-rtl → ready-for-verification → ready-for-synth → ready-for-pd → signoff`。
- 反向 label：`arch-needs-fix | rtl-needs-fix | synth-needs-fix | pd-rework | escalate-user`。
- **v1.3 MVP**：`pipeline-advance.sh` 仅打印下一阶段 slash command 提示，不自动 dispatch。

### 1.2 五个 Agent 的契约（调研所得）

每个 agent 文件自述为"canonical contract — 运行时无需外部 spec"，统一段序：
`Role → Embedded Policies → Pipeline Position → Core Responsibilities → IO Contract → Workflow →
Convergence/Failure → Escalate-user → Acceptance Criteria → Edge Cases → Skills You Call →
Resources → What You Must NOT Do → Output Style → Benchmark Logging → Project Rules`。

| Agent | model | color | Bash | 单阶段上限 | 全局上限 | 写域 |
|-------|-------|-------|------|-----------|---------|------|
| bba-architect | opus | magenta | ❌（仅 Skill） | 3 | 10 | `{idea,PRD,arch_spec,mas,ADR,.handoff}`+wiki stubs |
| bba-guru-rtl | sonnet | blue | ✅ | lint 3 | 10 | `{rtl,.handoff}`+wiki/cbb stubs |
| bba-guru-verification | sonnet | green | ✅ | cov 8 | 10 | `{verif,tb,sim_results,coverage,test_report,.handoff}` |
| bba-guru-synthesis | sonnet | cyan | ✅ | timing 6 | 10 | `{constraints,cdc,synth,synth_report,.handoff}` |
| bba-guru-pd | sonnet | red | ✅ | total 8 (DRC3/LVS2/STA3) | 10 | `{pd,gdsii,pd_report,.handoff}` |

**关键跨 agent 不变量**：
- `PIPELINE_GATE`：synthesis 的 `COVERAGE_GATE` 必须与 verification 的 `PIPELINE_GATE` 数值一致（100/100/95/90）。
- 新鲜度（fix H-07/CR-5）：下游 pickup 时重算上游 `outputs[]` 的 sha256，drift 即拒收。
- 双计数器：per-agent `fix_iter.json` + 跨 agent `global_fix_iter.json`（硬上限 10）。
- 可恢复性禁令：禁止 `rm`/`git reset`/`git checkout --`，改用 `mv temp/deleted/`。

### 1.3 Skill 体系（8 大类）与 `bb-invoke-*` 范式

8 类：规格设计（`bb-prd/bb-arch/bb-mas/bb-rtl-coder`）、知识检索（`bb-search-*`/`bb-get-interface-template`）、
RTL 静态分析（`bb-parse-ast/bb-trace-signal-path/bb-find-module-deps`）、**EDA 工具调用（`bb-invoke-*`）**、
验证约束生成（`bb-create-verif-plan/bb-generate-tb/bb-collect-coverage/bb-check-lint/bb-check-cdc/bb-create-sdc/bb-create-floorplan`）、
质量门禁（`bb-gate`）、评审（`bb-spec-review/bb-code-review`）、Issue 管理（`bb-create/list/close-issue`）。

**`bb-invoke-*` 是 harness 的 EDA 抽象层，遵循严格的 render→run→parse 三段范式**（这是本设计要原样复制到 Cadence 的核心）：

```
.claude/skills/bb-invoke-<tool>/
├── SKILL.md              # 8 段：职责(含"禁止使用:Task/Agent/Skill")/Input Args/Output Contract/N-Phase/收敛失败/资源索引
├── scripts/
│   ├── render_<tool>*.py # Phase 1：纯字符串拼接，生成工具输入(TCL/bash/cfg)
│   ├── run_<tool>.py     # Phase 2：source env → 版本钉死 → timeout → 跑工具 → 日志尾追加 exit:<rc>
│   └── parse_<tool>*.py  # Phase 3：正则日志 + 检查产物 → <tool>_<stamp>.json
├── references/*.md       # PDK/输入速查
└── Gotcha/*.md           # 已知坑
```

**统一输出 JSON 契约**：`artifact_path / script_path / log_path / valid(bool) / error(string|null)` +
领域指标 + 哨兵 `VERSION_MISMATCH / *_TIMEOUT / LICENSE_*`。所有产物落在
`designs/<name>/{synth,synth_parallel,pd,sim_results,gdsii}/`，带 `<stamp>=YYYYMMDD-HHMMSS`。

**run 脚本统一前奏**：① `source $BB_CAD_ENV`（默认应指向 `.claude/scripts/cadence_env.sh`，本机路径只作为 local override）；
② 版本 grep `cadence_tool_versions.md` 中的钉死串，不符即 `VERSION_MISMATCH`。

### 1.4 质量门禁引擎（`_gate_common`）

单一参数化 `bb-gate <domain>`（取代历史上 4 个从未落地的 `bb-gate-*-quality`）。引擎
`gate_runner.py`：CLI `python gate_runner.py <gate_type> <artifact> [--output]`，`GATE_CONFIGS`
按 domain 配 `required_fields` + `checks{lambda}`；`run_gate` 先查字段存在再跑谓词，全部 AND；
退出码 0=pass/1=fail/2=error。**耦合契约**：gate 谓词名 ↔ schema 字段名 ↔ render 字段名 三处必须原子一致更新。

| domain | 关键检查 |
|--------|---------|
| rtl | lint_clean / modules_nonempty / file_list_valid |
| test | functional_coverage==100 / line==100 / branch≥95 / toggle≥90 |
| synth | timing_met(wns≥0 & all corners) / area>0 / cell_count>0 |
| pd | drc_violations==0 / lvs_match / all timing_corners met / gds exists |

### 1.5 Hooks（7 个）+ `lib/common.sh`

settings.json 绑定 hook 到 Claude Code 事件；hook 经 stdin 收 JSON，`exit 2` 阻断，stderr 反馈。

| Hook | 事件 | 阻断 | 作用 |
|------|------|------|------|
| validate-bash-cmd | PreToolUse/Bash | ✅ | 危险模式(curl\|sh/反 shell/mkfs/dd/>/etc) + **可恢复性禁令(rm/git-reset)** + 密钥脱敏 |
| commit-quality-gate | PreToolUse/Bash | ✅ | `git commit` 时按 stage 分类，要求所触 design/stage 有 pass=true 的 quality_gate_*.json（M-13 按 design 作用域） |
| write-arch-freeze-check | PreToolUse/Write | 警告 | MAS 冻结(ready-for-rtl 存在)后改 rtl/mas 警告 |
| change-propagate | PostToolUse/Write | 通知 | 写 artifact → 写 `.stale/<downstream>.stale`(含 sha256) |
| pipeline-advance | PostToolUse/Write | 通知 | 写 handoff → 打印下一 slash command |
| validate-input-schema | UserPromptSubmit | ✅ | 校验 bba-guru-* 上游 artifact schema，失败建 `<up>-needs-fix`；缺 jsonschema 则 fail-closed；10MB 上限 |
| session-summarize | SessionEnd | 通知 | 会话摘要(≤30 份滚动，>14 天移 temp/deleted/) |

`lib/common.sh` 提供：`read_stdin_json / ti_field(经 env var 传字段名防注入,D8-07) / json_field /
design_from_path / iso_now / stamp_now`。CWD 锚点(D3-04)优先 `$CLAUDE_PROJECT_DIR` 再 `git toplevel`。

### 1.6 JSON Schema（7 个，draft-07）

全部 `additionalProperties: true`（除 `fix_iter` 严格）。`inputs[]/outputs[]` 强制 sha256 正则；
标识符带字符集正则（防路径穿越/Shell 注入）。`test_report` 覆盖率用嵌套 `code_coverage.{line,branch,toggle}`(fix C-01)。

| schema | required 关键字段 |
|--------|-----------------|
| idea | design_name, protocols, target_freq_mhz, target_pdk(enum asap7) |
| mas | design_name, top_module, modules, clock_domains, io_timing, io_ring, cdc_waivers, outputs, inputs |
| rtl_artifact | design_name, top_module, modules, file_list, outputs, inputs, lint_clean |
| test_report | functional_coverage, code_coverage{line,branch,toggle}, tests, inputs |
| synth_report | wns_ns, tns_ns, area_um2, cell_count, corners[] |
| pd_report | drc_violations, lvs_match(兼容字段：LEC+connectivity surrogate), timing_corners[], gds_path, physverify_ok, ir_drop_mv, em_violations, power_mw, inputs |
| fix_iter | per_agent, global(≤10), correlation_ids[]（严格 additionalProperties:false） |

### 1.7 参考文件与约定

`references/tool_versions.md`（开源工具钉死）、`asap7_corners.md`（角命名 `<p>_<v>v_<t>c`）、
`conventions.md`（破折号/超时覆盖 `BB_TIMEOUT_*`/schema 一致性/hook 注册等一致性补丁）。

### 1.8 开源 harness 的已知瓶颈（本机实测，2026-07-07）

1. **yosys-abc SIGABRT**：任意非平凡组合逻辑崩溃（return 134），开源综合合成路径被阻断。
2. **bb-invoke-yosys 的 TCL 模式 bug**：`yosys -c` 不注册 yosys 命令，须 `yosys -s`。
3. **Genus 25.12 拒绝旧 API**：`set_attribute/set_target_library/read_db` 全失败，需 MMMC `read_lib` 流。
4. **PD 后端无真正 CTS**：Magic/QRouter 无时钟树综合，时钟质量受限。

→ 这些正是 Cadence 变体要解决/规避的问题。

---

## 第二部分　Cadence 工具链与 ASAP7 流程要点（依据调研报告）

### 2.1 ASAP7 PDK（给 Cadence 用的资产）

ASAP7 是 ASU+ARM 的**预测性 7nm FinFET PDK**（不可流片，V_DD=0.7V，BSIM-CMG）。`asap7sc7p5t_28`
（7.5-track r28）为主力标准单元库。给 Cadence 用的关键资产（本机 `~/PDK/asap7`）：

- **LEF**：`LEF/*.lef`（cell）+ `techlef_misc/asap7_tech_1x_201209.lef`（tech，加载须先 tech 后 cell）
- **Liberty**：`LIB/NLDM/*<corner>*.7z`（按功能组 INVBUF/SIMPLE/AO/OA/SEQ × V_T SLVT/LVT/RVT/SRAM × 角 TT/SS/FF 分文件，须 7z 解压）
- **QRC tech file**：`qrc/qrcTechFile_typ03_scaled4xV06 (server r28 default; override per corner if calibrated files are added)`（寄生提取，按角绑定）
- **GDS**：`GDS/*.gds`（streamOut `-merge` 用）
- 金属叠层 9 层 + Pad：M1–M3(36nm,SAWP) / M4–M5(48nm) / M6–M7(64nm) / M8–M9+Pad(80nm)；M1 留单元内，M8/M9 走电源/时钟。

### 2.2 Cadence 数字流程总览

```
RTL ─► Genus ─► netlist.v ─► Innovus ─► DEF/GDS/SPEF
                     │                          ├─► Innovus timing / rail-analysis
                     ├─► Conformal LEC          ├─► Quantus QRC via extractRC
                     └─► Xcelium (RTL/gate sim) └─► Pegasus/Calibre DRC/LVS upgrade path
```

**各工具职责**：Genus（综合，PLE+多 V_T）｜Xcelium/xrun（功能仿真+coverage/cov_work；IMC 当前未发现）｜
Innovus（统一 P&R：floorplan/place/CTS(ccopt)/route(NanoRoute)/opt/extractRC/streamOut）｜
Quantus via Innovus（QRC 寄生提取→SPEF）｜Innovus integrated timing（MMMC STA）｜
Innovus rail-analysis（IR/power/current-density evidence，0.7V 必跑）｜
Conformal LEC（逻辑等价）｜JasperGold（形式：CDC/RDC/SVA proof/lint）｜
Pegasus/Assura/Calibre（foundry/GDS-level DRC/LVS/PEX 升级路径）。

**ASAP7 上 Cadence 的硬性要求**：① Genus 必须开 PLE，否则网表 Innovus 走不通；② 多 V_T 全读让综合器按 cell 选阈值；③ MMMC 三角（SS/TT/FF）签核；④ rail-analysis/IR evidence 必跑（0.7V 极敏感）。当前服务器未发现 standalone Voltus。

### 2.3 本机已装 Cadence 工具（实测 2026-07-07）

| 工具 | 版本 | 路径 |
|------|------|------|
| Genus | 25.12-s067_1 | `/data/eda_tools/z_cadence/genus/25.12-s067_1/bin/genus` |
| Xcelium (xrun) | 26.03-a081 | `/data/eda_tools/z_cadence/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081/tools.lnx86/inca/bin/64bit/xrun` |
| Innovus | 25.12-s079_1 | `/data/eda_tools/z_cadence/bin/innovus`（wrapper 必用；含 NanoRoute、integrated timing、QRC/rail-analysis 命令） |
| JasperGold | 2026.03 FCS | `…/jq26/…/jaspergold` |
| Conformal LEC | 25.20-s200 | `/data/eda_tools/z_cadence/conformal/lec.25.20-s200/bin/lec` |
| Joules wrapper | xrun 26.03 backend | `/data/eda_tools/z_cadence/bin/joules`（`joules -version` 打印 xrun 版本，不等同 standalone Voltus） |
| **未装独立二进制 / 未在 PATH** | — | Tempus、Voltus、Quantus、Pegasus、Assura、Calibre（→ 须有降级/升级方案，见 3.3） |

License：由站点环境或私有 `BB_CAD_LIC_FILE` 提供；正式笔记不记录 endpoint。缺 license 时必须返回 `LICENSE_CHECKOUT_FAILED`，不得伪造通过。

---

## 第三部分　开源 → Cadence 工具映射

| 流程角色 | Babel（开源） | cadence_harness（Cadence） | 备注 |
|---------|--------------|---------------------------|------|
| Lint | verible-verilog-lint | **JasperGold `-checklint`** / `xrun -lint` 回退 | 规则配置文件替换 |
| 功能仿真 | Verilator | **Xcelium (xrun)** | UVM 原生支持 |
| 覆盖率 | verilator_coverage (LCOV) | Xcelium `cov_work/`；**IMC 当前未发现** | `bb-collect-coverage` fail-closed |
| CDC / RDC | pyverilog/verible AST 启发式 | **JasperGold CDC**（形式，含 RDC） | 能力升级 |
| 逻辑综合 | Yosys + ABC | **Genus**（PLE，多 V_T） | 解决 yosys-abc 崩溃 |
| STA | OpenSTA | **Innovus integrated timing**（standalone Tempus 升级路径） | MMMC |
| 等价性 (LEC) | —（无） | **Conformal LEC** | ★ 新增签核能力 |
| 形式性质 | —（无） | **JasperGold** | ★ 新增 |
| Floorplan/Place/CTS/Route | Magic + QRouter | **Innovus**（单工具，ccopt CTS） | 4→1 收敛 |
| 寄生提取 | Magic `extract` SPICE | **Quantus QRC via Innovus `extractRC`** → SPEF | 不直接跑 PATH 上的 `quantus` |
| 功耗 / IR / current-density | —（无） | **Innovus rail-analysis** | ★ 新增（0.7V 必跑；Voltus 为升级路径） |
| DRC | Magic / KLayout | **Innovus `verify_drc`**（+ Pegasus/Calibre 可选） | 见 3.3 |
| LVS / connectivity | Netgen (SPICE vs netlist) | **Conformal LEC** + Innovus `verifyConnectivity` | 逻辑等价 + 连接性 surrogate；不等价于 foundry physical LVS |
| GDSII 导出 | KLayout streamOut | **Innovus `streamOut`** | |

**净效应**：PD 后端 4 工具收敛为 1（Innovus，且获得真正的 CTS）；流程新增 Conformal LEC、JasperGold 形式/CDC、Innovus rail-analysis 等 Babel 缺失的商业工具能力。standalone Tempus/Voltus/Pegasus 仍是升级路径而非当前服务器事实。

### 3.1 工具无关 skill（直接继承，14 个）

`bb-prd / bb-arch / bb-mas / bb-rtl-coder / bb-find-module-deps / bb-create-verif-plan /
bb-spec-review / bb-code-review / bb-create-issue / bb-list-issues / bb-close-issue /
bb-search-protocol / bb-search-cbb / bb-get-interface-template` —— 均不硬编码 EDA 工具，
**输出契约不变**，从 Babel 继承。

### 3.2 需适配的 skill（6 个，Class-B）

| skill | 改动 |
|-------|------|
| bb-check-lint | verible → JasperGold checklint（xrun -lint 回退） |
| bb-check-cdc | AST 启发式 → JasperGold CDC（形式） |
| bb-create-sdc | SDC 生成复用；校验由 Genus/Innovus timing 承接；standalone Tempus 为升级路径；角默认 tt_0p77v_25c |
| bb-create-floorplan | **整模板重写**：Magic TCL → Innovus TCL |
| bb-generate-tb | TB 生成复用；lint 预检 verilator→`xrun -lint`；下游→bb-invoke-xcelium |
| bb-collect-coverage | verilator_coverage(LCOV)→Xcelium `cov_work/`；IMC 缺失时 `IMC_NOT_FOUND` |

### 3.3 DRC / LVS / STA 的现实缺口与解决（关键设计决策）

本机**无独立 Tempus / Voltus / Pegasus / Assura / Calibre**，`quantus` 也不在 PATH。纯 Cadence foundry/GDS-level DRC/LVS 无 deck，独立 STA/Voltus 无二进制。
设计采用**降级 + 开关**策略（不伪造通过）：

- **STA**：经 **Innovus 内置时序引擎**（`timeDesign`/`report_timing` + MMMC）签核；`bb-invoke-tempus`
  带 `--engine innovus|tempus` 开关，待 Tempus license 到位零代码切换。
- **IR / power / current-density**：经 **Innovus rail-analysis**（`set_rail_analysis_mode` /
  `analyze_rail` / `report_power_rail_results`）生成证据；`bb-invoke-voltus` 保留名称但当前执行引擎
  是 `innovus_rail_analysis`，standalone Voltus 到位后再升级。
- **QRC / SPEF**：不直接调用安装树里的 `quantus`（实测缺少 wrapper 库环境会失败），通过 Innovus wrapper
  的 `extractRC`/QRC 路径生成 SPEF。
- **DRC**：用 **Innovus `verify_drc`**（几何 + 连接性真实检查）；`bb-invoke-physverify` 带
  `--deck innovus|pegasus|calibre` 开关，deck 非 innovus 且二进制缺失时返回 `DECK_BINARY_NOT_INSTALLED`。
- **LVS / connectivity**：用 **Conformal LEC** 做 RTL↔netlist↔post-route **逻辑等价**
  + Innovus `verifyConnectivity` 做 in-design 连接性检查；这是 ASAP7 research-flow surrogate，
  **不是** Pegasus/Calibre/foundry deck 意义上的 physical LVS。

这套设计**每一阶段都用本机真实存在的工具**，且为商业签核升级预留零代码开关——是本 harness 的核心务实决策。

---

## 第四部分　cadence_harness 完整架构设计

### 4.1 设计原则

1. **框架完全同构**：5 agent / handoff 协议 / gate 引擎 / 7 hook / 7 schema / render-run-parse 范式全部原样继承，**仅换 EDA 引擎**。保证与 Babel 一致的质量门控、可追溯、可恢复性。
2. **引擎映射 + 能力增强**：每个开源工具映射到一个 Cadence 可运行路径；并引入 LEC / 形式 / rail-analysis 三项 Babel 缺失的能力。
3. **耦合契约保持**：schema↔gate↔render 三处字段名原子一致；输出 JSON 契约统一（`artifact_path/valid/error` + 哨兵）。
4. **务实降级**：缺二进制处用 Innovus 内置能力 + 开关，绝不静默放行。

### 4.2 流水线（与 Babel 同构，引擎标注）

```
[bba-architect] ─ready-for-rtl─► [bba-guru-rtl] ─ready-for-verification─►
   (bb-prd/arch/mas)                (bb-rtl-coder, JasperGold checklint)
                                                                       │
[bba-guru-verification] ─ready-for-synth─► [bba-guru-synthesis] ─ready-for-pd─► [bba-guru-pd] ─signoff─►
 (Xcelium cov_work, JasperGold formal;     (Genus, Conformal LEC,           (Innovus P&R, QRC/timing,
  IMC currently missing)                    JasperGold CDC, Innovus timing)  rail-analysis, LEC, verify_drc)
```

### 4.3 各 Agent 的适配点

- **bba-architect**：工具无关，仅说明下游为 Cadence 流程。其余（USER_GATE×3、spec-review、MAS schema）不变。
- **bba-guru-rtl**：lint 引擎 verible→JasperGold checklint（xrun -lint 回退）；写域/收敛/acceptance 不变。
- **bba-guru-verification**：仿真 verilator→**Xcelium**；覆盖率数据→Xcelium `cov_work/`，但当前服务器未发现 **IMC**，coverage parser 必须 fail-closed；新增可选 **JasperGold 形式 SVA 证明**；覆盖率门控数值不变。
- **bba-guru-synthesis**：综合 yosys→**Genus**（PLE/多 V_T）；CDC→**JasperGold CDC**（含 RDC）；STA→**Innovus integrated timing**（Tempus 为升级路径）；**新增 Conformal LEC**（synth 后等价）。收敛 6 次。
- **bba-guru-pd**：4 工具→**Innovus 单工具**（floorplan/place/CTS/route/opt/extract/streamOut）；**新增 Innovus rail-analysis IR/power/current-density evidence**；**新增 Quantus QRC via Innovus SPEF**；DRC→Innovus `verify_drc`；逻辑等价/连接性→**Conformal LEC** + verifyConnectivity；STA→**Innovus timing**（Tempus 为升级路径）。收敛 total 8（DRC3/LEC2/STA3）+ IR 软门。

### 4.4 Skill 清单（cadence_harness）

**9 个 Cadence 调用类**（`bb-invoke-*`，均含 render/run/parse 三段 + references + Gotcha）：
`bb-invoke-genus`（★范例）`bb-invoke-xcelium` `bb-invoke-innovus`（最大，多 action）`bb-invoke-tempus`
（`--engine innovus|tempus`）`bb-invoke-conformal`（LEC）`bb-invoke-jaspergold`（formal/CDC/lint）
`bb-invoke-voltus`（当前为 Innovus rail-analysis IR/power/current-density）`bb-invoke-quantus`（QRC/SPEF via Innovus）`bb-invoke-physverify`（`--deck` DRC/LVS）。

**6 个适配类**：bb-check-lint / bb-check-cdc / bb-create-sdc / bb-create-floorplan / bb-generate-tb / bb-collect-coverage。

**14 个继承类（工具无关）**：见 3.1。

**1 个门禁**：`bb-gate`（+ `_gate_common/gate_runner.py` 引擎、`render_gate_config.py`）。

### 4.5 Schema 适配（7 个）

字段名与 Babel 对齐（保耦合契约），仅按 Cadence 产物调整来源标注与少量新字段：
- `synth_report`：`wns/tns/corners` 源自 Innovus timing/Tempus upgrade path，`area/cell_count` 源自 Genus+Innovus qor，新增 `lec_match`（Conformal）、`cdc_clean`（JasperGold）。
- `pd_report`：`drc_violations`(Innovus verify_drc)、`lvs_match`(兼容字段：Conformal LEC + verifyConnectivity surrogate，不代表 foundry physical LVS)、`timing_corners`(Innovus MMMC/Tempus upgrade path)、**新增且必填 `ir_drop_mv`/`em_violations`/`power_mw`(Innovus rail-analysis；Voltus 为升级路径)**、`physverify_ok`(取代 klayout_verify_ok)。
- `idea`：`target_pdk` enum 保留 asap7，可扩展厂商 PDK。

### 4.6 Hook 适配

7 hook 逻辑原样继承（含可恢复性禁令、commit-quality-gate 按 design 作用域、schema 校验 fail-closed）。
仅：`change-propagate` 写 `.stale` 时带 `toolchain: cadence`；env 脚本 `BB_EDA_ENV`→`BB_CAD_ENV`；
超时覆盖前缀 `BB_TIMEOUT_*`→`BB_CAD_TIMEOUT_*`。

### 4.7 完整目录树（当前 active deployment）

```text
/home/s8/Babel/
├── .claude/                                      # active cadence_harness runtime/config root
│   ├── settings.json
│   ├── CLAUDE.md
│   ├── identity.json
│   ├── cadence-harness.json
│   ├── scripts/{cadence_env.sh,audit_harness_layout.py}
│   ├── agents/{bba-architect,bba-guru-{rtl,verification,synthesis,pd}}.md
│   ├── commands/{bba-*.md,bb-*.md}
│   ├── hooks/{bb-hook-*.sh,lib/common.sh}
│   ├── schemas/{idea,mas,rtl_artifact,test_report,synth_report,pd_report,fix_iter}.schema.json
│   ├── references/{cadence_tool_versions,asap7_cadence_corners,asap7_cadence_assets,
│   │               conventions,cadence_flow_overview,deployment_to_babel_claude}.md
│   └── skills/{bb-*,_gate_common}/...
├── .claude-opensourses/                         # preserved open-source harness backup
└── doc/cadence_harness/                         # human-facing Cadence harness docs
```

### 4.8 关键 Cadence 专属设计决策（汇总）

| 决策 | 实现 |
|------|------|
| MMMC 一等公民 | Innovus `create_corner`×3 + `update_corner`(lib+qrc) 一次配好，Innovus timing 签核；Tempus 为升级路径 |
| PLE 强制开 | bb-invoke-genus renderer 默认 `enable_ple true`（ASAP7 硬性） |
| 多 V_T 全读 | Genus/Innovus 一律 SLVT+LVT+RVT 一起 read |
| Innovus 一体化 | bb-invoke-innovus 单 skill 覆盖 init→…→streamOut，取代 magic+qrouter+klayout |
| Conformal LEC | synth 后 + post-route 两次逻辑等价；与 verifyConnectivity 共同构成 research-flow surrogate，但不替代 physical LVS |
| JasperGold 形式/CDC | verification 阶段证 SVA，synthesis 阶段形式 CDC/RDC（取代 AST 启发式） |
| Rail-analysis IR/current-density | pd 必跑，软门 < 35mV（5%×0.7V）；standalone Voltus 为升级路径 |
| 缺二进制降级 | tempus→Innovus 时序；voltus→Innovus rail-analysis；quantus→Innovus extractRC；DRC→Innovus verify_drc；带 `--engine/--deck` 开关 |
| License 不可静默 | 缺 license 返回 `LICENSE_CHECKOUT_FAILED`→escalate-user |
| 版本钉死 | run_*.py grep `cadence_tool_versions.md` 串，drift 即 `VERSION_MISMATCH` |

---

## 第五部分　落地与限制

### 5.1 使用
```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
# 所有 Python 调用统一使用：$BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python
claude
> /bba-architect designs/my_ip → … → /bba-guru-pd → GDSII
```

当前审计命令：
```bash
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py \
  --root . \
  --mode deployed \
  --check-python \
  --check-commands \
  --check-pdk \
  --check-native-sim
```

### 5.2 诚实的限制
- Tempus / Voltus / Pegasus / Assura / Calibre 独立二进制不在本机，Quantus 不在 PATH → 用 Innovus timing/rail/extractRC + Conformal 替代（带开关，零代码升级）。
- ASAP7 预测 PDK，PPA 仅相对有效，不可流片；无完整 IO 库（IO ring 为 pin 计划）/ 无 SRAM（用 FakeRAM2.0）/ 仅 3 角（无 SF/FS/Monte Carlo）。
- Cadence 工具依赖 license；由站点环境或私有 `BB_CAD_LIC_FILE` 提供，正式笔记不记录 endpoint。

### 5.3 升级路径
- Tempus license 到位 → `bb-invoke-tempus --engine tempus`。
- Standalone Voltus 到位 → 将 `bb-invoke-voltus` 从 `innovus_rail_analysis` 升级为 Voltus runner，并重新验证 Tcl 命令签名。
- Pegasus/Calibre 到位 → `bb-invoke-physverify --deck pegasus|calibre`。
- 厂商 PDK（TSMC/GF/Samsung）→ 扩展 `idea.schema.json` 的 `target_pdk` enum + 新增 assets 参考。

---

> 报告完。本 harness 的每一阶段均用本机真实存在的 Cadence 工具实现，框架与 Babel 完全同构，
> EDA 引擎 1:1 替换并新增 LEC / 形式 / IR 三项签核能力；缺二进制处务实降级且预留零代码升级开关。
