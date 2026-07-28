---
title: "bba-architect Harness 深度审计与可执行架构合同精进发展指导"
document_type: harness-development-plan
status: proposed
scope: "subagent bba-architect and its directly associated Claude Code harness surfaces"
audience: "cadence_harness maintainers, architecture-flow owners, reviewers"
remote_project: "Chiplet_Server:~/Babel"
remote_harness_root: ".claude"
remote_doc_target: "doc/cadence_harness/bba-architect-audit-and-optimization-development-plan.md"
implementation_status: "ready-for-bootstrap"
evidence_snapshot: "2026-07-14 live harness"
snapshot_date: 2026-07-14
created: 2026-07-14
updated: 2026-07-14
confidence: high
---

# bba-architect Harness 深度审计与可执行架构合同精进发展指导

> [!important] 文档定位
> 本文只讨论 subagent **bba-architect** 及其直接关联的 Claude Code harness：slash command、输入检查、PRD/ARCH/MAS skills、knowledge reuse、spec-review、schemas、hooks、state、fan-in、release 与 ready-for-rtl handoff。设计项目只作为验证 harness 缺陷的匿名化证据，不在本文展开具体架构或修复轮次。

## 0. 执行结论

### 0.1 总体判断

当前 bba-architect 的设计理念正确，但工程强制力明显落后于已经重构的 RTL、verification、synthesis 和 PD 阶段。

正确的部分包括：

- bba-architect 是唯一负责高层设计意图与用户裁决的入口；
- 明确遵守 architect → RTL → verification → synthesis → PD 的流水线边界；
- 不由 architect 编写 SDC，不把 architecture 阶段冒充 physical signoff；
- 使用本地 knowledge、CBB、protocol 和 lesson 体系；
- 以 PRD → ARCH → MAS → spec-review → handoff 作为基本阶段序；
- 要求 schema、hash、lesson、strict review 和用户门禁。

主要问题不是“Prompt 不够长”，而是以下合同仍停留在自然语言层：

1. **入口合同不闭合**：command、agent、skills 对参数、工具、路径、暂停和完成语义并不一致。
2. **控制平面不持久**：没有 architect stage state、event journal、work package、candidate、fan-in 和 release report。
3. **数据模型过浅**：idea.schema 与 mas.schema 允许大量自由字段，无法证明 ports、connections、FSM、counter、transaction、authority 和 obligation 完整。
4. **执行能力错配**：agent 无 Bash、无 Agent、无 AskUserQuestion，但关联 skills 要求脚本、并行 agent、外部搜索和三次交互暂停。
5. **评审入口不完备**：stock bb-spec-review 只真正处理 Markdown，单文件截断 3000 字符，runner 不执行 reviewer，parser 与文档化 severity contract 不一致。
6. **门禁缺位**：bb-gate 只有 rtl/test/synth/pd，没有 architecture domain；architect handoff 主要依赖 lesson hook，而非 architecture release gate。
7. **变化传播过窄**：当前 stale hook 只识别 mas/mas.json，不识别 PRD、arch_spec、module contract、interface YAML、RDL 和 architecture scripts 的变化。
8. **“机器通过”缺少覆盖分母**：检查器能证明列入 manifest 的对象正确，却不能证明 manifest 已穷尽应检查对象。

### 0.2 推荐目标

将 bba-architect 从“一个会写大量规格并自行宣布完成的 monolithic author”升级为：

> **无直接规格写权限的 architecture coordinator + 深度一层的专职 workers + deterministic contract spine + independent review + exact release promotion。**

推荐拓扑：

~~~mermaid
flowchart LR
  U["User / Slash Command"]
  E["Entry Hook + Preflight"]
  C["bba-architect Coordinator"]
  W1["bba-arch-contract"]
  W2["bba-arch-prd"]
  W3["bba-arch-system"]
  W4["bba-arch-module"]
  W5["bba-arch-integrator"]
  W6["bba-arch-static"]
  W7["bba-arch-review"]
  W8["bba-arch-release"]
  H["User Gate"]
  R["ready-for-rtl"]

  U --> E --> C
  C --> W1 --> W2 --> H
  H --> C
  C --> W3
  C --> W4
  W3 --> W5
  W4 --> W5
  W5 --> W6
  W6 --> W7
  W7 --> H
  H --> C --> W8 --> R
~~~

核心变化不是增加更多 Agent，而是把以下责任分离：

- coordinator 只管理状态、依赖、预算、路由和用户裁决；
- author workers 只写各自 work package；
- integrator 是唯一 canonical aggregate writer；
- static worker 只产生机器证据；
- review worker 只读，不继承 builder 的 PASS；
- release worker 只在 fan-in 全部一致时生成 release 和 handoff；
- deterministic scripts 负责 schema、hash、graph、coverage、mutation、candidate 和 promotion；
- 人类只处理架构选择，不替机器检查填坑。

## 1. 审计范围、方法与证据边界

### 1.1 已读取的远端一手资产

本次通过 SSH 对 Chiplet_Server:~/Babel 进行只读审计，覆盖：

| Surface | 主要证据 |
|---|---|
| 入口 | .claude/commands/bba-architect.md |
| Agent | .claude/agents/bba-architect.md |
| PRD | .claude/skills/bb-prd/SKILL.md |
| ARCH | .claude/skills/bb-arch/SKILL.md |
| MAS | .claude/skills/bb-mas/SKILL.md、hash_outputs.py、verify_mas_outputs.py |
| Review | .claude/skills/bb-spec-review/SKILL.md 及三个 scripts |
| Knowledge | bb-search-knowledge、bb-search-cbb、bb-search-protocol、bb-get-interface-template、bb-capture-lesson |
| Handoff | bb-create-issue、bb-list-issues、bb-close-issue |
| Schemas | idea.schema.json、mas.schema.json 及下游 RTL stage schemas |
| Hooks | settings.json、validate-input、freeze、change-propagate、lesson-check、pipeline-advance、session-summary |
| Harness references | harness_architecture.md、project_directory_architecture.md、knowledge_source_policy.md、local_learning_mode_architecture.md |
| Comparative baseline | bba-guru-rtl.md、rtl_stage_envelope、rtl_flow_state、rtl_work_package |
| Failure evidence | 一个复杂多时钟 chiplet 设计的 architecture gate、mutation、fix/review artifacts；只用于验证 harness false-green 与 coverage-denominator 问题 |

### 1.2 证据等级

本文采用以下证据等级：

| 等级 | 定义 | 用法 |
|---|---|---|
| E0 | 路径或文档声称存在，未执行 | 只能描述意图 |
| E1 | 文件内容已读取 | 可描述静态合同 |
| E2 | schema/parser/script 已运行 | 可描述结构或运行结果 |
| E3 | negative mutation 或反例已复现 | 可证明检查有 teeth 或存在盲点 |
| E4 | independent review 从 live disk 重建 | 可作为当前 readiness 证据 |
| E5 | 下游 EDA/formal/signoff evidence | 不属于本次 architecture harness 审计 |

本文关于 bba-architect 现状的结论主要为 E1-E3；复杂设计的独立 review 仅作为 E4 failure evidence，不在本文继承其项目结论。本文提出的目标架构与实施方案属于工程设计建议，尚未在远端部署。

### 1.3 当前仓库状态限制

远端 worktree 当前存在大量已修改和新增文件，不能把 git HEAD 当作 live harness 的等价物。本报告引用 live disk，而非假设所有内容已提交。

2026-07-14 复跑 harness audit 的结果是：

- surface_integrity 自身为 valid=true；
- 总 audit 为 valid=false；
- 缺少 bb-analyze-synth-power 与 bb-audit-dft-readiness 两个 public command；
- project layout check 报告多个设计缺少后续阶段目录；
- audit 仍主要验证 surface closure，不验证 bba-architect 与 skills 的语义 IO 一致性。

因此，“audit valid”与“architecture stage 可运行/可发布”必须继续分开。

## 2. 当前 bba-architect Claude Code 流程重建

### 2.1 Runtime surface

当前 harness 的基本分层是合理的：

| 层 | 路径 | 当前职责 |
|---|---|---|
| Memory | .claude/CLAUDE.md | 全局项目规则 |
| Settings | .claude/settings.json | env、permissions、hooks |
| Command | .claude/commands/bba-architect.md | slash trampoline |
| Agent | .claude/agents/bba-architect.md | architecture stage owner |
| Skills | .claude/skills/bb-* | PRD/ARCH/MAS/review/search/handoff leaf flow |
| Hooks | .claude/hooks | 输入、写入、handoff、stale、session policy |
| Schemas | .claude/schemas | inter-stage JSON contracts |
| References | .claude/references | harness 与本地知识规则 |
| Design plane | designs/设计名 | idea、PRD、ARCH、MAS、handoff、run evidence |
| Knowledge plane | wiki | durable local knowledge 与 lessons |

问题在于：surface 分类清晰，不代表各 surface 的合同已经对齐。

### 2.2 入口控制流

当前声明流程：

~~~text
/bba-architect 设计名
  -> UserPromptSubmit validate-input hook
  -> command trampoline
  -> spawn bba-architect
  -> parse idea
  -> bb-prd
  -> PRD user gate
  -> bb-arch
  -> ARCH user gate
  -> bb-mas
  -> MAS user gate
  -> adapter
  -> reuse/template
  -> bb-spec-review
  -> mas schema
  -> lesson capture
  -> ready-for-rtl handoff
~~~

当前实际流程更接近：

~~~text
用户多轮 Prompt
  -> 主 Agent / bba-architect 混合执行
  -> subagent 写规格
  -> 主 Agent 用 Bash/Python 补 schema/hash/check
  -> 用户手动批准下一轮
  -> 定向修复
  -> 主 Agent 自定义 recursive review
  -> 再次修复/复评
~~~

两者差异说明当前 command 不是一个可恢复的 workflow engine，而是一个初始 prompt。

### 2.3 入口 hook 行为

validate-input hook 当前已具备：

- 识别 bba-architect 与四个 guru；
- 校验 design slug；
- 首次运行要求 idea/ 至少一个 Markdown；
- parsed_idea.json 已存在时按 idea.schema 校验；
- 失败时写 idea-needs-fix；
- schema 依赖缺失时 fail-closed。

这些是必要能力，但尚有三项结构问题：

1. hook 只能判断 idea Markdown 是否存在，不能判断入口清单是否完整、authority 是否冲突、用户决策是否未解决；
2. hook 在失败时直接创建 handoff-like 文件，可能留下陈旧噪声；
3. hook 解析的是 prompt 文本，不消费一个强类型 architecture_start_request。

目标应把 prompt 解析降级为兼容层，真正入口使用 schema-valid start request。

### 2.4 bba-architect Agent 合同

当前 Agent 的关键属性：

- model=opus；
- tools=Read、Write、Edit、Grep、Skill、Task*；
- 无 Bash；
- 无 Agent；
- 无 AskUserQuestion；
- 声称自己是唯一与用户讨论高层意图的 Agent；
- 声称有 PRD、ARCH、MAS 三次强制用户暂停；
- 声称所有外部动作通过 Skill；
- 写入范围包括 idea、PRD、arch_spec、mas、ADR、handoff 和 wiki stubs。

该配置产生四个内在矛盾：

#### 工具与流程矛盾

三次 interactive pause 没有持久状态，也没有 AskUserQuestion。subagent 一旦结束，所谓暂停只能靠用户重新输入 Prompt 和主会话记忆恢复。

#### no-Bash 与 skills 矛盾

bb-prd、bb-arch、bb-mas、bb-spec-review、search、lesson 和 issue skills 均包含 Bash/Python/uv/mkdir/sha256 等动作。Skill 是指令载体，不自动赋予被调用者 Bash 能力。

#### no-Agent 与并行分解矛盾

bb-prd 提到并行 WebSearch/docs lookup，bb-arch 提到并行 Agent，bb-mas 明确允许最多 6 个子 Agent；bba-architect 自身没有 Agent tool。

#### author 与 reviewer 冲突

同一 Agent 既生成 PRD/ARCH/MAS，又执行 adapter、修改问题、解释 gate、生成 handoff。即使调用 bb-spec-review，最终 review 输入与修复判断仍由 builder 控制。

### 2.5 PRD skill

bb-prd 的优点：

- PRD 先行；
- SMART requirement；
- KPI 量化与 margin；
- unique requirement IDs；
- traceability；
- input snapshot 与 MAJOR/MINOR 变更分类；
- 质量 checklist。

当前缺口：

| 问题 | 当前行为 | 影响 |
|---|---|---|
| 路径漂移 | 默认 prd/PRD.md | 与 agent 和 project directory 的根 PRD.md 冲突 |
| 检索策略冲突 | WebSearch / docs lookup / parallel-search | 与 local-only policy 和 agent tools 冲突 |
| premature review | PRD 阶段调用 bb-spec-review，并把 arch/mas dir 指向 PRD dir | review 语义不成立 |
| gate 过宽 | 完成只要求无 CRITICAL | 与 strict 0C/0H 不一致 |
| requirement model 弱 | 主要写 Markdown | 无严格 requirement object、verification obligation 与 authority link |

### 2.6 ARCH skill

bb-arch 已包含 CDC、power、DFT、scope lock、研究、traceability 和 design notes 等正确维度。

主要缺口：

- 默认输入 prd/PRD.md，输出 spec_arch/，与 canonical PRD.md/arch_spec/ 冲突；
- 调用 Agent、GitHub、protocol research，和 local-only/no-Agent 冲突；
- 引用 allocate_req_id.py、babel_traceability.py、check_req_uniqueness.py，但这些不是 bba-architect 的稳定 runner contract；
- spec-review 最多 5 次自动修复，与 agent max_fix_iter=3、bb-spec-review max=2 冲突；
- completion 仍只禁止 CRITICAL，不禁止 HIGH；
- 输出合同是模板驱动的文件集合，未通过 strict manifest 约束“必须有哪些架构对象”。

### 2.7 MAS skill

bb-mas 的正确方向包括：

- module-by-module 规格；
- MAS/FSM/datapath/verification/DFT；
- tasks；
- module tree；
- CBB reuse；
- mas.json；
- inputs/outputs hash；
- incremental rebuild；
- downstream handoff。

主要缺口：

1. 默认输入 spec_arch/、输出 spec_mas/，但 machine artifact 又写 mas/mas.json，形成 split-brain。
2. 文档一处要求每模块 5 个文件，实际模板和现行复杂设计均使用 6 个文件。
3. agent 无 Bash，却需要 hash_outputs.py 或 sha256sum。
4. agent 无 Agent，却规定并行 subagent 上限。
5. generic D2D 示例使用 UCIe/BoW/AIB，可能污染 HIPI-only 的项目 scope。
6. mas.json schema 不能表达真实 18-module 合同，因此 adapter 只能保证外壳，不保证语义。
7. completion 仍只要求无 CRITICAL。

### 2.8 Knowledge、CBB 与 protocol reuse

local-only knowledge architecture 是当前 harness 的强项：

- wiki 是 durable truth；
- generated catalog/cache 可重建；
- source class 与 confidence 有政策；
- bb-search-knowledge 统一检索；
- bb-capture-lesson 闭环；
- ready handoff 前要求 lesson 或明确 declined。

需要修正的地方：

- search result 只能作为 evidence 或 pattern，不得自动升级为 project authority；
- 每条被采用知识必须记录 exact source、版本、适用边界、采用/拒绝理由；
- template skill 当前把接口表写回 mas.json 的意图，与 mas.schema 中 interface 仅为 string 的定义不一致；
- “wiki 缺失则继续”应区分非关键 pattern 缺失与 protocol/PDK normative source 缺失；
- retrieval 必须按 work package 切片，不能让每个 worker吞入整个 wiki。

### 2.9 Stock bb-spec-review

文档化合同声称：

- 跨 PRD/ARCH/MAS 评审；
- 输出 critical/high/medium/low；
- pass = critical==0 且 high<=2；
- 最多 2 次修复；
- 评审 consistency、feasibility、coverage、ambiguity。

实际 scripts 存在关键断层：

| Script | 实际行为 | 风险 |
|---|---|---|
| build_prompt.py | 递归只读 Markdown；每文件截断前 3000 字符 | 大型文件尾部、YAML、JSON、RDL、SV、CBB、scripts 不进入评审 |
| run_review.py | 只写 review_input.json，status=ready_for_review | 没有真正调用 reviewer |
| parse_spec_review.py | 搜索 5 类关键词并截断 description | 不解析 severity，不计算 documented pass |
| SKILL Phase 1 | 示例只 glob 顶层 Markdown | 与实际递归脚本和真实设计树不一致 |

因此，现行复杂设计后续使用的 recursive ruthless review 实际是主 Agent 自定义工作流，不是 stock bb-spec-review 的可靠落地。它成功发现了大量问题，也暴露出 architecture harness 缺少标准化 independent reviewer。

### 2.10 Schemas

idea.schema 当前：

- additionalProperties=true；
- 必填 design_name、protocols、target_freq_mhz、target_pdk；
- area/power 非必填；
- clock domain 只要求 name/freq；
- 不能表达 source provenance、assumption、scope、non-goal、decision 或 unresolved ambiguity。

mas.schema 当前：

- additionalProperties=true；
- modules[] 只要求 name 与 interface string；
- io_timing 是任意 object；
- 不表达 ports、instances、connections、transactions、FSM、counter、authority、obligation、traceability；
- lessons 有形状检查，但 path 是否真实主要依赖 skill；
- inputs/outputs 只验证 hash 格式。

这解释了为何一个 18 模块、108 文件、数百关系的系统可以 schema-valid，同时仍存在无 sink port、dead counter、无 response path、epoch basis 错误等问题。

### 2.11 Hooks、stale 与 handoff

现有 architecture 相关 hook：

| Hook | 当前作用 | 缺口 |
|---|---|---|
| validate-input | idea existence + parsed idea schema | 无 stage request/state |
| write-arch-freeze | ready-for-rtl 后修改 mas/rtl 仅警告 | 非 fail-closed，且不覆盖 PRD/arch_spec |
| change-propagate | mas.json 变化标记 rtl/verif/synth/pd stale | 不感知 architecture source graph |
| lesson-check | handoff 前检查 lesson shape | producer artifact 缺失或 corrupt 时 fail-open |
| pipeline-advance | 通知 | 不证明 release 成立 |
| session-summary | 汇总 | 不是可恢复状态机 |

settings.json 已为 RTL、verification、synthesis、PD 配置专用 write-scope、fanin、artifact-check、promotion-check、agent allowlist；architecture 没有同等级 hook 套件。

### 2.12 下游 RTL 阶段提供的成熟参照

重构后的 bba-guru-rtl 已有：

- coordinator 无 Write/Edit；
- 只 spawn bba-rtl-*；
- depth-1 fan-out；
- contract/implementer/integrator/static/review/release 六类 worker；
- flow state；
- hash-chained event journal；
- work package DAG 与 lease；
- ownership manifest；
- candidate seal 与 exact promotion；
- typed stage envelope；
- evidence grade；
- fan-in；
- deterministic report assembly；
- write scope、frozen digest、subagent stop 和 promotion hooks。

bba-architect 不应复制 RTL 的工具细节，但应复制其控制平面原则。

## 3. 为什么当前流程反复产生新问题

### 3.1 发现-修复循环是局部补洞，不是设计空间闭包

现行 architecture flow 容易在每次 review 后追加“刚发现问题的检查”。这产生：

~~~text
Finding -> Fix -> Add one check -> Mutate that check -> PASS
                         |
                         +-> 未证明同类对象已全部枚举
~~~

一个已复现的代表性证据是：curated counter manifest 中所有已列对象均通过，配套 mutations 也全部被捕获，但独立 review 仍在 manifest 之外发现同类 dead-counter。问题不是计数器公式太难，而是 gate 只验证集合成员，没有证明集合本身已穷尽。目标 harness 必须同时执行 forward validation 和 reverse discovery。

### 3.2 文档是多份手工 authority

同一事实同时存在于：

- PRD；
- arch_doc；
- SYS Markdown/YAML；
- ID YAML；
- RDL；
- module MAS/FSM/datapath/verification/tasks；
- mas.json；
- derived fix/review artifact；
- semantic gate 中的硬编码预期。

只要 derived view 仍可手工编辑，修复一处就会在另一处留下 stale sibling。

### 3.3 Builder、checker、fixer 和 release owner 未隔离

同一会话往往执行：

- 生成；
- 计算；
- 修复；
- 扩展 gate；
- 运行 mutation；
- 汇报 PASS。

即使主 Agent 很严谨，也会形成确认偏差和输入选择偏差。独立 review 反复发现 builder 未纳入自己检查集合的对象。

### 3.4 Schema 证明的是 JSON 外形，不是系统可实现性

schema-valid 不等于：

- 所有 output 有 sink；
- 所有 input 有 driver；
- 所有 response 能返回；
- 所有 counter threshold 可表示；
- 所有 clock-domain crossing 有实现；
- 所有 RDL hw writable 字段有 source；
- 所有 first-fault producer 能到 aggregator；
- 所有 authority 唯一。

### 3.5 Hash freshness 证明字节未变，不证明内容正确

verify_mas_outputs 只回答：

> 当前磁盘文件是否与 mas.json 中记录的 hash 一致？

它不回答：

> 这些文件是否完整、一致、可实例化、可验证？

### 3.6 Review 的覆盖范围依赖人工上下文

recursive review 能发现深层问题，但缺少：

- machine-readable review input manifest；
- 每个文件/对象是否读取的 coverage；
- file truncation 禁止；
- structured findings schema；
- deterministic severity aggregation；
- reviewer/build candidate identity；
- review report fan-in；
- reviewer mutation。

### 3.7 缺少 architecture release identity

目前 downstream 主要消费 mas.json 和 hashes，没有完整的 architecture_candidate_id。无法精确表达：

- 哪个 PRD、ARCH、MAS、RDL、YAML、gate、review 组合构成同一候选；
- 哪次 fix 后哪些旧证据失效；
- 哪个 review 对应哪组 exact bytes；
- handoff 后的上游修改是否使 release 整体失效。

## 4. 目标系统的原则

### 4.1 Control plane 与 data plane 分离

**Control plane：**

- command；
- coordinator；
- state machine；
- work graph；
- event journal；
- candidate identity；
- fan-in；
- release/promotion；
- hooks。

**Data plane：**

- idea；
- requirements；
- PRD；
- canonical authorities；
- module contracts；
- ACIR；
- derived Markdown；
- RDL/YAML；
- review evidence。

Agent 不得通过随意修改 data plane 来伪造 control-plane pass。

### 4.2 Canonical authority 与 derived view 分离

每类 fact 必须且只能有一个 canonical authority：

| Fact class | 建议 authority |
|---|---|
| Product scope / KPI | parsed_idea + PRD requirement objects |
| Address map | arch_spec/ID/address_map.yaml |
| Register map | arch_spec/REG/system_registers.rdl |
| Requester IDs | requester_id_map.yaml |
| Fault codes | error_code.yaml |
| Clock/reset domains | machine-readable clock/reset authority |
| Interface fields | interface contract YAML |
| Module ports | module contract YAML |
| Connections | system connection graph |
| FSM/counters | module behavior contract |
| CBB binding | CBB instance manifest |
| Traceability | requirement traceability graph |
| PPA | budget authority + downstream obligations |

Markdown 表、diagram、SV interface skeleton、SVA template 都应由 authority/ACIR 生成并标为 derived。

### 4.3 声明、检查、证明分层

每条 claim 必须标注 evidence class：

| Class | 含义 |
|---|---|
| declared | 仅被规格声明 |
| structurally_checked | schema/graph/arithmetical check |
| model_checked | reference model 或 bounded enumeration |
| mutation_demonstrated | 相应错误 mutation 能触发失败 |
| independently_reviewed | 独立 reviewer 从 exact candidate 重建 |
| downstream_obligation | 留给 RTL/formal/synth/PD |
| measured | 有真实 EDA/silicon evidence |

不得把 formal target inventory 写成 formal proof，不得把 PPA envelope 写成 synthesis closure。

### 4.4 每个 gate 必须有分母

gate evidence 必须输出：

~~~yaml
check_id: AC-G07
population_definition: >
  All counters participating in timeout, retry, watchdog, drain,
  recovery, fatal, first-fault, or bounded-progress transitions.
population_discovered: 27
population_checked: 27
population_exempted: 0
coverage_pct: 100
discovery_sources:
  - architecture_contract_ir.json
  - module_contracts/*.yaml
reverse_coverage: pass
result: pass
~~~

没有 population_definition 和 reverse_coverage 的 PASS 只能叫 partial。

### 4.5 Candidate immutable，release exact-byte

每次 integration 后生成 architecture_candidate_id：

~~~text
ARCH-C0007 =
  hash(
    parsed_idea_set_id
    + prd_set_id
    + authority_set_id
    + module_contract_set_id
    + acir_id
    + generator_version
  )
~~~

static/review/release 报告必须引用同一 candidate_id。任何输入字节变化都创建新 candidate，不允许沿用旧 PASS。

## 5. 目标 Agent 拓扑与职责

### 5.1 bba-architect coordinator

建议 frontmatter：

- tools：Read、Grep、Glob、Agent、Task*、Bash；
- 无 Write/Edit；
- Bash 仅允许 architecture control-plane scripts；
- spawn 仅允许 bba-arch-*；
- depth=1；
- model 负责路由和用户解释，不负责 hand-edit canonical artifacts。

职责：

1. 解析 entry request；
2. 执行 preflight；
3. 初始化 state/journal；
4. dispatch work packages；
5. 检查 fan-in；
6. 路由 findings；
7. 管理迭代预算；
8. 请求用户 decision；
9. 请求 release；
10. 不自行宣布 readiness。

### 5.2 bba-arch-contract

只读输入：

- idea markdown；
- existing parsed_idea；
- local authority policy；
- knowledge retrieval policy；
- project layout。

输出：

- architecture_start_report.json；
- parsed_idea candidate；
- ambiguity_ledger.yaml；
- source/retrieval manifest；
- scope/non-goal/frozen-boundary；
- PRD/ARCH/MAS work graph；
- user decisions required。

不得：

- 猜测 KPI；
- 写 PRD/ARCH/MAS；
- 把 wiki 当 project authority；
- 自动解决需要用户裁决的冲突。

### 5.3 bba-arch-prd

写入范围：

- PRD requirement source；
- PRD.md derived view；
- requirement graph；
- KPI/provenance；
- acceptance scenarios。

验收：

- 每条 normative requirement 有 ID、statement、source、rationale、owner、verification method、phase、status；
- KPI 有单位、corner、margin、source status；
- non-goals 和 frozen boundaries 可执行；
- 不出现无法追溯的 invented requirement。

### 5.4 bba-arch-system

写入范围：

- system-level authority packages；
- address/register/ID/clock/reset/CDC/RAS/security/DFT/PPA；
- architecture decisions；
- downstream obligations。

关键规则：

- 只写被分配 fact classes；
- 每个 fact class 唯一 canonical；
- physical macro 如 PLL/PHY/DRAM 只定义 digital wrapper contract 与 downstream evidence，不虚构模拟参数；
- 不写 SDC。

### 5.5 bba-arch-module

按 work package 分片，可并行：

- 一个或一组强耦合模块；
- allowed_write_paths 明确；
- read-only dependencies 明确；
- ports、instances、CBB、FSM、counter、transaction、verification、DFT tasks 全部 machine-readable；
- 不写 system aggregate、module tree、mas.json。

每个 package 最少输出：

- module_contract.yaml；
- behavior_contract.yaml；
- module derived Markdown；
- package report；
- local findings/assumptions；
- lesson candidates。

### 5.6 bba-arch-integrator

唯一 aggregate writer：

- authority registry；
- module tree；
- connection graph；
- ACIR；
- canonical mas.json；
- generated views；
- candidate seal。

必须做双向闭合：

- input -> driver；
- output -> consumer；
- producer -> aggregator；
- request -> response；
- epoch output -> destination；
- RDL field -> source/write-enable；
- requirement -> contract object；
- obligation -> downstream owner。

### 5.7 bba-arch-static

只读 evidence worker，通过 runner 执行：

- schema；
- YAML/JSON/RDL parse；
- authority uniqueness；
- graph conservation；
- width arithmetic；
- FSM/counter；
- CDC/reset/epoch；
- transaction reference models；
- generated interface/top skeleton elaboration；
- semantic contract gate；
- mutation suite；
- freshness；
- candidate integrity。

它不得修 spec，不得把 tool_error/partial/unknown 解释为 pass。

### 5.8 bba-arch-review

独立 read-only reviewer：

- 不读取 builder 的 conclusion 字段；
- fix artifacts 只作 change index；
- 从 release input manifest 读取全部文件，不截断；
- 对 CRITICAL/HIGH 进行 live reproduction；
- 输出 structured findings；
- 同时审查检查器覆盖分母，而不只审查设计本身；
- 必须声明未读取/未检查的对象。

### 5.9 bba-arch-release

唯一 release/handoff owner：

1. validate architecture fan-in；
2. assemble architecture_release_report；
3. exact-byte promote candidate；
4. 运行 architecture gate；
5. capture lessons；
6. 生成 user authorization request；
7. 仅在用户授权后写 ready-for-rtl；
8. handoff 固定 candidate/release hash。

## 6. 状态机与用户门禁

### 6.1 主状态机

~~~text
NEW
 -> PREFLIGHTED
 -> IDEA_CONTRACT_FROZEN
 -> PRD_CANDIDATE
 -> PRD_USER_GATE
 -> ARCH_IMPLEMENTING
 -> ARCH_INTEGRATED
 -> ARCH_USER_GATE
 -> MAS_IMPLEMENTING
 -> CONTRACT_INTEGRATED
 -> STATIC_EVALUATED
 -> REVIEWED
 -> MAS_USER_GATE
 -> RELEASE_CANDIDATE
 -> RELEASED
 -> HANDED_OFF
~~~

异常状态：

- BLOCKED_INPUT；
- WAITING_USER_DECISION；
- FAILED_PRD；
- FAILED_CONTRACT；
- FAILED_INTEGRATION；
- FAILED_STATIC；
- FAILED_REVIEW；
- TOOL_ERROR；
- STALE；
- ITERATION_EXHAUSTED；
- ABORTED。

### 6.2 用户门禁不应依赖会话记忆

每次 user gate 生成 architecture_user_gate_request.json：

~~~yaml
decision_id: ARCH-DEC-0042
candidate_id: ARCH-C0007
gate: MAS
status: waiting
questions:
  - id: M12_CDC_DEPTH
    choices: [A, B]
    recommended: A
    impact:
      A: "Area +0.36 mm2; no traffic shaper"
      B: "Requires admission-credit architecture change"
required_before_stage: release
~~~

用户响应写 architecture_user_decision.json，并成为后续 candidate input。这样 subagent 可结束、会话可 compact、服务可恢复，而状态不丢失。

### 6.3 迭代策略

统一预算：

- builder fix iteration：每 candidate 最多 3；
- independent review round：每轮需用户显式授权；
- tool/parser retry：独立计数，不消耗 design iteration；
- global architecture feedback：最多 10；
- 同一 root cause + 相同 evidence digest 重复出现，不计为新 finding，但计 plateau；
- 迭代耗尽必须 escalate-user。

禁止：

- 自动 fix-review 无限循环；
- 同输入 blind retry；
- 在 review 同一轮内修改被评审 candidate；
- builder 用自己的 gate PASS 代替 independent review。

## 7. Architecture Stage 数据合同

### 7.1 建议新增 schemas

| Schema | 用途 |
|---|---|
| architecture_start_request.schema.json | 强类型入口 |
| architecture_stage_envelope.schema.json | 所有 stage reports 公共字段 |
| architecture_flow_state.schema.json | 可恢复状态 |
| architecture_event.schema.json | hash-chained journal |
| architecture_work_package.schema.json | 写入范围、依赖、验收 |
| architecture_authority_registry.schema.json | 唯一 authority |
| architecture_requirement.schema.json | normative requirements |
| architecture_module_contract.schema.json | ports/instances/behavior |
| architecture_connection_graph.schema.json | 双向连接 |
| architecture_obligation.schema.json | downstream proof/evidence |
| architecture_contract_ir.schema.json | 集成 ACIR |
| architecture_static_report.schema.json | typed machine evidence |
| architecture_review_report.schema.json | structured findings |
| architecture_release_report.schema.json | fan-in/release |
| architecture_user_gate.schema.json | durable human decision |
| architecture_change_impact.schema.json | stale propagation |

所有新 schema 默认：

- additionalProperties=false；
- 明确 schema_version；
- required 完整；
- enum/pattern/range 严格；
- unknown/partial/tool_error 不是 pass；
- canonical 与 derived 类型不可混淆。

### 7.2 Stage envelope

公共字段建议：

~~~yaml
artifact_type: architecture_static_report
design_name: chiplet_design
flow_id: ARCH-chiplet_design-20260714T...
stage: static
worker: bba-arch-static
status: pass
evidence_grade: mutation-demonstrated
started_at: ...
ended_at: ...
architecture_candidate_id: ARCH-C0007
attempt:
  stage_attempt: 1
  design_iteration: 2
input_ids:
  idea_set_id: ...
  prd_set_id: ...
  authority_set_id: ...
  module_contract_set_id: ...
  acir_id: ...
outputs: []
inputs: []
findings: []
failure: null
change_request: null
~~~

建议 evidence grade：

~~~text
inventory-only
  < parsed-structural
  < cross-authority-consistent
  < model-executed
  < mutation-demonstrated
  < independently-reviewed
~~~

release 取各 contributing stage 的最低等级，不取平均，不允许 LLM 升级。

### 7.3 Work package

每个 architecture work package 必须包含：

- package_id；
- fact classes 或 modules；
- allowed_write_paths；
- read_only_deps；
- canonical authority ownership；
- depends_on；
- concurrency_group；
- retrieval slice；
- acceptance checks；
- output schemas；
- owner worker；
- lease/status；
- invalidation dependencies。

### 7.4 Candidate 与 release

稳定目录建议：

~~~text
designs/设计名/architecture/
  architecture_flow_state.json
  events.jsonl
  authority_registry.yaml
  retrieval_manifest.json
  work_packages/
  reports/
  candidates/ARCH-Cxxxx/
  generated/
  evidence/
  releases/ARCH-Rxxxx/
~~~

兼容路径仍保留：

- PRD.md；
- arch_spec/；
- mas/mas.json；
- mas/module dirs；
- .handoff/ready-for-rtl.md。

兼容路径只能由 release promotion 更新，不能让多个 worker 直接写。

## 8. 可执行 Architecture Contract IR

### 8.1 工程定义

“覆盖全设计空间”不能表示穷举所有无限时序轨迹。可执行合同的完成定义是：

> 在声明的 Phase 与 environment assumptions 内，所有架构对象、关系、合法/非法状态、关键场景、数值约束和下游 obligation 都被有限分类；每个 RTL-affecting fact 有唯一 authority；每个关系双向闭合；每个 claim 有当前证据或明确下游 owner；不存在未分类、未归属、未追踪行为。

设计空间：

~~~text
Structure
x Interface
x Configuration
x Transaction
x Temporal/FSM
x Clock/Reset/CDC/RDC
x Error/RAS/Security
x Operational Scenario
x Resource/Performance
x DFT/Physical Boundary
~~~

### 8.2 ACIR 不是巨型 JSON

建议分包：

~~~text
architecture/contracts/
  authorities.yaml
  requirements.yaml
  modules/M01.yaml ... M18.yaml
  connections.yaml
  transactions.yaml
  clocks_resets.yaml
  fsm_counters.yaml
  ras_security.yaml
  scenarios.yaml
  obligations.yaml
  traceability.yaml
architecture/generated/
  architecture_contract_ir.json
  module_tree.md
  port_tables.md
  system_graph.md
  interface_skeleton/
  sva_templates/
~~~

### 8.3 Module contract

每个 module 最少表达：

~~~yaml
module_id: M_D2D
rtl_name: d2d_endpoint
clock_domains: [clk_hipi]
reset_domains: [rst_hipi_n]
ports:
  - name: first_fault_evt_valid_o
    direction: out
    width: 1
    semantic: first_fault_event
    connection_id: CONN-FF-M11
instances:
  - instance: u_replay_fifo
    cbb: cbb_async_fifo_gray
    parameters:
      DataWidth: 389
      Depth: 528
fsm_refs: [FSM-M11-LINK]
counter_refs: [CTR-M11-LINK-DOWN]
requirements: [SYS-053]
obligations: [OBL-M11-FORMAL-01]
~~~

### 8.4 Connection graph

每个 connection 必须表达：

- source module/port/domain；
- sink module/port/domain；
- direction；
- width/fields；
- protocol/channel；
- CDC/RDC pattern；
- request/ack/response coupling；
- backpressure；
- reset/epoch behavior；
- error behavior；
- optionality；
- owner；
- requirement；
- verification obligation。

输入和输出都要 reverse coverage，不能只从 input driver 方向检查。

### 8.5 FSM/counter contract

每个 counter 至少包含：

- register width；
- direction；
- init/reload；
- increment/decrement；
- threshold；
- comparator；
- saturation/wrap；
- priority；
- bound unit；
- consuming transition；
- illegal state；
- terminal behavior；
- source derivation。

静态 invariant：

~~~text
max_representable(width) >= threshold
exact equality only if threshold is reachable
bounded escape must use saturating or proven no-wrap behavior
up/down direction must agree with exit comparator
every safety counter discovered in live contracts appears in manifest
every manifest counter maps back to live contract
~~~

### 8.6 Transaction contract

每类 request/response 必须定义：

- acceptance；
- ordering；
- outstanding；
- backpressure；
- completion；
- timeout；
- reset/epoch stale drop；
- duplicate suppression；
- error response；
- exactly-once/no-double-completion；
- side effect commit point。

这能在 pre-RTL 阶段捕获 read-data return path、BRESP ownership、orphan W、late response 等问题。

### 8.7 Obligation registry

Architecture 不能证明的项目必须显式下放：

~~~yaml
obligation_id: OBL-FABRIC-ARB-01
claim: "Eligible request receives service within bounded opportunities"
owner_stage: rtl-formal
method: JasperGold BMC + induction
inputs:
  - generated/sva/m10_fairness.sva
acceptance:
  - proof_status: proven
blocking_stage: ready-for-verification
status: open
~~~

## 9. Architecture Gate 设计

### 9.1 新增 bb-gate domain=architecture

建议把 architecture 作为正式 domain，而不是只靠 handoff hook。

| Gate | 检查面 | 硬条件 |
|---|---|---|
| AC-G0 | entry/preflight | start request、idea set、slug、tool/runtime |
| AC-G1 | provenance/scope | source、assumption、non-goal、user decisions |
| AC-G2 | PRD | requirements/KPI/scenarios/traceability |
| AC-G3 | authority | 0 duplicate canonical、0 unclassified fact |
| AC-G4 | modules/interfaces | 100% module/port/instance population |
| AC-G5 | connectivity | all required inputs driven，all outputs consumed |
| AC-G6 | protocol/transaction | request/response/error/reset conservation |
| AC-G7 | FSM/counter | reachability、priority、bounds、reverse discovery |
| AC-G8 | clock/reset/CDC/epoch | domain ownership、approved patterns、stale drop |
| AC-G9 | RAS/security/DFT | producer-to-observer、clear auth、default-deny |
| AC-G10 | quantitative | width/capacity/latency/budget formulas and units |
| AC-G11 | traceability/obligation | requirement-to-contract-to-evidence |
| AC-G12 | generated skeleton | interface/top/RDL elaboration |
| AC-G13 | mutation | required mutation classes caught |
| AC-G14 | review/fan-in/release | exact candidate、0C/0H、no stale、lesson |

### 9.2 Gate 输出必须机器可判

每个 check 输出：

- status；
- severity；
- population；
- checked；
- exempted；
- exemptions；
- evidence files；
- candidate_id；
- tool/script version；
- deterministic digest；
- failure owner；
- remediation class。

gate 总 PASS：

~~~text
all checks status == pass
and CRITICAL == 0
and HIGH == 0
and reverse_coverage == pass
and no unknown/partial/tool_error
and candidate identity consistent
~~~

废止 high<=2 作为 ready-for-rtl 放行条件。它可以保留为 advisory harness compatibility 指标，但不能作为项目 release gate。

### 9.3 Mutation 不是数量竞赛

mutation matrix 按 invariant family，而非历史 finding 数量：

| Family | 典型 mutation |
|---|---|
| Enumeration | 删除未在 manifest 的对象、添加 ghost object |
| Connectivity | 删除 sink、删除 driver、交换方向、错 domain |
| Width | +/-1、字段丢失、sum 保持但 field permutation |
| Authority | duplicate canonical、stale live sibling |
| FSM | dead terminal、priority swap、counter unreachable |
| Transaction | response deletion、double response、late response |
| CDC/reset | missing synchronizer、epoch basis swap、reset mismatch |
| RAS | missing producer leg、wrong code、unauthorized clear |
| Traceability | orphan requirement、verification status inflation |
| Review input | truncation、missing file type、candidate mismatch |

mutation coverage 必须报告分母，并包含 gate 自身盲点 mutation。

## 10. bb-spec-review 重构

### 10.1 Manifest-driven input

review 不再自行 glob。由 integrator/release 生成 review_input_manifest.json：

- exact candidate_id；
- 文件 path、sha256、type、authority status；
- required/optional；
- line/section index；
- generated/legacy/tombstone classification；
- expected object counts；
- scripts 与 evidence；
- frozen RTL boundary references。

### 10.2 全格式、无静默截断

必须覆盖：

- Markdown；
- YAML；
- JSON；
- RDL；
- SystemVerilog interface skeleton；
- SVA templates；
- Python gate/model scripts；
- CBB manifests；
- review/fix change index。

大文件按结构化 section/chunk 分片，并在 coverage report 中证明 100% byte/section coverage；禁止前 3000 字符截断。

### 10.3 Reviewer 分 lane，但主 reviewer 必须复现 HIGH+

推荐 lanes：

1. requirements/provenance/governance；
2. module/interface/connectivity；
3. transaction/FSM/counter；
4. clock/reset/CDC/epoch；
5. RAS/security/DFT；
6. quantitative/PPA/physical boundary；
7. gate/mutation/release integrity。

lane 只读且不共享结论。主 reviewer 对每个 CRITICAL/HIGH live reproduce，不能直接拼接 subagent 输出。

### 10.4 Structured finding

~~~yaml
finding_id: ARCH-RV-0042
severity: high
category: connectivity
candidate_id: ARCH-C0007
object_ids: [CONN-EPOCH-M09]
evidence:
  - path: architecture/contracts/modules/M09.yaml
    pointer: /ports/17
  - path: architecture/contracts/modules/M05.yaml
    pointer: /ports
invariant: "Every required output has at least one legal sink"
reproduction: "graph query ..."
owner_package: ARCH-WP-M09-M05
blocking: true
status: open
~~~

### 10.5 Review 与 fix 分轮

- review artifact immutable；
- fix round 生成新 candidate；
- fix report 不改变旧 review verdict；
- 新 candidate 必须 fresh review；
- review 的唯一 repo write 是 review artifact；
- readiness 由 release fan-in 计算，不由自然语言 summary 决定。

## 11. Hook、权限与安全精进

### 11.1 新增 architecture hooks

| Hook | Matcher | 作用 |
|---|---|---|
| architect-agent-allowlist | Agent | coordinator 只能 spawn bba-arch-* |
| architect-bash-runner-policy | Bash | 仅允许 architecture control scripts |
| architect-write-scope | Write/Edit | worker 只能写 package paths |
| architect-stage-artifact-check | Write/Edit/PostToolUse | report 必须 schema-valid、identity 一致 |
| architect-fanin-check | ready-for-rtl write | release fan-in 必须 pass |
| architect-promotion-check | canonical path write | 仅 release promoter 可更新 |
| architect-freeze-digest | released candidate | handoff 后 exact bytes 不可漂移 |
| architect-subagent-stop | SubagentStop | package report 完整、lease 释放 |

### 11.2 修正现有 hooks

#### validate-input

- prompt parser 只做兼容；
- 主入口消费 architecture_start_request；
- 失败不在 active handoff 根目录留下误导文件；
- 记录 correlation_id 和 state；
- parsed idea 由 contract stage 输出，不由 entry hook隐式判断完成。

#### change-propagate

变化源扩大到：

- idea；
- PRD；
- arch_spec；
- RDL/YAML；
- module contracts；
- generator；
- gate/model scripts；
- user decision。

使用 dependency graph 精确 invalidation，不只盯 mas.json。

#### freeze

ready-for-rtl 后对 canonical architecture sources 的直接写入应 hard block，除非：

- active arch-needs-fix；
- state 已进入 rework；
- old handoff closed；
- candidate invalidated。

#### lesson

producer artifact missing/corrupt 不应 fail-open。lesson 是 release 条件之一，但必须和 schema、fanin、candidate 一起检查。

### 11.3 最小权限

推荐：

- coordinator：无 Write/Edit；受限 Bash；Agent；
- author worker：Write/Edit，无 Bash 或仅 deterministic validator；
- static worker：Read/Grep/受限 Bash，无 Write/Edit；
- reviewer：Read/Grep/Glob，无 Bash/Write/Edit；
- release worker：受限 Bash，无手工 Write/Edit；
- 所有 worker 禁止嵌套 spawn。

## 12. Knowledge 与 evidence provenance

### 12.1 local-only policy 必须在所有 skills 一致

bb-prd 与 bb-arch 中的 WebSearch/GitHub/parallel-search 路径应：

- 从 core architecture flow 删除；或
- 单独建 optional retrieval worker，并要求用户启用；
- 默认只使用本地 primary/high-quality sources；
- 不可在无工具时静默换成未经治理的 CLI。

### 12.2 Retrieval manifest

每个采用的知识记录：

~~~yaml
query: "HIPI replay CRC9"
source:
  path: wiki/protocols/chiplet/hipi-protocol.md
  class: internal-derived
  last_verified: 2026-07-09
decision: used
applies_to: [M11]
authority_effect: none
derived_claims:
  - "candidate pattern only; project profile remains canonical"
~~~

### 12.3 Lesson promotion

worker 只提出 lesson_candidates；release worker 去重、验证 source、写 wiki、重建 catalog。避免多个 worker 并发写 wiki 和 catalog。

## 13. Path 与 IO 合同统一

### 13.1 Canonical design paths

唯一 canonical：

~~~text
designs/设计名/
  idea/
  PRD.md
  arch_spec/
  mas/
  architecture/
  ADR/
  .handoff/
  .stale/
~~~

停止同时使用：

- prd/PRD.md；
- spec_arch/；
- spec_mas/；
- mas/mas.json 与 spec_mas 并行 authority。

短期兼容 adapter 可以读取 legacy paths，但必须输出 deprecation warning 和 migration report，不能形成第二 truth source。

### 13.2 Skills 不再拥有隐式路径

所有 skill 参数显式传入：

- design_root；
- input_manifest；
- output_root；
- candidate_id；
- work_package_id；
- profile；
- report_path。

skill 不自行搜索“最新目录”，不猜 project root，不隐式写共享 aggregate。

## 14. 失败分类与唯一回路

| Failure class | 唯一 owner | 行动 |
|---|---|---|
| INPUT_MISSING | contract | block input |
| USER_DECISION_REQUIRED | user | durable gate |
| REQUIREMENT_CONFLICT | PRD | PRD package rework |
| AUTHORITY_CONFLICT | system/integrator | authority rework |
| MODULE_CONTRACT_MISSING | module package | package rework |
| CONNECTION_CONFLICT | integrator + owner packages | typed change request |
| STATIC_CONTRACT_FAIL | owning package | bounded fix |
| REVIEW_BLOCKING | owning package | new candidate |
| TOOL_ERROR | runner/tool owner | tool retry |
| STALE_INPUT | coordinator | invalidate dependents |
| DOWNSTREAM_OBLIGATION_OPEN | release policy | allow only if blocking_stage later |
| FROZEN_BOUNDARY_CHANGE | user | escalate |
| ITERATION_PLATEAU | user | escalate |

一个 failure class 只能有一个 primary owner，避免多个 Agent同时修同一事实。

## 15. 分阶段实施路线

### Phase 0：冻结当前行为基线

目标：

- 不在 harness 重构中顺带修改任何设计规格；
- 固定 current harness、代表性 independent review、gate/mutation、schema 和 path baseline；
- 建立 regression fixtures；
- 明确 strict 0C/0H 是唯一 release predicate。

DoD：

- baseline manifest；
- 现有 command/agent/skill/hook IO matrix；
- known contradiction list；
- current design candidate digest；
- no hidden handoff。

### Phase 1：先修合同漂移

改动：

- command 不再承诺一次运行直接 ready-for-rtl；
- 统一 PRD.md、arch_spec、mas 路径；
- 统一 iteration limits；
- 删除 core flow 的 WebSearch/Agent 假设，或显式 capability gate；
- bb-spec-review pass 改 strict 0C/0H；
- 修 5/6 module file 契约；
- 明确 local-only retrieval。

DoD：

- command/agent/skills 路径和完成谓词一致；
- no impossible tool assumption；
- surface audit 新增跨 surface IO checks。

### Phase 2：Deterministic spine

新增：

- start request；
- flow state；
- event journal；
- stage envelope；
- work package；
- authority registry；
- candidate identity；
- runner；
- stale dependency graph。

DoD：

- 可中断/恢复；
- state 可从 journal rebuild；
- tool retry 与 design iteration 分离；
- coordinator 不依赖会话记忆。

### Phase 3：Worker split

先部署：

- contract；
- PRD；
- system；
- module；
- integrator。

使用小型 fixture 验证：

- write-scope；
- spawn allowlist；
- depth-1；
- disjoint package；
- aggregate sole writer。

### Phase 4：ACIR 与 generators

vertical slices：

1. RAS event/epoch；
2. control AXI-Lite/CSR；
3. memory AXI/CDC；
4. clock/reset/FSM/counter；
5. HIPI/TSV/DRAM；
6. DFT/security/PPA/traceability。

每 slice：

~~~text
authority
 -> strict schema
 -> ACIR objects
 -> generated views
 -> graph/static checks
 -> mutation
 -> independent review
~~~

### Phase 5：Architecture static gate

实现 AC-G0..G14，优先：

- authority uniqueness；
- port/connection reverse coverage；
- response path；
- counter reverse discovery；
- RDL source connectability；
- CDC/epoch basis；
- candidate/freshness；
- generated skeleton elaboration。

### Phase 6：Spec-review 重构

- manifest-driven；
- all formats；
- no truncation；
- structured findings；
- lane coverage；
- HIGH+ reproduction；
- review candidate identity；
- immutable review artifact。

### Phase 7：Release、hooks 与 handoff

- fan-in；
- release report；
- exact promotion；
- architecture bb-gate；
- lessons；
- user authorization；
- ready-for-rtl hook hard block；
- downstream MAS set ID + architecture release ID。

### Phase 8：复杂 chiplet canary 与 cutover

采用双轨：

- legacy Markdown 只读；
- ACIR canonical；
- generated Markdown 与 legacy diff；
- 下游 RTL 暂时双读并 cross-check；
- 达到 cutover criteria 后仅消费 release。

## 16. 具体文件改动清单

### 16.1 Agents

修改：

- .claude/agents/bba-architect.md

新增：

- bba-arch-contract.md
- bba-arch-prd.md
- bba-arch-system.md
- bba-arch-module.md
- bba-arch-integrator.md
- bba-arch-static.md
- bba-arch-review.md
- bba-arch-release.md

### 16.2 Commands

修改：

- .claude/commands/bba-architect.md

可新增：

- bb-architecture-status.md
- bb-architecture-gate.md
- bb-architecture-review.md
- bb-architecture-authorize-release.md

### 16.3 Skills

重构：

- bb-prd
- bb-arch
- bb-mas
- bb-spec-review
- bb-get-interface-template
- bb-capture-lesson
- bb-create/list/close-issue
- bb-gate

原则：skill 是 deterministic leaf capability，不再自行担当 orchestration。

### 16.4 Schemas/scripts/hooks

新增前述 architecture schemas，并新增：

- architecture_preflight.py
- architecture_state.py
- architecture_event_journal.py
- architecture_workgraph.py
- architecture_authority.py
- architecture_contract_ir.py
- architecture_graph_check.py
- architecture_counter_check.py
- architecture_transaction_models.py
- architecture_candidate.py
- validate_architecture_fanin.py
- assemble_architecture_release.py
- promote_architecture_candidate.py
- architecture_review_manifest.py
- architecture_mutation_runner.py

Hooks：

- architect-agent-allowlist；
- architect-bash-runner-policy；
- architect-write-scope；
- architect-stage-artifact-check；
- architect-fanin-check；
- architect-promotion-check；
- architect-subagent-stop。

### 16.5 Tests

必须新增：

- command/agent/skill IO contract tests；
- schema positive/negative fixtures；
- path canonicalization tests；
- state transition tests；
- journal corruption/rebuild tests；
- write-scope/spawn policy tests；
- graph conservation tests；
- counter reverse-discovery tests；
- review manifest full coverage tests；
- candidate tamper tests；
- stale propagation tests；
- handoff fail-closed tests；
- mutation family tests；
- complex-design canary regression。

## 17. Eval harness 与 cutover

### 17.1 对比组

| 组 | Flow |
|---|---|
| A | 当前 monolithic bba-architect |
| B | coordinator + workers，无 ACIR |
| C | coordinator + ACIR/static gate |
| D | 完整 target，包括 review/release/hooks |

### 17.2 Fixtures

至少包含：

- minimal single-clock peripheral；
- dual-clock AXI bridge；
- CSR/RDL control plane；
- RAS event/epoch fan-in；
- complex multi-clock chiplet design；
- deliberately malformed idea；
- stale authority；
- duplicate canonical；
- missing sink/driver；
- dead counter；
- response-path deletion；
- review input truncation；
- candidate tamper。

### 17.3 指标

| Metric | 定义 |
|---|---|
| first-pass contract completeness | 首次集成时 population closure |
| blocking defect escape rate | review/RTL 才发现的 architecture defect |
| gate mutation recall | required mutation caught / total |
| false-green rate | machine pass 后 independent review 出 HIGH+ |
| stale survival rate | 上游变化后旧 PASS 未失效比例 |
| provenance completeness | claims with exact authority/evidence |
| recovery success | 中断后 state/journal 恢复 |
| human decision load | 真正需要用户裁决的问题数 |
| token/context efficiency | 每 package context 与总成本 |
| release reproducibility | candidate/release digest 重建一致 |

### 17.4 Cutover 判据

建议连续至少 3 个设计或 10 个 architecture candidates 满足：

- 0 false-ready handoff；
- strict 0C/0H；
- required mutation recall=100%；
- reverse coverage=100%；
- candidate tamper 100% 拒绝；
- stale propagation 100%；
- interrupted runs 100% 可恢复；
- complex-design canary 不再出现已建模 defect family 的新 escape。

## 18. Definition of Done

### 18.1 Harness 实施完成

- command/agent/skill/path/tool contract 一致；
- coordinator 无直接规格写权限；
- workers depth-1 且 write sets 可执行；
- architecture schemas strict；
- state/journal/workgraph/candidate/fanin/release 落地；
- bb-gate 支持 architecture；
- spec-review manifest-driven、全格式、无截断；
- hooks fail-closed；
- local knowledge provenance 完整；
- regression/mutation/eval 通过。

### 18.2 单次 architecture release 完成

- entry request 与 user decisions 固定；
- PRD/ARCH/MAS/ACIR exact candidate；
- all authorities unique；
- all populations 100% reverse-covered；
- static gate 无 unknown/partial/tool_error；
- mutation requirements 全 caught；
- independent review 0C/0H；
- fan-in identity 一致；
- no stale；
- lessons closed；
- user explicitly authorizes；
- exact release promoted；
- handoff 引用 architecture_release_id、candidate_id、mas_set_id 和 hashes。

## 19. 优先级 Backlog

### P0：阻止继续 false-ready

1. ready-for-rtl 前加 architecture release check；
2. strict predicate 固定为 0C/0H；
3. stock bb-spec-review 禁止截断，纳入 YAML/JSON/RDL/scripts；
4. command/agent/skills canonical paths 对齐；
5. 已复现的 false-green defect families 加 regression；
6. counter/port/output reverse coverage；
7. user gate 持久化。

### P1：建立确定性控制平面

1. stage envelope/state/journal；
2. work package/ownership；
3. candidate/fanin/release；
4. architecture hooks；
5. strict schemas；
6. review report schema；
7. stale dependency graph。

### P2：ACIR 与自动生成

1. authority registry；
2. module/connection/transaction contracts；
3. generated Markdown/SV/SVA；
4. interface skeleton elaboration；
5. full mutation families；
6. downstream release binding。

### P3：效率与规模

1. retrieval slices；
2. incremental invalidation；
3. package parallelism；
4. context budgets；
5. benchmark dashboard；
6. multi-design canary。

## 20. 需要冻结的设计决策

实施前应明确：

1. bba-architect 是否改为无 Write/Edit coordinator；
2. architecture strict gate 是否统一为 0C/0H；
3. canonical path 是否只保留 PRD.md/arch_spec/mas；
4. ACIR 是否成为下游 machine authority；
5. Markdown 是否逐步转为 generated view；
6. user gate 是否使用 durable decision artifacts；
7. architecture candidate/release 是否采用 exact-byte promotion；
8. local-only retrieval 是否禁止 core flow WebSearch；
9. architecture scripts 是否统一通过 BB_CAD_PYTHON runner；
10. 复杂设计作为首个 canary，还是先用小 fixture。

推荐答案依次是：是、是、是、是、是、是、是、是、是、先小 fixture 后复杂设计。

## 21. 风险与控制

| 风险 | 控制 |
|---|---|
| Worker 数量增加导致复杂度 | depth-1、固定角色、work package、单一 coordinator |
| ACIR 迁移引入新漂移 | vertical slice、双轨 diff、generated views |
| Schema 过严阻塞演进 | schema version + explicit extension points，不用 additionalProperties=true |
| Gate 自身再现盲点 | reverse coverage、mutation of discovery、independent review |
| Context 成本上升 | retrieval slice、section manifest、worker-specific input |
| Review token 过大 | structured chunking + 100% section coverage，不截断 |
| Legacy skills 继续写旧路径 | compatibility adapter + deprecation gate |
| Hooks 误拦截 | temp workspace fixtures、correlation id、typed reason |
| User gate 过多 | 只升级真正 decision，不把 validation failure丢给用户 |
| Architecture 越权到 signoff | obligation registry 和 evidence class |

## 22. 检索日志

~~~yaml
retrieval_log:
  task: "审计 bba-architect 全部 Claude Code 设计流程并重写精进发展指导"
  date: "2026-07-14"
  location: "Chiplet_Server:/home/s8/Babel"
  methods:
    - "SSH read-only file inspection"
    - "line-numbered source reading"
    - "schema and script comparison"
    - "live harness audit invocation"
    - "representative architecture false-green evidence review"
  primary_sources:
    - ".claude/agents/bba-architect.md"
    - ".claude/commands/bba-architect.md"
    - ".claude/settings.json"
    - ".claude/skills/bb-prd/SKILL.md"
    - ".claude/skills/bb-arch/SKILL.md"
    - ".claude/skills/bb-mas/SKILL.md"
    - ".claude/skills/bb-spec-review/SKILL.md"
    - ".claude/skills/bb-spec-review/scripts/*.py"
    - ".claude/schemas/idea.schema.json"
    - ".claude/schemas/mas.schema.json"
    - ".claude/hooks/bb-hook-validate-input-schema.sh"
    - ".claude/hooks/bb-hook-write-arch-freeze-check.sh"
    - ".claude/hooks/bb-hook-change-propagate.sh"
    - ".claude/hooks/bb-hook-handoff-lesson-check.sh"
    - ".claude/agents/bba-guru-rtl.md"
    - ".claude/schemas/rtl_stage_envelope.schema.json"
    - ".claude/schemas/rtl_flow_state.schema.json"
    - ".claude/schemas/rtl_work_package.schema.json"
  secondary_sources:
    - ".claude/references/harness_architecture.md"
    - ".claude/references/project_directory_architecture.md"
    - ".claude/references/knowledge_source_policy.md"
    - ".claude/references/local_learning_mode_architecture.md"
    - "doc/cadence_harness/harness_audit.md"
    - "doc/cadence_harness/bba-guru-rtl-audit-and-optimization-development-plan.md"
  gaps:
    - "目标 architecture schemas/scripts/hooks 尚未实现"
    - "尚未对目标方案运行 end-to-end canary"
    - "尚未验证 ACIR 与所有 downstream skill 的兼容迁移"
~~~

## 23. 关键远端证据定位

| 结论 | 证据 |
|---|---|
| Agent 无 Bash/Agent | .claude/agents/bba-architect.md:5,15-19 |
| 三次 user gate | .claude/agents/bba-architect.md:28,76-90 |
| Canonical path 声明 | .claude/agents/bba-architect.md:64-74 |
| local-only knowledge | .claude/agents/bba-architect.md:46-62；knowledge_source_policy.md:21-23 |
| PRD legacy path/WebSearch | bb-prd/SKILL.md:75,89,109-110,189 |
| ARCH legacy path/Agent | bb-arch/SKILL.md:62,74,82,93,175 |
| MAS split paths | bb-mas/SKILL.md:83,103-109,152 |
| Agent no-Bash 但 MAS hash 需 runner | bb-mas/SKILL.md:254-263,291 |
| Review 宽松 predicate | bb-spec-review/SKILL.md:31-42,59-69,80-93 |
| Review 文件截断 | bb-spec-review/scripts/build_prompt.py:6-17 |
| Review runner 未执行模型 | bb-spec-review/scripts/run_review.py:7-22 |
| Review parser 不解析 severity | bb-spec-review/scripts/parse_spec_review.py:5-12 |
| idea schema 过浅 | idea.schema.json:6-45 |
| mas schema 过浅 | mas.schema.json:6-36,74-118 |
| architecture 无 bb-gate domain | bb-gate/SKILL.md:3-7,43-78 |
| freeze 仅 warning | bb-hook-write-arch-freeze-check.sh:2-26 |
| stale 只识别 mas.json | bb-hook-change-propagate.sh:15-22 |
| lesson hook missing/corrupt fail-open | bb-hook-handoff-lesson-check.sh:42-65 |
| RTL 确定性参照 | bba-guru-rtl.md:11-23,55-84,106-197 |

## 24. Caveats / Unknowns

- 本文没有修改 Chiplet_Server 的 harness 或 design 文件。
- 远端 worktree 是 mutable live state，后续提交可能使行号变化。
- 目标 Agent 拓扑、schemas、hooks、ACIR 和 gate 均为 proposed。
- 没有运行目标 architecture flow 的 end-to-end prototype。
- 物理 PLL、HIPI PHY、TSV/package、PPA、CDC/STA/IR/EM 仍需下游证据。
- architecture contract 的“完整”是有限 scope 下的对象/关系/obligation 闭包，不是对无限时序空间的绝对证明。

## 25. 最终建议

当前不应继续通过扩大 bba-architect Prompt 或追加更多 C24/C25 式检查来追求收敛。优先级应是：

1. 先把 architecture stage 升级为可恢复的 deterministic control plane；
2. 把 canonical facts 从手工 Markdown 复制迁移到 authority registry + ACIR；
3. 强制每个 gate 报告 population 与 reverse coverage；
4. 把 builder、static、review、release 分离；
5. 用 candidate/fan-in/exact promotion 绑定所有证据；
6. 以已复现的 architecture defect families 作为 regression 和 mutation seed；
7. strict 0C/0H 且用户单独授权后才允许 ready-for-rtl。

只有完成这些机制，bba-architect 才从“高质量架构写作 Agent”发展为“能稳定交付可执行 architecture contract 的工程 harness”。

## 26. 远端实施启动包

本节把本文从“发展规划”收敛为可执行的 harness 改造入口。它不授权立即修改任何设计规格，也不授权在一个变更集中同时重写 Agent、schemas、hooks 与全部 skills。

### 26.1 启动前冻结

实施负责人首先创建只读 baseline manifest，至少固定：

- 当前 .claude/agents、commands、skills、hooks、schemas、scripts 的文件清单与 SHA-256；
- bba-architect command/agent/skill IO matrix；
- 当前 harness audit JSON；
- 代表性 independent review artifact 与 architecture candidate 输入集合；
- 当前 architecture gate、mutation suite 与 freshness evidence 的 exact bytes；
- 当前 open handoffs、stale markers 与 dirty-worktree 状态；
- BB_CAD_PYTHON、Claude Code surface、jsonschema/systemrdl runtime。

冻结动作只记录现状，不清理、不 reset、不提交设计文件。

### 26.2 推荐实施分支与变更边界

建议在独立 feature branch 上按以下 change sets 推进：

| Change set | 内容 | 禁止混入 |
|---|---|---|
| ARCH-H0 | command/agent/skill/path/predicate 对齐 | ACIR、worker split |
| ARCH-H1 | schemas、state、journal、runner | 设计规格修复 |
| ARCH-H2 | coordinator 与 worker allowlist/write-scope | gate 语义扩展 |
| ARCH-H3 | authority registry、ACIR、generators | ready-for-rtl promotion |
| ARCH-H4 | architecture static gate 与 mutations | independent review implementation |
| ARCH-H5 | review manifest、review reports、fan-in | 设计 RTL |
| ARCH-H6 | release、hooks、handoff、downstream binding | physical signoff claims |
| ARCH-H7 | complex-design canary migration | frozen RTL 修改 |

每个 change set 必须可独立回滚，且有升级前后 fixture 对比。

### 26.3 第一个可合并变更

第一个变更只做合同对齐，不引入多 Agent：

1. canonical paths 固定为 PRD.md、arch_spec/、mas/；
2. command 不再承诺单次 invocation 自动 handoff；
3. strict gate 固定为 CRITICAL=0 且 HIGH=0；
4. PRD/ARCH/MAS/review 的 iteration policy 统一；
5. stock review 禁止静默截断，并输出真实 coverage；
6. local-only retrieval policy 在三个 skills 中一致；
7. harness audit 新增 command-agent-skill IO contract checks；
8. 为现有行为建立 negative fixtures。

该变更完成前，不启动 worker split。否则会把现有矛盾复制到更多 Agent。

### 26.4 Bootstrap 验证命令族

具体 CLI 参数以实现时 scripts 的 help 为准，但必须形成以下稳定命令族：

~~~text
architecture_preflight.py check
architecture_state.py init|status|invalidate|rebuild
architecture_event_journal.py append|verify|rebuild
architecture_workgraph.py build|lease|complete|release|status
architecture_contract_ir.py build|validate
architecture_static_gate.py run
architecture_mutation_runner.py run
architecture_review_manifest.py build|verify-coverage
validate_architecture_fanin.py
assemble_architecture_release.py
promote_architecture_candidate.py
~~~

所有 Python 命令必须通过 BB_CAD_PYTHON；所有输出必须带 candidate_id、schema_version、started_at、ended_at、status 和 deterministic digest。

### 26.5 Stop-the-line 条件

出现以下任一情况立即停止 promotion：

- command、agent、skill 对 path 或 pass predicate 不一致；
- schema additionalProperties 意外放开；
- report status 为 unknown、partial 或 tool_error；
- input/output/candidate identity 不一致；
- population checked 小于 population discovered；
- reverse coverage 未执行；
- negative mutation 未触发预期失败；
- reviewer input 有未声明截断或未读文件；
- builder 与 reviewer 使用不同 candidate；
- active handoff 与 needs-fix 同时存在；
- frozen RTL 或 design authority 被 harness 重构意外修改；
- architecture release 依赖未授权 user decision。

### 26.6 回滚

回滚单位是 change set，不是手工挑文件：

- 保留 legacy bba-architect 作为 feature flag fallback；
- 新 architecture runtime 默认 shadow mode，不写 canonical PRD/ARCH/MAS；
- shadow 输出进入 architecture/candidates，不进入 handoff；
- 新旧输出做 exact diff 与 semantic diff；
- 任一 canary false-green、false-block 或 state corruption，关闭新 runtime，保留 evidence；
- 不通过 git reset 或删除用户设计恢复。

### 26.7 第一次 cutover 会议需要裁决

实施前只需冻结五项：

1. coordinator 是否永久无 Write/Edit；
2. strict 0C/0H 是否为唯一 ready-for-rtl predicate；
3. ACIR 是否成为下游 machine authority；
4. user decisions 是否全部持久化；
5. shadow-mode canary 的通过窗口和退出条件。

其余实现细节应由 schemas、fixtures 和 evidence 驱动，不应再次变成开放式 Prompt 讨论。

### 26.8 上传后文档身份

远端 canonical human-facing 路径：

~~~text
/home/s8/Babel/doc/cadence_harness/
  bba-architect-audit-and-optimization-development-plan.md
~~~

本文进入远端后仍是 proposed development guidance，不自动成为 .claude runtime policy。只有经过独立 review、决策冻结和分阶段变更后，相关条款才应迁移到 Agent、skills、schemas、hooks 和 scripts。
