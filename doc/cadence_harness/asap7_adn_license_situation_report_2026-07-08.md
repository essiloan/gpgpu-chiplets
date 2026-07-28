# ASAP7 Advanced-Node 许可证墙 — 状况分析报告

- 日期：2026-07-08
- 主题：Cadence Innovus 在 Chiplet_Server 上对 ASAP7（7nm）P&R 的 advanced-node 许可证阻断
- 证据：`.claude/run_artifacts/innovus_mmc_smoke_20260708/{test_lef_license,test_init,probe_*,innovus}.log` + `lmstat` 盘点
- 关联：`innovus_init_design_finding_2026-07-08.md`、`p1_fix_record_2026-07-08.md` §P1.8

---

## 0. 执行摘要（TL;DR）

> **Innovus P&R 在本机对 ASAP7 硬性不可用。** Cadence 把 7nm 及以下的物理规则（LEF58_ 扩展）锁在 **advanced-node (ADN) 专项许可证** 后面；本服务器只有基础 `Innovus_Impl_System`，**缺 ASAP7 对应的 `Innovus_7nm_Opt`（feature code `INVS07`）**。加载哪怕一个 tech LEF 都会触发 `IMPLIC-90 / IMPLF-253` 并 segfault。**这不是 harness 代码问题，无法在仓库内修复**——需要 license-admin 给 `5280@Practical_Training` 增加 `INVS07`，或安装开源 PD 工具（Magic/KLayout 等，目前也不在 PATH）走降级路径。在补齐之前，整条 `SYNTH → PD → GDSII` 段不可运行；`idea → … → SYNTH`（综合）不受影响，仍端到端可用。

**一句话行动项**：请联系 license 管理员为 `5280@Practical_Training` 增加 `Innovus_7nm_Opt`（`INVS07`，v25.1）feature；补齐后 harness 无需改代码即可恢复 PD（modern init 序列已写入 renderer）。

---

## 1. 背景：ASAP7 与 Cadence advanced-node 许可证模型

- **ASAP7**：Arizona State University 的 7nm 预测性 PDK，本仓库标准单元库 `asap7sc7p5t_28`（r28）。它是教学/研究用 7nm 工艺，**但 LEF/规则按真实 7nm advanced-node 形式定义**。
- **Cadence ADN 许可证模型**：Innovus 的基础 license（`Innovus_Impl_System` / `INVS100`）只支持成熟工艺；7nm 及以下的物理规则（多 patterning、cut class、EOL keepout、corner spacing 等 LEF58_ 扩展）需要**额外的 advanced-node 选项 license**。Cadence 把它按节点分档：`Innovus_10nm_Opt` / `_7nm_Opt` / `_5nm_Opt` / `_3nm_Opt` / `_3nm_GAA_Opt` / `_2nm_GAA_Opt` / `_14A_GAA_Opt`（feature code `INVS10` / `INVS07` / `INVS05` / `INVS03` / `INVS03G` / `INVS02G` / `INVS14A`）。
- ASAP7 是 **7nm** → 触发 `Innovus_7nm_Opt`（`INVS07`）需求。

---

## 2. 症状与发现链

1. P1 修复 H2 时发现 Innovus 25.12 删掉了经典 `init_design -netlist/-lef/-top`（IMPTCM-48）。
2. 改用现代 `read_physical -lefs` 加载 LEF → 立刻 `IMPLIC-90 / IMPLF-253` + **segfault**。
3. 退到最小用例（只加载 tech LEF，无 cell）→ 同样失败 → 证明是 LEF 本身（7nm 规则），不是 cell 或 netlist 问题。
4. `lmstat` 盘点 + 读 Innovus 错误信息 → 拿到**所需许可证的精确清单**（见 §4）。

---

## 3. 根因（三层）

### 3.1 许可证分层：基础 vs advanced-node
本服务器（`lmstat -a -c 5280@Practical_Training`）拥有：
| feature | 状态 | 作用 |
|---|---|---|
| `Innovus_Impl_System`（INVS100, v26.1） | ✅ 有（50 issued, 3 in use） | 基础 P&R（成熟工艺） |
| `Innovus_C` | ✅ 有（0 in use） | 另一档，**不含 ADN** |
| `tempus_advanced_analysis` | ✅ 有（0 in use） | Tempus 高级（**非 Innovus ADN**） |
| `Innovus_7nm_Opt`（INVS07）等任意 ADN 档 | ❌ **全部缺失** | 7nm 及以下物理规则（ASAP7 需要） |

### 3.2 Innovus 自己列出的所需许可证（错误原文，铁证）
`test_lef_license.log` 中 IMPLIC-90 的完整提示：
```
You must get access to one of the following optional licenses before you can run the command:
  'invs_i10nm' (Innovus_I10nm_Opt; INVSI10; 25.1)
  'invs_10nm'  (Innovus_10nm_Opt;  INVS10;   25.1)
  'invs_7nm'   (Innovus_7nm_Opt;   INVS07;   25.1)   ← ASAP7 对应档
  'invs_5nm'   (Innovus_5nm_Opt;   INVS05;   25.1)
  'invs_3nm'   (Innovus_3nm_Opt;   INVS03;   25.1)
  'invs_3nm_gaa' (Innovus_3nm_GAA_Opt; INVS03G; 25.1)
  'invs_2nm_gaa' (Innovus_2nm_GAA_Opt; INVS02G; 25.1)
  'invs_14A'   (Innovus_14A_GAA_Opt; INVS14A;  25.1).
```
即：`read_physical`（`::loadLefFile`）需要**上述任意一个** ADN 选项；ASAP7 是 7nm，语义对应 `INVS07`。本服务器一个都没有。

> 细节：该 capability 检查是"有任意一档 ADN 即放行"。因此理论上加 `INVS10`（10nm）也可能解锁 `loadLefFile`（检查不区分具体节点），但语义正确、最匹配 ASAP7 的是 `INVS07`（7nm）。建议按 7nm 采购。

### 3.3 为什么 ASAP7 必触发 ADN（无法靠换 PDK 变体绕过）
ASAP7 tech LEF（`asap7_tech_1x_201209.lef`）实测：
- **24 个金属层**（M1–M9 + 各 Via 层）。
- **66–84 处 `LEF58_` 扩展规则**（advanced-node 专属），含：
  `LEF58_CORNERSPACING`、`LEF58_CUTCLASS`、`LEF58_ENCLOSURE`、`LEF58_EOLKEEPOUT`、`LEF58_GAP`、`LEF58_WIDTHTABLE`、`LEF58_SPACINGTABLE`、`LEF58_RIGHTWAYONGRIDONLY` 等。

全部 ASAP7 变体都触发（无一豁免）：
| 变体 | 金属层 | LEF58_ 规则数 | 结论 |
|---|---|---|---|
| asap7sc6t_26 | 25 | 84 | 触发 ADN |
| asap7sc7p5t_27 | 25 | 66 | 触发 ADN |
| asap7sc7p5t_28（本项目用） | 24 | 66 | 触发 ADN |

→ **换 ASAP7 变体不能绕过**；换非-7nm PDK 则违背项目 ASAP7 基线。

---

## 4. 证据链（完整命令/输出索引）

| 实验 | 命令 | 结果 | 日志 |
|---|---|---|---|
| 经典 init_design | `init_design -netlist ... -lef ... -top ...` | IMPTCM-48 拒绝 `-netlist`（语法已删） | `innovus.log` |
| 现代 read_physical（全 LEF） | `read_physical -lefs {tech + cells}` | IMPLIC-90 + IMPLF-253，segfault | `test_init.log` |
| 最小用例（仅 tech LEF） | `read_physical -lefs {tech only}` | 同上（证明是 7nm LEF 本身） | `test_lef_license.log` |
| MMMC 对象创建 | `create_library_set/rc_corner/delay_corner/analysis_view` | ✅ 全部成功（liberty 不受 ADN 限） | `innovus.log` |
| 许可证盘点 | `lmstat -a -c 5280@Practical_Training` | 有 INVS100/Innovus_C/tempus_advanced_analysis；**无任何 ADN** | 见本报告 §3.1 |
| 所需许可证名 | Innovus 错误原文 | 列出 8 档 ADN，ASAP7 对应 `INVS07` | `test_lef_license.log:35` |
| OSS PD 工具 | `command -v magic qrouter klayout netgen opensta yosys` | **全部 MISS**（fallback 也不可用） | 见 §6 O2 |
| ASAP7 LEF 结构 | `grep '^LAYER ' / LEF58_` | 24 层、66 LEF58_ 规则 | 见 §3.3 |

---

## 5. 影响评估

### 5.1 仍可用（不受 ADN 影响）
| 阶段 | 工具 | 状态 |
|---|---|---|
| idea → PRD → ARCH → MAS | LLM + 检索 skill | ✅ |
| RTL | bb-rtl-coder + JasperGold lint | ✅ |
| 仿真/覆盖 | Xcelium（xrun）+ cov_work | ✅（IMC 缺失另算，非 ADN） |
| 综合 | **Genus**（RTL→ASAP7 网表） | ✅ **端到端可用**（P0 已验证，产出真实映射网表） |
| CDC / formal | JasperGold | ✅ |
| 逻辑等价 | Conformal LEC（RTL↔netlist） | ✅ |
| MMMC/timing 对象 | Innovus `create_*`（liberty 侧） | ✅ 可建 |

### 5.2 被阻断（依赖 LEF / 已布线设计）
| 阶段 | skill | 阻断点 |
|---|---|---|
| PD design init | bb-invoke-innovus | `read_physical` → **IMPLIC-90 segfault** |
| Place / CTS / Route / streamOut | bb-invoke-innovus | 上游 init 失败，无设计可 P&R |
| Post-route STA | bb-invoke-tempus（post_pd） | 无 routed `.enc` 可 restoreDesign |
| QRC 提取 | bb-invoke-quantus | 同上（且 Quantus 直连也不在 PATH） |
| Rail / IR / EM | bb-invoke-voltus | 同上 |
| DRC / connectivity | bb-invoke-physverify | 同上 |
| **GDSII signoff** | — | **无法产出** |

**净影响**：`SYNTH → PD → GDSII` 整段在本机不可运行；前段（到综合出网表）完整可用。

---

## 6. 选项分析

### O1 — 增加 `Innovus_7nm_Opt`（INVS07）许可证 ⭐ 推荐
- **做法**：license-admin 在 `5280@Practical_Training` 上加 `Innovus_7nm_Opt`（feature `INVS07`，v25.1）。语义最匹配 ASAP7（7nm）。
- **补齐后**：harness **无需改代码**——renderer 的现代 init 序列（`read_physical + read_netlist + MMMC + init_design -setup/-hold`）即可实测/微调，PD 流程恢复。
- **成本**：组织级许可证采购/启用（非技术 blocker）。
- **保真度**：✅ 完整 ASAP7 7nm 物理真实性，Cadence 商业签核级。
- **风险**：低；唯一的不确定是现代 init 序列的精确顺序（补许可证后需一次 integration smoke 微调）。

### O2 — 安装开源 PD 工具 + 复用 legacy OSS harness
- **做法**：装 `magic`/`qrouter`/`klayout`/`netgen`/`opensta`（开源，无 Cadence license）；切到 `.claude-opensurses` legacy harness 的 PD 路径（Magic place/DRC + QRouter route + KLayout streamout）。
- **现状**：**这些工具目前全不在 PATH**（`command -v` 全 MISS）→ 需先安装。
- **成本**：工具安装 + OSS harness 维护/对接 + OSS 流程能力较弱（无 ccopt 真 CTS、无集成 rail-analysis、DRC 非 foundry 级）。
- **保真度**：中（研究级，非签核）。
- **风险**：中；与 Cadence 流程割裂，需维护两套 PD。

### O3 — 剥离 ASAP7 LEF 的 ADN 构造（hack）
- **做法**：生成"简化 LEF"——去掉 `LEF58_*` 扩展与多 patterning 规则，只留基础层/间距。
- **成本**：PDK 改造工程；物理真实性大幅下降。
- **保真度**：❌ 破坏 7nm 间距/via 规则 → DRC 噪声大、结果不可信。
- **风险**：高；仅"让流程跑通"的演示价值，无真实 PD 意义。**不建议**。

### O4 — 换 ASAP7 变体或换 PDK
- **不可行**：§3.3 已证三 个 ASAP7 变体全部触发 ADN；换非-7nm PDK 违背项目基线。**排除**。

### O5 — 接受本机不做 PD
- **做法**：维持现状；`bb-invoke-innovus` 在本机 IMPLIC-90 fail-closed（不假成功）；PD/签核在**有 ADN 许可证的正式服务器**上跑。
- **成本**：0。
- **保真度**：N/A（本机不跑）。
- **风险**：低；但本机无法产出 GDS。

---

## 7. 决策矩阵

| 选项 | 工作量 | 物理保真度 | 到 PD 可跑的时间 | 风险 | 推荐度 |
|---|---|---|---|---|---|
| **O1 加 INVS07 许可证** | 低（admin 动作） | 高（商业签核级） | 取决于采购 | 低 | ⭐⭐⭐⭐⭐ |
| O2 装 OSS PD 工具 + legacy harness | 高 | 中（研究级） | 数日（装+对接） | 中 | ⭐⭐ |
| O3 简化 ASAP7 LEF | 高 | 低（不可信） | 数日 | 高 | ⭐（不推荐） |
| O4 换 PDK 变体 | — | — | — | — | ❌ 排除 |
| O5 接受不做 PD | 0 | N/A | 立即 | 低 | ⭐⭐⭐（短期兜底） |

---

## 8. 建议（优先级）

1. **首选 — 采购/启用 `Innovus_7nm_Opt`（INVS07）**。给 license 管理员的本报告核心信息：
   - License server：`5280@Practical_Training`（`CDS_LIC_FILE`）
   - 需加 feature：`Innovus_7nm_Opt`，代码 `INVS07`，版本 `25.1`（或匹配 Innovus 25.12 的可用版本）
   - 理由：ASAP7 是 7nm；Innovus 加载其 LEF 需 ADN 选项（IMPLIC-90/IMPLF-253）
   - 铁证：本报告 §3.2 的 Innovus 原文许可证清单
   - 补齐后：harness 零代码改动即可恢复 PD（renderer 已就绪）
2. **兜底 — 接受本机不做 PD（O5）**，直到许可证到位。维持 fail-closed 行为；runtime agent 识别错误即 escalate（见 §9）。
3. **若许可证长期不可得 — 评估 O2**（开源 PD 工具 + legacy harness）作为研究级降级。
4. **不要**做 O3/O4（无意义或违背基线）。

---

## 9. 运行时 Agent 指引（bba-guru-pd）

在 Chiplet_Server 调用 Innovus 会得到 `IMPLIC-90` / `IMPLF-253` / 段错误（exit 139）。`bba-guru-pd` 应：
- **立即识别**该错误模式（log 含 `IMPLIC-90`、`IMPLF-253`、`advanced node`、或 exit 139 segfault）。
- **不要**重试（每次都 segfault + 占基础 license + 浪费时间）。
- **不要**当作 RTL/约束/Genus bug 去改上游——综合已通过，问题在 server 许可证。
- **直接 `escalate-user`**，附本报告路径（`doc/cadence_harness/asap7_adn_license_situation_report_2026-07-08.md`），说明"需 license-admin 加 `INVS07` 后方可在本机跑 PD"。
- 在 `pd_report.json` 记 `error: "INNOVUS_ADN_LICENSE_BLOCKED"`（非 `LICENSE_CHECKOUT_FAILED`，区分二者）。

---

## 10. 附录

### 10.1 关键错误原文
```
**ERROR: (IMPLIC-90): (#124) This command "::loadLefFile .../asap7_tech_1x_201209.lef"
   does not have the capability to run using 'invs' (Innovus_Impl_System; INVS100; 25.1).
   You must get access to one of the following optional licenses ...
   'invs_7nm' (Innovus_7nm_Opt; INVS07; 25.1) ...
**ERROR: (IMPLF-253): This design has advanced node design rules which need special licenses.
   ... Innovus segfault (Segmentation fault, exit 139)
```

### 10.2 lmstat 关键行（`lmstat -a -c 5280@Practical_Training`）
```
"Innovus_Impl_System" v26.1, cdslmd, expiry 31-jul-2026   (50 issued, 3 in use)   ← 有
Innovus_C                                                  (50 issued, 0 in use)   ← 有（无 ADN）
tempus_advanced_analysis                                    (50 issued, 0 in use)   ← Tempus，非 Innovus ADN
（无 Innovus_*nm_Opt / INVS07/05/03...）                                           ← 缺
```

### 10.3 现代 Innovus init 序列（renderer 已写入，待许可证后实测）
```
read_physical -lefs { <tech.lef> <cell lefs> }   ;# 本机此处 IMPLIC-90 崩
read_netlist <netlist.v>
create_constraint_mode -name FUNC -sdc_files [list <sdc>]
create_library_set / create_rc_corner / create_delay_corner / create_analysis_view   ;# per-corner（已验证可建）
init_design -setup { <corners> } -hold { <corners> }
```

### 10.4 ASAP7 LEF advanced-node 触发物（采样）
24 金属层 + 66 `LEF58_` 扩展：`LEF58_CORNERSPACING`、`LEF58_CUTCLASS`、`LEF58_ENCLOSURE`、`LEF58_EOLKEEPOUT`、`LEF58_GAP`、`LEF58_PITCH`、`LEF58_RECTONLY`、`LEF58_RIGHTWAYONGRIDONLY`、`LEF58_SPACING`、`LEF58_SPACINGTABLE`、`LEF58_WIDTHTABLE` 等——正是 Cadence ADN license 所 gate 的构造集。

---

## 状态

- **诊断**：完成（根因 = 缺 `INVS07` 许可证；非代码问题）。
- **代码**：renderer 现代 init 序列已写入并标注 LICENSE-BLOCKED；MMMC（H2）已修并实测通过。
- **待办**：license-admin 决策（O1）或降级（O2/O5）。harness 侧无需进一步动作直到许可证到位。
