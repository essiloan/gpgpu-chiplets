---
name: bb-close-issue
description: "Babel internal issue protocol — close a handoff after downstream agent picked it up or user signed off. Moves designs/<name>/.handoff/<label>.md to .handoff/closed/ (using mv per .claude/CLAUDE.md, never rm), appends to handoff_log.jsonl. Tool-agnostic — shared verbatim with the open-source Babel harness (no EDA dependency)."
user-invocable: true
---

# bb-close-issue

## 职责

在下游 agent 拾取 handoff 并完成工作、或用户签收后，关闭该 handoff：把 `designs/<name>/.handoff/<label>.md` **移动**（`mv`，**不 `rm`**）到 `.handoff/closed/`，并追加 close 记录到 `handoff_log.jsonl`。

**Tool-agnostic** — 与开源 Babel harness 完全逐字共享同一规格。本 skill 只做文件移动与日志追加，不依赖任何 EDA 工具。按 `.claude/CLAUDE.md` 规约，handoff 关闭一律用 `mv`（可恢复），禁止 `rm`。

- 调用者：拾取 handoff 的下游 `bba-guru-*` / `bba-architect`，以及用户显式 `/bb-close-issue`
- 关联：`bb-create-issue`（创建）、`bb-list-issues`（列出）
- 禁止使用：Task / Agent / Skill

## Inputs

- `--label <label>` — **required**，要关闭的 handoff label（allow-list 之一）
- `--design-name <name>` — **required**
- `--reason <text>` (optional) — 关闭原因
- `--close-gh` (flag) — 同时关闭配对的 gh issue

### Allow-list（label 校验，同 `bb-create-issue`）

```
ready-for-rtl | ready-for-verification | ready-for-synth | ready-for-pd |
signoff | arch-needs-fix | rtl-needs-fix | synth-needs-fix | escalate-user |
pd-rework
```

## Output Contract

| field | 值 |
|-------|----|
| `closed_path` | `designs/<name>/.handoff/closed/<label>_<stamp>.md` |
| `log_path`    | `designs/<name>/.handoff/handoff_log.jsonl` |
| `gh_closed`   | bool |
| `valid`       | bool |

## 4-Phase 执行

### Phase 1 — validate

```
src="designs/<name>/.handoff/<label>.md"
[ -f "$src" ] || exit 2  # nothing to close
```

label 不在 allow-list → exit 3。design-name 缺失 → exit 2。

### Phase 2 — move (mv 不 rm)

调 `Bash`（按 `.claude/CLAUDE.md`：handoff 关闭用 `mv`，保留可恢复性）：

```bash
STAMP=$(date -u +'%Y%m%d-%H%M%SZ')
mkdir -p designs/<name>/.handoff/closed
mv designs/<name>/.handoff/<label>.md designs/<name>/.handoff/closed/<label>_${STAMP}.md
```

### Phase 3 — append_log

```bash
LINE=$(printf '{"ts":"%s","action":"close","label":"%s","reason":"%s"}' \
  "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "<label>" "<reason>")
echo "$LINE" >> designs/<name>/.handoff/handoff_log.jsonl
```

### Phase 4 — gh (optional)

```bash
if [ "<close-gh>" = "true" ] && command -v gh >/dev/null 2>&1; then
  gh issue list --label "<label>" --state open --json number \
    | $BB_CAD_PYTHON -c "import sys,json; [print(i['number']) for i in json.load(sys.stdin)]" \
    | xargs -I{} gh issue close {} --comment "Closed by bb-close-issue: <reason>"
fi
```

## Failure Modes

| 状态 | 退出码 |
|------|--------|
| handoff 文件不存在（已关闭或从未创建）| 2 |
| label 不在 allow-list | 3 |
| `mv` 失败 | 4 |
| design-name 缺失 | 2 |
| `gh` 不可用且 `--close-gh` 指定 | warning（exit 0，`gh_closed=false`）|

## 典型用法

```
# guru 拾取并完成 RTL 后，关闭 ready-for-rtl handoff
Skill(bb-close-issue, args="--label ready-for-rtl --design-name uart --reason 'RTL + lint + code-review done'")

# 用户签收 signoff
Skill(bb-close-issue, args="--label signoff --design-name uart --reason 'user accepted GDSII' --close-gh")
```

## 资源索引

本 skill 无外部脚本依赖（纯 Bash `mv` + 日志追加 + 可选 `gh`）；与开源 Babel harness 共享同一规格，agent 据上述 4-Phase 即可执行。
