---
title: "bba-guru-pd 多 Subagent 重构调研、评估与实施规划"
type: design-note
status: proposed
decision_status: recommended-for-implementation
implementation_readiness: conditional-after-stage-0-and-shadow-evals
created: 2026-07-11
updated: 2026-07-11
scope: "Babel cadence_harness physical-design orchestration and subagent decomposition"
confidence: high
evidence_status: "static architecture audit, live server capability probe, and official-source review; no complete split-flow end-to-end PD run available"
source_links:
  - "local:.claude/agents/bba-guru-pd.md"
  - "local:.claude/commands/bba-guru-pd.md"
  - "local:.claude/schemas/pd_report.schema.json"
  - "local:.claude/skills/bb-create-floorplan/SKILL.md"
  - "local:.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:.claude/skills/bb-invoke-tempus/SKILL.md"
  - "local:.claude/skills/bb-invoke-voltus/SKILL.md"
  - "local:.claude/skills/bb-invoke-physverify/SKILL.md"
  - "local:.claude/skills/bb-invoke-conformal/SKILL.md"
  - "local:.claude/skills/bb-invoke-quantus/SKILL.md"
  - "local:.claude/references/project_directory_architecture.md"
  - "local:.claude/references/cadence_tool_versions.md"
  - "local:.claude/references/asap7_cadence_corners.md"
  - "local:.claude/skills/bb-invoke-tempus/references/mmmc_recipe.md"
  - "local:wiki/physical-design/flow/physical-design-stage-architecture-and-evidence-map.md"
  - "local:wiki/physical-design/mmmc/mmmc-mode-corner-view-contract.md"
  - "local:wiki/tools/cadence/flow/cadence-mmmc-corner-and-signoff-coverage-map.md"
  - "url:https://code.claude.com/docs/en/sub-agents"
  - "url:https://code.claude.com/docs/en/hooks"
  - "url:https://code.claude.com/docs/en/permissions"
  - "url:https://code.claude.com/docs/en/slash-commands"
  - "url:https://code.claude.com/docs/en/agent-teams"
  - "url:https://github.com/anthropics/claude-code/issues/23506"
  - "url:https://github.com/anthropics/claude-code/issues/27755"
  - "url:https://www.anthropic.com/engineering/building-effective-agents"
  - "url:https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents"
  - "url:https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents"
  - "url:https://www.anthropic.com/engineering/harness-design-long-running-apps"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/innovus-implementation-system-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/tempus-timing-signoff-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/quantus-extraction-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/pegasus-verification-system-ds.html"
  - "url:https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/conformal-ai-studio.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/cadence-modus-dft-software-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
topic_tags:
  - area/eda-tools
  - area/physical-design
  - concept/claude-code-subagent
  - concept/harness-engineering
  - concept/provenance
  - concept/checkpoint-recovery
  - concept/mmmc
  - concept/cadence
  - concept/evidence-driven-flow
  - status/design-relevant
---

# bba-guru-pd 多 Subagent 重构调研、评估与实施规划

## 0. 文档定位

本文针对 `/home/s8/Babel/.claude/agents/bba-guru-pd.md` 及其直接依赖的 command、skills、schemas、hooks、references 与 run-artifact contract 进行系统审计，回答以下问题：

1. 当前 agent 的流程是否过长、过于复杂；
2. 复杂度来自 prompt 长度、EDA runtime，还是职责和状态耦合；
3. 哪些 physical-design 阶段应继续由同一 agent 负责，哪些阶段应拆分；
4. Cadence Genus/Innovus/Quantus/Tempus/Voltus/Pegasus/Conformal/Modus/Integrity 3D-IC 的专业职责边界如何约束 harness 拆分；
5. Claude Code 2.1.195 下 nested subagent、hooks、skills、permissions、resume 与 background execution 的真实语义是什么；
6. 多 agent 之间如何传递 immutable checkpoint、寄生参数、analysis views、activity、deck、失败类型与 iteration；
7. 如何在不破坏 `/bba-guru-pd`、`ready-for-pd` 和现有 `pd_report.json` 外部合同的情况下迁移。

本文是重构设计提案，不表示重构已经实施。当前服务器不存在可用于统计 split-flow 真实平均 turnaround time、license contention、peak memory 或恢复成功率的完整 end-to-end PD run bundle；因此 runtime 分析只使用 workflow、实际 timeout 配置和 tool invocation 数量推导，明确标为 configured upper bound，而不是 measured runtime。

本文同时采用三条边界：

- **产品能力边界**：Cadence 官方资料用于定义工具职责与集成关系，不证明 Chiplet_Server 已安装对应 binary、feature 或 license；
- **服务器事实边界**：binary、version、wrapper、Tcl command 与 PDK 资产以 2026-07-11 live probe 和本地 reference 为准；
- **签核声明边界**：当前 ASAP7 research flow 不具备 foundry-qualified Pegasus deck、独立 Tempus/Voltus 或独立 RC-corner techfiles，不得使用 tapeout-ready/foundry-signoff 语义。

## 1. 结论先行

### 1.1 总体判断

`bba-guru-pd` 的 Markdown 文件本身并不异常冗长，但其运行职责已经超过单一 subagent 的合理闭合边界。

| 判断维度 | 结论 | 依据 |
| --- | --- | --- |
| Prompt 长度 | 不是首要问题 | 当前 agent 为 129 行、1339 words，短于 verification agent。 |
| Workflow 长度 | 过长 | 一次调用承担 13 个 workflow steps。 |
| 领域跨度 | 过宽 | 同时拥有 floorplan/P&R、QRC、STA、IR/EM/power、DRC/connectivity、LEC、GDS release、report、lesson。 |
| 状态复杂度 | 过高 | 一个 context 同时维护 Innovus database revision、各类报告、重试、升级和 final claim。 |
| EDA runtime | 固有较长且存在重复 | Clean pass 至少启动 4 次 Innovus 和 1 次 Conformal；Step 3 与 Steps 4/6 重复 extraction/timing/DRC。 |
| 可恢复性 | 不足 | 缺少独立 floorplan/place/CTS/route checkpoint action 和 route-revision fan-in。 |
| 提取所有权 | 不清 | Quantus 结果同时服务 timing 与 power，却被并入 timing owner。 |
| 签核声明 | 易被高估 | `signoff`、`physverify_ok`、`lvs_match` 仍需 prose 才能避免误读。 |
| 是否拆分 | 应拆分 | 采用 1 个 coordinator + 8 个 closure-owner workers。 |

专业结论是：**当前问题不是 agent 文档太长，而是一个 agent 同时充当 floorplan/implementation engineer、extraction engineer、timing engineer、power-integrity engineer、physical-verification engineer、formal auditor 和 release manager。**应保留 Innovus 内部紧耦合实现阶段，同时把具有独立输入、证据、失败语义和升级 owner 的 closure domain 拆成 subagent。

上一版 `1+7` 方案应进一步精进为 `1+8`：新增 `bba-pd-extraction`。Cadence Quantus 是连接 implementation、Tempus 和 Voltus 的独立 parasitic-extraction domain；若由 timing worker 私有，会让 power 依赖 timing 的内部产物，也会诱发重复 extraction。独立 extraction worker 只负责生成 content-addressed parasitic set，不负责 timing 或 power 结论。[CAD-QUANTUS]

同时，`route_revision` 不足以作为唯一 join key。Metal fill、physical ECO、cell movement、PDN 修改、GDS merge 输入变化都可能在 route 完成后改变物理实现。目标架构应使用：

```text
physical_revision + immutable checkpoint hash + provenance vector
```

其中 provenance vector 至少包含 constraint set、analysis view set、parasitic set、activity set、deck set、logical netlist 与 release candidate hash。只有这些字段满足各自 dependency rule，fan-in 才有效。

### 1.2 预期收益

拆分后的主要收益不是把 Innovus 本身变快，而是：

- 降低每个 agent 的 context 与决策熵；
- 避免 parser、license 或单项 signoff 失败导致整条 PD 流程重跑；
- 让每类 failure 拥有唯一 owner 和唯一升级路径；
- 确保 extraction、timing、power、DRC 和 LEC 消费兼容的 immutable physical revision；
- 防止先 streamOut、后 ECO/fill 导致 stale GDS；
- 避免同一 typ03 QRC 文件被伪装成三个独立 RC corner 并重复提取；
- 使 crash/resume、stage retry、evidence audit 和 local-learning 更可控；
- 为未来 standalone Tempus、Voltus、Pegasus 和 Quantus 接入保留 engine-independent agent boundary。

### 1.3 本轮相对上一版的关键精进

| ID | 精进项 | 决策 |
| --- | --- | --- |
| R1 | Worker 拓扑 | `1+7` 调整为 `1+8`，新增 extraction owner。 |
| R2 | Revision 语义 | `route_revision` 升级为 `physical_revision`；route revision 仅作为兼容字段。 |
| R3 | Fan-in | 从单 checkpoint hash 升级为 dependency-aware provenance vector。 |
| R4 | GDS release | 区分 candidate export、GDS-level verification 与 immutable promotion。 |
| R5 | Claim model | 每个 domain 独立 `evidence_grade`，final claim 取必需 domain 的最低等级。 |
| R6 | MMMC/QRC | 显式记录 SS/TT/FF Liberty + typ03 QRC reuse；按唯一 QRC techfile hash 去重提取。 |
| R7 | Claude version | 把 v2.1.172/187/193/195 已支持能力与 v2.1.196+ 能力分开，禁止套用未来版本语义。 |
| R8 | Hook authority | Hooks 只做策略与 fail-closed validation，不作为 flow state 或 EDA 完成事实源。 |
| R9 | Long-run recovery | Mutable state 增加 append-only event journal；agent transcript/resume 只是优化，不是恢复前提。 |
| R10 | Engine probe | 需要 vendor/version signature；`/usr/sbin/pvs` 同名碰撞不得识别为 Cadence PVS。 |

## 2. 调研方法与证据分级

### 2.1 已检查的本地事实源

本轮直接读取并交叉核验：

- `bba-guru-pd` agent 与 command；
- `pd_report.schema.json`、PD gate predicates 和 handoff hooks；
- floorplan、Innovus、Tempus、Voltus、PhysVerify、Conformal、Quantus skills；
- 相关 render/run/parse scripts；
- `settings.json` 中实际 timeout、permissions 和 hooks；
- `cadence_tool_versions.md` 与 2026-07-11 live binary/version probe；
- ASAP7 Liberty/QRC corner binding 与 MMMC recipe；
- project directory/run-manifest contract；
- `wiki/physical-design` 与 `wiki/tools/cadence` 的 stage/evidence maps；
- 当前 `designs/*` 中是否存在完整 PD run artifacts。

### 2.2 外部权威来源

| 来源 | 用途 | 证据等级 |
| --- | --- | --- |
| Claude Code custom subagents | nested agents、fresh context、tools、depth、resume、version gates | 官方 primary |
| Claude Code hooks/permissions/skills | lifecycle、blocking point、command/skill compatibility、permission precedence | 官方 primary |
| Anthropic agent/harness engineering | simplicity、orchestrator-worker、context reset、external evaluator、incremental state | 官方 engineering |
| Cadence Digital Full Flow/Genus/Modus | synthesis、DFT 与 PD 输入边界 | 官方 primary |
| Cadence Innovus | placement/clocking/routing/optimization 的耦合关系 | 官方 primary |
| Cadence Tempus | STA/MMMC/SI/ECO 与 IR-aware timing domain | 官方 primary |
| Cadence Quantus | implementation/signoff extraction、RCDB/SPEF、Tempus/Voltus integration | 官方 primary |
| Cadence Voltus | power、static/dynamic IR、EM/current density、activity 与 package context | 官方 primary |
| Cadence Pegasus | foundry-deck physical verification、metal fill、GDS/OA signoff | 官方 primary |
| Cadence Conformal | independent logical equivalence、ECO、low-power audit | 官方 primary |
| Cadence Integrity 3D-IC | die-level PD 与 2.5D/3D system analysis 边界 | 官方 primary |
| Anthropic Claude Code GitHub issues | hook/agent behavior的历史问题线索，不作为当前规范 | 社区 contextual |

### 2.3 证据边界

本轮没有执行完整 Innovus P&R、rail analysis 或 post-route closure。以下内容属于已验证事实：文件、配置、脚本逻辑、tool availability、Claude Code version、timeout inheritance、path contract、schema/gate behavior、Liberty/QRC binding 和官方产品职责。以下内容属于工程推断：真实平均 runtime、license contention 概率、拆分后吞吐提升比例、推荐 maxTurns 与并行度。后者只能通过 shadow run 关闭。

### 2.4 证据等级和引用规则

| 等级 | 定义 | 可支持的结论 |
| --- | --- | --- |
| L0 | 未验证建议 | 只能进入 backlog。 |
| L1 | 社区经验/issue | 可提示风险，不可覆盖官方文档或 live probe。 |
| L2 | 本地静态事实 | 可判断 harness 当前合同与代码行为。 |
| L3 | Live server probe | 可判断当前 binary/version/path/signature；不等于 license 功能全量验证。 |
| L4 | 官方产品/Claude Code 文档 | 可定义产品职责与运行语义；需按版本门控。 |
| L5 | Reproducible end-to-end run | 才能关闭 runtime、QoR、恢复和最终 gate 行为。 |

正文中的 `[CC-*]`、`[ANTH-*]`、`[CAD-*]` 与 `[LOC-*]` 在 Appendix D 映射到具体来源。产品 marketing 数字只用于理解能力方向，不用于推算本项目 QoR 或 TAT。

## 3. 当前 bba-guru-pd 架构

### 3.1 Agent 基本信息

| 项目 | 当前值 |
| --- | --- |
| Agent | `.claude/agents/bba-guru-pd.md` |
| Model | `sonnet` |
| Lines / words | 129 / 1339 |
| Numbered workflow steps | 13 |
| Core EDA skills | 7 |
| Tool surface | Read、Write、Edit、Grep、Bash、Skill、TaskCreate/Update/List |
| Delegation tool | 当前没有 `Agent` |
| Overall design iteration | 8 |
| Declared local caps | DRC 3、LEC 2、STA 3 |
| External input | `ready-for-pd` + `synth_report.json` |
| External output | `pd_report.json` + `signoff` |

`TaskCreate/TaskUpdate/TaskList` 是任务列表管理 surface，不等价于用于生成 nested worker 的 `Agent` tool。因此当前 agent 即使运行在支持 nested subagent 的 Claude Code 版本上，也不会自动拆分工作。

### 3.2 当前流程

```text
ready-for-pd
  -> synth gate / hash / CDC check
  -> floorplan fragment
  -> unified Innovus:
       init -> floorplan -> PDN -> place -> CTS -> route -> opt
       -> extractRC -> timeDesign -> DEF/saveDesign -> streamOut -> verify_drc
  -> integrated post-route STA
  -> Innovus rail/power/current-density
  -> Innovus DRC/connectivity/geometry
  -> Conformal LEC
  -> confirm GDS
  -> optimization/escalation loop
  -> pd_report + lessons + signoff
```

### 3.3 运行规模与 configured timeout

`.claude/settings.json` 设置 `BB_CAD_TIMEOUT_DEFAULT=3600`。各 run script 先读取该全局值，再使用代码中的 `TIMEOUT_DEFAULT`；因此未设置 tool-specific override 时，Innovus、integrated timing、rail、physverify、Conformal 和 Quantus 的有效 timeout 均为 3600 seconds。

| Clean-pass invocation | Process | Effective timeout ceiling |
| --- | --- | ---: |
| Unified P&R | Innovus | 1 h |
| Post-route timing | Innovus | 1 h |
| Rail/power | Innovus | 1 h |
| Physical verify | Innovus | 1 h |
| Post-route LEC | Conformal | 1 h |
| Optional explicit QRC | Innovus | +1 h per invocation |

因此不含 optional QRC 的串行 clean pass 配置上限约为 5 h；包含一次显式 Quantus/QRC invocation 后约为 6 h。该数字不是预期 runtime，只说明在最坏 timeout 情况下单次 agent 可能长期占用一个 context。现有 iteration caps 不一致，无法给出严谨的全流程最大上界。

### 3.4 2026-07-11 live capability snapshot

本轮通过 `ssh Chiplet_Server` 重新执行非破坏性 path/version probe。结果如下：

| Domain | Live engine | Version/signature | Harness status |
| --- | --- | --- | --- |
| Physical implementation | `/data/eda_tools/z_cadence/bin/innovus` | Innovus `25.12-s079_1`; NanoRoute同版本 | available |
| Synthesis | Genus | `25.12-s067_1` | available upstream |
| Simulation | Xcelium `xrun` | `26.03-a081` | available upstream |
| Logical equivalence | Conformal `lec` | `25.20-s200` | available |
| Signoff STA | standalone `tempus` | not found | use Innovus integrated timing as research fallback |
| Power integrity | standalone `voltus` | not found | use Innovus rail-analysis as research fallback |
| Physical signoff | `pegasus` | not found | no foundry-deck signoff path |
| Coverage analysis | `imc` | not found | unrelated to PD closure |

`command -v pvs` 返回 `/usr/sbin/pvs`，但该文件是 Linux procps utility，不是 Cadence Physical Verification System。任何 capability detector 都必须检查 vendor/version signature、realpath 和 expected command behavior，禁止仅以 binary basename 存在判定 engine available。

### 3.5 当前 MMMC 与 QRC 事实

当前 timing libraries 提供三类 PVT Liberty view：

| Timing view | Liberty role | QRC binding |
| --- | --- | --- |
| `ss_0p72v_100c` | setup-oriented slow/low-voltage/hot | typ03 QRC |
| `tt_0p77v_25c` | nominal | typ03 QRC |
| `ff_0p88v_m40c` | hold-oriented fast/high-voltage/cold | typ03 QRC |

三个 `BB_ASAP7_QRC_SS/TT/FF` 当前均指向 `qrcTechFile_typ03_scaled4xV06`。因此可以声称“三个 Liberty timing views 均完成 RC-informed analysis”，但不能声称“具有三个独立 RC corners”。Extraction worker 应按 QRC techfile content hash 去重：当前默认只生成一个 typ03 parasitic set，由三个 timing views 复用；未来真实 rcCworst/rcCbest techfile 到位后再自然扩展。

### 3.6 当前 claim capability

| Domain | 当前可支持 | 当前不可支持 |
| --- | --- | --- |
| Timing | Innovus integrated MMMC、SS/TT/FF Liberty、typ03 QRC-informed closure evidence | standalone Tempus foundry-certified methodology claim |
| Power | Innovus static/dynamic rail commands、power/IR/current-density reports在可解析范围内 | standalone Voltus full-chip EM/IR signoff、package-aware/thermal signoff |
| Physical verification | Innovus `verify_drc`/`verifyConnectivity`/`verifyGeometry` | Pegasus/foundry-deck DRC/LVS/ERC/density signoff |
| Equivalence | Conformal post-synth vs post-route logical equivalence | physical LVS |
| Release | Research GDS export with map/merge/provenance | tapeout-qualified GDS release |

`signoff` 作为现有 issue label 可以暂时保留用于 compatibility，但生成的 report 和 handoff 必须显示 `overall_evidence_grade=research_closure` 或更低，不得只显示无修饰的 `signoff_passed=true`。

## 4. 当前架构问题清单

### 4.1 P0: StreamOut 与最终数据库可能失配

`render_innovus_tcl.py` 的 canonical order 把 `streamout` 放在 `verify_drc` 之前。Agent 随后又独立执行 STA、rail、physical verify、LEC 和 optimization loop。若后续 DRC、timing 或 IR 修复修改 `.enc`，原 GDS 不会自动证明对应最终 route revision。

风险：

- `gds_path` 存在但内容来自旧数据库；
- timing/power/DRC/LEC 分别对应不同 revision；
- final `pd_report.json` 仅聚合数值，不能证明同源性；
- `gds_exists` gate 只能证明路径非空，不能证明 GDS 与 accepted checkpoint 一致。

### 4.2 P0: Innovus subset action 合同不可用

`bb-invoke-innovus` 对外提供 `--action init,floorplan,place,cts,route,opt,extract,streamout,verify_drc`，但 `parse_innovus.py` 的 `valid` 固定要求：

```text
exit:0 AND <design>.enc exists AND <design>.def exists
       AND <design>.gds exists AND gds_size > 0
```

因此 `--action place`、`--action cts`、`--action route` 或 `--action verify_drc` 即使工具成功，也会因没有 GDS 被解析为失败。现有 renderer 也没有独立 `save_checkpoint` action；`saveDesign` 与 streamOut 绑定在同一个 block 中。若不先修 skill，直接增加 stage subagent 只会制造不可恢复的伪拆分。

### 4.3 P1: 重复 EDA 工作

| 工作 | Unified Innovus Step 3 | 独立后续步骤 | 后果 |
| --- | --- | --- | --- |
| Extraction | `extractRC` | Tempus/Quantus path 再次 extraction | 重复 runtime 和 corner ownership 不清 |
| Timing | `timeDesign` + reports | Step 4 再跑 MMMC timing | 两份 WNS 的权威性不明确 |
| DRC/connectivity | `verify_drc` | Step 6 physverify 再跑 | 两份 violation count 可能漂移 |
| StreamOut | Step 3 已生成 | Step 8 只检查存在 | 无 final-revision streamOut gate |

### 4.4 P1: Agent 与 skill 输出路径不一致

| Agent 声明 | Skill 实际合同 |
| --- | --- |
| `pd/floorplan.tcl` | `pd/floorplan_<stamp>.innovus.tcl` |
| `pd/routed.def` | `pd/<design>.def` |
| `pd/<design>.spef` | Quantus 为 `<top>_<corner>.spef` |
| `pd/drc_report.txt` | `pd/verify/drc_<stamp>.rpt` |
| `pd/lvs_report.txt` | Conformal 写入 `lec/lec_<stamp>.txt` |
| `WRITE_SCOPE={pd,gdsii,pd_report,.handoff}` | Conformal 写 `lec/`；lesson 写 `wiki/lessons/` |

这些不一致会使 agent 依赖自然语言猜测路径，而不是消费 skill 返回的 typed artifact。

### 4.5 P1: Iteration ownership 冲突

| 层级 | 当前值 |
| --- | --- |
| Agent | total=8；DRC=3、LEC=2、STA=3 |
| Innovus skill guidance | DRC optimization max 6 |
| PhysVerify skill guidance | route repair max 5 |
| Voltus skill guidance | rail iteration max 3 |
| Schema | `iteration_count <= 8`，不区分 tool retry 与 design revision |

Local knowledge policy 已规定 agents own decisions/iterations、skills 只 render/run/parse。当前多个 skill 自行给 retry policy，导致同一次失败可能被不同层重复计数或升级到不同 owner。

### 4.6 P1: Failure routing 冲突

典型冲突包括：

- Agent 把 post-route LEC mismatch 通常升级为 `synth-needs-fix`；Conformal skill 则定义为 `pd-needs-fix`；
- Agent 对 post-PD timing 按 clock-tree imbalance/其他原因分流；Tempus skill直接建议 `synth-needs-fix`；
- DRC 失败可能回 floorplan、route repair 或 synthesis，但缺少 machine-readable root-cause classification；
- License、timeout、parser failure 和真实 design violation 没有独立 iteration accounting。

### 4.7 P1: Run evidence contract 未落地

项目规范要求每个 EDA invocation 创建：

```text
runs/<run_tag>_<stage>/{manifest.json,scripts,log,report,data,work}
```

当前七个核心 PD skills 均未引用 `run_manifest.py` 或 `runs/`。它们直接写稳定目录，容易出现：

- timestamped reports 与稳定 JSON 失去绑定；
- input/output hash 不完整；
- retry 覆盖或混合旧证据；
- final report 无法证明工具、脚本、日志和 checkpoint 的同一次 run provenance。

### 4.8 P1: Claim boundary 仍依赖解释文字

当前 server 没有 standalone Pegasus/Calibre/Assura，也没有 foundry-qualified ASAP7 signoff deck。`physverify_ok` 代表 Innovus in-design DRC/connectivity/geometry；`lvs_match` 实际代表 Conformal logical equivalence + connectivity surrogate。

虽然 schema description 已解释这一点，但字段名和 `signoff` label 仍可能被下游过度解读。必须在每个 stage artifact 中加入 machine-readable `evidence_grade` 和 actual engine status，而不是只在 prose 中说明。

### 4.9 P2: 单一 context 的认知负担

一次 run 会依次加载约 650 行核心 skill contract、多个 Gotcha/reference、5 个以上大型 tool logs、各类 parser JSON 和最多 8 次 iteration history。即使文件本身只有 129 行，subagent context 仍可能被早期 log、旧 WNS 或旧 DRC count 污染。

### 4.10 P1: Extraction 缺少独立 owner

现方案把 Quantus/extractRC 放入 timing worker，但 power worker同样需要 parasitic network。由此产生三个问题：

- power 需要等待并信任 timing worker 的私有 artifact；
- timing rerun可能无意重复 extraction；
- future standalone Quantus/RCDB 接入时，extraction 的 engine、corner 与 cache policy 无独立 contract。

Cadence Quantus 官方资料明确其同时与 Innovus、Tempus 和 Voltus 集成。[CAD-QUANTUS] 因此 extraction 应成为共享生产者，而非 timing 的内部实现细节。

### 4.11 P0: `route_revision` 无法覆盖全部物理变化

Route 完成后仍可能发生：

- timing/hold/IR/DRC driven physical ECO；
- PDN stripe/via 变化；
- timing-aware metal fill；
- cell legalization 或 spare-cell/ECO placement；
- streamOut merge cell/GDS map 输入变化。

这些变化未必改变“route revision”这个自然语言概念，却会改变 parasitics、timing、power、DRC 或 GDS。必须采用 `physical_revision`，并以 checkpoint content hash 定义 revision identity。任何数据库、DEF、netlist、fill 或 PG shape 变化都生成新 revision。

### 4.12 P0: Final streamOut 与 GDS-level verification 存在循环依赖

当前报告要求 fan-in 后才 streamOut；这对 Innovus in-design DRC 成立，但 future Pegasus/foundry-deck flow 可能需要最终 GDS/OASIS，或直接读取 Innovus/OpenAccess database。[CAD-PEGASUS]

正确模型不是“一次 final streamOut”，而是：

```text
accepted physical checkpoint
  -> immutable release candidate export
  -> candidate-level GDS/OASIS verification
  -> promote the exact same bytes as final release
```

若验证发现问题，candidate 被拒绝，返回 implementation 生成新 physical revision；不得在同一路径覆盖 candidate。若当前没有 GDS-level deck，则 candidate 可作为 research artifact 发布，但必须保留 `CLAIM_GAP`。

### 4.13 P1: 单一 route hash 仍不能证明分析同源

即使四个 post-route reports 指向同一 checkpoint，以下变化仍会造成不一致：

- SDC 或 MMMC view set 改变，只影响 timing；
- QRC techfile 或 extraction options 改变，同时影响 timing/power；
- VCD/SAIF/activity assumption 改变，只影响 power；
- physical verification deck/version 改变，只影响 PV；
- blackbox/library mapping 改变，只影响 LEC。

因此 fan-in 必须按 dependency graph 校验 provenance vector，而不是只做 `route_checkpoint.sha256` 相等比较。

### 4.14 P1: Claude Code version 与 hook semantics 未进入机器门控

服务器为 Claude Code `2.1.195`。该版本满足 nested subagent 最低版本 `2.1.172`，也满足 nested panel 可观察性 `2.1.193` 与 hyphenated hook matcher 精确匹配 `2.1.195`。[CC-SUBAGENTS]

但当前在线文档还描述了 v2.1.196、2.1.198、2.1.199 之后的 model resolution、thinking inheritance、background default 和 API-error reporting；这些不能反向套用到 2.1.195。Coordinator preflight 必须读取并比较 Claude Code version，任何依赖新语义的配置都要 fail-closed 或显式降级。

### 4.15 P1: Hooks 容易被误用为状态事实源

`SubagentStart` 可注入 context 但不能阻止 spawn；`SubagentStop` 可阻止 agent 正常停止，但 API failure 走 `StopFailure`，且 hook output 不构成 EDA 证据。[CC-HOOKS] 所有 matching hooks 可能并行执行，因此也不适合由多个 hook共同修改 flow state。

Hooks 应负责 policy enforcement、schema validation 和 notification；唯一事实源仍是 deterministic runner 生成的 manifest、native report、parsed artifact、append-only event journal 与原子 state snapshot。Anthropic官方GitHub曾出现SubagentStart/Stop可靠性问题报告，只能作为L1风险线索，但进一步支持“不以hook作为唯一完成证据”的保守设计。[CC-ISSUE-HOOKS]

## 5. 官方资料对拆分边界的约束

### 5.1 不应把 Innovus 每个命令拆成独立 agent

Cadence Innovus 官方说明强调：placement 会同时建模 floorplan、wire length、congestion 和 timing/power optimization；clock concurrent optimization 把 CTS 与 logic-delay optimization 结合；routing 又同时面向 timing、area、power、SI 和 manufacturability 收敛。[CAD-INNOVUS]

因此以下拆分过细，不建议采用：

```text
place-agent -> cts-agent -> route-agent -> opt-agent
```

它会让多个 agents 分别控制一个紧密耦合的 optimizer，增加 checkpoint、constraint 和 failure-routing 成本。推荐把 place + CTS + route + post-route opt 归入一个 implementation owner。

### 5.2 Signoff/evidence 领域适合独立 owner

Cadence 将以下能力作为不同专业领域：

- Tempus：MMMC STA、SI/statistical variation、timing signoff 和 timing ECO；
- Quantus：implementation/signoff parasitic extraction，向 Tempus/Voltus 提供共享 RC basis；
- Voltus：power、static/dynamic IR、EM/current density 与 activity/package context；
- Pegasus：foundry-deck DRC/LVS/ERC、density/metal fill 与 GDS/OA physical verification；
- Conformal：独立 logical equivalence、ECO 与 low-power auditor。

这些领域的输入、报告、failure semantics 和升级 owner 不同，适合拆成独立 workers。[CAD-TEMPUS] [CAD-QUANTUS] [CAD-VOLTUS] [CAD-PEGASUS] [CAD-CONFORMAL] Worker 应按领域命名，例如 `bba-pd-timing`，而不是按当前 fallback binary 命名为 `bba-pd-tempus`，这样 standalone tool 安装后不需要重命名 agent。

### 5.3 Cadence full-flow stage map 对 harness 的约束

| Flow domain | Canonical Cadence role | Harness owner | 当前服务器实际 engine |
| --- | --- | --- | --- |
| Synthesis/physical synthesis | Genus | upstream `bba-guru-synthesis` | Genus 25.12 |
| DFT insertion/ATPG/JTAG | Modus + Genus integration | upstream DFT owner | 不属于本次 PD agent拆分 |
| Floorplan/place/CTS/route/physical ECO | Innovus | floorplan + implementation | Innovus 25.12 |
| Parasitic extraction | Quantus | extraction | Innovus wrapper `extractRC` |
| STA/timing ECO request | Tempus | timing | Innovus integrated timing |
| Power/IR/EM | Voltus | power | Innovus rail-analysis |
| Physical verification/fill | Pegasus | physverify；mutation返回 implementation | Innovus verify_* only |
| Logical equivalence | Conformal | LEC | Conformal 25.20 |
| Candidate export/promotion | Innovus + PV gate | release | Innovus streamOut + research gate |

Genus 与 Modus 的职责必须作为 PD preflight 输入条件，而不是塞入 PD worker。特别是 scan/JTAG/MBIST 相关 netlist、test-mode SDC、scanDEF 或 power intent若存在，必须在 `ready-for-pd` handoff 中冻结；PD 不得自行改变 DFT architecture。[CAD-GENUS] [CAD-MODUS]

### 5.4 Metal fill 必须进入 revision/invalidation model

Pegasus/Innovus integrated flow支持 timing-aware metal fill；官方资料明确 fill shape 会影响 parasitic extraction、timing 与 SI。[CAD-PEGASUS] 因此：

1. Fill 不是 release 的无副作用打包步骤；
2. Fill 应由 implementation owner 在 qualified recipe下应用；
3. 应用 fill 后生成新的 `physical_revision`；
4. extraction、timing、power、PV 需要按 dependency rule重跑；
5. final candidate必须记录 fill deck/version/hash 与 density evidence。

当前 ASAP7 flow若没有 qualified fill deck，必须明确 `fill_status=not_available`，不能把未执行 fill 解释为 clean。

### 5.5 Timing、power 与 extraction 不是三个互不相干的黑箱

Cadence 官方产品关系是深度集成，而不是简单串联：Innovus 引入 Tempus/Quantus/Voltus 技术用于 in-design correlation；Tempus 可驱动 physically aware ECO；Voltus 可把 IR effect反馈 timing；Quantus parasitics同时服务 timing 与 EM/IR。[CAD-INNOVUS] [CAD-TEMPUS] [CAD-QUANTUS] [CAD-VOLTUS]

Harness 拆分的目的不是切断这些反馈，而是把反馈转换为 typed change request：

```text
analysis worker -> change_request.json -> coordinator
  -> implementation/floorplan owner mutates database
  -> new physical_revision
  -> affected evidence invalidated and recomputed
```

分析 worker 不得直接在共享 `.enc` 上执行 ECO，否则 revision ownership 失效。

### 5.6 Die-level PD 与 chiplet/3D-IC system closure 边界

Integrity 3D-IC 面向 2.5D/3D stacking、interposer/package、inter-die timing、system-level PI/thermal，并复用 Innovus、Quantus、Tempus、Voltus能力。[CAD-INTEGRITY]

本报告规划的是 `designs/<name>` 内单一 logical top/die 的数字 PD closure。以下项目必须由更高层 system/package flow提供并以 manifest冻结：

- die outline、bump/TSV/micro-bump keepout 与 interface location；
- interposer/package power-delivery model；
- inter-die timing budget 与 clock relation；
- thermal boundary condition；
- die-to-die protocol/package constraints。

PD worker可以验证这些约束是否被满足，但不得自行重新规划 chiplet topology、DRAM stack 或 package architecture。

## 6. Claude Code 运行模型

### 6.1 服务器版本与可用能力

服务器当前版本：

```text
/home/s8/.local/bin/claude
Claude Code 2.1.195
```

Claude Code 官方文档给出的关键版本门槛如下：[CC-SUBAGENTS]

| Capability | First documented version | Server 2.1.195 |
| --- | ---: | --- |
| Nested subagent | 2.1.172 | supported |
| Background nested depth remains fixed on resume | 2.1.187 | supported |
| Nested tree panel sibling/child navigation | 2.1.193 | supported |
| Hyphenated subagent hook matcher exact semantics | 2.1.195 | supported |
| `CLAUDE_CODE_SUBAGENT_MODEL=inherit` new precedence | 2.1.196 | not available |
| Thinking inheritance/background-default changes | 2.1.198 | not available |
| Improved subagent API-error reporting/name safety | 2.1.199 | not available |

Depth 以 main conversation 下的 subagent层数计算；depth 5 不再获得 `Agent` tool。`bba-guru-pd` 作为 depth-1 coordinator生成 depth-2 workers，满足本方案。Workers 应显式移除 `Agent`，不继续嵌套。

### 6.2 当前缺口

当前 agent frontmatter 没有 `Agent` tool，只有 task-list tools。因此重构时必须：

- 给 coordinator 增加 `Agent`；
- worker 不授予 `Agent`，禁止继续嵌套；
- worker 使用 fresh isolated context 和专用 skills；
- 使用 `maxTurns` 限制 agentic turns，同时使用 EDA runner timeout限制 wall-clock；两者不能混为一谈；
- 使用 agent-local hooks 或 global PreToolUse hook 限制 coordinator 只能生成批准的 PD workers。

Claude Code 文档指出：在 nested subagent 定义内，`Agent(worker-a, worker-b)` 的 type list 会被忽略；只有 main-thread `claude --agent` 场景提供该 allowlist semantics。[CC-SUBAGENTS] 因此不能只依靠 frontmatter；必须在 coordinator-local `PreToolUse`/project policy中检查 `Agent` tool input的 requested `subagent_type`。

### 6.3 Coordinator 的正确运行位置

保留当前兼容模式：

```text
main conversation
  -> /bba-guru-pd command/skill
  -> spawn bba-guru-pd coordinator (depth 1)
  -> coordinator spawns workers (depth 2)
```

也可以通过 `claude --agent bba-guru-pd` 让 coordinator成为 main-session agent，但不是本次迁移的必要条件。官方GitHub历史上出现过custom `--agent` session缺少spawn tool的版本性问题报告，因此该路径必须实测，不能作为默认迁移前提。[CC-ISSUE-AGENT] 无论哪种启动方式，都必须用fixture smoke test验证Agent tool、nested spawn、hook matcher和resume；不能仅凭frontmatter存在宣称编排可用。

### 6.4 推荐 coordinator 权限

```yaml
name: bba-guru-pd
model: sonnet
tools:
  - Read
  - Grep
  - Bash
  - Skill
  - Agent
  - TaskCreate
  - TaskUpdate
  - TaskList
disallowedTools:
  - Write
  - Edit
```

Coordinator 的 Bash 只能通过 hook allowlist 调用 deterministic preflight、flow-state、schema、gate 和 report-aggregation scripts，不得直接调用 `innovus`、`lec` 或手写 Tcl。所有 EDA invocation 由 workers 经 leaf skills 完成。

`Agent` type限制由 hook实现，批准集合为八个 worker。Coordinator 不拥有 Write/Edit，避免绕过 atomic state writer 或手写 stage report。

### 6.5 Worker context、skills 与 memory policy

官方文档说明 named subagent使用 fresh isolated context，并加载自身 system prompt、delegation message、CLAUDE.md、git snapshot 与 frontmatter中预加载的完整 skills。[CC-SUBAGENTS] 据此采用：

- 每个 worker只预加载本领域的最小 skill/reference set；
- 不把 native logs、完整旧 report 或其他 worker transcript注入 prompt；
- worker通过 artifact path + content hash按需读取；
- 初期不启用 `memory: project/local/user`，避免未验证经验绕过 local-learning review；
- agent transcript/ID可记录用于 resume，但不是 flow恢复的唯一来源；
- EDA workers不使用 `isolation: worktree`，因为大型 `.enc`、统一 design root、license lock 与 stable artifact promotion不适合跨 worktree合并。

### 6.6 Foreground/background policy

当前服务器版本早于 v2.1.198，不能假设新的 background-default behavior。并且 background subagent遇到需要 permission prompt的调用可能被拒绝。初始策略为：

- database-mutating floorplan/implementation/release worker显式 foreground；
- extraction/timing/power/PV/LEC默认 foreground，先建立可重复 baseline；
- 只有 telemetry证明资源可承受且 permission已预授权时，才开放只读 worker并行；
- `maxTurns` 不替代 `BB_CAD_TIMEOUT_*`；
- worker API failure由 coordinator根据 manifest/heartbeat判断，不以最后一条自然语言消息推断成功。

### 6.7 为什么不使用 agent teams

Agent teams在当前 Claude Code中仍需实验开关，具有独立上下文、共享 task list和直接 teammate通信，token/协调成本高于 subagents；官方建议顺序依赖强的任务使用单 session/subagents。[CC-TEAMS]

PD workers无需彼此讨论，只需向 coordinator返回 typed artifacts；EDA resource还要求严格串行/限流。因此 baseline不启用 agent teams。未来若用于多人式并行 root-cause research，应与生产 PD execution分离。

### 6.8 Hooks 与 permissions 的责任边界

| Mechanism | 适合 | 不适合 |
| --- | --- | --- |
| `PreToolUse` | block非授权 Agent/Skill/Bash、保护路径 | 记录EDA成功事实 |
| `SubagentStart` | 注入 flow ID/physical revision/context path | 阻止错误spawn |
| `SubagentStop` | 要求stage artifact存在且schema-valid后才允许正常停止 | 捕获所有API/进程异常 |
| `PostToolUse` | 触发只读validation/telemetry | 修改同一state文件 |
| permission deny | 静态最小权限 | dependency-aware flow判断 |
| sandbox/OS controls | 限制filesystem/network blast radius | 替代artifact/schema gate |

Hooks是策略层，不是安全边界或数据权威。Anthropic对Claude Code sandboxing的说明也强调应使用OS级filesystem/network isolation覆盖subprocess，而不能把字符串hook当作完整隔离。[ANTH-SANDBOX]

## 7. 推荐目标架构

### 7.1 总体拓扑

```text
/bba-guru-pd <design>
  -> bba-guru-pd coordinator
       -> deterministic preflight / flow-state init
       -> bba-pd-floorplan
       -> bba-pd-implementation
       -> immutable physical revision Pn
            -> bba-pd-extraction -> parasitic set Xn
            +-> bba-pd-timing (Pn + Xn)
            +-> bba-pd-power (Pn + Xn + activity/package)
            +-> bba-pd-physverify (Pn + deck)
            +-> bba-pd-lec (Pn + golden/revised netlists)
       -> dependency-aware fan-in
       -> bba-pd-release: candidate export
       -> optional GDS-level physverify on exact candidate
       -> bba-pd-release: immutable promotion
       -> pd_report.json + research signoff handoff
```

### 7.2 为什么是 1 + 8

| Component | 拆分理由 |
| --- | --- |
| Coordinator | 只管理 state、workers、fan-in、iteration 和 cross-stage escalation。 |
| Floorplan | Floorplan/IO/PDN 是全局成本最高的早期决策，失败常返回 architecture。 |
| Implementation | Place/CTS/route/opt 由 Innovus 紧耦合收敛，应保持一个 owner。 |
| Extraction | Quantus parasitics同时服务 timing/power；按唯一 QRC techfile与physical revision缓存。 |
| Timing | 消费 immutable parasitic set，负责 MMMC setup/hold/SI 与 timing ECO request。 |
| Power | IR/EM/power 需要 activity、PDN 和独立 evidence/feedback。 |
| PhysVerify | DRC/connectivity/geometry 是独立物理规则域。 |
| LEC | Conformal 是独立 auditor，工具、license、failure semantics 与 Innovus 不同。 |
| Release | 负责 candidate export、exact-byte promotion、aggregate、lesson 和 handoff，不修设计。 |

Preflight 不单独设 agent，因为 schema/hash/path/tool capability 检查应由 deterministic script 完成，不需要 LLM 推理。

### 7.3 Control plane 与 data plane

```text
Control plane
  coordinator + state writer + gate + resource scheduler + hooks

Data plane
  deterministic render/run/parse wrappers + Cadence processes + native artifacts
```

Coordinator只决定“下一步运行哪个owner、接受哪个change request、哪些证据stale”。所有数值解析、hash、state transition、fan-in和promotion由deterministic scripts完成。Agent不得把自然语言summary写回为machine truth。

### 7.4 Mutating owner 与 read-only auditor

| Worker | Database mutation | 说明 |
| --- | ---: | --- |
| Floorplan | yes | 生成 floorplan/PDN revision。 |
| Implementation | yes | 唯一 place/CTS/route/ECO/fill mutation owner。 |
| Extraction | no | 只读 checkpoint，生成 parasitic artifacts。 |
| Timing | no | 只生成 analysis 与 typed ECO request。 |
| Power | no | 只生成 analysis 与 typed PDN/route request。 |
| PhysVerify | no | 只生成 violation/fill request；实际DB修改返回 implementation。 |
| LEC | no | 独立审计。 |
| Release | no design mutation | 仅从冻结checkpoint导出candidate并promote exact bytes。 |

## 8. Worker 详细合同

### 8.1 `bba-pd-floorplan`

**职责**：消费 accepted synth handoff、MAS physical intent、SDC/MMMC、LEF/site/PDK binding，完成 init、floorplan、pin/IO plan 和 PDN initial plan。

| 类别 | 合同 |
| --- | --- |
| Inputs | `synth_report.json`、netlist、SDC、MAS、platform manifest、flow ID |
| Skills | `bb-create-floorplan`、refactored `bb-invoke-innovus --profile floorplan` |
| Outputs | `floorplan_fN.enc`、floorplan DEF、PDN report、pin report、`pd_floorplan_report.json` |
| Metrics | die/core area、utilization、aspect ratio、pin coverage、PDN connectivity、early congestion |
| Local retry | utilization、aspect ratio、core margin、pin spacing、ring/stripe parameter |
| Return upstream | impossible package/TSV/IO boundary -> `arch-needs-fix`；netlist/SDC structural issue -> `synth-needs-fix` |
| Prohibited | RTL/SDC edit、place/CTS/route、streamOut、signoff claim |

该 worker 输出的 checkpoint 必须可以被 implementation worker 只读 restore。任何 floorplan revision 都使其后的 implementation/closure evidence stale。

### 8.2 `bba-pd-implementation`

**职责**：独占 place、pre-CTS opt、CTS/ccopt、post-CTS opt、route、post-route opt、physical ECO/fill application 和 physical checkpoint generation。

| 类别 | 合同 |
| --- | --- |
| Input | accepted `floorplan_fN.enc` + floorplan report |
| Skill | refactored `bb-invoke-innovus --profile implementation` |
| Output | immutable `physical_pN.enc`、routed DEF、post-route logical netlist、implementation report |
| Metrics | placement density、congestion、clock skew/latency、setup/hold estimate、route status、antenna/DRC estimate |
| Local retry | congestion effort、cell padding、route mode、buffering、post-route hold/setup opt |
| Return floorplan | global congestion、pin escape、PDN obstruction、die/core insufficiency |
| Return synthesis | logic-depth、high-fanout architecture、unfixable setup、mapping/blackbox error |
| Prohibited | final extraction/STA claim、rail closure、final DRC claim、GDS promotion |

Place、CTS、route 不再由不同 agents 分割。每次实际数据库、DEF、netlist、PG shape 或 fill修改生成新的 `physical_revision`，例如 `P3`；不得覆盖 `P2`。Timing/power/PV只提交change request，不直接修改该checkpoint。

### 8.3 `bba-pd-extraction`

**职责**：对 immutable physical revision执行 Quantus/extractRC，按唯一 QRC techfile、corner recipe和extraction option生成共享 parasitic set。

| 类别 | 合同 |
| --- | --- |
| Input | `physical_pN.enc`、QRC/corner manifest、fill state、extraction options |
| Skill | `bb-invoke-quantus`，当前实际engine为Innovus wrapper `extractRC` |
| Output | SPEF/RCDB-if-available、RC summary、`pd_extraction_report.json` |
| Identity | `parasitic_set_id = hash(physical_checkpoint + qrc files + options + tool version)` |
| Metrics | extracted nets/caps/resistors、coupling mode、corner mapping、file size、warnings |
| Cache | 只在完整identity相同时复用；禁止按文件名或timestamp复用 |
| Local retry | parser/setup/path修正、同输入tool retry |
| Return implementation | malformed/incomplete physical database |
| Environment block | QRC techfile/binary/wrapper/version不可用 |
| Prohibited | timing/power pass判断、physical DB mutation、伪造独立RC corner |

当前三个 timing views共用同一个typ03 QRC file时，只应创建一个unique extraction dataset，并在`corner_bindings`中把SS/TT/FF映射到该set。若用户显式提供不同RC techfiles，worker按unique file hash生成多个set。

### 8.4 `bba-pd-timing`

**职责**：对 immutable physical revision与accepted parasitic set执行selected SS/TT/FF MMMC setup/hold analysis。

| 类别 | 合同 |
| --- | --- |
| Input | `physical_pN.enc`、`parasitic_set_id`、SDC、analysis-view manifest |
| Skill | `bb-invoke-tempus`；当前actual engine=`innovus_integrated_timing` |
| Output | setup/hold/native reports、`pd_timing_report.json` |
| Metrics | WNS/TNS、violating endpoints、unconstrained paths、exception coverage、SI/OCV mode evidence |
| Local retry | parser/setup correction、corner binding correction、analysis-only rerun |
| Return implementation | hold buffer、route detour、clock-tree/local physical ECO |
| Return synthesis | logic path/SDC ownership/retiming/mapping issue |
| Prohibited | silent exception、frequency relaxation、physical database mutation without new physical revision |

Timing agent 若建议 ECO，只产生 typed `change_request`。Database 修改必须回到 implementation worker，生成 `P(n+1)` 后重新 extraction/fan-out。`<35 mV` IR等power规则不属于 timing worker。

### 8.5 `bba-pd-power`

**职责**：执行 static/dynamic power、IR drop、EM/current-density evidence，并明确 activity 和 package/PDN limitation。

| 类别 | 合同 |
| --- | --- |
| Input | `physical_pN.enc`、`parasitic_set_id`、power-net/package model、activity/assumption manifest |
| Skill | `bb-invoke-voltus`，当前 engine=`innovus_rail_analysis` |
| Output | rail native reports、power breakdown、`pd_power_report.json` |
| Metrics | total/switching/internal/leakage power、worst IR、EM violations、activity coverage |
| Local retry | static/dynamic mode、activity binding、report parsing |
| Return floorplan | PDN topology/ring/stripe insufficient |
| Return implementation | localized routing/current-density issue |
| Return architecture | package/power budget or power-domain plan invalid |
| Prohibited | missing EM evidence encoded as zero、stub claimed as Voltus signoff |

IR `<35 mV` 保持项目research-flow soft budget，不是Cadence或ASAP7 foundry limit。EM/current-density evidence缺失必须编码为`unknown/not_evaluated`并阻止clean claim，不能编码为0。

### 8.6 `bba-pd-physverify`

**职责**：对 physical revision 执行 Innovus in-design DRC、connectivity、geometry；未来有 Pegasus/Calibre/foundry deck 时切换 engine 而不改变 agent identity。

| 类别 | 合同 |
| --- | --- |
| Input | `physical_pN.enc`、DEF或release candidate、technology/deck capability manifest |
| Skill | `bb-invoke-physverify` |
| Output | DRC/connectivity/geometry/density/LVS-as-available reports、`pd_physverify_report.json` |
| Metrics | violation classes/count、open/short、PG connectivity、geometry status |
| Local retry | parser、report generation、deck invocation setup |
| Return implementation | route repair/local geometry/antenna issue |
| Return floorplan | systematic pin/PG/floorplan connectivity issue |
| Environment block | requested foundry deck/binary not installed |
| Prohibited | Innovus verify_* 宣称为 foundry physical DRC/LVS signoff |

该worker支持两个明确模式：`in_design`消费checkpoint，`candidate_gds`消费immutable candidate bytes。当前服务器只支持前者。未来Pegasus接入后，candidate report必须记录candidate hash与deck hash，验证通过后release worker只能promote同一hash。

### 8.7 `bba-pd-lec`

**职责**：使用独立 Conformal engine 对 post-synth netlist 与 post-route logical netlist做 equivalence proof。

| 类别 | 合同 |
| --- | --- |
| Input | golden synth netlist、revised physical netlist、top、blackbox/library manifest、physical revision |
| Skill | `bb-invoke-conformal` |
| Output | native reports、compare-point summary、`pd_lec_report.json` |
| Metrics | equivalent/non-equivalent/unmapped/aborted points |
| Local retry | format、library、blackbox、mapping setup correction |
| Return implementation | real post-route/ECO logical change |
| Return synthesis | golden netlist/provenance/blackbox inconsistency |
| Environment block | license、timeout、tool crash |
| Prohibited | logical equivalence称为 physical LVS |

真实 non-equivalence 不得被当作工具失败自动重跑。先区分 setup/modeling mismatch 与真实 logic mismatch，再返回唯一 owner。

### 8.8 `bba-pd-release`

**职责**：只读聚合同一analysis basis的stage reports，执行candidate export与exact-byte promotion，生成最终report、lessons与handoff。

| 类别 | 合同 |
| --- | --- |
| Inputs | accepted floorplan/implementation/extraction/timing/power/physverify/LEC reports with compatible provenance |
| Skills | `bb-gate`、refactored Innovus streamOut leaf、`bb-capture-lesson`、`bb-create-issue` |
| Outputs | candidate/final GDS、streamOut manifest、`pd_release_report.json`、`pd_report.json`、`signoff.md` |
| Gate | all required reports schema-valid、dependency-compatible、no stale status、evidence grade explicit |
| Lessons | aggregate/deduplicate worker `lesson_candidates[]`，只在这里写 `wiki/lessons/pd/` |
| Prohibited | 修设计、修改timing/PDN/DRC、填造缺失metric、重建已通过candidate-PV的bytes |

Release agent 不手写 `pd_report.json`；它调用 deterministic aggregator，由 stage artifacts 生成 final report。流程分两步：

1. `candidate_export`：从accepted physical checkpoint导出content-addressed candidate；
2. `promote`：若policy要求candidate-level PV，必须验证exact hash后原子promotion；否则以research claim gap发布。

### 8.9 Worker frontmatter 基线模板

以下为配置形态，不是可直接提交的最终参数；`maxTurns`必须通过fixture校准。

```yaml
---
name: bba-pd-extraction
description: >-
  Produces immutable parasitic sets for an accepted physical revision.
  Never decides timing or power closure and never mutates the physical database.
model: sonnet
tools:
  - Read
  - Grep
  - Bash
  - Skill
disallowedTools:
  - Agent
  - Write
  - Edit
permissionMode: default
maxTurns: 18
background: false
skills:
  - bb-invoke-quantus
color: cyan
---
```

共同规则：

- `skills`只预加载专业知识，`Skill` tool仍需agent-local `PreToolUse`限制到批准skill name；
- `Bash`只允许Babel venv validator、resource lock与批准的run wrapper；
- 不设置`memory`；
- 不设置`isolation: worktree`；
- `background: false`作为2.1.195 baseline；
- worker system prompt必须写清inputs、outputs、prohibited actions、failure classes与唯一return owner；
- worker最后一条消息只返回stage status、artifact path/hash与change request摘要，不复制大段native log。

Coordinator frontmatter可包含`Agent`，但nested subagent中的`Agent(worker-a,worker-b)` type list会被忽略；批准集合必须由`PreToolUse` hook读取`tool_input`并fail-closed。[CC-SUBAGENTS]

### 8.10 推荐 model policy

初始阶段全部closure owners使用`sonnet`，先消除model差异变量。Release数值聚合本身由deterministic script完成，不应为了节省token改由较弱model手工汇总。Shadow eval稳定后，可考虑：

- floorplan/implementation/timing/power/LEC保持Sonnet；
- extraction/physverify/release在任务高度deterministic时评估Haiku；
- coordinator是否使用更强model只由复杂escalation eval决定。

服务器2.1.195早于`CLAUDE_CODE_SUBAGENT_MODEL=inherit` precedence change 2.1.196；preflight必须记录该环境变量是否设置，避免它无意覆盖frontmatter model。[CC-SUBAGENTS]

## 9. Artifact 与目录架构

### 9.1 推荐稳定目录

```text
designs/<name>/
  pd/
    pd_flow_state.json
    pd_flow_events.jsonl
    capability_manifest.json
    checkpoints/
      floorplan_f001.enc/
      physical_p001.enc/
    floorplan/
      pd_floorplan_report_f001.json
    implementation/
      routed_p001.def
      postroute_p001.v
      pd_implementation_report_p001.json
  extraction/
    p001/
      rc_typ03_p001.spef
      pd_extraction_report_p001.json
  sta/
    pd_timing_report_p001.json
  power/
    pd_power_report_p001.json
  physverify/
    pd_physverify_report_p001.json
  lec/
    pd_lec_report_p001.json
  gdsii/
    candidates/<candidate_id>/<name>.gds
    releases/<release_id>/<name>.gds
    current.json
  pd_report.json
  runs/
    <run_tag>_pd-floorplan/{manifest.json,scripts,log,report,data,work}
    <run_tag>_pd-implementation/{...}
    <run_tag>_pd-extraction/{...}
    <run_tag>_pd-timing/{...}
    <run_tag>_pd-power/{...}
    <run_tag>_pd-physverify/{...}
    <run_tag>_pd-lec/{...}
    <run_tag>_pd-release/{...}
```

Stable files 是 handoff pointers；完整原始 evidence 必须进入 `runs/`。不得用 stable path 覆盖历史 run evidence。`gdsii/current.json`只指向已promotion的release，不复制或覆盖GDS bytes。

### 9.2 Stage artifact 统一 envelope

每个 stage schema 应复用以下基础字段：

```yaml
schema_version: "2"
artifact_type: pd_timing_report
design_name: gpgpu_chiplets
flow_id: pd-20260711-001
stage: timing
status: passed | failed | blocked | stale
evidence_grade: informational | in_design | research_closure | foundry_signoff
physical_revision: 3
physical_checkpoint:
  path: designs/gpgpu_chiplets/pd/checkpoints/physical_p003.enc
  sha256: "..."
engine:
  requested: tempus
  actual: innovus_integrated_timing
  version: "25.12-s079_1"
  capability_probe_id: "cap-..."
provenance:
  logic_netlist_id: "net-..."
  constraint_set_id: "sdc-..."
  analysis_view_set_id: "mmmc-..."
  parasitic_set_id: "rc-..."
  activity_set_id: null
  deck_set_id: null
  release_candidate_id: null
inputs: []
outputs: []
metrics: {}
attempt:
  stage_attempt: 1
  physical_iteration: 3
failure:
  class: null
  code: null
  owner: null
change_request: null
lesson_candidates: []
run_manifest: designs/gpgpu_chiplets/runs/<tag>_pd-timing/manifest.json
```

`evidence_grade`、`actual engine`、`physical_checkpoint.sha256` 和 stage-required provenance fields是mandatory；缺少其中任一项，不得参与 final fan-in。`inputs[]`/`outputs[]`中的hash是文件级证据，`*_set_id`是跨文件dependency identity，两者不能互相替代。

### 9.3 `pd_flow_state.json`

```yaml
flow_id: pd-20260711-001
design_name: gpgpu_chiplets
status: running
active_floorplan_revision: 1
active_physical_revision: 3
physical_iteration_count: 3
stages:
  floorplan: {status: passed, revision: 1, report: "..."}
  implementation: {status: passed, physical_revision: 3, report: "..."}
  extraction: {status: passed, physical_revision: 3, parasitic_set_id: "rc-...", report: "..."}
  timing: {status: passed, physical_revision: 3, report: "..."}
  power: {status: passed, physical_revision: 3, report: "..."}
  physverify: {status: passed, physical_revision: 3, report: "..."}
  lec: {status: passed, physical_revision: 3, report: "..."}
  release: {status: pending, physical_revision: 3}
invalidated:
  - stage: timing
    physical_revision: 2
    reason: physical ECO generated revision 3
open_change_requests: []
```

该文件只能由 `.claude/scripts/pd_flow_state.py` 原子更新，禁止 agent 直接 Edit。脚本必须使用 lock + temporary file + fsync + atomic rename，并验证 state transition。

### 9.4 Append-only event journal

`pd_flow_events.jsonl`记录每一次状态变化：

```json
{"seq":42,"time":"...","flow_id":"...","event":"STAGE_ACCEPTED","stage":"extraction","physical_revision":3,"artifact":"...","artifact_sha256":"..."}
```

规则：

- `seq`单调递增；
- 每行独立JSON并带previous-event hash或至少sequence continuity check；
- state snapshot可以由journal重建；
- hook不得直接append；只有state writer可以；
- agent resume失败时，以journal + manifests重建，不依赖transcript。

这把Anthropic长时运行harness中的“结构化progress artifact”原则转换为EDA可审计event/state模型。[ANTH-LONGRUN]

### 9.5 Capability manifest

`capability_manifest.json`在flow preflight生成，至少记录：

```yaml
claude_code:
  version: 2.1.195
  nested_agents: true
eda:
  innovus: {available: true, realpath: "...", version: "25.12-s079_1"}
  tempus: {available: false, reason: BINARY_NOT_FOUND}
  voltus: {available: false, reason: BINARY_NOT_FOUND}
  pegasus: {available: false, reason: BINARY_NOT_FOUND}
  pvs:
    available: false
    collision_path: /usr/sbin/pvs
    reason: VENDOR_SIGNATURE_MISMATCH
pdk:
  qrc_unique_techfiles: 1
  foundry_pv_deck: false
flow_mode: research
```

Engine resolution必须消费该manifest。不得在skill内部静默fallback后只返回成功；`requested`、`selected`、`fallback_reason`与`evidence_grade_ceiling`必须可见。

## 10. State machine 与 fan-in

### 10.1 主状态机

```text
READY_FOR_PD
  -> PREFLIGHT_VALID
  -> FLOORPLAN_READY(Fn)
  -> PHYSICAL_READY(Pn)
  -> EXTRACTION_READY(Pn, Xn)
  -> CLOSURE_FANOUT(Pn, Xn)
       timing(Pn, Xn, constraints/views)
       power(Pn, Xn, activity/package)
       physverify_in_design(Pn, deck)
       lec(Pn, golden/revised netlists)
  -> FANIN_CLEAN(Pn, provenance_vector)
  -> CANDIDATE_EXPORTED(Cn, Pn)
  -> CANDIDATE_PV(Cn) [required only when capability/policy says so]
  -> RELEASE_PROMOTED(Ln, exact Cn bytes)
  -> REPORT_GATE_PASS(Ln)
  -> SIGNOFF
```

### 10.2 Invalidation 规则

| 变化 | 必须 invalidated 的证据 |
| --- | --- |
| Floorplan/PDN change | implementation、extraction、timing、power、physverify、LEC、candidate/release |
| Place/CTS/route/opt/fill change | extraction、timing、power、physverify、LEC、candidate/release |
| QRC techfile/extraction option change | extraction、timing、power、candidate claim |
| SDC/analysis-view change | timing；若implementation optimization views也变化，则physical revision及全部下游 |
| Activity change | power only，但 final report 必须更新 provenance |
| Blackbox/LEC setup change | LEC only，前提是两个 netlist hash 不变 |
| Physical verification deck change | physverify only；claim level 可能改变 |
| Parser-only change | 对原生报告重新 parse，不增加 design revision |
| StreamOut map/merge input change | candidate/release；若merge内容参与PV则重新candidate PV |

### 10.3 Final fan-in 条件

Release 必须证明：

```text
implementation.physical_revision
  == extraction.physical_revision
  == timing.physical_revision
  == power.physical_revision
  == physverify.physical_revision
  == lec.physical_revision

AND all physical_checkpoint.sha256 are identical
AND timing.parasitic_set_id == extraction.parasitic_set_id
AND power.parasitic_set_id == extraction.parasitic_set_id
AND timing.constraint_set_id == accepted_constraint_set_id
AND timing.analysis_view_set_id == accepted_analysis_view_set_id
AND power.activity_set_id == accepted_activity_or_assumption_set_id
AND physverify.deck_set_id == selected_deck_set_id
AND lec revised_netlist_hash == implementation postroute_netlist_hash
AND all required stage status == passed
AND no artifact status == stale
```

### 10.4 Evidence grade aggregation

每个domain独立给出evidence grade：

```text
informational < in_design < research_closure < foundry_signoff
```

Final `overall_evidence_grade`是required domains的最低等级，不允许平均、投票或由LLM提升。当前服务器预期上限为`research_closure`，且physical verification domain通常只有`in_design`；因此final report必须同时给出per-domain grades和overall minimum，不能只给一个模糊pass。

### 10.5 Candidate GDS exact-byte rule

Candidate ID应由以下内容计算：

```text
hash(physical_checkpoint_id,
     streamout_map_hash,
     merged_macro_gds_set_hash,
     streamout_script_hash,
     actual_tool_version,
     output_gds_sha256)
```

若candidate-level PV通过，promotion只能进行rename/hardlink/copy-with-hash-verify，禁止重新执行streamOut。任何字节变化都创建新candidate并重新验证。

## 11. Failure taxonomy 与唯一升级路径

### 11.1 Failure classes

| Class | 示例 | 是否计 design iteration | Owner |
| --- | --- | ---: | --- |
| `ENVIRONMENT` | binary/version/path missing | 否 | harness maintainer |
| `CAPABILITY` | requested engine/deck/feature unavailable | 否 | harness maintainer/user policy |
| `TOOL_IDENTITY` | 同名binary但vendor signature错误，例如`/usr/sbin/pvs` | 否 | harness maintainer |
| `LICENSE` | checkout failed | 否 | site EDA admin/user |
| `TIMEOUT` | tool reached configured timeout | 否，除非随后改变 design | stage owner |
| `PARSE` | native report存在但 parser 无法提取 | 否 | skill/parser owner |
| `INPUT_PROVENANCE` | hash、revision、schema mismatch | 否 | coordinator/upstream |
| `STALE_EVIDENCE` | report依赖旧physical/parasitic/constraint set | 否 | coordinator/state writer |
| `DATA_INCOMPLETE` | activity、deck、EM metric或unconstrained path coverage缺失 | 否 | domain owner/user |
| `SECURITY_POLICY` | worker越权路径、非授权tool/skill/agent | 否 | harness maintainer |
| `DESIGN_LOCAL` | 可由当前 stage参数/ECO 修复 | 是，若数据库变化 | current worker |
| `DESIGN_UPSTREAM_SYNTH` | logic、mapping、SDC、blackbox根因 | 是 | bba-guru-synthesis |
| `DESIGN_UPSTREAM_ARCH` | die/package/clock/PDN budget根因 | 是 | bba-architect |
| `CLAIM_GAP` | 无 foundry deck、无 dynamic activity | 否 | release/user decision |

### 11.2 Routing matrix

| Symptom | First owner | Allowed local action | Escalation |
| --- | --- | --- | --- |
| Global congestion | implementation | placement effort/padding review | floorplan |
| Pin escape / PDN obstruction | floorplan | pin/stripe/margin revision | architecture if boundary impossible |
| Setup fail, physical path | timing | typed route ECO request | implementation |
| Setup fail, logic-depth/SDC | timing | evidence package | synthesis |
| Hold fail | timing | hold ECO request | implementation |
| Extraction output missing/too small | extraction | setup/path/QRC diagnosis | implementation if DB incomplete |
| QRC view mapping inconsistent | extraction | rebuild parasitic set | harness maintainer |
| IR soft-budget fail | power | analyze hotspot | floorplan/PDN |
| EM violation | power | identify net/segment | implementation or floorplan |
| DRC route violation | physverify | route-repair request | implementation |
| Connectivity/open/short | physverify | classify route vs pin/PG | implementation/floorplan |
| LEC setup mismatch | LEC | library/format/blackbox correction | harness maintainer |
| True post-route non-equivalence | LEC | none | implementation `pd-needs-fix` |
| Golden netlist mismatch | LEC | none | synthesis |
| StreamOut/map/merge error | release | rerun same revision | harness maintainer |
| Candidate GDS hash changed after PV | release | reject candidate | harness maintainer |
| `pvs` vendor signature mismatch | preflight | mark Cadence PVS unavailable | no fallback by basename |

## 12. Iteration、重试与并发策略

### 12.1 两类计数必须分开

```text
tool_attempt_count:
  同一 input/checkpoint 的 license、timeout、parser 或 report retry

physical_iteration_count:
  floorplan、PDN、placement、CTS、route、netlist、SDC 等设计状态发生变化
```

只有第二类计入当前 `max_iter_total=8`。`pd_report.iteration_count` 应改名或明确为 `physical_iteration_count`；各 stage 另报 `stage_attempt_count`。SDC-only改变若不改physical checkpoint，不增加physical iteration，但会生成新的`constraint_set_id`并invalidate timing evidence。

### 12.2 推荐 limits

| Stage | Local tool/setup attempts | Database-changing retries | Exhaustion action |
| --- | ---: | ---: | --- |
| Floorplan | 2 | 3 | arch/synth escalation |
| Implementation | 2 | 3 per floorplan revision | floorplan/synth escalation |
| Extraction | 2 setup/tool attempts | 0 database changes | implementation/harness |
| Timing | 2 analysis retries | 3 ECO requests globally | implementation/synth |
| Power | 2 analysis retries | 3 PDN/route requests globally | floorplan/arch |
| PhysVerify | 2 parser/deck retries | 3 route repairs globally | implementation |
| LEC | 1 setup correction loop | 0 silent logic-fix retry | pd/synth escalation |
| Release | 2 same-revision streamOut retries | 0 design changes | harness/user |

Global `max_global_fix_iter=10` 继续约束跨 architect/RTL/synthesis/PD 的外层循环。

### 12.3 并发策略

拆分不等于无条件并行。当前服务器默认策略应为：

- 同时最多一个 Innovus process；
- 同时最多一个 Conformal process；
- 不允许两个 workers 写同一 `.enc`；
- post-route workers 只读 immutable physical checkpoint；
- extraction先完成；默认串行执行 timing -> power -> physverify，保证 license/memory 可控；
- Conformal LEC 可在资源和 license 允许时与一个只读 Innovus analysis 并行；
- background agent 必须预先获得所需权限，且不得需要用户交互。

并行带来的收益必须由实际 server telemetry 证明，不能用更多 agents 自动推断 runtime 更短。

### 12.4 Agent turn budget 与 EDA process budget

| Budget | 控制对象 | 推荐初始策略 |
| --- | --- | --- |
| `maxTurns` | LLM tool/reasoning loop | 每worker有限值；通过fixture测量后冻结，不以1h timeout换算。 |
| `BB_CAD_TIMEOUT_<SKILL>` | 单次Cadence subprocess wall-clock | 每tool显式配置，禁止全部继承同一个3600s而无telemetry。 |
| `stage_attempt_count` | 同一输入的tool/setup retry | 由coordinator/state writer计数。 |
| `physical_iteration_count` | 物理状态变化 | global closure budget。 |
| heartbeat/stale timeout | runner存活与orphan判断 | deterministic supervisor管理。 |

长时间EDA invocation不应把完整stdout持续灌入agent context。Runner应把native log写入run bundle，并定期更新小型heartbeat/status JSON；worker只读取exit summary、关键错误分类和必要log slices。这与Anthropic把高输出操作隔离、通过结构化artifact跨context传递的建议一致。[CC-SUBAGENTS] [ANTH-CONTEXT]

### 12.5 Resource locking

`pd_resource_lock.py`至少实现：

- resource class：`innovus_slot`、`conformal_slot`、可选license feature；
- owner：flow/run/stage/PID/host/start time；
- OS-level advisory lock，不只依赖可被覆盖的JSON；
- heartbeat与stale-owner诊断；
- crash后由preflight验证PID/host，不盲删lock；
- waiting time写入telemetry，不计tool runtime或design iteration。

## 13. Skills 的必要重构

### 13.1 `bb-invoke-innovus`

必须优先完成以下改动：

1. 增加 action-specific output requirements；
2. 增加 `restore`、`save_checkpoint`、`defout`、`write_postroute_netlist` 与可选 `apply_fill` action；
3. 将 `saveDesign` 从 streamOut block 解耦；
4. 将 streamOut 移到 release-candidate profile，并禁止同candidate重复生成；
5. unified implementation profile 不再重复 final extraction/timing/DRC；
6. 每个 action 写 stage marker 和 checkpoint metadata；
7. parser 根据 requested action 判断 valid，不要求无关 GDS；
8. stable `.enc` 不覆盖历史 revision；
9. 每个 invocation 建立 run manifest；
10. legacy full-flow profile 临时保留，只用于迁移对照。

推荐 profile：

```text
floorplan          = init,floorplan,save_checkpoint
implementation     = restore,place,cts,route,opt,defout,write_netlist,save_checkpoint
implementation_eco = restore,<approved-eco-or-fill>,defout,write_netlist,save_checkpoint
extract            = restore,extract,write_parasitics
physverify          = restore,verify_drc,verify_connectivity,verify_geometry
release_candidate  = restore,defout,streamout
legacy_full        = current behavior, deprecated
```

### 13.2 其他 EDA skills

| Skill | Required change |
| --- | --- |
| `bb-create-floorplan` | artifact path 由返回 JSON 管理；full/fragment contract 明确；不硬编码 `floorplan.tcl`。 |
| `bb-invoke-tempus` | 消费physical revision与accepted parasitic set；不得自行重复 extraction；输出 exact modes/corners/views。 |
| `bb-invoke-quantus` | 消费physical revision；按unique QRC hash生成parasitic sets；输出corner binding与extraction identity。 |
| `bb-invoke-voltus` | 输出 activity coverage、actual engine、EM evidence status；禁止 missing->0。 |
| `bb-invoke-physverify` | 明确 in-design vs foundry deck；输出 geometry/connectivity 分项。 |
| `bb-invoke-conformal` | 输出 golden/revised hashes、blackbox manifest hash 和 failure subtype。 |
| 所有 run scripts | 接入 `run_manifest.py`，写 `runs/<tag>_<stage>/`。 |
| 所有 skills | 删除独立 iteration policy，只返回 evidence 和 suggested failure class。 |

### 13.3 Action-aware parser contract

Parser validity必须由requested profile决定：

| Profile | Required outputs | 不得要求 |
| --- | --- | --- |
| floorplan | checkpoint、floorplan/PDN/pin reports | routed DEF、SPEF、GDS |
| implementation | checkpoint、routed DEF、postroute netlist、route/clock reports | GDS、final STA/PV |
| extraction | parasitic file(s)、RC summary、corner map | GDS、timing pass |
| physverify | requested native reports | GDS unless mode=candidate_gds |
| release_candidate | candidate GDS、streamout manifest、hash | timing/power recomputation |

每个profile都必须写`requested_actions`、`completed_actions`和per-action status。只出现process exit 0不能证明所有Tcl actions完成。

### 13.4 Capability detector

新增deterministic `probe_pd_capabilities.py`，并强制使用Babel venv Python。Probe顺序：

1. resolve realpath；
2. 执行无license或低风险version signature command；
3. 验证vendor/product/version regex；
4. 必要时执行sanitized help command确认feature；
5. 区分`binary_available`、`feature_available`、`license_verified`；
6. 输出capability manifest，不记录license endpoint/token。

`command -v pvs`命中系统utility的事实必须成为negative fixture。

所有新增/修改Python入口必须通过`$BB_CAD_PYTHON`调用，并在preflight验证其resolved path严格等于`/home/s8/Babel/.venv/bin/python`；不得回退到`python`、`python3`、user-site或system interpreter。

### 13.5 Engine fallback policy

| Flow mode | Requested standalone engine unavailable | 行为 |
| --- | --- | --- |
| `research` | 可使用声明过的Innovus-integrated fallback | 记录fallback reason并降低evidence grade ceiling。 |
| `foundry_signoff` | 不允许静默fallback | `CAPABILITY` block。 |
| `auto` | 不建议作为release mode | 仅用于exploratory run，final report仍需explicit selected engine。 |

Skill不得自行决定“找不到Tempus就算Innovus pass”；engine选择由preflight policy/coordinator冻结，skill只执行选定engine。

## 14. Schema、Gate、Hook 与 Command 规划

### 14.1 新增 schemas

```text
.claude/schemas/pd_flow_state.schema.json
.claude/schemas/pd_flow_event.schema.json
.claude/schemas/pd_capability_manifest.schema.json
.claude/schemas/pd_stage_envelope.schema.json
.claude/schemas/pd_floorplan_report.schema.json
.claude/schemas/pd_implementation_report.schema.json
.claude/schemas/pd_extraction_report.schema.json
.claude/schemas/pd_timing_report.schema.json
.claude/schemas/pd_power_report.schema.json
.claude/schemas/pd_physverify_report.schema.json
.claude/schemas/pd_lec_report.schema.json
.claude/schemas/pd_release_report.schema.json
```

最终 `pd_report.schema.json` 继续作为外部 handoff schema，但由 aggregator 生成。`lec_match` 应成为 canonical field；`lvs_match` 保留一个兼容周期，并强制与 `lec_match` 相等。`foundry_pv_drc_clean`/`foundry_pv_lvs_clean` 只有实际 qualified deck run 才能出现。Schema还必须禁止把`unknown/not_evaluated` metric编码为0或false clean。

### 14.2 新增/修改 agents

```text
.claude/agents/bba-guru-pd.md            # coordinator rewrite
.claude/agents/bba-pd-floorplan.md
.claude/agents/bba-pd-implementation.md
.claude/agents/bba-pd-extraction.md
.claude/agents/bba-pd-timing.md
.claude/agents/bba-pd-power.md
.claude/agents/bba-pd-physverify.md
.claude/agents/bba-pd-lec.md
.claude/agents/bba-pd-release.md
```

Worker frontmatter 应只预加载本领域 skills，设置 `maxTurns`，不包含 `Agent`，不包含不必要的 Write/Edit。八个worker的`name`必须全局唯一；surface audit应检测重复frontmatter name，而不只检查文件名。

### 14.3 Command compatibility

保留唯一外部入口：

```text
/bba-guru-pd <design-name-or-ready-for-pd-issue>
```

Claude Code已把custom commands并入skills；现有`.claude/commands/bba-guru-pd.md`仍兼容，但skill目录可以承载supporting scripts/references与invocation controls。[CC-SKILLS] 推荐迁移为：

```text
.claude/skills/bba-guru-pd/SKILL.md
```

迁移/shadow阶段建议设置`disable-model-invocation: true`，使有长时EDA副作用的flow只由用户显式启动。若controlled cutover后需要`ready-for-pd`自动推进，应由deterministic dispatcher显式spawn coordinator，或在保留preflight/user policy gate的前提下重新允许model invocation；不能一边禁止model invocation，一边假设普通prompt会自动启动。迁移期command可以保留薄兼容层；若同名command和skill并存，必须测试并记录实际precedence。

不建议为八个workers建立用户可见slash commands。它们由coordinator调用；仅在debug模式可通过explicit agent mention单独运行，并且必须提供flow ID、accepted input artifact与`--no-promote`。

### 14.4 Hooks

需要增加或扩展：

- coordinator `Agent` spawn allowlist，校验八个exact agent names；
- `SubagentStart` 注入 design/flow/revision context；
- worker Stop/SubagentStop hook 校验 stage report/schema，但API failure仍由runner/state recovery处理；
- Bash hook 阻止 worker 越过 write scope 或调用非授权 Cadence engine；
- stage report write hook 检查 physical revision 与 required provenance fields；
- signoff hook 保持 lesson gate，同时增加 fan-in/revision gate；
- input schema hook 识别 worker agent names，但真正 fail-closed validation 由 stage preflight script完成；
- hook handler禁止直接写`pd_flow_state.json`，避免parallel hook race。

Claude Code `SubagentStart` hook 只能注入 context，不能单独承担阻止错误 worker 的职责；spawn restriction 必须放在 Agent `PreToolUse` policy。Nested agent frontmatter里的`Agent(a,b)` type list会被忽略，因此command contract只能作为说明，不能作为enforcement。[CC-SUBAGENTS] [CC-HOOKS]

### 14.5 Gate 分层

```text
pd-floorplan-gate
pd-implementation-gate
pd-extraction-gate
pd-timing-gate
pd-power-gate
pd-physverify-gate
pd-lec-gate
pd-fanin-gate
pd-release-gate
```

只有 `pd-release-gate` 生成对用户可见的 `signoff` handoff。内部 gate failure 更新 `pd_flow_state.json`，不为每个 worker 创建 `.handoff` issue，避免 issue explosion。

### 14.6 Gate 实现原则

- Gate读取schema-valid stage artifacts和native evidence references，不读取agent prose summary；
- Gate为纯函数式validate，不能顺便修改design；
- State transition由gate result驱动并写event journal；
- 每个gate输出machine-readable reason code；
- `passed_with_warning`不得自动满足hard gate；
- final gate计算per-domain与overall evidence grade；
- current `signoff` label必须附带`flow_mode=research`与claim gaps。

## 15. Local-learning 闭环

每个 worker 只在 stage report 中写候选项：

```yaml
lesson_candidates:
  - kind: tool-recipe
    title: "..."
    evidence_paths: ["..."]
    reusable_scope: "..."
```

Release agent：

1. 聚合同一 flow 的 candidates；
2. 去重；
3. 丢弃纯 run-specific noise；
4. 对真正可复用内容调用 `bb-capture-lesson`；
5. 把最终 lesson paths 写入 `pd_report.json.lessons[]`；
6. 若无内容，写具体 `lessons_declined.reason`。

这样可避免八个workers并发修改wiki/catalog，并保持一次PD flow对应一次审查过的learning commit。Claude Code的`memory` frontmatter虽然支持跨session持久化，但不适合承载未经review的EDA规则、waiver、threshold或tool recipe。[CC-SUBAGENTS] 初始架构明确：

- worker memory disabled；
- accepted local lesson必须带source artifacts、tool version、PDK binding与适用范围；
- lesson不能改变当前flow的frozen policy；
- future run只能在preflight显式加载reviewed/verified lesson；
- run-specific workaround留在run bundle，不自动promotion为wiki rule。

Anthropic长时运行harness强调结构化progress artifact和clean handoff；本方案对应物是event journal、stage reports、manifests和immutable checkpoint，而不是自由文本agent memory。[ANTH-LONGRUN]

## 16. 迁移实施计划

### 16.1 Stage 0: Contract hardening

目标：不创建新 agents，先修复无法支持拆分的底层问题。

- 新增 stage schemas、common envelope 和 flow-state schema；
- 新增capability manifest、Claude Code version gate和`pvs` collision negative fixture；
- refactor Innovus action/checkpoint/parser；
- 接入 run manifests；
- 规范稳定目录；
- 新增physical revision、provenance vector、event journal与stale checks；
- 将QRC extraction从timing内部逻辑提升为共享artifact contract；
- 修复 agent/skill output path drift；
- 给现有 monolithic flow 增加 final-revision check。

Exit gate：action subset fixture、checkpoint restore、unique-QRC dedup、candidate export、parser tests和version/capability probes全部通过。

### 16.2 Stage 1: Worker introduction

- 新建八个 worker agents；
- coordinator 增加 `Agent` 和 spawn policy；
- workers 使用 stage-specific skill preload 和 write scope；
- 新增 deterministic `pd_flow_state.py` 与 `aggregate_pd_report.py`；
- 保留 `legacy_full` 选项，不改变默认 `/bba-guru-pd`。

Exit gate：在Claude Code 2.1.195 fixture session中实际证明depth-1 coordinator可spawn八类depth-2 worker、worker不能继续spawn、hook可block第九种agent；每个worker可独立生成schema-valid report。

### 16.3 Stage 2: Shadow flow

优先使用小型 `chiplet_example` 或 wrapper-only physical smoke，不直接以完整 GPGPU 作为第一次实验。

同时运行：

```text
legacy monolithic flow
split flow in shadow mode
```

比较：

- input netlist/SDC/PDK bindings；
- floorplan/route/GDS provenance；
- physical/parasitic/constraint/activity/deck provenance vector；
- WNS/TNS、DRC、area、density、power/IR/EM；
- LEC verdict；
- tool invocation count；
- wall-clock、peak memory、license failures；
- retry scope 和 crash resume；
- event journal/state snapshot重建；
- candidate GDS exact-byte promotion；
- final report field equivalence。

Exit gate：split flow 不弱化任何当前 hard gate，且不存在 cross-revision fan-in。

### 16.4 Stage 3: Controlled cutover

- `/bba-guru-pd` command/skill默认spawn coordinator；
- `--legacy` 暂时保留；
- `ready-for-pd` 和 `signoff` 标签保持不变；
- pipeline-advance hook 仍指向 `/bba-guru-pd`；
- 连续三次通过 split-flow acceptance 后，legacy 标记 deprecated。

### 16.5 Stage 4: Legacy retirement

- 删除 monolithic agent workflow steps；
- 删除 redundant extract/timing/DRC/early-streamOut path；
- 移除 legacy output aliases；
- 更新 README、guide、flow overview、surface manifest、audit tests；
- 保留历史 migration note 和 schema compatibility reader。

### 16.6 推荐迁移顺序的理由

不得先写八个agent prompt再修leaf skills。若action parser、checkpoint、manifest、state和claim model仍不可靠，多agent只会把同一错误分散到更多context。优先级应为：

```text
deterministic contracts
  -> capability/version gates
  -> immutable artifacts and recovery
  -> worker prompts
  -> concurrency optimization
```

这符合Anthropic“先采用最简单可验证结构，只在评测证明需要时增加复杂度”的agent工程原则。[ANTH-AGENTS] [ANTH-HARNESS]

## 17. Verification 与验收矩阵

### 17.1 Static tests

| Test | Required result |
| --- | --- |
| Harness surface audit | 9 agents（1 coordinator + 8 workers）、entry skill/command、hooks、schemas references valid |
| Agent spawn policy | coordinator只能生成八个批准workers；nested type-list ignored场景仍被hook阻止 |
| Worker tool policy | worker 无 Agent；无越权 Write/Edit/Bash |
| Claude version gate | 2.1.195 capability matrix正确；2.1.171 fixture拒绝nested mode |
| Capability identity | `/usr/sbin/pvs`被识别为collision，不是Cadence PVS |
| Schema fixtures | 每个 stage pass/fail/stale/blocked fixture正确 |
| Path contract | stable/runs paths 与 project architecture一致 |
| Claim scan | in-design result 不得产生 foundry-qualified claim |

### 17.2 Innovus skill tests

| Scenario | Expected |
| --- | --- |
| `action=floorplan` | 无 GDS 仍可 valid，输出 floorplan checkpoint |
| `action=implementation` | 输出physical checkpoint/DEF/netlist，无GDS requirement |
| `action=extract` | 只要求 SPEF/RC reports |
| `action=physverify` | 只要求 DRC/connectivity/geometry reports |
| `action=release` | 要求 final GDS/map/merge/size/manifest |
| Restore stale checkpoint | fail-closed |
| Missing streamOut map | render fail before license checkout |
| Three views/one QRC hash | 只生成一个parasitic set，三view复用 |
| Distinct QRC hashes | 为每个unique techfile生成独立set |

### 17.3 State/fan-in tests

- physical `P2` 生成后，`P1` extraction/timing/power/DRC/LEC/candidate自动 stale；
- mixed `P2/P3` reports 无法通过 fan-in；
- 同physical revision但不同parasitic/constraint/activity/deck set按dependency准确invalidate；
- parser-only rerun不增加 design iteration；
- license retry不增加 design iteration；
- worker crash 后能从 accepted checkpoint resume；
- coordinator restart 后能从 `pd_flow_state.json` 重建任务；
- release前不存在stable final GDS；
- candidate PV通过后promotion不重新streamOut，final bytes hash与candidate一致；
- state snapshot可从event journal与stage manifests重建。

### 17.4 End-to-end acceptance

拆分架构只有在以下条件同时满足时才可替代 legacy flow：

1. 外部 `/bba-guru-pd`、`ready-for-pd`、`signoff` 合同兼容；
2. 所有现有 PD hard gates 不被弱化；
3. 任何数据库/DEF/netlist/PG/fill变化都会生成新physical revision并invalidate downstream；
4. final GDS只从accepted physical revision生成；
5. extraction、timing、power、physverify、LEC与GDS的provenance dependency一致；
6. 每次 tool invocation 都有 run manifest、script、log、native report、parsed JSON；
7. 环境/许可/解析失败与设计失败分类正确；
8. no-tapeout/research-flow claim boundary与per-domain evidence grade machine-readable；
9. local-learning 只在 release 阶段统一写回；
10. split flow 的失败重跑范围小于或等于 legacy flow。

### 17.5 Harness effectiveness eval

除EDA QoR外，还要评估harness本身：

| Metric | 定义 |
| --- | --- |
| Stage success rate | fixture/real runs中schema-valid completion比例。 |
| False-pass rate | gate通过但native evidence不支持的比例，目标为0。 |
| Stale-evidence rejection | 注入旧artifact后被拒绝比例，目标100%。 |
| Recovery success | coordinator/worker中断后从state重建成功比例。 |
| Context cost | coordinator/worker token与compaction次数，仅作优化指标。 |
| Invocation amplification | split与legacy Cadence process count比。 |
| License wait/failure | resource lock等待与checkout失败率。 |
| Human intervention | 每flow非预期人工修复次数。 |

Anthropic关于agent eval的建议是组合确定性grader、行为检查与人工审查，而不是让生成者自评。[ANTH-EVALS] 对本flow而言，schema/gate/native log是主grader，独立LEC/PV是domain auditor，人工审查保留给claim gap与architecture escalation。

## 18. 风险与权衡

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| Agent 数量增加 | 配置、schema、hook surface扩大 | 统一 envelope、worker template、surface audit |
| Nested delegation失控 | coordinator 生成非授权 agent | Agent PreToolUse spawn allowlist；workers无 Agent |
| Checkpoint storage增长 | 多 revision `.enc` 占空间 | retention policy；只保留 accepted + last failed；run manifest索引 |
| 过度并行 | license/memory/contention | Innovus semaphore=1；默认串行；telemetry 后开放 |
| Context handoff丢信息 | worker fresh context缺少历史 | typed artifacts，不传递 prose transcript作为 authority |
| Schema过多 | 维护成本 | common envelope + `$ref`；generated validators |
| Legacy兼容拖延 | 两套 flow长期漂移 | shadow run 有明确期限；连续三次通过后退役 |
| 工具能力变化 | standalone tools安装后分支复杂 | agent按领域命名，engine作为 artifact字段 |
| Extraction成为瓶颈 | timing/power共享产物导致串行依赖 | content-addressed cache；按unique QRC hash去重；不重复extract |
| Hooks并发/漏事件 | state损坏或误判完成 | hooks不写state；runner/event journal为权威；reconciliation scan |
| Claude版本漂移 | nested/background/model语义变化 | version gate、pinned acceptance test、upgrade changelog review |
| Evidence grade误用 | research result被当成foundry signoff | schema enum、minimum aggregation、claim scanner、human review |
| Candidate bytes漂移 | PV对象与发布GDS不同 | immutable candidate ID、exact-byte promotion、hash gate |
| Name collision | 系统binary被误识别为Cadence tool | vendor/version signature + negative fixture |

复杂度增加必须由eval证明收益。若shadow run显示某worker没有独立失败域、不能减少重跑或只做机械转发，应合并回相邻owner。这一原则避免harness随着model能力变化永久保留无效结构。[ANTH-HARNESS]

## 19. 明确不采用的方案

### 19.1 不采用“每个 Innovus phase 一个 agent”

原因：Place/CTS/route/opt 是紧耦合 closure loop；过细拆分会增加 restore、constraint drift、数据库所有权和无效迭代。

### 19.2 不采用“每个 bb-invoke skill 一个 agent”的机械映射

Skill 是 deterministic leaf execution unit，agent 是 decision/closure owner。两者粒度不同。Quantus虽独立为extraction owner，是因为它向timing与power提供共享artifact，而不是因为每个`bb-invoke-*`都必须对应一个agent；`bb-gate`、resource lock、report aggregator等仍不需要独立agent。

### 19.3 不采用“所有 post-route agents 无限制并行”

当前只有一个 Chiplet_Server，多个 domains 仍通过 Innovus wrapper执行。无资源调度时并行可能放大 license、memory、I/O 和 `.enc` contention。

### 19.4 不采用“保留早期 GDS，最后只检查路径存在”

Final GDS 必须由accepted physical checkpoint生成candidate，并与streamOut inputs、candidate PV及promotion hash建立provenance联系。

### 19.5 不采用“由 LLM 手工聚合 final JSON”

Final report 是 gate input，必须由 deterministic aggregator 从 stage reports生成。LLM 只解释结果、生成 lesson candidate 和决定升级，不负责复制数值。

### 19.6 不采用 agent teams 作为生产 PD baseline

原因：当前为实验能力、token/coordination成本高，workers无需直接通信，EDA资源也限制真正并行。Nested subagents + deterministic state machine足够表达当前DAG。

### 19.7 不采用 worktree isolation 承载 EDA stage outputs

原因：Innovus checkpoints大、设计路径固定、stage间需要共享immutable artifact与resource lock；worktree merge不是EDA数据库promotion机制。安全边界应由write scope、runner、filesystem permissions与可选sandbox实现。

### 19.8 不采用 worker persistent memory 作为工程事实源

原因：memory未经schema/hash/evidence review，容易引入过时tool recipe或错误waiver。工程知识必须走local-learning promotion流程。

### 19.9 不采用 silent engine fallback

原因：`requested=tempus`但实际运行Innovus仍返回普通pass会污染claim。Research fallback必须由flow policy显式选择并降低evidence grade；foundry-signoff mode必须block。

### 19.10 不采用单一 revision/hash 代替 provenance vector

原因：physical checkpoint相同不代表SDC、QRC、activity、deck或blackbox setup相同。Fan-in必须按domain dependency校验。

## 20. 最终推荐决策

建议批准以下重构方向：

```text
保留 /bba-guru-pd 外部入口
将 bba-guru-pd 改为 coordinator
新增 8 个 closure-owner workers，extraction 独立
先修 Innovus action/checkpoint/parser，再拆 agents
以 immutable physical revision + provenance vector 约束 fan-in
按 unique QRC techfile hash生成共享parasitic sets
最终输出采用candidate export -> candidate PV -> exact-byte promotion
每个domain输出evidence grade，overall取最低等级
使用capability/version gate阻止错误engine与未来版本语义
stage JSON + run manifest 成为 agent 间唯一事实传递方式
event journal + atomic state snapshot 支持跨context恢复
```

该方案比继续扩写当前 monolithic agent 更符合 harness engineering：它不试图用更多 prompt解决状态复杂度，而是用明确ownership、immutable artifact、typed failure、deterministic gate、version/capability policy和可恢复execution boundary降低复杂度。

批准实施仍应附带四个条件：

1. Stage 0 deterministic contract tests先于agent拆分；
2. Claude Code 2.1.195 nested orchestration必须做真实fixture smoke；
3. 当前输出只能称为ASAP7 research closure，不能称为foundry/tapeout signoff；
4. 只有shadow eval证明false-pass为0、stale rejection为100%、recovery与重跑范围改善后，才切换默认入口。

## Appendix A. 当前文件级审计摘要

| Surface | 当前事实 | 重构关注点 |
| --- | --- | --- |
| `agents/bba-guru-pd.md` | 13 steps、无 Agent tool | coordinator rewrite |
| `commands/bba-guru-pd.md` | 单一外部入口 | 保持兼容 |
| `bb-create-floorplan` | fragment 已接入 unified flow | 输出路径/独立 checkpoint |
| `bb-invoke-innovus` | 9 actions，但 parser 要求 full artifact set | action-aware valid + save checkpoint |
| `bb-invoke-tempus` | 当前 actual engine=Innovus | domain agent名不绑定 binary |
| `bb-invoke-voltus` | 当前 actual engine=Innovus rail | activity/claim fields |
| `bb-invoke-physverify` | Innovus in-design only | foundry claim boundary |
| `bb-invoke-conformal` | independent LEC | separate auditor worker |
| `bb-invoke-quantus` | QRC via Innovus；SS/TT/FF均绑定同一typ03 techfile | 独立extraction owner、unique-QRC dedup |
| `pd_report.schema` | final flat aggregate | generated fan-in artifact |
| `bb-gate pd` | only final gate | add stage gates |
| `settings.json` | global timeout 3600 | explicit per-stage timeout/resource policy |
| Live capability probe | Tempus/Voltus/Pegasus absent；`/usr/sbin/pvs` name collision | signature-aware capability manifest |
| Claude Code | 2.1.195，nested agents可用 | version-gated behavior与fixture smoke |
| `project_directory_architecture` | requires run manifests | PD skills must integrate |

## Appendix B. 计划新增/修改资产

```text
.claude/agents/
  bba-guru-pd.md
  bba-pd-floorplan.md
  bba-pd-implementation.md
  bba-pd-extraction.md
  bba-pd-timing.md
  bba-pd-power.md
  bba-pd-physverify.md
  bba-pd-lec.md
  bba-pd-release.md

.claude/scripts/
  probe_pd_capabilities.py
  pd_flow_state.py
  pd_event_journal.py
  aggregate_pd_report.py
  validate_pd_fanin.py
  pd_resource_lock.py
  promote_pd_release.py

.claude/hooks/
  bb-hook-pd-agent-spawn-policy.sh
  bb-hook-pd-stage-artifact-check.sh
  bb-hook-pd-fanin-check.sh

.claude/schemas/
  pd_capability_manifest.schema.json
  pd_stage_envelope.schema.json
  pd_flow_state.schema.json
  pd_flow_event.schema.json
  pd_floorplan_report.schema.json
  pd_implementation_report.schema.json
  pd_extraction_report.schema.json
  pd_timing_report.schema.json
  pd_power_report.schema.json
  pd_physverify_report.schema.json
  pd_lec_report.schema.json
  pd_release_report.schema.json
  pd_report.schema.json

.claude/skills/
  bba-guru-pd/SKILL.md
  bb-invoke-innovus/...
  bb-invoke-tempus/...
  bb-invoke-voltus/...
  bb-invoke-physverify/...
  bb-invoke-conformal/...
  bb-invoke-quantus/...
  bb-gate/...
```

## Appendix C. 主要权威来源

外部来源访问日期：2026-07-11。

### C.1 Claude Code 与 harness engineering

1. `[CC-SUBAGENTS]` Claude Code custom subagents：frontmatter、nested depth、version gates、fresh context、skills、resume、background。
2. `[CC-HOOKS]` Claude Code hooks：lifecycle、blocking semantics、parallel handlers、SubagentStart/Stop。
3. `[CC-SKILLS]` Claude Code skills：commands compatibility、invocation control、context fork。
4. `[CC-TEAMS]` Claude Code agent teams：实验开关、适用条件、token/coordination trade-off。
5. `[CC-ISSUE-AGENT]` Anthropic Claude Code issue #23506：custom `--agent` session spawn-tool历史问题，社区contextual。
6. `[CC-ISSUE-HOOKS]` Anthropic Claude Code issue #27755：subagent lifecycle hook可靠性历史问题，社区contextual。
7. `[ANTH-AGENTS]` Building effective agents：优先简单结构、orchestrator-workers、parallel与evaluator-optimizer。
8. `[ANTH-CONTEXT]` Effective context engineering：context是有限资源、just-in-time loading、structured notes/multi-agent。
9. `[ANTH-LONGRUN]` Effective harnesses for long-running agents：structured progress、incremental work、clean handoff。
10. `[ANTH-HARNESS]` Harness design for long-running application development：context reset、独立evaluator、持续简化。
11. `[ANTH-EVALS]` Demystifying evals for AI agents：多层grader、environment/tool trajectory与end-state评价。
12. `[ANTH-SANDBOX]` Claude Code sandboxing：OS-level filesystem/network boundary覆盖subprocess。

### C.2 Cadence 数字后端与 signoff

1. `[CAD-GENUS]` Genus：physical synthesis、Innovus correlation、Modus/DFT integration。
2. `[CAD-INNOVUS]` Innovus：placement、clock concurrent optimization、routing、Tempus/Quantus/Voltus integration。
3. `[CAD-TEMPUS]` Tempus：CMMMC、SI/SOCV、timing ECO、Voltus IR-aware timing。
4. `[CAD-QUANTUS]` Quantus：implementation/signoff extraction、RCDB/SPEF、Tempus/Voltus integration。
5. `[CAD-VOLTUS]` Voltus：power、static/dynamic IR、EM/current density、activity、package/system context。
6. `[CAD-PEGASUS]` Pegasus：foundry physical verification、in-design/signoff DRC、metal fill与Innovus integration。
7. `[CAD-CONFORMAL]` Conformal：independent LEC、ECO与low-power checking。
8. `[CAD-MODUS]` Modus：physically aware DFT、ATPG、MBIST/LBIST/JTAG integration。
9. `[CAD-INTEGRITY]` Integrity 3D-IC：2.5D/3D planning、inter-die timing、PI/thermal system closure。

本地执行事实仍以 live server tool probe、`.claude/references/cadence_tool_versions.md`、skill outputs、native logs 和 run manifests 为准；官方产品页面只定义产品职责与能力边界，不证明当前服务器已经安装或获许可。

## Appendix D. Retrieval log、证据缺口与引用映射

### D.1 Retrieval log

```yaml
retrieval_log:
  task: "Audit and refine bba-guru-pd multi-subagent refactor architecture"
  date: "2026-07-11"
  local_queries:
    - "bba-guru-pd agent/command/schema/skills/hooks/settings/run manifests"
    - "Innovus action parser saveDesign streamOut verify_drc order"
    - "ASAP7 MMMC Liberty/QRC bindings"
  web_queries:
    - "Claude Code nested subagents hooks skills permissions agent teams"
    - "Anthropic long-running agent harness context engineering evals"
    - "Cadence Innovus Tempus Quantus Voltus Pegasus Conformal integration"
    - "Cadence Genus Modus DFT Integrity 3D-IC"
  source_policy:
    primary: "official Claude Code/Anthropic/Cadence documentation"
    contextual: "official GitHub issues only as risk leads"
  unresolved:
    - "No complete split-flow EDA run"
    - "No measured license/memory/concurrency profile"
    - "No standalone Tempus/Voltus/Pegasus on server"
    - "No foundry-qualified ASAP7 physical verification deck"
    - "Only one unique typ03 QRC techfile in current bindings"
```

### D.2 关闭证据缺口所需实验

| Gap | Required experiment | Exit evidence |
| --- | --- | --- |
| Nested orchestration | 2.1.195 coordinator/worker fixture | Agent tree、blocked unauthorized spawn、valid stage output |
| Action parser | profile-specific fixtures | required/forbidden output matrix全通过 |
| Recovery | kill coordinator/worker/tool at controlled points | journal/state/manifests重建成功 |
| Provenance invalidation | mutate SDC/QRC/activity/deck/checkpoint independently | only affected stages stale |
| Candidate promotion | export、PV marker、promote、tamper candidate | exact bytes promoted；tamper被拒绝 |
| Runtime/resource | at least 3 comparable shadow runs | median/p95 TAT、peak RSS、license wait、invocation count |
| QoR parity | legacy vs split on same frozen inputs | WNS/TNS/area/DRC/power/LEC差异解释完毕 |

### D.3 Reference definitions

[CC-SUBAGENTS]: https://code.claude.com/docs/en/sub-agents
[CC-HOOKS]: https://code.claude.com/docs/en/hooks
[CC-SKILLS]: https://code.claude.com/docs/en/slash-commands
[CC-TEAMS]: https://code.claude.com/docs/en/agent-teams
[CC-ISSUE-AGENT]: https://github.com/anthropics/claude-code/issues/23506
[CC-ISSUE-HOOKS]: https://github.com/anthropics/claude-code/issues/27755
[ANTH-AGENTS]: https://www.anthropic.com/engineering/building-effective-agents
[ANTH-CONTEXT]: https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents
[ANTH-LONGRUN]: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents
[ANTH-HARNESS]: https://www.anthropic.com/engineering/harness-design-long-running-apps
[ANTH-EVALS]: https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents
[ANTH-SANDBOX]: https://www.anthropic.com/engineering/claude-code-sandboxing
[CAD-GENUS]: https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html
[CAD-INNOVUS]: https://www.cadence.com/en_US/home/resources/datasheets/innovus-implementation-system-ds.html
[CAD-TEMPUS]: https://www.cadence.com/en_US/home/resources/datasheets/tempus-timing-signoff-solution-ds.html
[CAD-QUANTUS]: https://www.cadence.com/en_US/home/resources/datasheets/quantus-extraction-solution-ds.html
[CAD-VOLTUS]: https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html
[CAD-PEGASUS]: https://www.cadence.com/en_US/home/resources/datasheets/pegasus-verification-system-ds.html
[CAD-CONFORMAL]: https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/conformal-ai-studio.html
[CAD-MODUS]: https://www.cadence.com/en_US/home/resources/datasheets/cadence-modus-dft-software-solution-ds.html
[CAD-INTEGRITY]: https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html
