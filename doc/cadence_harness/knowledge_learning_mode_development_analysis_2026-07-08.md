# cadence_harness 学习模式发展空间与目录扩展分析

- 日期：2026-07-08
- 对象：`/home/s8/Babel/.claude`、`/home/s8/Babel/wiki/`、`/home/s8/Babel/doc/cadence_harness/`、`/home/s8/Babel/platforms/asap7/`、`/home/s8/Babel/designs/`
- 直接依据：`/home/s8/Babel/doc/cadence_harness/knowledge_architecture_audit.md`
- 关注问题：
  1. 当前 harness 的学习模式是否还有发展空间；在 Babel 项目实际开发中是否需要引入外部检索模式。
  2. 当前学习模式涉及的目录是否需要扩大；尤其 `wiki/` 是否应进一步扩展，以及其他目录下文件种类与信息组织建议。
- 结论级别：工程架构建议。本文不修改执行脚本；只给出目录、策略、治理与后续实现建议。

---

## 0. 结论摘要

**当前模式应该保留为默认主干，但确实存在发展空间。** `knowledge_architecture_audit.md` 对现状的判断是准确的：当前 `cadence_harness` 不是主动学习系统，也不是 RAG 系统，而是“本地 Markdown/wiki + 无状态 keyword grep + agent 按需读取 references/skills/wiki”的轻量知识模式。这个模式对数字 IC/EDA flow 有很强的工程价值：离线、可复现、版本受控、不会把核心 RTL→GDSII 流程绑定到不稳定网络或外部搜索结果。

**外部检索模式需要引入，但不能进入核心执行闭环。** 对 Babel 项目这样的实际芯片/AI 加速器/GPGPU/chiplet 研发环境，外部资料不可避免：Cadence 工具行为和 release notes、ASAP7/OpenROAD/PDK 生态、UCIe/HIPI/AXI/AMBA 等协议、GPGPU/NoC/verification 社区实践都会更新。建议引入“受控外部检索 → source capsule → 本地审阅 → 固化到 wiki/.claude references”的模式，而不是让 agent 在综合、仿真、P&R、签核阶段实时上网找答案。

**目录需要扩展，但扩展边界要清楚。** `wiki/` 当前只有 `cbb/`、`protocols/`、`codingstyle/`，不足以覆盖 Cadence 数字全流程设计的知识需求。建议把 `wiki/` 扩展成可搜索、可引用、可注入 MAS/RTL/verif/PD 的项目知识库；把 harness 可执行资产、schema、策略、审计和工具事实继续放在 `.claude/`；把人类审计报告和调研分析放在 `doc/cadence_harness/`；把生成缓存、外部检索日志、PDF 文本抽取和临时索引放在 `.claude/run_artifacts/`，避免污染源知识。

**不建议立即上全量向量库/RAG。** 当前 `wiki` 体量约为 9 个 Markdown + 5 个 PDF，远未到必须 embedding 的规模。优先级应是：本地 catalog、source registry、front matter、PDF 摘要/文本抽取、同义词表、引用新鲜度审计、受控外部检索。只有当实测 keyword recall 明显不足、wiki 扩展到数百/数千条知识单元、且 grep+catalog 无法满足 architecture/verification/PD 检索时，再引入本地 hybrid search 或 embedding index。

---

## 1. 本次证据基础

### 1.1 本地审计与目录观察

本次在 `Chiplet_Server` 的 `/home/s8/Babel` 下读取并交叉核查了以下本地材料：

| 类型 | 路径 | 作用 |
|---|---|---|
| 主审计文档 | `doc/cadence_harness/knowledge_architecture_audit.md` | 给出当前学习模式的基准判断：无 active indexing/RAG/持久学习，核心为本地 Markdown + grep + pull-on-demand。 |
| harness 架构 | `.claude/references/harness_architecture.md` | 说明 agent/command/skill/reference/schema/scripts 的责任边界。 |
| 搜索技能 | `.claude/skills/bb-search-cbb/SKILL.md`、`.claude/skills/bb-search-protocol/SKILL.md`、`.claude/skills/bb-get-interface-template/SKILL.md` | 验证 `wiki` 搜索和接口模板抽取的真实机制。 |
| 搜索脚本 | `.claude/skills/bb-search-cbb/scripts/run_search.py`、`.claude/skills/bb-search-protocol/scripts/run_search.py` | 验证当前为 Markdown keyword search；protocol search 明确不覆盖 PDF 文本层。 |
| 审计脚本 | `.claude/scripts/audit_harness_layout.py` | 观察当前已具备 skill/resource/prose reference 校验的基础能力。 |
| 项目知识库 | `wiki/` | 当前仅有 `cbb/`、`protocols/`、`codingstyle/` 三类。 |
| Cadence/PDK facts | `.claude/references/*.md`、`platforms/asap7/` | 当前工具版本、ASAP7 assets/corners、flow conventions 的权威本地事实。 |

本地目录规模快照：

| 项 | 当前规模 | 观察 |
|---|---:|---|
| `wiki/*.md` | 9 | 以 CBB、protocol、coding style 为主，覆盖面偏窄。 |
| `wiki/*.pdf` | 5 | HIPI PDF 已入库，但普通 Markdown grep 不覆盖其正文。 |
| `doc/*.md` | 51 | 人类文档较多，但不等于 agent 可结构化检索知识。 |
| `.claude/references/*.md` | 12 | 适合作为 harness canonical facts，但不应承载全部工程知识。 |
| `.claude/skills/*/references/*.md` | 38 | skill-local quick reference 已较丰富，适合继续保持“技能自包含”。 |

同时发现一个轻量一致性问题：部分 skill 文档引用 `doc/cadence_harness/knowledge_architecture_audit_2026-07-08.md`，但服务器上实际文件名是 `doc/cadence_harness/knowledge_architecture_audit.md`。这不影响本文结论，但应列为 P0 文档链接修复项。

### 1.2 外部资料检索原则

本次外部资料只用于判断“Claude Code harness 学习架构、外部检索/RAG、目录治理、EDA 社区工程实践”的合理方向。未抓取或复制任何私有 Cadence 文档、license 信息、support portal 登录内容、内部 PDK 受限文档。

外部资料优先级：

1. Claude Code / Anthropic 官方文档：memory、skills、MCP、hooks/security。
2. Microsoft/Azure 官方 RAG 与 AI Search 文档：何时需要检索增强、index/chunk/vector/hybrid search 的边界。
3. MCP 官方文档：外部 tools/resources 的集成边界。
4. Cadence 官方公开产品页和 support 入口：证明工具链知识是版本敏感且官方文档通常经 support 渠道维护。
5. 高质量 EDA/硬件开源社区资料：OpenTitan、lowRISC style guide、OpenROAD-flow-scripts、SiliconCompiler、Hammer、ASAP7 public ecosystem。

---

## 2. 当前学习模式的工程画像

### 2.1 它“学习”的不是模型权重，而是工程知识流

当前 harness 的学习模式可以分成四层：

| 层 | 载体 | 机制 | 是否持久学习 |
|---|---|---|---|
| L0 Claude Code runtime memory | `.claude/CLAUDE.md`、agent prompt、settings | 会话启动/agent 调用时读取规则、约束、权限与流程 | 否。只有文件内容变更才持久。 |
| L1 Skill progressive context | `.claude/skills/*/SKILL.md` + skill-local scripts/references/templates/Gotcha/assets | 只有触发对应 skill 时才读入相关说明与资源 | 否。skill 是可版本化知识包，不是自动学习。 |
| L2 Project wiki | `wiki/cbb/`、`wiki/protocols/`、`wiki/codingstyle/` | grep/search skill 命中后由 agent Read，并可把接口结构注入 MAS | 部分持久。知识以 Markdown 文件持久化，但检索状态不持久。 |
| L3 Canonical harness facts | `.claude/references/*.md`、`.claude/schemas/*.json`、`platforms/asap7/*` | agent 按 prompt 或 script 读取；schema/scripts 强制约束 | 是工程事实持久化，不是模型学习。 |
| L4 Run evidence | `designs/<name>/runs/`、`.claude/run_artifacts/`、reports/logs/manifests | 保存工具运行证据、报告、审计结果 | 是实验/执行证据，不应作为未经整理的知识源直接污染 wiki。 |

这个模式与 Claude Code 官方的 memory/skills 思路一致：长期项目指令适合放在 project memory，专门任务知识适合做成 skill；skill 通过 `SKILL.md` 暴露少量顶层指令，并把脚本、reference、模板作为按需资源加载。这种 progressive disclosure 对大型 harness 有价值，因为它避免每个任务都把全部 Cadence/PDK/verification/PD 文档塞进上下文。

### 2.2 当前模式的核心优点

| 优点 | 对数字 IC/EDA flow 的意义 |
|---|---|
| 离线可用 | 服务器端 EDA 环境常处于受控网络；核心 flow 不应依赖在线搜索。 |
| 可复现 | 同一 commit、同一 PDK、同一工具版本、同一 wiki，搜索结果和 flow 脚本更稳定。 |
| 版本受控 | wiki/references/schema/scripts 都能被 git diff/review/audit。 |
| 与工具链解耦 | `bb-search-cbb`、`bb-search-protocol`、`bb-get-interface-template` 可被开源工具链与 Cadence 工具链共享。 |
| 适合审计 | 每个 skill 有明确输入输出 contract，run artifacts 可以追溯。 |
| 降低安全面 | 核心综合、仿真、P&R、签核阶段不把外部网页内容直接注入执行脚本。 |

### 2.3 当前模式的真实短板

| 短板 | 当前证据 | 工程风险 |
|---|---|---|
| Keyword-only recall | `bb-search-*` 为 Markdown 全量扫描，无 embedding/index | 同义词、缩写、跨领域术语容易 miss，例如 FIFO/queue、CDC/synchronizer、NoC/interconnect。 |
| PDF 不可见 | HIPI 5 个 PDF 在 `wiki/protocols/`，但 protocol search 只搜 Markdown | 协议关键细节可能被 agent 漏掉，除非人工 Read PDF 或维护摘要。 |
| 手工 catalog 易漂移 | `protocol_index.md` 是手工目录；历史上已出现文件名/缺项漂移 | 规模扩大后必然 stale，影响 architecture/MAS 复用。 |
| 外部新鲜度不足 | Cadence/ASAP7/标准/社区最佳实践不会主动进入本地 references | 工具版本或标准变化只能靠人工发现。 |
| 文档与实际路径可能分叉 | 观察到 `knowledge_architecture_audit_2026-07-08.md` 与实际文件名不一致 | 低成本但高频的 citation rot，会削弱 agent 可信度。 |
| wiki 主题覆盖不足 | 当前只有 cbb/protocols/codingstyle | 对 verification、formal、PD、MMMC、PDK、power、signoff、GPGPU/chiplet architecture 支撑不足。 |

---

## 3. 外部权威资料对本问题的启示

### 3.1 Claude Code：memory、skills、hooks/MCP 支持“本地优先 + 按需扩展”

Claude Code 官方文档把项目级长期指令放在 memory/`CLAUDE.md`，把专项能力封装为 skills，并支持 hooks、settings、MCP 等扩展点。对本 harness 的启示是：

- `CLAUDE.md` 应继续只承载全局行为、项目边界、工具链约束、禁止事项。
- 每个 `bb-*` skill 应继续拥有自己的 `SKILL.md`、scripts、references、templates、Gotcha，保持自包含。
- 外部检索不应散落到各个 agent prompt 中，而应成为一个受控 skill 或 workflow，例如 `bb-retrieve-external`、`bb-curate-source`、`bb-search-knowledge`。
- hooks 适合做“引用存在性、source metadata、禁止敏感路径、生成缓存落点、外部资料 provenance”的守门，不适合做复杂语义判断。
- MCP 可以作为将外部系统接入 Claude Code 的机制，但必须配合 allowlist、权限、source logging 和 prompt-injection 防护。

### 3.2 RAG/AI Search：适用于“大、变、私有、语义召回不足”的知识库，不是默认刚需

Microsoft/Azure 对 RAG 的解释强调：RAG 的价值在于从外部知识源检索相关信息并注入生成过程，典型适用场景包括知识更新快、模型本身不知道私有资料、语义搜索比 keyword search 更合适、需要把分散文档整理成可检索 index。Azure AI Search 的相关文档还强调 chunking、indexing、vector/hybrid search、document cracking/OCR 等前处理。

对当前 harness 的判断：

- 当前 wiki 规模太小，直接上 embedding/RAG 收益不高，反而增加 dependency、index drift、embedding model drift、隐私和复现风险。
- 但 PDF、长协议文档、工具 release notes、verification signoff checklist 一旦增长，必须先建立“本地可重建索引”和“source metadata”，否则 grep 会越来越差。
- 如果未来进入数百/数千条知识单元，应先采用 hybrid search：keyword/filter/source metadata 优先，semantic top-k 作为补充，不让向量检索成为唯一入口。

### 3.3 安全资料：外部检索带来 prompt injection、数据外泄与许可风险

Claude Code security/permissions 和 OWASP LLM prompt-injection 类资料共同指向同一个工程约束：外部网页、PDF、issue、论坛帖不能直接变成可执行命令或信任事实。对 Cadence harness 尤其重要，因为 EDA flow 里有 license server、PDK 路径、工具日志、内部设计结构、可能受限的 foundry/EDA 文档。

因此外部检索模式必须满足：

- 外部内容进入 `source capsule`，先标注来源、日期、类型、可信度、适用范围，再由 agent/人审阅。
- 外部内容默认不能直接修改 `.claude/scripts`、`.claude/hooks`、tool invocation TCL/sh。
- 任何外部建议如果影响签核、timing、power、DRC/LVS、CDC/RDC、formal，应要求本地工具实测或官方文档确认。
- 不保存 token、license endpoint、support portal 内容、私有 Cadence 文档全文。

### 3.4 EDA/硬件社区：目录化知识库应覆盖 lifecycle，而不是只覆盖 CBB/协议

OpenTitan/lowRISC/OpenROAD/SiliconCompiler/Hammer/ASAP7 等工程社区资料体现了几个共同模式：

- 硬件项目通常把 architecture/spec、style guide、DV/formal、tool flow、PDK/platform、constraints、signoff、reggen/metadata 分层管理。
- Flow 工具通常区分 source design、constraints/config、platform/PDK、scripts、reports/logs/results。
- Style guide、checklist、waiver、coverage、CDC/fpga/ASIC flow 文档需要独立维护，不能只靠代码注释。
- PDK/platform 知识应与通用工具知识分开：ASAP7 facts 属于 `platforms/asap7/` 与 `.claude/references/asap7_*`；Genus/Innovus/Xcelium 使用模式属于 skill/reference；协议/CBB/verification pattern 属于 `wiki`。

---

## 4. 问题 1：是否需要引入外部检索模式？

### 4.1 结论

**需要，但应是“受控、可审计、非阻塞、离线固化”的外部检索模式。** 不应把当前核心 flow 改成实时联网型 agent，也不应让 synthesis/PD/signoff 阶段依赖网页或论坛结果。外部检索应该服务于“知识更新”和“问题定位”，而不是替代本地 EDA 工具实测与本地 references。

### 4.2 何时需要外部检索

| 场景 | 是否建议外部检索 | 原因 | 固化位置 |
|---|---|---|---|
| PRD/市场/竞品/标准趋势 | 是 | 信息新鲜度高，当前本地 wiki 不可能完整 | `doc/` 调研报告；必要事实提炼到 `wiki/source-digests/` 或 `wiki/protocols/` |
| 新协议/IP 引入，如 UCIe/CXL/CHI/NoC/GPGPU ISA | 是 | 需要官方 spec、社区实现、术语对齐 | `wiki/protocols/`、`wiki/interfaces/`、`wiki/design-patterns/` |
| Cadence 工具版本行为、error message、known issue | 有条件 | 官方 support/release notes 可能受限；社区经验只能作为线索 | `.claude/references/cadence_tool_versions.md`、skill-local Gotcha、run artifact issue notes |
| ASAP7/OpenROAD/PDK ecosystem 更新 | 是 | PDK/public flow 生态可能变化 | `platforms/asap7/`、`.claude/references/asap7_*`、`wiki/pdk/asap7/` |
| RTL coding style、lint/formal/CDC best practice | 是 | 可结合 lowRISC/OpenTitan/SV style 等社区规范 | `wiki/codingstyle/`、`wiki/verification/`、skill references |
| 实际综合/仿真/P&R 命令执行 | 否，除非失败诊断 | 工具行为以本机 Cadence 和本地 logs 为准 | `designs/<name>/runs/`、`.claude/run_artifacts/` |
| Timing closure、DRC/LVS/IR drop signoff 判断 | 不作为权威依据 | 只能由本机工具、PDK、签核 checklist 和官方文档支撑 | `.claude/references/`、`platforms/asap7/`、run reports |

### 4.3 建议的演进阶梯

#### L0：保留当前本地主干

继续使用：

- `wiki/` Markdown 作为复用知识源。
- `.claude/references/` 作为 harness canonical facts。
- skill-local references/templates/Gotcha 作为专项知识包。
- `grep`/script search 作为小规模知识库默认检索。

这层是 deterministic baseline，不应移除。

#### L1：本地 catalog + provenance + PDF 可见性

在不引入外部网络依赖的前提下，先补齐本地知识治理：

| 建议资产 | 位置 | 作用 |
|---|---|---|
| `knowledge_source.schema.json` | `.claude/schemas/` | 约束每条外部/本地来源的 title、source_type、url/path、access_date、version、license_note、confidence、owner。 |
| `wiki_entry.schema.json` | `.claude/schemas/` | 约束 `wiki` front matter，至少包含 type/status/source_links/updated/confidence/tags。 |
| `source_registry.yaml` 或 `.json` | `.claude/references/` | 全项目知识来源索引；不要把它藏在 `doc/`。 |
| `build_knowledge_catalog.py` | `.claude/scripts/knowledge/` | 扫描 `wiki/`、skill references、`.claude/references/`，生成 catalog、检查死链和重复 slug。 |
| `extract_pdf_text.py` | `.claude/scripts/knowledge/` | 对 HIPI 等 PDF 生成可 grep 的文本缓存或摘要；输出进 `.claude/run_artifacts/knowledge_cache/`。 |
| `_catalog.md` | `wiki/` | 由脚本生成或半自动维护的人类可读目录。 |
| `synonyms.yaml` | `.claude/references/` 或 `wiki/_synonyms.yaml` | 管理 FIFO/queue、CDC/synchronizer、PD/place-and-route 等同义词。 |

这一步比 RAG 更优先，因为它解决的是“可追溯”和“可重建”。

#### L2：受控外部检索 skill

建议新增一个独立 skill，而不是让每个 agent 自行 WebSearch：

```text
.claude/skills/bb-retrieve-external/
├── SKILL.md
├── references/
│   ├── source_quality_policy.md
│   ├── allowed_source_classes.md
│   └── citation_format.md
├── templates/
│   ├── source_capsule.md
│   └── retrieval_log.md
└── scripts/
    ├── normalize_source_record.py
    └── validate_source_capsule.py
```

输出必须是 source capsule，而不是直接改 flow：

```markdown
---
title: "..."
source_type: official-doc | standard | paper | repository | community | forum | marketing
url: "..."
access_date: 2026-07-08
version_or_revision: "..."
confidence: high | medium | low
license_note: "summary only; no full-text redistribution"
used_for: "protocol summary | tool gotcha | architecture context | ..."
---

# Source Claim Summary

# Directly Supported Facts

# Agent Interpretation

# Relevance to Babel/cadence_harness

# Caveats / Conflicts
```

推荐落点：

- 临时检索日志：`.claude/run_artifacts/retrieval_logs/YYYY-MM-DD-<topic>.md`
- 经审阅的 source capsule：`wiki/source-digests/<source-family>/<slug>.md` 或对应主题目录下的 `*_source_note.md`
- 被确认的 canonical fact：`.claude/references/<topic>.md` 或 skill-local `references/`，并注明来源。

#### L3：本地 hybrid search / RAG，按触发条件引入

建议设定触发条件，而不是预设必须上 RAG：

| 触发条件 | 建议行动 |
|---|---|
| `wiki` 超过约 200-300 个 Markdown/source note，人工目录维护开始漂移 | 建立自动 catalog 与 metadata search。 |
| 多次 architecture/verification 任务出现“同义词 miss”或“知道有资料但 grep 找不到” | 引入 synonym expansion 和 BM25/SQLite FTS。 |
| PDF/HTML/source notes 超过约 1000 页，chunk 后文档规模大 | 考虑本地 embedding index。 |
| 需要跨协议/跨 flow 做语义类比，如 AXI/NoC/HIPI/CDC pattern | hybrid retrieval：metadata filter + keyword + semantic。 |
| 工程要求完全离线/可复现 | embedding 模型本地固定版本；index 可重建；index manifest 入 run_artifacts。 |

推荐顺序：`grep` → `SQLite FTS/BM25` → `hybrid search` → `embedding RAG`。不要跳过 metadata/schema/provenance。

#### L4：MCP/connector 接入，限定在可信源

MCP 可以把文档、issue tracker、artifact store、内部 wiki 等接进 Claude Code。对本项目建议：

- 只接入明确 allowlist 的资料源，例如本地 docs、只读内部知识库、公开官方文档索引。
- 不接入 license server、token store、private key、foundry restricted manuals 原文。
- MCP 结果仍需转换为 source capsule，不能直接成为修改脚本或 TCL 的依据。
- 对 Cadence support 类 gated 内容，优先人工摘要与来源登记；不要把受限文档全文纳入 `wiki`。

---

## 5. 问题 2：目录是否需要扩大？

### 5.1 结论

**需要扩大，尤其是 `wiki/`。** 当前 `wiki` 只覆盖 CBB、协议、编码规范，适合 MVP，但不足以支撑 Claude Code 全流程辅助下的数字 IC 设计与仿真。扩展目标不是“存更多文件”，而是让 agent 能在 architecture、MAS、RTL、verification、CDC/formal、synthesis、PD、signoff 中找到可复用、可引用、可验证的知识单元。

同时，必须维持目录职责边界：

| 目录 | 应放什么 | 不应放什么 |
|---|---|---|
| `.claude/` | harness 执行资产：agents、commands、hooks、skills、scripts、schemas、canonical references、run_artifacts | 大量人类调研长文、未经审阅的网页全文、私有工具文档全文 |
| `wiki/` | 项目可复用工程知识：CBB、protocol、interfaces、verification pattern、PD pattern、PDK facts digest、coding style、glossary | 生成日志、临时搜索结果、未经整理的网页抓取、license/private 信息 |
| `doc/cadence_harness/` | harness 设计说明、审计报告、架构分析、人类可读调研 | 被 agent 执行依赖的唯一事实源 |
| `platforms/asap7/` | PDK/platform manifest、MMMC views、platform README、tool-consumed config | 通用协议知识、随机论坛摘要 |
| `designs/<name>/` | 设计本地 spec/RTL/verif/PD/runs/reports/evidence | 全局 harness policy、其他设计的共享模板 |
| `.claude/run_artifacts/` | 生成缓存、检索日志、index manifest、session summary、audit outputs | 需要长期人工维护的 canonical knowledge |

### 5.2 推荐扩展后的 `wiki/` 架构

建议把 `wiki` 从三类扩展为以下结构。目录可以渐进创建，不需要一次性填满。

```text
wiki/
├── README.md
├── _catalog.md                    # generated or semi-generated; human-readable index
├── _taxonomy.md                   # controlled vocabulary: tags, statuses, source types
├── cbb/
│   ├── sync/
│   ├── clock-reset/
│   ├── fifo-buffer/
│   ├── memory/
│   ├── arbiters/
│   ├── interconnect/
│   └── wrappers/
├── protocols/
│   ├── bus/                       # AXI/APB/AHB/TileLink-like docs if used
│   ├── chiplet/                   # HIPI/UCIe/CXL-related summaries and source notes
│   ├── serial/                    # UART/SPI/I2C/JTAG/debug transports
│   ├── memory/                    # SRAM/DRAM/HBM/cache-coherence-facing protocol notes
│   └── _pdf_summaries/            # human-curated summaries for protocol PDFs
├── interfaces/
│   ├── streaming-handshake/
│   ├── register-map/
│   ├── interrupt/
│   ├── clock-reset-domain/
│   └── chiplet-boundary/
├── verification/
│   ├── testbench-patterns/
│   ├── uvm/
│   ├── verilator-cpp/
│   ├── assertions-sva/
│   ├── coverage/
│   ├── formal/
│   ├── cdc-rdc/
│   ├── lint/
│   └── scoreboards/
├── synthesis/
│   ├── sdc-patterns/
│   ├── constraints/
│   ├── retiming/
│   ├── clock-gating/
│   └── area-timing-power-tradeoffs/
├── physical-design/
│   ├── floorplan/
│   ├── pin-placement/
│   ├── power-plan/
│   ├── mmmc/
│   ├── cts/
│   ├── placement-route/
│   ├── extraction/
│   ├── sta/
│   ├── ir-em-power/
│   └── signoff-checklists/
├── pdk/
│   └── asap7/
│       ├── cells/
│       ├── corners/
│       ├── lef-lib-qrc/
│       ├── drc-lvs-pex/
│       └── limitations/
├── tools/
│   └── cadence/
│       ├── xcelium/
│       ├── genus/
│       ├── innovus/
│       ├── jaspergold/
│       ├── conformal/
│       ├── tempus/
│       ├── voltus/
│       └── quantus-physverify/
├── design-patterns/
│   ├── gpgpu/
│   ├── chiplet/
│   ├── noc/
│   ├── dma/
│   ├── cache-memory/
│   └── ai-accelerator/
├── codingstyle/
│   ├── systemverilog/
│   ├── naming/
│   ├── reset-clock/
│   ├── synthesizable-rtl/
│   └── review-checklists/
├── glossary/
└── source-digests/
    ├── official/
    ├── standards/
    ├── open-source-eda/
    ├── academic/
    └── community/
```

### 5.3 `wiki` 条目推荐 front matter

每个长期 wiki 条目建议带最小 metadata，方便 catalog、审计、召回与新鲜度判断。

```yaml
---
title: "AXI4-Lite Register Interface"
type: protocol-note | cbb-note | verification-pattern | pd-pattern | pdk-note | tool-note | source-digest | glossary
status: draft | reviewed | verified | superseded | planned
scope: "Babel/cadence_harness"
source_links:
  - "URL or local path"
source_quality: primary | high-quality-secondary | community | internal-derived
last_verified: 2026-07-08
applies_to:
  tools: []
  pdk: [asap7]
  flow_stages: [architecture, rtl, verification]
tags: [area/digital-ic-design, concept/protocol]
confidence: low | medium | high
---
```

### 5.4 文件种类建议

| 文件类型 | 推荐位置 | 用途 | 说明 |
|---|---|---|---|
| `*.md` topic note | `wiki/**/` | 可读、可 grep、可引用 | 主知识载体。 |
| `*.source.yaml` / source front matter | `wiki/**/` 或 `.claude/references/source_registry.yaml` | 来源元数据 | 支持 source quality、access date、version。 |
| `*_summary.md` | `wiki/protocols/_pdf_summaries/`、`wiki/source-digests/` | PDF/网页/标准摘要 | 不复制受版权保护全文；保留来源和页/节信息。 |
| `*_template.md` | `wiki/**/` 或 skill `templates/` | 可复用 spec/checklist/verification template | 若是 agent 执行模板，优先放 skill-local templates。 |
| `*.schema.json` | `.claude/schemas/` | MAS/source/wiki/run manifest 约束 | 不放 wiki。 |
| `*.catalog.json` | `.claude/run_artifacts/knowledge_index/` | 生成索引 | 可重建，不作为手工维护源。 |
| `*.txt` extracted text | `.claude/run_artifacts/knowledge_cache/pdf_text/` | PDF 文本抽取缓存 | 生成缓存，不直接作为 canonical source。 |
| `retrieval_log.md` | `.claude/run_artifacts/retrieval_logs/` | 外部检索记录 | 记录 query、source、取舍、gap。 |
| `source_capsule.md` | `wiki/source-digests/**/` | 经审阅的外部资料摘要 | 允许成为后续 wiki/reference 的证据。 |

### 5.5 `.claude/` 内新增信息建议

由于 harness 执行资产应集中在 `.claude/`，建议新增以下内容：

```text
.claude/
├── references/
│   ├── knowledge_source_policy.md
│   ├── external_retrieval_policy.md
│   ├── source_registry.yaml
│   ├── knowledge_taxonomy.md
│   └── synonyms.yaml
├── schemas/
│   ├── knowledge_source.schema.json
│   ├── wiki_entry.schema.json
│   ├── retrieval_log.schema.json
│   └── source_capsule.schema.json
├── scripts/
│   └── knowledge/
│       ├── build_knowledge_catalog.py
│       ├── validate_wiki_frontmatter.py
│       ├── validate_source_registry.py
│       ├── extract_pdf_text.py
│       ├── search_knowledge.py
│       └── check_external_source_freshness.py
├── skills/
│   ├── bb-search-knowledge/
│   ├── bb-retrieve-external/
│   └── bb-curate-source/
└── run_artifacts/
    ├── knowledge_index/
    ├── knowledge_cache/
    └── retrieval_logs/
```

角色划分：

| 资产 | 角色 |
|---|---|
| `bb-search-knowledge` | 统一搜索 `wiki`、`.claude/references`、skill references，支持 category、stage、source_quality、tool/pdk filters。 |
| `bb-retrieve-external` | 只做外部检索和 source capsule 生成，不直接改 design/tool scripts。 |
| `bb-curate-source` | 把 source capsule 转为 wiki topic/source digest，并校验 metadata。 |
| `build_knowledge_catalog.py` | 自动生成 catalog，替代手工 `protocol_index.md` 一类易漂移目录。 |
| `validate_wiki_frontmatter.py` | 防止 wiki 变成无来源、无状态、不可维护的散文堆。 |
| `extract_pdf_text.py` | 让 HIPI 等 PDF 至少通过文本缓存或摘要进入检索面。 |

---

## 6. 与 Cadence 数字全流程阶段的映射

目录扩展应按数字全流程阶段组织，不应只按资料来源组织。

| Flow 阶段 | 当前支撑 | 建议增强目录 | 建议知识类型 |
|---|---|---|---|
| Idea/PRD/Architecture | `bb-arch`/`bb-prd` references、少量 protocol wiki | `wiki/design-patterns/`、`wiki/protocols/`、`wiki/interfaces/`、`wiki/source-digests/` | market/standard 摘要、GPGPU/chiplet architecture pattern、interface trade-off。 |
| MAS/module decomposition | `wiki/cbb/`、`bb-get-interface-template` | `wiki/cbb/**`、`wiki/interfaces/**`、`wiki/glossary/` | 可复用模块接口、端口/参数表、时钟复位域约束。 |
| RTL implementation | codingstyle、CBB notes | `wiki/codingstyle/`、`wiki/cbb/`、`wiki/design-patterns/` | synthesizable rules、reset/clock idioms、arbiter/FIFO/memory wrappers。 |
| Simulation/verification | skill-local references | `wiki/verification/` | UVM boundary、Verilator+C++ pattern、coverage model、scoreboard/checker/assertion pattern。 |
| Lint/CDC/RDC/Formal | `bb-check-*` references、2ff CBB | `wiki/verification/cdc-rdc/`、`wiki/verification/formal/` | synchronizer signatures、waiver policy、property patterns。 |
| Synthesis/constraints | `.claude/references/asap7_*`、`bb-create-sdc` | `wiki/synthesis/`、`wiki/pdk/asap7/` | SDC pattern、false/multicycle path examples、area/timing/power tradeoffs。 |
| Physical design | `bb-create-floorplan`/Innovus references | `wiki/physical-design/`、`wiki/pdk/asap7/` | floorplan/pin/PDN/CTS/route/checklist、ASAP7 site/cell/corner caveats。 |
| STA/Power/PEX/Signoff | Tempus/Voltus/Quantus/PhysVerify references | `wiki/physical-design/signoff-checklists/`、`wiki/pdk/asap7/drc-lvs-pex/` | report interpretation、signoff gates、known limitations。 |
| Handoff/review | `.handoff`、reports、audit | `wiki/review-checklists/`、`.claude/schemas/` | design review criteria、evidence completeness, source traceability. |

---

## 7. 外部检索的控制策略

### 7.1 Source quality policy

建议 `.claude/references/knowledge_source_policy.md` 采用以下等级：

| 等级 | 来源 | 可用于什么 | 不可用于什么 |
|---|---|---|---|
| P0 primary official | Cadence official docs/support summary、official standard、ASAP7 official repo/paper、Claude Code docs | canonical facts、工具/协议/PDK 约束 | 若受限，不能全文入库；仍需版本号/日期。 |
| P1 high-quality community | OpenTitan/lowRISC/OpenROAD/SiliconCompiler/Hammer 官方项目文档 | pattern、style、flow design reference | 不能替代 Cadence/PDK signoff。 |
| P2 papers/books/lecture notes | peer-reviewed paper、课程笔记、教材 | 背景、算法、trade-off | 不直接当工具命令事实。 |
| P3 forum/issues/blog | GitHub issue、StackOverflow、论坛、博客 | debug lead、gotcha clue | 不作为唯一依据修改 signoff/flow。 |
| P4 marketing/SEO/AI-generated | 厂商宣传、无来源网页 | 背景线索 | 不作为技术事实依据。 |

### 7.2 External retrieval guardrails

1. 默认只读，不直接写 `.claude/scripts`、`.claude/hooks`、tool TCL/sh。
2. 检索结果必须进入 `retrieval_log` 和 `source_capsule`。
3. 所有外部 source capsule 必须写 `source_type`、`access_date`、`version_or_revision`、`confidence`、`used_for`。
4. 对工具行为、signoff、timing/power/physical verification 的结论，必须有本地工具运行证据或官方文档依据。
5. 不抓取/存储 support portal 受限文档全文；只允许人工摘要和可公开引用 metadata。
6. 不把外部网页中的命令直接执行；需经过 skill/script allowlist 和人工可读 diff。
7. 外部检索失败不得阻塞核心 RTL→GDSII；最多生成 `knowledge_gap`。

---

## 8. 优先级路线图

### P0：马上值得做

| 项 | 建议 | 原因 |
|---|---|---|
| 修复文档死链 | 统一 `knowledge_architecture_audit.md` 与 `knowledge_architecture_audit_2026-07-08.md` 引用 | 避免 agent/source citation rot。 |
| 建立 source registry | `.claude/references/source_registry.yaml` | 外部与本地资料都有出处、日期、可信度。 |
| 给 wiki 加 front matter | 从现有 9 个 Markdown 开始 | 规模小，改造成本低。 |
| PDF 摘要/文本缓存 | HIPI PDF → `_pdf_summaries/` + `.claude/run_artifacts/knowledge_cache/pdf_text/` | 解决协议 PDF 对 search 不可见。 |
| 自动 catalog | `build_knowledge_catalog.py` → `wiki/_catalog.md` | 替代手工 index 漂移。 |
| 同义词表 | `synonyms.yaml` | 改善 keyword-only 搜索召回。 |

### P1：下一轮架构优化

| 项 | 建议 | 原因 |
|---|---|---|
| `bb-search-knowledge` | 统一搜索 wiki/references/skill refs，支持 category/stage/source filters | 当前 `bb-search-cbb` 与 `bb-search-protocol` 过窄。 |
| `bb-curate-source` | 把外部资料整理成 source capsule/wiki digest | 外部检索需要审阅闭环。 |
| `validate_wiki_frontmatter.py` | 纳入 harness audit | 防止新增 wiki 条目无来源。 |
| protocol/CBB index 自动化 | 从文件和 front matter 生成 | `protocol_index.md` 不应长期手工维护。 |
| stage-specific wiki | 先建 `verification/`、`physical-design/`、`pdk/asap7/` | 对 Cadence 全流程最缺。 |

### P2：按规模触发

| 项 | 触发条件 | 建议 |
|---|---|---|
| SQLite FTS/BM25 | wiki > 200 条，grep 噪声上升 | 本地离线全文索引，优先于 embedding。 |
| Hybrid retrieval | 同义/跨域检索频繁 miss | metadata filter + BM25 + semantic top-k。 |
| Local embedding index | PDF/source digest 大量增长，FTS 仍不足 | 固定本地模型版本，index manifest 可重建。 |
| MCP connector | 有稳定、可信、只读外部知识源 | 只接 allowlist，输出 source capsule。 |

---

## 9. 建议的最终判断

### 9.1 对问题 1 的回答

当前 harness 学习模式**有发展空间**，但演进方向不应是“立即 RAG 化”或“核心 flow 实时联网”。最合适的模式是：

```text
本地 deterministic baseline
  -> metadata/catalog/provenance
  -> PDF/text/source capsule 可检索化
  -> 受控外部检索与本地固化
  -> 按规模引入 FTS/hybrid/embedding
```

在 Babel 项目实际开发中，外部检索**需要存在**，因为项目涉及 Cadence 商业工具链、ASAP7 PDK、chiplet/GPGPU/protocol/verification/physical design 等高变化、高专业度知识。但外部检索应只用于：

- 前期 PRD/architecture/standard/source discovery。
- 新协议/IP/工具问题的资料补强。
- PDK/EDA/community practice 的更新监控。
- 失败日志的诊断线索。

它不应直接控制：

- Genus/Innovus/Xcelium/JasperGold/Conformal/Tempus/Voltus/Quantus/PhysVerify 的执行命令。
- signoff gate 的 pass/fail。
- PDK file/path/license 的事实判断。
- 未审阅的脚本修改。

### 9.2 对问题 2 的回答

当前学习模式涉及目录**需要扩大**。`wiki/` 应从 MVP 的 `cbb/protocols/codingstyle` 扩展成覆盖 full-flow 的工程知识层，至少新增：

- `wiki/interfaces/`
- `wiki/verification/`
- `wiki/synthesis/`
- `wiki/physical-design/`
- `wiki/pdk/asap7/`
- `wiki/tools/cadence/`
- `wiki/design-patterns/`
- `wiki/glossary/`
- `wiki/source-digests/`

同时应新增 `.claude/references/source_registry.yaml`、`.claude/references/external_retrieval_policy.md`、`.claude/schemas/*knowledge*.schema.json`、`.claude/scripts/knowledge/*`、`.claude/run_artifacts/knowledge_*`。这样既满足“harness 执行资产集中在 `.claude/`”，又允许 `wiki` 成为项目侧可复用知识库。

---

## 10. 参考资料与检索记录

### 10.1 本地资料

| 来源 | 类型 | 状态 | 用途 |
|---|---|---|---|
| `/home/s8/Babel/doc/cadence_harness/knowledge_architecture_audit.md` | local audit | used | 当前学习模式基准判断。 |
| `/home/s8/Babel/.claude/skills/bb-search-cbb/SKILL.md` | harness skill | used | CBB grep search 与接口复用链路。 |
| `/home/s8/Babel/.claude/skills/bb-search-protocol/SKILL.md` | harness skill | used | protocol search 只覆盖 Markdown。 |
| `/home/s8/Babel/.claude/skills/bb-get-interface-template/SKILL.md` | harness skill | used | wiki interface/ports 表进入 MAS 的结构化通道。 |
| `/home/s8/Babel/.claude/scripts/audit_harness_layout.py` | harness script | used | 当前可扩展审计点。 |
| `/home/s8/Babel/.claude/references/harness_architecture.md` | harness reference | used | `.claude` 内资产边界。 |
| `/home/s8/Babel/wiki/` | project knowledge | used | 当前知识库覆盖面。 |

### 10.2 外部资料

| 来源 | 类型 | 质量判断 | 用途 |
|---|---|---|---|
| [Claude Code memory documentation](https://docs.anthropic.com/en/docs/claude-code/memory) | official | primary | 判断 `CLAUDE.md`/project memory 应承载全局规则。 |
| [Claude Code skills documentation](https://docs.anthropic.com/en/docs/claude-code/skills) | official | primary | 判断 skill 自包含资源与 progressive loading 的合理性。 |
| [Claude Code hooks documentation](https://docs.anthropic.com/en/docs/claude-code/hooks) | official | primary | 判断使用 hooks 做知识引用/来源校验的边界。 |
| [Claude Code MCP documentation](https://docs.anthropic.com/en/docs/claude-code/mcp) | official | primary | 判断外部知识系统接入方式。 |
| [Claude Code security documentation](https://docs.anthropic.com/en/docs/claude-code/security) | official | primary | 判断外部检索的安全与权限边界。 |
| [Model Context Protocol documentation](https://modelcontextprotocol.io/docs) | official/community standard | primary | 判断 tools/resources/prompts 作为外部系统接口的定位。 |
| [Microsoft Azure Foundry RAG concept](https://learn.microsoft.com/en-us/azure/ai-foundry/concepts/retrieval-augmented-generation) | official | primary | 判断 RAG 适用场景与外部知识注入模式。 |
| [Azure AI Search RAG overview](https://learn.microsoft.com/en-us/azure/search/retrieval-augmented-generation-overview) | official | primary | 判断 indexing/chunking/search pipeline 的工程要求。 |
| [Azure AI Search vector search overview](https://learn.microsoft.com/en-us/azure/search/vector-search-overview) | official | primary | 判断 vector/hybrid search 适用边界。 |
| [Cadence Genus product page](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html) | official vendor | primary public | 证明 Cadence 工具事实应以官方/本地版本为准。 |
| [Cadence Innovus product page](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html) | official vendor | primary public | 证明 implementation/signoff 工具链版本敏感。 |
| [Cadence Xcelium product page](https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html) | official vendor | primary public | 证明仿真工具事实应避免依赖非官方网页。 |
| [ASAP7 public repository](https://github.com/The-OpenROAD-Project/asap7) | official/open-source PDK ecosystem | primary/community | 判断 ASAP7 public assets 与 platform knowledge 的边界。 |
| [OpenROAD-flow-scripts documentation](https://openroad-flow-scripts.readthedocs.io/) | open-source EDA community | high-quality community | 参考 flow/platform/results/scripts 分层组织。 |
| [SiliconCompiler documentation](https://docs.siliconcompiler.com/) | open-source EDA community | high-quality community | 参考 ASIC flow graph/config/platform 组织。 |
| [Hammer VLSI documentation](https://hammer-vlsi.readthedocs.io/) | open-source EDA community | high-quality community | 参考 technology/plugin/tool flow abstraction。 |
| [OpenTitan documentation](https://opentitan.org/book/) | open-source hardware community | high-quality community | 参考硬件项目 spec/DV/style/lifecycle 文档分层。 |
| [lowRISC Verilog coding style guide](https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md) | open-source hardware community | high-quality community | 参考 RTL style guide 作为 wiki/codingstyle 扩展样式。 |
| [OWASP LLM Prompt Injection guidance](https://owasp.org/www-community/attacks/PromptInjection) | security community | high-quality community | 判断外部网页/PDF 注入 agent 的风险。 |

### 10.3 未检查或未使用的资料

- 未登录 Cadence Support 下载私有 manuals、release notes、known issue 文档。
- 未复制任何 foundry/PDK 受限文档全文。
- 未构建真实 embedding index 或跑 RAG benchmark。
- 未修改当前 `.claude` 执行逻辑；本文只是分析与规划。

---

## 11. 建议后续动作清单

1. P0：修复 `knowledge_architecture_audit_2026-07-08.md` 死链或创建明确 alias 文档。
2. P0：新增 `.claude/references/knowledge_source_policy.md` 和 `.claude/references/source_registry.yaml`。
3. P0：给现有 9 个 wiki Markdown 加 front matter，并生成 `wiki/_catalog.md`。
4. P0：为 HIPI PDF 建立 `wiki/protocols/_pdf_summaries/`，并把 PDF 文本抽取缓存放入 `.claude/run_artifacts/knowledge_cache/pdf_text/`。
5. P1：新增 `.claude/scripts/knowledge/build_knowledge_catalog.py`、`validate_wiki_frontmatter.py`、`extract_pdf_text.py`。
6. P1：新增 `bb-search-knowledge`，逐步替代分散的 `bb-search-cbb`/`bb-search-protocol` 入口，但保留旧 skill 兼容。
7. P1：新增 `bb-retrieve-external`/`bb-curate-source`，使外部检索必须产生 source capsule 和 retrieval log。
8. P2：当 wiki 规模和召回问题达到触发条件后，再评估 SQLite FTS/BM25/hybrid embedding。
