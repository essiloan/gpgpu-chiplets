# gpgpu-chiplets Repository Rebuild Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将当前 `essiloan/Babel` fork 的 tracked 快照重建为独立公开仓库 `essiloan/gpgpu-chiplets`，以 `develop` 上单一无父 root commit 开始历史，同时完整保留当前本地未提交配置。

**Architecture:** 在 `$TMPDIR` 创建当前 `develop` HEAD 的干净本地 clone，在 clone 中创建 orphan 分支、执行仓库身份层改名、提交唯一 root commit、清除旧 refs/reflog/不可达对象并推送新 GitHub 仓库。远程验证通过后，将新 Git 元数据和六个身份文件同步到活动工作目录，再重命名目录；旧 GitHub fork 仅在单独最终确认后删除。

**Tech Stack:** Git、GitHub CLI/MCP、ripgrep、uv、Markdown、TOML、GPLv3

## Global Constraints

- 新仓库必须是 `essiloan/gpgpu-chiplets`，可见性必须是 `PUBLIC`。
- 新仓库必须 `isFork=false`、`parent=null`。
- 最终默认分支和本地工作分支必须是 `develop`；`master` 只作为重建前基线。
- 新仓库必须只有一个无 parent 的 root commit，不保留旧提交父链、旧 tags、旧 remote refs 或旧 reflog。
- 最终 root commit 消息必须是 `chore: initialize gpgpu-chiplets repository`，并包含 `Co-Authored-By: Claude <noreply@anthropic.com>`。
- 当前 `.env.example` 工作区修改不得读取内容、覆盖或提交；只能通过 Git 状态和 index/blob 元数据确认其仍为未提交修改。
- 当前未跟踪的 shell、Git、IDE、Claude、MCP 配置不得读取、覆盖或提交。
- 只修改仓库身份层；不得全面替换 `.claude/**`、`/home/s8/Babel`、`babel_*` 或修复 harness 移植问题。
- 必须保留 `amoslee2011` 的 GPL 版权声明和第三方 submodule 来源。
- 创建新 GitHub 仓库和 push 已获批准；删除 `essiloan/Babel` 必须在新仓库全部验证后再次取得明确确认。
- 任何未预期 dirty 文件、同名目标仓库、同名目标目录或验证差异都必须 fail closed。

---

## File Map

- Modify: `README.md` — 对外项目标题、简介和品牌叙述；删除旧同步仓库链接。
- Modify: `CLAUDE.md` — 将 Git remotes 文档改为唯一的新 GitHub origin。
- Modify: `tutorial/02-prerequisites.md` — 更新通用 clone 目录名和正式 clone URL。
- Modify: `pyproject.toml` — 将 Python 根项目名改为 `gpgpu-chiplets`。
- Modify: `uv.lock` — 同步 editable 根包名，不变更依赖集合。
- Modify: `LICENSE` — 更新 GPL 示例中的项目名，保留原版权人。
- Preserve: `docs/superpowers/specs/2026-07-28-gpgpu-chiplets-repository-rebuild-design.md` — 已批准设计。
- Preserve: `docs/superpowers/plans/2026-07-28-gpgpu-chiplets-repository-rebuild.md` — 本实施计划，进入最终 root snapshot。
- External create: GitHub repository `essiloan/gpgpu-chiplets`。
- External delete after confirmation: GitHub repository `essiloan/Babel`。
- Local metadata replace: `/home/gyk/projects/Babel/.git`。
- Local directory rename: `/home/gyk/projects/Babel` → `/home/gyk/projects/gpgpu-chiplets`。

## Shared Paths and Safety Files

Every shell block that needs these paths must redeclare them because shell state does not persist between tool calls:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
STATUS_BEFORE="${TMPDIR}/gpgpu-chiplets-status.before"
OLD_GIT_BACKUP="${TMPDIR}/Babel.git.before-gpgpu-chiplets"
NEW_DIR=/home/gyk/projects/gpgpu-chiplets
```

---

### Task 1: Freeze the Preflight Contract

**Files:**
- Read metadata only: `/home/gyk/projects/Babel/.git`
- Create temporary names-only snapshot: `$TMPDIR/gpgpu-chiplets-status.before`

**Interfaces:**
- Consumes: approved design and current `develop` HEAD.
- Produces: verified source SHA and an exact names-only dirty-state baseline used by Tasks 2 and 6.

- [ ] **Step 1: Verify the active repository and branch**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
git -C "$SOURCE_DIR" rev-parse --show-toplevel
git -C "$SOURCE_DIR" branch --show-current
git -C "$SOURCE_DIR" log -1 --oneline --decorate
test -d "$SOURCE_DIR/.git"
```

Expected:
- top level is `/home/gyk/projects/Babel`;
- branch is `develop`;
- `.git` is a normal directory;
- HEAD includes the approved design and plan commits before history rebuilding.

- [ ] **Step 2: Capture and verify the names-only dirty state**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
STATUS_BEFORE="${TMPDIR}/gpgpu-chiplets-status.before"
EXPECTED_STATUS="${TMPDIR}/gpgpu-chiplets-status.expected"

git -C "$SOURCE_DIR" status --porcelain=v1 > "$STATUS_BEFORE"
printf '%s\n' \
  ' M .env.example' \
  '?? .bash_profile' \
  '?? .bashrc' \
  '?? .claude/launch.json' \
  '?? .claude/loop.md' \
  '?? .claude/output-styles' \
  '?? .claude/routines' \
  '?? .claude/workflows' \
  '?? .gitconfig' \
  '?? .idea' \
  '?? .mcp.json' \
  '?? .profile' \
  '?? .ripgreprc' \
  '?? .vscode' \
  '?? .zprofile' \
  '?? .zshrc' > "$EXPECTED_STATUS"

diff -u "$EXPECTED_STATUS" "$STATUS_BEFORE"
```

Expected: `diff` exits 0 and prints no differences. If any additional or missing path appears, stop and ask the user how to handle it.

- [ ] **Step 3: Verify local destinations are unused**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
OLD_GIT_BACKUP="${TMPDIR}/Babel.git.before-gpgpu-chiplets"
NEW_DIR=/home/gyk/projects/gpgpu-chiplets

test ! -e "$BUILD_DIR"
test ! -e "$OLD_GIT_BACKUP"
test ! -e "$NEW_DIR"
```

Expected: all three tests exit 0. Never overwrite an existing path.

- [ ] **Step 4: Verify GitHub source metadata and target absence**

Run:

```bash
gh repo view essiloan/Babel \
  --json nameWithOwner,isFork,parent,visibility,defaultBranchRef,url

if gh repo view essiloan/gpgpu-chiplets --json nameWithOwner >/dev/null 2>&1; then
  printf '%s\n' 'BLOCKED: essiloan/gpgpu-chiplets already exists' >&2
  exit 1
fi
```

Expected:
- source is `essiloan/Babel`, `isFork=true`, parent owner is `amoslee2026`;
- target lookup fails because it does not exist.

- [ ] **Step 5: Record the immutable source SHA**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
git -C "$SOURCE_DIR" rev-parse HEAD > "${TMPDIR}/gpgpu-chiplets-source.sha"
git -C "$SOURCE_DIR" status --short --branch
```

Expected: source SHA is recorded without reading any ignored or environment-file content.

---

### Task 2: Build the Isolated Orphan Snapshot

**Files:**
- Modify in isolated clone: `README.md`
- Modify in isolated clone: `CLAUDE.md`
- Modify in isolated clone: `tutorial/02-prerequisites.md`
- Modify in isolated clone: `pyproject.toml`
- Modify in isolated clone: `uv.lock`
- Modify in isolated clone: `LICENSE`

**Interfaces:**
- Consumes: source SHA from Task 1.
- Produces: an uncommitted orphan worktree at `$BUILD_DIR` with exactly six identity files changed relative to the old `develop` snapshot.

- [ ] **Step 1: Create a separate local clone without copying dirty files**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
SOURCE_SHA="$(tr -d '\n' < "${TMPDIR}/gpgpu-chiplets-source.sha")"

git clone --no-hardlinks --branch develop "$SOURCE_DIR" "$BUILD_DIR"
test "$(git -C "$BUILD_DIR" rev-parse HEAD)" = "$SOURCE_SHA"
test -z "$(git -C "$BUILD_DIR" status --porcelain=v1)"
```

Expected: clean clone at the recorded source SHA. The clone contains no source-worktree dirty or untracked content.

- [ ] **Step 2: Create the orphan work branch before editing**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" checkout --orphan rebuilt-develop
git -C "$BUILD_DIR" branch --show-current
```

Expected: branch is `rebuilt-develop`; files and index represent the previous `develop` snapshot, but the new branch has no commit yet.

- [ ] **Step 3: Update `README.md` identity text**

Use exact replacements in `$BUILD_DIR/README.md`.

Replace:

```markdown
# Babel v1.3

这是一个开源的AI原生Chiplet设计流程，基于开源EDA工具链和AI Coding Agent

#同步更新
https://www.gitlink.org.cn/amoslee2011/Babel
https://github.com/amoslee2026/Babel
```

with:

```markdown
# gpgpu-chiplets

面向 GPGPU Chiplet 的开源设计与验证项目，包含规格、RTL、验证、综合和物理设计流程。
```

Also replace these exact prose strings:

```text
Babel 采用 5-agent 流水线架构
```

```text
gpgpu-chiplets 采用 5-agent 流水线架构
```

and:

```text
Babel v1.2 引入完整的 spec ↔ code 双向追溯体系
```

```text
gpgpu-chiplets 引入完整的 spec ↔ code 双向追溯体系
```

Do not rename `babel_traceability.py` or other internal identifiers.

- [ ] **Step 4: Update the root `CLAUDE.md` remote contract**

Replace this exact block in `$BUILD_DIR/CLAUDE.md`:

```markdown
## Git Remotes
| Remote | URL | 用途 |
|--------|-----|------|
| origin | gitlink.org.cn/amoslee2011/Babel.git | 主仓库 |
| github | github.com/amoslee2026/Babel.git | 镜像 |

`git push origin` 会同步推送到两边。
```

with:

```markdown
## Git Remote
| Remote | URL | 用途 |
|--------|-----|------|
| origin | github.com/essiloan/gpgpu-chiplets.git | 主仓库 |
```

- [ ] **Step 5: Update clone examples in `tutorial/02-prerequisites.md`**

Apply these exact replacements in the isolated file:

```text
git clone <repo-url> Babel
```

→

```text
git clone <repo-url> gpgpu-chiplets
```

Replace every exact line `cd Babel` with `cd gpgpu-chiplets`. Leave `cd ~/wrk/Babel` and tutorial descriptions of the historical Babel NPU unchanged because they are harness/domain context, not clone identity.

Replace:

```text
# 克隆 Babel 项目
git clone https://gitlink.org.cn/amoslee2011/Babel.git
```

with:

```text
# 克隆 gpgpu-chiplets 项目
git clone https://github.com/essiloan/gpgpu-chiplets.git
```

- [ ] **Step 6: Update Python project metadata**

In `$BUILD_DIR/pyproject.toml`, replace:

```toml
name = "babel"
```

with:

```toml
name = "gpgpu-chiplets"
```

In the editable root package block in `$BUILD_DIR/uv.lock`, replace only the package at the block beginning near the existing `source = { virtual = "." }`:

```toml
[[package]]
name = "babel"
version = "0.1.0"
source = { virtual = "." }
```

with:

```toml
[[package]]
name = "gpgpu-chiplets"
version = "0.1.0"
source = { virtual = "." }
```

Do not replace the third-party Python package named `babel` if one appears elsewhere.

- [ ] **Step 7: Update the GPL example project name without changing ownership**

In `$BUILD_DIR/LICENSE`, replace:

```text
     Babel
     Copyright (C) 2026  amoslee2011
```

with:

```text
     gpgpu-chiplets
     Copyright (C) 2026  amoslee2011
```

Also replace:

```text
     Babel  Copyright (C) 2026  amoslee2011
```

with:

```text
     gpgpu-chiplets  Copyright (C) 2026  amoslee2011
```

Expected: the original copyright holder remains intact.

---

### Task 3: Validate and Review the Identity Delta

**Files:**
- Validate: the six isolated identity files from Task 2.

**Interfaces:**
- Consumes: uncommitted orphan snapshot from Task 2.
- Produces: reviewed, lock-consistent identity delta eligible for the single root commit.

- [ ] **Step 1: Verify the change scope against the old snapshot**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
ACTUAL="${TMPDIR}/gpgpu-chiplets-identity-files.actual"
EXPECTED="${TMPDIR}/gpgpu-chiplets-identity-files.expected"

git -C "$BUILD_DIR" diff --name-only develop -- | sort > "$ACTUAL"
printf '%s\n' \
  'CLAUDE.md' \
  'LICENSE' \
  'README.md' \
  'pyproject.toml' \
  'tutorial/02-prerequisites.md' \
  'uv.lock' > "$EXPECTED"
diff -u "$EXPECTED" "$ACTUAL"
```

Expected: exactly six files changed relative to the old `develop` snapshot.

- [ ] **Step 2: Verify removed repository identities and retained attribution**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

if rg -n -i \
  'amoslee2026/Babel|amoslee2011/Babel|essiloan/Babel|gitlink\.org\.cn/[^[:space:]]*/Babel' \
  "$BUILD_DIR/README.md" \
  "$BUILD_DIR/CLAUDE.md" \
  "$BUILD_DIR/tutorial/02-prerequisites.md" \
  "$BUILD_DIR/pyproject.toml" \
  "$BUILD_DIR/uv.lock" \
  "$BUILD_DIR/LICENSE"; then
  printf '%s\n' 'BLOCKED: legacy repository identity remains' >&2
  exit 1
fi

rg -n '^# gpgpu-chiplets$' "$BUILD_DIR/README.md"
rg -n 'github\.com/essiloan/gpgpu-chiplets\.git' \
  "$BUILD_DIR/CLAUDE.md" "$BUILD_DIR/tutorial/02-prerequisites.md"
rg -n 'Copyright \(C\) 2026  amoslee2011' "$BUILD_DIR/LICENSE"
```

Expected: no legacy repository identity match; new name, URL and original copyright each match.

- [ ] **Step 3: Verify Python lock coherence without changing dependencies**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

test "$(rg -c '^name = "gpgpu-chiplets"$' "$BUILD_DIR/pyproject.toml")" -eq 1
test "$(rg -c '^name = "gpgpu-chiplets"$' "$BUILD_DIR/uv.lock")" -eq 1
uv lock --directory "$BUILD_DIR" --check
```

Expected: all checks pass; `uv lock --check` makes no file change and does not require dependency upgrades.

- [ ] **Step 4: Run whitespace and patch review**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" diff --check develop --
git -C "$BUILD_DIR" diff --stat develop --
git -C "$BUILD_DIR" diff develop -- \
  README.md CLAUDE.md tutorial/02-prerequisites.md pyproject.toml uv.lock LICENSE
```

Expected: `diff --check` passes. Review confirms no harness-wide rename and no unrelated dependency or submodule change.

- [ ] **Step 5: Obtain an independent read-only review of the six-file delta**

Launch a `general-purpose` reviewer agent with this exact scope:

```text
Read only $BUILD_DIR and the approved design spec. Review `git diff develop -- README.md CLAUDE.md tutorial/02-prerequisites.md pyproject.toml uv.lock LICENSE` for repository-identity correctness, accidental harness-wide rename, attribution loss, lock inconsistency, unrelated edits, or secret/config inclusion. Do not modify files. Report findings by severity and explicitly state whether the delta is safe to commit.
```

Expected: no CRITICAL or HIGH finding. Resolve any verified finding in the isolated clone, then rerun Steps 1–4 before continuing.

---

### Task 4: Create and Sanitize the Single Root Commit

**Files:**
- Stage and commit: all tracked project files in the isolated clone.
- Preserve from source snapshot: `.env.example` committed baseline and all gitlink entries.

**Interfaces:**
- Consumes: validated orphan worktree from Task 3.
- Produces: sanitized local repository whose only reachable commit is root `develop`.

- [ ] **Step 1: Stage the complete clean snapshot**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" add --all
git -C "$BUILD_DIR" diff --cached --check
```

Expected: complete source snapshot plus six approved identity changes is staged.

- [ ] **Step 2: Prove user configuration files are absent and `.env.example` uses the committed baseline**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

if git -C "$BUILD_DIR" diff --cached --name-only | rg \
  '(^|/)(\.bash_profile|\.bashrc|\.gitconfig|\.mcp\.json|\.profile|\.ripgreprc|\.zprofile|\.zshrc)$|(^|/)(\.idea|\.vscode)(/|$)|^\.claude/(launch\.json|loop\.md|output-styles|routines|workflows)(/|$)'; then
  printf '%s\n' 'BLOCKED: user configuration entered the root snapshot' >&2
  exit 1
fi

SOURCE_ENV_BLOB="$(git -C "$BUILD_DIR" rev-parse develop:.env.example)"
INDEX_ENV_BLOB="$(git -C "$BUILD_DIR" ls-files -s -- .env.example | cut -d' ' -f2)"
test "$SOURCE_ENV_BLOB" = "$INDEX_ENV_BLOB"

OLD_GITLINKS="${TMPDIR}/gpgpu-chiplets-gitlinks.old"
NEW_GITLINKS="${TMPDIR}/gpgpu-chiplets-gitlinks.new"
git -C "$BUILD_DIR" ls-tree -r develop | \
  perl -ne 'print "$1\t$2\n" if /^160000 commit (\S+)\t(.+)$/' > "$OLD_GITLINKS"
git -C "$BUILD_DIR" ls-files -s | \
  perl -ne 'print "$1\t$2\n" if /^160000 (\S+) 0\t(.+)$/' > "$NEW_GITLINKS"
diff -u "$OLD_GITLINKS" "$NEW_GITLINKS"
```

Expected: no user configuration path is staged; the `.env.example` index blob is exactly the old committed blob, not the active worktree modification; every submodule gitlink path and object ID is unchanged.

- [ ] **Step 3: Create the only root commit**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" commit -m $'chore: initialize gpgpu-chiplets repository\n\nCo-Authored-By: Claude <noreply@anthropic.com>'
git -C "$BUILD_DIR" branch -M develop
```

Expected: commit succeeds and current branch is `develop`. If a hook fails only because of an explicitly out-of-scope harness migration check, stop and report the exact hook failure before considering any bypass.

- [ ] **Step 4: Remove old refs, reflogs and unreachable fork objects inside the isolated clone**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

git -C "$BUILD_DIR" remote remove origin
git -C "$BUILD_DIR" for-each-ref --format='delete %(refname)' refs/tags | git -C "$BUILD_DIR" update-ref --stdin
git -C "$BUILD_DIR" reflog expire --expire=now --expire-unreachable=now --all
git -C "$BUILD_DIR" gc --prune=now
```

Expected: only the new local `refs/heads/develop` remains reachable. This cleanup affects only the temporary clone created by this plan.

- [ ] **Step 5: Verify one reachable root commit and no old references**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

test "$(git -C "$BUILD_DIR" rev-list --all --count)" -eq 1
test -z "$(git -C "$BUILD_DIR" cat-file -p HEAD | rg '^parent ' || true)"
test "$(git -C "$BUILD_DIR" branch --show-current)" = develop
test -z "$(git -C "$BUILD_DIR" remote)"
test -z "$(git -C "$BUILD_DIR" tag -l)"
test -z "$(git -C "$BUILD_DIR" fsck --no-reflogs --unreachable 2>/dev/null)"
git -C "$BUILD_DIR" log --oneline --decorate --all
```

Expected: one commit, no parent, no remotes, no tags, no unreachable object report.

---

### Task 5: Create and Verify the Independent GitHub Repository

**Files:**
- External create: `https://github.com/essiloan/gpgpu-chiplets`
- External push: branch `develop`

**Interfaces:**
- Consumes: sanitized root-only repository from Task 4.
- Produces: public non-fork GitHub repository with `develop` as default branch and matching root SHA.

- [ ] **Step 1: Recheck target absence immediately before creation**

Run:

```bash
if gh repo view essiloan/gpgpu-chiplets --json nameWithOwner >/dev/null 2>&1; then
  printf '%s\n' 'BLOCKED: target repository appeared after preflight' >&2
  exit 1
fi
```

Expected: repository still does not exist.

- [ ] **Step 2: Create the empty public repository using GitHub MCP**

Call `mcp__github__create_repository` with:

```json
{
  "name": "gpgpu-chiplets",
  "description": "Open-source GPGPU chiplet design, RTL, verification, synthesis, and physical-design project.",
  "private": false,
  "autoInit": false
}
```

Expected: repository URL is `https://github.com/essiloan/gpgpu-chiplets`; it has no initialized commit.

- [ ] **Step 3: Add the new origin and push `develop`**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" remote add origin https://github.com/essiloan/gpgpu-chiplets.git
git -C "$BUILD_DIR" push -u origin develop
```

Expected: push succeeds and upstream is `origin/develop`.

- [ ] **Step 4: Set and discover the default branch**

Run:

```bash
gh repo edit essiloan/gpgpu-chiplets --default-branch develop
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
git -C "$BUILD_DIR" remote set-head origin -a
```

Expected: GitHub and local remote HEAD resolve to `develop`.

- [ ] **Step 5: Verify public, non-fork identity and SHA equality**

Run:

```bash
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
LOCAL_SHA="$(git -C "$BUILD_DIR" rev-parse HEAD)"
REMOTE_SHA="$(git -C "$BUILD_DIR" ls-remote origin refs/heads/develop | cut -f1)"
test "$LOCAL_SHA" = "$REMOTE_SHA"

gh repo view essiloan/gpgpu-chiplets \
  --json nameWithOwner,isFork,parent,visibility,defaultBranchRef,url

test "$(git -C "$BUILD_DIR" rev-list --all --count)" -eq 1
git -C "$BUILD_DIR" status --short --branch
```

Expected JSON semantics:
- `nameWithOwner=essiloan/gpgpu-chiplets`
- `isFork=false`
- `parent=null`
- `visibility=PUBLIC`
- `defaultBranchRef.name=develop`

Expected Git semantics: local and remote SHAs match; worktree is clean and tracks `origin/develop`.

---

### Task 6: Install the New Git Metadata into the Active Workspace

**Files:**
- Overwrite approved identity files only in `/home/gyk/projects/Babel`.
- Move old metadata: `/home/gyk/projects/Babel/.git` → `$TMPDIR/Babel.git.before-gpgpu-chiplets`.
- Copy new metadata: `$BUILD_DIR/.git` → `/home/gyk/projects/Babel/.git`.

**Interfaces:**
- Consumes: verified root-only clone and preflight status snapshot.
- Produces: active workspace on root-only `develop`, while preserving the exact original dirty/untracked names.

- [ ] **Step 1: Reverify the source workspace has not changed since preflight**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
STATUS_BEFORE="${TMPDIR}/gpgpu-chiplets-status.before"
STATUS_NOW="${TMPDIR}/gpgpu-chiplets-status.before-switch"

git -C "$SOURCE_DIR" status --porcelain=v1 > "$STATUS_NOW"
diff -u "$STATUS_BEFORE" "$STATUS_NOW"
```

Expected: no difference. Stop on any drift.

- [ ] **Step 2: Copy only the six approved identity files from the isolated clone**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"

cp -a "$BUILD_DIR/README.md" "$SOURCE_DIR/README.md"
cp -a "$BUILD_DIR/CLAUDE.md" "$SOURCE_DIR/CLAUDE.md"
cp -a "$BUILD_DIR/tutorial/02-prerequisites.md" "$SOURCE_DIR/tutorial/02-prerequisites.md"
cp -a "$BUILD_DIR/pyproject.toml" "$SOURCE_DIR/pyproject.toml"
cp -a "$BUILD_DIR/uv.lock" "$SOURCE_DIR/uv.lock"
cp -a "$BUILD_DIR/LICENSE" "$SOURCE_DIR/LICENSE"
```

Expected: no other active-worktree path is overwritten.

- [ ] **Step 3: Move the old `.git` aside and install the sanitized `.git`**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
BUILD_DIR="${TMPDIR}/gpgpu-chiplets-rebuild"
OLD_GIT_BACKUP="${TMPDIR}/Babel.git.before-gpgpu-chiplets"

test -d "$SOURCE_DIR/.git"
test ! -e "$OLD_GIT_BACKUP"
mv "$SOURCE_DIR/.git" "$OLD_GIT_BACKUP"
cp -a "$BUILD_DIR/.git" "$SOURCE_DIR/.git"
```

Expected: old metadata exists only at the temporary backup path; active `.git` is the verified new repository metadata.

- [ ] **Step 4: Verify active repository identity and root-only history**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel

test "$(git -C "$SOURCE_DIR" branch --show-current)" = develop
test "$(git -C "$SOURCE_DIR" remote get-url origin)" = https://github.com/essiloan/gpgpu-chiplets.git
test "$(git -C "$SOURCE_DIR" rev-list --all --count)" -eq 1
test -z "$(git -C "$SOURCE_DIR" cat-file -p HEAD | rg '^parent ' || true)"
git -C "$SOURCE_DIR" fsck --full
git -C "$SOURCE_DIR" status --short --branch
```

Expected: root-only `develop`, new origin, valid object database.

- [ ] **Step 5: Prove the dirty/untracked names are unchanged**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
STATUS_BEFORE="${TMPDIR}/gpgpu-chiplets-status.before"
STATUS_AFTER="${TMPDIR}/gpgpu-chiplets-status.after-switch"

git -C "$SOURCE_DIR" status --porcelain=v1 > "$STATUS_AFTER"
diff -u "$STATUS_BEFORE" "$STATUS_AFTER"
```

Expected: exact match. In particular, `.env.example` remains modified and all prior untracked configuration paths remain untracked.

- [ ] **Step 6: Verify local and GitHub SHAs still match**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
LOCAL_SHA="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
REMOTE_SHA="$(git -C "$SOURCE_DIR" ls-remote origin refs/heads/develop | cut -f1)"
test "$LOCAL_SHA" = "$REMOTE_SHA"
```

Expected: SHA equality.

---

### Task 7: Rename the Local Project Directory Safely

**Files:**
- Move: `/home/gyk/projects/Babel` → `/home/gyk/projects/gpgpu-chiplets`
- Create temporary session bridge: `/home/gyk/projects/Babel` symlink → `gpgpu-chiplets`

**Interfaces:**
- Consumes: verified active workspace from Task 6.
- Produces: correctly named local directory while keeping the current session operable until the final external-delete decision.

- [ ] **Step 1: Recheck destination absence**

Run:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
NEW_DIR=/home/gyk/projects/gpgpu-chiplets

test -d "$SOURCE_DIR"
test ! -e "$NEW_DIR"
```

Expected: old directory exists and new path is unused.

- [ ] **Step 2: Move the directory and create a temporary compatibility symlink**

Run as one command block:

```bash
SOURCE_DIR=/home/gyk/projects/Babel
NEW_DIR=/home/gyk/projects/gpgpu-chiplets

mv "$SOURCE_DIR" "$NEW_DIR"
ln -s gpgpu-chiplets "$SOURCE_DIR"
```

Expected: actual directory is `gpgpu-chiplets`; the old path is only a temporary symlink so the active session can finish safely.

- [ ] **Step 3: Verify repository state through the new path**

Run:

```bash
NEW_DIR=/home/gyk/projects/gpgpu-chiplets

test -d "$NEW_DIR/.git"
test "$(git -C "$NEW_DIR" branch --show-current)" = develop
test "$(git -C "$NEW_DIR" remote get-url origin)" = https://github.com/essiloan/gpgpu-chiplets.git
test "$(git -C "$NEW_DIR" rev-list --all --count)" -eq 1
git -C "$NEW_DIR" status --short --branch
```

Expected: repository remains valid and prior dirty/untracked names remain visible.

---

### Task 8: Final Destructive Gate and Old Fork Removal

**Files:**
- External delete after user confirmation: `essiloan/Babel`
- Remove temporary symlink created by Task 7: `/home/gyk/projects/Babel`

**Interfaces:**
- Consumes: all successful validations from Tasks 1–7.
- Produces: no remaining GitHub fork repository and no old local directory alias.

- [ ] **Step 1: Present the final evidence and stop for confirmation**

Present these verified facts to the user:

```text
new repository: essiloan/gpgpu-chiplets
visibility: PUBLIC
isFork: false
parent: null
default branch: develop
reachable commit count: 1
root has parent: no
local path: /home/gyk/projects/gpgpu-chiplets
old repository pending deletion: essiloan/Babel
```

Ask an explicit yes/no question that states deletion is irreversible. Do not execute Step 2 without an affirmative answer.

- [ ] **Step 2: Revalidate the old repository target immediately before deletion**

After confirmation, run:

```bash
gh repo view essiloan/Babel \
  --json nameWithOwner,isFork,parent,visibility,url
```

Expected: exact target is still `essiloan/Babel` and `isFork=true`. If metadata differs, stop instead of deleting.

- [ ] **Step 3: Delete the old fork**

Run only after Step 1 confirmation and Step 2 validation:

```bash
gh api --method DELETE repos/essiloan/Babel
```

Expected: HTTP success with no response body. If GitHub reports missing `delete_repo` authorization or another error, report it verbatim and do not claim deletion.

- [ ] **Step 4: Verify deletion, remove the temporary symlink, and run final checks**

Run this as the final tool command of the session because removing the old-path symlink may invalidate the harness launch directory:

```bash
NEW_DIR=/home/gyk/projects/gpgpu-chiplets
OLD_LINK=/home/gyk/projects/Babel

if gh repo view essiloan/Babel --json nameWithOwner >/dev/null 2>&1; then
  printf '%s\n' 'BLOCKED: old repository still exists' >&2
  exit 1
fi

test -L "$OLD_LINK"
unlink "$OLD_LINK"

test "$(git -C "$NEW_DIR" branch --show-current)" = develop
test "$(git -C "$NEW_DIR" remote get-url origin)" = https://github.com/essiloan/gpgpu-chiplets.git
test "$(git -C "$NEW_DIR" rev-list --all --count)" -eq 1
git -C "$NEW_DIR" status --short --branch
gh repo view essiloan/gpgpu-chiplets \
  --json nameWithOwner,isFork,parent,visibility,defaultBranchRef,url
```

Expected: old repo lookup fails; old symlink is gone; new local and GitHub repositories satisfy every completion criterion.

---

## Final Reporting Requirements

The completion report must state:

- new GitHub URL;
- final `develop` root SHA;
- confirmation that the root has no parent and reachable commit count is one;
- confirmation that GitHub reports `isFork=false`, `parent=null`, `PUBLIC`, default `develop`;
- final local directory path;
- exact preserved local dirty/untracked status;
- whether old `essiloan/Babel` was deleted or remains because confirmation/authorization was unavailable;
- every skipped harness validation, explicitly attributed to the approved migration-ignore scope;
- any command or verification that failed, without presenting partial work as complete.
