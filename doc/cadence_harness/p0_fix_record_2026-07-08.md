# P0 修复记录 — Cadence Harness

- 日期：2026-07-08
- 对应审核：同目录 `harness_audit_2026-07-08.md`
- 范围：仅 P0（§3.1–3.5）。P1/P2 见审核报告 §4–5，本次不动。
- 验证基线：`audit_harness_layout.py` 全开 `valid:true failures:[]`；全部 `.claude/**/*.py` AST 通过；Genus 烟雾产出真实 ASAP7 网表。

---

## 总览

| P0 | 根因 | 改动文件 | 验证 |
|----|------|----------|------|
| 3.1 Genus 中断 | 模板用了一串 Genus 25.12 已废弃/改名的 legacy API | `bb-invoke-genus/scripts/render_genus_tcl.py` | 烟雾 `exit:0`，产出 `netlist.v`（ASAP7 映射） |
| 3.2 Quantus `<stamp>` | 模板里 `<stamp>` 是字面字符，与 `{stamp}` 解析端不匹配 | `bb-invoke-quantus/scripts/render_quantus_tcl.py` | 渲染出 `qrc_20260708.txt` |
| 3.3 Physverify `<stamp>` | 同上 | `bb-invoke-physverify/scripts/render_physverify_tcl.py` | 渲染出 `drc_20260708.rpt` 等 |
| 3.1 连带：Genus report `<stamp>` + summary | 同类字面量 + `report_summary` 拒绝 `>` 重定向 | `bb-invoke-genus/scripts/render_genus_tcl.py` | 报告 `_20260708.rpt` 三件齐 |
| 统一 restoreDesign | 5 skill 三种 `restoreDesign` 签名 | 新增 `.claude/scripts/cadence_tcl_helpers.py` + 5 个 renderer | helper 烟雾 + 5 renderer 渲染一致 |
| 3.5 floorplan 死路径 | `bb-create-floorplan` 产独立 init TCL，与 innovus 自带 init 冲突；且 innovus 无 `tcl_input` 入口 | `bb-create-floorplan` 3 脚本 + SKILL；`bb-invoke-innovus` renderer + SKILL；`bba-guru-pd.md` | fragment 渲染 + parse_fp valid；innovus `source` 注入 + 缺文件 fail-fast |

新增共享模块：`.claude/scripts/cadence_tcl_helpers.py`（canonical shebang，库函数，audit 已盘点）。

---

## P0.1 — Genus 综合 skill（核心）

### 根因深挖：不止 `leonardo_share`
审核只标了第 4 行 `set_db leonardo_share false`（Genus 25.12 TUI-182 拒绝）。删掉后烟雾暴露了**一连串 legacy-API 改名**——Genus 25.12 common_ui 把多个老命令废弃/改名，原模板逐个踩雷。用 `info commands` / `help` 实测确认每个正确命令名后逐一修复：

| # | 模板原写法（line） | Genus 25.12 实测 | 修复为 |
|---|---|---|---|
| a | `set_db leonardo_share false` (L19) | TUI-182 `leonardo_share` 非法属性 | **删除整行** |
| b | `read_tech_lef <tech>` + `read_lef {cells}` (L25-26) | `invalid command name "read_tech_lef"`；`info commands` 证实无 `read_lef`/`read_tech_lef`，LEF 经 `read_physical -lefs` | `read_physical -lefs { <tech.lef> <cells...> }`（tech 先） |
| c | `set_attr -module <top> enable_ple true` (ple_block) | TUI-509 legacy ui command；`set_db module:<top>`/`set_db <top>` 均 TUI-182 | `catch {set_db [get_db modules <top>] enable_ple true}` —— 实测返回 `BB_PLE_STATUS 0`（**PLE 成功开启**）；catch 兜底防止属性名跨版本差异中断综合 |
| d | `report_* > <out>/<name>_<stamp>.rpt` (L47-50) | 路径里 `<stamp>` 是字面字符（与 3.2/3.3 同类 bug，审核漏标 Genus） | `<stamp>` → `{stamp}` |
| e | `report_summary > <file>` | `report_summary` 拒绝 `>` 重定向（只要 `-directory`），中断文件处理 → `write_verilog` 永不执行 | `catch {report_summary -directory <out>}` |
| f | `write_verilog -hierarchical <out>/netlist.v` (L52) | `invalid command name "write_verilog"`；`write_hdl` 存在（`help write_hdl` → write_netlist: `[<design\|module>] [> file]`） | `write_hdl <top> > <out>/netlist.v` |
| g | `write_sdf <out>/<top>.sdf` | 实测需 `-design`（usage: `write_sdf [-design <string>] [-view ...]`） | `catch {write_sdf -design <top> > <out>/<top>.sdf}` 兜底 |

另：`syn_opt` 有 deprecation 警告（→ 未来 `syn_opt -logical`/`-spatial`），**非致命，本次保留**，记为 P2 清理。

### 修改
仅一个文件：`.claude/skills/bb-invoke-genus/scripts/render_genus_tcl.py`
- TCL_TEMPLATE：删 `set_db leonardo_share`；`read_tech_lef`/`read_lef` → `read_physical -lefs {{ {lef_list} }}`；4 个 report 路径 `<stamp>`→`{stamp}`；`report_summary` → catch + `-directory`；`write_verilog` → `write_hdl`；`write_sdf` → catch + `-design`。
- `main()`：新增 `lef_list = " ".join([tech_lef] + cell_lefs)`；tech_lef 存在性 fail-fast；`ple_block` 改 catch 版；`.format()` 字段同步。

### 验证（烟雾：`/home/s8/Babel/.claude/run_artifacts/genus_p0_fix_smoke_20260708/`）
最小设计 `smoke_dff`（1 个 DFF）+ 单 TT corner SDC：
```
module smoke_dff(input clk, input rst_n, input d, output reg q);
  always @(posedge clk or negedge rst_n) if (!rst_n) q<=1'b0; else q<=d;
```
结果：
- `genus -no_gui -files genus_20260708.tcl` → **`exit:0`，`Normal exit.`**
- 流程里程碑全部命中：`read_lib`（60 NLDM lib）→ `read_physical -lefs` → `elaborate smoke_dff` → `read_sdc completed` → `syn_gen` → `syn_map` → `syn_opt` → `write_hdl`
- **`netlist.v` 产出（17 行），真实 ASAP7 映射**：
  ```
  DFFASRHQNx1_ASAP7_75t_SL q_reg(.SETN (rst_n), ... .CLK (clk), .D (n_0), .QN (q));
  INVx1_ASAP7_75t_SL       g5(.A (d), .Y (n_0));
  ```
- `BB_PLE_STATUS 0` → PLE 开启成功。
- 报告三件齐：`timing_20260708.rpt` / `area_20260708.rpt` / `power_20260708.rpt`。
- 无 `invalid command name` / `TUI-182` / `TUI-509` / `Encountered problems`。

> 对比修复前 `doc/cadence_harness/genus.log`（line 4 abort，从未到 read_lib）：**Genus skill 从"死的"变成端到端可用。** SDF 为 best-effort（catch 兜底，非 PD 关键路径）。

---

## P0.2 — Quantus `<stamp>` 字面量

### 根因
`render_quantus_tcl.py` 的 `TCL_ENC_TEMPLATE` / `TCL_DEF_TEMPLATE` 里报告路径写 `qrc_<stamp>.txt`、`rc_summary_<stamp>.txt`。`<stamp>` 是 7 个字面字符（`.format()` 的字段是 `{stamp}`），故 Innovus 写 `qrc_<stamp>.txt`，而 `parse_quantus.py` glob `qrc_{stamp}.txt` → 永不命中 → `rc_summary` 恒 `None`，`valid` 仅靠 SPEF 存在性"假通过"。

### 修改（`.claude/skills/bb-invoke-quantus/scripts/render_quantus_tcl.py`）
- L38 `qrc_<stamp>.txt` → `qrc_{stamp}.txt`
- L39 `rc_summary_<stamp>.txt` → `rc_summary_{stamp}.txt`
- L61（DEF 模板）`qrc_<stamp>.txt` → `qrc_{stamp}.txt`

### 验证
渲染 ENC 模板：`report_rc > <out>/qrc_20260708.txt`、`report_rc_summary > <out>/rc_summary_20260708.txt 2>&1`（`{stamp}` 正确替换为 `20260708`）。

---

## P0.3 — Physverify `<stamp>` 字面量

### 根因
同 P0.2。`render_physverify_tcl.py` 的 `INNOVUS_TEMPLATE` L30/34/37 写 `drc_<stamp>.rpt` / `conn_<stamp>.rpt` / `geom_<stamp>.rpt`；`parse_physverify.py:71-73` 读 `drc_{stamp}.rpt`。永不命中 → `valid = ran_clean and drc_rpt.is_file()` 恒 false → 每次 physverify 报失败。同文件 L90-92 summary 注释块却正确用 `{args.stamp}`，证内部不一致。

### 修改（`.claude/skills/bb-invoke-physverify/scripts/render_physverify_tcl.py`）
L30/34/37 三行 `<stamp>` → `{stamp}`。

### 验证
渲染：`verify_drc ... drc_20260708.rpt`、`verifyConnectivity ... conn_20260708.rpt`、`verifyGeometry ... geom_20260708.rpt`。

---

## P0.3+ — `restoreDesign` 共享 helper（统一 5 skill）

### 根因（H1）
5 个 Innovus 消费 skill 用 3 种 `restoreDesign` 签名：
- tempus：`restoreDesign <enc>.dat <top>`（`.enc` 是目录无 `.dat`；参数顺序错）→ **真 bug**
- innovus：`restoreDesign <path> -overwrite`（子集动作，合法）
- quantus/voltus/physverify：`restoreDesign <cell> <view> <enc>`（正确 3 参）

### 修改
新增 `.claude/scripts/cadence_tcl_helpers.py`（canonical shebang，库函数，无 I/O）：
```python
def restore_design(cell, view, enc):          # 3-参：恢复 routed .enc
    return f"restoreDesign {cell} {view} {enc.rstrip('/')}"
def restore_design_overwrite(enc):            # -overwrite：子集动作
    return f"restoreDesign {enc.rstrip('/')} -overwrite"
```
5 个 renderer 各加 sys.path bootstrap（`Path(__file__).resolve().parents[4]/.claude/scripts`，与 `render_innovus_tcl.py` 既有 `HARNESS_ROOT` 同模式）并改用 helper：
- `render_tempus_tcl.py`：删 `enc_dat = f"{enc_dir}.dat"`；`restore_line = restore_design(cell=top, view="route", enc=enc_dir)`；模板 `{enc_dat} {top_module}` → `{restore_line}`。
- `render_quantus_tcl.py` / `render_voltus_tcl.py` / `render_physverify_tcl.py`：模板 `restoreDesign {enc_cell} {enc_view} {innovus_enc}` → `{restore_line}`，`.format()` 改传 `restore_line`。
- `render_innovus_tcl.py`：init restore 分支 `restoreDesign <path> -overwrite` → `restore_design_overwrite(...)`。

### 验证
- helper 烟雾：`restore_design('top','route','x.enc')` → `restoreDesign top route x.enc`；`restore_design_overwrite('x.enc')` → `restoreDesign x.enc -overwrite`。
- 5 renderer 渲染：tempus/quantus/voltus/physverify 均出 `restoreDesign smoke_dff route <path>.enc`；innovus 子集分支出 `restoreDesign <path> -overwrite`。
- tempus 渲染**无 `.dat`**。

---

## P0.4 — `bb-create-floorplan` 接入 `bb-invoke-innovus`（修死路径）

### 根因（§3.5）
`bb-create-floorplan` 原 `TCL_TEMPLATE` 是**独立 init TCL**（含 `read_lef`/`read_netlist`/`init_design`/`saveDesign`/`exit`）。`SKILL.md:110` 声称下游 `bb-invoke-innovus(action=floorplan, tcl_input=artifact)`，但 innovus **无 `tcl_input`** 入口，且其统一流水自己已 init_design + 建 MMMC。若把独立 init TCL 在流水中途 `source`，会 re-init 设计并丢弃 MMMC views。

### 设计决策
保留 bb-create-floorplan 的独有价值（**MAS 派生的 IO pin placement + clock root**，这是 innovus auto floorplan 推不出的），不丢；让 innovus 保留 init/MMMC/power/saveDesign 所有权。引入 **fragment 模式**：fragment 只含 `create_floorplan + editPin(MAS) + ccopt_clock_root`，**不含** init/read_lef/saveDesign/exit，在 innovus `init_design` 之后 `source`。

### 修改
1. `bb-create-floorplan/scripts/render_fp_py.py`：新增 `TCL_FRAGMENT_TEMPLATE`；`render_floorplan_tcl(params)` 按 `params["fragment"]` 分支（fragment 不访问 netlist_v/tech_lef）。
2. `bb-create-floorplan/scripts/run_fp_gen.py`：新增 `--fragment` flag；`validate_fp_config` 在 fragment 模式放宽 `REQUIRED_KEYS`（仅 `top_module`/`design_name`，免 netlist/lef）；`--netlist-v` 改可选；result 增 `fragment` 字段。
3. `bb-invoke-innovus/scripts/render_innovus_tcl.py`：新增 `--floorplan-tcl`；render 阶段 `_resolve_existing_path` fail-fast；`floorplan_block` 改分支——给出时 emit `source <fragment>`（抑制 auto floorplan/pin-spread，**保留** addRing/addStripe power），无则原 auto `floorplan -core_margin`。
4. `bb-invoke-innovus/SKILL.md`：Input Args 表加 `floorplan_tcl` 行；Phase 1 文案补 `--floorplan-tcl`。
5. `bb-create-floorplan/SKILL.md`：修 L110 `tcl_input=artifact` → `--floorplan-tcl <fragment>`；Input Args 加 `fragment`；新增 "Fragment 模式" 小节；下游描述更新。
6. `bba-guru-pd.md`：Step 2 改 `bb-create-floorplan --fragment`；Step 3 改 `bb-invoke-innovus --floorplan-tcl pd/floorplan.tcl`。

`parse_fp.py` **未改**：fragment 含 `create_floorplan`（满足其 `_utilization_valid`）+ `editPin` + `set`（均在 `ALLOWED_CMDS`）。

### 验证
- fragment 渲染：`create_floorplan -utilization 0.65 -aspect_ratio 1.0 -site asap7sc7p5t` + `editPin -side {N,E,S,W}`（MAS io_ring）+ `set ccopt_clock_root smoke_dff/clk`；**无** read_lef/init_design/saveDesign/`exit`。
- `parse_fp` 验证 fragment：`valid`，`io_count=4`。
- innovus `--floorplan-tcl <existing>`：emit `source <abs fragment>` + 保留 `addRing`（power），无 `floorplan -core_margin`。
- innovus 无 `--floorplan-tcl`：原 `floorplan -core_margin 8 8 8 8`。
- innovus `--floorplan-tcl <missing>`：`SystemExit: floorplan TCL fragment not found: ...`（fail-fast）。

---

## 全量回归验证

| 检查 | 结果 |
|------|------|
| `py_compile` 全部改动 `.py`（9 文件 + helper） | `COMPILE_OK` |
| AST 解析全部 `.claude/**/*.py` | `AST_OK` |
| `audit_harness_layout.py --check-*` 全开 | `valid:true`，`missing:[]`，`failures:[]`；新 helper 已盘点、shebang 规范；无新 warning |
| 渲染烟雾（genus/quantus/physverify/tempus/voltus/innovus/floorplan） | 全部通过，关键断言命中 |
| Genus 端到端烟雾 | `exit:0`，`netlist.v` 产出（ASAP7 映射），PLE=on，3 报告齐 |

---

## 已知遗留（本次 P0 不含，见审核报告 §4-5）

- **H2**：Innovus MMMC 块建 view `FUNC`，tempus `report_timing -view <corner>` 假设 corner 命名 view（仍 latent）。
- **H3**：单 skill JSON 仍不独立满足 stage schema（guru 拼装）。
- **H4**：EDA runner 失败仍 `return 0`。
- **§3.4**：覆盖率门禁 waiver 绕过无机器检查。
- **Genus SDF**：`write_sdf` 为 catch 兜底 best-effort；确认本机构建 `-view` 取值是 P1。
- **syn_opt deprecation**：保留现状（非致命），P2 改 `-logical`。
- **M/L 全集**：见审核报告 §5。

## 改动文件清单

```
新增  .claude/scripts/cadence_tcl_helpers.py
改    .claude/skills/bb-invoke-genus/scripts/render_genus_tcl.py
改    .claude/skills/bb-invoke-quantus/scripts/render_quantus_tcl.py
改    .claude/skills/bb-invoke-physverify/scripts/render_physverify_tcl.py
改    .claude/skills/bb-invoke-tempus/scripts/render_tempus_tcl.py
改    .claude/skills/bb-invoke-voltus/scripts/render_voltus_tcl.py
改    .claude/skills/bb-invoke-innovus/scripts/render_innovus_tcl.py
改    .claude/skills/bb-invoke-innovus/SKILL.md
改    .claude/skills/bb-create-floorplan/scripts/render_fp_py.py
改    .claude/skills/bb-create-floorplan/scripts/run_fp_gen.py
改    .claude/skills/bb-create-floorplan/SKILL.md
改    .claude/agents/bba-guru-pd.md
新增  doc/cadence_harness/harness_audit_2026-07-08.md
新增  doc/cadence_harness/p0_fix_record_2026-07-08.md
新增  .claude/run_artifacts/genus_p0_fix_smoke_20260708/   （烟雾证据：netlist.v + genus.log + 探针 + TCL）
```
