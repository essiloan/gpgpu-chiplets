# cadence_harness `.claude/` 配置规约 (v1.0 — Cadence variant)

本文件作为 `cadence_harness/.claude/` 内所有 agents/skills/hooks 的一致性补丁规约。
继承自 Babel 开源 harness 的 `conventions.md`，仅修订与 Cadence 工具链相关的条目。

## 0. 破折号使用规范 (继承)

| 字符 | 用途 | 示例 |
|------|------|------|
| `-` (U+002D, ASCII hyphen) | 标识符、文件名、kebab-case、复合形容词 | `bb-invoke-genus`, `file_list.f`, `8-bit` |
| `—` (U+2014, em-dash) | prose 分隔符、参数说明 | `Phase 1 — render_tcl`, `Genus 25.12 — PLE synthesis` |

## 1. SKILL.md 资源索引状态标签 (继承)

`scripts/*.py` / `references/*.md` / `assets/*` / `Gotcha/*.md` 按以下规则标注：
- **未加注释** = 必备，缺失时走 fallback (Bash + 内联 Python)
- **(PLANNED)** = 规划中，不影响流水线
- **(TODO: …)** = 已识别需求，issue 跟进

## 2. 超时覆盖 (继承，前缀改为 `BB_CAD_`)

```
BB_CAD_TIMEOUT_<SKILL>=<seconds>     # 单 skill 覆盖
BB_CAD_TIMEOUT_DEFAULT=<seconds>     # 全局兜底
```

例：
```bash
export BB_CAD_TIMEOUT_BB_INVOKE_GENUS=3600      # Genus 综合提到 1h
export BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS=14400   # Innovus P&R 大设计提到 4h
```

## 3. 文件名/路径规范 (继承)

- hook 文件统一 `bb-hook-<purpose>.sh`
- skill 目录统一 `bb-<purpose>`
- schema 文件 `.claude/schemas/<name>.schema.json`
- references 文件 `.claude/references/<topic>.md`

## 4. ASAP7 corner 命名 (继承 + 收紧)

强制 `<process>_<voltage>v_<temperature>c`；Cadence MMMC 签核集为
`ss_0p72v_100c` / `tt_0p77v_25c` / `ff_0p88v_m40c`。完整规则见 `asap7_cadence_corners.md`。

## 5. Schema 一致性 (继承 + 扩展)

producer/consumer 同名字段严格按 `.claude/schemas/*.json` 定义。
- `test_report.json` 覆盖率使用嵌套 `code_coverage.{line,branch,toggle}`
- `synth_report.json` 的 `corners[]` / `wns_ns` / `cell_count` 由 Genus + Innovus timing（standalone Tempus 为升级路径）产出
- `pd_report.json` 增加必填 `ir_drop_mv` / `em_violations` / `power_mw` 字段（当前由 Innovus rail-analysis 产出；standalone Voltus 为升级路径），`lvs_match`
  保留为兼容字段，语义为 Conformal LEC 逻辑等价 + Innovus verifyConnectivity surrogate，
  不表示 foundry physical LVS；`drc_violations` 由 Innovus `verify_drc` 产出

**关键耦合**：gate 谓词名 ↔ schema 字段名 ↔ render 脚本字段名 三处必须原子一致更新。

## 6. Hook 注册 (继承)

所有 hook 必须在 `.claude/settings.json` 的 `hooks` 段注册才生效。

## 7. Cadence 专属规约 (新增)

| 条目 | 规约 |
|------|------|
| 环境脚本 | 所有 EDA 调用前 `source $BB_CAD_ENV`；默认应指向本 harness 的 `.claude/scripts/cadence_env.sh`，主机专属路径只作为 local override |
| 版本钉死 | `run_*.py` 开头 grep canonical 版本串（见 `cadence_tool_versions.md`），不匹配返回 `VERSION_MISMATCH` |
| 多 V_T | Genus/Innovus 一律多 V_T 全读（SLVT+LVT+RVT），不得只读 RVT |
| PLE | Genus 综合必须 `enable_ple true`（ASAP7 硬性要求） |
| 多 corner | 综合 TT 单角；post-route 必须 MMMC 三角 (ss/tt/ff) |
| IR drop | ASAP7 @0.7V → Innovus rail-analysis/IR evidence 为 PD 必经步骤（soft gate：< 5% VDD）；standalone Voltus 未在当前服务器发现 |
| DRC/LVS 现状 | 本机无 Pegasus/Calibre → DRC/连接性用 Innovus `verify_drc`/`verifyConnectivity`，逻辑等价用 Conformal LEC；Pegasus/Calibre/foundry deck 才是 physical LVS/DRC 的可选升级 |
| license | Cadence 工具需 license；由站点环境或私有 `BB_CAD_LIC_FILE` 提供，正式笔记不记录 endpoint；缺 license 时返回 `LICENSE_CHECKOUT_FAILED`，不得伪造通过 |
| TCL 风格 | Cadence TCL 一律 `-files`/`-file` 脚本驱动，避免交互模式 |


## 8. Surface integrity audit

每次大范围修改 `.claude` 后，必须运行：

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-python --check-commands --check-surface-integrity --check-pdk --check-native-sim
```

`--check-surface-integrity` 覆盖 agent frontmatter、command→agent/skill 映射、settings hook 文件存在性、`SKILL.md` 资源引用闭合、Python shebang 固定到 Babel `.venv`。

`run_artifacts/` 只放生成日志、smoke 产物和 session summaries；不得把 source/config 资产放入该目录。

## 9. Python bytecode hygiene

Cadence harness 的 Python 调用统一通过 `/home/s8/Babel/.venv/bin/python`。环境固定：

```bash
PYTHONDONTWRITEBYTECODE=1
PYTHONNOUSERSITE=1
```

这用于阻止后续 harness 运行继续产生 `__pycache__`；已有历史 cache 由 audit 统计，不作为源资产。


## 10. Project-side design directory contract

`/home/s8/Babel/.claude` 是 harness runtime/control plane；`/home/s8/Babel/designs/<design>` 是设计数据面。

每个设计必须使用以下稳定目录：`idea`、`arch_spec`、`mas`、`rtl`、`constraints`、`verif`、`tb`、`sim_results`、`coverage`、`formal`、`cdc`、`synth`、`lec`、`pd`、`sta`、`power`、`physverify`、`gdsii`、`reports`、`.handoff`、`.stale`、`runs`。

每次 EDA 运行必须优先落入：

```text
designs/<design>/runs/<run_tag>/{manifest.json,scripts,log,report,data,work}
```

稳定 handoff JSON 仍放设计根目录：`rtl_artifact.json`、`test_report.json`、`synth_report.json`、`pd_report.json`。

维护命令：

```bash
$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-project-layout
```
