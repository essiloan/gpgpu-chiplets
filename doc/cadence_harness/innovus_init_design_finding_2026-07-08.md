# Innovus `init_design` 攻关结论 — 双层阻塞（语法变更 + 许可证墙）

- 日期：2026-07-08
- 触发：P1 修复记录中 H2 的遗留 — `init_design -netlist/-lef/-top` 被 IMPTCM-48 拒绝。
- 方法：`info commands` / `help` 探针 + `smoke_dff` 真实网表实测 + `lmstat` 许可证盘点。
- 证据目录：`.claude/run_artifacts/innovus_mmc_smoke_20260708/`（probe_*.log / test_init.log / test_lef_license.log）。

---

## 0. 一句话结论

> Innovus PD 流程在本机**硬性不可运行**，原因有二且**第二层不可代码修复**：(1) Innovus 25.12 删掉了经典 `init_design -netlist/-lef/-top`（已查明现代替代 = `read_physical`+`read_netlist`+`init_design -setup/-hold`，已写入 renderer）；(2) **ASAP7 是 7nm = advanced-node，`read_physical` 加载 LEF 触发 IMPLIC-90/IMPLF-253"需要 advanced-node 专项许可证"，本服务器只有基础 `Innovus_Impl_System`、无 ADN 选项（lmstat 实证），Innovus 随后 segfault。** PD 要在本机跑通 ASAP7，必须先补 ADN 许可证——这是 server/license 级别动作，不是 harness 代码能解决的。

---

## 1. 第一层：`init_design` 语法变更（已查明 + 已修 renderer）

### 实测证据
- `info commands init_design` = 1（存在），但 `help init_design` 的签名是：
  ```
  Usage: init_design [-help] [-drv <list of views>] [-leakage <string>]
                     [-setup <list of views> -hold <list of views>]
                     [-dynamic <string> | -inactive <string>]
  ```
  即 **timing-only**（只收 setup/hold 视图）——这是 Tempus 共享引擎的 `init_design`，不再是经典 P&R 的 `-netlist/-lef/-top` 入口。
- 经典 `init_design -netlist ... -lef ... -top ...` → **IMPTCM-48**：`"-netlist" is not a legal option for command "init_design"`（无论放在 MMMC 之前还是之后都同样被拒，已测）。

### 现代 P&R design-init 序列（已写入 `render_innovus_tcl.py:init_block`）
经典一行式被拆为三步：
```
read_physical -lefs { <tech.lef> <cell lefs...> }   ;# LEF（无 read_lef 命令；read_physical -lefs 是现代入口）
read_netlist <netlist.v>                            ;# Verilog 网表
# MMMC（现代 API，已验证创建成功）
create_constraint_mode -name FUNC -sdc_files [list <sdc>]
create_library_set / create_rc_corner / create_delay_corner / create_analysis_view   ;# per-corner，view 以 corner 命名
init_design -setup { <corners...> } -hold { <corners...> }   ;# 绑定视图 + 收尾
```
CPF（如有）改走 `read_power_intent`。SDC 绑在 `create_constraint_mode -sdc_files`。

> 现代序列**无法在本机验证**——因为第二层（许可证墙）在 `read_physical` 处就把流程打断了。序列本身是 probe 实测各命令存在性 + 标准 modern Innovus 流程推断的"正确形状"，留待有 ADN 许可证的环境实测确认（顺序细节可能需微调）。

---

## 2. 第二层：ASAP7 advanced-node 许可证墙（不可代码修复）

### 实测证据（`test_lef_license.log`）
哪怕只加载 **tech LEF**（无任何 cell）：
```
read_physical -lefs { .../asap7_tech_1x_201209.lef }
```
 Innovus 输出：
- **IMPLF-108**：`There is no overlap layer defined in any LEF file`
- **IMPLIC-90**：`(#124) This command "::loadLefFile .../asap7_tech_1x_201209.lef" does not have the capability to run using 'invs' (Innovus_Impl_System; INVS100; 25.1).`
- **IMPLF-253**：`This design has advanced node design rules which need special licenses. See the User Guide for info on licenses that enable the advanced node rules.`
- 随后 **Segmentation fault（core dump）**，exit 139。

即：ASAP7 的 7nm 层定义（tech LEF）本身就被 Innovus 判为 advanced-node，需要专项许可证；本机许可证不具此能力。

### 许可证盘点（`lmstat -a -c 5280@Practical_Training`）
本服务器提供的相关 feature：
```
Innovus_Impl_System          v26.1   50 issued, 3 in use   ← 基础 P&R（有）
Innovus_C                            50 issued, 0 in use   ← 另一档（无 ADN）
tempus_advanced_analysis              50 issued, 0 in use   ← Tempus 高级（非 Innovus ADN）
Joules_Implementation_XL_Opt         50 issued, 0 in use
```
**缺失**：无 `Innovus_Impl_System_Advanced_Node` / `Innovus_Advanced_Node` 之类 ADN feature。基础 `Innovus_Impl_System` **不含** advanced-node 能力。

> 这是 server/license 级事实，harness 代码无法绕过。Cadence 官方：7nm LEF 规则需要 ADN 许可证（IMPLF-253 明示），无 bypass 开关。

---

## 3. 为什么 MMMC 能跑、LEF 不能

- `create_library_set -timing [glob .../NLDM/*.lib]`（**Liberty** NLDM）→ ✅ 全部 60 个 `.lib` 加载成功（license 允许读 liberty）。
- `read_physical -lefs`（**LEF**）→ ❌ IMPLIC-90/IMPLF-253（LEF 含 7nm 物理规则，需 ADN）。
- 即：综合侧（Genus）与 MMMC/liberty 侧可用；**物理/LEF 侧被 ADN 许可证墙拦住**。这解释了为什么 Genus P0 烟雾能产网表、而 Innovus 在 init 处就崩。

---

## 4. 影响与处理

| 事项 | 状态 |
|------|------|
| H2 根因（tempus `-view` 找不到 view） | ✅ 已修——MMMC 现代 API，per-corner analysis view 实测全部创建成功 |
| Innovus P&R design-init 语法 | ✅ 已查明现代序列并写入 renderer（但本机不可验证） |
| Innovus PD 在本机跑 ASAP7 | ❌ **硬阻塞**——缺 ADN 许可证；read_physical 崩溃 |
| Genus 综合（RTL→网表） | ✅ 端到端可用（P0 已验证，netlist.v 产出） |
| Innovus MMMC/timing 对象创建 | ✅ 可用（不依赖 LEF） |

### 选项（需用户/server-admin 决策，非 harness 代码可解）
1. **补 ADN 许可证**：向 `5280@Practical_Training` license server 增加 `Innovus_Impl_System_Advanced_Node`（或等价 ADN）feature。补齐后，本 renderer 的现代 init 序列即可实测/微调，PD 流程恢复。
2. **换非-advanced-node PDK**：理论上用一个不触发 ADN 的简化/老工艺 LEF 可绕过——但本 harness 是 **ASAP7 7nm 锁定**，换 PDK 等于换项目基线，不现实。
3. **简化 ASAP7 LEF**：剥掉触发 ADN 的层规则（多 patterning 等），跑"研究级非签核"——会破坏 ASAP7 物理真实性，仅作 hack。
4. **接受现状**：本机 PD 不跑；harness PD 技能在有 ADN 许可证的环境（如正式 signoff 服务器）才可用。`bb-invoke-innovus` 在本机调用的 `run_innovus.py` 会在 read_physical 处 IMPLIC-90 失败，返回 `valid:false`（fail-closed，不假成功）。

### 已落地的代码/文档变更
- `render_innovus_tcl.py:init_block` → 现代 `read_physical + read_netlist + MMMC + init_design -setup/-hold` 序列 + LICENSE-BLOCKED 注释（指向本文）。
- 本 finding 文档。
- P1 修复记录 §P1.8 的"init_design 阻塞"项更新为指向本结论（语法已修 + 许可证墙）。

---

## 5. 给运行时 agent 的指引（bba-guru-pd）

`bba-guru-pd` 在本机调用 Innovus 会得到 `IMPLIC-90 / IMPLF-253 / 段错误`。应：
- **不要**反复重试（每次都会 segfault + 占基础 license）。
- 识别该错误模式 → 直接 `escalate-user`，附本 finding 文档路径，说明"需 server-admin 补 ADN 许可证后方可在本机跑 PD"。
- 不要把它当 RTL/约束 bug 去改 Genus/MAS——综合已通过，问题在 server 许可证。
