---
name: bb-list-issues
description: "Babel internal issue protocol — list open handoffs by label. Scans designs/*/.handoff/*.md (filtered by label) and best-effort merge with gh issue list. Used by all guru/architect agents at startup to pick up work. Tool-agnostic — shared verbatim with the open-source Babel harness (no EDA dependency)."
user-invocable: true
---

# bb-list-issues

## 职责

按 label / design 列出当前 open 的 handoff（扫描 `designs/*/.handoff/*.md`），并与 `gh issue list` best-effort 合并。所有 `bba-guru-*` / `bba-architect` 在启动时调用以拾取工作。

**Tool-agnostic** — 与开源 Babel harness 完全逐字共享同一规格。本 skill 只做文件扫描与可选的 `gh` 调用，不依赖任何 EDA 工具；Cadence harness 与 OSS harness 行为完全一致。

- 调用者：所有 `bba-architect` / `bba-guru-*` orchestrator 启动时，以及用户显式 `/bb-list-issues`
- 关联：`bb-create-issue`（创建 handoff）、`bb-close-issue`（关闭 handoff）
- 禁止使用：Task / Agent / Skill

## Inputs

- `--label <label>` (optional) — 过滤；缺省 = 全部。label 须为 allow-list 之一（见下）
- `--design-name <name>` (optional) — 过滤；缺省 = 全部 design
- `--limit <int>` (optional, default 20) — 最大返回条数
- `--include-fixed` (flag) — 包含 `.handoff/closed/` 下已关闭的 handoff

### Allow-list（label 校验，同 `bb-create-issue`）

```
ready-for-rtl | ready-for-verification | ready-for-synth | ready-for-pd |
signoff | arch-needs-fix | rtl-needs-fix | synth-needs-fix | escalate-user |
pd-rework | pd-needs-fix
```

## Output Contract

| field | 值 |
|-------|----|
| `issues` | `[{design_name, label, artifact, correlation_id, file, ts}]` |
| `count` | int |
| `valid` | bool |

## 4-Phase 执行

### Phase 1 — scan_fs

调 `Bash`：

```bash
PATTERN="designs/*/.handoff/*.md"
[ -n "<label>" ]      && PATTERN="designs/*/.handoff/<label>.md"
[ -n "<design-name>" ] && PATTERN="designs/<design-name>/.handoff/*.md"
find . -path "./$PATTERN" -type f 2>/dev/null | sort -r | head -n "<limit>"
```

`--include-fixed` 时再叠加扫描 `designs/*/.handoff/closed/*.md`。

> 注意排除 `handoff_log.jsonl`（非 md）与 `closed/` 子目录（除非 `--include-fixed`）。

### Phase 2 — parse_md_frontmatter

调 `Read` 工具读每个匹配 md，优先解析 **YAML frontmatter**（`---` 围起来的块里的 `label:` / `timestamp:` / `artifact:` / `correlation_id:` / `design_name:` 等）；若无 frontmatter，回退解析 `- timestamp:` / `- artifact:` / `- correlation_id:` 项目符号行（旧格式）。filename basename（去 `.md`）即 label。frontmatter 是 `bb-create-issue` 与各 guru 实际产出的格式（见 `designs/chiplet_example/.handoff/*.md`）。

### Phase 3 — gh_merge (best-effort)

```bash
if command -v gh >/dev/null 2>&1 && [ -n "<label>" ]; then
  gh issue list --label "<label>" --limit "<limit>" --json number,title,url 2>/dev/null
fi
```

合并 fs + gh 结果，按 `ts` 倒序。

### Phase 4 — return

返回 JSON。`count == 0` 时返回 `{issues:[], count:0, valid:true}`（非错误）。

## 用法示例

```
Skill(bb-list-issues, args="--label ready-for-rtl --limit 5")
Skill(bb-list-issues, args="--design-name uart")
Skill(bb-list-issues, args="--label synth-needs-fix")
```

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| count>0 | 调用方读最新 handoff，进入对应阶段 |
| count==0 | 无待办；调用方可等待或退出 |
| gh 不可用 | 仅返回 fs 结果（`gh_issue_url=null`），不报错 |

## 资源索引

本 skill 无外部脚本依赖（纯 Bash `find` + Read + 可选 `gh`）；与开源 Babel harness 共享同一规格，agent 据上述 4-Phase 即可执行。
