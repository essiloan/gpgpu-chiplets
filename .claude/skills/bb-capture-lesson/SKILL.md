---
name: bb-capture-lesson
description: "本地学习闭环的写回半边（cadence_harness）：把一个阶段里提炼出的可复用 lesson 落到 wiki/lessons/<stage>/，fail-closed 校验 frontmatter 并重建 catalog，使其立即可被 bb-search-knowledge 检索。触发：(1) 每个 bba-* guru/architect 在 handoff 前对每条可复用洞察调用；(2) 显式 /bb-capture-lesson。"
user-invocable: true
arguments:
  - name: stage
    type: "enum<architecture,rtl,verification,synthesis,pd>"
    required: true
    description: "捕获 lesson 的阶段（决定 wiki/lessons/<stage>/ 落点与 flow_stages）"
  - name: design
    type: string
    required: true
    description: "design slug"
  - name: kind
    type: "enum<reuse-promotion,pitfall,pattern,tool-recipe>"
    required: true
    description: "lesson 种类"
  - name: title
    type: string
    required: true
    description: "短而可检索的标题（→ slug 文件名）"
  - name: body
    type: string
    required: false
    description: "lesson 正文 markdown（与 --body-file 二选一）"
  - name: body-file
    type: path
    required: false
    description: "从该文件读 lesson 正文（与 --body 二选一）"
  - name: source-artifact
    type: path
    required: false
    description: "产出 lesson 的阶段 artifact，如 designs/<name>/rtl_artifact.json（写进 source_links 做溯源）"
  - name: correlation-id
    type: string
    required: false
    description: "失败 artifact 的 sha256（与 fix_iter 去重键对齐，可选）"
  - name: confidence
    type: "enum<low,medium,high>"
    required: false
    description: "置信度，默认 medium"
---

# bb-capture-lesson (cadence_harness)

## 职责
本地学习闭环的**写回半边**。`bb-search-knowledge` 是只读检索；本 skill 把阶段运行中提炼出的**一条**可复用 lesson 写进 `wiki/lessons/<stage>/`，fail-closed 校验 frontmatter，重建 catalog，使其立即可被后续 design 检索到。

单一 skill（leaf 工具，**禁止使用** Task / Agent / Skill）。引擎为 `scripts/capture_lesson.py`。

字段名严格对齐 `.claude/schemas/*.schema.json` 的 `lessons[]` / `lessons_declined`，以及 `wiki_entry.schema.json` 的 `type: lesson-note`。

## 为什么需要它
此前 5 个 agent 只检索不回写，wiki 永远不会随 run 增长。`bb-gate` 的 `lesson_captured` 谓词（rtl/test/synth/pd）与 `bb-hook-handoff-lesson-check`（全部 5 阶段，含 architect）在 handoff 前强制要求：要么 `lessons[]` 至少一条（路径指向这里），要么 `lessons_declined.reason` 给出一句具体理由。本 skill 是产出 `lessons[]` 条目的唯一正规入口。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| stage | enum | yes | — | `architecture` \| `rtl` \| `verification` \| `synthesis` \| `pd` |
| design | string | yes | — | design slug |
| kind | enum | yes | — | `reuse-promotion` \| `pitfall` \| `pattern` \| `tool-recipe` |
| title | string | yes | — | → kebab-case slug 文件名 |
| body / body-file | string/path | one-of | — | lesson 正文 markdown |
| source-artifact | path | no | `local:wiki/lessons/<stage>/<slug>.md` | 溯源到阶段 artifact |
| correlation-id | sha256 | no | — | 失败 artifact 去重键 |
| confidence | enum | no | `medium` | `low` \| `medium` \| `high` |

## kind 语义

| kind | 何时捕获 |
|------|---------|
| `reuse-promotion` | 本 design 新造的某个块足够通用，可提升进 `wiki/cbb/` 供下一 design 复用。记录被提升的 CBB + 接口契约。 |
| `pitfall` | 一个真实消耗了迭代的坑（lint 死循环、CDC 陷阱、timing regressor、DRC 类别）。记录现象 / 根因 / 生效的修法。 |
| `pattern` | 跨 design 可复用的结构化设计或验证模式（FSM 写法、握手结构、TB 脚手架）。 |
| `tool-recipe` | 一条非显然的 Cadence 工具调用/绕坑（Genus flag、Innovus TCL recipe、JasperGold CDC waiver 模式）。 |

## Output Contract

```json
{
  "status": "captured",
  "path": "wiki/lessons/rtl/<slug>.md",
  "slug": "<slug>",
  "title": "<title>",
  "stage": "rtl",
  "kind": "pitfall",
  "design": "<name>",
  "frontmatter_valid": true,
  "catalog_rebuilt": true,
  "catalog_entries": 311
}
```

调用方（agent）必须把返回的 `path`（连同 `title` / `kind` / `stage`）登记进阶段 artifact 的 `lessons[]`，例如 `rtl_artifact.json`：

```json
"lessons": [
  { "path": "wiki/lessons/rtl/<slug>.md", "title": "...", "kind": "pitfall", "stage": "rtl" }
]
```

## 4-Phase 执行

**Phase 1 — 提炼（LLM）**：从本阶段的原始材料里**提炼**出可复用的洞察。原始材料包括：gate 失败详情、fix-iteration 历史（如 `rtl_artifact.rtl_needs_fix_iteration*`）、意外复用、工具绕坑。**只提炼，不搬运日志**——一条 lesson 必须能让未来某个 agent 读完就能行动。

**Phase 2 — render + write（capture_lesson.py）**：
```bash
$BB_CAD_PYTHON .claude/skills/bb-capture-lesson/scripts/capture_lesson.py \
  --root . --stage <stage> --design <name> --kind <kind> \
  --title "<title>" --body-file <body.md> \
  --source-artifact designs/<name>/<artifact>.json \
  [--correlation-id <sha256>] [--confidence medium]
```
脚本会：slugify 标题 → 组装 frontmatter（`type: lesson-note` 等）→ 写 `wiki/lessons/<stage>/<slug>.md` → fail-closed 校验 frontmatter → 重建 catalog。退出码 0=captured / 1=frontmatter 无效 / 2=参数错误或文件已存在。

**Phase 3 — 登记（LLM）**：把返回的 `path` 写进阶段 artifact 的 `lessons[]`（Edit/Write）。若本阶段确实无可复用洞察，**不要**硬编一条——改为在 artifact 里设 `lessons_declined = { "reason": "<一句具体理由>" }`（无需调本 skill）。

**Phase 4 — return**：把脚本 stdout（结果 JSON）原样回报给调用方，并附 artifact 里 `lessons[]` 的最终内容。

## 失败模式

| 情况 | 处理 |
|------|------|
| 同名 lesson 已存在 | 脚本退出 2。换更具体的 `--title`，或直接 Edit 已有文件（不要重复落盘）。 |
| frontmatter 无效 | 脚本退出 1（fail-closed）。文件已留在盘上供排查，但 `frontmatter_valid:false` → 视作未捕获，gate/hook 不会放行。修 frontmatter 后重跑。 |
| 缺 body / body-file | 退出 2。补上正文。 |
| 阶段无洞察 | 不调本 skill，直接在 artifact 写 `lessons_declined.reason`。 |

## 资源索引
- 引擎：`scripts/capture_lesson.py`
- 格式契约：`wiki/lessons/README.md`（kinds / frontmatter / capture-vs-decline）
- 检索（读半边）：`bb-search-knowledge --category lessons`
- 校验脚本（被引擎复用）：`.claude/scripts/knowledge/{frontmatter_utils,validate_wiki_frontmatter,build_knowledge_catalog}.py`
- 强制点：`bb-gate` 的 `lesson_captured` 谓词 + `bb-hook-handoff-lesson-check.sh`
