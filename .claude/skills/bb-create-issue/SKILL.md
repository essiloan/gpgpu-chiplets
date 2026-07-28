---
name: bb-create-issue
description: "Babel internal issue protocol — create a labeled handoff between pipeline agents. Writes designs/<name>/.handoff/<label>.md and appends to handoff_log.jsonl; best-effort gh issue create if gh available. Triggered by every guru/architect agent at handoff time. Tool-agnostic — shared verbatim with the open-source Babel harness (no EDA dependency)."
user-invocable: true
---

# bb-create-issue

## 职责

在 pipeline agent 之间创建一个带标签的 handoff。写 `designs/<name>/.handoff/<label>.md`，追加 `handoff_log.jsonl`，并在 `gh` 可用时 best-effort 创建 GitHub issue。

**Tool-agnostic** — 与开源 Babel harness 完全逐字共享同一规格。本 skill 只做文件 I/O 与可选的 `gh` 调用，不依赖任何 EDA 工具；Cadence harness 与 OSS harness 的 agent 在每个 handoff 点都调用本 skill，行为完全一致。每个 `bba-guru-*` / `bba-architect` 在阶段交接时调用。

- 调用者：所有 `bba-architect` / `bba-guru-*` orchestrator，以及用户显式 `/bb-create-issue`
- 关联：`bb-list-issues`（列 open handoff）、`bb-close-issue`（关闭 handoff）
- 禁止使用：Task / Agent / Skill

## Allow-list（label 严格枚举）

label 必须**精确**匹配以下之一（小写、kebab-case），不在列表内 → exit 3：

```
ready-for-rtl | ready-for-verification | ready-for-synth | ready-for-pd |
signoff | arch-needs-fix | rtl-needs-fix | synth-needs-fix | escalate-user |
pd-rework | pd-needs-fix
```

| label | 语义 | 典型 producer |
|-------|------|---------------|
| `ready-for-rtl` | MAS frozen，spec-review 通过，可进 RTL | bba-architect（经 `bb-spec-review` pass）|
| `ready-for-verification` | RTL lint + code-review 通过，可进仿真 | bba-guru-rtl |
| `ready-for-synth` | 仿真覆盖率达 gate，可进综合 | bba-guru-verification |
| `ready-for-pd` | 综合（Genus）通过，可进 PD | bba-guru-synthesis |
| `signoff` | 全流程（GDSII + in-design DRC/connectivity + LEC + Innovus timing/rail-analysis）通过；不代表 foundry physical LVS/DRC | bba-guru-pd |
| `arch-needs-fix` | spec-review 失败，MAS 需修 | bba-architect / bb-spec-review |
| `rtl-needs-fix` | lint/code-review 失败，RTL 需重生成 | bba-guru-rtl / bb-code-review |
| `synth-needs-fix` | Genus 综合 timing/area 超标 | bba-guru-synthesis |
| `pd-rework` | PD（Innovus）DRC/timing/IR 不达标需返工 | bba-guru-pd |
| `pd-needs-fix` | post-route LEC/DRC 失败需修（Conformal/physverify 发出，语义近 `pd-rework`）| bba-guru-pd / bb-invoke-conformal |
| `escalate-user` | 需用户决策（license 缺失、不可自动修复）| 任意 guru |

## Inputs

- `--label <label>` — **required**，allow-list 之一
- `--artifact <path>` — **required**，canonical artifact 路径（如 `designs/<name>/mas/mas.json`）
- `--body-file <path>` (optional) — markdown body 来源
- `--correlation-id <sha256>` (optional) — 失败 artifact 的 sha256，用于去重（fix M-07）
- `--design-name <name>` (optional) — 缺省时从 `--artifact` 推导
- `--summary <one-liner>` (optional) — 置于 body 顶部

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/.handoff/<label>.md` |
| `log_path` | `designs/<name>/.handoff/handoff_log.jsonl` |
| `gh_issue_url` | URL\|null |
| `valid` | bool |

## 4-Phase 执行

### Phase 1 — derive_design_name

```
if --design-name absent:
  parse from --artifact: matches "designs/([^/]+)/" → design_name
  if no match: error "cannot derive design_name", exit 2
```

### Phase 2 — write_handoff

LLM 直接调 `Write` 工具写出 `designs/<design_name>/.handoff/<label>.md`：

```markdown
# <label>
- timestamp: <ISO 8601 Beijing time>
- artifact: <path>
- correlation_id: <sha or NA>
- summary: <one-liner or "">
- body: <body-file content or stdin>
```

### Phase 3 — append_log

调 `Bash`：

```bash
mkdir -p designs/<design_name>/.handoff
LINE=$(printf '{"ts":"%s","label":"%s","artifact":"%s","correlation_id":"%s"}' \
  "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "<label>" "<artifact>" "<correlation_id_or_NA>")
echo "$LINE" >> designs/<design_name>/.handoff/handoff_log.jsonl
```

### Phase 4 — gh_best_effort

```bash
if command -v gh >/dev/null 2>&1; then
  gh issue create \
    --label "<label>" \
    --title "<label>: <design_name>" \
    --body-file designs/<design_name>/.handoff/<label>.md \
    2>/dev/null || true
fi
```

返回 `{artifact_path, log_path, gh_issue_url|null, valid:true}`。

## Failure Modes

| 状态 | 退出码 |
|------|--------|
| design_name 不可推导 | 2 |
| label 不在 allow-list | 3 |
| Write 失败 | 返回 `{valid:false, error:"write failed"}` |

## 与 PostToolUse hook 联动

写入 `<label>.md` 后由 `bb-hook-pipeline-advance.sh` 自动提示用户下一步 agent；`*-needs-fix.md` 由 `bb-hook-validate-input-schema.sh` 在上游 artifact 缺失或 schema 失败时落盘（并非一个独立的 create-fix-issue hook）。

## Allow-list（完整列表，供校验）

```
ready-for-rtl, ready-for-verification, ready-for-synth, ready-for-pd, signoff,
arch-needs-fix, rtl-needs-fix, synth-needs-fix, pd-rework, pd-needs-fix, escalate-user
```

## 资源索引

本 skill 无外部脚本依赖（纯 Write + Bash）；与开源 Babel harness 共享同一规格，agent 据上述 4-Phase 即可执行。
