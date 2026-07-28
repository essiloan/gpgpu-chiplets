# 知识/文档架构审核 — 主动索引、获取与参考学习模式

- 日期：2026-07-08
- 审核对象：`/home/s8/Babel/.claude` + 项目侧 `wiki/`、`doc/`、`platforms/`、`libs/`
- 问题：harness 架构工程**是否涉及**对文档资料的**主动索引（indexing）、获取（acquisition）、参考学习（reference learning）**？
- 方法：通读 3 个检索 skill（`bb-search-cbb` / `bb-search-protocol` / `bb-get-interface-template`）及其脚本；盘点知识源；实测端到端检索；核查"索引"工件；核查外部获取能力；核查 reference 新鲜度。

---

## 0. 一句话结论

> **该 harness 不具备"主动索引/获取/学习"型知识系统（无 embedding/RAG/向量库/预计算索引/外部爬取）。它是一个"本地 markdown 知识库 + 无状态 grep 检索 + prompt 引用按需 pull 读"的轻量模式。** 唯一的"索引"是一份**手工维护**的 `protocol_index.md`，且**已 stale**（文件名错、漏掉整套 HIPI 协议）。外部获取仅存在于 PRD 市场调研阶段（`bb-arch`/`bb-prd`），为可选 + 优雅降级，**核心 RTL→GDSII 流程零外部依赖**。

这是**有意为之的简洁设计**（可复现、版本受控、工具无关、确定性），不是缺陷；但其**keyword-only 语义盲区**与**手工索引漂移**是真实风险，本次已修掉漂移项。

---

## 1. 知识源分层（inventory）

| 层 | 位置 | 内容 | 规模 | 谁读 |
|----|------|------|------|------|
| L1 复用单元 | `wiki/cbb/` | CBB：`2ff-sync.md`、`clock-gate.md`、`sync-fifo.md`、`ventus_gpgpu.md` | 4 md | `bb-search-cbb` → `bb-get-interface-template` → `bba-architect` |
| L1 协议 | `wiki/protocols/` | `uart.md`、`axi4-lite.md`、`HIPI_protocol_summary.md` + 5×HIPI PDF | 2 md + 5 pdf | `bb-search-protocol` → `bba-architect` |
| L1 编码规范 | `wiki/codingstyle/` | `freescale_verilog_standard.md`、`systemverilog_styleguide.md` | 2 md | `bb-rtl-coder` / `bb-code-review` |
| L2 harness 规范事实 | `.claude/references/` | tool 版本、ASAP7 corners/assets、conventions、flow、architecture、历次 audit | 12 md | 全部 agent（prompt 引用） |
| L3 人面文档 | `doc/cadence_harness/` | guide、设计分析、audit/修复记录 | 多 md | 人 / agent |
| L4 PDK 绑定 | `platforms/asap7/` + `libs/` | MMMC corners.yaml、views、ASAP7 PDK symlink | manifest + symlinks | 全部 `bb-invoke-*` |
| 脚手架 | `designs/.template/cadence_full_flow_design/` | 新设计目录样板（23 个 stage 目录 + README） | dirs | `maintain_project_layout.py` 参考 |

---

## 2. 检索机制（核心：stateless grep）

三个检索 skill 的真实实现：

| skill | SKILL.md 文档 | 脚本真实接口 | 底层引擎 | 状态 |
|-------|--------------|-------------|---------|------|
| `bb-search-cbb` | `rg -i <pattern> wiki/cbb/ -l` | `render_search.py <req.json>` → `run_search.py <query.json> <proj>` | `rg`/`grep` over `wiki/cbb/` + `rtl/cbb/` | **works**（实测） |
| `bb-search-protocol` | `rg -i <pattern> wiki/protocols/ -n -A2` | 同上（positional JSON） | `rg`/`grep` over `wiki/protocols/` | **works** |
| `bb-get-interface-template` | 解析 `## Interface`/`## Ports` 表 | `locate_template.py` + `parse_md_tables.py` | Python markdown 表格解析 | section parse |

### 关键性质
- **无预计算索引**：每次调用都全量扫描目录（`rg`/`grep`）。`find -iname "*index*"` 全仓只命中 `bb-search-protocol/references/protocol_index.md`（手工 catalog，见 §3）。
- **无 embedding / 向量库 / sqlite**：`find -iname "*.emb" -o "*vector*" -o "*.sqlite"` 全仓零命中。
- **agent inline fallback**：每个检索 SKILL.md 都写明"脚本缺失时直接用 Bash `rg`/`grep` 内联执行"——即检索不强依赖脚本，agent 可直接 Grep。
- **doc/script CLI 不一致（minor）**：SKILL.md 写 `--pattern`，脚本实际吃 positional JSON（`{keywords,category,max_results}`）。因 agent 可 inline `rg`，实际检索不受阻，但文档误导。

---

## 3. "主动索引"审核 → **结论：无**

- 无自动索引构建步骤（无 `build_index`、无 CI 任务、无启动钩子）。
- 唯一"索引" = `.claude/skills/bb-search-protocol/references/protocol_index.md`，一份**手工**维护的 catalog 表（Name/Description/Location/Status）。
- **该手工索引已 stale（实测三处漂移）**：

| 索引声称 | 实际 | 问题 |
|----------|------|------|
| `axi4_lite` @ `wiki/protocols/axi4_lite.md` Available | 文件名是 `axi4-lite.md`（连字符） | 文件名错 → `bb-get-interface-template` 按名定位会 miss |
| `ucie` Planned | `wiki/protocols/` 无 ucie 文件 | 占位项长期未兑现 |
| （未列）HIPI 套件 | `HIPI_protocol_summary.md` + 5×HIPI PDF 实存 | **整套协议被索引遗漏** |

> **本次已修**：重写 `protocol_index.md` 反映真实文件（含 HIPI、修 `axi4-lite` 文件名、ucie 标 `planned`）。见 §10。

- `bb-search-cbb` SKILL.md 的 "MVP CBB 覆盖" 只列 3 项，**漏 `ventus_gpgpu.md`**（实测 `run_search` 能找到）→ 本次已补。

---

## 4. "获取（acquisition）"审核 → **核心流程纯本地；PRD 阶段可选外部**

- **核心 RTL→GDSII 流程零外部获取**：5 个 `bba-*` agent 工具列表（Read/Write/Edit/Grep/Bash/Skill/Task*）**不含** `WebSearch`/`WebFetch`；`grep -rln WebSearch WebFetch requests.get urllib curl wget .claude/{agents,skills}` 命中仅 2 处（见下），均在 PRD 阶段。
- **PRD 市场调研的可选外部获取**（`bb-arch`/`bb-prd`）：
  - `bb-prd/SKILL.md:189`：*"并行多 Agent（WebSearch / docs-lookup）：市场规模、竞品矩阵、Chiplet/封装/内存技术趋势 → `market_analysis.md`（可选）。WebSearch 不可用时降级为 `parallel-search` CLI 或标注'⚠️ 竞品分析待补充'"*。
  - `bb-prd/SKILL.md:280`、`bb-arch/SKILL.md:258`：WebSearch 超时/不可用 → **降级 + 标注**，不阻塞。
- 即：**外部获取是 PRD 的"加分项"，有三级降级**（WebSearch → `parallel-search` CLI → 标注跳过），核心技术与物理流程不依赖任何网络/外部源。
- **无运行时 URL 抓取/缓存**：无 `requests`/`urllib`/`curl` 调用，无 fetched-docs 缓存目录。

---

## 5. "参考学习（reference learning）"审核 → **结论：无状态 pull-on-demand，无持久学习**

- **机制**：agent 在 prompt 里**引用**规范事实（如 `bba-guru-pd.md`："references: `references/cadence_tool_versions.md`, `references/asap7_cadence_assets.md`, `references/asap7_cadence_corners.md`"），运行时用 Read **pull 读**进上下文，用完即弃。
- **无持久化学习**：无记忆库、无检索缓存、无 few-shot 累积、无 fine-tune。agent 不"记住"上次读了什么。
- **唯一的"沉淀"是产物**：MAS/RTL/report 进 `designs/<name>/`；规范事实进 `.claude/references/`（人或 agent 显式编辑）。这些是**工程产出**，不是"学习权重"。
- **CBB/协议 → MAS 的结构化注入**：`bb-get-interface-template` 把 wiki 的 `## Ports` 表解析成 JSON，写进 `mas.json` 的 `modules[].interface`——这是"参考"落到"工程数据"的唯一结构化通道。

---

## 6. 实测结果

| 测试 | 命令 | 结果 |
|------|------|------|
| CBB 端到端检索 | `render_search.py {keywords:[sync]}` → `run_search.py` | **found 3**：`2ff-sync`、`sync-fifo`、`ventus_gpgpu`；附 `errors: ["missing search path: rtl/cbb/"]`（非致命） |
| 搜索路径 | `run_search` 查 `wiki/cbb/` + `rtl/cbb/` | `rtl/cbb/` 不存在 → 每次报 missing-path warning（噪音） |
| 语义盲区 | `rg -il fifo wiki/cbb/` vs `rg -il first-in-first-out` | `fifo`=3 hits，`first-in-first-out`=0 hits → **keyword-only**，同义改写不可达 |
| 手工索引准确性 | `protocol_index.md` vs `ls wiki/protocols/` | **3 处漂移**（见 §3） |
| reference 新鲜度 | agent 引用的 `references/*.md` 是否都存在 | **全存在**（迁移期删 `tool_versions.md`/`asap7_corners.md` 后已清干净；audit 的 ref-checker 把关 SKILL.md 资源链接） |
| 外部获取 | agent 工具列表 / 脚本 | 核心流程无；PRD 阶段可选 + 降级 |

---

## 7. 评估

### 优势（设计意图的合理之处）
1. **可复现/确定性**：无向量库 → 同样 query 永远同样结果；无"昨天能搜到今天搜不到"。
2. **版本受控**：wiki + references 全在 git，知识变更可 review/审计/回滚。
3. **工具无关**：检索层与 EDA 工具链解耦，OSS 与 Cadence 两套 harness 共享同一 wiki 与同一检索 skill。
4. **零外部依赖**：核心流程离线可跑，不挂网络/license-server 之外的云。
5. **优雅降级**：PRD 外部获取失败不阻塞；检索脚本缺失业可 inline `rg`。
6. **结构化落地**：CBB/协议接口能被解析成 JSON 注入 MAS，不是"读了就忘"。

### 弱点 / 风险
1. **语义盲区**：keyword grep 无法召回同义/近义表述（`fifo` ≠ `first-in-first-out queue`）。规模一大，召回率掉。
2. **手工索引漂移**：`protocol_index.md` 已实证 stale（文件名错 + 漏 HIPI 整套）。手工 catalog 无自动校验，必然随时间腐烂。
3. **doc/script CLI 不一致**：`--pattern`（SKILL.md）vs positional JSON（脚本）——文档误导，依赖 inline fallback 兜底。
4. **噪音搜索路径**：`rtl/cbb/` 不存在但仍被每次查询，产生 warning。
5. **reference 易静默 stale**：迁移期 `tool_versions.md` 被删但仍被引用的事故（现已修）说明——`audit_harness_layout.py` 的 ref-checker 只覆盖 SKILL.md 资源链接，**不覆盖 agent prompt 散文里的 "see X.md" 引用**。
6. **无外部 errata feed**：ASAP7 / Cadence 版本变更、工具 errata 无法主动获知，靠人改 reference。
7. **PDF 不可检索**：HIPI 5 个 PDF 不被 `rg --include=*.md` 命中 → `bb-search-protocol` 实际只搜 markdown，PDF 知识对该 skill 不可见。

---

## 8. 建议

### P1（本次已做，见 §10）
- 修 `protocol_index.md` 漂移（文件名 + 补 HIPI + ucie 状态）。
- 补 `bb-search-cbb` MVP 列表（加 `ventus_gpgpu`）。

### P1（下次）
- 统一检索脚本 CLI 与 SKILL.md（要么都 `--pattern`，要么都 positional JSON + 更新 SKILL.md）。
- 去掉 `rtl/cbb/` 幻影搜索路径，或 `mkdir -p rtl/cbb` + `.gitkeep`。
- `bb-search-protocol` 把 PDF 纳入检索（`--include='*.md' --include='*.pdf'` + 文本层提取，或维护 markdown 摘要）。
- 扩展 `audit_harness_layout.py`：校验 agent prompt 散文里的 `references/*.md` / `wiki/**/*.md` 引用是否解析（当前只查 SKILL.md）。

### P2（演进）
- 若 wiki 规模增长到召回不足：引入**本地 embedding 索引**（如 sqlite + sqlite-vss），仍离线、版本受控；`bb-search-*` 先 grep 后语义召回。
- 给 reference 加**版本戳**（"last verified against Genus 25.12 / ASAP7 r28 on YYYY-MM-DD"）+ CI probe 校验关键事实（如 `genus -version` 含 `25.12`）。
- 可选**外部 errata feed**：定期 pull Cadence/ASAP7 release notes 到 `.claude/references/external/`，标注日期与置信度。

---

## 9. 与"RAG / Agentic-knowledge"模式的定位差异

| 维度 | 本 harness | 典型 RAG / agentic-knowledge |
|------|-----------|------------------------------|
| 索引 | 无（全量 grep） | 预计算 embedding 向量库 |
| 检索 | keyword 全量扫描 | 语义 top-k 召回 |
| 外部获取 | 仅 PRD 可选 | 常态 web/docs ingestion |
| 学习/缓存 | 无状态 | 检索缓存、few-shot 累积 |
| 可复现 | **强**（确定性） | 弱（向量/排序漂移） |
| 离线 | **强** | 弱（依赖 embedding 模型/网络） |
| 适合规模 | 小到中（数十~百文档） | 大（万级以上） |

> 本项目当前 wiki 体量（~20 md + 6 pdf）远未到需要 RAG 的规模；grep 模式的**可复现性与离线性**对硬件/EDA 流程更宝贵。演进触发条件应基于**实测召回率下降**，而非追逐架构时尚。

---

## 10. 本次同步修复

| 文件 | 改动 | 依据 |
|------|------|------|
| `.claude/skills/bb-search-protocol/references/protocol_index.md` | 重写：`axi4-lite`（修文件名连字符）+ 补 HIPI 套件（summary + 5 PDF）+ ucie 保持 planned | §3 实测漂移 |
| `.claude/skills/bb-search-cbb/SKILL.md` | "MVP CBB 覆盖" 补 `ventus_gpgpu.md` | §6 实测 run_search 已能找到 |

> 检索脚本 CLI 统一、`rtl/cbb/` 清理、PDF 检索纳入、agent 散文引用校验扩展，记为 P1 next（不在本次范围）。
