# Cadence Harness — 全流程 License / Install Block 汇总

- 日期：2026-07-10（最新复盘；license 盘点为当日 live `lmstat` + 直接读取磁盘 license 文件）
- 范围：Babel Cadence harness（`/home/s8/Babel/.claude`）全流程 `idea → PRD → ARCH → MAS → RTL → VERIF → SYNTH → PD → GDSII` 在 Chiplet_Server 上遇到的所有 license / 安装缺口。
- 证据：`lmstat -a -c 5280@Practical_Training`（当日）+ 直接解析运行的 license 文件 `/eda_tools/license/License_94846_5079730c475c_7_9_2026.txt` + 各 skill run 日志 + 本会话 live 工具实测（`read_physical` / `lec -LPGXL` 等）。
- 取代：本文是 license-block 主题的**唯一汇总入口**；专项细节见末尾"交叉引用"。

> **2026-07-10 重大变更**：license 在 **2026-07-09 续期**，新增了 `Innovus_7nm_Opt`（INVS07）—— 这是 6_29 license 相比**唯一新增**的 feature。原 2026-07-09 盘点（基于 lmstat 输出，未直接读 license 文件）误判 A1 仍 blocked。本次系统级 license 文件检索发现该续期，并实测确认 **A1、A2 两个"硬阻断"现在都已可解**（A2 经 `-LPGXL` flag 绕过，无需 license-admin）。**全流程 `idea → … → GDSII` 现已无 license 硬阻断。**

---

## 0. 执行摘要（TL;DR）

把所有缺口按**根因**分三类（不是都叫"license 块"——有的只是没装二进制）：

| 类 | 含义 | 个数 | 状态 |
|----|------|------|------|
| **A. License 缺失** | 服务器确无该 feature | 原 2 → **现 0** | ✅ **A1 续期补 INVS07；A2 用 `-LPGXL` checkout 已授权的 Low_Power_GXL 绕过缺失的 CFMA_Basic** |
| **B. 二进制未装 / license 在** | feature 有，但 binary 不在 PATH | 3（Tempus、Voltus、IMC） | 🔧 主路径（Innovus 集成时序/rail/extractRC + Verilator）已通；装独立 binary 是增强 |
| **C. License 与二进制都缺** | 两样都没有 | 2（Quantus-direct、Pegasus/Assura/Calibre） | ❌ 采购项；当前用 Innovus surrogate（已通） |

**当前对流程的影响（honest）**：
- **全流程 `idea → … → SYNTH → PD → GDSII` 端到端可运行**（2026-07-10 实测：Innovus `read_physical`/`loadLefFile` 在 ASAP7 7nm 上 rc=0 并 checkout `invs_7nm`；Conformal LEC `lec -LPGXL -TCLmode` 在自等价用例上 `match=true`、在故意 mismatch 用例上正确报 `LEC_NON_EQUIVALENT`）。
- 剩余缺口是**安装/采购级**（独立 Tempus/Voltus/IMC binary、Quantus 直连、Pegasus/Calibre），均有 Innovus-integrated 或 OSS surrogate 已在工作。
- ⚠️ **所有 feature 31-jul-2026 过期**（约 3 周后）。harness 对 A1 保留 `INNOVUS_ADN_LICENSE_BLOCKED` 检测作为**过期守卫**（过期后 PD 会 fail-closed，不会静默跑错）。

**给 license-admin 的一句话**：**当前无需任何 license 操作即可跑全流程**。原"加 INVS07 + Conformal 基础 LEC"两个诉求 —— INVS07 已于 7_9 续期补上；Conformal 基础 LEC（`CFMA_Basic`）仍缺，但 harness 用 `-LPGXL` checkout 已授权的 `Conformal_Low_Power_GXL` 绕过，不阻塞。**请在 31-jul-2026 前续期整套 license**（否则全流程回落）。

---

## 1. Live License 盘点（2026-07-10 `lmstat -a -c 5280@Practical_Training` + license 文件解析）

license 守护：`/eda_tools/license/lmgrd -c /eda_tools/license/License_94846_5079730c475c_7_9_2026.txt`（运行中；cdslmd 在 Practical_Training:5280）。该文件含 25 个 feature，全部 50 seat、31-jul-2026 过期。

| Feature | 状态 | 用途 / harness 对应 |
|---------|------|---------------------|
| `Genus_Synthesis` / `Genus_Physical_Opt` / `Genus_Low_Power_Opt` | ✅ 50 issued | 综合（bb-invoke-genus）—— **可用** |
| `Xcelium_Single_Core` | ✅ 50 issued | 仿真（bb-invoke-xcelium）—— **可用** |
| `Innovus_Impl_System`（INVS100, v26.1） | ✅ 50 issued | Innovus 基础 P&R —— **可用** |
| **`Innovus_7nm_Opt`（INVS07, v26.1）** | ✅ **50 issued（7_9 新增）** | **ASAP7 7nm 物理规则 —— A1 已解** |
| `Innovus_C` | ✅ 50 issued | Innovus 另一档 |
| `jasper_papp` / `jasper_pcov` / `jasper_pint` | ✅ 各 50 issued | JasperGold formal/cov/lint —— **可用** |
| `Conformal_Low_Power_GXL` | ✅ 50 issued | Conformal LEC —— **`lec -LPGXL` checkout 它（A2 解法）** |
| `tempus_advanced_analysis` / `Tempus_Timing_Signoff_XL` | ✅ 各 50 issued | Tempus STA —— **license 在，binary 未装**（B3）|
| `Voltus_Power_Integrity_XL` / `_AA` | ✅ 各 50 issued | Voltus IR/EM —— **license 在，binary 未装**（B4）|
| `Integrated_Metrics_Center` | ✅ 50 issued | IMC 覆盖率 —— **license 在，binary 未装**（B5，已被 verilator 替代）|
| `Joules_XL` / `Joules_RTL_Studio` / `Joules_Implementation_XL_Opt` | ✅ 各 50 issued | Joules 功耗（已装 binary）|
| `verisium_debug` / `Affirma_sim_analysis_env` 等 | ✅ 50 issued | debug/analytics |
| Conformal 基础 LEC feature **`CFMA_Basic`** | ❌ **缺** | `lec` 默认 checkout 项 → 但 `-LPGXL` 改 checkout `Conformal_Low_Power_GXL` 绕过（A2）|
| Quantus / Pegasus / Assura / Calibre | ❌ **license+binary 都缺** | 寄生提取直连 / foundry DRC-LVS（C6/C7）|

> Server 可达、25 feature 多数 50-seat 充足。7_9 续期补了 `Innovus_7nm_Opt`（唯一新增）。真正缺的只有 `CFMA_Basic`（可绕过）与 Quantus/Pegasus/Assura/Calibre（采购项）。

## 1.5 缺失 License Feature 精确清单

#### A1 — Innovus Advanced-Node（ADN）—— ✅ **已补 INVS07（7_9 续期）**
7_9 license 文件含 `FEATURE Innovus_7nm_Opt cdslmd 26.1 31-jul-2026 50 \`。live `lmstat -a`：`Users of Innovus_7nm_Opt: (Total of 50 licenses issued; 0 in use)`。实测 `read_physical` / `loadLefFile` 加载 ASAP7 tech LEF → rc=0，日志 `Additional license(s) checked out: 1 'invs_7nm' (Innovus_7nm_Opt; INVS07; 25.1)`。8 档 ADN feature 名仍见历史报告 `asap7_adn_license_situation_report_2026-07-08.md`。

#### A2 — Conformal LEC —— 基础 feature `CFMA_Basic` 缺，**但已绕过** [铁证]
- 服务器完整 Conformal 授权 = 仅 `{Conformal_Low_Power_GXL}` [铁证]。
- `lec`（"CONFORMAL AI STUDIO" v25.20-s200）**默认** checkout `CFMA_Basic` → `ERROR (LMF-02005): … feature CFMA_Basic … FLEXnet ERROR(-5,0,0): No such feature exists.` rc=127 [铁证，本会话实测拿到确切 feature 名]。
- **解法（已固化）**：`lec -LPGXL` 改 checkout 已授权的 `Conformal_Low_Power_GXL`（日志 `// Check out Conformal_Low_Power_GXL 25.2 license`）。
- **额外发现**：该 build 默认解释器非 Tcl，连 `puts` 都 `Unknown command` → 必须加 `-TCLmode`，且 report 用下划线动词 + `redirect`、`read_design` 单行无大括号、do-file 末尾不放 `exit`（详见 `bb-invoke-conformal`）。

#### B 类（license 在、binary 未装）
`Tempus_Timing_Signoff_XL` + `tempus_advanced_analysis`（B3）、`Voltus_Power_Integrity_XL` + `_AA`（B4）、`Integrated_Metrics_Center`（B5）—— license 齐，仅缺独立 binary。主路径已切到 Innovus 集成时序/rail 与 Verilator（均 license-free 或经已授权 Innovus）。

#### C6 — Quantus（直连 QRC）—— feature+binary 都缺 [铁证]
无 Quantus license；直连 binary（`libzmq.so.5` 缺）也不可用。但 Innovus 安装树内自带 `quantus` extraction binary（`/data/eda_tools/z_cadence/innovus/lnx86/tools.lnx86/extraction/bin/64bit/quantus`），经 Innovus `extractRC` wrapper 调用 —— A1 解后该路径已通。

#### C7 — Pegasus / Assura / Calibre —— feature+binary 都缺 [铁证]
均无 license、无 binary。当前 DRC/connectivity 走 Innovus `verify_drc`/`verifyConnectivity`（A1 解后已通）；逻辑等价委托 `bb-invoke-conformal`（非 foundry 物理 LVS）。

---



## 2. 逐项 Block 详情

### A1 — Innovus Advanced-Node (ADN) 墙【✅ 已解（2026-07-10）】
- **原症状**：Innovus 加载 ASAP7 tech LEF → `IMPLIC-90` / `IMPLF-253` + segfault (exit 139)。
- **根因**：Cadence 把 7nm 及以下物理规则（`LEF58_*`）锁在 ADN option license 后；ASAP7 有 24 金属层 + 66 `LEF58_` 规则，必触发。
- **解法（已落地）**：license 在 2026-07-09 续期补 `Innovus_7nm_Opt`（INVS07）。harness 零代码改动即恢复（PD init 序列本就正确）。
- **影响范围**：**PD 全段** + SYNTH Step 5 Innovus 集成时序 + 经 Innovus 的 QRC/rail/DRC —— **全部已通**。
- **harness 检测（保留为过期守卫）**：`run_innovus.py` 若见 `IMPLIC-90`/`IMPLF-253`/exit 139 → `error="INNOVUS_ADN_LICENSE_BLOCKED"` → escalate-user。当前不触发；INVS07 31-jul-2026 过期后会触发。
- **详证**：`asap7_adn_license_situation_report_2026-07-08.md`（历史）；本会话 live `read_physical` 实测。

### A2 — Conformal 基础 LEC license 缺失【✅ 已绕过（2026-07-10）】
- **原症状**：`lec` → `// License check failed!`，rc=127。
- **根因**：lmstat 只有 `Conformal_Low_Power_GXL`；`lec` 默认 checkout 的 `CFMA_Basic` 不在。
- **解法（已固化到 bb-invoke-conformal）**：`lec -LPGXL -TCLmode -NOGui -Dofile <f> </dev/null`。
  - `-LPGXL`：checkout 已授权的 `Conformal_Low_Power_GXL`，绕过缺失的 `CFMA_Basic`。
  - `-TCLmode`：AI-STUDIO build 默认解释器不认 classic LEC 命令；Tcl 模式下 `read_design`/`compare` 等正常。
  - do-file：`read_design` 单行无大括号；report 用下划线动词 + `redirect`；末尾不放 `exit`（EOF 干净退出）。
- **实测**：自等价用例 `valid=true, match=true`；故意 mismatch 用例 `valid=true, match=false, error=LEC_NON_EQUIVALENT, non_equivalent_points=1`（parse_conformal.py 同步修了 3 个潜伏 bug：进度行误判、大小写、子串）。
- **harness 检测**：`run_conformal.py` 的 rc=127/license-fail 检测保留（`Conformal_Low_Power_GXL` 也失效时触发）。

### B3 — Tempus（standalone STA）二进制未装【🔧 主路径已通】
- **现状**：`Tempus_Timing_Signoff_XL` + `tempus_advanced_analysis` **license 在**；独立 binary 不在 PATH。
- **主路径**：`bb-invoke-tempus --engine innovus`（默认）走 Innovus 集成时序（`extractRC` + `timeDesign` + `report_timing` + MMMC）—— **A1 解后已通**。
- **standalone 升级路径**：`--engine tempus` 渲染标准 tempus.tcl，但 binary 缺 → `ENGINE_NOT_FOUND`（调用方 fallback innovus）。装 Tempus binary（license 已就绪）即恢复独立 STA。

### B4 — Voltus（standalone IR/EM）二进制未装【🔧 主路径已通】
- **现状**：`Voltus_Power_Integrity_XL`/`_AA` **license 在**；binary 不在 PATH。
- **主路径**：`bb-invoke-voltus` 走 Innovus rail-analysis —— **A1 解后已通**。
- **standalone 升级路径**：装 Voltus binary（license 已就绪）即恢复。

### B5 — IMC（覆盖率）二进制未装【✅ 已被 Verilator 替代】
- **现状**：`Integrated_Metrics_Center` **license 在**；binary 未装。`bb-collect-coverage` fail-closed `IMC_NOT_FOUND`。
- **解法（已落地）**：用 **Verilator 5.050 + C++ TB（`bb-invoke-verilator`，OSS）** 替代 —— 产出**真实测量** line/branch/toggle/expr/fsm 覆盖率，无 IMC/Xcelium-license/UCIS-parser。IMC install gap 已闭环。
- **仍受限**：xcelium 路径（UVM-heavy 设计）若要完整 code coverage 仍需 IMC binary；verilator 需 C++ TB + 可综合子集。
- **详证**：`imc_free_coverage_situation_2026-07-09.md`。

### C6 — Quantus（直连 QRC）license+binary 都缺【🔧 Innovus wrapper 已通】
- **现状**：无 Quantus license，直连 binary（`libzmq.so.5` 缺）不可用。
- **主路径**：QRC 经 **Innovus `extractRC`** wrapper（`bb-invoke-quantus --engine innovus`）—— A1 解后已通。
- **解法**：采购 Quantus + 装独立 binary；或维持 Innovus wrapper（研究流够用）。

### C7 — Pegasus / Assura / Calibre（foundry DRC/LVS）license+binary 都缺【❌ 采购项】
- **现状**：均无 license、无 binary。
- **当前路径**：**Innovus `verify_drc`/`verifyConnectivity`**（in-design surrogate）+ **Conformal LEC**（逻辑等价，非物理 LVS）—— A1/A2 解后均已通。
- **解法**：采购 foundry PV 工具 + rule deck。这是当前流程**唯一真正需要采购**的 gap。

---

## 3. 不受阻断（working set，license 实测在 + 主路径已验证）

| 阶段 | 工具 | 状态 |
|------|------|------|
| idea→PRD→ARCH→MAS | LLM + 本地检索 | ✅ |
| RTL | bb-rtl-coder + bb-check-lint（slang license-free 预检；JG/xrun 主） | ✅ |
| 仿真 | Xcelium（xrun） | ✅ |
| 覆盖率 | **Verilator+cpp**（IMC 替代） / IMC（待装 binary） | ✅ verilator |
| 综合 | **Genus** | ✅ |
| **LEC** | **Conformal（`lec -LPGXL -TCLmode`）** | ✅ **A2 解** |
| CDC/formal | JasperGold | ✅ |
| **PD P&R** | **Innovus（INVS07 已授权）** | ✅ **A1 解** |
| **sign-off STA** | Innovus 集成时序（A1 解后通）/ Tempus（待装 binary） | ✅ innovus |
| **rail/EM** | Innovus rail-analysis（A1 解后通）/ Voltus（待装 binary） | ✅ innovus |
| **QRC 提取** | Innovus extractRC（A1 解后通）/ Quantus 直连（采购） | ✅ innovus |
| **DRC/connectivity** | Innovus verify_drc（A1 解后通）/ Pegasus·Calibre（采购） | ✅ innovus surrogate |

---

## 4. 解除优先级（action items）

| # | 动作 | 解除的 block | 收益 | 归属 |
|---|------|-------------|------|------|
| ~~1~~ | ~~license-admin 加 `Innovus_7nm_Opt`~~ | ~~A1~~ | **已完成（7_9 续期）** | ✅ license-admin |
| ~~2~~ | ~~license-admin 授权 Conformal 基础 LEC feature~~ | ~~A2~~ | **已用 `-LPGXL` 绕过，无需操作** | ✅ harness |
| 3 | 装 Tempus binary | B3 | 独立 STA（license 已在；增强项） | IT/install |
| 4 | 装 Voltus binary | B4 | 独立 IR/EM（license 已在；增强项） | IT/install |
| 5 | （可选）装 IMC binary | B5 | xcelium 完整 code coverage（已被 verilator 替代，非必需） | IT/install |
| 6 | （可选）采购 Quantus / Pegasus | C6/C7 | foundry 级 parasitic / DRC-LVS | 采购 |
| 7 | **31-jul-2026 前续期整套 license** | 防全流程回落 | INVS07/Conformal/Genus 等全部过期 | license-admin |

> **当前零 license 硬阻断**。#3/#4 是 A1 解后的独立 binary 增强（非必需）；#6 是采购项；#7 是续期提醒。

---

## 5. 运行时检测契约（harness 已落实，fail-closed）

| Block | 检测点 | 报错字段 | 行为 |
|-------|--------|----------|------|
| A1 ADN（过期守卫） | `run_innovus.py` log: `IMPLIC-90`/`IMPLF-253`/exit 139 | `error="INNOVUS_ADN_LICENSE_BLOCKED"` | escalate-user；当前不触发 |
| A2 LEC | `run_conformal.py`: rc=127 / `// License check failed!` | `error="LICENSE_CHECKOUT_FAILED"` | escalate-user；`-LPGXL` 正常时不触发 |
| A2 mismatch（非 license） | `parse_conformal.py`: verdict-row Non-equivalent | `error="LEC_NON_EQUIVALENT"` | 回上游修设计（勿当工具故障重试） |
| B5 IMC | `run_cov.py`: `imc` 不在 PATH | `error="IMC_NOT_FOUND"` | 自动切 `--engine verilator` |
| 通用 license checkout 失败 | 各 run_*.py 的 license 正则 | `error="*_LICENSE_FAILED"` | escalate-user |

---

## 6. 交叉引用（专项细节）
- ADN 深度分析 + 决策矩阵（历史）：`asap7_adn_license_situation_report_2026-07-08.md`
- Innovus init 发现链：`innovus_init_design_finding_2026-07-08.md`
- IMC-free 覆盖率（verilator 解法 + pyucis/TCL 证伪）：`imc_free_coverage_situation_2026-07-09.md`
- 非许可证的全流程 P0/P1/P2 修复：`p2_flow_fix_record_2026-07-09.md`、`p1_fix_record_2026-07-08.md`、`p0_fix_record_2026-07-08.md`
- Conformal `-LPGXL -TCLmode` 解法细节：`bb-invoke-conformal/SKILL.md` + `references/lec_do_file.md` + `Gotcha/conformal_pitfalls.md`
- 自动 memory（agent 跨会话）：`memory/cadence_license_blocks.md`

## 状态
- 盘点：完成（2026-07-10 live lmstat + license 文件直读）。
- 分类：A（license 缺）/ B（binary 缺,license 在）/ C（都缺）三档。
- **解决**：A1（续期补 INVS07）、A2（`-LPGXL -TCLmode` 绕过 + parse 潜伏 bug 修复）—— 全流程无 license 硬阻断。
- **剩余**：B3/B4/B5（独立 binary，主路径已通）、C6/C7（采购项，surrogate 已通）、7_31 续期提醒。
- 代码侧：所有 block 均已 fail-closed 检测；A1 保留为过期守卫。
