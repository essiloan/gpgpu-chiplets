---
title: "bba-guru-synthesis 多 Subagent 重构调研、二次审核与实施规划"
type: design-note
status: proposed
decision_status: recommended-for-implementation
implementation_readiness: conditional-after-contract-hardening-and-shadow-evals
created: 2026-07-11
updated: 2026-07-11
scope: "Babel cadence_harness synthesis orchestration, evidence closure, and subagent decomposition"
confidence: high
evidence_status: "second-round static architecture audit, live server capability and power-path probes, targeted harness checks, and official/company/community-source review; no complete end-to-end synthesis run bundle available"
source_links:
  - "local:.claude/agents/bba-guru-synthesis.md"
  - "local:.claude/commands/bba-guru-synthesis.md"
  - "local:.claude/settings.json"
  - "local:.claude/schemas/synth_report.schema.json"
  - "local:.claude/skills/bb-create-sdc/SKILL.md"
  - "local:.claude/skills/bb-check-cdc/SKILL.md"
  - "local:.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:.claude/skills/bb-invoke-conformal/SKILL.md"
  - "local:.claude/skills/bb-invoke-tempus/SKILL.md"
  - "local:.claude/skills/bb-gate/SKILL.md"
  - "local:.claude/skills/_gate_common/gate_runner.py"
  - "local:.claude/hooks/bb-hook-validate-input-schema.sh"
  - "local:.claude/hooks/bb-hook-handoff-lesson-check.sh"
  - "local:.claude/hooks/bb-hook-change-propagate.sh"
  - "local:.claude/references/cadence_tool_versions.md"
  - "local:designs/gpgpu_chiplets/mas/mas.json"
  - "local:designs/gpgpu_chiplets/idea/05-clock-reset-power-and-physical-closure.md"
  - "local:wiki/synthesis/flow/synthesis-stage-gates-and-iteration-policy.md"
  - "local:wiki/synthesis/flow/genus-asap7-synthesis-flow-contract.md"
  - "local:wiki/synthesis/handoff/synthesis-to-pd-ready-for-pd-contract.md"
  - "local:wiki/synthesis/sdc-patterns/sdc-review-checklist-for-gpgpu-chiplet.md"
  - "local:wiki/synthesis/area-timing-power-tradeoffs/qor-metrics-and-regression-triage-contract.md"
  - "local:wiki/tools/cadence/flow/cadence-toolchain-stage-map-and-ownership.md"
  - "local:wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md"
  - "local:doc/cadence_harness/bba-guru-pd-multi-subagent-refactor-analysis-and-plan.md"
  - "url:https://code.claude.com/docs/en/sub-agents"
  - "url:https://code.claude.com/docs/en/hooks"
  - "url:https://code.claude.com/docs/en/permissions"
  - "url:https://github.com/anthropics/claude-code/releases/tag/v2.1.172"
  - "url:https://github.com/anthropics/claude-code/releases/tag/v2.1.195"
  - "url:https://www.anthropic.com/engineering/building-effective-agents"
  - "url:https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents"
  - "url:https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents"
  - "url:https://www.anthropic.com/engineering/harness-design-long-running-apps"
  - "url:https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents"
  - "url:https://www.anthropic.com/engineering/managed-agents"
  - "url:https://www.anthropic.com/engineering/writing-tools-for-agents"
  - "url:https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/training/all-courses/86220.html"
  - "url:https://www.cadence.com/en_US/home/training/all-courses/86243.html"
  - "url:https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/rtl-analysis/joules-rtl-design-studio.html"
  - "url:https://login.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/digital-design-signoff/joules-rtl-power-solution-ds.pdf"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform/jaspergold-clock-domain-crossing-app.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/encounter-conformal-low-power-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/tempus-timing-signoff-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/cadence-modus-dft-software-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/quantus-extraction-solution-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/voltus-ic-power-integrity-solution-gt-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/pegasus-verification-system-ds.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "url:https://www.cadence.com/en_US/home/training/all-courses/86136.html"
topic_tags:
  - area/eda-tools
  - area/digital-ic-design
  - concept/logic-synthesis
  - concept/claude-code-subagent
  - concept/harness-engineering
  - concept/evidence-driven-flow
  - concept/candidate-revision
  - concept/cdc-rdc
  - concept/logic-equivalence
  - concept/static-timing-analysis
  - concept/power-analysis
  - concept/low-power
  - concept/dft
  - concept/cadence
  - status/design-relevant
---

# bba-guru-synthesis 多 Subagent 重构调研、二次审核与实施规划

## 0. 文档定位

本文对 `/home/s8/Babel/.claude/agents/bba-guru-synthesis.md` 及其 command、skills、scripts、schemas、gates、hooks、run-manifest 和 handoff contract 进行系统审计，回答以下问题：

1. 当前 `bba-guru-synthesis` 是否因流程过长、领域跨度过宽或状态耦合过强而需要拆分；
2. 复杂度究竟来自 Markdown prompt 长度、EDA runtime、工具数量，还是证据与迭代 ownership；
3. Genus、JasperGold CDC、Conformal LEC/Low Power、Innovus/Tempus timing、Joules/Genus power 和未来 Modus DFT 的专业边界如何映射到 subagent；
4. 如何让每个 synthesis candidate、SDC、CDC/RDC、LEC、STA、power 和 DFT 结果具有不可混淆的 provenance；
5. Claude Code `2.1.195` 下如何使用 nested subagent，同时避免错误 worker、过度并发和上下文丢失；
6. 如何保留 `/bba-guru-synthesis`、`ready-for-synth`、`ready-for-pd`、`synth/netlist.v` 和 `synth_report.json` 的外部兼容性；
7. 在当前服务器没有 standalone Tempus、Modus，`joules` 命令仅暴露 Xcelium backend signature，且没有完整 end-to-end run evidence 的条件下，怎样诚实表达能力边界；
8. 如何把 full-system `18 W` target、ASAP7 logic-die synthesis scope、DRAM/PHY/package blackbox exclusion 和 activity assumption 拆成可比较、不可误报的 power contract。

本文是重构设计提案，不表示重构已经实施。本轮没有运行完整 gpgpu-chiplets Genus/CDC/LEC/STA/power flow；当前 `designs/*` 中也没有可用于统计平均 runtime、license contention、peak RSS、QoR 收敛率、power correlation 或恢复成功率的完整 synthesis run bundle。因此，所有 runtime 数字均标为 configured upper bound，而不是 measured runtime；新增 power worker 在 timeout/profile 冻结前不虚构总时长。

本文采用四条证据边界：

- **产品职责边界**：Cadence 官方资料用于判断工具能力域，不证明服务器已安装 binary、feature 或 license；
- **服务器事实边界**：binary、version、PATH、wrapper 和 timeout 以 2026-07-11 live probe 与本地脚本为准；
- **执行证据边界**：静态可读的脚本逻辑不等于 EDA flow 已成功跑通；
- **签核声明边界**：synthesis-stage timing、research DFT planning 和 ASAP7 evidence 不得被描述为 routed signoff、production DFT 或 tapeout readiness。

## 1. 结论先行

### 1.1 总体判断

`bba-guru-synthesis` 的 Markdown 文件本身不算异常冗长，但其运行职责已经超过单一 subagent 的合理闭合边界。应拆分，但必须先修复 artifact contract；否则只会把同一批混合证据分散到更多 context。

| 判断维度 | 结论 | 证据 |
| --- | --- | --- |
| Prompt 长度 | 不是首要问题 | agent 为 152 行、1385 words；短于 RTL 和 verification agents。 |
| Workflow 宽度 | 过宽 | 同时负责 entry gate、knowledge retrieval、SDC、CDC/RDC、Genus、LEC、STA、iteration、aggregation、lesson 和 handoff。 |
| EDA 域数量 | 过多 | clean pass 涉及 Genus、JasperGold、Conformal、Innovus 四个产品域和至少五次 EDA 启动。 |
| Runtime | 长且不确定 | clean-pass configured ceiling 约 4 h 03 min；六个 candidate 的保守 ceiling 约 19 h 03 min。 |
| 状态复杂度 | 过高 | 一个 context 管理 input freshness、candidate QoR、LEC/STA/power verdict、六轮迭代和 final claim。 |
| 证据隔离 | 不足 | Genus 每轮覆盖 canonical netlist，缺少 candidate revision；最终 report 由 LLM 手工聚合。 |
| 独立评价 | 不足 | 生成 candidate 的 agent 同时选择优化策略、解释 QoR 并决定是否交付。 |
| 可恢复性 | 不足 | 除 Genus 的 optional best-effort manifest 外，没有完整 flow state、event journal 或 fan-in contract。 |
| Power/PPA 证据 | 不足 | Genus 虽生成 `report_power`，parser/final schema 不解析功耗；没有 activity set、scope budget 或 blackbox reconciliation，不能验证项目 `18 W` target。 |
| DFT 完整性 | 不足 | 架构有 DFT/JTAG 要求，但当前 synthesis flow 没有 Modus insertion/ATPG worker；服务器也没有 `modus`。 |
| 是否拆分 | 是 | 二次审核推荐 `1 coordinator + 8 workers`；新增 power owner，DFT 与 power 分别按正交 profile 运行。 |

专业判断是：**问题不在 152 行 prompt，而在一个 agent 同时扮演 constraint engineer、CDC/RDC owner、synthesis implementation engineer、formal equivalence engineer、timing engineer、power-methodology engineer、DFT readiness owner 和 release manager。**

### 1.2 推荐目标拓扑

保留 `bba-guru-synthesis` 名称和 `/bba-guru-synthesis` 入口，将其收敛为 coordinator；新增八个职责闭合的 workers：

1. `bba-synth-constraints`
2. `bba-synth-cdc`
3. `bba-synth-implementation`
4. `bba-synth-dft`
5. `bba-synth-equivalence`
6. `bba-synth-timing`
7. `bba-synth-power`
8. `bba-synth-release`

其中：

- constraints、CDC、implementation、equivalence、timing、power、release 是当前主流程的核心 worker；
- DFT worker 在 `research-functional` profile 下只生成架构/可达性/claim-boundary 证据，在 `production-test` profile 下才要求 Modus insertion、DFT DRC、ATPG 和 test collateral；
- power worker 在 `vectorless-estimate` profile 下只形成带 assumption/scope 的早期估算，在 `activity-driven` profile 下才允许对 synthesis-scope budget 作硬判定；二者都不等于 Voltus post-route power/EM/IR signoff；
- 不单独拆分 Genus 的 `read_hdl`、`elaborate`、`syn_gen`、`syn_map`、`syn_opt`，这些步骤共享同一 design database 和优化目标，必须留在 implementation worker 内；
- 不为每份 report、每个 parser 或每次 tool retry 建 agent。

### 1.3 拆分前必须修复的 Stage 0 问题

以下问题未修复前，不应启用 multi-agent cutover：

| ID | 严重度 | 问题 | 必须完成的修复 |
| --- | --- | --- | --- |
| S0-01 | P0 | Conformal renderer 不支持 agent 声称的 `rtl/file_list.f` golden 输入 | 增加 file-list expansion/response-file contract 和对应 tests。 |
| S0-02 | P0 | `parse_sta.py` 把 setup 与 hold report 拼接后只解析第一组 WNS/TNS | 分离 `setup_wns/tns` 与 `hold_wns/tns`，分别 fail-closed。 |
| S0-03 | P0 | 每轮 Genus 覆盖 `synth/netlist.v`，没有 immutable candidate | candidate 先写 run-local 目录，release 后才原子 promotion。 |
| S0-04 | P0 | final `synth_report.json` 由 LLM 手工拼装 | 新增 deterministic assembler 与 fan-in validator。 |
| S0-05 | P1 | Agent 声称支持 retiming、leakage/Vt 限制，但 skill 只暴露 `effort` | 实现可验证 strategy schema，或删除不可执行 lever；retiming 默认禁用。 |
| S0-06 | P1 | `ple_enabled`、120% area baseline、多 Vt policy 未进入 gate | schema、parser、gate、tests 原子更新。 |
| S0-07 | P1 | Genus 只有 optional best-effort manifest，其他 workers 无统一 manifest | 所有 stage report 强制 common envelope 和 run manifest。 |
| S0-08 | P1 | command 声称 coverage 四轴 100%，与实际 branch 95/toggle 90 冲突 | 修正文案并由 deterministic preflight 读取 gate policy。 |
| S0-09 | P1 | DFT/JTAG 只有架构资料，没有 synthesis-stage machine contract | 增加 DFT profile、status、evidence grade 和明确 blocker。 |
| S0-10 | P1 | 缺少 renderer/parser/tool-wrapper 单测 | 为五个现有 skills 建 fixture tests，不能只靠 live EDA。 |
| S0-11 | P0 | `report_power` 被生成但未解析，activity/scope/budget 均未进入 schema/gate | 新增 power report/parser/schema/worker；任何未知值保持 `null/unknown`，不得编码为 0 或 clean。 |
| S0-12 | P0 | production DFT 若插入/改写网表，会在当前 identity 模型中原地改变 candidate | 区分 immutable `logic_candidate` 与派生 `release_candidate`；所有 LEC/STA/power 绑定后者。 |
| S0-13 | P1 | binary basename 被误当产品能力；当前 `joules -version` 实际返回 `xrun(64) 26.03-a081` | capability probe 必须校验 realpath、vendor/version signature、feature/license smoke 和 probe timestamp。 |
| S0-14 | P1 | 单一 `profile` 字段混合 timing、power、DFT、low-power 的不同 claim | 改为正交 profile axes，并由 fan-in 分别检查 required evidence。 |
| S0-15 | P1 | `Write/Edit` scope 不约束 Bash 子进程写盘 | Bash 只允许 approved deterministic runners；hook/runner/OS write boundary 三层约束并加 negative fixtures。 |
| S0-16 | P0 | ASAP7 Liberty声明`time_unit: 1ps`，但Genus parser把native slack原值直接写成`wns_ns/tns_ns` | parser捕获report/library单位并统一换算到ns；未知/冲突单位fail-closed，增加1000x错误fixture。 |

### 1.4 二次审核相对上一版的决策变化

| 议题 | 上一版 | 二次审核结论 | 原因 |
| --- | --- | --- | --- |
| Worker topology | `1+7` | 推荐`1+8`，增加power owner，同时保留`1+7` ablation | 当前power report未进入machine evidence，而项目有明确18 W/PPA claim boundary。 |
| Candidate model | 单一candidate | immutable logic candidate + immutable derived release candidate | Production DFT会改变netlist，不能原地写回或复用pre-DFT evaluator。 |
| Profile model | `research-functional/production-test`单轴 | timing/power/low-power/DFT/release claim正交轴 | 不同证据能力和claim成熟度不能互相替代。 |
| Tool availability | PATH/version表 | signature-aware capability manifest + feature/license smoke | `joules` wrapper返回Xcelium signature，basename不足以证明能力。 |
| Recovery | state JSON + event概念 | hash-linked journal、atomic snapshot、job lease/heartbeat/reconciliation | Agent/API/SSH/EDA process可独立失败，resume不是完成证据。 |
| Permission | Agent/write hooks | main-agent strict mode + nested hook mode + Bash/runner/path boundary | Nested type list会被忽略，且Bash可绕过Write/Edit surface。 |
| Eval | legacy vs new | monolith vs `1+7` vs `1+8`多trial outcome/trajectory/SME eval | 多agent复杂度必须用false-pass、重跑、恢复和成本数据证明。 |

## 2. 调研方法与证据分级

### 2.1 已检查的服务器事实源

本轮直接读取并交叉核验：

- `bba-guru-synthesis` agent 与 command；
- `bb-create-sdc`、`bb-check-cdc`、`bb-invoke-genus`、`bb-invoke-conformal`、`bb-invoke-tempus`；
- 五个 skills 的 render/run/parse scripts；
- `synth_report.schema.json` 与 `_gate_common/gate_runner.py`；
- input-schema、handoff lesson、change-propagation 和 commit-quality hooks；
- `settings.json` 的环境、timeout、permissions 和 hooks；
- `cadence_tool_versions.md`、`cadence_env.sh` 与 live binary/version probe；
- synthesis wiki 的 stage gate、Genus、SDC、QoR、handoff 和 tool ownership contracts；
- 当前 `designs/*`、`runs/*` 中是否存在完整 synthesis evidence；
- 现有 shared gate tests 与 targeted harness lint。

### 2.2 外部权威资料

| 来源 | 用途 | 证据等级 |
| --- | --- | --- |
| Claude Code custom subagents | fresh context、tools、nested depth、resume、foreground/background、Agent allowlist 语义 | 官方 primary |
| Claude Code hooks/permissions | worker spawn policy、write scope 和 fail-closed enforcement | 官方 primary |
| Claude Code `v2.1.172`/`v2.1.195` releases | nested capability 起点、当前 server release 的 hyphenated matcher exact-match 修复 | 官方 release |
| Anthropic building effective agents/tools | 最小充分复杂度、orchestrator-workers、evaluator-optimizer、ACI/tool contract | 官方 engineering |
| Anthropic context engineering | context 是有限资源，subagent 应隔离高输出、返回压缩结果 | 官方 engineering |
| Anthropic long-running harness | durable progress artifact、增量工作和跨 session 恢复 | 官方 engineering |
| Anthropic harness design | planner/generator/evaluator、structured handoff、bounded iteration、简化原则 | 官方 engineering |
| Anthropic evals/managed agents | outcome/trajectory grader、append-only session、brain/hands/session 解耦 | 官方 engineering |
| Cadence Genus | RTL/physical synthesis、PPA、Innovus correlation、Modus integration | 官方 primary |
| Cadence Joules/Genus low-power | activity-driven RTL/gate power、SAIF/VCD/TCF、clock gating、IEEE 1801/CPF、Genus-Joules integration | 官方 primary/training |
| Cadence Jasper CDC | CDC/RDC structural/functional/reconvergence、constraint/waiver validation | 官方 primary |
| Cadence Conformal EC/Low Power | 独立 RTL-to-netlist equivalence、power-intent 与 power-aware equivalence | 官方 primary |
| Cadence Tempus | STA、MMMC、signoff timing、Innovus/Quantus integration | 官方 primary |
| Cadence Modus | scan/DFT insertion、ATPG、MBIST/LBIST、JTAG/IJTAG/IEEE 1500 | 官方 primary |
| Cadence Quantus/Voltus/Pegasus/Integrity 3D-IC | 明确 extraction、post-route power integrity、physical verification 和 multi-die system closure 的 downstream 边界 | 官方 primary |
| Cadence RTL-to-GDSII training | synthesis、equivalence、GLS、P&R 的全流程位置 | 官方 training |

### 2.3 本地课程与 ECC 的参考方式

本轮还交叉阅读了本地数字 VLSI 课程中的 Logic Synthesis、STA、DFT 和 Signoff 笔记，并参考 ECC 的 planner/generator/evaluator bounded-loop pattern。它们用于校准以下工程原则：

- synthesis 是受 RTL、library、SDC、physical context、low-power 和 DFT 共同约束的优化过程；
- output package 应包含 netlist、SDC、timing/area/power、constraint coverage、LEC guidance 和 manifest；
- setup、hold、test mode、unconstrained path 与 exception coverage 不能压成单一 `wns_ns`；
- candidate 生成者不应是唯一 evaluator；
- bounded loop 需要 machine-readable feedback、plateau detection 和 durable state。

这些材料不是服务器 runtime dependency，也不覆盖 live tool probe 或官方产品资料。

本轮外部检索只用于离线审核和更新本设计文档；目标harness运行时继续遵守local-only learning/retrieval policy，workers只读取`wiki/**`、`.claude/references/**`和run artifacts，不临时访问Web。外部权威资料进入本地知识库前仍需按source registry流程审阅。

### 2.4 证据等级

| 等级 | 定义 | 可支持的结论 |
| --- | --- | --- |
| L0 | 未验证建议 | 只能进入 backlog。 |
| L1 | 社区/课程/模式类资料 | 可校准方法，不证明本机行为。 |
| L2 | 本地静态事实 | 可判断当前 prompt、script、schema 和 hook 行为。 |
| L3 | Live server probe | 可证明当前 binary/path/version；不证明全部 feature license。 |
| L4 | 官方产品/Claude Code 文档 | 可定义产品职责与运行语义；必须按版本门控。 |
| L5 | Reproducible end-to-end run | 才能关闭 runtime、QoR、并发、恢复和 final gate 结论。 |

本报告对“当前结构需要拆分”的置信度为 high；对“拆分后会节省多少时间/成本”的置信度仅为 medium-low，必须通过 shadow evaluation 量化。

## 3. 当前 bba-guru-synthesis 架构

### 3.1 Agent 基本信息

| 项目 | 当前值 |
| --- | --- |
| Agent | `.claude/agents/bba-guru-synthesis.md` |
| Model | `sonnet` |
| Lines / words | 152 / 1385 |
| Macro workflow | Step 1、1.5、2、3、4、5、6、7 |
| Numbered substeps | 至少 13 个显式动作 |
| Core EDA skills | 5 个 |
| EDA products | Genus、JasperGold、Conformal、Innovus integrated timing |
| Tool surface | Read、Write、Edit、Grep、Bash、Skill、TaskCreate/Update/List |
| Delegation tool | 当前没有 `Agent` |
| Timing/QoR iteration | 6 |
| Global flow iteration | 10 |
| Input | `test_report.json`、`rtl_artifact.json`、`mas.json`、RTL file list |
| Output | SDC、CDC、netlist、SDF、LEC、STA、`synth_report.json`、`ready-for-pd` |

`TaskCreate`、`TaskUpdate` 和 `TaskList` 是任务列表管理工具，不等价于 nested subagent 的 `Agent` tool。因此当前 agent 即使运行在 Claude Code 2.1.195 上，也不会自动生成 workers。

### 3.2 当前流程

```text
ready-for-synth
  -> test_report coverage/hash gate
  -> local knowledge search
  -> MAS-derived SDC
       -> Genus read_sdc validation
  -> JasperGold CDC/RDC
  -> Genus multi-Vt + PLE synthesis
       -> native power report generated but not machine-parsed
  -> Conformal RTL-to-netlist LEC
  -> Innovus integrated synth-mode timing
  -> timing/QoR analysis and up to 6 iterations
  -> manual synth_report aggregation
  -> lesson capture
  -> synth gate
  -> ready-for-pd
```

### 3.3 当前 clean-pass EDA 启动规模

| 顺序 | Skill | Process | Effective timeout ceiling |
| ---: | --- | --- | ---: |
| 1 | `bb-create-sdc` | Genus SDC validation | 180 s |
| 2 | `bb-check-cdc` | JasperGold CDC/RDC | 3600 s |
| 3 | `bb-invoke-genus` | Genus synthesis | 3600 s |
| 4 | `bb-invoke-conformal` | Conformal `lec` | 3600 s |
| 5 | `bb-invoke-tempus --engine innovus` | Innovus synth-mode STA | 3600 s |

`settings.json` 设置 `BB_CAD_TIMEOUT_DEFAULT=3600`。CDC、Conformal 和 Tempus wrappers 都先读取该全局值，因此覆盖代码内较短的默认值。clean-pass configured ceiling 为：

```text
180 + 4 * 3600 = 14580 s = 4 h 03 min
```

若 `max 6 iterations` 表示总共六个 candidate，且每个 candidate 都进行 Genus + LEC + STA：

```text
SDC + CDC + 6 * (Genus + LEC + STA)
= 180 + 3600 + 6 * 10800
= 68580 s
= 19 h 03 min
```

若“6 iterations”被解释为初始 candidate 之外再重试六次，则 ceiling 为 22 h 03 min。当前 agent、schema 和 command 没有统一定义该语义，这是需要修复的 contract ambiguity。

以上不是实际 TAT，也没有包含 knowledge search、LLM 分析、排队、license wait、parser 或人工介入时间。它还没有包含二次审核新增的 power evaluator；在其 engine、activity mode 和 timeout 尚未冻结前，不应把一个未经验证的 `+3600 s` 直接加到 ceiling。

### 3.4 Live server capability

2026-07-11 通过 `ssh Chiplet_Server` 和 `.claude/scripts/cadence_env.sh` 实查：

| 工具 | 当前状态 |
| --- | --- |
| Claude Code | `2.1.195` |
| Genus | `25.12-s067_1`，在 PATH |
| JasperGold | `2026.03 FCS`，在 PATH |
| Conformal `lec` | `25.20-s200`，在 PATH |
| Innovus | `25.12-s079_1`，在 PATH |
| Xcelium `xrun` | `26.03-a081`，在 PATH |
| `joules` wrapper | `/data/eda_tools/z_cadence/bin/joules` 存在，但 `joules -version` 返回 `TOOL: xrun(64) 26.03-a081`；不得据此声明 standalone Joules 已验证 |
| standalone Tempus | 不在 PATH |
| Modus | 不在 PATH |
| IMC | 不在 PATH |

这意味着：

- current synthesis-stage STA 可以走 Innovus integrated timing；
- Genus 当前会写 `power_<stamp>.rpt`，但 `parse_genus.py` 没有输出 dynamic/leakage/internal/switching/total、activity coverage 或 assumption set；
- `joules` basename 只能证明 wrapper 存在，不能证明 Joules RTL Power feature/license/command contract；
- standalone Tempus 只能作为 upgrade path；
- production DFT insertion/ATPG 不能被当前 harness 宣称为可执行；
- 不应因为 Cadence 官网描述 Genus/Modus integration，就推断当前 license 能完成 Modus flow。

### 3.5 当前测试与运行证据

本轮检查得到：

- `designs/*` 中没有完整 `synth_report.json`、Genus/CDC/LEC/STA/power run bundle；
- `runs/*` 中没有完整 synthesis flow manifest；
- shared gate test 为 `14 passed / 3 failed`，失败来自新增 `lesson_captured` 后 RTL、test、PD baseline fixtures 未同步；
- synth-domain gate subset 为 `2 passed`；
- 五个核心 EDA skills 没有专用 renderer/parser fixture tests，power 也没有独立 skill/schema/gate fixture；
- targeted Ruff `F,E9` 检查有 6 个 finding，集中在 `bb-create-sdc` 和 `bb-invoke-genus` 的 unused import/无占位 f-string；
- 这些 lint finding 不等于 EDA 功能失败，但说明当前 baseline 不能称为 clean。

## 4. 当前架构问题清单

### 4.1 P0: Canonical netlist 在 candidate 验证前被覆盖

`bb-invoke-genus` 直接写 `designs/<name>/synth/netlist.v`。当 timing iteration 产生新网表时：

- 旧 LEC/STA report 可能仍存在；
- canonical netlist 已变成新内容；
- 没有 `candidate_id`、`candidate_hash` 或 atomic promotion；
- release agent 只能靠路径和人工判断推测 report 属于哪一版。

结果是 `lec_match=true`、`wns_ns>=0` 和 `netlist.v` 可能来自不同 candidate。该问题必须通过 immutable candidate directory 和 fan-in hash 消除。

### 4.2 P0: Conformal golden file-list contract 不可执行

Agent 明确写 `golden=RTL/file_list`。但 `render_conformal_do.py` 的 `--golden-netlist` 只把一个 path 写入：

```tcl
read_design -golden <format> <golden_netlist>
```

`.f` 会被 `auto_format()` 归为 Verilog，file list 本身会被当作 Verilog source。当前 renderer 没有：

- `--golden-file-list`；
- file list expansion；
- include/define propagation；
- ordered source manifest；
- synthesis guidance 输入。

对多文件 RTL，当前 agent 的 LEC 指令与 renderer contract 不一致，属于 workflow blocker。

### 4.3 P0: STA parser 没有独立证明 setup 和 hold

`parse_sta.py` 将每个 corner 的 `setup_<corner>.rpt` 和 `hold_<corner>.rpt` 依次拼接，再调用一次 `extract_corner_metrics()`。该函数返回找到的第一组 WNS/TNS，通常是 setup report；hold report 没有独立字段和 gate。

因此：

- `timing_met=true` 不能证明 hold clean；
- `corners[].wns_ns` 的 analysis type 不明确；
- `timeDesign -hold` 虽运行，但证据没有进入 machine gate；
- setup/hold parser 回归无法独立测试。

目标 schema 必须按 view/corner/analysis 拆分，而不是用一个 WNS 代表全部 timing。

### 4.4 P0: Final report 依赖 LLM 手工聚合

`parse_genus.py` 输出一个 `partial=true` 的 synth-report-shaped fragment，并填入：

```json
{
  "cdc_clean": false,
  "lec_match": false,
  "iteration_count": 0
}
```

Agent 再从 JasperGold、Conformal 和 STA JSON 手工复制字段到 `synth_report.json`。风险包括：

- 复制错误；
- stale report；
- candidate mismatch；
- 忘记更新 iteration；
- 把 parser failure 当成 false verdict；
- partial fragment 被误当 final artifact。

Final aggregation 必须由 deterministic script 完成，LLM 只做 failure classification 和 design decision。

### 4.5 P0: Power report 存在，但 power evidence 实际缺失

`render_genus_tcl.py` 会执行 `report_power`，`parse_genus.py` 也把 power report 拼入 `all_text`，但结果 JSON 没有解析或输出任何 power metric。当前 `synth_report.schema.json` 同样没有：

- dynamic/internal/switching/leakage/total power 与单位；
- activity source、scope mapping、coverage、duration、workload/profile hash；
- vectorless default toggle/static probability assumptions；
- power-intent/clock-gating state；
- hierarchy/scope 与 excluded blackbox 清单；
- comparable budget ID 和 reconciliation status；
- `unknown/not_evaluated/estimate/activity-driven` evidence grade。

这不是“少显示一个数字”，而是会造成 false PPA claim。项目 `18 W` 是 full-system implementation target，而当前 Genus 只覆盖 ASAP7 logic netlist；3D DRAM storage、TSV/PHY/package 和其他 blackbox 功耗不能被静默当成 0。任何比较必须使用 `synth_scope_power_budget`，并把 excluded budget 与 downstream reconciliation 明确列出。Cadence 官方也把 activity-driven power、Genus-Joules integration、power intent 与 Conformal Low Power 作为独立方法域，而不是无条件可信的单个 `report_power` 数字。[CAD-JOULES] [CAD-GENUS-LP] [CAD-CONFORMAL-LP]

因此 Stage 0 必须新增 power owner 和 schema；`vectorless-estimate` 可以支持早期 tradeoff，但不能满足“activity-driven power closed”。缺失 activity 时应输出 `POWER_ACTIVITY_UNAVAILABLE` 或 `budget_verdict=not_evaluable`，不得输出 `0 mW`、`pass` 或 full-system closure。

### 4.6 P1: Optimization levers 与 skill 参数不一致

Agent 的 timing loop 声称可以：

- `effort=high`；
- add retiming；
- tighten leakage budget；
- restrict SLVT；
- lower effort。

但 `render_genus_tcl.py` 只暴露：

- `--enable-ple`；
- `--effort`。

没有 retiming、clock-gating、Vt allow/deny、leakage budget、hierarchy 或 boundary optimization 参数。更重要的是，Conformal renderer 也没有 retiming guidance/sequence-equivalence setup。当前 retiming 建议不可执行且不可证明，应默认禁用。

### 4.7 P1: PLE policy 没有 machine gate

Agent 将 `ple_enabled==true` 定义为 acceptance criterion，但：

- schema 将 `ple_enabled` 设为 optional/nullable；
- gate 不检查该字段；
- renderer 在 `catch` 中 best-effort 设置；
- prose 把 PLE 失败描述成“网表不会 route”，该因果表述缺乏当前证据。

更准确的表达应为：PLE 是本项目提升 synthesis-to-P&R correlation 的强制 local policy；PLE 失败使该 policy 不满足，但不能泛化为所有 netlist 必然不可路由。[CAD-GENUS] 同时，`BB_PLE_STATUS 0` 只证明对应attribute命令未报错，不证明LEF/physical cells/RC context实际完整，更不等同于Cadence iSpatial或post-route correlation。目标report应记录`physical_context_mode`、LEF/tech set ID、loaded physical-cell count、关键setup warnings和实际engine flow；官方产品级相关性数字不能替代本设计shadow correlation。

### 4.8 P1: Area baseline 与 gate 不一致

Agent 要求 `area < 120% x baseline`，但：

- schema 没有 baseline ID/hash/area；
- gate 只检查 `area_um2 > 0`；
- 没有比较输入是否同 RTL、SDC、library、tool version；
- 首个 credible baseline 尚不存在。

120% 规则目前只是 prose。目标 flow 应使用 profile 中的 absolute budget 或 content-matched baseline，不能用不可比 run 计算 ratio。

### 4.9 P1: “All corners”与 current synth profile 冲突

Agent acceptance 写“all corners”，但 `bb-invoke-tempus` synth mode 默认只有 `tt_0p77v_25c`；gate 只要求 `corners[]` 非空且每项 `timing_met=true`。

正确 contract 应为：

- synthesis gate 必须覆盖 `synthesis_profile.required_analysis_views`；
- current research default 可定义为 TT functional setup/hold；
- PD/signoff 才要求 SS/TT/FF routed views；
- 任何报告必须明确 evidence grade 为 pre-layout estimate，不得使用 final signoff 语义。

### 4.10 P1: Run manifest 不完整且 best-effort

`run_genus.py` 只有在传入 `--design` 和 `--run-tag` 时才写 manifest，并且写失败不会使 run 失败。SDC、CDC、LEC 和 timing 没有同等 manifest spine。

Evidence-driven release 不应把 provenance 当 best-effort。至少 fan-in 所需字段必须 fail-closed：

- flow ID；
- candidate ID/hash；
- tool/version；
- exact command/script hash；
- start/end/exit；
- input/output hashes；
- constraint/library/physical-context revision；
- failure classification。

### 4.11 P1: Iteration ownership 冲突

当前存在三种不同语义：

- Agent：timing max 6，global max 10；
- schema：`iteration_count <= 8`；
- command：failure 时“do NOT auto-retry”。

此外，skill 文档还包含自己的 retry 建议。目标架构必须把以下计数分开：

- `design_iteration_count`：新 candidate；
- `tool_retry_count`：相同输入的 process retry；
- `parser_retry_count`：不重跑 EDA 的 parser retry；
- `setup_revision_count`：修正 tool setup/blackbox/constraints；
- `global_feedback_count`：返回架构/RTL/verification 的跨阶段循环。

只有 coordinator 可以增加 design iteration。

### 4.12 P1: LEC failure routing 过于简单且互相矛盾

Agent 把 NON-EQUIVALENT 直接路由为 `rtl-needs-fix`；Conformal skill 又建议 post-synth mismatch 为 `synth-needs-fix`。实际根因可能是：

- golden file list/defines 错；
- top 或 blackbox policy 错；
- library model/undriven/X policy 错；
- retiming/clock gating guidance 缺失；
- synthesis transform 真正引入 mismatch；
- RTL 本身有 simulation/synthesis semantic issue。

必须先区分 `LEC_SETUP_INVALID`、`LEC_ABORTED`、`LEC_UNMAPPED` 和 `LEC_TRUE_MISMATCH`，再路由 owner。

### 4.13 P1: SDC syntax valid 不等于 constraint complete

`bb-create-sdc` 默认可以执行 syntax-only Genus validation；这不能证明：

- object collection 命中；
- generated clocks 完整；
- mode/corner 全覆盖；
- unconstrained paths 为零；
- false/multicycle paths 合理；
- max transition/cap/fanout 约束完整；
- DFT/test-mode clock/reset 定义完整。

Constraint worker 必须输出 semantic coverage，而不是仅输出 `valid=true`。

### 4.14 P1: CDC/RDC waiver contract 需要硬化

官方 Jasper CDC 支持 constraint validation、custom synchronizer、functional checks 和 waiver validation。[CAD-JASPER-CDC] 当前 skill：

- 把 waiver source 与 heuristic CBB pattern 混合；
- waiver TCL 被 `catch` 包裹，语法错误可能不终止；
- `clean` 只以 parser 的 waived flag 聚合；
- 没有 waiver ID、owner、expiry、evidence 或 tool-side validation status。

目标 worker 不应禁止所有 waiver，但必须禁止未经登记和验证的 waiver。

### 4.15 P1: DFT/JTAG 与 synthesis handoff 断裂

全系统 architecture 已要求 DFT/JTAG，但当前 ready-for-PD package 没有统一要求：

- DFT profile/status；
- scan/test clock/reset/mode contract；
- ICG test enable；
- scan chain/scanDEF；
- DFT DRC；
- ATPG fault coverage；
- JTAG/BSDL/IJTAG/IEEE 1500/1838 collateral；
- test-mode SDC；
- production claim boundary。

服务器没有 Modus，不能补造这些证据。目标架构应把“不支持 production DFT”编码成 machine-readable capability state。

### 4.16 P2: 文档与实现漂移

`bb-invoke-tempus/SKILL.md` 的输入表说 Innovus engine 必须提供 saved `.enc`，但最新 renderer 已支持 synth-mode 从 netlist + LEF + SDC 初始化。该问题不是 runtime blocker，却会误导 coordinator 和后续维护者。

### 4.17 P2: Schema 与 gate 不完全同义

示例：

- schema `cell_count >= 0`，gate 要求 `>0`；
- schema `additionalProperties=true`，无法区分 fragment 与 final report；
- schema `iteration_count <=8`，agent policy 为 6；
- schema 有 `ple_enabled`，gate 不检查；
- schema 没有 required view set、hold、unconstrained path、unmapped cell、blackbox policy 或 DFT status。

Schema、gate、assembler 和 tests 必须作为一个 versioned contract 更新。

### 4.18 P1: Production DFT 不能原地改写 synthesis candidate

当前目标图把 DFT 放在 implementation 与“immutable candidate”之间，这在 `research-functional` 下没有立即问题，但对未来 `production-test` 不成立：scan insertion、compression、test point、OCC 或 MBIST wrapper 都可能生成新的 post-DFT netlist。若 DFT 在 Genus candidate 目录中原地改写：

- pre-DFT candidate hash 与 post-DFT bytes 不再同义；
- LEC、STA、power 可能各自消费不同版本；
- functional 与 test-mode constraints 无法区分；
- 重跑 DFT 会污染已完成的 Genus evidence。

目标模型必须使用 `logic_candidate_id` 和 `release_candidate_id`。Genus 输出一份立即封存的 logic candidate；research DFT 只形成非变换 audit，并令 release candidate 指向同一 bytes；production DFT 则生成带 `parent_logic_candidate_id` 的 immutable child candidate。LEC、STA、power 和 release 一律绑定 release candidate，禁止 in-place mutation。

### 4.19 P1: 单一 profile 字段混合了正交 claim

`research-functional | production-test` 只描述 DFT，却被同时用于 timing views、power 方法、low-power intent 和 release 口径。目标 `profile.json` 应至少拆成：

```yaml
functional_profile: research-functional
timing_profile: synth-tt-setup-hold
power_profile: vectorless-estimate | activity-driven
low_power_profile: clock-gating-only | power-intent
dft_profile: architecture-readiness | production-test
release_claim: ready-for-pd-research | synthesis-ppa-closed
```

当前 gpgpu-chiplets baseline 不实现 power shutoff/retention/isolation，因此 `low_power_profile=clock-gating-only`；不得为了“完整”生成虚假 UPF。Profile axes 只有在各自输入和 evidence 满足时才 pass，不能用 DFT research status替代 power/timing evidence。

### 4.20 P1: Capability detection 不能只做 `command -v`

`joules` wrapper 的 live probe 已证明 basename 存在不等于目标产品可用；PD 侧还存在 `/usr/sbin/pvs` 与 Cadence PVS 同名的典型碰撞。Synthesis preflight 应生成 `capability_manifest.json`，对每个 engine 记录：

- requested capability，而不只是 command name；
- `command -v`、resolved realpath、vendor/version signature；
- supported invocation/profile；
- license/feature smoke 的结果和时间；
- `available | wrapper-only | signature-mismatch | license-unverified | unavailable`；
- probe script/version/hash。

官方产品页只能定义可能能力，不能覆盖 live manifest。Joules、Conformal Low Power、Modus、standalone Tempus 等未通过相应 smoke 前，只能作为 upgrade path。

### 4.21 P1: Tool permission 与文件写边界不是同一件事

Claude Code permission rules按 deny、ask、allow 顺序评估，PreToolUse hook 也不能绕过 deny/ask。[CC-PERMISSIONS] 但仅从 worker tools 中移除 `Write`/`Edit`，并不能阻止它通过 `Bash`、EDA Tcl 或子进程写任意可写路径。目标控制面必须同时满足：

1. coordinator/worker 的 Bash command allowlist；
2. runner 强制 `--run-dir`、拒绝 canonical path 和 `..`/symlink escape；
3. project-level `PreToolUse` 对 Agent/Bash/Write/Edit 做 fail-closed 校验；
4. stable outputs 只由 promotion script 原子写入；
5. negative fixtures 证明 Bash、symlink 和 shell wrapper 不能越过 write scope。

Hook 是策略拦截器，不是 filesystem sandbox，也不是 stage completion truth。

### 4.22 P0: Genus candidate timing 字段存在 1000 倍单位风险

Live PDK检查显示当前 ASAP7 7.5-track NLDM Liberty明确声明`time_unit : "1ps"`。`parse_genus.py`自身注释也写明“Native slack units (ps for ASAP7)”，但随后把regex提取值未经换算写入`wns_ns`、`tns_ns`和`corners[].wns_ns`。

即使最终handoff timing由Innovus worker重算，这个错误仍会污染：

- implementation candidate QoR summary；
- coordinator的strategy feedback和plateau threshold；
- Genus/STA correlation；
- candidate之间的timing regression；
- 任何读取partial fragment的gate或人工审查。

目标parser必须同时保存`raw_value/raw_unit`与规范化`value_ns`，单位来自native report/header或经manifest固定的tool unit query；若无法证明单位则为`TIMING_UNIT_UNKNOWN`，不能靠文件名`wns_ns`猜测。Area和power同样必须记录raw/normalized unit，避免把library area或pW/W误标成`um2/mW`。

## 5. 为什么应拆分，以及为什么不能过度拆分

### 5.1 适合独立 worker 的判断标准

一个阶段满足以下三项以上时，适合成为 worker：

1. 有独立的输入 package；
2. 产出独立、可 schema-validate 的 evidence；
3. 使用独立 tool/license/runtime；
4. 有独立 failure taxonomy；
5. 有明确唯一 owner；
6. 可以在失败后单独重跑；
7. 输出日志足以污染 coordinator context；
8. 可以只返回压缩 summary 和 artifact path。

SDC、CDC、Genus implementation、DFT、LEC、STA、power 和 release 都满足该标准。Power 不是“为一份 report 建 agent”：它拥有 activity/power-intent/scope-budget 输入、Genus/Joules capability、独立 evidence grade 和独立失败语义，并可与 LEC/STA 对 immutable release candidate 并行评价。

### 5.2 不应拆分的边界

以下内容不应成为独立 subagent：

- Genus `read_hdl`、`elaborate`、`syn_gen`、`syn_map`、`syn_opt`；
- 一个 corner 一个 timing agent；
- 一个 report 一个 parser agent；
- license probe agent；
- SHA 计算 agent；
- schema validation agent；
- 每次相同输入 retry 的新 agent。

这些动作应由 deterministic script、一个 implementation/timing worker 或 leaf skill 完成。

### 5.3 拆分的真实收益

拆分不会让 Genus、JasperGold、Conformal 或 Innovus 自身变快。主要收益是：

- 将高容量 logs 与 debug context 隔离在 domain worker；
- candidate generator 与 evaluator 分离；
- 单项 parser/setup failure 不触发整个 flow 重跑；
- 支持 LEC 与 STA 对 immutable candidate 的受控 fan-out；
- coordinator 只持有 state、摘要和 failure routing；
- worker 可以在新的 context 中从 durable artifact 恢复；
- 每种 failure 有唯一 owner；
- DFT 不再被隐含在“synthesis passed”中。
- power 不再被一个未解析的 Genus report 或 full-system `18 W` 数字隐含覆盖。

### 5.4 拆分的成本

- subagent 启动和重新读取 context 有成本；
- fan-in、schema、hooks 和 state machine 增加工程量；
- license/memory 不足时并发反而降低吞吐；
- worker 数量过多会增加维护和 prompt drift；
- Claude Code 版本升级可能改变 nested/background semantics。

因此二次审核推荐八个 domain workers，而不是每个命令、每个 report 或每个 corner 一个 worker。该增加必须在 Stage 2 ablation 中证明价值；若 power worker 最终只做机械字段转发且没有独立 activity/方法/失败域，应合并回 implementation，而不是永久保留。

## 6. 官方资料对目标架构的约束

### 6.1 Claude Code 2.1.195

官方文档说明，每个 custom subagent 有独立 context、system prompt、tools 和 permissions，适合隔离大量 logs 和自包含任务。[CC-SUBAGENTS] 当前服务器版本支持：

| Capability | First documented version | Server 2.1.195 |
| --- | ---: | --- |
| Task renamed to Agent alias | 2.1.63 | supported |
| Nested subagents | 2.1.172 | supported |
| Background depth fixed on resume | 2.1.187 | supported |
| Nested tree panel | 2.1.193 | supported |
| Hyphenated hook matcher exact-match fix | 2.1.195 | supported |
| Depth limit 5 | current fixed rule | supported |
| Background default | 2.1.198 | not available |
| Improved API-error reporting | 2.1.199 | not available |
| Resumed status correction | 2.1.205 | not available |

`v2.1.172` 官方 release 明确加入最多五层 nested subagent，服务器 `2.1.195` 覆盖该能力。[CC-REL-2172] `v2.1.195` 还修复了 hyphenated hook identifier 的 substring match，使本项目这类 agent name 能执行 exact matcher；仍必须用 negative fixture验证实际配置。[CC-REL-21195]

关键限制是：当 `bba-guru-synthesis` 本身作为 subagent 运行时，frontmatter 中 `Agent(worker-a,worker-b)` 的 type list 会被忽略；只写 `Agent` 才能获得 nested ability。[CC-SUBAGENTS] 因此 approved worker list 必须由 `PreToolUse` Agent hook 校验，不能只依靠 frontmatter。目标支持两种启动形态：

- **兼容入口**：`/bba-guru-synthesis` 在主会话派生 depth-1 coordinator，再由 hook限制 depth-2 workers；
- **严格入口**：`claude --agent bba-guru-synthesis` 使 coordinator 成为 main thread，可在 frontmatter 使用 `Agent(exact-worker,...)` 白名单；仍保留 hook 作为 defense in depth。

默认迁移保留 slash command；只有 fixture 证明两种模式产出等价 state/artifacts 后，才把 strict entry 作为推荐无人值守入口。

### 6.2 Context engineering

Anthropic 将 context 视为有限资源，建议把高输出、自包含工作放入 subagent，并只返回压缩结果。[ANTH-CONTEXT] 对 synthesis flow 的直接含义是：

- 原生 Genus/CDC/LEC/STA/power log 不进入 coordinator context；
- worker 返回 stage status、关键指标、failure class、artifact path/hash；
- full evidence 保留在 filesystem；
- coordinator 不重复读取所有 report，只读取 machine summary 和必要 diff。

### 6.3 Long-running harness

Anthropic 的 long-running harness 资料强调 durable progress artifacts、增量工作和跨 context 恢复。[ANTH-LONGRUN] 本项目不能把 Claude transcript 当唯一 state：

- `synthesis_flow_state.json` 是当前状态；
- `events.jsonl` 是 append-only journal；
- 每个 worker report 是事实；
- resume agent 只是性能优化，不是恢复前提；
- 新 coordinator 必须能从 artifacts 重建状态。

### 6.4 Generator/evaluator separation

Anthropic harness design 和本地 ECC pattern 都支持 planner/generator/evaluator 分工以及 structured feedback。[ANTH-HARNESS] 映射到 synthesis：

- implementation worker 是 generator；
- equivalence 和 timing workers 是 independent evaluators；
- coordinator 根据 machine feedback 决定下一 candidate；
- implementation worker 不得直接把自己的 QoR 判为 final pass；
- bounded loop 需要 plateau/duplicate detection。

Anthropic 同时强调应从最简单、可组合结构开始，并通过 ablation 证明新增组件的价值。[ANTH-AGENTS] 所以“八个 worker”是待 shadow-eval 验证的最小 closure-owner 假设，不是按角色数量追求复杂度。

### 6.5 Cadence Genus

Cadence 将 Genus定位为 RTL/physical synthesis 和 PPA optimization，并强调与 Innovus 的 correlation 以及与 Modus 的 DFT integration。[CAD-GENUS] 因此：

- Genus 内部综合阶段应留在一个 implementation worker；
- physical context、Liberty/LEF、SDC 和 tool strategy 必须进入 candidate identity；
- Genus timing 是 synthesis-stage estimate，不替代 routed signoff；
- Modus/DFT 是独立 evidence domain，不能被一条 Genus pass 隐含覆盖。

Genus 官方 Stylus flow把 MMMC、physical synthesis、low-power structures、DFT constraints、Conformal interface和 Unified Metrics放在同一推荐综合方法中。[CAD-GENUS-TRAINING] 这支持“Genus内部数据库阶段不拆分”，但不支持把 CDC、LEC、power、DFT 和 release evidence 都交给同一个 agent。

### 6.6 Jasper CDC/RDC

Jasper CDC 官方能力包括 structural、functional、reconvergence、RDC、constraint validation 和 waiver validation。[CAD-JASPER-CDC] 因此 CDC worker 不能只返回 `clean`：

- 必须区分 CDC 与 RDC；
- 必须记录 clock/reset intent revision；
- 必须记录 synchronizer/protocol classification；
- waiver 必须有 accepted registry 和 validation status；
- stale RTL/SDC 必须 invalidate report。

### 6.7 Conformal equivalence

Conformal EC 是独立 equivalence checking 产品，覆盖 RTL 到后续 netlist，并强调 unmapped/nonequivalent debug。[CAD-CONFORMAL] 因此 equivalence worker 应：

- 与 implementation owner 分离；
- 记录 golden/revised exact hashes；
- 记录 libraries、blackboxes、guidance、constants、X/undriven assumptions；
- 区分 setup invalid、abort、unmapped 和 true mismatch；
- 对 retiming/DFT/clock gating 使用专门验证 profile。

### 6.8 Tempus/Innovus timing

Tempus 官方定位是 STA/MMMC/signoff，并与 Innovus、Quantus 紧密集成。[CAD-TEMPUS] 当前服务器只具备 Innovus integrated timing，因此 timing worker boundary 应保持 engine-independent，但 claim 必须写：

- `engine=innovus-integrated`；
- `stage=pre-layout`；
- required views 来自 profile；
- setup/hold 分开；
- 不使用 standalone Tempus/foundry signoff 语义。

### 6.9 Modus DFT

Cadence Modus覆盖 scan、compression、ATPG、MBIST/LBIST、JTAG、IEEE 1687 和 IEEE 1500，并可与 Genus/Innovus 集成。[CAD-MODUS] 当前服务器没有 `modus`，所以：

- DFT worker 仍有必要，因为 architecture requirement 不能从 flow 中消失；
- current research profile 只能做 DFT intent/readiness/claim audit；
- production profile 必须 fail-closed 为 `DFT_ENGINE_UNAVAILABLE`；
- 不得把 JTAG RTL port 存在描述为 production DFT complete。

Modus 官方资料还明确覆盖 IEEE 1149.1/1149.6、IEEE 1500、IEEE 1687、JTAG/LBIST control 以及 2.5D/3D stacked-die wrapper/test access。[CAD-MODUS] 这进一步要求 DFT report 同时表达 die-level、inter-die 和 test-mode power/clock collateral，而不是只统计 scan chains。

### 6.10 Joules、Genus power 与 Conformal Low Power

Cadence Joules支持 RTL/gate-level activity-driven power，并可消费 VCD/SAIF/TCF/SHM 一类活动输入；Genus low-power flow覆盖 activity annotation、clock gating、dynamic/leakage optimization、CPF/IEEE 1801 以及 Genus-Joules integration。[CAD-JOULES] [CAD-GENUS-LP] Conformal Low Power则独立验证 power intent、low-power cells 和 power-aware equivalence。[CAD-CONFORMAL-LP]

对当前 harness 的约束是：

- `report_power` 无 activity/source mapping 只能标为 vectorless estimate；
- current `joules` wrapper 未通过产品/feature smoke，不能成为默认 engine；
- baseline 没有 power shutoff/retention/isolation，power-intent status 应为 explicit none/clock-gating-only；
- future UPF/CPF 启用后，power worker负责 methodology/evidence，equivalence worker负责 Conformal Low Power verdict；
- synthesis power不替代 Voltus post-route power/EM/IR。

### 6.11 Downstream signoff 边界

Quantus负责寄生提取并与 Tempus/Voltus集成，Voltus负责 full-chip EM/IR/power integrity，Pegasus负责 foundry-deck physical verification，Integrity 3D-IC负责 multi-die/package/thermal/inter-die analysis。[CAD-QUANTUS] [CAD-VOLTUS] [CAD-PEGASUS] [CAD-INTEGRITY]

这些能力用于定义 synthesis handoff字段，不应继续扩张 synthesis worker数量：synthesis release只输出 netlist/SDC、hierarchy、power/activity intent、DFT/test collateral、blackbox models和 provenance；extraction、routed timing、rail、physical verification和 stack closure仍归 PD/3D-IC domain。

### 6.12 Durable execution 与 eval

Anthropic Managed Agents将 session append-only log、harness loop和 sandbox/execution interface解耦；失败的 harness可以从外部事件恢复。[ANTH-MANAGED] 本项目对应为 `events.jsonl + atomic state snapshot + external EDA runner/heartbeat`，而不是让 Claude transcript 或 hook回调承担恢复。

Agent eval应同时检查 outcome、trajectory/tool calls和人工校准；确定性 grader优先用于可机器验证的结果。[ANTH-EVALS] 因此 schema/native report/fan-in是主 grader，LEC/CDC/STA/power是 domain grader，模型自述不能作为 pass。Shadow eval必须比较 monolith、`1+7`（power并回implementation）和`1+8`，而不是只验证新路径能启动。

## 7. 推荐目标架构

### 7.1 总体拓扑

```mermaid
flowchart TD
    C["bba-guru-synthesis coordinator"] --> P["deterministic preflight"]
    P --> K["bba-synth-constraints"]
    K --> X["bba-synth-cdc"]
    X --> I["bba-synth-implementation"]
    I --> LC["immutable logic candidate"]
    LC --> D{"DFT profile"}
    D -->|"architecture-readiness"| DR["DFT audit; same candidate bytes"]
    D -->|"production-test"| DP["DFT insertion/ATPG; immutable child"]
    DR --> E["immutable release candidate"]
    DP --> E
    E --> L["bba-synth-equivalence"]
    E --> T["bba-synth-timing"]
    E --> W["bba-synth-power"]
    L --> J{"candidate fan-in"}
    T --> J
    W --> J
    J -->|"reject with typed feedback"| C
    J -->|"accept"| R["bba-synth-release"]
    R --> G["schema + synth gate"]
    G --> H["ready-for-pd"]
```

### 7.2 为什么是 1 + 8

| Worker | 独立输入 | 独立工具/证据 | 独立 failure owner | 可单独恢复 |
| --- | --- | --- | --- | --- |
| constraints | MAS/RTL/clock-reset/DFT intent | SDC + coverage/lint | architecture/constraint | 是 |
| CDC | RTL + constraint package | Jasper CDC/RDC | RTL/clock-reset | 是 |
| implementation | accepted input vector | Genus candidate/QoR | synthesis | 是 |
| DFT | DFT profile + candidate | readiness 或 Modus evidence | DFT | 是 |
| equivalence | immutable candidate | Conformal report | formal/setup/synthesis | 是 |
| timing | immutable candidate | pre-layout STA | timing/constraint/synthesis | 是 |
| power | candidate + activity/power intent/scope budget | Genus/Joules-method report | power/method/input | 是 |
| release | all accepted domain reports | fan-in/final report/handoff | release/evidence | 是 |

`bba-synth-power` 的独立性来自输入和 claim，而不是另起一次无意义 parser 会话：它必须验证 activity mapping、method、scope budget和 evidence grade。若只需要解析 Genus native report，解析仍由 deterministic script 完成；worker只拥有 methodology选择、typed failure与改进建议。

### 7.3 外部兼容性

以下 external contracts 保持不变：

- 用户入口：`/bba-guru-synthesis <design-or-issue>`；
- upstream label：`ready-for-synth`；
- downstream label：`ready-for-pd`；
- canonical netlist：`designs/<name>/synth/netlist.v`；
- canonical SDF：`designs/<name>/synth/<top>.sdf`；
- canonical SDC：`designs/<name>/constraints/<name>.sdc`；
- final report：`designs/<name>/synth_report.json`；
- handoff：`designs/<name>/.handoff/ready-for-pd.md`。

变化只发生在内部 orchestration、candidate storage、stage reports 和 final aggregation。

## 8. Coordinator 合同

### 8.1 `bba-guru-synthesis` 新职责

Coordinator 只负责：

1. 解析 design/issue；
2. 调用 deterministic preflight；
3. 初始化或恢复 flow state；
4. 按 state machine 生成 approved workers；
5. 接收 worker 的压缩 machine summary；
6. 执行 candidate fan-out/fan-in；
7. 根据 typed feedback 决定下一 candidate strategy；
8. 管理 design iteration/global feedback budget；
9. 调用 release worker；
10. 对不可自动解决的 blocker 执行 `escalate-user`。

Coordinator 不负责决定 native report 中的数字。它只接受 schema-valid stage summary和 deterministic fan-in verdict；任何 worker的自然语言结论与 report冲突时，以 report/manifest/native log为准并标记 `EVIDENCE_CONFLICT`。

### 8.2 Coordinator 禁止事项

Coordinator 不得：

- 直接运行 `genus`、`jaspergold`、`lec`、`innovus` 或 `modus`；
- 直接运行 `joules`、`xrun` 或任何未进入 capability manifest 的 Cadence wrapper；
- 直接写 SDC、TCL、netlist、LEC/STA report；
- 手工复制 JSON 字段生成 final report；
- 修改 frozen GPGPU/DRAM core；
- 自行添加 broad false path、multicycle 或 CDC waiver；
- 在 candidate 未 fan-in 前覆盖 canonical artifacts；
- 根据 prose 判断 stale/fresh；
- 让非 approved worker 参与 synthesis flow。
- 把 `unknown/not_evaluated` 功耗、coverage或signoff项改写为 `0`/`pass`。

### 8.3 Coordinator tools

建议 baseline：

```yaml
tools:
  - Read
  - Bash
  - Agent
  - TaskCreate
  - TaskUpdate
  - TaskList
```

说明：

- `Bash` 只允许 deterministic preflight/state/fan-in/gate scripts；
- 不需要 `Write`/`Edit` domain artifacts；
- `Agent` spawn 必须由 hook 校验 exact worker names；
- workers 全部移除 `Agent`，避免递归扩张；
- 当前 2.1.195 baseline 显式 foreground，不能假设 2.1.198 的 background-default。
- slash-command nested mode使用 project-level Agent hook白名单；`claude --agent` strict mode同时使用 frontmatter `Agent(exact...)` 与 hook；
- Bash脚本本身必须做 resolved-path/write-scope检查，因为 tool allowlist不等于文件系统隔离。

### 8.4 Coordinator 输入摘要

Delegation message 不应复制完整 logs，只包含：

```yaml
flow_id: SYN-<design>-<timestamp>
design_name: <name>
profiles:
  functional: research-functional
  timing: synth-tt-setup-hold
  power: vectorless-estimate | activity-driven
  low_power: clock-gating-only | power-intent
  dft: architecture-readiness | production-test
  release_claim: ready-for-pd-research | synthesis-ppa-closed
state_path: designs/<name>/runs/<run_tag>/synthesis/synthesis_flow_state.json
stage: constraints | cdc | implementation | dft | equivalence | timing | power | release
logic_candidate_id: SYN-LC0001 | null
release_candidate_id: SYN-RC0001 | null
input_manifest_path: <path>
capability_manifest_path: <path>
output_contract_schema: <path>
write_scope: <exact directories>
retry_budget: <typed counters>
```

### 8.5 Worker runtime 与 context policy

所有 workers 采用同一最小运行模板，再由domain contract收窄：

- 初始统一 `model: sonnet`，避免在架构验证阶段混入model差异；后续只凭eval调整；
- `tools`只保留 Read/Grep、必要的Skill和受控Bash；全部移除`Agent`，不允许继续嵌套；
- 预加载最小domain skills；Claude Code会把列出的skill全文注入startup context，因此不得把整个wiki或无关skill全部预载。[CC-SUBAGENTS]
- `maxTurns`按worker fixture实测后冻结；它限制LLM agentic turns，不等于EDA process timeout；
- baseline显式foreground；background worker在可能需要permission prompt时会产生额外失败面；
- 不使用persistent `memory`承载run truth；不使用agent transcript作为stage evidence；
- 初期不启用`isolation: worktree`：大型run artifacts、统一design root、共享PDK和canonical promotion不适合依赖worktree merge；隔离由run-local目录、runner和write policy提供；
- worker最终消息只返回status、typed failure、report path/hash和bounded建议，不复制native log。

如果某worker只需执行确定性parser/schema且无需methodology判断，应由script完成而非启动subagent。这是防止`1+8`继续膨胀的硬规则。

## 9. Worker 详细合同

### 9.1 `bba-synth-constraints`

**职责**：从 MAS、architecture clock/reset intent、RTL top/interface 和 DFT profile 生成并审核 synthesis constraint package。

**输入**：

- `mas/mas.json`；
- `rtl_artifact.json` + exact RTL manifest；
- clock/reset/domain specification；
- target frequency/mode；
- DFT/JTAG/test-mode intent；
- corner/view profile。

对当前 `gpgpu_chiplets`，profile generator必须从MAS固化而不是让worker自行猜测：authoritative functional plan为`CLKPLAN_F0_500`，`clk_sys/clk_gpgpu/clk_mem/clk_hipi`四个500 MHz root是同频异步域；250 MHz sideband单独约束；4 GHz PHY/forwarded-clock只保留blackbox boundary，不进入ASAP7普通标准单元CTS。1/2 GHz evaluated-not-selected选项不得进入baseline SDC/MMMC或被用来改变验收目标。

**调用 skills**：

- `bb-search-knowledge --category synthesis`；
- `bb-search-knowledge --category verification`；
- `bb-create-sdc`；
- future `bb-audit-sdc-coverage`。

**输出**：

- run-local immutable SDC；
- `constraint_package.json`；
- clocks/generated clocks；
- modes/views；
- IO delays；
- exceptions with source requirement；
- unconstrained path count；
- object-match statistics；
- max tran/cap/fanout policy；
- syntax/semantic validation evidence；
- `constraint_revision`。

**Pass 条件**：

- syntax valid；
- required clocks/modes/views 完整；
- 同频异步root仍在clock-group/CDC contract中分离，selected/rejected clock plan无混入；
- zero unexplained unconstrained paths；
- every exception 有 owner/source/rationale；
- no broad wildcard exception；
- test/debug ports 有明确 mode policy；
- input hashes 完整。

**Failure routing**：

| Failure | Owner |
| --- | --- |
| invalid MAS clock/reset/frequency | architecture/MAS |
| renderer/parser bug | constraints skill owner |
| stale RTL/top/interface | RTL owner |
| tool/license/version | environment |
| unreviewed exception | constraint owner/user approval |

**禁止**：直接修 RTL、放松 target、添加无来源 false path。

### 9.2 `bba-synth-cdc`

**职责**：独立执行 JasperGold CDC/RDC signoff-like research check，并产出 machine-readable crossing/waiver evidence。

**输入**：

- exact RTL manifest；
- accepted constraint package；
- MAS clock/reset domains；
- accepted synchronizer/protocol catalog；
- waiver registry。

**输出**：

- `cdc_report.json`；
- `cdc_clean` 与 `rdc_clean`；
- structural/functional/reconvergence counts；
- clock/reset intent hash；
- per-finding type/from/to/signal/rule；
- per-waiver ID/owner/source/validation/expiry；
- tool/version/log/command hashes。

**Pass 条件**：

- tool run valid；
- zero unwaived CDC findings；
- zero unwaived RDC findings；
- all waivers come from accepted registry；
- waiver TCL source/parse successful；
- no stale RTL/constraint input。

**Failure routing**：

- true crossing violation -> `rtl-needs-fix`；
- missing domain/reset intent -> `arch-needs-fix`；
- waiver setup invalid -> CDC worker local setup revision；
- license/version/timeout -> environment blocker；
- parser failure -> parser-only retry，不能重跑/改 RTL 掩盖。

**禁止**：自动创建 broad waiver、修改 SDC、修改 RTL、把 tool failure 编码为 clean。

### 9.3 `bba-synth-implementation`

**职责**：对一个 immutable input vector 生成一个 Genus logic candidate。一次 invocation 只生成一个 candidate，不执行隐藏的六轮循环；candidate 完成后立即封存，DFT不得原地改写。

**输入**：

- exact RTL source set；
- accepted SDC/constraint revision；
- ASAP7 Liberty/LEF/macro models；
- Genus strategy JSON；
- optional UPF/DFT profile；
- previous evaluator feedback；
- frozen-core guardrail。

**输出**：

- `candidates/SYN-LCxxxx/genus/netlist.v`；
- SDF；
- Genus script/log/native reports；
- area/cell/timing QoR，以及带manifest的native power report pointer（power verdict归power worker）；
- unmapped/blackbox/latch/design-rule summary；
- library/Vt set；
- PLE requested/status/evidence；
- synthesis guidance artifact when supported；
- `logic_candidate_report.json`；
- `candidate_build_id`、netlist SHA 和 `decision_trace_id`。

**Strategy schema**：

```yaml
effort: low | medium | high
retiming: disabled | approved
clock_gating: preserve | approved_insert
hierarchy_policy: preserve | selective_ungroup
boundary_optimization: disabled | approved
vt_policy:
  allowed_sets: [SLVT, LVT, RVT]
  dont_use: []
physical_context:
  ple_required: true
  lef_set_hash: <sha256>
target:
  timing_profile: <id>
  area_budget_um2: <number|null>
  synth_scope_power_budget_id: <id|null>
```

只有 renderer/script 实际支持并能被 parser 证明的字段，才允许出现在 strategy schema。Retiming 在 equivalence guidance/SEC capability 验证之前必须保持 disabled。

**Pass 条件**：

- Genus exit valid；
- netlist exists，cell_count > 0；
- no unexplained unmapped cells/blackboxes/latches；
- required libraries/Vt set loaded；
- local PLE policy satisfied；
- reports parseable；
- logic candidate directory immutable after completion。

**Failure routing**：

- syntax/elaboration/unresolved module -> RTL/filelist owner；
- wrapper QoR miss -> coordinator new candidate；
- frozen core critical path requiring architecture change -> `arch-needs-fix`/user decision；
- library/LEF/macro model mismatch -> PDK/library owner；
- license/version/timeout -> environment；
- parser failure -> parser-only retry。

**禁止**：写 canonical netlist、决定 final pass、直接放松 SDC、修改 frozen core、把 full-system `18 W` 直接当作 Genus standard-cell scope budget。

### 9.4 `bba-synth-dft`

**职责**：按 DFT profile 处理 DFT/JTAG/test-access evidence，不允许“不运行 Modus但标记 DFT clean”，也不允许原地改写 logic candidate。

#### Architecture-readiness DFT profile

当前服务器默认只能执行：

- DFT spec presence/consistency audit；
- JTAG/TAP/test-mode RTL reachability audit；
- scan enable/test clock/reset/ICG bypass intent audit；
- memory/DRAM blackbox test-boundary audit；
- IEEE 1838 die/stack access planning status；
- production capability gap declaration。

输出：

```yaml
mode: architecture-readiness
insertion_status: not_executed
atpg_status: not_executed
engine_status: MODUS_NOT_ON_PATH
architecture_intent_complete: true | false
jtag_reachability_reviewed: true | false
manufacturing_test_claim: prohibited
evidence_grade: architecture-only
logic_candidate_id: SYN-LC0001
release_candidate_id: SYN-RC0001
netlist_transform: none
```

#### Production-test profile

未来具备 Modus binary/license/skills 后，worker 才能输出：

- post-DFT netlist；
- DFT DRC；
- scan chains/scanDEF/protocol；
- compression/OCC/test points；
- MBIST/LBIST/JTAG/IJTAG/IEEE 1500 collateral；
- ATPG fault classes/coverage/pattern manifest；
- test-mode SDC；
- power-aware shift/capture assumptions；
- post-DFT LEC input package。

Production worker 必须输出新的 immutable `SYN-RCxxxx` child，并记录 `parent_logic_candidate_id`、DFT strategy/tool/profile/hash；pre-DFT `SYN-LCxxxx` 保持只读。Research profile 也创建 release-candidate manifest，但其 netlist SHA 与 logic candidate 相同、`netlist_transform=none`。

当前 production profile 的正确结果是 fail-closed `DFT_ENGINE_UNAVAILABLE`。

**禁止**：把 architecture-only evidence 提升为 production DFT pass；修改核心功能参数；在没有工具 evidence 时生成虚假 coverage。

### 9.5 `bba-synth-equivalence`

**职责**：作为 implementation 的独立 evaluator，证明 exact golden RTL 与 exact revised candidate 在规定 assumptions 下等价。

**输入**：

- ordered golden RTL file manifest；
- defines/includes/top；
- revised release-candidate netlist；
- libraries/macro models；
- blackbox policy；
- synthesis/DFT guidance；
- retiming/clock-gating/test-mode profile；
- release candidate/build/netlist hashes。

**输出**：

- Conformal script/log/native reports；
- `equivalence_report.json`；
- exact golden/revised hashes；
- setup profile hash；
- equivalent/non-equivalent/unmapped/aborted counts；
- discrepancy cones；
- `match` 和 typed failure class。

**Failure classes**：

| Class | 语义 | Route |
| --- | --- | --- |
| `LEC_SETUP_INVALID` | source/define/top/library/blackbox/guidance 错 | equivalence worker local fix |
| `LEC_UNMAPPED` | compare points 未映射 | setup/synthesis joint triage |
| `LEC_ABORTED` | proof incomplete | proof strategy/environment |
| `LEC_TRUE_MISMATCH` | valid setup 下存在真 mismatch | implementation/RTL joint triage |
| `LEC_LICENSE_FAILED` | environment | escalate-user |
| `LEC_TIMEOUT` | resource/proof complexity | no blind same-input retry |

**Pass 条件**：valid setup、zero non-equivalent、zero unmatched、zero aborted、hashes match release candidate。Power-intent profile启用时，普通 EC verdict不能替代 Conformal Low Power verdict。

**禁止**：修改 golden/revised、添加无依据 don't-care、替 implementation worker解释为“肯定是 RTL bug”。

### 9.6 `bba-synth-timing`

**职责**：对 immutable candidate 执行 synthesis-stage STA，并给 coordinator 结构化 timing feedback。

**输入**：

- release candidate netlist/hash；
- accepted constraint revision；
- exact Liberty/LEF/RC approximation；
- required analysis views；
- engine profile；
- stage claim profile。

**输出**：

- `timing_report.json`；
- per mode/corner setup WNS/TNS；
- per mode/corner hold WNS/TNS；
- violating endpoint/path-group summary；
- unconstrained/disabled path counts；
- max transition/cap/fanout violations；
- clock/exception coverage；
- engine/version/model/evidence grade；
- candidate/constraint hashes。

推荐 view schema：

```yaml
views:
  - mode: functional
    corner: tt_0p77v_25c
    setup:
      wns_ns: 0.0
      tns_ns: 0.0
      violating_paths: 0
      parse_ok: true
    hold:
      wns_ns: 0.0
      tns_ns: 0.0
      violating_paths: 0
      parse_ok: true
```

**Feedback classes**：

- `TIMING_SETUP_MISS`；
- `TIMING_HOLD_MISS`；
- `TIMING_CONSTRAINT_INCOMPLETE`；
- `TIMING_DESIGN_RULE_MISS`；
- `TIMING_VIEW_MISSING`；
- `TIMING_PARSE_FAILED`；
- `TIMING_ENGINE_FAILED`。

**Pass 条件**：profile-required views 全部存在，setup/hold 分别 parseable and met，no unexplained unconstrained paths；functional/test views按 DFT profile分别声明，不能用 functional setup/hold替代 scan shift/capture constraints。

**禁止**：修改 SDC/netlist；把 pre-layout timing 描述为 routed signoff；用 missing hold report 构造 0 slack。

### 9.7 `bba-synth-power`

**职责**：作为 implementation 的独立 evaluator，对 exact release candidate 在明确 activity、power intent、clock/frequency、library、scope budget 下形成 synthesis-stage power evidence。它不负责 PDN、EM/IR 或 post-route signoff。

**输入**：

- release candidate netlist/build/netlist hashes；
- accepted clocks、frequency、mode 和 constraint revision；
- exact Liberty set 与 operating condition；
- `activity_set.json`：VCD/SAIF/TCF/SHM或explicit vectorless assumptions；记录producer simulator/path/version、source RTL/netlist hash、test/workload ID、scope、time window和file hash；
- `power_intent_set.json`：当前 baseline 为 `clock-gating-only/no-power-shutoff`；
- `synth_scope_power_budget.json`：included hierarchy、excluded DRAM/PHY/package、block budgets 和 full-system reconciliation link；
- capability manifest 与 selected engine/method。

**执行模式**：

| Power profile | 最低输入 | 可用结论 | 不允许的结论 |
| --- | --- | --- | --- |
| `vectorless-estimate` | explicit toggle/static probability、clock activity、scope budget | early relative tradeoff、estimate、unknown margin | activity-driven closure、full-system `18 W` pass |
| `activity-driven` | activity file + scope/time-window mapping + coverage threshold | synthesis-scope dynamic/leakage/total budget verdict | Voltus post-route/EM/IR signoff |
| `power-intent` extension | UPF/CPF + Conformal LP capability | power-intent quality 与 power-aware equivalence input | baseline 未实现 power shutoff 时虚构 UPF |

Engine selection由 capability manifest决定：baseline可用经过fixture验证的 Genus power flow；Joules只有在 vendor/feature/license/command smoke通过后才可选。`joules -version` 当前返回 Xcelium signature，因此本轮状态是 `wrapper-only/unverified`。

为避免重复消耗Genus license，power worker支持两种execution mode：

- `consume-native-evidence`：仅当research DFT未改变netlist、implementation已按同一activity/constraint/library/scope生成native power report且manifest完全匹配时，独立解析和评价该report，不重启EDA；
- `standalone-replay`：release candidate被DFT改变，或activity/method变化时，调用经过capability/fixture验证的gate-level power engine重新分析。

若post-DFT release candidate需要power但没有可执行replay engine，production profile必须返回`POWER_ENGINE_UNAVAILABLE`，不能复用pre-DFT report。

**输出 `synth_power_report.json`**：

```yaml
method: vectorless | activity-driven
execution_mode: consume-native-evidence | standalone-replay
engine: genus | joules
engine_capability_status: available | wrapper-only | license-unverified | unavailable
release_candidate_id: SYN-RC0001
candidate_netlist_sha256: <sha256>
constraint_set_id: <id>
library_set_id: <id>
power_intent_set_id: <id>
activity_set_id: <id|null>
activity:
  format: VCD | SAIF | TCF | SHM | vectorless
  workload_id: <id|null>
  scope_mapping_ok: true | false | null
  coverage_pct: <number|null>
  window: <time-range|null>
power_mw:
  internal: <number|null>
  switching: <number|null>
  leakage: <number|null>
  total: <number|null>
scope_budget:
  budget_id: <id>
  included_hierarchy: []
  excluded_blackboxes: []
  limit_mw: <number|null>
budget_verdict: pass | fail | advisory | not_evaluable
evidence_grade: vectorless-estimate | activity-driven-synthesis
```

**Pass/acceptance 语义**：

- stage execution `status=pass` 只表示 selected methodology执行有效，不自动表示 budget closed；
- `ready-for-pd-research` 可接受有效 vectorless estimate，但 final report必须写 `power_closed=false` 和 full-system reconciliation pending；
- `synthesis-ppa-closed` 必须要求 activity-driven、mapping/coverage达 profile阈值、scope budget comparable且 total不为 null；
- unknown/unparsed/missing activity保持 null/not_evaluable，绝不编码为 0；
- production DFT profile还需独立 shift/capture activity/power evidence，functional waveform不能代替。

**Failure classes**：`POWER_ACTIVITY_MISSING`、`POWER_ACTIVITY_MAPPING_FAILED`、`POWER_COVERAGE_INSUFFICIENT`、`POWER_REPORT_PARSE_FAILED`、`POWER_SCOPE_INCOMPARABLE`、`POWER_BUDGET_MISS`、`POWER_INTENT_INVALID`、`POWER_ENGINE_UNAVAILABLE`、`POWER_LICENSE_FAILED`。

**禁止**：修改 netlist/SDC/activity；把 DRAM/PHY/package黑箱当作零功耗；将 Genus/Joules estimate描述为 Voltus signoff；通过降低 activity assumption来“修复”budget miss。

### 9.8 `bba-synth-release`

**职责**：只做 deterministic fan-in、promotion、schema/gate、lesson 和 handoff，不生成或修复 candidate。

**输入**：

- accepted candidate report；
- constraint package；
- CDC/RDC report；
- DFT report；
- equivalence report；
- timing report；
- power report；
- orthogonal profiles；
- flow state/event journal。

**主要动作**：

1. 调用 fan-in validator；
2. 验证 logic/release candidate、constraint/RTL/library/activity/power-intent/scope-budget hashes；
3. 生成 `synth_fanin.json`；
4. 原子复制/链接 accepted candidate 为 canonical `synth/netlist.v`；
5. 运行 deterministic `assemble_synth_report.py`；
6. schema validation；
7. `bb-gate synth`；
8. capture/decline lesson；
9. 生成 `ready-for-pd.md` 和 issue。

**Pass 条件**：

- all profile-required domains pass；
- no stale/mixed candidate；
- profile-specific DFT/STA/power requirements met；
- canonical outputs 的 hashes 与 final report 一致；
- schema/gate pass；
- handoff claim boundary 完整。

**禁止**：修改 candidate、忽略 failed domain、人工覆盖 gate、在 promotion 后继续修改 accepted candidate。

## 10. Artifact 与目录架构

### 10.1 稳定外部目录

保留：

```text
designs/<name>/
├── constraints/<name>.sdc
├── cdc/cdc_report.json
├── synth/
│   ├── netlist.v
│   ├── <top>.sdf
│   ├── power_report.json
│   └── quality_gate_<stamp>.json
├── lec/lec_report.txt
├── synth_report.json
└── .handoff/ready-for-pd.md
```

这些是 downstream 和用户可见的 canonical outputs，只能由 release worker promotion。

### 10.2 Run-local immutable 目录

```text
designs/<name>/runs/<run_tag>/synthesis/
├── synthesis_flow_state.json
├── events.jsonl
├── input_manifest.json
├── capability_manifest.json
├── profile.json
├── activity_sets/
├── power_intent_sets/
├── scope_budgets/
├── constraints/
│   ├── constraint_package.json
│   ├── <name>.sdc
│   ├── validate.tcl
│   └── reports/
├── cdc/
│   ├── cdc_report.json
│   ├── cdc.tcl
│   └── reports/
├── candidates/
│   ├── logic/
│   │   ├── SYN-LC0001/
│   │   │   ├── logic_candidate_manifest.json
│   │   │   ├── strategy.json
│   │   │   └── genus/
│   │   │       ├── netlist.v
│   │   │       ├── <top>.sdf
│   │   │       ├── script.tcl
│   │   │       ├── run.log
│   │   │       └── reports/
│   │   └── SYN-LC0002/
│   └── release/
│       └── SYN-RC0001/
│           ├── release_candidate_manifest.json
│           ├── dft/dft_report.json
│           ├── lec/equivalence_report.json
│           ├── timing/timing_report.json
│           ├── power/synth_power_report.json
│           └── candidate_fanin.json
└── release/
    ├── synth_fanin.json
    ├── synth_report.candidate.json
    ├── promotion_manifest.json
    └── ready-for-pd.candidate.md
```

### 10.3 Common artifact envelope

每个 worker report 应包含：

```yaml
schema_version: "1.0"
flow_id: SYN-<design>-<timestamp>
run_tag: <run_tag>
design_name: <name>
stage: constraints | cdc | implementation | dft | equivalence | timing | power | release
status: pass | fail | blocked | partial
evidence_grade: architecture-only | vectorless-estimate | activity-driven-synthesis | tool-executed | research-qualified | production-qualified
logic_candidate_id: SYN-LC0001 | null
release_candidate_id: SYN-RC0001 | null
candidate_build_id: <sha256|null>
candidate_netlist_sha256: <sha256|null>
constraint_revision: <sha256|null>
provenance:
  rtl_set_id: <id|null>
  constraint_set_id: <id|null>
  library_set_id: <id|null>
  physical_context_set_id: <id|null>
  power_intent_set_id: <id|null>
  activity_set_id: <id|null>
  dft_set_id: <id|null>
tool:
  name: genus | jaspergold | lec | innovus | joules | modus | deterministic
  version: <string>
started_at: <iso8601>
ended_at: <iso8601>
inputs:
  - path: <path>
    sha256: <sha256>
outputs:
  - path: <path>
    sha256: <sha256>
failure:
  class: <typed-class|null>
  code: <tool-code|null>
  retryable: false
  owner: <owner|null>
warnings: []
```

### 10.4 Candidate、decision 与 evidence identity

一个泛化的 `candidate_hash` 不足以同时承担 build cache、artifact identity 和决策审计。目标拆成：

- `candidate_build_id`：只覆盖会影响 logic candidate bytes/semantics 的输入；
- `candidate_netlist_sha256`：exact netlist bytes；
- `release_candidate_id`/SHA：DFT transform 后 evaluator 实际消费的 bytes；
- `decision_trace_id`：previous feedback、coordinator reason、model/agent invocation 等不一定改变 bytes 的决策 provenance；
- `*_set_id`：constraint/library/physical/activity/power-intent/DFT 等跨文件 dependency identity。

`candidate_build_id` 至少覆盖：

- ordered RTL files、defines、includes、top、parameters；
- MAS/test/RTL artifact revisions；
- SDC/constraint revision；
- Liberty/LEF/macro model set；
- PDK/tool version；
- Genus strategy；
- UPF/low-power implementation inputs；
- blackbox policy；
- output-affecting Genus options。

Previous evaluator feedback本身不进入 build ID；它只有在产生 strategy/input diff时才通过该diff改变 build ID，否则 duplicate detection 应识别为同一 candidate。仅 netlist SHA 不能完整描述产生条件，只有 build ID也不能证明 evaluator消费了同一 bytes；fan-in必须同时检查 build ID、release netlist SHA和各 dependency set ID。

## 11. State machine 与 fan-in

### 11.1 主状态机

```mermaid
stateDiagram-v2
    [*] --> INIT
    INIT --> PREFLIGHT_OK
    PREFLIGHT_OK --> CONSTRAINTS_READY
    CONSTRAINTS_READY --> CDC_CLEAN
    CDC_CLEAN --> CANDIDATE_RUNNING
    CANDIDATE_RUNNING --> CANDIDATE_READY
    CANDIDATE_READY --> RELEASE_CANDIDATE_READY: DFT audit/derived child
    RELEASE_CANDIDATE_READY --> EVALUATION_RUNNING
    EVALUATION_RUNNING --> CANDIDATE_REJECTED: LEC, STA or power hard gate fail
    CANDIDATE_REJECTED --> CANDIDATE_RUNNING: budget and progress remain
    CANDIDATE_REJECTED --> ESCALATED: exhausted or plateau
    EVALUATION_RUNNING --> CANDIDATE_ACCEPTED: fan-in pass
    CANDIDATE_ACCEPTED --> RELEASE_READY
    RELEASE_READY --> GATE_PASSED
    GATE_PASSED --> READY_FOR_PD
    ESCALATED --> [*]
    READY_FOR_PD --> [*]
```

### 11.2 `synthesis_flow_state.json`

```json
{
  "schema_version": "1.0",
  "flow_id": "SYN-gpgpu_chiplets-20260711T120000",
  "run_tag": "20260711-120000-synthesis",
  "profiles": {
    "functional": "research-functional",
    "timing": "synth-tt-setup-hold",
    "power": "vectorless-estimate",
    "low_power": "clock-gating-only",
    "dft": "architecture-readiness",
    "release_claim": "ready-for-pd-research"
  },
  "status": "EVALUATION_RUNNING",
  "constraint_revision": "...",
  "active_logic_candidate_id": "SYN-LC0002",
  "active_release_candidate_id": "SYN-RC0002",
  "accepted_release_candidate_id": null,
  "design_iteration_count": 2,
  "design_iteration_limit": 6,
  "global_feedback_count": 0,
  "tool_retries": {
    "constraints": 0,
    "cdc": 0,
    "implementation": 0,
    "dft": 0,
    "equivalence": 0,
    "timing": 0,
    "power": 0
  },
  "stages": {
    "constraints": {"status": "pass", "report": "..."},
    "cdc": {"status": "pass", "report": "..."},
    "implementation": {"status": "pass", "report": "..."},
    "dft": {"status": "pass", "report": "..."},
    "equivalence": {"status": "running", "report": null},
    "timing": {"status": "running", "report": null},
    "power": {"status": "running", "report": null},
    "release": {"status": "pending", "report": null}
  },
  "event_journal": "events.jsonl"
}
```

### 11.3 Event journal、atomic snapshot 与 reconciliation

`events.jsonl` 是 append-only audit log，每次合法 transition 至少记录 `seq`、`previous_event_sha256`、flow/stage/candidate、event、artifact path/hash、actor、time 和 reason code。`synthesis_flow_state.json` 是便于读取的 atomic snapshot，不应由 agent直接编辑：

1. state writer在锁内读取当前 snapshot和journal tail；
2. 校验 expected state/version，拒绝 lost update；
3. 先追加并 `fsync` event，再以 temp + rename 更新 snapshot；
4. crash后由 journal + accepted stage manifests重建；
5. reconciliation scan发现“artifact存在但无accepted event”时只标记 orphan，不自动接纳；
6. hook不得直接写 journal/state，避免并发回调成为第二个 state owner。

这与 long-running harness 的 durable progress artifact 和 Managed Agents 的 append-only session原则一致。[ANTH-LONGRUN] [ANTH-MANAGED]

### 11.4 Invalidation rules

| Changed input | Invalidate |
| --- | --- |
| MAS/clock/reset/target | constraints、CDC、all candidates、release |
| RTL file/hash/define/top | CDC、all candidates、DFT、LEC、STA、release |
| SDC/constraint revision | candidates、DFT、LEC setup、STA、power、release |
| Liberty/LEF/macro model | candidate、LEC setup、STA、power、release |
| Genus strategy | current/new candidate and downstream evaluations |
| DFT profile/output netlist | release candidate、LEC、STA、power、release |
| Blackbox/guidance policy | LEC only, unless candidate semantics change |
| Required view profile | STA and release |
| Activity set/workload/window/mapping | power and release power claim |
| Power intent/clock-gating profile | candidate when implementation changes；power、Conformal LP、release |
| Scope budget/excluded blackboxes | power verdict and final PPA reconciliation |
| Final accepted candidate | canonical promotion and PD downstream |

### 11.5 Final fan-in predicates

Release 仅在以下全部成立时允许：

1. `constraints.status == pass`；
2. `cdc.status == pass`，CDC/RDC 各自 clean；
3. logic candidate valid且 immutable；
4. DFT status满足 selected profile，release candidate与parent/transform provenance有效；
5. LEC golden/revised hashes指向当前 release candidate；
6. timing candidate/constraint hashes指向当前 release candidate；
7. required setup/hold views 全部存在且 pass；
8. power report指向同一 release candidate、constraint/library/power-intent/activity/scope sets，并满足 selected power/release profile；
9. candidate、LEC、STA、power、DFT reports没有不被profile允许的 `partial`/`blocked`/`not_evaluable`；
10. input/output manifests完整；
11. no newer candidate or stale marker；
12. canonical promotion后 hash与 accepted release candidate一致；
13. final schema/gate/lesson checks pass。

## 12. Failure taxonomy 与唯一升级路径

### 12.1 Failure classes

| Category | Examples | Design evidence? | Retry policy |
| --- | --- | --- | --- |
| `INPUT` | missing/stale/schema/hash mismatch | 否 | fix input, no candidate count |
| `CONSTRAINT` | missing clock/view, broad exception, unconstrained path | 可能 | constraints owner |
| `CDC_RDC` | true crossing/reset violation | 是 | RTL/architecture feedback |
| `SYNTH_SETUP` | filelist/lib/LEF/top/UPF setup | 否 | implementation setup revision |
| `SYNTH_QOR` | candidate area/timing/design-rule miss | 是 | new candidate |
| `DFT` | intent incomplete, engine unavailable, DFT DRC/ATPG fail | 视 profile | DFT owner |
| `LEC_SETUP` | blackbox/guidance/define/top/unmapped setup | 否 | equivalence setup revision |
| `LEC_MISMATCH` | valid setup true mismatch | 是 | synthesis/RTL joint triage |
| `TIMING` | setup/hold/DRV/view/constraint miss | 是或 constraint | typed routing |
| `POWER_METHOD` | activity missing/mapping/coverage/report parse/scope incomparable | 否或输入 | power/input owner |
| `POWER_QOR` | comparable synthesis-scope budget miss | 是 | new candidate or architecture decision |
| `TOOL_ENV` | binary/version/license/timeout | 否 | environment/user |
| `PARSER` | report missing/unparseable | 否 | parser-only retry |
| `EVIDENCE` | candidate/hash/fan-in mismatch | 否 | release blocked |
| `POLICY` | frozen-core/claim/profile violation | 否 | user/architecture decision |

### 12.2 Routing matrix

| Finding | Immediate owner | Next action |
| --- | --- | --- |
| MAS/SDC lacks clock/reset/mode | constraints | `arch-needs-fix` |
| CDC/RDC true violation | CDC | `rtl-needs-fix` with crossing evidence |
| Genus unresolved RTL/module | implementation | `rtl-needs-fix` |
| Genus wrapper QoR miss | coordinator | next bounded candidate |
| Frozen core must change to meet target | coordinator | architecture/user decision |
| LEC setup invalid | equivalence | one setup revision, no design iteration |
| LEC true mismatch | equivalence + implementation | classify transform/source issue |
| STA unconstrained/missing view | timing -> constraints | new constraint revision invalidates candidates |
| STA setup miss | timing -> implementation | new candidate strategy |
| STA hold miss | timing -> implementation/constraint | typed feedback, no generic “effort high” |
| Power activity/mapping/coverage缺失 | power -> verification/workload | 补活动证据，不修改 RTL 伪装收敛 |
| Comparable synthesis-scope power miss | power -> coordinator | bounded candidate strategy；若需改 frozen core/target则用户决策 |
| Full-system budget无法与blackbox scope对齐 | power/release | `not_evaluable` claim gap，交由 architecture/PD reconciliation |
| Modus unavailable in research profile | DFT | record architecture-only limitation |
| Modus unavailable in production profile | DFT | block/escalate-user |
| license/version/timeout | stage worker | environment blocker, no RTL edit |
| parser failure | stage worker | parser-only retry |
| fan-in mismatch | release | block promotion, reconstruct state |

### 12.3 唯一升级原则

同一 failure class 在同一 state 下只能有一个 owner。Coordinator 不得同时开 `rtl-needs-fix`、`synth-needs-fix` 和 `escalate-user`，否则会形成并行冲突修复。

## 13. Iteration、重试与并发策略

### 13.1 Design iteration 与 tool retry 分离

| Counter | 何时增加 | 是否消耗六轮 candidate budget |
| --- | --- | --- |
| design iteration | Genus strategy/input transform 产生新 candidate | 是 |
| tool retry | 相同 script/input 重启 process | 否 |
| parser retry | 对现有 report 重跑 parser | 否 |
| setup revision | 修正 filelist/blackbox/guidance/tool setup | 否，除非 netlist改变 |
| constraint revision | SDC semantic change | 是，并 invalidate all candidates |
| global feedback | 返回架构/RTL/verification | 使用 global budget |

### 13.2 推荐 limits

| Loop | Baseline limit | 说明 |
| --- | ---: | --- |
| design candidates | 6 total | 明确定义为总 candidate 数，不是 1+6。 |
| identical process retry | 0 default | license/timeout 不盲重跑；未来 scheduler 可配置 backoff。 |
| parser retry | 1 | 不启动 EDA。 |
| LEC setup revision | 1 | 仅 filelist/blackbox/guidance；不能加 broad don't-care。 |
| power activity mapping revision | 1 | 只修 scope/name mapping；不能改变 workload/toggle assumption来追求 pass。 |
| SDC renderer/syntax retry | 1 | 必须保持 MAS provenance。 |
| global feedback | 10 | 与现有 policy 对齐。 |

### 13.3 Plateau 与 duplicate detection

Coordinator 应在以下情况提前停止：

- 新 candidate hash 与历史 candidate 相同；
- strategy diff 为空；
- 连续两个 candidate 的关键 QoR 无 profile-defined 最小改善；
- WNS 改善但 area/power 超 budget 且无可接受 tradeoff；
- 同一 true LEC mismatch 重复出现；
- 需要改变 frozen core 或目标频率；
- 只剩未实现的 lever。

Plateau threshold 必须来自 profile，不应硬编码成未经基线验证的常数。

### 13.4 并发策略

Baseline：

- constraints -> CDC -> implementation 串行；
- DFT 在 logic candidate 封存后派生 release candidate；
- LEC、STA 与 power 在 release candidate immutable 后具备逻辑并行条件；
- 当前 2.1.195 和未量化 license/memory baseline 下先显式 foreground 串行；
- shadow evaluation 证明稳定后，才允许 LEC + STA + power 的受控 background fan-out；
- 同一时间只允许一个 Genus implementation candidate；
- release 永远在 fan-in 后串行。

并行前必须记录 CPU、memory、license wait、runtime 和 failure rate。官网的 distributed/parallel能力不等于本服务器可直接并发。Power若复用 Genus license或实际 wrapper落到 Xcelium，还必须按 capability/license class与 implementation/verification互斥或限流。

### 13.5 External runner、lease 与 heartbeat

长时间 EDA process不应由 subagent自然语言上下文直接“持有”。每次 tool run通过 deterministic runner创建：

```yaml
job_id: SYNJOB-...
command_digest: <sha256>
stage: implementation | cdc | dft | equivalence | timing | power
resource_class: genus | jasper | conformal | innovus | joules-or-xcelium
lease_id: <id>
lease_expires_at: <time>
status: queued | running | completed | failed | lost
heartbeat_path: <path>
native_log_path: <path>
result_manifest_path: <path|null>
```

Baseline使用每个 resource class的保守 semaphore，至少 `genus=1`，其余在 license telemetry前也默认1。Runner把完整stdout/stderr写入run bundle，只更新小型 heartbeat和最终manifest；worker读取错误附近的bounded log slice，不把小时级日志灌入context。Coordinator crash后按 `command_digest + accepted result manifest` 判断是否复用结果；PID或agent resume本身都不是完成证据。Expired lease只允许reconcile/kill-or-adopt policy，不允许无条件启动第二份相同 EDA job。

## 14. Skills、Schemas、Gates、Hooks 与 Scripts 重构

Leaf tool应少而职责清晰，输入输出使用严格数据模型，并把高容量日志压缩为查询/摘要接口；过多重叠工具会增加agent选择错误和context成本。[ANTH-TOOLS] 因此下列变更优先扩展现有domain skill contract，只有power、DFT等真正新增能力域才增加新skill。

### 14.1 `bb-create-sdc`

需要：

- 区分 syntax-only 与 Liberty/design-aware validation；
- 输出 required clock/mode/view coverage；
- 输出 object match counts；
- 输出 unconstrained path/exception coverage；
- 移除“First Run Acceptable: Relaxed constraints”这类可能被误读为默认放松 policy 的生成文字；
- 写 common envelope + mandatory manifest；
- unit tests 覆盖 zero clock、stale port、generated clock、broad wildcard、invalid exception。

### 14.2 `bb-check-cdc`

需要：

- separate CDC/RDC verdict；
- waiver registry schema；
- tool-side waiver parse/validation fail-closed；
- custom synchronizer/protocol IDs；
- input constraint/RTL hashes；
- common envelope/manifest；
- fixtures 覆盖 clean、true violation、waived validated、waiver syntax error、parser format drift。

### 14.3 `bb-invoke-genus`

需要：

- `--candidate-dir`，禁止直接写 canonical；
- strategy schema 与 renderer 参数一致；
- library/Vt/PLE/unmapped/blackbox/design-rule evidence；
- report/library units显式采集并归一化；ASAP7 `1ps` slack转换到ns，unknown unit fail-closed；
- native power report、activity/power-method inputs和manifest；最终parse/verdict归`bb-analyze-synth-power`；
- guidance artifact contract；
- no `partial synth_report`，改为 `candidate_report` schema；
- manifest 从 optional best-effort 改为 required；
- retiming 默认 disabled，直到 equivalence capability 验证；
- parser/renderer fixtures。

### 14.4 `bb-invoke-conformal`

需要：

- `--golden-file-list` 与 ordered source expansion；
- defines/includes/top/library inputs；
- guidance/retiming/DFT profiles；
- golden/revised hash manifest；
- setup validity、unmapped、aborted、nonequivalent 分离；
- no silent broad blackbox；
- common envelope/manifest；
- fixtures 覆盖 multi-file RTL、blackbox、unmapped、abort、true mismatch、license/timeout。

### 14.5 `bb-invoke-tempus`

需要：

- 修正 SKILL.md 中 synth-mode input contract；
- setup/hold report 独立解析；
- mode/corner/view schema；
- required view coverage；
- unconstrained/design-rule/clock coverage；
- explicit `engine=innovus-integrated` 与 evidence grade；
- common envelope/manifest；
- fixtures 覆盖 setup pass/hold fail、hold pass/setup fail、missing report、zero slack、multiple views。

### 14.6 新增 DFT skill contract

当前先新增 capability/readiness skill，不伪造 Modus commands：

- `bb-audit-dft-readiness`；
- `dft_profile.schema.json`；
- `dft_report.schema.json`；
- current server capability probe；
- JTAG/scan/test-mode/ICG/clock/reset/memory/IEEE 1838 checklist；
- production profile 返回 typed blocker。

未来实际安装并验证 Modus 后，再新增独立 `bb-invoke-modus`，不能提前写未经 live help/受限官方文档验证的 Tcl。

### 14.7 新增 synthesis power skill contract

新增 `bb-analyze-synth-power`，但先实现 method-neutral contract，不把当前 `joules` basename硬编码成可用产品：

- render/run/parse三相分离；
- `--candidate-manifest`、`--activity-set`、`--power-intent-set`、`--scope-budget`、`--method`为显式输入；
- Genus vectorless/activity-driven profile先通过真实fixture验证；
- Joules adapter只有 capability smoke通过后启用；
- parse internal/switching/leakage/total和units，缺字段为 null；
- activity mapping/coverage/window独立 gate；
- power report只写run-local candidate scope；
- fixtures覆盖missing activity、mapping fail、zero-but-valid value、units drift、blackbox scope和unparseable report。

Conformal Low Power不应塞进该 skill；若 future `low_power_profile=power-intent`，由 equivalence worker调用独立 profile/skill并把 verdict加入fan-in。

### 14.8 新增 deterministic scripts

| Script | 职责 |
| --- | --- |
| `synth_preflight.py` | input schema/hash/profile/capability manifest；校验 vendor signature而非basename |
| `synth_state.py` | compare-and-swap state transition + atomic snapshot |
| `synth_event.py` | append-only journal + seq/previous hash continuity |
| `synth_candidate.py` | logic/release candidate ID/build/netlist identity/directory/immutability |
| `synth_job_runner.py` | command digest、resource lease、heartbeat、bounded log summary |
| `synth_fanin.py` | candidate/domain provenance vector join |
| `assemble_synth_report.py` | deterministic final report |
| `promote_synth_candidate.py` | atomic canonical promotion |
| `validate_synth_profile.py` | orthogonal timing/power/low-power/DFT/release claim policy |

所有 Python 调用必须使用 `/home/s8/Babel/.venv/bin/python` 或 `$BB_CAD_PYTHON`。

### 14.9 新增 schemas

```text
.claude/schemas/
├── synthesis_flow_state.schema.json
├── synthesis_flow_event.schema.json
├── synthesis_capability_manifest.schema.json
├── synthesis_profile.schema.json
├── synth_constraint_package.schema.json
├── synth_cdc_report.schema.json
├── synth_logic_candidate.schema.json
├── synth_release_candidate.schema.json
├── synth_dft_report.schema.json
├── synth_equivalence_report.schema.json
├── synth_timing_report.schema.json
├── synth_power_report.schema.json
├── synth_activity_set.schema.json
├── synth_power_intent_set.schema.json
├── synth_scope_power_budget.schema.json
├── synth_job.schema.json
├── synth_fanin.schema.json
└── synth_report.schema.json          # version bump
```

### 14.10 Synth gate 更新

目标 gate 至少检查：

- final report，不接受 `partial=true`；
- accepted logic/release candidate/fan-in identity；
- release candidate netlist exists/hash matches；
- constraint package pass；
- CDC and RDC separate clean；
- LEC valid/match/unmapped/aborted；
- profile-required setup and hold views；
- no unexplained unconstrained paths；
- cell/area/unmapped/blackbox policy；
- PLE local policy；
- area scope/budget comparable；
- power method/activity/mapping/coverage/scope budget满足 selected profile；unknown不等于0；
- full-system `18 W` 与 synthesis scope的included/excluded reconciliation明确；
- DFT profile/status/claim boundary；
- inputs/outputs/tool versions；
- lessons captured/declined。

### 14.11 Hooks

建议新增：

| Hook | Matcher | 职责 |
| --- | --- | --- |
| synthesis worker allowlist | `PreToolUse:Agent` | coordinator 只能 spawn 8 个 exact workers；兼容nested mode也fail-closed |
| worker write scope | `PreToolUse:Write|Edit` | 每个 worker 只能写自己的 run-local scope |
| canonical output protection | `PreToolUse:Write|Edit` | 只有 release promotion script 可写 stable outputs |
| approved runner/command | `PreToolUse:Bash` | 仅允许stage runner/state/fan-in/promotion；阻止直接EDA和越界shell写入 |
| state transition validator | deterministic runner | 非法 transition/fan-in/promotion 命令阻止，不由hook写state |
| candidate immutability | `PreToolUse:Write|Edit` | completed candidate 不可修改 |
| stage report schema | `PostToolUse:Write|Edit` | worker report 写后即时验证 |

`SubagentStart`只能注入context，不能承担阻止错误worker；spawn gate放在 Agent `PreToolUse`。[CC-HOOKS] Hooks是policy enforcement，不是filesystem sandbox或EDA completion truth；runner result、stage report、event journal和manifest才是事实源。由于Bash可写盘，必须用negative fixtures证明scope enforcement，而不能只检查frontmatter tools。

## 15. Command compatibility

### 15.1 `/bba-guru-synthesis`

外部 command 保留，但文案改为：

```text
Run the synthesis coordinator. It validates ready-for-synth, creates an immutable
constraint/CDC/candidate flow, delegates approved domain workers, evaluates each
release candidate with independent LEC, synthesis-stage STA and scoped power,
applies orthogonal DFT/power/low-power profiles, and promotes only an accepted
candidate to ready-for-pd without overstating signoff.
```

### 15.2 Coverage 文案

必须与 gate 一致：

- functional = 100；
- line = 100；
- branch >= 95；
- toggle >= 90；
- 或 explicit authorized waiver，且 debt 被记录。

不能继续写“四轴全部 100%”。

### 15.3 Retry 文案

将“On failure: do NOT auto-retry”改为：

- 不允许 opaque、same-input、unbounded retry；
- coordinator 可执行 machine-bounded design iteration；
- parser/setup/tool retries 使用独立 counter；
- environment failure 不通过修改 RTL 重试。

### 15.4 Worker 可见性

不建议给八个 workers 建普通用户 slash commands。Debug 时可以显式 agent mention，但必须提供：

- flow ID；
- candidate ID；
- accepted input manifest；
- exact write scope；
- `no_promote=true`。

无人值守/CI-like实验可增加明确文档化的 strict入口 `claude --agent bba-guru-synthesis`，利用main-thread `Agent(type...)` allowlist；它不是新的用户业务command，且必须与slash-command模式共享同一preflight/state/fan-in contracts。

## 16. DFT、JTAG 与 gate-level validation 规划

### 16.1 两个 DFT profile

| Profile | 当前可执行 | Ready-for-PD 语义 |
| --- | --- | --- |
| `architecture-readiness` | DFT/JTAG architecture/readiness audit | 功能/研究 P&R 输入可用；production DFT 未实现 |
| `production-test` | 当前不可执行，因 Modus 不在 PATH | hard blocked，不能 ready-for-PD production claim |

### 16.2 Research profile 最低 DFT evidence

- DFT spec 已冻结；
- JTAG/TAP ports 与 lifecycle/access policy；
- scan/test mode/control intent；
- test clock/reset/ICG bypass；
- DRAM/memory blackbox test boundary；
- die/stack wrapper/access path status；
- IEEE 1838 planning status；
- missing insertion/ATPG/test-mode STA/IR evidence 明确列出。

### 16.3 Production profile 后续 fan-in

若未来启用 Modus，flow 顺序必须变为：

```text
immutable Genus logic candidate
  -> DFT insertion / DFT DRC / scan collateral
  -> immutable post-DFT release candidate (child identity)
  -> scan-aware LEC
  -> functional + test-mode STA
  -> functional + shift/capture power evidence
  -> ATPG/coverage/pattern evidence
  -> release
```

DFT insertion 改变 netlist，LEC/STA/power必须消费post-DFT release candidate；不能复用pre-DFT verdict。

### 16.4 Gate-level simulation

当前 agent 没有 post-synth GLS。它不是本次核心拆分的第九个 worker，仍由 verification domain拥有并进入后续 backlog：

- 由 verification domain 增加 candidate-specific `bba-synth-gls` 或复用受限 verification worker；
- zero-delay smoke 与 SDF annotation 分开；
- 使用 exact netlist/library/SDF/top/testbench hashes；
- DFT production profile 还需 scan/JTAG/pattern simulation；
- GLS pass 不能替代 LEC，LEC pass 也不能证明 SDF annotation 可执行。

## 17. Local-learning 闭环

### 17.1 Worker 不直接泛化 raw logs

每个 worker 可以在 report 中产生 `lesson_candidates[]`：

```yaml
lesson_candidates:
  - kind: tool-recipe
    title: <short title>
    evidence_paths: [<report>, <log>]
    candidate_scope: <candidate_id>
    confidence: medium
```

### 17.2 Release/Coordinator 去重后写回

只有在 final candidate accepted 后，release/coordinator 才：

- 去重相同 lesson；
- 排除 transient license/路径噪声；
- 绑定 source artifact；
- 调用 `/bb-capture-lesson`；
- 写入 final `synth_report.json.lessons[]`。

### 17.3 不应进入 wiki 的内容

- 一次性的 license wait；
- 未确认 parser bug；
- rejected candidate 的偶然参数；
- 无 evidence 的 retiming/PLE/waiver建议；
- raw report dump；
- 用户/服务器 secret 或 license endpoint。

Worker persistent `memory`不承载run truth、waiver、threshold或工具结论；初期全部关闭。跨run学习只通过release去重后的wiki lesson，当前run恢复只通过state/journal/manifests。这样避免未经review的经验绕过schema和source provenance。[CC-SUBAGENTS] [ANTH-LONGRUN]

## 18. 迁移实施计划

### 18.1 Stage 0: Contract hardening

先不新增 workers，完成：

1. Conformal file-list/guidance contract；
2. setup/hold parser 分离；
3. logic/release candidate directories 与 DFT child identity；
4. deterministic assembler/fan-in；
5. schema/gate/command policy对齐；
6. mandatory manifests；
7. 正交 profile schema 与 DFT status；
8. power activity/method/scope-budget contract、parser/schema/gate；
9. vendor-signature capability manifest；
10. event journal、atomic state、job lease/heartbeat；
11. timing/area/power raw-unit与normalized-unit contract；
12. renderer/parser tests；
13. shared gate fixtures 修复；
14. targeted lint baseline 清零。

**Exit gate**：单 agent 仍可通过新 deterministic contracts 完成 dry fixture flow，所有 artifacts candidate-safe。

### 18.2 Stage 1: Worker introduction

新增八个 agent definitions，但保持 coordinator 串行 foreground：

- workers 只写 run-local dirs；
- coordinator 使用 Agent hook allowlist；
- no canonical promotion except release；
- no background fan-out；
- no production DFT claim。
- vectorless power只能作为estimate，不声明full-system power closure。

**Exit gate**：Claude Code 2.1.195 fixture证明slash-command nested coordinator可spawn八类workers、第九种被hook阻止、workers不能再spawn；`claude --agent` strict mode的type allowlist也通过同一矩阵。

### 18.3 Stage 2: Shadow flow

对同一小型可综合 fixture 同时运行：

- legacy single-agent path；
- `1+7` ablation path（power仍由implementation内聚）；
- new `1+8` path（独立power owner）；
- 相同 tool scripts/profile/input vector。

比较：

- final netlist hash/functional equivalence；
- SDC/CDC/LEC/STA/power verdict；
- QoR；
- tool invocation count；
- wall time；
- agent token/cost；
- failure classification；
- resume/recovery；
- stale evidence rejection。
- scope-incomparable power和unknown metric的false-pass rate；
- EDA rerun count、license wait、peak RSS、heartbeat/recovery time。

### 18.4 Stage 3: Controlled cutover

- `/bba-guru-synthesis` 默认走 coordinator；
- 保留 legacy feature flag；
- 首先固定 `functional=research-functional`、`timing=synth-tt-setup-hold`、`power=vectorless-estimate`、`low_power=clock-gating-only`、`dft=architecture-readiness`；
- LEC/STA/power仍串行；
- 至少三个 clean/failed/recovery fixtures 通过；
- gpgpu-chiplets 首次真实 run 由用户监督。

### 18.5 Stage 4: Optional parallelism and DFT expansion

- 有 runtime/license telemetry 后才并发 LEC + STA + power；
- 验证activity-driven Genus flow；Joules通过vendor/feature/license smoke后才增加adapter；
- 安装并 probe Modus 后才实现 production DFT skill；
- 增加 GLS/pattern simulation；
- 逐步关闭 legacy path；
- 更新 wiki/source registry/CLAUDE.md/tool versions。

## 19. Verification 与验收矩阵

### 19.1 Static tests

- agent frontmatter parse；
- exact names unique；
- coordinator includes `Agent`；
- workers omit `Agent`；
- worker write scopes non-overlap；
- source links exist；
- schemas parse；
- settings/hooks syntax；
- capability signature probes，包括`joules` wrapper-only negative case；
- Bash/symlink/write-scope negative fixtures；
- Python Ruff/pyright targeted clean；
- shellcheck targeted clean。

### 19.2 Skill fixture tests

| Skill | Required fixtures |
| --- | --- |
| SDC | zero clock、generated clock、stale port、broad exception、valid multi-domain |
| CDC | clean、true CDC、true RDC、validated waiver、waiver syntax error、format drift |
| Genus | valid candidate、missing netlist、cell_count 0、PLE pass/fail、unmapped、timeout/license、1 ps -> ns conversion、unknown/conflicting unit |
| Conformal | multi-file golden、blackbox、equivalent、true mismatch、unmapped、abort、license |
| Timing | setup pass/hold fail、hold pass/setup fail、zero slack、multi-view、missing report |
| DFT | research pass/intent fail、production engine missing、claim boundary |
| Power | vectorless estimate、activity missing、mapping fail、coverage low、unit drift、scope incomparable、budget pass/fail、unknown not zero |

### 19.3 State/fan-in tests

- legal/illegal state transitions；
- duplicate candidate build ID rejection，即使decision trace不同；
- stale constraint invalidates candidate；
- LEC from RC0001 + STA/power from RC0002 rejected；
- pre-DFT LEC/STA/power不能与post-DFT release candidate fan-in；
- missing hold view rejected；
- DFT research evidence cannot satisfy production profile；
- promotion only after fan-in；
- completed candidate immutable；
- crash during atomic state write recoverable；
- event journal can reconstruct state。
- journal sequence/hash-chain break被拒绝；
- expired lease不会产生duplicate EDA run；
- orphan artifact不会自动成为accepted evidence。

### 19.4 Claude Code orchestration tests

- version 2.1.195 capability preflight；
- coordinator spawns all eight approved workers；
- unauthorized agent blocked；
- worker cannot spawn child；
- foreground baseline behavior；
- interrupted worker can be re-created from state；
- resume does not override filesystem state；
- permission prompt/error correctly classified。
- slash-command nested mode与`claude --agent` strict mode产出同构state/artifacts；
- API/subagent异常不能在缺少result manifest时被解释为stage pass。

### 19.5 End-to-end scenarios

1. clean single-clock fixture；
2. CDC violation -> RTL feedback；
3. invalid SDC -> architecture feedback；
4. Genus unresolved module；
5. first candidate timing fail, second pass；
6. timing pass but LEC true mismatch；
7. setup pass, hold fail；
8. stale LEC report mixed with new candidate；
9. architecture-readiness DFT profile ready with explicit limitation；
10. production DFT profile blocked on missing Modus；
11. vectorless power valid但`power_closed=false`；
12. activity-driven profile缺activity或mapping失败而fail-closed；
13. full-system 18 W与logic scope不可比而`not_evaluable`；
14. production DFT派生child后旧power/timing/LEC全部stale；
15. license failure no design iteration；
16. parser failure parser-only retry；
17. coordinator/worker/EDA runner crash与journal recovery；
18. canonical promotion and downstream hash validation。
19. ASAP7 native ps被正确归一化为ns，unknown unit不能进入QoR/plateau。

### 19.6 Success metrics

| Metric | Target after shadow baseline |
| --- | --- |
| mixed-candidate fan-in | 0 accepted |
| canonical pre-accept overwrite | 0 |
| setup/hold ambiguity | 0 |
| mislabeled/unknown numeric unit promoted | 0 |
| untyped failure | 0 for covered fixtures |
| same-input EDA blind retry | 0 |
| unauthorized worker spawn | 0 |
| schema-invalid worker report | 0 promoted |
| resume from filesystem state | 100% fixture recovery |
| final report manual field copy | 0 |
| production DFT false claim | 0 |
| unknown power encoded as zero/clean | 0 |
| activity/scope-incomparable power promoted as closed | 0 |
| duplicate EDA run after crash/lease expiry | 0 for covered fixtures |

Runtime/token savings不设先验硬目标；先记录 baseline，再决定是否保留全部 workers 或合并低价值边界。

### 19.7 Harness effectiveness eval

按照Anthropic agent eval方法，验收分三层：[ANTH-EVALS]

| Grader | 检查对象 | 主要指标 |
| --- | --- | --- |
| deterministic outcome | artifacts、schemas、native reports、fan-in、promotion | false promotion、stale rejection、hash一致、QoR/power verdict |
| deterministic trajectory | Agent/Bash/Skill调用与state events | unauthorized spawn/tool、越界写、blind retry、非法transition |
| calibrated engineering review | typed escalation、claim boundary、建议质量 | root-cause正确性、是否越权修改frozen core、是否过度声称signoff |

对非确定性orchestration fixture至少运行多次trial，报告pass rate而不是单次成功。Ablation按相同EDA输入比较monolith、`1+7`和`1+8`；保留power worker的条件不是“文档更完整”，而是它能降低false power claim、减少错误重跑或提高activity/scope failure的定位率，且额外token/TAT可接受。

## 20. 风险与权衡

| 风险 | 后果 | 缓解 |
| --- | --- | --- |
| 过度拆分 | 启动成本和维护增加 | 仅按 closure domain 拆，Stage 2 做 ablation。 |
| Candidate artifacts 占空间 | 多轮 netlist/report 增长 | retention policy，final + failed summaries，raw logs按规则归档。 |
| Agent spawn allowlist 失效 | 调用错误 agent | Agent PreToolUse hook + fixture。 |
| License contention | 并行变慢/失败 | foreground baseline，后续 telemetry-gated parallelism。 |
| State/report 漂移 | 错误 fan-in | schema version + hashes + event journal。 |
| DFT worker被误读为已插入 | false manufacturing claim | profile/evidence_grade/engine_status hard gate。 |
| Power estimate被误读为closure | false PPA claim | activity/method/scope/evidence-grade hard gate；unknown保持null。 |
| DFT原地改写candidate | LEC/STA/power混版 | logic/release child identity + immutable directories。 |
| Retiming导致 LEC复杂 | proof fail/false routing | 默认禁用，guidance/SEC验证后再开。 |
| Constraint修复使所有 candidate stale | 重算成本 | 正确性优先，constraint revision明确 invalidation。 |
| Hooks 被当事实源 | 隐性状态丢失 | artifact/state 是 truth，hook只 enforce。 |
| Bash绕过Write/Edit scope | canonical/state被越权写 | approved runner、resolved-path checks、hook和negative fixtures。 |
| Crash后重复启动EDA | license浪费/并发污染 | command digest、lease、heartbeat和manifest reconciliation。 |
| Basename能力误判 | 调错产品/错误claim | vendor signature + feature/license smoke；wrapper-only状态。 |
| 模型升级使 harness 变重 | 成本浪费 | 定期 ablation，遵循最小充分结构。 |

## 21. 明确不采用的方案

### 21.1 不采用“每个 Genus phase 一个 agent”

`elaborate`、`syn_gen`、`syn_map`、`syn_opt` 共享 design database 和 optimization context，拆开只增加状态转换和错误面。

### 21.2 不采用“按现有 skill 一比一机械映射”

Worker boundary 应按 evidence/failure ownership，而不是当前 skill 数量。Release/fan-in 没有对应 EDA skill，却必须是独立 owner。

### 21.3 不采用“Genus worker自己判定 final pass”

Implementation 是 generator；LEC/STA/power是evaluators。否则无法形成独立evidence。

### 21.4 不采用“所有 workers 并行”

Constraints、CDC、implementation和DFT有明确依赖；只有immutable release candidate后的LEC/STA/power有fan-out条件。

### 21.5 不采用“路径存在即 freshness”

同名 `netlist.v`、`lec_report.txt`、`sta.json` 可能来自不同 run。必须使用 candidate/provenance vector。

### 21.6 不采用“Modus 不在 PATH就删除 DFT”

DFT/JTAG 是 architecture requirement。正确做法是保留 profile-gated owner 和 typed capability gap，而不是隐去或伪造。

### 21.7 不采用“LLM 手工聚合 final JSON”

Final report、fan-in、promotion 和 gate 必须 deterministic。

### 21.8 不采用“`joules` 在 PATH就等于 Joules power可用”

当前wrapper返回Xcelium signature。只有capability smoke证明实际product/feature/license/command contract后才能选用；否则baseline使用经过验证的Genus方法或显式blocked。

### 21.9 不采用“把 full-system 18 W直接与 Genus total比较”

Genus synthesis scope排除了3D DRAM、PHY/TSV/package等blackbox。必须先定义hierarchical scope budget和excluded reconciliation，否则该比较在量纲相同但对象不同，结论无效。

### 21.10 不采用“为GLS再增加第九个 synthesis worker”

GLS由verification domain拥有，消费exact release candidate/netlist/SDF/library/testbench。它是后续candidate-specific validation，不应让synthesis coordinator继续扩张职责。

### 21.11 不采用“以agent teams替代确定性DAG”

当前workers不需要彼此讨论，EDA license/resource还要求限流。Nested subagents + state machine + typed artifacts已足够；agent teams只在未来并行root-cause research通过独立eval后考虑。

## 22. 最终推荐决策

建议批准以下决策：

1. **确认当前 `bba-guru-synthesis` 需要拆分。**原因是职责、状态、证据和 runtime 耦合，而不是 prompt 行数。
2. **采用 `1 coordinator + 8 workers`。**Coordinator只编排；constraints、CDC、implementation、DFT、equivalence、timing、power、release各自闭合，并以`1+7`作ablation对照。
3. **Stage 0 先于 agent split。**先修Conformal file list、setup/hold parser、logic/release candidate immutability、power证据、deterministic fan-in、schema/gate/tests。
4. **Candidate-first。**Genus logic candidate立即封存；DFT只派生release child；任何evaluator只消费immutable release candidate；canonical outputs只在release后promotion。
5. **Generator/evaluator separation。**Genus implementation不自证final success；LEC、STA和power独立评价。
6. **Orthogonal profiles。**Timing、power、low-power、DFT和release claim分别门控；当前Modus/Joules能力缺口必须machine-readable且fail-closed/claim-limited。
7. **Scope-correct power。**Activity、mapping、coverage、method、logic-scope budget和blackbox reconciliation缺一不可；unknown不是0，Genus/Joules不是Voltus signoff。
8. **Foreground baseline。**Claude Code 2.1.195下先串行；并发必须由telemetry、resource lease和license/memory baseline批准。
9. **Typed failure and unique owner。**禁止模糊`synth-needs-fix`覆盖所有失败。
10. **Durable execution。**Append-only event journal、atomic state、runner result/heartbeat/lease是恢复事实源，agent resume只是优化。
11. **Version/capability policy。**Nested semantics按2.1.195固定并用fixture验证；engine按vendor signature/feature/license probe选择，不按basename猜测。
12. **Shadow migration。**未通过deterministic fixtures、orchestration多trial、monolith/`1+7`/`1+8` ablation和真实小设计shadow comparison前，不替换现有入口。

最终判断：**拆分是必要的，但“新增八个 Markdown agents”只占工作的一小部分。真正决定可靠性的，是logic/release candidate identity、activity-aware scoped power、deterministic fan-in、setup/hold与LEC setup evidence、正交DFT/power profiles、capability manifest、typed failure、durable runner/state和可重复ablation eval。**

## Appendix A. 当前文件级审计摘要

| Asset | 当前职责 | 主要问题 | Target owner |
| --- | --- | --- | --- |
| `agents/bba-guru-synthesis.md` | 全流程 | 职责/状态过宽，无 Agent | coordinator |
| `commands/bba-guru-synthesis.md` | 入口 | coverage/retry 文案冲突 | compatibility command |
| `bb-create-sdc` | SDC生成/Genus lint | semantic coverage不足 | constraints worker |
| `bb-check-cdc` | Jasper CDC/RDC | waiver/CDC-RDC schema不足 | CDC worker |
| `bb-invoke-genus` | Genus synthesis | canonical overwrite、strategy不足、native ps被标成ns | implementation worker |
| Genus `report_power` / parser | native report生成 | 数值、activity、scope、budget均未进入JSON/gate | power worker + deterministic parser |
| `bb-invoke-conformal` | LEC | file list/guidance/setup不足 | equivalence worker |
| `bb-invoke-tempus` | Innovus/Tempus timing | setup/hold conflation、docs drift | timing worker |
| `synth_report.schema` | final schema | fragment/final、profile、view/DFT/power不足 | release contract |
| `gate_runner.py` | synth gate | PLE/baseline/hold/DFT/power/provenance不足 | deterministic gate |
| input-schema hook | upstream gate | 只校验 test schema，未创建 flow profile | preflight |
| handoff lesson hook | learning gate | shape-only，合理但非 artifact truth | release policy |
| change-propagate hook | stale marker | stage级粗粒度，无 candidate | state/invalidation |
| `run_manifest.py` | provenance helper | Genus opt-in/best-effort，未全链路 | common manifest spine |
| `cadence_env.sh` / tool inventory | PATH/wrapper | `joules` basename实际返回Xcelium signature | signature-aware capability manifest |

## Appendix B. 计划新增或修改的资产

### B.1 Agents

```text
.claude/agents/
├── bba-guru-synthesis.md
├── bba-synth-constraints.md
├── bba-synth-cdc.md
├── bba-synth-implementation.md
├── bba-synth-dft.md
├── bba-synth-equivalence.md
├── bba-synth-timing.md
├── bba-synth-power.md
└── bba-synth-release.md
```

### B.2 Runtime contracts

```text
.claude/schemas/
├── synthesis_flow_state.schema.json
├── synthesis_flow_event.schema.json
├── synthesis_capability_manifest.schema.json
├── synthesis_profile.schema.json
├── synth_constraint_package.schema.json
├── synth_cdc_report.schema.json
├── synth_logic_candidate.schema.json
├── synth_release_candidate.schema.json
├── synth_dft_report.schema.json
├── synth_equivalence_report.schema.json
├── synth_timing_report.schema.json
├── synth_power_report.schema.json
├── synth_activity_set.schema.json
├── synth_power_intent_set.schema.json
├── synth_scope_power_budget.schema.json
├── synth_job.schema.json
├── synth_fanin.schema.json
└── synth_report.schema.json
```

### B.3 Scripts/hooks/tests

```text
.claude/scripts/
├── synth_preflight.py
├── synth_state.py
├── synth_event.py
├── synth_candidate.py
├── synth_job_runner.py
├── synth_fanin.py
├── assemble_synth_report.py
├── promote_synth_candidate.py
└── validate_synth_profile.py

.claude/hooks/
├── bb-hook-synthesis-agent-allowlist.sh
├── bb-hook-synthesis-write-scope.sh
└── bb-hook-synthesis-candidate-immutability.sh

.claude/tests/synthesis/
├── test_agent_contracts.py
├── test_state_machine.py
├── test_candidate_fanin.py
├── test_report_assembly.py
├── test_profile_gates.py
├── test_power_contract.py
├── test_capability_probe.py
├── test_job_recovery.py
├── test_permission_boundaries.py
├── test_orchestration_ablation.py
└── fixtures/
```

## Appendix C. Baseline 数据摘要

| Metric | Current observed/configured value | Evidence level |
| --- | ---: | --- |
| Agent size | 152 lines / 1385 words | L2 |
| Core skill docs | 595 lines / 3434 words | L2 |
| Clean EDA process launches | 5 | L2 |
| Product/evidence domains | 4 current tools + power methodology + 1 future DFT | L2/L4 |
| Clean configured ceiling | 4 h 03 min | L2 derived |
| Six-candidate configured ceiling | 19 h 03 min | L2 derived |
| Full synthesis run bundles | 0 found | L2 |
| Shared gate tests | 14 pass / 3 fail | L2 executed |
| Synth gate subset | 2 pass | L2 executed |
| Targeted Ruff findings | 6 | L2 executed |
| Claude Code | 2.1.195 | L3 |
| Genus | 25.12-s067_1 | L3 |
| JasperGold | 2026.03 FCS | L3 |
| Conformal | 25.20-s200 | L3 |
| Innovus | 25.12-s079_1 | L3 |
| `joules` wrapper | PATH exists；version signature is `xrun(64) 26.03-a081` | L3 |
| Tempus standalone | not on PATH | L3 |
| Modus | not on PATH | L3 |
| ASAP7 NLDM time unit | `1ps`；current Genus parser field name is `_ns` without conversion | L3 PDK + L2 code |

## Appendix D. 主要权威来源

1. `[CC-SUBAGENTS]` [Claude Code: Create custom subagents](https://code.claude.com/docs/en/sub-agents)
2. `[CC-HOOKS]` [Claude Code: Hooks](https://code.claude.com/docs/en/hooks)
3. `[CC-PERMISSIONS]` [Claude Code: Permissions](https://code.claude.com/docs/en/permissions)
4. `[CC-REL-2172]` [Claude Code v2.1.172 release: nested subagents](https://github.com/anthropics/claude-code/releases/tag/v2.1.172)
5. `[CC-REL-21195]` [Claude Code v2.1.195 release: exact hyphenated hook matchers](https://github.com/anthropics/claude-code/releases/tag/v2.1.195)
6. `[ANTH-AGENTS]` [Anthropic: Building effective agents](https://www.anthropic.com/engineering/building-effective-agents)
7. `[ANTH-CONTEXT]` [Anthropic: Effective context engineering for AI agents](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)
8. `[ANTH-LONGRUN]` [Anthropic: Effective harnesses for long-running agents](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)
9. `[ANTH-HARNESS]` [Anthropic: Harness design for long-running application development](https://www.anthropic.com/engineering/harness-design-long-running-apps)
10. `[ANTH-EVALS]` [Anthropic: Demystifying evals for AI agents](https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents)
11. `[ANTH-MANAGED]` [Anthropic: Scaling Managed Agents](https://www.anthropic.com/engineering/managed-agents)
12. `[ANTH-TOOLS]` [Anthropic: Writing effective tools for AI agents](https://www.anthropic.com/engineering/writing-tools-for-agents)
13. `[CAD-GENUS]` [Cadence Genus Synthesis Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html)
14. `[CAD-GENUS-DS]` [Cadence Genus Synthesis Solution Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html)
15. `[CAD-GENUS-TRAINING]` [Cadence Genus Stylus Common UI Training](https://www.cadence.com/en_US/home/training/all-courses/86220.html)
16. `[CAD-GENUS-LP]` [Cadence Low-Power Synthesis Flow with Genus Training](https://www.cadence.com/en_US/home/training/all-courses/86243.html)
17. `[CAD-JOULES]` [Cadence Joules RTL Power Solution Datasheet](https://login.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/digital-design-signoff/joules-rtl-power-solution-ds.pdf)
18. `[CAD-JASPER-CDC]` [Cadence Jasper Clock Domain Crossing App](https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform/jaspergold-clock-domain-crossing-app.html)
19. `[CAD-CONFORMAL]` [Cadence Conformal Equivalence Checker Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html)
20. `[CAD-CONFORMAL-LP]` [Cadence Conformal Low Power Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/encounter-conformal-low-power-ds.html)
21. `[CAD-TEMPUS]` [Cadence Tempus Timing Signoff Solution Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/tempus-timing-signoff-solution-ds.html)
22. `[CAD-MODUS]` [Cadence Modus DFT Software Solution Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/cadence-modus-dft-software-solution-ds.html)
23. `[CAD-QUANTUS]` [Cadence Quantus Extraction Solution Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/quantus-extraction-solution-ds.html)
24. `[CAD-VOLTUS]` [Cadence Voltus IC Power Integrity Solution Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/voltus-ic-power-integrity-solution-gt-ds.html)
25. `[CAD-PEGASUS]` [Cadence Pegasus Verification System Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/pegasus-verification-system-ds.html)
26. `[CAD-INTEGRITY]` [Cadence Integrity 3D-IC Platform Datasheet](https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html)
27. `[CAD-FULLFLOW]` [Cadence RTL-to-GDSII Flow Training](https://www.cadence.com/en_US/home/training/all-courses/86136.html)

## Appendix E. 后续实证缺口

在执行实际重构前，仍需通过实验回答：

1. gpgpu-chiplets 的真实 Genus/CDC/LEC/STA/power runtime、RSS 和 license wait；
2. LEC、STA 与 power并发是否造成 license/memory contention；
3. Conformal multi-file/guidance contract 在 25.20-s200 上的准确命令；
4. Innovus synth-mode setup/hold report 的稳定 parser grammar；
5. PLE 对当前 ASAP7 flow 的 QoR/correlation 实际收益；
6. six-candidate loop 的有效收敛率和 plateau threshold；
7. nested agents 对 token/cost/TAT 的真实影响，以及monolith/`1+7`/`1+8` ablation结果；
8. current Genus license 是否包含任何可用 DFT feature，以及是否仍需独立 Modus binary/license；
9. architecture-readiness DFT是否满足本项目当前milestone的用户验收口径；
10. 首个credible area/power baseline应使用哪个hierarchy、workload、activity window、SDC和tool profile；
11. 当前Genus power report在25.12上的稳定grammar、units和activity annotation命令；
12. `joules` wrapper是否能通过实际Joules feature/license/command smoke，或只能作为Xcelium integration入口；
13. activity mapping coverage阈值、scope budget和3D DRAM/PHY/package excluded reconciliation如何冻结；
14. logic/release child candidate、job lease和journal recovery在真实中断下是否100%拒绝混版/duplicate run。
15. Genus/Innovus各类report在当前版本下的time/area/power unit header是否稳定，归一化与cross-tool correlation fixture如何冻结。

这些缺口必须通过 shadow run、fixture 和用户决策关闭，不能用官方 marketing 数字或静态 prompt 推断替代。

## Appendix F. Retrieval log 与来源取舍

```yaml
retrieval_log:
  task: "Cadence digital backend and Claude Code harness engineering second-round audit for bba-guru-synthesis"
  date: "2026-07-11"
  queries:
    - "Cadence Genus synthesis MMMC physical synthesis low power DFT Conformal interface"
    - "Cadence Joules RTL gate VCD SAIF TCF activity driven power Genus integration"
    - "Cadence Conformal Low Power UPF CPF power-aware equivalence"
    - "Cadence Modus IEEE 1149.1 1500 1687 2.5D 3D stacked die JTAG"
    - "Cadence Quantus Tempus Voltus Pegasus Integrity 3D-IC handoff boundaries"
    - "Claude Code 2.1.172 nested subagents 2.1.195 hook matcher Agent allowlist"
    - "Anthropic harness long-running context evals managed agents tool design"
  local_checks:
    - "Claude Code 2.1.195 binary and --agent surface"
    - "Genus/JasperGold/Conformal/Innovus/Xcelium/Tempus/Modus live versions and PATH"
    - "joules realpath/version signature"
    - "Genus report_power renderer and parse_genus output fields"
    - "ASAP7 7.5-track NLDM time_unit and Genus parser normalization"
    - "synth schema/gate/hooks/current agent and PD refactor precedent"
  source_policy:
    primary: "official Claude Code/Cadence product docs, releases, training, live server behavior"
    secondary: "Anthropic engineering articles and project-local reviewed wiki/course notes"
    community: "official GitHub issues only as historical/operational risk leads; never as product truth"
```

来源取舍：

- Claude Code官方当前文档和`v2.1.172` release用于确认nested support；早期GitHub issue `#19077` 的复现版本是`2.1.12`，只能说明历史风险，不能覆盖`2.1.195`语义，因此未作为当前“不支持nested”的证据。
- Cadence community/blog结果只用于发现检索词；Genus/Joules/Modus/Conformal/Tempus/Quantus/Voltus/Pegasus/Integrity的关键职责全部回到官方product page、datasheet或training核验。
- Cadence宣传中的性能/相关性数字没有转化为本项目runtime、accuracy或pass threshold；本报告只采用产品职责和数据接口边界。
- 本地ECC/PD重构文档用于模式对照，不替代synthesis脚本、schema、live tool和项目architecture事实。
- 没有读取或记录license endpoint、token、secret；capability报告只允许保存非敏感feature/status和版本证据。

[CC-SUBAGENTS]: https://code.claude.com/docs/en/sub-agents
[CC-HOOKS]: https://code.claude.com/docs/en/hooks
[CC-PERMISSIONS]: https://code.claude.com/docs/en/permissions
[CC-REL-2172]: https://github.com/anthropics/claude-code/releases/tag/v2.1.172
[CC-REL-21195]: https://github.com/anthropics/claude-code/releases/tag/v2.1.195
[ANTH-AGENTS]: https://www.anthropic.com/engineering/building-effective-agents
[ANTH-CONTEXT]: https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents
[ANTH-LONGRUN]: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents
[ANTH-HARNESS]: https://www.anthropic.com/engineering/harness-design-long-running-apps
[ANTH-EVALS]: https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents
[ANTH-MANAGED]: https://www.anthropic.com/engineering/managed-agents
[ANTH-TOOLS]: https://www.anthropic.com/engineering/writing-tools-for-agents
[CAD-GENUS]: https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html
[CAD-GENUS-DS]: https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html
[CAD-GENUS-TRAINING]: https://www.cadence.com/en_US/home/training/all-courses/86220.html
[CAD-GENUS-LP]: https://www.cadence.com/en_US/home/training/all-courses/86243.html
[CAD-JOULES]: https://login.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/digital-design-signoff/joules-rtl-power-solution-ds.pdf
[CAD-JASPER-CDC]: https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform/jaspergold-clock-domain-crossing-app.html
[CAD-CONFORMAL]: https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html
[CAD-CONFORMAL-LP]: https://www.cadence.com/en_US/home/resources/datasheets/encounter-conformal-low-power-ds.html
[CAD-TEMPUS]: https://www.cadence.com/en_US/home/resources/datasheets/tempus-timing-signoff-solution-ds.html
[CAD-MODUS]: https://www.cadence.com/en_US/home/resources/datasheets/cadence-modus-dft-software-solution-ds.html
[CAD-QUANTUS]: https://www.cadence.com/en_US/home/resources/datasheets/quantus-extraction-solution-ds.html
[CAD-VOLTUS]: https://www.cadence.com/en_US/home/resources/datasheets/voltus-ic-power-integrity-solution-gt-ds.html
[CAD-PEGASUS]: https://www.cadence.com/en_US/home/resources/datasheets/pegasus-verification-system-ds.html
[CAD-INTEGRITY]: https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html
[CAD-FULLFLOW]: https://www.cadence.com/en_US/home/training/all-courses/86136.html
