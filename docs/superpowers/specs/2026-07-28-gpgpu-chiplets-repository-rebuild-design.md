# gpgpu-chiplets 仓库独立重建设计

日期：2026-07-28

## 1. 背景

当前本地项目的 GitHub remote 为 `https://github.com/essiloan/Babel.git`。GitHub 元数据显示该仓库为公开 fork，父仓库是 `amoslee2026/Babel`，当前默认分支为 `master`。

目标是在 GitHub 用户 `essiloan` 下创建一个名为 `gpgpu-chiplets` 的全新公开仓库，使其不属于原 Babel fork network，并以无父提交的单一 root commit 重新开始 Git 历史。本次工作分支为 `develop`；现有 `master` 只作为重建前主分支基线，不承载本次最终提交。

当前工作区已有一项 tracked 修改（`.env.example`）以及多项未跟踪的 shell、Git、IDE、Claude 和 MCP 配置文件。这些内容不属于本次工作，必须保持本地原状，不读取、不覆盖、不提交。

## 2. 已确认决策

- 新仓库：`essiloan/gpgpu-chiplets`
- 可见性：Public
- GitHub 仓库类型：全新独立仓库，不使用 GitHub fork 操作
- Git 历史：不保留旧提交父链，以当前 `HEAD` 的 tracked 快照为基线生成单一 root commit
- 工作与发布分支：`develop`
- 新仓库默认分支：`develop`
- 本地执行方式：在 `$TMPDIR` 的干净副本中隔离重建
- 改名深度：仓库身份层
- Harness 迁移问题：本次明确忽略
- 既有 dirty/untracked 内容：全部排除并保留本地
- 旧 GitHub fork：新仓库和本地切换全部验证通过后删除；删除前再次取得不可逆操作确认

## 3. 范围

### 3.1 仓库身份层变更

1. `README.md`
   - 标题更新为 `gpgpu-chiplets`。
   - 删除 `amoslee2011/Babel` 和 `amoslee2026/Babel` 同步链接。
   - 将面向用户的项目品牌叙述更新为 `gpgpu-chiplets`。
   - 保留真实内部代码标识符，例如 `babel_traceability.py`。

2. `CLAUDE.md`
   - Git remotes 表仅保留：
     `origin = https://github.com/essiloan/gpgpu-chiplets.git`。
   - 删除旧 Gitlink 主仓库、旧 GitHub 镜像和双边同步推送说明。

3. `tutorial/02-prerequisites.md`
   - clone URL 更新为新 GitHub 仓库。

4. `pyproject.toml` 与 `uv.lock`
   - 根项目名更新为 `gpgpu-chiplets`。
   - 保证锁文件根包元数据与 `pyproject.toml` 一致。

5. `LICENSE`
   - GPL 示例段中的项目名称从 `Babel` 更新为 `gpgpu-chiplets`。
   - 保留 `amoslee2011` 的原版权声明。版权归属不是 fork 元数据，仓库重建不得抹除原作者归属。

6. Git/GitHub 身份
   - 新 remote：`https://github.com/essiloan/gpgpu-chiplets.git`。
   - 当前工作目录最终重命名为 `/home/gyk/projects/gpgpu-chiplets`。
   - GitHub 仓库描述更新为 GPGPU Chiplet 项目的独立描述，不引用旧 fork 身份。

### 3.2 明确不在范围内

- 不全面替换 `.claude/**`、`doc/cadence_harness/**`、脚本、schema、测试和生成物中的 `Babel`。
- 不迁移或修复 `/home/s8/Babel` 固定路径。
- 不重命名 `babel_*` 脚本或其他 harness 内部稳定标识。
- 不解决 Cadence/open-source harness 因移植产生的架构、路径、工具或验证问题。
- 不修改第三方 submodule URL 或移除必要的第三方来源归属。
- 不读取或提交 `.env.example` 的既有工作区修改。
- 不读取、修改或提交当前未跟踪的 shell、Git、IDE、Claude、MCP 配置文件。

## 4. 重建架构

### 4.1 隔离构建区

在 `$TMPDIR` 创建当前仓库 `HEAD` 的本地干净副本。该副本只包含已提交的 tracked 基线，不包含当前工作区的 dirty/untracked 内容。

所有仓库身份文件修改、锁文件同步、orphan 分支创建、`git add`、`git commit` 和首次 `git push` 都在隔离副本中完成。这样可确保最终 root commit 不会意外包含用户配置或环境文件修改。

### 4.2 新 root commit

隔离副本创建名为 `develop` 的 orphan 分支。提交前执行精确身份清理和最小验证，然后在干净副本中执行 `git add --all`。

最终提交消息：

```text
chore: initialize gpgpu-chiplets repository
```

该提交没有 parent，是新仓库唯一的历史根节点。

### 4.3 GitHub 仓库

创建空的公开仓库 `essiloan/gpgpu-chiplets`，不自动初始化 README、LICENSE 或 `.gitignore`，避免产生第二个 root commit。将隔离副本的 `origin` 设置为新仓库并推送：

```text
git push -u origin develop
```

首次推送后确认 GitHub 默认分支为 `develop`。

### 4.4 当前工作目录切换

只有在新 GitHub 仓库通过远程验证后，才切换当前工作目录：

1. 将当前 `.git` 移至 `$TMPDIR` 作为短期回退副本。
2. 从隔离副本同步已批准的仓库身份文件到当前工作目录。
3. 安装新仓库 Git 元数据，使当前目录位于 `develop` 并跟踪 `origin/develop`。
4. 验证当前 tracked 文件树与远程 root commit 一致。
5. 验证原有 `.env.example` 修改及未跟踪用户配置仍保持本地未提交状态。
6. 将目录从 `/home/gyk/projects/Babel` 重命名为 `/home/gyk/projects/gpgpu-chiplets`。

旧 Git 元数据回退副本不进入项目目录，也不进入新提交。

## 5. 旧 fork 删除

删除 `essiloan/Babel` 是不可逆的外部操作，必须满足全部前置条件：

- 新仓库 `essiloan/gpgpu-chiplets` 可访问。
- 新仓库为 Public。
- `isFork=false` 且没有 parent。
- 默认分支为 `develop`。
- 远程 root commit 与隔离副本、本地当前项目 SHA 一致。
- 当前项目已使用新 remote，并位于 `develop`。
- 本地 dirty/untracked 内容未丢失、未进入提交。

满足条件后，再向用户请求一次明确的最终删除确认。只有获得确认后才删除旧 fork。

## 6. 验证方案

### 6.1 文件与身份验证

- `git diff --check` 通过。
- `pyproject.toml` 与 `uv.lock` 的根项目名一致。
- 身份层文件中不存在以下旧仓库标识：
  - `amoslee2026/Babel`
  - `amoslee2011/Babel`
  - `essiloan/Babel`
  - 旧 Gitlink Babel URL
- GPL 原版权声明仍保留。
- 第三方 submodule URL 未被无关改写。

### 6.2 Git 验证

- 当前分支名为 `develop`。
- `develop` 跟踪 `origin/develop`。
- root commit 没有 parent。
- root commit tree 与远程 `develop` tree 一致。
- 新提交中不包含当前未跟踪用户配置。
- `.env.example` 的既有修改仍是本地未提交修改。

### 6.3 GitHub 验证

- 仓库全名为 `essiloan/gpgpu-chiplets`。
- 可见性为 Public。
- `isFork=false`。
- `parent=null`。
- 默认分支为 `develop`。
- 远程 commit SHA 与隔离副本、本地当前项目一致。

### 6.4 明确跳过的验证

本次不运行、不修复，也不以结果阻塞仓库重建的检查包括：

- Cadence/open-source harness 全量布局审计。
- RTL、verification、synthesis、physical-design 流程测试。
- 固定 `/home/s8/Babel` 路径的迁移检查。
- 与仓库身份重建无直接关系的 harness 回归。

## 7. 失败处理

- 新仓库创建或首次 push 失败：不触碰当前项目 `.git`。
- 身份文件或锁文件验证失败：不创建 root commit，修正后重新验证。
- 当前 Git 元数据切换失败：使用 `$TMPDIR` 中的旧 `.git` 回退。
- 本地目录改名失败：保留已验证的新仓库和 `develop` 分支，并明确报告路径未完成。
- 旧 fork 删除失败：保留原始错误并报告，不影响新仓库有效性。
- 任一阶段发现工作区出现未预期的新增 dirty 文件：停止，不扩大 `git add` 范围。

## 8. 完成标准

当且仅当以下条件全部成立，仓库重建主体工作完成：

1. `essiloan/gpgpu-chiplets` 已创建且不是 fork。
2. 新仓库是 Public，默认分支为 `develop`。
3. `develop` 仅含一个无 parent 的 root commit。
4. root commit 包含仓库身份层改名，不包含既有 dirty/untracked 用户内容。
5. 当前本地项目跟踪新仓库的 `develop`。
6. 本地目录名为 `gpgpu-chiplets`。
7. 原有 `.env.example` 修改和未跟踪配置仍保持本地原状。
8. 旧 `essiloan/Babel` fork 仅在最终确认后删除；若用户尚未最终确认，则明确记录为唯一待办项。
