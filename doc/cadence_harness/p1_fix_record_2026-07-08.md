# P1 修复记录 — Cadence Harness

- 日期：2026-07-08
- 对应审核：`harness_audit_2026-07-08.md`（§4 HIGH / §7 P1）、`knowledge_architecture_audit_2026-07-08.md`（§8 P1）
- 范围：P1 全集（12 项），**不含 PDF 检索纳入**（用户指定排除）
- 验证基线：`audit_harness_layout.py` 全开 `surface valid:true failures:[]`、`project_layout valid:true missing:[]`；gate 17 测试通过；全部 `.py` AST + py_compile 通过；4 个 renderer 渲染烟雾通过。

---

## 总览

| ID | 项 | 改动 | 验证 |
|----|----|------|------|
| 快速批 | C1 pd-needs-fix allow-list · C2 stale hook 引用 · A2 rtl/cbb/ 幻影路径 · B7 architect→idea.schema · C3 design-slug 正则 | bb-create-issue / bb-list-issues SKILL · validate-input-schema hook · render_search.py | allow-list 含 pd-needs-fix；hook 对 BadSlug exit 2、对 architect+idea 放行 |
| P1.2 (A1) | 检索脚本 CLI 与 SKILL.md 统一（`--pattern`） | run_search.py（cbb+protocol）+ 两 SKILL.md | `run_search.py --pattern sync` → found 3；`--pattern hipi` → found HIPI summary |
| P1.3 (B5/H5) | bb-list-issues 解析 YAML frontmatter | bb-list-issues SKILL Phase 2 | 文档对齐真实 handoff 格式 |
| P1.4 (B3/H4) | 9 个 EDA runner 失败时 exit 非 0 | run_{genus,innovus,tempus,voltus,quantus,physverify,conformal,jaspergold,xcelium}.py（agent 执行） | tempus ENGINE_NOT_FOUND exit 1（原 0）；py_compile OK |
| P1.5 (C5/M6) | bb-generate-tb 接口字段源 + 路径 | bb-generate-tb SKILL | interfaces 从 mas.json 读；路径回 design 根 |
| P1.6 (C4/M5) | rtl/test gate 回归测试 | _gate_common/tests/test_gate_runner.py（agent 执行） | 17 测试通过（5 rtl + 7 test + 5 synth/pd） |
| P1.7 (A3) | audit 扩展：agent prompt 散文引用校验 | audit_harness_layout.py（agent 执行） | 17 citations 校验；rename-target 复现 tool_versions.md 事故 |
| P1.8 (H2) | tempus `-view` 根因 = Innovus MMMC 用废弃 API | render_innovus_tcl.py mmc_tcl + init_block | **MMMC 现代 API 全部创建成功（实测）**；见下"已知遗留"init_design |
| P1.9 (H3) | parse_genus → synth_report 形状对齐 | parse_genus.py | corners/outputs/cdc_clean/lec_match 占位 + partial 标记；gate 可评估 |
| P1.10 (B4/§3.4) | 覆盖率 waiver 机器化 | gate_runner.py（test _cov_or_waiver）+ test_report.schema.json | 无 waiver→fail；authorized waiver→pass+debt warning |
| P1.11 (B6/H7) | runs manifest 真实 provenance | scripts/run_manifest.py + run_genus.py（opt-in --design/--run-tag） | manifest.json 过 run_manifest.schema.json |
| M1 | Genus WNS/TNS 正则大小写 + 锚定 | parse_genus.py grab()+wns/tns | corners 已能填（timing_met 正确） |

---

## P1.8 (H2) — tempus `-view` 根因修复 + 新发现的 init_design 阻塞

### 根因（比审核更深）
审核 H2 只标了 tempus `report_timing -view <corner>` 找不到 view。**实测探针发现根因更深**：Innovus 25.12 已废弃整套旧 MMMC API —— `create_corner` / `update_corner` / `create_view` 全部不存在（`info commands` 返回 0），只有现代 `create_constraint_mode` / `create_library_set` / `create_rc_corner` / `create_delay_corner` / `create_analysis_view`。原 `mmc_tcl` 用的全是废弃命令，所以 Innovus 从未正确建过 MMMC view → tempus `-view` 自然找不到。

### 修复（render_innovus_tcl.py）
`mmc_tcl` 重写为现代 API：一个 `constraint_mode FUNC`（绑 SDC）× per-corner（`library_set` + `rc_corner` + `delay_corner` + **以 corner 命名的 `analysis_view`**）。view 以 corner 命名 → tempus `report_timing -view <corner>` 直接命中。

### 实测验证（innovus_mmc_smoke_20260708/innovus.log）
在 `smoke_dff`（Genus 已综合的真实 ASAP7 网表）上跑 Innovus：
- ✅ `create_constraint_mode` / `create_library_set`（3 corner × NLDM glob）/ `create_rc_corner`（QRC）/ `create_delay_corner` / `create_analysis_view` —— **5 类 MMMC 对象全部创建无错**。
- ✅ 三个 per-corner analysis view（`ss_0p72v_100c` / `tt_0p77v_25c` / `ff_0p88v_m40c`）建立。

### 新发现的阻塞（documented，未盲修）
- ❌ `init_design -netlist/-lef/-top` 被 **IMPTCM-48** 拒绝：本机构建的 `init_design` 是 **timing-only**（usage: `-setup/-hold/-drv <views>`），不接受 `-netlist`。无论 init_design 在 MMMC 之前还是之后调用都同样被拒。
- 这是与 H2 **独立**的 P0 级 PD-flow 阻塞（Innovus P&R design-init 命令在 25.12 已变，需权威文档或专项 integration session 确定，**未在本轮盲猜**）。已在 `render_innovus_tcl.py:init_block` 加 `KNOWN BLOCKER` 注释标注。
- 影响：PD 流程仍未端到端跑通；但 **H2 本身（tempus -view 根因 = MMMC）已修复并验证**，init_design 一旦解决，per-corner view 即可被 tempus 消费。

---

## P1.9 (H3) — parse_genus → synth_report 形状

Genus 是单 corner（TT）综合；多 corner + `cdc_clean` + `lec_match` 由 `bba-guru-synthesis` 事后拼装（Tempus / JasperGold CDC / Conformal LEC）。故 parse_genus 产 **fragment**（`partial: true`），补齐它能补的字段：

| 新增字段 | 来源 |
|----------|------|
| `design_name` / `top_module` / `synth_engine` | args |
| `corners: [{corner: tt_0p77v_25c, wns_ns, tns_ns, timing_met}]` | 解析的 wns/tns |
| `timing_met` | wns≥0 |
| `cdc_clean: false` / `lec_match: false` | **fail-closed 占位**（CDC/LEC 跑后由 guru 置 true） |
| `outputs: [{path, sha256}]` | netlist.v + sdf 真实 sha256 |
| `inputs: [{path, sha256}]` | `--inputs` 传入的 rtl/sdc |
| `iteration_count: 0` | — |

验证：在 genus 烟雾上 re-parse → corners 填充、timing_met 正确、cdc/lec fail-closed；synth gate 可评估（timing_met 来自 corners，cdc/lec=false → gate fail 直到 guru 补）。

**残留（M1-class，非 H3 范围）**：exact-value 解析（`cell_count`/`area_um2`/精确 `wns_ns`）对小烟雾样本仍脆（Genus report 格式多变）——需用真实多设计 report 样本做解析鲁棒性加固，记为后续。

---

## P1.10 (B4 / §3.4) — 覆盖率 waiver 机器化

**问题**：chiplet_example 的 `ready-for-synth.md` 写 `coverage_gate: WAIVED` 即绕开门禁，无机器校验。

**修复**：test 门禁的 4 个覆盖率检查用 `_cov_or_waiver` 包装 —— 仅当 `test_report.json` 内 `coverage_waiver.authorized == true` 时放行（并触发 `coverage_waiver_debt` 非阻塞 warning 记录债务）；**handoff md 的散文 waiver 不再生效**。`test_report.schema.json` 增 `coverage_waiver` 可选字段（`{authorized, reason, debt, authorized_by, authorized_at}`）。

验证（合成 test_report）：
- 无 waiver + 覆盖率 80/81.8/64.9/28.9 → `pass=False`（4 个覆盖率检查全 fail）。
- `coverage_waiver.authorized=true` → `pass=True` + `coverage_waiver_debt` warning 触发（debt 可见）。

---

## P1.11 (B6 / H7) — runs manifest 真实 provenance

新增 `.claude/scripts/run_manifest.py`（`write_manifest()`，过 `run_manifest.schema.json` draft 2020-12）。`run_genus.py` 增 opt-in `--design` / `--run-tag`：给出则写 `<out_dir>/manifest.json`（`startedAt`/`endedAt`/`exitCode`/`tool`/`inputs`/`outputs`/`command`/`status`），best-effort 不影响 run。验证：合成 manifest 过 schema。

**残留**：其余 8 个 runner 暂未接入 manifest（模式已立，按需铺开）。

---

## 委派给 subagent 的三项（均完成）

| 项 | agent 产出 | 验证 |
|----|-----------|------|
| P1.4 runner exit codes | 9 文件：早返回 `return 1`、末返回 `return 0 if valid else 1` | py_compile OK；tempus ENGINE_NOT_FOUND exit 1 |
| P1.6 gate tests | 17 测试（rtl 5 + test 7 + synth/pd 5）；fixture 改名避 pytest 误收 | `pytest -v` 17 passed |
| P1.7 audit citation check | regex 扫 `.claude/agents/*.md` 的 `references/` / `wiki/` / `schemas/` 引用并解析 | 17 citations；删 `cadence_tool_versions.md` 复现 4 处 agent 引用悬空 |

---

## 全量回归验证

| 检查 | 结果 |
|------|------|
| py_compile 全部改动 .py + 新模块 | OK |
| AST 全部 `.claude/**/*.py` | OK |
| 4 renderer 渲染烟雾（genus read_physical/write_hdl、innovus 现代 MMMC、tempus 3-参 restore、innovus floorplan source） | 全通过 |
| gate 回归（17） | 17 passed |
| B4 waiver 机器检查（pass/fail 两路） | 通过 |
| H3 fragment gate-evaluable | 是（corners/timing_met/cdc/lec） |
| B6 manifest schema | MANIFEST_SCHEMA_VALID |
| `audit_harness_layout.py` surface | `valid:true failures:[]` |
| `audit_harness_layout.py` project-layout | `valid:true missing:[]`（designs: chiplet_example, gpgpu_chiplets） |

清理：钩子测试副产物 `designs/foo/`（仅 `.handoff/arch-needs-fix.md`）已 `mv` 至 `temp/deleted/`（recoverability hook 禁 `rm`）。

---

## 已知遗留（P1 范围外，按优先级）

1. **Innovus P&R init_design → 已专项攻关**（见 `innovus_init_design_finding_2026-07-08.md`）：init_design 语法已查明并写入 renderer（现代 `read_physical + read_netlist + MMMC + init_design -setup/-hold`）；**但发现第二层硬阻塞**——ASAP7 7nm 触发 IMPLIC-90/IMPLF-253，本机 `lmstat` 实证缺 Innovus advanced-node 许可证，`read_physical` 处 segfault。PD 在本机不可运行（需 server-admin 补 ADN 许可证，非代码可解）。
2. **H3 全面铺开**：innovus/tempus/voltus/conformal/jaspergold 的 parse → stage schema 对齐（待 init_design 解决后随真实 PD run 推进）；genus exact-value 解析鲁棒性（M1-class，需真实 report 样本）。
3. **B6 全面铺开**：其余 8 runner 接入 manifest（模式已在 run_genus 立）。
4. 知识层 P1 余项：`bb-search-protocol` PDF 检索（**用户已排除**）；render_search.py legacy JSON 接口可逐步下线。

## 改动文件清单（P1）

```
新增  .claude/scripts/run_manifest.py
改    .claude/scripts/audit_harness_layout.py            （agent: citation check）
改    .claude/hooks/bb-hook-validate-input-schema.sh      （C3 slug + B7 architect）
改    .claude/schemas/test_report.schema.json             （B4 coverage_waiver）
改    .claude/skills/_gate_common/gate_runner.py          （B4 _cov_or_waiver）
改    .claude/skills/_gate_common/tests/test_gate_runner.py （C4, agent）
改    .claude/skills/bb-invoke-genus/scripts/{parse_genus,run_genus,render_genus_tcl}.py （H3/M1/B6）
改    .claude/skills/bb-invoke-innovus/scripts/render_innovus_tcl.py （H2 现代 MMMC + init_design 标注）
改    .claude/skills/bb-invoke-*/scripts/run_*.py ×9       （B3 exit codes, agent）
改    .claude/skills/bb-search-cbb/{SKILL.md,scripts/run_search.py,scripts/render_search.py}
改    .claude/skills/bb-search-protocol/{SKILL.md,references/protocol_index.md,scripts/run_search.py}
改    .claude/skills/bb-create-issue/SKILL.md  · bb-list-issues/SKILL.md · bb-generate-tb/SKILL.md
新增  .claude/run_artifacts/innovus_mmc_smoke_20260708/   （MMMC 实测证据）
```
