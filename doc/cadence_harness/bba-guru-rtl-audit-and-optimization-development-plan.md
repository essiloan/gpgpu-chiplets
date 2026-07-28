---
title: "bba-guru-rtl 全面审计、优化发展与多 Subagent 实施规划"
type: design-note
status: proposed
decision_status: recommended-for-staged-implementation
implementation_readiness: blocked-until-stage-0-false-green-fixes
created: 2026-07-12
updated: 2026-07-12
scope: "Babel cadence_harness RTL orchestration, source ownership, static-analysis evidence, candidate release, and subagent decomposition"
confidence: high
evidence_status: "static architecture audit, live server capability probes, minimal RTL tool smoke tests, local ECC pattern review, and official/company/community-source review; no complete gpgpu_chiplets RTL generation-to-handoff run executed"
source_links:
  - "local:.claude/agents/bba-guru-rtl.md"
  - "local:.claude/commands/bba-guru-rtl.md"
  - "local:.claude/settings.json"
  - "local:.claude/cadence-harness.json"
  - "local:.claude/schemas/rtl_artifact.schema.json"
  - "local:.claude/schemas/mas.schema.json"
  - "local:.claude/skills/bb-rtl-coder/SKILL.md"
  - "local:.claude/skills/bb-check-lint/SKILL.md"
  - "local:.claude/skills/bb-check-cdc/SKILL.md"
  - "local:.claude/skills/bb-code-review/SKILL.md"
  - "local:.claude/skills/bb-find-module-deps/SKILL.md"
  - "local:.claude/skills/_gate_common/gate_runner.py"
  - "local:.claude/hooks/bb-hook-validate-input-schema.sh"
  - "local:.claude/hooks/bb-hook-write-arch-freeze-check.sh"
  - "local:.claude/hooks/bb-hook-validate-bash-cmd.sh"
  - "local:.claude/hooks/bb-hook-change-propagate.sh"
  - "local:.claude/hooks/bb-hook-handoff-lesson-check.sh"
  - "local:.claude/hooks/bb-hook-pipeline-advance.sh"
  - "local:designs/gpgpu_chiplets/mas/mas.json"
  - "local:designs/gpgpu_chiplets/rtl/gpgpu"
  - "local:designs/gpgpu_chiplets/rtl/dram"
  - "local:designs/gpgpu_chiplets/cbb/rtl"
  - "local:designs/gpgpu_chiplets/idea"
  - "local:wiki/codingstyle"
  - "local:wiki/cbb"
  - "local:wiki/lessons"
  - "local:doc/cadence_harness/bba-guru-synthesis-multi-subagent-refactor-analysis-and-plan.md"
  - "local:doc/cadence_harness/bba-guru-pd-multi-subagent-refactor-analysis-and-plan.md"
  - "url:https://code.claude.com/docs/en/sub-agents"
  - "url:https://code.claude.com/docs/en/hooks"
  - "url:https://github.com/anthropics/claude-code/releases/tag/v2.1.172"
  - "url:https://github.com/anthropics/claude-code/releases/tag/v2.1.195"
  - "url:https://www.anthropic.com/engineering/building-effective-agents"
  - "url:https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents"
  - "url:https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents"
  - "url:https://www.anthropic.com/engineering/harness-design-long-running-apps"
  - "url:https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents"
  - "url:https://www.anthropic.com/engineering/writing-tools-for-agents"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/chipstack-ai-superagent.html"
  - "url:https://www.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/system-design-verification/choosing-right-superlint-technology-rtl-code-signoff-wp.pdf"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "url:https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/rtl-analysis/joules-rtl-design-studio.html"
  - "url:https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://chipsalliance.github.io/verible/README.html"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://sv-lang.com/command-line-ref.html"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
topic_tags:
  - area/rtl
  - area/digital-ic-design
  - area/eda-tools
  - concept/claude-code-subagent
  - concept/harness-engineering
  - concept/evidence-driven-flow
  - concept/systemverilog
  - concept/static-analysis
  - concept/source-ownership
  - concept/candidate-revision
  - concept/cdc-rdc
  - concept/cadence
  - status/design-relevant
---

# bba-guru-rtl 全面审计、优化发展与多 Subagent 实施规划

## 0. 文档定位

本文对服务器 `/home/s8/Babel/.claude/agents/bba-guru-rtl.md` 及其 command、skills、scripts、schemas、gates、hooks、设计输入、源码树和本地知识库进行系统审计，回答以下问题：

1. 当前 `bba-guru-rtl` 是否仍需要优化发展；
2. 问题主要来自 prompt 长度、职责跨度、工具调用、源码 ownership，还是证据链；
3. 当前 JasperGold/Xcelium lint 路径是否能支撑 `lint_clean` 声明；
4. 如何保护 `gpgpu_chiplets` 已冻结的 Ventus GPGPU RTL，同时允许 DRAM 黑箱 RTL 和顶层集成 RTL 在授权边界内演进；
5. 是否应拆分为多个 subagent，拆成哪些职责闭合的角色，哪些步骤不应拆分；
6. 如何让 MAS、源码集合、compile profile、lint 结果、review 结果和最终 handoff 绑定到同一不可混淆的 RTL candidate；
7. 如何在 Claude Code `2.1.195` 下实现 bounded nested subagent、严格写入边界、失败恢复和 deterministic fan-in；
8. 如何用可复现 eval 证明新架构优于现有单体 agent，而不是仅增加 orchestration 复杂度。

本文是优化与重构提案，不表示 `.claude` 运行资产已按本提案完成改造。本轮仅在最小 SystemVerilog fixture 上执行 JasperGold/Xcelium/Slang 定向探针，没有运行完整 `gpgpu_chiplets` RTL 生成、lint、review 和 handoff 流程。因此：

- 已复现的工具错误按服务器事实陈述；
- 静态审计发现按代码当前行为陈述；
- 对完整设计 runtime、token、license minute 和 pass rate 不虚构数值；
- 所有预期收益必须通过第 18 节 eval 后才能转为已验证结论。

## 1. 结论先行

### 1.1 总体判断

`bba-guru-rtl` **确实需要进一步精进，而且应优先处理 P0 正确性问题，再实施多 subagent 重构**。当前首要矛盾不是 161 行 agent Markdown 过长，而是单一上下文同时承担输入冻结、知识检索、RTL 生成、依赖分析、file list、lint、自动修复、人工式 code review、artifact 聚合、经验回写和 handoff；与此同时，机器 gate 对关键结论的验证远弱于 prompt 声明。

| 判断维度 | 结论 | 直接证据 |
| --- | --- | --- |
| Prompt 长度 | 可管理，不是根因 | `bba-guru-rtl.md` 161 行；真正复杂度分散在多个 skills/scripts。 |
| 职责跨度 | 过宽 | 同一 agent 既生成代码又评价代码、修复代码并决定 release。 |
| 输入契约 | 分裂 | agent 使用 `designs/<name>/mas/`，`bb-rtl-coder` 仍要求旧的 `spec_mas/`。 |
| 源码 ownership | 仅为文字约束 | frozen/vendor 不可改只写在 prompt；hook 主要告警，Bash 还能绕过 Write/Edit。 |
| Lint 正确性 | 存在 P0 false-green | Jasper/Xrun 均可 rc=1，而 parser 输出 `status=ok, clean=true`。 |
| Jasper 流程 | 当前 deck 不可用 | headless 缺 `-batch`；`checklint` 不是当前 Jasper Superlint 命令；Bash 变量未传给 Tcl。 |
| Xcelium fallback | 当前命令不可用 | renderer 使用不存在的 `-xmlibdir`；服务器 `xrun` 实际支持 `-xmlibdirname`。 |
| File list | 实现与文档不符 | skill 声称递归发现；脚本实际先读取已存在的 file list，再用 regex 排序。 |
| Review | 不是完整可执行 evaluator | prompt builder 不读取 RTL 内容，MAS 截断 5000 字符，缺少文档所述 runner。 |
| Artifact/gate | 证据不足 | `lint_clean` 是单 boolean；gate 只校验其 truthiness、非空 modules/file_list 和 lesson。 |
| 多时钟域责任 | 边界过度后移 | formal CDC/RDC 可归 synthesis，但 RTL 阶段仍必须形成 crossing intent 与正确 CDC 结构。 |
| 是否拆分 | 是，分阶段进行 | 推荐 `1 coordinator + 6 worker types`，其中 implementer 可按不相交 work package 多实例 fan-out。 |

最重要的结论是：**当前流程能够产生“看起来完整”的 handoff，但尚不能机器证明该 handoff 来自成功的编译、顶层 elaboration 和有效的 Superlint 分析。** 在此状态下直接增加 subagent 数量会放大错误传播和状态混淆。

### 1.2 推荐目标拓扑

保留外部入口 `/bba-guru-rtl` 和 agent 名称 `bba-guru-rtl`，将其收敛为 coordinator；新增六类 worker：

1. `bba-rtl-contract`
2. `bba-rtl-implementer`，按不相交 work package 重复实例化
3. `bba-rtl-integrator`
4. `bba-rtl-static`
5. `bba-rtl-review`
6. `bba-rtl-release`

```mermaid
flowchart LR
    A["MAS + architecture + ownership"] --> C["bba-guru-rtl coordinator"]
    C --> K["bba-rtl-contract"]
    K --> W1["implementer W1"]
    K --> W2["implementer W2"]
    K --> WN["implementer Wn"]
    W1 --> I["bba-rtl-integrator"]
    W2 --> I
    WN --> I
    I --> S["bba-rtl-static"]
    I --> R["bba-rtl-review"]
    S --> F["bba-rtl-release"]
    R --> F
    F -->|pass| H["ready-for-verification"]
    S -->|owned finding| C
    R -->|owned finding| C
```

拆分原则：

- coordinator 管调度和状态，不直接改 RTL；
- contract worker 冻结输入、ownership、profiles 和 work graph；
- implementer 只改被分配的非重叠文件；
- integrator 是系统顶层和 canonical source manifest 的唯一写 owner；
- static worker 只执行 deterministic tools，不修代码；
- review worker 独立评价，不修代码；
- release worker只做 fan-in、精确哈希校验和原子 promotion；
- finding 返回原 implementer，不设置一个可与原作者竞争写入的通用 fixer。

### 1.3 拆分前必须完成的 Stage 0

| ID | 严重度 | 当前缺陷 | 必须完成的封堵 |
| --- | --- | --- | --- |
| RTL-S0-01 | P0 | 非零 tool return code 仍可能得到 `clean=true` | runner/parser 对任何非零退出、fatal setup、无 completion evidence 一律 fail-closed。 |
| RTL-S0-02 | P0 | Jasper 以 GUI 模式启动，headless 失败 | 使用 `-batch`，并增加 display/proxy/session-server negative fixtures。 |
| RTL-S0-03 | P0 | Tcl 使用无效 `checklint/report_checklint` | 改为当前版本验证过的 `check_superlint` 流程。 |
| RTL-S0-04 | P0 | Bash `SRC_FILES/TOP_MODULE` 未进入 Tcl 环境 | renderer 直接生成 Tcl `analyze/elaborate` 参数，或用结构化 config 渲染。 |
| RTL-S0-05 | P0 | Xrun 使用无效 `-xmlibdir` | 改为 live help 验证的选项，并设 compile/elaboration completion gate。 |
| RTL-S0-06 | P0 | 冻结 GPGPU core 仅靠 prompt 保护 | 增加 machine-readable ownership manifest、pre-write hard block 和 release digest check。 |
| RTL-S0-07 | P0 | `mas/` 与 `spec_mas/` 输入根分裂 | 统一为当前设计树的 `mas/`，删除旧路径假设并加迁移兼容测试。 |
| RTL-S0-08 | P0 | `rtl_artifact` 可由单 boolean 伪造 clean | 升级 schema、deterministic assembler 和 evidence-aware gate。 |
| RTL-S0-09 | P1 | file-list 脚本不能从源码树生成 canonical compilation unit | 建 source-set/profile 驱动的 compiler-aware source manifest。 |
| RTL-S0-10 | P1 | review skill 文档与实现不一致 | 在真实 evaluator 落地前降级为 non-gating，不得声称 mandatory review 已执行。 |
| RTL-S0-11 | P1 | RTL 阶段完全回避 CDC | 增加 structural crossing inventory、clock/reset intent 和 approved CDC primitive 检查。 |
| RTL-S0-12 | P1 | CBB 说明文档被当成可复制实现来源 | 绑定 `cbb/rtl` 具体文件、版本、digest、license、参数和接口 contract。 |
| RTL-S0-13 | P1 | Bash 可绕过 Write/Edit hook | EDA/生成命令只允许 approved runner；hook、runner 和路径权限三层收敛。 |
| RTL-S0-14 | P1 | handoff hook 允许 producer artifact 缺失 | handoff 必须依赖已存在且 fan-in pass 的 release report。 |

### 1.4 应拆与不应拆的边界

应拆：

- 输入契约与代码实现；
- 代码实现与独立评价；
- 分区实现与系统顶层集成；
- 设计修改与 EDA/static evidence；
- candidate 生成与 candidate promotion。

不应拆：

- 不把每个 module 建成一种 agent 类型；同一 `bba-rtl-implementer` 按 work package 重复调用即可；
- 不把 syntax、compile、elaborate、Superlint 每条命令拆成 agent；它们是 static worker 内的 profile steps；
- 不把 parser、renderer、report assembler 建成 agent；它们必须是 deterministic scripts；
- 不把每次修复交给不同 fixer；finding 回到拥有相应写集的 implementer；
- 不把 formal CDC/RDC signoff 移到 RTL agent；RTL 只负责 intent 与结构前置证据；
- 不在缺少实测收益前启用 agent teams 或超过两层 nested depth。

## 2. 调研方法与证据边界

### 2.1 已审核的服务器资产

本轮直接读取并交叉核验：

- `bba-guru-rtl` agent 与 command；
- `bb-rtl-coder`、`bb-check-lint`、`bb-check-cdc`、`bb-code-review`、`bb-find-module-deps`；
- lint renderer、runner、parser 和 Jasper Tcl deck；
- RTL artifact schema 与 shared gate runner；
- MAS schema、MAS output freshness verifier；
- input schema、architecture freeze、Bash validation、change propagation、lesson/handoff、pipeline advance hooks；
- `settings.json`、`cadence-harness.json` 和 cadence environment；
- `gpgpu_chiplets` MAS、GPGPU/DRAM RTL、CBB RTL、idea 和 run/tree 状态；
- `wiki/codingstyle`、`wiki/cbb`、`wiki/lessons` 以及相关 RTL/verification/synthesis 知识；
- 同目录 ECC harness 中 agent construction、iterative retrieval、eval harness、verification loop 和 orchestration patterns；
- 已完成的 synthesis/PD multi-subagent 报告，用于保持跨阶段 state、candidate 和 evidence 语义一致。

### 2.2 Live capability 与最小工具探针

截至 2026-07-12，服务器探针得到：

| 能力 | 服务器事实 |
| --- | --- |
| Claude Code | `2.1.195` |
| Babel Python | `/home/s8/Babel/.venv/bin/python`, Python `3.9.22` |
| JasperGold | `2026.03 FCS` |
| Xcelium | `26.03-a081` |
| Slang | `11.0.0+...` |
| Native Icarus Verilog | `/home/s8/.local/bin/iverilog`, `13.0` |
| Native Verilator | `/home/s8/.local/bin/verilator`, `5.050` |

本报告涉及 Python 的服务器探针均使用 Babel `.venv` Python。Icarus Verilog 和 Verilator 不作为本提案的 Cadence RTL 主 gate；若后续 verification profile 选用它们，只能显式调用上述用户 `s8` 原生路径，不得静默调用 conda、container 或其他 PATH shadow binary。

### 2.3 证据等级

| 等级 | 定义 | 本文用法 |
| --- | --- | --- |
| E0 | live server 执行与原生日志 | 判定当前 lint false-green、命令兼容性和工具版本。 |
| E1 | 当前 harness 代码/配置 | 判定实际控制流、schema、gate、hook 和权限。 |
| E2 | 项目 MAS/RTL/CBB/wiki/doc | 判定设计规模、冻结边界、多时钟域和本地约束。 |
| E3 | 官方产品/标准/项目文档 | 判定工具能力域、Claude Code 运行语义、SV 方法学。 |
| E4 | 高质量社区经验 | 补充 style、lint 和可维护性实践，不作为产品 capability 唯一证据。 |
| E5 | 本文工程推导 | 目标架构、迁移顺序和 eval 设计；必须经实施验证。 |

### 2.4 证据边界

- Cadence 官网说明某产品具备某能力，不等于服务器已经安装对应 app/license；能力必须通过 capability probe。
- binary 存在或 `-version` 成功，不等于具体 app、option、license 和 headless session 可工作。
- tool return code 为 0 不自动等于分析有效；必须同时检查 completion marker、report、analyzed source count 和 fatal setup diagnostics。
- 静态 lint 不等于 simulation、formal proof、CDC/RDC signoff、synthesis closure 或 silicon readiness。
- ECC 是可借鉴的 harness pattern，不是 Cadence 工具行为或数字 IC signoff 的权威来源。
- 同 nominal frequency 的 clock roots 仍可能异步；只有共同生成关系和相位约束得到证明时才可视为 synchronous。

## 3. 当前 bba-guru-rtl 架构基线

### 3.1 Agent 合同

当前 frontmatter：

- model: `sonnet`；
- tools: `Read, Write, Edit, Grep, Bash, Skill, TaskCreate, TaskUpdate, TaskList`；
- 没有 `Agent`，因此当前定义无法执行多 subagent fan-out；
- 没有 `maxTurns`、`permissionMode`、preloaded `skills`、agent-local hooks、memory、background 或 isolation policy。

当前职责声明：

- upstream 为 architect，downstream 为 verification；
- 输入 `designs/<name>/mas/mas.json`；
- 输出分层 SystemVerilog、`rtl/file_list.f`、`rtl_artifact.json` 和 `ready-for-verification`；
- synthesis 拥有 SDC 与 CDC/RDC；
- lint 最多修三轮，全局修复上限十轮；
- 本地知识检索、CBB reuse 和 lesson capture 被嵌入主流程。

### 3.2 当前十步流程重建

| 步骤 | 当前行为 | 实际风险 |
| --- | --- | --- |
| 1 | 从 issue/handoff 取任务 | producer artifact 存在性不是硬门。 |
| 2 | 校验 MAS outputs freshness | 该部分相对成熟，但未绑定后续 candidate ID。 |
| 3 | 读取 MAS/FSM/datapath | agent 与 coder skill 的目录约定不一致。 |
| 3.5 | 查 CBB/style/lessons | 检索边界宽，缺少 job-scoped retrieval manifest。 |
| 4 | `bb-rtl-coder` 生成 RTL | coder skill 同时承担过多职责且可能触碰错误路径。 |
| 5 | module deps + file list | 文档与脚本行为不一致，regex 不能可靠建完整 compilation model。 |
| 6 | Jasper/Xrun lint | 当前两条主路径均有可复现执行缺陷。 |
| 7 | 最多三轮自动修复 | 没有 immutable attempt/candidate，也没有 finding ownership。 |
| 8 | LLM 写 `rtl_artifact` | 可手工写出 `lint_clean:true`，证据未 fan-in。 |
| 9 | capture lesson | 本应在 release 后回写，当前可能把失败/临时结论提前持久化。 |
| 10 | verification handoff | 依赖弱 gate，可能传播 false-green。 |

### 3.3 当前角色冲突

`bb-rtl-coder` 的 skill 内容已经超出“coder”：

- planning 与 module decomposition；
- SystemVerilog 生成；
- per-module testbench 生成；
- lexical “synthesis check”；
- LLM code review 与 auto-fix；
- traceability；
- checkpoint/context 管理；
- per-module commit 建议。

而 parent agent 又声明：

- verification 是 downstream；
- `bb-code-review` 只是 optional；
- 不自动承担 SDC/CDC；
- 在完成所有模块后统一 lint 与 handoff。

这些冲突意味着真实行为依赖 LLM 当次选择，而不是 deterministic contract。

### 3.4 `gpgpu_chiplets` 当前规模与边界

本轮盘点得到：

| 项目 | 数量/状态 |
| --- | --- |
| MAS modules | 18 |
| MAS outputs | 125 |
| clock domains | 4 |
| `rtl/**/*.sv` | 287 files, 19,038,329 bytes |
| frozen Ventus GPGPU core | 285 files, 19,009,271 bytes |
| authorized DRAM RTL | 2 files, 29,058 bytes |
| CBB RTL | 10 files, 40,401 bytes |
| frozen generation profile | `gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v2` |
| frozen core top | `GPU` |
| frozen source generation warnings | 26 hardware elaboration warnings recorded by its manifest |
| system integration top | 尚无 canonical `gpgpu_chiplet_top.sv` |
| canonical RTL file list | 尚无 `rtl/file_list.f` |
| release artifact | 尚无 `rtl_artifact.json` |
| ready-for-RTL handoff | 尚无 canonical `ready-for-rtl.md` |

因此，生产级 RTL agent 的主要任务不应是重写 285 个 frozen core 文件，而应是：

1. 证明 frozen source set 未变；
2. 在授权范围内完善 DRAM 黑箱 RTL；
3. 生成/集成系统 control、clock/reset、HIPI、fabric、DFT/JTAG 和 top wrapper；
4. 对所有 source sets 构造明确的 compile/elaboration profile；
5. 向 verification 交付同一 candidate 的机器证据。

## 4. 实测 P0：当前 lint 流程可产生 false-green

### 4.1 完整 render-run-parse smoke 结果

对最小合法 SystemVerilog fixture 执行当前 lint renderer、runner 和 parser，得到：

| Engine | 原生结果 | runner JSON | parser 结果 |
| --- | --- | --- | --- |
| JasperGold | rc=1；`DISPLAY not set` | `valid:true`, `returncode:1` | `status:ok`, `src_clean:true`, `clean:true`, errors=0 |
| Xcelium | rc=1；`Unknown option -xmlibdir` | `valid:true`, `returncode:1` | `status:ok`, `src_clean:true`, `clean:true`, errors=0 |

这不是理论风险，而是已经复现的 P0：**工具没有完成分析，但最终 parser 给出 clean。**

### 4.2 Jasper headless 与命令 API 问题

当前 renderer 调用：

```bash
jaspergold -tcl "$LINT_TCL"
```

服务器无 GUI display 时直接失败。加入 `-batch` 并清除会干扰 Jasper session server 的代理变量后，工具可以取得 `jasper_papp` capability，但 Tcl 在 `checklint` 处失败：

```text
invalid command name "checklint"
```

服务器已安装的 Jasper `2026.03` 官方 command reference 与 Superlint examples 使用：

```tcl
check_superlint -init
analyze -sv <sources>
elaborate -top <top>
check_superlint -extract
check_superlint -report -violation -property -csv -file <report.csv> -detailed
```

本机官方参考位置：

```text
/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/
  jasper_2026.03/doc/HTML/doc/jasper_command_reference/check_superlint.html
/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/
  jasper_2026.03/doc/example_jasper_apps/Superlint/
```

因此当前 `jaspergold_lint.tcl` 不能通过局部字符串修补变为可信流程，必须按当前 Superlint API 重写并 version-pin。

### 4.3 Bash 与 Tcl 的输入断链

renderer 把 `SRC_FILES` 和 `TOP_MODULE` 定义为 Bash array/variable，但 Tcl deck 通过环境变量读取。它们没有 `export`，array 本身也不能按预期直接作为 Tcl 环境列表传递。即使 `checklint` 命令存在，deck 仍可能没有待分析源码或 top。

正确做法不是继续添加隐式环境变量，而是：

1. 由 Python 读取并校验结构化 `rtl_profile.json`；
2. renderer 对每个 source 做 Tcl-safe quoting；
3. 直接生成 `analyze -sv ...` 和 `elaborate -top ...`；
4. 将 renderer 输入 digest 写入 stage manifest；
5. static report 比较 expected/analyzed source count。

### 4.4 Xcelium option 漂移

当前 fallback 使用 `-xmlibdir`，live `xrun -helpall` 对应选项为 `-xmlibdirname`。最小 elaboration 探针使用：

```bash
xrun -64bit -sv -elaborate -top top -xmlibdirname xcelium_lib top.sv
```

可 rc=0、0 errors 完成。说明 Xcelium binary 本身可用，失败来自 harness command contract，而不是工具缺失。

另一个重要事实是：已安装 HTML doc 与 live binary 对 `-jg_app` 名称存在差异。文档出现 `superlint`，而 live binary 接受 `AFL, FPV, FSV, UNR` 并拒绝 lowercase `superlint`。因此，不能从静态文档拼装命令后直接宣称 capability；必须执行 per-version probe。

### 4.5 Return code 也不能单独证明 Superlint 成功

按正确 `check_superlint` API 运行最小 smoke 可返回 rc=0 并生成 CSV，但日志仍出现：

```text
ERROR (ERS033): Reset information is not defined
```

报告中的自动 formal properties 可能仍为 `Unprocessed`。这证明 `rc==0` 只是必要条件，不是充分条件。可信 verdict 至少需要“三重证据”：

1. **Process evidence**：exit code、timeout、signal、session/license status；
2. **Completion evidence**：预期 report 存在、非空、格式版本匹配、analyzed source/top 正确；
3. **Semantic evidence**：无 fatal setup，clock/reset 完整，violations/properties 的 `proven/falsified/unprocessed/waived` 被完整计数。

### 4.6 必须采用的 typed status

所有 static stage 不再输出模糊 boolean，而统一使用：

```text
pass | fail | tool_error | not_run | partial | unknown
```

映射规则：

- `tool_error` 绝不能被聚合为 `pass`；
- 没有 diagnostic 不等于 clean；
- `unprocessed > 0` 时不能宣称 formal lint 已完全闭合；
- waiver 必须有 rule、object、rationale、owner、expiry 和 authorization；
- capability 未验证则 status 为 `not_run` 或 `unknown`，不能编码为 0 violations。

## 5. 其余关键问题分级

### 5.1 P0：源码 ownership 与冻结边界不可执行

当前 agent 写明 frozen/vendor trees untouched，但实际约束存在四个缺口：

1. architecture-freeze hook 主要发出 warning，不是不可绕过的 hard deny；
2. `Bash` 可以通过 shell、formatter、generator 或 EDA side effect 写文件，绕过 Write/Edit hook；
3. 没有 canonical ownership manifest 指明每个 path 的 owner、mutable mode 和 expected digest；
4. release gate 不重新计算 frozen source set digest。

对 `gpgpu_chiplets`，建议至少建立以下 machine partitions：

| Source set | 路径 | 权限 | 说明 |
| --- | --- | --- | --- |
| `frozen_gpgpu_core` | `rtl/gpgpu/**` | read-only + exact digest | 285-file Ventus core，禁止 agent 修改。 |
| `authorized_dram` | `rtl/dram/**` | RTL implementer 可写 | 用户已批准 DRAM 黑箱架构修改，但仍受 system memory contract 约束。 |
| `generated_integration` | 未来 control/fabric/HIPI/DFT/top dirs | scoped write | 只由指定 work package owner 修改。 |
| `reused_cbb` | `cbb/rtl/**` | read-only reuse | 精确文件与参数绑定，不复制成新实现。 |
| `verification` | `tb/**`, `verif/**`, formal binds | verification-owned | 不进入 synthesis source set，除非 profile 明确。 |
| `architecture` | `idea/**`, `arch_spec/**`, `mas/**` | read-only | RTL finding 通过 issue/handoff 返回 architect。 |
| `harness` | `.claude/**` | run-time read-only | 运行中的设计 agent 不得自改 harness。 |

### 5.2 P0：MAS 输入合同 split-brain

parent agent 使用：

```text
designs/<name>/mas/mas.json
designs/<name>/mas/fsm/*
designs/<name>/mas/datapath/*
```

`bb-rtl-coder` 仍使用旧的：

```text
PROJECT_DIR/spec_mas
spec_mas/module_tree.md
```

当前 `gpgpu_chiplets` 实际结构是 `mas/mas.json` 和按 `Mxx_*` 分区的模块目录。若不统一，coder 可能拒绝合法输入、读取错误文件、计算错误 hash 或生成错误 traceability。

建议 contract worker只接受一份 `mas_set_id`，其构造输入为：

- schema-valid `mas.json`；
- `outputs[]` 全量 freshness 结果；
- module tree；
- 每个 module 的 MAS/FSM/datapath/verification intent；
- architecture decision set；
- clock/reset/domain map；
- top-level fixed parameter contract。

### 5.3 P1：file-list 文档与脚本实现不符

`bb-find-module-deps` 声称递归扫描 `rtl/**/*.sv` 并从零生成 file list；实际 `run_filelist.py`：

1. 先读取一个已经存在的 `file_list.f`；
2. 只保留 `.v/.sv` 行；
3. 用 regex 提取 module definition/instantiation；
4. duplicate module 采用“first wins”；
5. 输出 JSON ordered list，本身不写 canonical `file_list.f`。

此方法无法可靠覆盖：

- package/interface/program/configuration；
- include directory、macro define、conditional compilation；
- parameterized/interface-based instantiation；
- library mapping、bind、DPI、encrypted/vendor unit；
- duplicate definition 冲突；
- testbench 误混入 design source set。

Verible 官方项目明确建议不要手写 SystemVerilog parser；本服务器已安装 Slang，因此 source manifest 应优先使用 compiler frontend 或 Xcelium elaboration evidence，而不是继续扩展 regex。

### 5.4 P1：`synthesis_check.py` 名称与能力不符

当前脚本只做 regex 扫描，检查 `initial`、数字延时、`force/release`、`wait` 等有限 pattern；文档却声称能够发现 latch、recursion、single-clock、port width 和 FSM encoding 问题。该脚本不能证明 synthesis legality，也不产生 HIGH finding。

建议二选一：

- 重命名为 `rtl_lexical_precheck.py` 并明确 non-gating/advisory；
- 或将 synthesizability gate 交给 Slang/Xcelium compile/elaboration 和后续 Genus smoke，不再使用夸大名称。

### 5.5 P1：code review 不是当前文档所描述的 evaluator

实现在三个层面不闭合：

- `build_prompt.py` 只输出 RTL file paths，不读取 RTL 内容；
- MAS 只截取前 5000 字符，对 18-module 系统不完整；
- 文档引用的 `run_review.py` 不存在；
- parser 只识别 `[CRITICAL|HIGH|MEDIUM|LOW]`，没有 file/line/rule/dimension/pass/evidence；
- role 文档与实现枚举不一致；
- parent agent 把 review 设为 optional，coder skill 又称 mandatory；
- review 检查 SDC traceability，但 SDC 明确由 synthesis stage 持有。

在真正 evaluator 落地前，`bb-code-review` 不得作为 release claim。目标 review worker必须 read-only，输出 structured findings，并将修复路由回对应 implementer。

### 5.6 P1：artifact 与 gate 只验证陈述，不验证证据

当前 `rtl_artifact.schema.json`：

- `additionalProperties: true`；
- required fields 主要是 design/top/modules/file list/outputs/inputs/lint boolean；
- 没有 tool execution、completion、report digest、source-set identity、ownership、compile/elaboration、waiver、review、candidate 或 decision trace。

当前 RTL gate 主要检查：

```text
lint_clean == true
modules nonempty
file_list nonempty
lesson captured/declined
```

因此，LLM 可以在没有成功 tool run 的情况下写出一个能通过 gate 的 artifact。目标 gate 必须从 stage reports deterministic assemble，不允许从自由文本或单 boolean推断。

### 5.7 P1：CDC ownership 过度简化

formal CDC/RDC signoff 由 synthesis stage 持有是合理的；但 RTL stage 仍必须负责：

- 消费 MAS 中 clock/reset/domain intent；
- 对每个跨域 signal 选择 approved synchronizer、async FIFO、handshake 或 reset strategy；
- 禁止 direct combinational crossing；
- 输出 structural crossing inventory；
- 为 synthesis CDC/RDC 提供 expected crossing、waiver candidate 和 blackbox boundary；
- 对同频异步 roots 保持异步语义。

`gpgpu_chiplets` 规划包含多个独立 500 MHz 根时钟、250 MHz sideband，以及 4 GHz PHY blackbox boundary。相同的 500 MHz 数值不证明相位同步，RTL contract 必须按独立 domain 处理。

### 5.8 P1：CBB provenance 不完整

当前流程把 `wiki/cbb` 当作 reusable block 来源，并要求复制到 `rtl/cbb`。但 wiki 是知识/contract，不必然是可编译 implementation；当前设计的真实 CBB RTL 位于 `designs/gpgpu_chiplets/cbb/rtl`。

每项 reuse 必须记录：

- logical block name 与 implementation path；
- source digest/version/license；
- parameter binding；
- port/interface version；
- clock/reset/CDC contract；
- tool support profile；
- consuming instances；
- deviation/waiver。

禁止仅凭 wiki note 名称重新实现或复制 CBB。

### 5.9 P1：hook 不能证明 stage 已完成

当前 hooks 可提供基础防护，但不能作为完成事实源：

- Bash validation 主要阻止明显危险命令，不限制所有 side-effect path；
- Write/Edit hook 不能自动约束 Bash 子进程；
- change-propagation hook 不能替代 candidate invalidation graph；
- handoff lesson hook 在 producer artifact 缺失时仍可能允许 handoff；
- PreToolUse 若只读取旧文件，不能验证即将写入的 proposed bytes；
- `SubagentStart` 可注入 context，但不能作为主要阻断点；spawn policy 应在 `Agent` 的 PreToolUse。

### 5.10 P2：本地知识检索应 job-scoped

当前“主动广泛搜索 wiki”的方向正确，但每次把 style、CBB、lessons、protocol、tool notes 全部塞入 context 会稀释 MAS 和当前代码。建议 contract worker先形成 `retrieval_manifest.json`：

- query 与 scope；
- 命中的具体 note/section；
- source digest；
- used/rejected/background；
- 对哪个 work package 生效；
- 仍未解决的 gap。

worker 只预载其 work package 需要的片段。lesson 仅在 release 后由 release worker提取，经 schema 和 source-artifact 绑定后写回。

## 6. 官方资料对目标架构的约束

### 6.1 Claude Code：subagent 用于隔离上下文和职责，不用于替代确定性脚本

Claude Code 官方 subagent 文档支持为 agent 配置独立 prompt、tool set、model、permission mode、skills、hooks、memory、background/isolation 等。Anthropic 的 agent engineering 指南强调：

- 从最小可行复杂度开始；
- orchestrator-worker 适合不可预先完全枚举、但可拆为明确子任务的工作；
- evaluator-optimizer 适合存在清晰评价标准、迭代确有价值的任务；
- context 是有限资源，应把高输出工具结果隔离并返回压缩后的结构化事实；
- 长任务必须有 durable progress artifact 和明确 completion condition；
- 工具接口要低歧义、可验证、对错误有清晰反馈。

因此，本提案把 source discovery、tool invocation、report parsing、state mutation保留为 deterministic scripts；subagent 只承担需要工程判断的 contract、implementation、integration、review 和 release decision。

### 6.2 Nested subagent 必须 version-pin 和 smoke-test

服务器 Claude Code 为 `2.1.195`。官方 `v2.1.172` release note 增加最多五层 nested subagent；`v2.1.195` 修复 hyphenated hook identifier exact matching。由于文档页面、已安装版本和不同 release 的描述可能不同，cutover 前必须执行 no-write capability smoke：

1. coordinator 只允许 spawn `bba-rtl-*`；
2. nested depth 限制为 2，而不是使用理论上限 5；
3. child 不允许再 spawn child；
4. 验证 Agent PreToolUse matcher 对连字符名称精确生效；
5. 验证 stop hook 能阻断缺失 artifact 的 continuation；
6. 把 Claude Code version 和 smoke result 写入 capability manifest。

### 6.3 Cadence Superlint 不等于简单语法 lint

Cadence Superlint 资料把其定位为传统 structural lint 与 automated formal analysis 的组合，可覆盖 unreachable/dead code、FSM、DFT、X-related、connectivity 等更深问题，并提供 debug/waiver/report 能力。因此目标 static profile 不应把 Jasper 简化成“出现 0 条 regex error 即 clean”，而应保存：

- structural violations；
- auto-formal properties 的处理状态；
- setup completeness；
- clock/reset definition；
- waiver provenance；
- report/app/version；
- source/top identity。

### 6.4 Xcelium 的角色是 compile/elaboration 与 verification handoff 基线

Xcelium 官方能力覆盖完整 SystemVerilog simulation/elaboration。RTL stage 应使用它证明：

- source profile 可被目标 Cadence compiler 接受；
- top 可以 elaboration；
- module/interface/package 绑定正确；
- include/define/library 选项完整；
- frozen core、CBB、generated wrapper 能构成一致 hierarchy。

这不替代 downstream simulation regression、coverage 或 UVM/formal verification。

### 6.5 IEEE 1800 与 compiler-grade frontend

IEEE 1800-2023 是当前 SystemVerilog language reference。Slang 和 Verible 等社区工具可提供快速、license-free 的 parser/style 支撑，但：

- style lint 与 Cadence compile/elaboration 是不同证据；
- 任何 frontend 都必须记录版本和 command profile；
- 不能用自写 regex 代替完整语言解析；
- 跨工具 disagreement 必须显式记录，不得选择性忽略。

### 6.6 RTL 阶段不应宣称 synthesis/PPA signoff

Cadence Genus/Joules RTL Design Studio 可提供早期 PPA feedback，但这属于 synthesis/RTL-analysis capability，不应让 RTL code generation agent同时拥有最终 QoR判决。可在未来增加 bounded advisory feedback handoff，但前提是：

- capability 已在服务器验证；
- profile、library、constraint 和 activity assumptions 由 synthesis owner 冻结；
- 输出明确标记为 estimate/advisory；
- 不阻塞基础 RTL release，除非项目另有正式 gate 决策。

## 7. 优化方向决策

### 7.1 三种方案比较

| 方案 | 优点 | 缺点 | 结论 |
| --- | --- | --- | --- |
| A. 仅修现有单体 agent | 改动小，兼容最好 | 生成/评价/放行仍同权；大设计 context 仍膨胀 | 作为 Stage 0/1 过渡基线。 |
| B. 每模块一个专用 agent | 理论并发高 | agent 类型爆炸、接口重复、集成冲突严重 | 不推荐。 |
| C. `1 coordinator + 6 worker types` | ownership 清晰，评价独立，支持按 work package 扩展 | 需要 state/fan-in/permissions 基础设施 | 推荐生产目标。 |

### 7.2 为什么是六类 worker

六类是按**证据闭合边界**而不是按工具名称拆分：

- contract 的输出是 immutable input/work graph；
- implementer 的输出是 scoped source delta；
- integrator 的输出是 canonical candidate source/hierarchy；
- static 的输出是 deterministic compiler/lint evidence；
- review 的输出是独立设计语义 findings；
- release 的输出是 promotion/handoff decision。

继续细拆会把紧密耦合的步骤变成大量 handoff；继续合并则恢复单体 agent 的自我评价和状态混淆。

### 7.3 并发原则

只有满足全部条件的 work packages 才能并发：

- write sets 不相交；
- 依赖只指向已冻结 input 或 read-only interface contract；
- 不共享生成中的 top/file list；
- 不共享 EDA work library；
- 每个 package 有独立 candidate delta 和 report；
- integrator 串行 fan-in 后再建立系统级 candidate。

默认 foreground 执行；EDA static jobs 受 license/resource semaphore 控制。未完成 eval 前不使用 background fan-out。

## 8. 推荐目标架构

### 8.1 Control plane 与 data plane

Control plane：

- `rtl_flow_state.json`；
- append-only event journal；
- work graph；
- candidate identity；
- lease/heartbeat；
- Agent spawn policy；
- retry/invalidation/fan-in。

Data plane：

- MAS/architecture inputs；
- frozen/editable/CBB source sets；
- generated RTL deltas；
- compilation profiles；
- EDA native logs/reports；
- structured stage reports；
- released `rtl_artifact.json`。

LLM 不直接编辑 control-plane JSON。所有状态迁移通过 Babel `.venv` Python deterministic scripts 完成。

### 8.2 主状态机

```text
NEW
  -> PREFLIGHTED
  -> CONTRACT_FROZEN
  -> IMPLEMENTING
  -> IMPLEMENTED
  -> INTEGRATED
  -> STATIC_EVALUATED
  -> REVIEWED
  -> RELEASE_CANDIDATE
  -> RELEASED
  -> HANDED_OFF
```

异常状态：

```text
BLOCKED_INPUT
FAILED_IMPLEMENTATION
FAILED_INTEGRATION
FAILED_STATIC
FAILED_REVIEW
TOOL_ERROR
STALE
ABORTED
```

任何 source/input/profile 变化必须使依赖的后续状态 `STALE`，不能保留旧 clean verdict。

### 8.3 Candidate identity

每次可交付系统 RTL 使用：

- `rtl_candidate_id`；
- `mas_set_id`；
- `frozen_source_set_id`；
- `generated_source_set_id`；
- `authorized_dram_source_set_id`；
- `cbb_source_set_id`；
- `compile_profile_id`；
- `lint_profile_id`；
- `ownership_manifest_id`；
- `decision_trace_id`；
- `attempt`。

任何 evaluator report 必须携带同一组 identity。release worker 只接受全部 identity 一致的 fan-in。

### 8.4 稳定源码与运行证据分离

推荐目录：

```text
designs/<name>/
├── rtl/                              # canonical source tree
├── cbb/rtl/                          # read-only reusable implementations
├── rtl_profiles/
│   ├── source_sets.json
│   ├── compile.json
│   ├── superlint.json
│   └── ownership.json
├── runs/
│   └── <run_tag>_rtl/
│       ├── manifest.json
│       ├── events.jsonl
│       ├── state.json
│       ├── work_packages/
│       ├── candidates/
│       ├── scripts/
│       ├── log/
│       ├── report/
│       ├── data/
│       └── work/
├── rtl_artifact.json                 # promoted compatibility artifact
└── .handoff/ready-for-verification.md
```

不复制 19 MB frozen core 到每个 attempt。run evidence 通过 content-addressed source manifest 引用 canonical bytes；只有 generated delta、tool work library、log/report 和 immutable manifests 进入 run directory。

## 9. Worker 详细合同

### 9.1 `bba-rtl-contract`

**职责**：把自由文本输入转成可执行、不可混淆的 RTL contract。

读取：

- MAS set 与 freshness evidence；
- architecture/top parameter/clock-reset contracts；
- current source tree；
- CBB implementation manifests；
- local knowledge index；
- capability manifest。

产出：

- `rtl_contract_report.json`；
- `rtl_ownership_manifest.json`；
- source sets；
- compile/lint profiles；
- work-package DAG；
- retrieval manifest；
- input gaps/blockers。

权限：read-only agent；允许通过 approved runner 写 `runs/<run>/report|data`，不直接写 RTL/MAS/wiki。

放行条件：

- MAS schema/freshness pass；
- top、module set、clock/reset domains 可解析；
- 每个 source path ownership 唯一；
- frozen source digest 完整；
- work package write sets 不重叠；
- capability/profile requirements 可满足或显式 blocked。

### 9.2 `bba-rtl-implementer`

**职责**：在一个 work package 内实现或修复 RTL。

每次只接收：

- package ID；
- assigned modules/files；
- read-only interface dependencies；
- exact MAS/architecture excerpts；
- applicable style/CBB/lesson context；
- allowed write paths；
- acceptance checks。

禁止：

- 修改 frozen GPGPU core；
- 修改 MAS/idea/arch_spec；
- 修改其他 work package；
- 自行改 top/file list，除非 package 明确由 integrator 角色拥有；
- 生成 verification-owned TB；
- 自评 release；
- 自动 commit；
- spawn child agent。

产出：

- scoped source delta；
- `rtl_implementation_report.json`；
- module-to-requirement trace；
- unresolved assumptions/findings；
- exact changed-file digests。

### 9.3 `bba-rtl-integrator`

**职责**：串行整合 work packages，并成为 top/hierarchy/source manifest 的唯一 writer。

产出：

- top-level integration RTL；
- canonical source-set manifest；
- compiler-aware file list/profile；
- hierarchy summary；
- unresolved/duplicate/unbound module report；
- `rtl_integration_report.json`；
- immutable `rtl_candidate_id`。

integrator 不做 lint verdict，也不修改 implementer-owned module 内部逻辑，除非 finding 被 coordinator 重新分配为明确 package。

### 9.4 `bba-rtl-static`

**职责**：只运行确定性工具并解析 evidence，不修改设计 RTL。

推荐 profile steps：

1. source manifest/schema/digest check；
2. Slang syntax/style baseline；
3. Xcelium compile + top elaboration；
4. Jasper Superlint init/analyze/elaborate/extract/report；
5. structural CDC/reset crossing inventory；
6. native/parsed evidence reconciliation。

产出 `rtl_static_report.json`，保留：

- executable realpath/version；
- command profile digest；
- exit/timeout/signal；
- expected/analyzed files；
- top/hierarchy；
- native report/log digest；
- error/warning/violation/property counts；
- proven/falsified/unprocessed/waived；
- setup/fatal diagnostics；
- typed status。

### 9.5 `bba-rtl-review`

**职责**：作为独立 read-only evaluator 检查工具难以完全覆盖的设计语义。

review dimensions：

- MAS/architecture alignment；
- interface/protocol semantics；
- reset/clock/CDC intent；
- deadlock/backpressure/ordering；
- parameter/width/signedness；
- security/isolation/fault response；
- DFT/JTAG observability/controllability hooks；
- frozen boundary与 DRAM authorization；
- CBB provenance；
- traceability 与 unsupported assumptions。

每条 finding 强制字段：

```text
finding_id, severity, category, owner_package, file, line,
requirement_id, evidence, rationale, suggested_action, blocking, status
```

review worker不编辑 RTL。所有 blocking finding 由 coordinator 路由回原 ownership package。

### 9.6 `bba-rtl-release`

**职责**：只做 machine fan-in、candidate promotion、lesson extraction 和 handoff。

放行必须同时满足：

- contract、implementation、integration、static、review reports schema-valid；
- 所有 reports 的 candidate/source/profile IDs 一致；
- frozen source digest 未变化；
- expected outputs 与 actual bytes 一致；
- Xcelium compile/elaboration pass；
- Superlint status 符合 profile 要求；
- blocking review finding 为 0；
- no stale/partial/tool_error；
- lesson capture 或 concrete decline 在 release 后完成；
- final artifact 由 deterministic assembler 生成。

release worker 不通过手写 JSON 更改 verdict；promotion 使用 atomic rename/snapshot，并留下 event journal。

### 9.7 Coordinator

`bba-guru-rtl` 重构后只负责：

- entry preflight；
- spawn allowlist 与 work DAG；
- package dispatch/resume；
- conflict/resource控制；
- finding routing；
- bounded retry；
- fan-in 请求；
- escalation/handoff 协调。

coordinator 不直接 Write/Edit RTL，不直接解释原生日志得出 clean，不直接拼 `rtl_artifact.json`。

### 9.8 推荐 frontmatter 基线

Coordinator 示例：

```yaml
name: bba-guru-rtl
model: sonnet
maxTurns: 72
tools:
  - Read
  - Grep
  - Glob
  - Agent
  - TaskCreate
  - TaskUpdate
  - TaskList
  - Bash
permissionMode: dontAsk
background: false
```

约束：Bash 只允许调用 approved control-plane scripts；Agent 只能 spawn `bba-rtl-*`。

Implementer 示例：

```yaml
name: bba-rtl-implementer
model: sonnet
maxTurns: 40
tools: [Read, Grep, Glob, Write, Edit]
permissionMode: dontAsk
background: false
```

Static/review worker 不含 Write/Edit；static 的 Bash 只能运行 `rtl_job_runner.py`，review 可完全无 Bash。skills 仅 preload 当前 package 必需内容，禁止把完整 wiki、完整 frozen core 或所有历史 lesson 注入每个 child context。

## 10. 工具链修复规范

### 10.1 Capability manifest

新增 `rtl_capability_manifest.json`，每项工具记录：

```json
{
  "tool": "jaspergold",
  "executable_realpath": "...",
  "version_raw": "...",
  "version_normalized": "2026.03",
  "command_signature": "...",
  "app_probe": "superlint",
  "license_probe": "pass|fail|unknown",
  "headless_probe": "pass|fail",
  "probe_time": "...",
  "probe_log_sha256": "...",
  "status": "pass|fail|partial|unknown"
}
```

basename、PATH 命中或营销资料都不能替代上述 manifest。

### 10.2 Xcelium compile/elaboration profile

目标 runner应：

- 使用结构化 source sets、include dirs、defines、libraries 和 top；
- 每个 run 使用独立 `work/` 和 `-xmlibdirname`；
- 不扫描整个 `rtl/**` 作为隐式输入；
- 显式排除 TB/formal bind，除非 profile 要求；
- 保存完整 command argv，而不是 shell 拼接字符串；
- 检查 expected top 与 elaborated hierarchy；
- 解析 native errors/warnings，并将 unknown parser coverage fail-closed。

### 10.3 Jasper Superlint profile

目标 Tcl 大纲：

```tcl
check_superlint -init
analyze -sv <validated source/options>
elaborate -top <validated top>
# clock/reset setup rendered from MAS/profile
check_superlint -extract
# optional bounded proof according to profile and license capability
check_superlint -report -violation -property -csv -file <native.csv> -detailed
exit -force
```

必须补充：

- `-batch`；
- proxy/session-server environment policy；
- clock/reset setup；
- per-run project/work directory；
- timeout 与 process-tree termination；
- native CSV schema/version probe；
- fatal setup catalog；
- property status accounting；
- waiver file schema；
- report existence/nonempty/completion checks。

### 10.4 推荐 evidence profiles

| Profile | 工具 | Claim boundary |
| --- | --- | --- |
| `syntax_style` | Slang；可选 Verible | language/style baseline，不是 Cadence signoff。 |
| `compile_elab` | Xcelium | source/top 可编译与 elaboration。 |
| `superlint_structural` | Jasper Superlint | structural lint 与 setup-complete extract。 |
| `superlint_formal` | Jasper Superlint bounded prove | 仅对已处理 properties 作 formal claim。 |
| `cdc_intent` | source/structure inventory | RTL 前置检查，不是 formal CDC/RDC signoff。 |

### 10.5 Fail-closed 判定矩阵

| 条件 | status |
| --- | --- |
| process rc != 0 | `tool_error` 或 `fail`，绝不 pass |
| timeout/signal | `tool_error` |
| report missing/empty | `tool_error` |
| analyzed file count != expected | `partial` |
| top 未 elaboration | `fail` |
| fatal setup message | `fail` |
| parser 不认识 report format | `unknown` |
| violations > allowed profile threshold | `fail` |
| unprocessed formal properties > threshold | `partial` 或 `fail` |
| authorized waiver | 保留 violation 与 waiver，按 policy 聚合 |
| no diagnostics + valid completion | 可 pass，但必须有 completion evidence |

## 11. Source manifest、file list 与 compilation model

### 11.1 Source-set 优先，而不是目录递归优先

`rtl/**/*.sv` 只是文件系统视图，不是编译语义。目标 flow 先建立 source sets，再由 profile 选择 compilation units：

```text
frozen_gpgpu_core
authorized_dram
generated_control
generated_fabric_hipi
generated_dft_jtag
generated_top
reused_cbb
verification_tb
formal_bind
```

每个 source set 记录：

- ordered source entries；
- language/version；
- include directories；
- macro defines；
- library/work mapping；
- owner/mutability；
- digest；
- applicable compile profiles；
- exclusion rationale。

### 11.2 Canonical file list 的双重用途应拆开

当前 `file_list.f` 同时被当作目录说明、拓扑排序和 EDA 输入，容易混淆。建议：

- `source_sets.json` 是机器 source of truth；
- `compile.json` 是完整 EDA argv/profile source of truth；
- `rtl/file_list.f` 是兼容性导出，由 deterministic renderer 生成；
- functional-unit section comments 可保留给人阅读，但不得参与 parser semantics；
- topological order 只是某些工具的便利，不是验证 dependency completeness 的唯一依据。

### 11.3 依赖提取策略

优先级：

1. Slang syntax tree/compilation database 或可验证的 compiler frontend；
2. Xcelium compile/elaboration hierarchy；
3. project-specific explicit manifests；
4. regex 只作为 advisory discovery，不参与 release gate。

duplicate module、missing package、unresolved instance、include cycle、conditional compilation divergence 必须是 explicit finding，不允许“first wins”。

### 11.4 TB 污染防护

当前 DRAM 树中存在 testbench 命名文件。目标 profile 必须按 ownership/source set 排除，而不是依赖文件名：

- design compile source set 不含 `verification_tb`；
- simulation source set 显式叠加 TB；
- formal source set显式叠加 bind/property；
- synthesis source set只消费 synthesizable design + approved blackboxes/CBB；
- 每个 profile 的 expected source count 与 digest 独立记录。

## 12. Artifact、schema 与 fan-in

### 12.1 新增 schemas

建议新增：

```text
.claude/schemas/
├── rtl_profile.schema.json
├── rtl_capability_manifest.schema.json
├── rtl_ownership_manifest.schema.json
├── rtl_work_package.schema.json
├── rtl_stage_envelope.schema.json
├── rtl_contract_report.schema.json
├── rtl_implementation_report.schema.json
├── rtl_integration_report.schema.json
├── rtl_static_report.schema.json
├── rtl_review_report.schema.json
├── rtl_release_report.schema.json
├── rtl_flow_state.schema.json
├── rtl_flow_event.schema.json
├── rtl_fanin.schema.json
└── rtl_artifact.schema.json             # incompatible fields staged via schema_version
```

所有 production schemas 应使用 `additionalProperties:false`；扩展通过明确 version bump，不允许 silent fields。

### 12.2 通用 stage envelope

```json
{
  "schema_version": "1.0.0",
  "stage": "static",
  "worker": "bba-rtl-static",
  "run_id": "...",
  "attempt": 1,
  "rtl_candidate_id": "...",
  "input_ids": {
    "mas_set_id": "...",
    "ownership_manifest_id": "...",
    "compile_profile_id": "..."
  },
  "status": "pass",
  "started_at": "...",
  "ended_at": "...",
  "tool_evidence": [],
  "outputs": [],
  "findings": [],
  "decision_trace_id": "..."
}
```

### 12.3 升级后的 `rtl_artifact.json`

兼容 artifact 至少包括：

- design/top/schema/run/candidate IDs；
- source sets 与 exact digests；
- modules/interfaces/clock-reset domains；
- compile profile 与 elaborated top；
- static status，不再只有 `lint_clean`；
- review status 与 blocking finding count；
- frozen integrity status；
- CBB bindings；
- inputs/outputs exact bytes；
- waiver summary；
- lessons/decline；
- release report path/digest；
- downstream claim boundary。

`lint_clean` 可在兼容期保留为 deterministic derived field：

```text
lint_clean = static.compile_elab == pass
             AND required superlint profile == pass
             AND no blocking static finding
             AND no tool_error/partial/unknown
```

LLM 不得直接设置该字段。

### 12.4 Fan-in 条件

release validator 逐项验证：

1. stage reports 都存在且 schema-valid；
2. `run_id` 与 `rtl_candidate_id` 一致；
3. input/source/profile IDs 一致；
4. every output digest 对应当前 exact bytes；
5. frozen digest 与 contract 一致；
6. work-package outputs 覆盖 contract 且 write sets 不冲突；
7. integration candidate 是所有 accepted deltas 的确定性组合；
8. static/review 都评价该 exact candidate；
9. 无 stale/partial/unknown/tool_error；
10. required waiver 完整授权；
11. lesson handling 在 release candidate 上完成；
12. promotion 前再次验证 gate，promotion 后写 immutable event。

### 12.5 Append-only journal 与恢复

事件示例：

```text
RUN_CREATED
CONTRACT_FROZEN
WORK_PACKAGE_LEASED
WORK_PACKAGE_HEARTBEAT
WORK_PACKAGE_COMPLETED
CANDIDATE_INTEGRATED
STATIC_STARTED
STATIC_COMPLETED
REVIEW_COMPLETED
FINDING_ROUTED
CANDIDATE_INVALIDATED
RELEASE_VALIDATED
CANDIDATE_PROMOTED
HANDOFF_WRITTEN
```

恢复时不根据 agent 自述判断完成；只从 journal、schema-valid stage report、process status 和 output digest reconcile。过期 lease 可重发，但旧 worker 的 late result 必须因 attempt/lease mismatch 被拒绝。

## 13. Hooks、permissions 与写入控制

### 13.1 新增 hooks

建议新增：

| Hook | Event | 功能 |
| --- | --- | --- |
| `bb-hook-rtl-agent-spawn-policy.sh` | `PreToolUse:Agent` | 只允许 coordinator spawn `bba-rtl-*`，限制 depth/role/package。 |
| `bb-hook-rtl-write-scope.sh` | `PreToolUse:Write|Edit` | 校验 active lease、owner、path 和 frozen deny。 |
| `bb-hook-rtl-bash-runner-policy.sh` | `PreToolUse:Bash` | 只允许 approved runner 与 job token；拒绝任意写盘 shell。 |
| `bb-hook-rtl-stage-artifact-check.sh` | `PostToolUse` | 验证新产生的 stage report，而不是读取旧状态。 |
| `bb-hook-rtl-frozen-digest-check.sh` | pre/post integration, release | 检查 frozen source exact digest。 |
| `bb-hook-rtl-fanin-check.sh` | release/handoff | 缺一项 evidence 即阻断。 |
| `bb-hook-rtl-subagent-stop.sh` | `SubagentStop` | worker 未产生 expected report 时阻断 coordinator 继续。 |

hook matcher 使用精确 `bba-rtl-*` policy，部署时记录 Claude Code `2.1.195` hyphen matcher smoke 结果。

### 13.2 三层写入边界

仅靠 prompt 或 hook 不足，推荐三层：

1. **Agent tool layer**：实现者无 Bash/Agent，评价者无 Write/Edit；
2. **Hook/runner layer**：lease + write set + candidate ID + argv allowlist；
3. **Filesystem/job layer**：EDA 在 run-local work dir，canonical/frozen tree read-only 或 promotion-only。

若当前运行环境暂不能提供 OS-level read-only mount，至少在每次 worker 前后计算 source-set digests，并让 release hard fail；不能把 digest mismatch 降为 warning。

### 13.3 Skills 与 memory policy

- coordinator 只加载 orchestration/state skills；
- implementer 只加载 RTL coder style、其 module contract 和命中的 CBB context；
- static 只加载 profile/runner/parser contract；
- review 只加载 review rubric 和该 candidate 的必要 architecture context；
- release 只加载 fan-in/gate contract；
- 不把 agent persistent memory 当 run truth；
- 跨 run knowledge 只通过经过 provenance 验证的 wiki lesson 回写。

### 13.4 Context budget

当前 frozen core 约 19 MB，不应完整注入 agent context。建议：

- contract worker用 manifests、module/interface indexes 和 targeted retrieval；
- implementer只读取 assigned files 与直接 interface dependencies；
- static worker让工具读取全 source set，agent只消费 structured summary和定向 native excerpts；
- review按 hierarchy/风险分片，不截断 MAS 开头 5000 字符；
- 每次 child 输出受 schema 与最大 finding 数/日志摘要限制，原生完整日志留在 run artifacts。

## 14. `gpgpu_chiplets` 专项落地规划

### 14.1 推荐 work packages

以下是基于当前 18-module MAS 的规划模板；实施时由 contract worker读取实际 module IDs/names 后冻结，不应仅凭本文手工复制：

| Package | 主要范围 | 并发/依赖 | 关键约束 |
| --- | --- | --- | --- |
| W0 | contract、source sets、freeze、profiles | 首先串行 | 285-file GPGPU digest 不变。 |
| W1 | M02 clock/reset | 可与 W2-W6 并发 | 四 domain、reset order、同频异步语义。 |
| W2 | M03-M07 control/security/CSR | 可并发 | fixed architecture parameters 不改。 |
| W3 | M08 GPGPU wrapper | 可并发 | 只包裹 frozen `GPU`，不改 core。 |
| W4 | M09-M13 CDC/fabric/HIPI | 依赖 interface contracts | HIPI 与 approved CDC CBB 精确绑定。 |
| W5 | M14-M15 DRAM | 可并发 | DRAM RTL 可修改；维持 `MEME1G_4H = 4 x 256 MiB` 和 3D DRAM Stack + TSV contract。 |
| W6 | M16-M18 JTAG/DFT/test wrapper | 可并发 | 同时保留完整 DFT 与 JTAG test/debug entrance。 |
| W7 | M01 system top integration | W1-W6 后串行 | integrator唯一写 owner。 |

### 14.2 GPGPU frozen boundary

release 必须证明：

- frozen manifest列出的 285 个文件全部存在；
- 文件相对路径、大小和 digest 与 frozen set 一致；
- 没有额外文件覆盖同名 module；
- wrapper 只通过公开 port/parameter contract 连接 `GPU`；
- generation manifest中的 26 条 elaboration warnings 被分类为 inherited/accepted/open，而不是被新的 wrapper 隐藏；
- 任何需要修改 core 的 finding 返回 architecture/user decision，不能由 RTL agent自行解除冻结。

### 14.3 DRAM 授权边界

用户已批准 DRAM RTL 黑箱架构及参数修改，当前冻结设计原则是：

```text
MEME1G_4H = 4 x 256 MiB = 1 GiB total
3D DRAM Stack + TSV
```

“可修改”不等于无约束。DRAM work package仍须保持：

- total capacity、stack/layer organization 与 top-visible interface contract；
- address map、burst/alignment/order/backpressure semantics；
- clock/reset/CDC boundaries；
- initialization、retention/error response 的 blackbox behavioral model；
- DFT/JTAG/repair/diagnostic visibility assumptions；
- simulation model 与 synthesis blackbox views 的明确分离；
- 不虚构 ASAP7 中不存在的 DRAM bitcell/macro physical implementation。

### 14.4 多时钟域

RTL contract 必须明确列出每个 clock：

- root/source；
- nominal frequency；
- synchronous group/async group；
- reset polarity、assert/deassert strategy；
- generated clock relationship；
- crossing class；
- approved primitive；
- formal CDC/RDC downstream expectation。

对当前规划中的独立 500 MHz clocks、250 MHz sideband 和 4 GHz PHY blackbox boundary：

- nominal same-frequency roots默认 asynchronous；
- PHY 高频域若不在 synthesizable RTL scope，必须以 blackbox timing/interface contract 表示；
- async FIFO、2FF synchronizer、toggle/pulse synchronizer、handshake bridge按 signal semantics 选择；
- multi-bit control/data 不可仅逐 bit 2FF；
- reset deassertion必须在目标 domain同步；
- structural inventory 随 RTL candidate交给 synthesis CDC/RDC worker。

### 14.5 HIPI、DFT 与 JTAG

HIPI implementation 必须从 `wiki/protocols/chiplet` 的本地协议 contract 定向提取，记录版本/section/digest；不能由 generic chiplet-link 常识替代。review worker重点检查：

- channel/lane/flit/credit/retry semantics；
- ordering、flow control、error/timeout/recovery；
- clock/reset/training state；
- die/link boundary；
- unsupported or project-defined extensions。

DFT/JTAG work package必须分别表示：

- functional JTAG debug/access；
- manufacturing DFT architecture hooks；
- scan/test mode controls；
- memory test/repair assumptions；
- chiplet/stack test access；
- test clock/reset isolation；
- downstream Modus/IEEE-related claim boundary。

RTL存在 hooks 不等于 scan insertion/ATPG 已完成，artifact必须保留此边界。

## 15. Failure taxonomy 与唯一处理路径

| Failure class | 示例 | Owner | 处理 |
| --- | --- | --- | --- |
| `INPUT_INVALID` | MAS schema/freshness/architecture contradiction | architect | 阻断，发 `arch-needs-fix`。 |
| `OWNERSHIP_VIOLATION` | 修改 frozen core/越权 path | coordinator/release | 立即拒绝 delta，记录安全事件。 |
| `IMPLEMENTATION_DEFECT` | 逻辑/协议/width/reset bug | original implementer | 精确 finding 路由回 package。 |
| `INTEGRATION_DEFECT` | unresolved instance/duplicate top/interface mismatch | integrator | 修 top/manifest，不改内部逻辑。 |
| `STATIC_VIOLATION` | compiler/lint finding | owning implementer | 不由 static worker 修复。 |
| `TOOL_SETUP_ERROR` | license/display/proxy/invalid option | harness owner | `tool_error`，不得转成 design clean。 |
| `CAPABILITY_MISSING` | app/license/profile 不可用 | coordinator/user | 明确 blocked/degraded，不伪造 pass。 |
| `REVIEW_FINDING` | MAS alignment/deadlock/security/DFT issue | owner package/architect | 按 requirement ownership 路由。 |
| `STALE_EVIDENCE` | report candidate ID/hash 不匹配 | release | 丢弃并重跑 evaluator。 |
| `RESOURCE_FAILURE` | timeout/license contention/worker lost | coordinator | lease reconcile，bounded retry。 |

### 15.1 Retry policy

- design defect修复最多三轮后升级，不代表把相同 prompt 重放三次；每轮必须引用新 finding 和 delta；
- tool setup failure不计入 design fix iteration；先由 harness owner修复 capability；
- license contention可按 backoff重试，但不得改为其他 engine后沿用同一 claim；
- worker中断后仅在 lease expired 且 output未 promotion时重发；
- global iteration limit应按 candidate lineage记录，不能跨 candidate 混计。

## 16. 建议新增 deterministic scripts

```text
.claude/scripts/
├── rtl_preflight.py
├── rtl_ownership.py
├── rtl_source_manifest.py
├── rtl_workgraph.py
├── rtl_candidate.py
├── rtl_job_runner.py
├── rtl_event_journal.py
├── rtl_state.py
├── probe_rtl_capabilities.py
├── assemble_rtl_report.py
├── validate_rtl_fanin.py
└── promote_rtl_candidate.py
```

现有 skills 内建议：

- 重写 `bb-check-lint` Jasper renderer/runner/parser；
- 修复 Xcelium option 与 completion semantics；
- 将 module-deps/file-list 改为 source-manifest/compilation-profile pipeline；
- 将 `synthesis_check.py` 重命名或替换；
- 实现真正 `bb-code-review` runner/schema，或在落地前取消 gating 声明；
- 统一 `bb-rtl-coder` 输入为 `mas/`；
- 删除 per-module commit、隐式 TB、不可调用 `/compact` 等不可靠流程性要求；
- 保留 renderer-runner-parser 分层，但让每层都有 schema、tests 和 fail-closed semantics。

所有服务器 Python 调用统一使用：

```bash
/home/s8/Babel/.venv/bin/python
```

或由已冻结环境设置的 `$BB_CAD_PYTHON` 指向该 executable；不得使用系统 `python`、conda Python 或临时 venv。

## 17. 分阶段实施路线

### Stage 0：P0 containment

目标：在不拆 agent 前先消灭 false-green 和越权写入。

1. 当前 Jasper path默认 hard-fail，直到新 Superlint runner通过 fixtures；
2. runner/parser对 rc、timeout、fatal setup、missing report fail-closed；
3. 删除/替换无效 `-xmlibdir`；
4. 增加 display/proxy/invalid command/unknown option/no diagnostic tests；
5. 统一 `mas/` 输入根；
6. 建立 frozen/editable/CBB/TB source partitions；
7. 增加 frozen hard write block和 post-run digest check；
8. review在真实 runner完成前改为 advisory；
9. artifact/gate禁止单 boolean无证据 pass。

退出条件：第 18.2 节所有 false-green fixtures为 0 false pass。

### Stage 1：Deterministic spine

目标：在仍使用单体 agent时先引入可复用的 state/evidence backbone。

1. 新 schemas；
2. capability/profile/ownership/source manifests；
3. candidate、journal、state、lease；
4. compiler-aware source/file-list；
5. deterministic stage report assembler；
6. fan-in validator；
7. immutable run directory。

退出条件：当前 monolith只能通过 scripts改变 state和生成 final artifact。

### Stage 2：Worker split

目标：引入 `1 + 6`，但工具行为先保持 Stage 1 已验证路径。

1. 建六类 worker definitions；
2. coordinator增加 Agent tool并移除直接 RTL write；
3. 建 spawn/write/Bash/stop hooks；
4. 在小 fixture上验证非重叠 implementer fan-out；
5. integrator串行构造 candidate；
6. static/review独立；
7. release deterministic fan-in。

退出条件：child 不能越权写、不能互相 spawn、不能用 stale result release。

### Stage 3：Cadence static evidence 完整化

目标：形成版本锁定、可解释的 Xcelium + Jasper evidence。

1. Xcelium compile/elaboration profile；
2. Jasper `check_superlint` API 与 clock/reset setup；
3. native CSV/version-aware parser；
4. structural CDC/reset inventory；
5. waiver schema与过期机制；
6. tool capability/license/resource telemetry。

退出条件：clean/dirty/tool-error fixtures均被正确分类，native/parsed counts一致。

### Stage 4：Release、handoff 与 local learning

目标：只有 exact candidate 可以 promotion。

1. fan-in exact ID/hash；
2. atomic promotion；
3. upgraded RTL gate；
4. release 后 lesson extraction；
5. verification handoff携带 source/profile/clock-reset/CDC/known-debt contracts；
6. downstream修复返回时精确 invalidation。

### Stage 5：Eval 与 canary cutover

目标：用数据决定是否替换 monolith。

1. legacy monolith；
2. Stage 0/1 hardened monolith；
3. `1 + 6` split；
4. 多 trial、固定 fixtures、相同 tool capability；
5. 小设计 shadow；
6. `gpgpu_chiplets` canary；
7. 保留 feature flag回滚。

### Stage 6：可选早期 PPAC feedback

只在 Joules/Genus RTL analysis capability、license、profiles 和 synthesis-owned assumptions 已验证后增加 advisory worker或 handoff。它不属于本次 RTL correctness cutover 的前置条件。

## 18. Eval harness

### 18.1 对比组

| 组 | 架构 | 目的 |
| --- | --- | --- |
| A | 当前 monolith | 暴露 legacy false-green 与冲突。 |
| B | Stage 0/1 hardened monolith | 测量 deterministic spine本身收益。 |
| C | `1 + 6` split | 测量角色隔离与 fan-out增量收益。 |

必须比较 B 与 C；若只比较 A 与 C，无法区分收益来自基础 bug fix还是多 agent。

### 18.2 必测 fixtures

1. clean single-clock RTL；
2. syntax error；
3. tool rc=1 且无可解析 diagnostic；
4. invalid Jasper command；
5. Xrun unknown option；
6. missing source/top；
7. duplicate module definition；
8. package/interface/include/define ordering；
9. TB 文件位于 RTL 子树但不应进入 design profile；
10. multi-clock async FIFO/handshake；
11. same-frequency asynchronous roots；
12. reset information缺失；
13. stale MAS output；
14. frozen GPGPU file tamper；
15. authorized DRAM edit；
16. CBB missing/hash mismatch；
17. reviewer 与 static finding不一致；
18. worker interruption/lease expiry；
19. stale report来自另一 candidate；
20. 人工写 `lint_clean:true` 但无 native evidence；
21. late worker result尝试覆盖新 attempt；
22. malformed/unknown native report format。

### 18.3 核心指标

Correctness：

- false-green count，目标必须为 0；
- frozen digest preservation，目标 100%；
- expected source/output coverage，目标 100%；
- compile/elaboration pass/fail分类准确率；
- native/parsed count reconciliation；
- stale evidence rejection rate，目标 100%；
- work-scope violation rejection rate，目标 100%。

Quality：

- pass@1、pass@3；
- blocking finding escape rate；
- MAS requirement traceability completeness；
- clock/reset/crossing inventory completeness；
- review finding precision/recall，经 curated defect fixture评估。

Efficiency：

- wall time；
- token/input context；
- EDA license minutes；
- retries/tool errors；
- concurrent write conflict；
- manual interventions；
- recovery time；
- cost per released candidate。

### 18.4 Grader 结构

优先级：

1. deterministic code graders/schema validators；
2. native EDA evidence；
3. curated expected defects；
4. independent model grader用于语义 review；
5. human/SME review用于高风险样例。

model grader不能覆盖 compiler/tool failure，也不能把 fluent explanation当 pass。

### 18.5 Cutover 判据

推荐至少满足：

- 所有 P0 fixtures连续多 trial为 0 false-green；
- B 与 C 都保持 100% frozen integrity；
- C 在不降低 correctness/quality前提下，至少在 context isolation、恢复、冲突或人工介入之一显著优于 B；
- gpgpu canary的 source/profile/candidate identity全链一致；
- 无 stale/partial/tool_error 被 promotion；
- rollback feature flag经过演练。

若 C 没有可测收益，应保留 hardened monolith B，而不是为了多 agent形式强行 cutover。

## 19. Acceptance criteria

### 19.1 Harness 实施完成定义

- [ ] `bba-guru-rtl` 只做 coordinator，不直接改 RTL；
- [ ] 六类 workers有唯一职责、最小 tools、maxTurns 和 write/read policy；
- [ ] 所有 Python 经 Babel `.venv`；
- [ ] Jasper使用 live-version `check_superlint` API并通过 headless tests；
- [ ] Xcelium compile/elaboration命令由 live help验证；
- [ ] runner/parser任何非零、timeout、fatal setup、missing report均 fail-closed；
- [ ] source sets明确分离 frozen、DRAM、generated、CBB、TB/formal；
- [ ] 285-file GPGPU frozen digest hard-gated；
- [ ] DRAM修改权限和 memory contract同时机器表示；
- [ ] file list由 compilation profile确定性生成；
- [ ] static与review均不编辑设计；
- [ ] stage reports共享 candidate/source/profile IDs；
- [ ] final artifact由 deterministic assembler生成；
- [ ] handoff依赖 exact fan-in；
- [ ] local lesson只在 release 后回写；
- [ ] eval与rollback完成。

### 19.2 单次 RTL release 完成定义

- [ ] MAS set schema-valid且 freshness pass；
- [ ] ownership/source/profile manifests冻结；
- [ ] work package outputs覆盖且不冲突；
- [ ] frozen source exact bytes未变；
- [ ] authorized DRAM和generated RTL符合contract；
- [ ] Xcelium compile/elaboration pass；
- [ ] required Jasper profile pass或明确 blocked，不存在伪 clean；
- [ ] clock/reset/crossing inventory完整；
- [ ] blocking review finding为0；
- [ ] 无 stale/partial/tool_error/unknown；
- [ ] final artifact schema-valid，所有 digest匹配；
- [ ] ready-for-verification handoff引用 release report与 candidate ID。

## 20. 兼容、迁移与回滚

### 20.1 外部兼容面

保留：

- command `/bba-guru-rtl`；
- agent `bba-guru-rtl`；
- canonical `designs/<name>/rtl/`；
- `rtl/file_list.f` 兼容导出；
- `rtl_artifact.json` 兼容入口；
- `.handoff/ready-for-verification.md`。

内部新增 run/state/stage reports，不要求 downstream立即读取全部新字段；但 verification/synthesis 在迁移期至少要校验 `schema_version`、`rtl_candidate_id`、release report和 source digest。

### 20.2 Feature flags

建议：

```text
BB_RTL_FLOW_MODE=legacy|hardened-monolith|split
BB_RTL_SUPERLINT_MODE=disabled|structural|formal
BB_RTL_REVIEW_MODE=advisory|required
```

默认迁移顺序：`legacy -> hardened-monolith -> split`。一旦发现 split control-plane defect，可回滚到 hardened monolith，但不能回滚掉 Stage 0 fail-closed、ownership和evidence gate。

### 20.3 不建议立即使用 worktree isolation

当前设计包含共享的 19 MB frozen tree和多个 read-only inputs。为每个 implementer创建独立 worktree会增加复制、merge、路径和 EDA profile复杂度。首版使用：

- canonical tree + scoped write lease；
- non-overlap work sets；
- per-package delta/digest；
- serial integrator。

只有 eval证明 path lease不足，才评估 worktree/container isolation。

## 21. 建议文件改动清单

### 21.1 Agents/commands

修改：

```text
.claude/agents/bba-guru-rtl.md
.claude/commands/bba-guru-rtl.md
```

新增：

```text
.claude/agents/bba-rtl-contract.md
.claude/agents/bba-rtl-implementer.md
.claude/agents/bba-rtl-integrator.md
.claude/agents/bba-rtl-static.md
.claude/agents/bba-rtl-review.md
.claude/agents/bba-rtl-release.md
```

### 21.2 Skills

优先修改：

```text
.claude/skills/bb-rtl-coder/
.claude/skills/bb-check-lint/
.claude/skills/bb-find-module-deps/
.claude/skills/bb-code-review/
.claude/skills/bb-gate/
```

不建议把每个 worker做成一个大型 skill副本；共同 deterministic scripts放在 `.claude/scripts/`，role prompt只引用合同和schema。

### 21.3 Schemas/scripts/hooks

按第 12、13、16 节新增。`settings.json` 只注册精确 matcher和环境变量，不把复杂 policy嵌入长 shell one-liner。

### 21.4 Tests

建议目录：

```text
.claude/tests/rtl/
├── fixtures/
├── test_profiles.py
├── test_ownership.py
├── test_source_manifest.py
├── test_lint_render.py
├── test_lint_run.py
├── test_lint_parse.py
├── test_candidate.py
├── test_fanin.py
├── test_hooks.py
└── test_release.py
```

live EDA tests与纯 fixture tests分组；常规 CI不依赖 license，服务器 nightly/canary再运行 capability与live tools。

## 22. 风险与控制

| 风险 | 影响 | 控制 |
| --- | --- | --- |
| 多 agent orchestration 开销超过收益 | runtime/token增加 | A/B/C eval；未达 cutover指标则保留 hardened monolith。 |
| Nested capability/doc漂移 | spawn失败或越权 | version pin、no-write smoke、depth=2、Agent hook。 |
| EDA license contention | tool_error/长等待 | resource semaphore、lease、backoff、前台默认。 |
| Parser随工具版本漂移 | false pass/fail | native report version probe、unknown fail-closed、golden fixtures。 |
| Bash side effect越权 | frozen/core损坏 | approved runner + path lease + digest + filesystem policy。 |
| Source manifest遗漏 | compile scope错误 | expected source coverage、compiler/elaboration reconciliation。 |
| Review hallucination | 误报/漏报 | structured evidence、file/line、curated eval、工具grader优先。 |
| Lesson污染知识库 | 错误经验长期传播 | 仅 release 后写回，绑定 source artifact和status。 |
| DRAM授权被误解为任意修改 | system contract漂移 | ownership允许写，但 parameter/interface/stack contract仍硬门控。 |
| Frozen core warning被隐藏 | 集成缺陷逃逸 | inherited warning inventory与new warning delta分离。 |

## 23. 需要冻结的设计决策

建议接受：

1. `bba-guru-rtl` 需要优化，且最终采用 `1 coordinator + 6 worker types`；
2. Stage 0/1 先于 multi-agent cutover；
3. `rtl/gpgpu/**` 为 exact-digest frozen source set；
4. `rtl/dram/**` 为 authorized mutable source set，但受 `MEME1G_4H` 和 3D stack contract约束；
5. system top/file list/source manifest只有 integrator可写；
6. static和review都是 read-only evaluator；
7. final artifact只能由 deterministic release assembler产生；
8. RTL stage负责 CDC intent/structure，synthesis负责 formal CDC/RDC signoff；
9. Xcelium compile/elaboration为必需基础 evidence；
10. Jasper Superlint在正确 API、clock/reset、parser fixtures完成后才恢复required gate；
11. Icarus/Verilator仅作显式 optional verification cross-check，固定使用 `s8` 原生路径；
12. local learning仅在 release 后回写；
13. multi-agent收益必须经 A/B/C eval证明。

待实施时确认：

- Jasper required profile 是 structural 还是含 bounded formal；
- waiver authorization owner与expiry policy；
- gpgpu各 work package的精确 module mapping；
- system integration top canonical name；
- Claude Code worker maxTurns最终值；
- EDA license semaphore容量；
- verification/synthesis开始强制新 artifact version的 cutover日期。

## 24. 检索日志

```yaml
retrieval_log:
  task: "审计 bba-guru-rtl 并规划优化发展的 harness 架构"
  date: "2026-07-12"
  local_queries:
    - "bba-guru-rtl|bb-rtl-coder|bb-check-lint|rtl_artifact|ready-for-verification"
    - "checklint|check_superlint|report_checklint|-xmlibdir|-xmlibdirname"
    - "spec_mas|mas/mas.json|file_list.f|run_filelist.py"
    - "frozen|vendor|write scope|handoff|lesson|gate"
    - "gpgpu_chiplets RTL SV CBB MAS clock domains"
  web_queries:
    - "site:code.claude.com docs subagents hooks nested Claude Code"
    - "site:github.com/anthropics/claude-code releases nested subagents 2.1.172 2.1.195"
    - "site:cadence.com Superlint formal lint RTL code signoff"
    - "site:cadence.com Xcelium SystemVerilog elaboration"
    - "site:cadence.com RTL Design Studio Genus Joules RTL PPA"
    - "IEEE 1800-2023 SystemVerilog official"
    - "Verible SystemVerilog parser lint official"
    - "Slang command line reference SystemVerilog official"
  sources_checked:
    - title: "Current Babel RTL harness assets"
      type: "repository"
      status: "used"
      reason: "实际控制流、权限、schema、gate与脚本行为的主证据。"
    - title: "Installed Jasper 2026.03 command reference and Superlint examples"
      type: "vendor-manual"
      status: "used"
      reason: "确认当前 check_superlint API与报告选项。"
    - title: "Installed Xcelium help/docs and live binary"
      type: "vendor-manual/tool"
      status: "used"
      reason: "确认 live options、版本与文档/运行时漂移。"
    - title: "Claude Code subagents, hooks, releases"
      type: "official-doc/release"
      status: "used"
      reason: "确定 worker frontmatter、hook事件与nested capability边界。"
    - title: "Anthropic agent/harness/context/eval engineering"
      type: "official-engineering"
      status: "used"
      reason: "确定最小复杂度、orchestrator/evaluator和durable state原则。"
    - title: "Cadence Superlint/Xcelium/Genus/Joules/ChipStack materials"
      type: "vendor-official"
      status: "used"
      reason: "确定工具能力域与专用agent/共享模型方向，不用于替代服务器capability probe。"
    - title: "IEEE 1800-2023, Slang, Verible, lowRISC, OpenTitan"
      type: "standard/community-primary"
      status: "used"
      reason: "语言、parser/style与开源硬件方法学补充。"
    - title: "ECC harness patterns"
      type: "local-contextual"
      status: "background"
      reason: "借鉴focused action space、structured artifacts、eval和verification loop；不作为EDA事实。"
  gaps:
    - "未运行完整 gpgpu_chiplets RTL generation-to-handoff。"
    - "未取得生产设计 Jasper Superlint native CSV基线和各rule waiver policy。"
    - "未测量legacy/hardened/split三组token、runtime、license minute和pass rate。"
    - "未验证所有planned nested worker definitions，因为本轮未修改runtime harness。"
    - "Joules/Genus早期PPAC路径不属于本轮required gate，仍需独立capability验证。"
```

## 25. 主要参考资料

### 25.1 Claude Code 与 harness engineering

- [Claude Code: Create custom subagents](https://code.claude.com/docs/en/sub-agents)
- [Claude Code: Hooks reference](https://code.claude.com/docs/en/hooks)
- [Claude Code v2.1.172 release](https://github.com/anthropics/claude-code/releases/tag/v2.1.172)
- [Claude Code v2.1.195 release](https://github.com/anthropics/claude-code/releases/tag/v2.1.195)
- [Anthropic: Building effective agents](https://www.anthropic.com/engineering/building-effective-agents)
- [Anthropic: Effective context engineering for AI agents](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)
- [Anthropic: Effective harnesses for long-running agents](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)
- [Anthropic: Harness design for long-running application development](https://www.anthropic.com/engineering/harness-design-long-running-apps)
- [Anthropic: Demystifying evals for AI agents](https://www.anthropic.com/engineering/demystifying-evals-for-ai-agents)
- [Anthropic: Writing effective tools for agents](https://www.anthropic.com/engineering/writing-tools-for-agents)

### 25.2 Cadence 官方资料

- [Cadence: Choosing the Right Superlint Technology for RTL Code Signoff](https://www.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/system-design-verification/choosing-right-superlint-technology-rtl-code-signoff-wp.pdf)
- [Cadence: Xcelium Logic Simulation](https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html)
- [Cadence: ChipStack AI Super Agent](https://www.cadence.com/en_US/home/tools/system-design-and-verification/chipstack-ai-superagent.html)
- [Cadence: Joules RTL Design Studio](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/rtl-analysis/joules-rtl-design-studio.html)
- [Cadence: Genus Synthesis Solution datasheet](https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html)

### 25.3 标准与高质量开源资料

- [IEEE 1800-2023 SystemVerilog standard](https://standards.ieee.org/ieee/1800/7743/)
- [CHIPS Alliance Verible](https://chipsalliance.github.io/verible/README.html)
- [Verible Verilog lint](https://chipsalliance.github.io/verible/verilog_lint.html)
- [Slang command-line reference](https://sv-lang.com/command-line-ref.html)
- [lowRISC Verilog coding style](https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md)
- [OpenTitan hardware development methodology](https://opentitan.org/book/doc/contributing/hw/methodology.html)

## 26. 最终建议

批准该优化方向，但按以下顺序执行：

1. **立即封堵 false-green 和 frozen source越权风险**；
2. **建立 deterministic profiles、candidate、state、report和fan-in**；
3. **再把单体 agent重构为 coordinator与六类worker**；
4. **用 hardened monolith作为公平基线做 A/B/C eval**；
5. **只有在 correctness不下降且工程指标有实测改善时切换生产入口**。

对当前 `gpgpu_chiplets`，最重要的不是让更多 agent读取更多 RTL，而是让每个 agent只接触其拥有的工作包，让 285-file frozen core 的 exact bytes始终可证明不变，让 DRAM授权修改、顶层集成、HIPI、CDC intent、DFT/JTAG和工具 evidence在同一 candidate identity下闭合。
