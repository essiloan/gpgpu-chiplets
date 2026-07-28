# Cadence 数字全流程 Harness 架构审核报告

- 日期：2026-07-08
- 审核对象：`/home/s8/Babel/.claude`（Cadence 变体，active deployment）
- 审核范围：5 个 `bba-*` agent · 35 个 command · 30 个 `bb-*` skill · 7 个 hook · 8 个 schema · scripts/references · 项目侧 `platforms/asap7`、`designs/`
- 方法：通读中心架构文档 → 跑 `audit_harness_layout.py` 全量校验 → Cadence 环境/工具/PDK 实测 → 三个并行对抗性深挖（agents/commands、9 个 Cadence invoke skill、flow-skill+hook+schema+gate）→ 逐条复核全部 CRITICAL 断言
- 修复记录：见同目录 `p0_fix_record_2026-07-08.md`

---

## 0. 一句话结论

> **Harness 的"架构与诚实度"优秀，但"可运行性"原本是坏的：作为流程门面的 Genus 综合 skill 在它自己渲染的 TCL 第 4 行就被 Genus 25.12 拒绝，整条 Cadence 全流程从未端到端跑通过。** 现存唯一的设计证据（`chiplet/ready-for-synth.md`）是在**旧开源流程**（Verilator/Yosys）下产出的，且其覆盖率门禁被人工 waiver 绕过。

这不是配置漂移，是**头号 skill 自带的渲染模板写了一条非法 API**，仓库里已留失败证据（`doc/cadence_harness/genus.log`）。P0 已于当日修复并验证（见修复记录）。

---

## 1. 审核方法与实测结果

| 检查 | 命令/手段 | 结果 |
|---|---|---|
| Surface integrity audit | `audit_harness_layout.py --check-*` 全开 | `valid:true`，`missing:[]`；仅 9 条 `stable-report-not-yet-produced`（预期） |
| Cadence 工具可用性 | `command -v` 逐个探 | genus/xrun/innovus/jaspergold/jg/lec **ON PATH**；tempus/voltus/quantus(直连)/pegasus/calibre/imc **MISS** —— 与 CLAUDE.md 声明完全一致 |
| 原生仿真器 | `iverilog/vvp/verilator/verilator_coverage` | 全部在 `/home/s8/.local/bin` |
| ASAP7 PDK | `$ASAP7_ROOT` | `/home/s8/PDK/asap7`，`asap7sc7p5t_28` NLDM `.lib` 齐全，QRC tech 文件在 `qrc/qrcTechFile_typ03_scaled4xV06`，`BB_ASAP7_QRC_{SS,TT,FF}` 三角环境变量正确 |
| Python 运行时 | `$BB_CAD_PYTHON` | `/home/s8/Babel/.venv/bin/python` → Python 3.9.22；全部 harness `.py` 用规范 shebang |
| Genus 烟雾证据 | `doc/cadence_harness/genus.log` | **FAIL**（line 4 abort，见 §3.1） |

**洞察 #1：自带 `audit_harness_layout.py` 给出"假绿"。** 它返回 `valid:true / 0 failures`，却对本次 10+ 个实质缺陷完全盲视（只查 command→skill 指向、资源链接、shebang；不查 agent↔skill IO 契约、模板渲染正确性、handoff 格式与解析器一致性）。**"audit 通过" ≠ "流程能跑"。**

---

## 2. 架构上正确、设计良好的部分

1. **"诚实度"是全 harness 最强特质。** CLAUDE.md / 每个 SKILL.md / 每个 reference 对"本机未装的独立 Tempus/Voltus/Quantus/Pegasus/Calibre/IMC"的声明与实测 100% 一致，无一吹成现有能力。
2. **升级路径的 fail-closed 设计是真功夫：**
   - `bb-invoke-tempus` 探 `command -v tempus` → 返回 `ENGINE_NOT_FOUND`；其 parser 在任一签核 corner slack 解析失败时 `valid=false, TIMING_PARSE_FAILED`，**绝不静默放行**。
   - `bb-invoke-voltus` 在 dynamic-rail 缺 activity 文件时**先 fail 再吃 license**；EM 违例数解析不到时 `em_violations=None`（绝不默认 0）。
   - `bb-invoke-physverify` 对缺 pegasus/calibre 返回 `DECK_BINARY_NOT_INSTALLED` 且**不消费 license**。
3. **Conformal LEC parser 处理"假阳性陷阱"：** `parse_conformal.py` 用负向先行 `\bNON-EQUIVALENT\b(?!\s+Points)` 区分真判决与 Conformal 永远打印的 `Non-Equivalent Points: 0` 汇总头。
4. **35 个 command trampoline 100% 完整。** 7 个已删 OSS invoke（yosys/magic/netgen/opensta/qrouter/klayout/verilator）无悬空指针。
5. **5 个 agent frontmatter 干净一致**（`name:` 全部匹配文件名；architect 故意不带 Bash 做最小权限）。
6. **gate 引擎 (`gate_runner.py`) 与 4 个 stage schema 原子耦合**，阈值与 agent 文档逐字一致。
7. **MMMC/corners 配置扎实：** `platforms/asap7/mmmc/corners.yaml` 三角完整，lib glob + qrc_env 绑定正确。

---

## 3. CRITICAL 级缺陷（P0 — 已于当日修复，见修复记录）

### 3.1 Genus 综合 skill 渲染的 TCL 在第 4 行被 Genus 25.12 拒绝（live-proven）
- **位置**：`bb-invoke-genus/scripts/render_genus_tcl.py:19` → `set_db leonardo_share false`
- **证据**：`doc/cadence_harness/genus.log:37-44`：`Error: <Start> word is not recognized. [TUI-182] 'leonardo_share' is not a recognized object/attribute`。
- **后果**：Genus 永远到不了 `read_lib`，从不产生网表。头号 skill 形同虚设。

### 3.2 Quantus skill 的 `<stamp>` 字面量 bug → RC 报告永远为空
- **位置**：`bb-invoke-quantus/scripts/render_quantus_tcl.py:38-39,61`，模板写 `qrc_<stamp>.txt` / `rc_summary_<stamp>.txt`（`<stamp>` 是字面字符，不是 `.format()` 字段 `{stamp}`）。
- **解析端**：`parse_quantus.py:33-34` glob `qrc_{stamp}.txt`。永不命中 → `rc_summary` 恒 `None`。

### 3.3 Physverify skill 同款 `<stamp>` 字面量 bug → 每次 DRC 都报"未完成"
- **位置**：`bb-invoke-physverify/scripts/render_physverify_tcl.py:30,34,37`（`drc_<stamp>.rpt` / `conn_<stamp>.rpt` / `geom_<stamp>.rpt`）。
- **解析端**：`parse_physverify.py:71-73` 读 `drc_{stamp}.rpt`。
- **内部自相矛盾铁证**：同文件 `render_physverify_tcl.py:90-92` summary 注释块却正确用 `{args.stamp}`。
- **后果**：`valid = ran_clean and drc_rpt.is_file()`，而 `drc_rpt` 永不存在 → 每一次 physverify 都报失败。

### 3.4 覆盖率门禁可被"写一张 waiver md"绕过（已在生产 handoff 中发生）
- **实测**：`designs/chiplet_example/.handoff/ready-for-synth.md` frontmatter `coverage_gate: WAIVED`，实际 `functional 80.0 / line 81.8 / branch 64.9 / toggle 28.9`，远低于门禁 100/100/95/90。
- **根因**：覆盖率门禁是纯 prompt 行为，无 hook/机器检查阻止 synthesis agent 接带 waiver 的 handoff。
- **旁证**：同文件 `toolchain: Verilator ... Yosys ... (per .claude/references/tool_versions.md)`，但 `tool_versions.md` 迁移中已删 —— 说明 chiplet 是旧 OSS 流程产出，非 Cadence 流程。

### 3.5 `bb-create-floorplan` 产出是死路径 —— MAS IO-ring 意图永远到不了 Innovus
- `bb-create-floorplan/SKILL.md:110` 声称下游 `bb-invoke-innovus(action=floorplan, tcl_input=artifact)`，但 `bb-invoke-innovus` **无 `tcl_input` 参数**（Phase 1 自己渲染 TCL）。
- `bba-guru-pd.md` Step 2 产 `pd/floorplan.tcl`，Step 3 调 innovus，两者无接线。MAS IO ring / pin placement 意图被静默丢弃。

---

## 4. HIGH 级缺陷（P1 候选 — 本次未修，记录在案）

| ID | 位置 | 问题 |
|---|---|---|
| H1 | `render_tempus_tcl.py:45` 等 5 skill | **`restoreDesign` 三种签名打架**（tempus `<enc>.dat <top>`、innovus `<path> -overwrite`、quantus/voltus/physverify `<cell> <view> <enc>`）。**P0.3 已统一**（见修复记录）。 |
| H2 | `render_tempus_tcl.py:159-165` | `report_timing -view <corner>` 假设存在以 corner 命名的 analysis view，但 innovus MMMC 块只 `create_view -name FUNC`，无 corner 命名 view。latent 报错。 |
| H3 | `parse_genus.py` / `parse_innovus.py` vs schema | 单 skill JSON 都不满足其 stage schema（缺 `corners[]/timing_corners[]/physverify_ok/...`）；靠 guru agent 现场拼装，无单 skill 独立校验。 |
| H4 | 全部 EDA runner `run_*.py` | 失败时 `return 0`，失败信号只在 JSON `valid:false`；shell `$?` 习惯会把 `IMC_NOT_FOUND` 等当成功（fail-open）。 |
| H5 | `bb-list-issues` 解析器 vs 磁盘 handoff | 解析 `- timestamp:` 项目符号行；磁盘真实 handoff 用 YAML frontmatter。抽不到 artifact/correlation_id。 |
| H6 | MAS sha256 新鲜度检查 | handoff 只带 `artifact:` 路径，无 pinned sha；downstream 重算哈希只能跟 mas.json 自身内部比 → 自指检查，检不到 handoff 后漂移。 |
| H7 | `run_manifest.schema.json` + `maintain_project_layout.py` | 唯一生产者只写占位桩到字面量目录 `runs/RUN_TAG_STAGE/`；无 skill 真填 `startedAt/endedAt/exitCode/...`。provenance 实质不存在；且该 schema 用 draft 2020-12，其余 7 个用 draft-07。 |
| H8 | `fix_iter.schema.json` | 无任何 agent 产出 `fix_iter.json`；死锁熔断（global cap 10、correlation_id 去重）整张 schema 是死重量。 |
| H9 | `bb-hook-validate-input-schema.sh:17-23` | hook `case` 只覆盖 4 个 guru，`bba-architect` 直通 → `idea.schema.json` 从不被 hook 强制。 |
| H10 | `bba-architect.md:82` vs `mas.schema.json` | 验收标准要求 MAS 含 target_freq + area/power budget，但 schema `required` 无这些字段（KPI 只活在散文）。 |
| H11 | 全部 9 个 SKILL.md 输出路径 | 一致写到扁平 stage 目录（`designs/<name>/synth/` 等），违反 CLAUDE.md:63 与 `maintain_project_layout.py` 的 `runs/<run_tag>/{...}` 契约。 |

---

## 5. MEDIUM / LOW 级缺陷（速览）

| ID | 级别 | 位置 | 问题 |
|---|---|---|---|
| M1 | Med | `parse_genus.py:42` | `worst[^-\d]*(-?[\d.]+)` 大小写敏感，对 `WNS = -0.42`（大写）返回 None（innovus parser 正确用了 IGNORECASE） |
| M2 | Med | `pipeline-advance.sh:17` vs `bb-create-issue` allow-list | `pd-needs-fix` 被 hook 处理、被 conformal 发出，但不在白名单 → 死分支 |
| M3 | Med | `bb-create-issue/SKILL.md:118` | 引用不存在的 `bb-hook-create-fix-issue.sh` |
| M4 | Med | `validate-input-schema.sh:14,25` | DESIGN 提取正则比 canonical slug 松（允许大写/无长度上限），插值进路径 → path-traversal 防护在此 hook 缺失 |
| M5 | Med | `tests/test_gate_runner.py` | 只测 synth、pd 两个 domain；rtl、test gate 零回归测试 |
| M6 | Med | `bb-generate-tb/SKILL.md:66,27` | 读 `rtl_artifact["interfaces"]`（schema 无此字段）；路径 `rtl/rtl_artifact.json` 与全仓不一致 |
| L1 | Low | `bb-gate/Gotcha/` | 空目录；`SKILL.md:116` 指 `gate_field_coupling.md` 不存在；audit 对裸文件名引用盲视 |
| L2 | Low | `session-summarize.sh:35,39` | `find -o` 优先级 + find 零匹配也 exit 0 → `\|\| echo "(none)"` 永不触发 |
| L3 | Low | `gate_runner.py:80-84` | `power_evidence_present` lambda `or`/`and` 优先级正确但不可读，易被未来重排翻成 fail-open |
| L4 | Low | synth `lec_match` vs pd `lvs_match` | 命名不对称；pd gate 只读 `lvs_match` |
| L5 | Low | `bb-check-lint/render_lint_sh.py:116-140` | `tb_only` 模式不写 flist 但 xrun fallback 无条件 `-f flist` → 混乱错误 |
| L6 | Low | `bb-mas/hash_outputs.py` | 专为"architect 无 Bash"设计，sha256 产出隐式依赖必经 bb-mas，无强制 |

---

## 6. 关键洞察

1. **"audit 通过"是假绿信号。** `audit_harness_layout.py` 查"文件在不在、指向对不对"，不查"agent 调 skill 时 IO 契约对不对、模板渲染对不对、handoff 格式与解析器一致不一致"。10+ 实质缺陷全在盲区。
2. **整个 harness 的强制力是 prompt-level，不是 machine-level。** issue 协议、覆盖率门禁、sha256 新鲜度、迭代熔断 —— 全是写给 LLM 的散文，无 Write-time hook 校验 handoff/schema。
3. **Cadence 全流程从未端到端跑通，证据在仓库里。** Genus 烟雾 log 证明综合 skill 自渲染 TCL 第 4 行被拒；唯一现存设计（chiplet）的 ready-for-synth 引用了已删的 `tool_versions.md` 并列 Verilator/Yosys —— 旧 OSS 流程产出。
4. **license/availability 诚实度与 fail-closed 设计是最该保留的资产。** 修 bug 时不要破坏这些。
5. **PD 后端"4→1 坍缩成 Innovus"纸面正确，但 skill 间接线没做完。** P0.4 已接通 floorplan 死路径；H1/H2 仍待修。

---

## 7. 建议修复优先级

**P0（当日已修，见 `p0_fix_record_2026-07-08.md`）**
- Genus 模板（`set_db leonardo_share` + 连带暴露的 `read_tech_lef`/`set_attr enable_ple`/`write_verilog`/report 路径与 summary）。
- `<stamp>` 字面量（quantus + physverify + genus 报告）。
- `restoreDesign` 共享 helper 统一 5 skill。
- `bb-create-floorplan --fragment` 接入 `bb-invoke-innovus --floorplan-tcl`。

**P1（下次）**
- H2 Innovus MMMC analysis-view 与 tempus `-view` 对齐。
- H3 每 skill JSON 独立满足 stage schema。
- H4 EDA runner 失败 exit 非 0。
- 覆盖率门禁加机器检查，禁止裸 waiver 绕过。
- H5 `bb-list-issues` 解析器匹配真实 frontmatter。
- H7 让某 skill 真填 `runs/<tag>/manifest.json`。

**P2**
- M5 rtl/test gate 补回归测试；H9 hook 覆盖 architect（强制 idea.schema）；清理死 label/悬空 hook/空 Gotcha；扩展 audit 检测裸文件名引用。

---

## 附：端到端 trace（idea → GDSII）标注（修复前）

1. `bba-architect`：PRD→ARCH→MAS→adapter→spec-review→ready-for-rtl。（MAS sha256 需经 bb-mas，因 architect 无 Bash。）
2. `bba-guru-rtl`：pickup→drift-check(自指)→rtl-coder→deps→lint→artifact→handoff。（bb-gate 未在编号步骤中。）
3. `bba-guru-verification`：plan→tb→xcelium→coverage。**硬停**：IMC 缺失 → 无法解析覆盖率 → 无法合法开 ready-for-synth（实践中被 waiver，§3.4）。
4. `bba-guru-synthesis`：signoff-gate→SDC→CDC→**Genus（第 4 行 abort，§3.1）**→LEC→Tempus→handoff。
5. `bba-guru-pd`：pickup→floorplan(死路径 §3.5)→Innovus→STA→Voltus→DRC→LEC→GDS。

无环依赖；一条死路径（§3.5，已修）；两个死 label（`synth-needs-fix`、`pd-needs-fix`）。
