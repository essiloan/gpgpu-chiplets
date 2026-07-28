# 工具升级记录 — 基于本机软件盘点的 harness 工具替换

- 日期：2026-07-08
- 背景：ASAP7 ADN 许可证墙暂时搁置；先详细盘点本机系统级/用户级软件，把 harness 架构中可替换的工具换成更高质量/更好用的。
- 范围：盘点（只读）→ 分析 → 实施高价值替换 → 验证。
- 验证基线：`audit_harness_layout.py` `valid:true failures:[]`（无回归）。

---

## 0. 执行摘要

本机已装但 harness 未用的高质量工具不少。本次落地 **3 个高价值替换/增强**：

| 替换 | 旧 | 新（已装） | 价值 |
|------|----|-----------|------|
| **SV lint** | JasperGold（heavy/license）+ xrun fallback | **+ slang v11**（license-free 毫秒级预检 / 独立引擎） | 真·质量提升；CI/无 license 也能 lint |
| **知识检索** | Python `rglob`（SKILL.md 文档却写 `rg`） | **ripgrep (rg 15.1)** 主路径 + Python 兜底 | 文档与现实一致；更快、可扩展 |
| **harness 自检** | 无（77 个 .py + 7 个 bash hook 从不 lint） | **ruff 0.15 (F,E9) + shellcheck 0.11 (-x)** | 首次具备自检能力；findings 已暴露 |

**未替换（附理由）**：OpenROAD/yosys/KLayout/magic/netgen（OSS PD 工具）**未安装** → 无法绕过 Innovus ADN 许可证墙；Python 3.9→3.12 venv 重建（侵入大、迁移期风险高，`.venv` 依赖清单不明）暂缓；jq（hook JSON 处理，但 jsonschema 必须留 python）收益小。

---

## 1. 本机软件盘点（精简）

### 系统 / 包管理
- **OS**：RHEL 8.10，kernel 4.18（x86_64）。
- **包管理**：dnf/yum（系统）；**uv 0.11.13**；pip/pipx；npm/pnpm/yarn；cargo；go；rustc。无 conda/brew/nix。

### Python 运行时
| 运行时 | 版本 | 用途 |
|--------|------|------|
| `.venv` python（`BB_CAD_PYTHON`） | 3.9.22 | harness 全部 Python |
| python3.11 | 3.11.7 | 可用（未用） |
| python3.12 | 3.12.1 | 可用（venv 升级候选，暂缓） |
| python3（系统默认） | 3.6.8 | 老，勿用 |

### 现代 CLI（全部已装 `~/.local/bin` 或 `/usr/bin`）
`rg` 15.1、`fd`、`jq`、`bat`、`delta`、`tree`、`yq`。

### EDA — 商业（`/data/eda_tools/z_cadence`）
genus / xrun / innovus / jaspergold / lec(conformal)（已用）；tempus/voltus/quantus/pegasus/calibre/imc 缺（已知）。

### EDA — 开源（关键）
| 工具 | 版本 | 状态 |
|------|------|------|
| **slang** | 11.0.0 | ✅ 已装，**本次启用为 SV 预检** |
| **verilator** | 5.050 | ✅ 已装（native sim 兜底） |
| **cocotb** | 2.0.1 | 已装的历史工具；当前 harness policy 已退役，不再作为 `bb-generate-tb` 可选 TB。 |
| gtkwave | — | ✅ 已装（波形查看） |
| svlint | 0.9.5 | ✅ 已装（备用 SV linter） |
| **yosys / openroad / klayout / magic / netgen / verible / sv2v** | — | ❌ **全部未装** → OSS PD 兜底不可行 |

### 开发/自检工具（`~/.local/bin`，本次启用部分）
**ruff 0.15**、**shellcheck 0.11**、shfmt、pyright、black、mypy、pre-commit、clang-format、cscope、eslint、markdownlint、yamllint、gitleaks、trufflehog、typos、just、ninja、pandoc、plantuml、mermaid(mmdc)。

---

## 2. 替换 1：slang 作为 license-free SV 预检（bb-check-lint）

### 动机
bb-check-lint 主引擎 JasperGold `-checklint` 重且吃 license；fallback xrun 也吃 Xcelium license。CI 或 license 紧张时缺一个**快速、免费**的 SV lint。slang v11 是顶级开源 SV 前端（编译器级），`--lint-only` 毫秒级，无 license、无需 top。

### 实施
- `render_lint_sh.py`：新增 `run_slang()`，在**所有引擎模式**下先跑一次 advisory 预检（写 `slang_lint_<stamp>.log`）；新增 `engine=slang`（仅 slang，权威 gate）。
- `parse_lint.py`：新增 `_parse_slang()`（clang 风格 `file:line:col: error: msg [-Wrule]`）；`engine=slang` 时 slang 结果权威 gate，否则 advisory（`slang_clean`/`slang_errors` 字段，不覆盖主引擎 gate）；自动发现 slang log（与 summary log 同目录），调用方无需改。
- 关键细节：**slang `--lint-only` 即使有 error 也返回 rc=0** → gate 必须按**解析的 error 数**，不看 rc（已实现 + fail-closed：slang log 非空但 0 diag 且无 "Build succeeded" → status=error）。
- `bb-check-lint/SKILL.md`：更新 description / engine 选项 / Output Contract。

### 验证（`/tmp/bb_lint_slang_smoke`）
- 干净 `smoke_dff`，`engine=slang` → `slang_clean=True, clean=True, 0 errors`。✓
- 含 `undeftype`/`z` 未声明错误文件，`engine=slang` → `slang_clean=False, clean=False, 2 errors` 正确解析（`use of undeclared identifier 'undeftype'`/`'z'`）。✓

### 用法
```
/bb-check-lint engine=slang      # 仅 license-free 快速 lint（CI / 无 license）
/bb-check-lint engine=auto       # slang 预检 → JasperGold → xrun（默认）
```

---

## 3. 替换 2：知识检索改用 ripgrep（bb-search-cbb / bb-search-protocol）

### 动机
两检索 skill 的 SKILL.md 文档写 `rg -i <pattern>`，但 `run_search.py` 实际用 Python `Path.rglob` + 内存关键词计分——文档与现实不符，且不利用已装的 rg（更快、可扩展、purpose-built）。

### 实施
- 两 `run_search.py` 新增 `_rg_search()`：`rg -i -F -c <kw> <dir>` 按关键词逐个取 per-file 命中行数（score），求和后**按 score 降序排序**；`shutil.which("rg")` 不可用时返回 None → 自动回退原 Python `_python_search()`。
- 修了一个实现 bug：rg 路径初版忘了排序（按 rg 遍历序返回），已加 `matches.sort(key=score, reverse=True)`（修复后 `sync` → 2ff-sync:10, sync-fifo:6, ventus_gpgpu:6）。
- 兼容：`--pattern` CLI + legacy positional JSON 都保留；PDF 仍不纳入（用户指定排除）。

### 验证
- cbb `--pattern sync` → found, `[2ff-sync:10, sync-fifo:6, ventus_gpgpu:6]`（rg 路径，已排序）。✓
- protocol `--pattern hipi` → `HIPI_protocol_summary:17`。✓

---

## 4. 替换 3：harness 自检（ruff + shellcheck）— 新增 `.claude/scripts/lint_harness.py`

### 动机
harness 自身 77 个 `.py` + 7 个 bash hook 从未被 lint。已装 ruff 0.15（最快 Python linter）+ shellcheck 0.11（bash 事实标准）却没用。

### 实施
- 新增 `.claude/scripts/lint_harness.py`：
  - **ruff**：默认规则集 `F,E9`（pyflakes：未用 import/变量、未定义名、重定义；+ 语法/运行时错误）——**真实问题，非风格噪声**（默认 `E4/E7/E9/F` 的 1156 findings 多为 E741 风格，故收窄到 F,E9 → 659）。
  - **shellcheck**：`-x`（跟随 `source lib/common.sh`），`-f gcc`。
  - 模式：report（默认 exit 0）/ `--fix`（ruff 安全自动修复）/ `--check`（exit 1 有 finding，可做 gate）/ `--json`。
- 顺带清理了我本次改动文件里的 2 个 ruff finding：`render_lint_sh.py` 死变量 `xrun_files`、`run_lint.py` 多余 f-string 前缀。

### 当前 findings（pre-existing，迁移期遗留）
- ruff `F,E9`：**659 findings / 81 files**（主要为 F401 未用 import，可 `--fix` 批量修）。
- shellcheck `-x`：**12 findings / 8 hooks**（SC2034 "STAGE 未用" 等，多为 sourced 变量误报）。
- **未做 blanket `--fix`**：681 处跨 81 个迁移期文件，盲改风险高；建议迁移稳定后单独 `lint_harness.py --fix` 清理 pass。本文记录工具到位 + findings 数。

### 用法
```
$BB_CAD_PYTHON .claude/scripts/lint_harness.py            # report
$BB_CAD_PYTHON .claude/scripts/lint_harness.py --fix      # ruff 安全修复
$BB_CAD_PYTHON .claude/scripts/lint_harness.py --check    # CI/gate（有 finding 则 exit 1）
```

---

## 5. 未替换项（附理由）

| 候选 | 状态 | 不替换理由 |
|------|------|-----------|
| OpenROAD / yosys / KLayout / magic / netgen | **未装** | 无 OSS PD 工具 → 无法绕过 Innovus ADN 许可证墙；PD 段仍搁置 |
| verible-verilog-lint | 未装 | slang 已覆盖 SV lint 需求（且更现代） |
| Python 3.9 → 3.12 venv | 可行但侵入大 | `.venv` 依赖清单不明（`pip list` 返回 0）、迁移期重建风险高；待迁移稳定后用 uv 单独做 |
| jq 进 hook | 收益小 | jsonschema 校验必须留 python；hook 里 JSON 提取点少，收益 < 复杂度 |
| pyright 类型检查 | 已装 | 作为后续可选（本次用 ruff F,E9 已覆盖真实问题） |

---

## 6. 改动文件清单

```
新增  .claude/scripts/lint_harness.py                         （ruff + shellcheck 自检）
改    .claude/skills/bb-check-lint/scripts/render_lint_sh.py  （slang 预检 + 引擎 + 清理）
改    .claude/skills/bb-check-lint/scripts/parse_lint.py      （_parse_slang + slang 字段 + 自动发现）
改    .claude/skills/bb-check-lint/scripts/run_lint.py        （清理 f-string）
改    .claude/skills/bb-check-lint/SKILL.md                   （slang 文档）
改    .claude/skills/bb-search-cbb/scripts/run_search.py      （rg 主路径 + 排序修复）
改    .claude/skills/bb-search-protocol/scripts/run_search.py （同上）
新增  doc/cadence_harness/tool_upgrade_record_2026-07-08.md   （本文）
```

## 7. 回归验证
- `py_compile` 全部改动 + `lint_harness.py`：OK。
- slang engine：clean/buggy 两例正确 gate。✓
- rg 检索：cbb/protocol 命中 + 按 score 降序。✓
- `audit_harness_layout.py --check-surface-integrity --check-python --check-commands`：`valid:true failures:[]`（无回归）。✓

## 8. 后续建议（优先级）
1. **迁移稳定后**：跑 `lint_harness.py --fix` 清理 659 个 F401/F541（未用 import 等），再以 `--check` 作为 commit-gate 的一部分。
2. **PD 工具**：若要绕过 ADN 许可证墙，需先装 OpenROAD（或 magic+netgen+klayout）—— 本机目前都没有，是独立的安装/集成工程。
3. **Python 3.12 venv**：迁移稳定后用 `uv venv --python 3.12` 重建 + 重装依赖，作为基础升级。
4. **pyright**：可选，加类型检查（run_lint.py:46/48 已有 `str|None` 类型 hint 可作为起点）。
