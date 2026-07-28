# cadence_harness 使用与分析指南

> 版本：v2.4 (Cadence variant) | 更新：2026-07-14（**RTL 阶段 MAS→RTL 绑定强化 + guide 汇总**：4 个绑定 gap 闭合后再做 round-2 seam-wiring 修复，`tests/test_rtl_stage0.py` 30→35；此前架构阶段 bba-architect 深度重塑 1 coordinator + 8 worker + 全子系统审计；更早 RTL + synthesis + PD Stage-0 重塑）
>
> Babel 的 Cadence 变体——同一 5-agent 流水线（`idea → PRD → ARCH → MAS → RTL → VERIF → SYNTH → PD → GDSII`），
> 但 EDA 引擎是 **Cadence**（Genus / Xcelium / Innovus / Conformal / JasperGold），PDK 为 **ASAP7 7nm**。
> 本指南汇总最新 Stage-0 重构后的 harness 架构、确定性契约模型、工具链现状与使用方式。
>
> **本版重点**：入口阶段 `bba-architect`（idea → PRD/ARCH/MAS）已从旧单体 agent（自己 Write PRD/ARCH/MAS、
> 自己判 spec-review、自己开 handoff）彻底重塑为 **无 Write/Edit 的 control-plane coordinator + 8 类 `bba-arch-*`
> worker + 确定性架构脊柱（`architecture_*.py`）+ 可执行架构契约 IR（ACIR）+ 静态门/变异套件 + 独立评审 + 确定性
> release**，H0→H6 六个变更集全部落地并通过 fixture；重塑后又做了一次**全子系统 read-audit**（读遍 coordinator + 8 worker + 20 脚本 + 6 hook + 17 schema），修复 2 个真实正确性缺陷，fixture 加固至 **284 项**。见 **§三·A**。
>
> 设计来源：
> - **架构（architecture）重构：`bba-architect-audit-and-optimization-development-plan.md`（本版新增）**
> - RTL 重构：`bba-guru-rtl-audit-and-optimization-development-plan.md`
> - 综合（synthesis）重构：`bba-guru-synthesis-multi-subagent-refactor-analysis-and-plan.md`
> - 物理设计（PD）重构：`bba-guru-pd-multi-subagent-refactor-analysis-and-plan.md`
> - 运行边界：`.claude/CLAUDE.md`

---

## 一、总览

### 1.1 流水线

```
idea → /bba-architect → PRD + ARCH + MAS → /bba-guru-rtl → RTL + file_list
   → /bba-guru-verification → test_report → /bba-guru-synthesis → synth_report + netlist
   → /bba-guru-pd → pd_report + GDSII → (user signoff)
```

每个阶段产出 **schema-valid 的 artifact**，经 **bb-gate** 验收后通过 **bb-create-issue** 产生带标签的 handoff（`.handoff/<label>.md`）交给下游。下游由 `bb-hook-validate-input-schema`（UserPromptSubmit）在上游 artifact 进入时做 schema 硬校验。

### 1.2 Stage-0 架构模型（核心）

综合与 PD 两个最复杂阶段已从"单体 agent 手工聚合"重塑为 **Stage-0 确定性契约层**：agent 只做决策与编排，所有数值/状态/提升由确定性脚本完成。七条不变量：

| 不变量 | 含义 |
|--------|------|
| **CANDIDATE-FIRST** | EDA 工具写 **run-local candidate**（不覆盖 canonical）。canonical netlist/GDS 仅由 `promote_*_candidate.py` 在 fan-in 通过后 **exact-byte 提升**。消除"每轮覆盖 canonical、lec/wns/netlist 来自三个不同 candidate"的 P0 缺陷。 |
| **DETERMINISTIC_RELEASE** | 最终 report（`synth_report.json` / `pd_report.json`）由 `assemble_synth_report.py` / `aggregate_pd_report.py` 装配——**绝不手抄 JSON 字段**。 |
| **DEPENDENCY-AWARE FAN-IN** | `synth_fanin.py` / `validate_pd_fanin.py` 校验完整 **provenance vector**（candidate + constraint/parasitic/activity/deck set + LEC revised hash），而非单一 hash。混合 revision 的 fan-in 被拒绝。 |
| **EVIDENCE_GRADE = MIN** | 每个域独立给 `evidence_grade`；overall 取必需域的 **最低等级**，绝不平均或由 LLM 提升。当前服务器上限 `research_closure`。 |
| **PROFILE_GATED** | `validate_*_profile.py` 把声明拆成正交轴（DFT/时序/功耗/物理验证/release_caliber），每轴各自证据门控——研究级 DFT 不能替代生产 DFT，in-design DRC 不能替代 foundry signoff。 |
| **UNKNOWN_NOT_ZERO** | 未解析的 EM/coverage/功耗保持 `null`（`em_evidence_status=unparsed`），绝不编码为 0/clean。 |
| **EVENT_JOURNAL + STATE** | `*_state.py`（atomic flock+fsync+rename）+ `*_event.py`（append-only journal + rebuild）。崩溃后从 journal+manifests 重建，不依赖 transcript。 |

### 1.3 三种 Stage-0 拓扑（architecture / RTL / 验证 已建 worker，synth/PD 单前台）

Stage-0 确定性契约有三种落地形态：

- **architecture：`1 coordinator + 8 worker` 多 subagent（本版新建）**。`bba-architect` 收敛为纯 control-plane
  coordinator（**无 Write/Edit**），派发 8 类 `bba-arch-*` worker：`contract → prd → system ∥ module(×N) →
  integrator(串行) → static → review → release`，由确定性脊柱 `architecture_*.py` + ACIR + 静态门 + 独立评审 +
  确定性 release 支撑。coordinator 只 spawn `bba-arch-*`，worker 不 spawn（depth-1）。见 **§三·A**。
- **RTL：`1 coordinator + 6 worker` 多 subagent（已构建）**。`bba-guru-rtl` 纯 control-plane coordinator，派发
  6 类 `bba-rtl-*` worker：`contract → implementer(×N 并发, disjoint write-set) → integrator(串行) → static →
  review → release`。见 **§四·A**。
- **验证：`1 coordinator + 7 worker` 多 subagent（本版新建）**。`bba-guru-verification` 纯 control-plane
  coordinator（**无 Write/Edit**），派发 7 类 `bba-verif-*` worker：`contract → env → test-author(×N, disjoint) →
  regression → formal → coverage → release`，由确定性证据脊柱 `.claude/scripts/verification/*.py`（18 脚本）支撑，
  唯一 fan-out 点是 `bba-verif-test-author`（一 package 一实例）。见 **§四·B**。
- **synth / PD：单一前台 owner（Stage 0 现状）**。综合/PD 各自一个 agent 顺序驱动全部新脚本；Stage 1 的 nested
  workers（`bba-synth-*` / `bba-pd-*`）**尚未构建**，需要真实的 Claude Code 2.1.195 nested-spawn fixture smoke；
  `bb-hook-synthesis-agent-allowlist` / `bb-hook-pd-agent-spawn-policy` 在 worker 文件落地前保持休眠（且用
  spawn-target scoping 避免误伤主线程派发）。

architecture、RTL 与验证的 worker 拆分共用同一原则（按**证据闭合边界**而非工具名）：contract 冻结输入/ownership/
work-DAG；authoring worker 只写被分配的非重叠 write-set；integrator 是聚合产物（authority registry / 模块树 /
连接图 / ACIR / canonical mas.json）的唯一写者并 seal 不可变 `candidate_id`；static 只跑确定性检查；review 独立
只读评价；release 只做 fan-in + exact-byte promotion + lesson。三层写入边界：Agent 工具层（authoring worker 无
Agent、evaluator 无 Write/Edit、review 连 Bash 都无）+ hook/lease 层 + candidate digest 校验。

---

## 二、Cadence 工具链现状（核心指导信息）

**2026-07-12 live probe**（`probe_pd_capabilities.py` / `synth_preflight.py`）：

| 工具 | 状态 | harness 用途 |
|------|------|--------------|
| Innovus 25.12-s079 | ✅ on PATH | P&R + 集成时序（extractRC+timeDesign+MMMC）+ rail-analysis + in-design DRC |
| Genus 25.12-s067 | ✅ on PATH | 逻辑综合（PLE、多 V_T） |
| Conformal `lec` 25.20-s200 | ✅ on PATH（`-LPGXL -TCLmode` workaround） | 逻辑等价（RTL↔netlist、netlist↔netlist） |
| JasperGold 2026.03 | ✅ on PATH | 形式：SVA 证明 / CDC+RDC / lint |
| Xcelium `xrun` 26.03 | ✅ on PATH | 功能仿真 + 覆盖率编译 |
| Tempus（standalone） | ❌ NOT on PATH | 用 Innovus 集成时序替代（`--engine innovus`） |
| Voltus（standalone） | ❌ NOT on PATH | 用 Innovus rail-analysis 替代 |
| Pegasus / Calibre | ❌ NOT on PATH | 仅 Innovus `verify_drc/connectivity/geometry`（in-design，非 foundry） |
| Quantus（direct） | ❌ NOT on PATH | QRC 经 Innovus wrapper `extractRC` |
| Modus | ❌ NOT on PATH | DFT 仅能做 architecture-readiness 审计（production-test fail-closed） |
| IMC | ❌ NOT on PATH | 覆盖率走 Verilator+`verilator_coverage`（IMC-free 真覆盖率路径） |
| `/usr/sbin/pvs` | ⚠ collision | 是 Linux procps LVM，**非** Cadence PVS → `VENDOR_SIGNATURE_MISMATCH`（probe 用 vendor signature + realpath 拒绝 basename 误判） |

**结论**：PD/synth 的 signoff 全走 **Innovus-integrated** 路径 + Conformal LEC；evidence-grade 上限 `research_closure`（physverify 通常仅 `in_design`）；`foundry-signoff` release_claim 在本机 fail-closed。所有 Cadence feature license **2026-07-31 到期**。

环境：`source .claude/scripts/cadence_env.sh`（override: `BB_CAD_ENV`）。所有 harness Python 必须经 `$BB_CAD_PYTHON`（= `/home/s8/Babel/.venv/bin/python`）。

---

## 三、Agents（流水线负责人）

| Agent | 阶段 | 架构 | 关键产出 |
|-------|------|------|----------|
| `bba-architect` | 1 idea→MAS | **Stage-0 reshaped（1 coordinator + 8 worker）** | `architecture_<stage>_report.json` ×7, `architecture_contract_ir.json`(ACIR), `architecture_release_report.json`(assembled), canonical `PRD.md`/`arch_spec/`/`mas/`(exact-byte promoted), `ready-for-rtl` |
| `bba-guru-rtl` | 2 MAS→RTL | **Stage-0 reshaped（1 coordinator + 6 worker）** | `rtl/<unit>/*.sv`, `file_list.f`, `rtl_<stage>_report.json` ×6, `rtl_artifact.json`(assembled), `ready-for-verification` |
| `bba-guru-verification` | 3 RTL→test_report | **Stage-0 reshaped（1 coordinator + 7 worker）** | `verif_<stage>_report.json` ×7, `verification_release_report.json`(assembled), `test_report.json`(兼容视图, exact-byte promoted), `ready-for-synth` |
| `bba-guru-synthesis` | 4 →netlist | **Stage-0 reshaped（单前台）** | `synth_<stage>_report.json` ×8, `synth_report.json`(assembled), `synth/netlist.v`(promoted), `ready-for-pd` |
| `bba-guru-pd` | 5 →GDSII | **Stage-0 reshaped（单前台）** | `pd_<stage>_report.json` ×8, `pd_report.json`(assembled), `gdsii/<name>.gds`(promoted), `signoff` |

`bba-architect` 另派发 8 类 worker，`bba-guru-rtl` 另派发 6 类 worker，`bba-guru-verification` 另派发 7 类 worker（均仅 coordinator 可 spawn，depth-1）：
`bba-arch-{contract,prd,system,module,integrator,static,review,release}`（见 §三·A）、
`bba-rtl-{contract,implementer,integrator,static,review,release}`（见 §四·A）、
`bba-verif-{contract,env,test-author,regression,formal,coverage,release}`（见 §四·B）。

每个 agent 在 handoff 前调用 `bb-capture-lesson`（或写 `lessons_declined.reason`）——这是 `lesson_captured` gate 谓词 + `bb-hook-handoff-lesson-check` hook 强制的本地学习闭环写回。

---

## 三·A、架构阶段（Stage-0 reshaped：1 coordinator + 8 worker）使用分析

`bba-architect` 是流水线**入口**（idea → PRD/ARCH/MAS → `ready-for-rtl`），本版从旧单体彻底重塑。旧单体
（coordinator 自己 Write PRD.md/arch_spec/mas、自己读 spec-review 日志判 PASS、自己手写 handoff）已退役；
需求撰写、系统权威、模块契约、集成、静态证据、独立评审、release 分到 8 类 `bba-arch-*` worker，coordinator
只剩 control plane（**无 Write/Edit**）。所有数值/状态/身份/提升由确定性脚本完成——mirror RTL/synth/PD 的
Stage-0 不变量（§1.2），并额外引入**可执行架构契约 IR（ACIR）**作为下游机器权威。

### 3A.1 拓扑与状态机

```
[user idea] ─► [bba-architect coordinator]  (no Write/Edit, control plane only)
      │
      ├─(3) bba-arch-contract     自由文本 idea → 可执行 start 契约（parsed_idea / 歧义账本 /
      │                            scope·non-goal·frozen-boundary / retrieval manifest / PRD·ARCH·MAS
      │                            work-DAG / user_decisions_required）；只读，fail-closed（不猜 KPI）
      ├─(4) bba-arch-prd          单 package 内 PRD 需求源 + 派生 PRD.md：规范需求对象（含 source/
      │                            verification/phase）、KPI provenance（unit+comparator+corner+source_status）
      │      ── [USER GATE: PRD] ──
      ├─(5) bba-arch-system       系统权威 fact-class（address/register/ID/clock/reset/CDC-intent/RAS/
      │                            security/DFT/PPA）+ ADR + downstream obligation；一 fact-class 一 owner
      │      bba-arch-module ×N   单 package 模块契约（ports/instances/CBB/FSM/counter/transaction/DFT），
      │                            并发 disjoint write-set
      │      ── [USER GATE: ARCH] ──
      ├─(6) bba-arch-integrator   串行唯一聚合写者：authority registry / 模块树 / 连接图 / ACIR /
      │                            canonical mas.json / 生成视图；seal 不可变 architecture_candidate_id；
      │                            双向闭合；生成 review-input manifest
      ├─(7) bba-arch-static       只读确定性检查（graph/counter/transaction + 逆向覆盖分母 + 变异套件）→
      │                            typed architecture_static_report.json
      ├─(8) bba-arch-review       纯只读独立评审（无 Bash）：7 lane，无截断读 manifest，复现每个 HIGH+，
      │      ── [USER GATE: MAS] ──   评审 checker 分母本身；结构化 findings + coverage_declaration
      └─(10) bba-arch-release     validate_architecture_fanin → assemble_architecture_release →
                                   promote_architecture_candidate(exact-byte) → bb-gate domain=architecture →
                                   lessons → 用户授权 → ready-for-rtl（唯一开启者）

状态机（§6.1）：
NEW → PREFLIGHTED → IDEA_CONTRACT_FROZEN → PRD_CANDIDATE → PRD_USER_GATE
    → ARCH_IMPLEMENTING → ARCH_INTEGRATED → ARCH_USER_GATE → MAS_IMPLEMENTING
    → CONTRACT_INTEGRATED → STATIC_EVALUATED → REVIEWED → MAS_USER_GATE
    → RELEASE_CANDIDATE → RELEASED → HANDED_OFF
```

例外状态（每个都是被路由的动作，绝非静默跳过）：`BLOCKED_INPUT` / `WAITING_USER_DECISION` /
`FAILED_{PRD,CONTRACT,INTEGRATION,STATIC,REVIEW}` / `TOOL_ERROR` / `STALE` / `ITERATION_EXHAUSTED` /
`ABORTED`。任何 idea/PRD/arch_spec/authority/module-contract 变更 → `architecture_state.py invalidate`
使依赖的下游 stage `STALE`，coordinator 重新驱动，绝不保留旧 PASS。design fix（bump-iteration，产生新
candidate，旧评审不 carry over）与 tool/parser/env retry（record-tool-retry）用**独立**计数器。

### 3A.2 coordinator 工作流（Step 1–10，全程无 Write/Edit）

```
Step 1  入口 + preflight：pickup 新 idea 或 arch-needs-fix（resume 非重启）→ architecture_preflight.py run
        （idea 新鲜度 + 下游就位）；缺 idea/歧义 slug → BLOCKED_INPUT，不猜 KPI
Step 2  init state + hash-chained journal：architecture_state.py init（写 architecture_flow_state.json →
        这一步 ACTIVATES 本设计的 write-scope/freeze hook；此前 legacy 技能自由写，此后契约生效）
        + architecture_event_journal.py append 每次转移
Step 3  spawn bba-arch-contract → IDEA_CONTRACT_FROZEN（每个必需 authority fact-class 恰一 owner + write-set
        disjoint；否则路由 idea-needs-fix / escalate-user）；architecture_workgraph.py build 出 work-DAG
Step 4  lease PRD package → spawn bba-arch-prd → complete → [USER GATE: PRD]（record-user-gate，停下等裁决）
Step 5  spawn bba-arch-system + bba-arch-module ×N（并发 disjoint，一条消息内派发独立 package）→ [USER GATE: ARCH]
Step 6  dispatch 剩余 module package → spawn 单个串行 bba-arch-integrator（唯一聚合写者，seal candidate）
        → architecture_candidate.py verify-integrity
Step 7  spawn bba-arch-static（只读）→ typed architecture_static_report.json（tool_error/partial/unknown 绝不 pass）
Step 8  spawn bba-arch-review（只读, 无 Bash）→ 结构化 findings + coverage_declaration → [USER GATE: MAS]
        （每轮 re-review 前 pause-and-ask，无人值守 fix-review 循环）
Step 9  route findings 回 owner_package 重新派发 authoring worker（coordinator 从不自己改 spec）；
        design budget vs tool retry 独立计数；plateau/frozen-boundary-must-change/预算耗尽 → escalate-user
Step 10 spawn bba-arch-release → fan-in → assemble → promote(exact-byte) → bb-gate architecture → lessons
        → 用户授权 gate → ready-for-rtl → 打印 [pipeline-advance] … → /bba-guru-rtl
```

任何 source/input 变更 → `architecture_state.py invalidate` 使依赖下游 `STALE`；三个 **durable user gate**
（PRD/ARCH/MAS）经 `architecture_state.py record-user-gate` 落到状态盘，**绝不**靠 session/chat memory——
compact/resume 后从状态恢复。

### 3A.3 三个 durable user gate（与 RTL/synth/PD 的关键差异）

architecture 是**唯一直接与人对话高层意图**的阶段，因此有三个不可省略的交互门，每个都是**持久化**记录而非
聊天记忆：

| gate | 时机 | 用户裁决内容 |
|------|------|--------------|
| **PRD** | Step 4 后 | 需求范围 / KPI 目标值与 corner / non-goal / 冻结边界确认（来自 contract 的 `user_decisions_required`） |
| **ARCH** | Step 5 后 | 系统权威决策：地址/寄存器映射、时钟/复位域、CDC intent、RAS/security/DFT 边界、PPA 预算、关键 ADR |
| **MAS** | Step 8 后 | 评审 findings 处置 + 最终 MAS 定稿授权（附 static 证据等级 + blocking findings 数） |

`record-user-gate --gate <PRD|ARCH|MAS> --status waiting`（附问题/影响）→ 停下呈现摘要+KPI → 用户裁决 →
`--status resolved --decision <...>`。resumed session 从 state 读已 resolved 的 gate，**从不**从 chat 复原。
此外 release（Step 10）还有**第 4 个授权点**：用户显式授权后 `bba-arch-release` 才 open `ready-for-rtl`。

### 3A.4 ACIR：可执行架构契约 IR（本版核心新增，下游机器权威）

架构阶段不再产一坨手写 mas.json，而是把每个 fact-class 的契约拆成**独立可校验的契约包**，由 `bba-arch-integrator`
经 `architecture_contract_ir.py build` 聚合成一个 **索引**（不是巨型 JSON）：

- **契约包布局**：`designs/<name>/architecture/contracts/{requirements,modules/<M>,connections,obligations}`——
  分别由 prd/module/integrator/system worker 在各自 write-set 内 author。
- **`acir_id` 内容寻址**：`acir-` + `sha256[:24]`（over 排序后的 `(section_kind, source_path, source_digest,
  sorted object_ids)` + `authority_set_id` + `generator_version`）。**确定性、顺序无关**；任一契约字节变或
  authority_set_id 变即变（两者都被测试固化）。
- **fail-closed 引用解析**：build 构造 `M11::port` id-space，逐条解析跨引用——connection endpoint→module port、
  module.requirements→req_id、connection.response_path→conn_id 等；任一悬空即 `ACIR_DANGLING_REF`（exit 1）。
  错误分类全部 typed：`ACIR_CONTRACTS_DIR_MISSING` / `ACIR_NO_CONTRACTS` / `ACIR_SOURCE_SCHEMA_INVALID` /
  `ACIR_DANGLING_REF`。
- **派生视图**（`generate-views`，每个都带 `derived=true` + acir_id + `<!-- DERIVED … DO NOT EDIT -->` banner）：
  `module_tree.md` / `port_tables.md` / `system_graph.md` / `interface_skeleton/<rtl>.sv` / `sva_templates/<M>.sva`。
- **drift/staleness 守卫**（`validate`）：视图记录的 acir_id ≠ 索引 acir_id → 视图 stale；契约字节在 build 后变 →
  source digest-drift。both fail-closed。
- **YAML/JSON 双源，JSON 投影权威**：`.yaml` 是声明路径，`_load_doc` 优先读 sibling `.json` 投影（mirror
  `architecture_authority.py`）；无投影时才需 PyYAML。

ACIR 是 §四（RTL）契约 worker 的上游机器权威：RTL contract worker 读的模块树/端口表/接口骨架就是 ACIR 的派生视图。

### 3A.5 candidate 模型与证据分级

`architecture_candidate_id`（`ARCH-C####`，integrator seal，immutable）折入身份向量：`acir_id` +
`authority_set_id` + 各 contract source-set digest。任何 stage report 必须携带同一组身份（`input_ids`）；
release 只接受全一致的 fan-in（identity mismatch = fail-closed blocker）。release 身份为 `ARCH-R####`。

`evidence_grade` 阶梯（**6 rung，MIN 聚合，绝不 LLM 提升**）：

```
inventory-only < parsed-structural < cross-authority-consistent
             < model-executed < mutation-demonstrated < independently-reviewed
```

fan-in 的 evidence 地板是 `parsed-structural`；static 门在变异套件抓全所有 runnable family 时才把等级抬到
`mutation-demonstrated`。overall = 各必需 stage 的 **MIN**——任一 stage 的 `tool_error/partial/unknown`
绝不聚合为 pass。

### 3A.6 静态门 + 变异套件（AC-Gn，§9；逆向发现分母）

`bba-arch-static` 跑 3 个确定性检查脚本 + 1 个聚合门 + 1 个变异 runner，全部读 ACIR 契约包（不是手写清单）：

| 脚本 | 检查 | 关键不变量 |
|------|------|------------|
| `architecture_graph_check.py` | AC-G5/G6 连接守恒（双向） | 每个非 optional/非 inout 端口需 driver/sink；悬空 endpoint = **CRITICAL**；`optional` 端口从分母豁免。守恒从**连接图 endpoint** 算，不是端口自报的 `connection_id` |
| `architecture_counter_check.py` | AC-G7 计数器 | `count[N:0]==THRESHOLD` 死守卫（当 `2^width<=threshold`）= **CRITICAL**——即真实 M13/M16 项目 bug；逆向发现分母 = safety_relevant 计数器；符号阈值 = 非 pass |
| `architecture_transaction_models.py` | AC-G6 事务 | request_response/bidirectional 需可解析 response_path；缺 error_behavior = MEDIUM；epoch-crossing 需 reset_epoch_behavior；response-of-a-response 环 = HIGH |
| `architecture_static_gate.py` | §9.2 总 PASS 谓词 | all pass AND **0C AND 0H**（`high<=2` 宽限**已废止**）AND 每个适用 check `reverse_coverage==pass` AND 无 unknown/partial/tool_error AND candidate 身份一致 AND 变异 family 全抓 |
| `architecture_mutation_runner.py` | gate 自检（变异测试） | 7 变异跨 5 runnable family（Enumeration/Connectivity/Width/FSM/Transaction），每个注入缺陷到 scratch 契约副本 + 重跑目标 check + 断言翻成非 pass；含一个 **ghost-object**（孤儿模块不在任何连接）——只有逆向发现能抓到 |

变异 runner 报 `families_required(10)/covered(5)/pending(5)`（Authority/CDC/RAS/Traceability/Review，随对应
AC-Gn check 落地补齐）——诚实的"要求但尚不可跑"分母。设计原则源自 [[gpgpu_semantic_contract_gate]] 的血泪教训：
**永远对门做负向变异测试**（C3G 的 11-check 门漏了 7 个真实回归，因为它从不打开 module-port 层）。

**逆向发现分母（§3.1/§4.4）**：每条 `check_evidence` 带 `population_definition / population_discovered /
population_checked / population_exempted / reverse_coverage(pass|fail|not_applicable)`；`reverse_coverage=pass`
当且仅当 `checked+exempted >= discovered`；逆向覆盖 fail 自动升 ≥HIGH。这是"门只校验清单内对象、却不证明清单
穷尽"这一类隐藏同类缺陷的机器防线。

### 3A.7 manifest 驱动的独立评审 + 确定性 fan-in（§10, §11）

- **review-input manifest**（`architecture_review_manifest.py build`）：integrator seal 后投影 sealed candidate +
  ACIR 索引 → `reports/architecture_review_input_manifest.json`——每个 sealed 文件带 `sha256/type/classification`
  （authored|generated|legacy|tombstone），`expected_object_counts` 来自 ACIR sections（= 逆向发现分母），
  确定性 `manifest_id`。
- **coverage-check**：coordinator 拿 reviewer 的 report 对 manifest 核——**truncation / 无 reverse-discovery /
  candidate-mismatch 全 fail**。把 `bba-arch-review` 的 NO_TRUNCATION + REVIEW_THE_DENOMINATOR + DECLARE_UNREAD
  从口号变成机器强制。
- **确定性 fan-in**（`validate_architecture_fanin.py`，**11 检查** over 7 gating stage：contract/prd/system/
  module/integration/static/review）：`all_stages_present` / `all_stages_passed_no_tool_error` /
  `candidate_id_agreement` / `input_set_agreement`(acir_id+authority_set_id) / **`zero_critical_zero_high`** /
  `reverse_coverage_present` / `no_unreproduced_high_plus`（每个 HIGH+ 有 reproduction 或 status=downgraded+
  downgrade_reason）/ `review_coverage_declared` / `no_blocking_review_finding` / `every_obligation_owned`
  (owner_stage+blocking_stage) / `evidence_grade_floor_met`(MIN ≥ parsed-structural)。exit 0 iff valid。

### 3A.8 确定性 release + exact-byte 提升 + handoff 绑定（§5.9, §7.4）

`bba-arch-release` 是独立 release **审计者** + `ready-for-rtl` **唯一开启者**，全走脚本，绝不手抄 verdict：

```
validate_architecture_fanin(valid=true) → assemble_architecture_release → promote_architecture_candidate(exact-byte)
  → bb-gate domain=architecture → /bb-capture-lesson → [用户授权 gate] → bb-create-issue --label ready-for-rtl
```

- **`assemble_architecture_release.py`** → 确定性 `architecture_release_report.json`：重跑 fan-in、滚合 7 stage
  report、MIN evidence-grade（绝不平均/LLM 提升）、重算 candidate 完整性、投影 promotion 输出。另暴露
  **`--validate-stage <report>`**（有专用 schema 的 static/review/release 用专用，否则用 envelope 投影）作为
  stage-artifact-check hook 的委托目标。
- **`promote_architecture_candidate.py`** → sealed candidate **exact-byte** 提升到 canonical compat 路径
  （`PRD.md` / `arch_spec/` / `mas/`）；typed 拒绝 `FANIN_INVALID` / `CANDIDATE_TAMPERED` /
  `NO_CANONICAL_OUTPUTS`。**这是这些路径的唯一写者**——契约激活后连 coordinator 都不能碰。
- **handoff if/then 绑定**：`architecture_release_report.schema.json` 强制 `handoff.opened:true ⟹` 必带
  `architecture_release_id + architecture_candidate_id + mas_set_id + mas_sha256`——handoff 不带完整重推导 key
  就无法标记 opened。`ready-for-rtl` 因此把架构 release 身份 + mas 内容 hash 绑给下游 RTL，形成跨阶段身份链第一环。

### 3A.9 write 边界（三层强制）与 legacy 共存

8 个 worker 的工具面本身就是第一层写边界：

| worker | 工具面 | 写权限 |
|--------|--------|--------|
| `bba-arch-contract` | Read/Grep/Glob/Bash | **只读**（no Write/Edit） |
| `bba-arch-prd` / `system` / `module` | +Write/Edit | 各自 package 的 `allowed_write_paths`（disjoint） |
| `bba-arch-integrator` | +Write/Edit/Bash | 独占聚合产物（authority registry/模块树/连接图/ACIR/mas.json）+ seal candidate |
| `bba-arch-static` | Read/Grep/Glob/Bash | **只读** |
| `bba-arch-review` | Read/Grep/Glob | **纯只读，连 Bash 都无**（纯评价者） |
| `bba-arch-release` | +Bash/Write/Skill/Task* | release 脚本 + `bb-*` skill；canonical 路径只经 promote 脚本 |

第二层是 **hook + write-scope 授权**（§九，6 个 `bb-hook-architect-*`）；第三层是 **candidate digest 校验**
（tampered 拒绝）。write-scope 由 `architecture_workgraph.py check-write` 判类：`LEGACY_FLOW`（state 文件不存在 →
可写）/ `COMPAT_PATH`（PRD.md/arch_spec/mas → 仅 release 提升，拒）/ `SCRIPT_OWNED`（flow_state/journal/
work_packages/candidates/releases/authority_registry → 拒）/ `WORKER_AREA`（contracts/generated/reports/evidence
→ 允）/ `PACKAGE_GRANT`（声明的 allowed_write_paths → 允）/ `UNGRANTED`（拒）。

**shadow-mode 与 legacy 共存**：write-scope 契约**休眠**直到 `designs/<d>/architecture/architecture_flow_state.json`
存在（coordinator Step 2 的 `architecture_state.py init` 才写它）。此前 legacy `bb-prd`/`bb-arch`/`bb-mas` 技能
仍自由写 PRD.md/arch_spec/mas（现存 gpgpu_chiplets 等设计不受影响）；coordinator 一 init，契约立即对该设计生效。
与 RTL 的 "no manifest → allow" 同构，是渐进 cutover 的关键。

### 3A.10 全子系统审计结论（2026-07-14，重塑后加固）

H0→H6 落地后对整个 bba-architect 子系统做了一次逐文件 read-audit（1 coordinator + 8 worker + 20 脚本 + 6 hook + 17 schema + lib/common.sh）。结论：子系统结构紧凑，无冗余文件/配置可删；发现并修复 **2 个真实正确性缺陷**（两者原 fixture 都"通过"却未覆盖到）：

| # | 缺陷 | 影响 | 修复 |
|---|------|------|------|
| 1 | `architecture_workgraph.py` 硬编码 `PYTHON = "/home/s8/Babel/.venv/bin/python"` | 违反 CLAUDE.md「所有 harness Python 走已解析解释器」规则、不可移植；venv 路径一旦不同，best-effort 的 event-journal 子进程静默 no-op；且与同层 `promote_architecture_candidate.py`（用 `sys.executable`）不一致 | 改为 `PYTHON = sys.executable` |
| 2 | `architecture_event_journal.py rebuild_state_snapshot()` 的 `design_iter = 0` 从不更新 | 崩溃后从 journal 重建的 flow 永远报告 `design_iteration_count=0`，静默重置迭代预算（上限 3） | journal 无专用迭代事件，故用每次重集成发出的 `CANDIDATE_INTEGRATED` 重建为 `max(0, #CANDIDATE_INTEGRATED − 1)`（迭代 0 = 首个集成候选，与 `architecture_state.bump_design_iteration` 对齐）；H1 新增 2 个 `test_recovery` guard 钉死 |

**评估后判定「不改」（非缺陷）**：`architecture_review_manifest.py` / `architecture_check_common.py` 引用私有 `acir._*`（文档明确有意——ACIR 是契约包发现+解析唯一真源，重复实现 loader 更糟，同 package sys.path[0] 解析）；`assemble_architecture_release.py` 的 `outputs` 零哈希 fallback 仅在 release 已失败（`promoted` 空）时触发，是死路径；编辑器 strict-mode pyright 提示（`pkgs_by_id` 的 `Optional[str]` 键、jsonschema stub-only `reportMissingModuleSource`）在 harness 配置模式下不触发（0/0/0）。

**验证**：架构 fixture **284/284**（H0 8 / H1 **27** / H2 76 / H3 54 / H4 40 / H5 45 / H6 34）；`lint_harness.py --check` OVERALL clean；pyright 两改动脚本 0/0/0；surface-integrity 审计 0 fail / 0 warn。

---

## 四·A、RTL 阶段（Stage-0 reshaped：1 coordinator + 6 worker）使用分析

`bba-guru-rtl` 与 `bba-architect` 是已构建出 **nested worker** 的两个阶段。旧单体（coordinator 自己用 `bb-rtl-coder` 写 RTL、自己读 lint 日志判 `lint_clean`、自己手写 `rtl_artifact.json`）已退役；代码生成、集成、工具执行、语义评价、release 分到 6 类 worker，coordinator 只剩 control plane。

### 4A.1 拓扑与状态机

```
[bba-architect] ─ready-for-rtl─► [bba-guru-rtl coordinator]
        │
        ├─(3) bba-rtl-contract        自由文本 → 可执行契约（ownership/source-set/profile/work-DAG/retrieval）
        ├─(5) bba-rtl-implementer ×N  单 work package 内实现/修复（disjoint write-set，可并发）
        ├─(6) bba-rtl-integrator      串行：top + file_list.f + source manifest 唯一写者；seal rtl_candidate_id
        ├─(7) bba-rtl-static          只读证据：slang → Xcelium compile+elab → Jasper Superlint → CDC/reset inventory
        ├─(8) bba-rtl-review          只读语义评价：MAS 对齐/接口/CDC intent/deadlock/参数/安全/DFT/frozen 边界/CBB provenance
        └─(10) bba-rtl-release        fan-in + exact-byte promotion + lesson + ready-for-verification

状态机：NEW → PREFLIGHTED → CONTRACT_FROZEN → IMPLEMENTING → IMPLEMENTED
        → INTEGRATED → STATIC_EVALUATED → REVIEWED → RELEASE_CANDIDATE → RELEASED → HANDED_OFF
```

任何 source/input/profile 变更 → `rtl_state.py invalidate` 使依赖的下游 stage `STALE`，绝不保留旧 clean verdict。design fix（budget 3）与 tool/parser/env retry 用**独立**计数器，从不 blind same-input 重放。

### 4A.2 MAS → RTL 输入衔接（本轮重点强化）

RTL 阶段与上游 MAS 的绑定围绕一条**内容寻址身份链** `mas_set_id` = `"mas-" + sha256(mas.json)[:24]`，由 `rtl_preflight.py` 在 preflight 计算，折进 `rtl_candidate.py` 的 candidate digest，由 `validate_rtl_fanin.py` 在 release 前校验各 stage report 一致，最后由 `assemble_rtl_report.py` 打进 `rtl_artifact.json`。**两套独立 freshness 机制**（有意为之）：coordinator 的漂移检查 `verify_mas_outputs.py`（raw-sha256 每个 `outputs[]`，**跳过自引用条目**，因 mas.json 自身用 Nix 空字段约定）；与整文件 `mas_set_id`。

MAS 的实际 schema（`mas.schema.json` required）：`design_name / top_module / modules / clock_domains / io_timing / io_ring / cdc_waivers / outputs / inputs`。RTL 侧据此消费的关键字段：

| MAS 字段 | RTL 侧消费者 | 说明 |
|----------|-------------|------|
| `outputs[].sha256` / `inputs[].sha256` | `verify_mas_outputs.py`（drift）+ preflight | 真正的 producer→consumer freshness 向量（gpgpu: 131 outputs / 69 inputs，真 hash） |
| `modules[]`（`name`/`interface`/`reuse`） | `bba-rtl-contract` + `rtl_workgraph.py` | 模块清单**就是**模块树（无 `module_tree` 字段）；contract worker 按功能责任聚类成 functional unit |
| `clock_domains[]` | `rtl_preflight.py clock-reset` | 确定性投影为 contract 的 `clock_reset_domains[]`（见下） |
| `io_timing.asynchronous_clock_groups[]` | 同上 | 异步分组来源；未列出的时钟各自成组（同频不假设同步） |
| `modules[].cbb` / `cbb/rtl/**` | `bba-rtl-contract` retrieval manifest | CBB 精确绑定（路径/版本/参数/接口），禁止凭 wiki 名重新实现 |
| `cdc_waivers[]` | `bba-rtl-review`（intent） | RTL 只做 CDC intent/structure；formal CDC/RDC signoff 归 synthesis |

**本轮修复的 4 个绑定 gap（2026-07-12，30 项 test 固化；见下方 round-2 → 35 项）**：

1. **Gap B（功能性，最重要）** — `rtl_workgraph.build` 原按 `module.path` + `depends_on` 分区，但真实 MAS `modules[]` 只有 `name`/`interface`/`reuse`（gpgpu 18/18 如此）。结果所有模块**静默塌缩成 1 个 package**，并发 implementer fan-out 无从分区。修复：新增 `--assignment` seam——`bba-rtl-contract` 把自判的 module→unit 映射写成 `workgraph_assignment.json`（`{"assignments":{"<mod>":{"set_id","depends_on"}}}`）喂给 builder；并在 `index.json` 加 `degraded`/`degradation_reason`/`assignment_used` 标志，1-package 塌缩变**响亮失败**（contract worker 视为 `BLOCKED_INPUT`），不再静默。
2. **Gap D（健壮性）** — MAS 时钟/复位有两种形态：gpgpu 把 `reset` 内联在 `clock_domains[]`；chiplet_example 用位置平行的 `reset_domains`（`list[str]`）。原来只有 LLM 桥接。修复：`rtl_preflight.py extract_clock_reset_domains()` + `clock-reset` 子命令确定性投影两种形态，同频根默认各自 async group（不假设同步），按 `_n`/`_b` 后缀推断 active-low 极性，长度不匹配的位置列表安全忽略。
3. **Gap A（文档）** — agent 文档要求读 `mas.json module_tree`（不存在的字段）→ 更正为 `modules[]`（`bba-rtl-contract.md` / `bba-rtl-integrator.md`）。
4. **Gap C（文档）** — 脚本读写 `designs/<name>/rtl/capability_manifest.json`，三处文档误称 `rtl_capability_manifest.json` → 对齐脚本名。

`mas_set_id` 身份链本身此前已健全，未改动。

**Round-2 seam-wiring 修复（2026-07-14，+5 项 test → 35）** — 上面的 Gap-B seam 声明了但没接全：
1. **D1 duplicate-build（功能性）** — coordinator Step 4 曾**不带 `--assignment` 重跑** `rtl_workgraph.py build`，把 contract worker 已正确 fan-out 的图覆盖成 degraded 的 1-package 图。修复：coordinator 不再重建——改为读 `work_packages/index.json`，`degraded==true` 即 fail-close。work-DAG 只由 `bba-rtl-contract` 构建一次。
2. **D31 out-dir 错位（潜伏）** — contract 曾传 `--out-dir designs/<name>/rtl`，但 lease/complete 子命令默认 `designs/<name>/rtl/work_packages/` → `complete()` 找不到 package 文件。修复：去掉 override，两端都用脚本默认 `work_packages/`。
3. **D6 幽灵 runner** — contract 文档称 `workgraph_assignment.json` 由"approved runner 而非 hand-JSON"生成，但该 runner 不存在（聚类本就是 LLM judgment）。修复：新增 `rtl_workgraph_assignment.schema.json` + `validate-assignment` 子命令（schema + 每个 set_id ∈ 可写 manifest set + 每个 module/dep 是真实 MAS 模块 + 无自环，fail-closed）。judgment 仍归 worker，**artifact 现在被机检**。
4. **D12/D22 其它** — `bba-rtl-static.md` FROZEN 策略从硬编码 `designs/gpgpu_chiplets/` 泛化为 `designs/<name>/`；`bb-hook-rtl-fanin-check.sh` 现传 `--profile-json` 使 handoff 门按设计真实 `release_claim` floor 判定，而非恒定 structural-lint。

教训：一个 "seam" 只有在**整条调用链都用它**时才算闭合——contract 用 `--assignment` build，coordinator 就绝不能不带它重建，喂 seam 的 artifact 还得有自己的 fail-closed 校验器，否则 seam 只是摆设。

### 4A.3 coordinator 工作流（Step 1–10）

```
Step 1  entry gate + preflight：bb-list-issues --label ready-for-rtl → MAS drift（verify_mas_outputs.py）
        → probe_rtl_capabilities.py（5 工具：jaspergold/xrun/slang/iverilog/verilator）→ rtl_preflight.py run
Step 2  init state + hash-chained journal（rtl_state.py init / rtl_event_journal.py append）
Step 3  spawn bba-rtl-contract → CONTRACT_FROZEN（ownership 唯一 + write-set disjoint + frozen digest 完整）
Step 4  读 contract worker 已建的 work-DAG（work_packages/index.json；degraded==true 即 fail-close，不重建）+ validate_rtl_profile.py 每个 profile
Step 5  dispatch implementers（并发 disjoint package；rtl_workgraph.py lease/heartbeat/complete）
Step 6  spawn 单个 bba-rtl-integrator（串行）→ rtl_source_manifest.py build + file_list.f + rtl_candidate.py seal
Step 7  spawn bba-rtl-static（唯一 Bash = rtl_job_runner.py）→ 打分 typed rtl_static_report.json
Step 8  spawn bba-rtl-review（只读，无 Bash）→ 结构化 findings（file/line/requirement_id/blocking）
Step 9  route findings 回 owner_package + bounded retry（design budget 3 / tool retry 独立计数）
Step 10 spawn bba-rtl-release → validate_rtl_fanin → assemble_rtl_report → promote_rtl_candidate → bb-gate domain=rtl → lessons → ready-for-verification
```

### 4A.4 candidate 模型与证据分级

`rtl_candidate_id`（`RTL-C####`，integrator seal，immutable）折入身份向量：`mas_set_id` + `frozen_source_set_id` + `generated_source_set_id` + `authorized_dram_source_set_id` + `cbb_source_set_id` + `compile_profile_id` + `lint_profile_id` + `ownership_manifest_id`。任何 evaluator report 必须携带同一组身份；release 只接受全一致的 fan-in。

`evidence_grade` 阶梯（MIN 聚合）：`regex-advisory < syntax-style < compile-elaborated < superlint-structural < superlint-formal`。`lint_clean` 是 `assemble_rtl_report.py` 的**派生**字段（compile_elab==pass AND 必需 superlint profile==pass AND 0 blocking finding AND 无 tool_error/partial/unknown），LLM 不得直接置位。

profile 轴（`rtl_profile.schema.json`）：`syntax_style / compile_elab / superlint / cdc_intent / release_claim`；跨轴一致性由 `validate_rtl_profile.py` 强制（如 `release_claim=formal-lint` 要求 `superlint=formal`）。

### 4A.5 source ownership（gpgpu_chiplets 冻结边界）

| source set | 路径 | 权限 |
|------------|------|------|
| frozen GPGPU core | `rtl/gpgpu/**`（Ventus core, top=`GPU`） | read-only + exact digest |
| authorized DRAM | `rtl/dram/**`（`MEME1G_4H = 4×256 MiB`, 3D stack + TSV） | 可写但受 capacity/interface/stack contract 硬约束 |
| generated integration | 派生的 `rtl/<unit>/**`（control/fabric/HIPI/DFT/top） | scoped-write（各 work package 唯一 owner） |
| reused CBB | `cbb/rtl/**` | read-only reuse（精确文件/参数绑定） |

frozen-core 必须改 → `escalate-user`，绝不静默解冻。release 重算 frozen digest；不匹配硬失败，不降级为 warning。

---

## 四·B、验证阶段（Stage-0 reshaped：1 coordinator + 7 worker）使用分析

`bba-guru-verification` 是继 architecture / RTL 之后**第三个已建 nested worker** 的阶段（1+7 拓扑）。旧单体（一个 agent 自写 TB、自跑仿真、自解析日志、自签一份手写 `test_report.json`）已退役；取而代之是一条**确定性证据脊柱**（`.claude/scripts/verification/*.py`，18 个脚本），每个 stage 写出不可变、schema 校验的 `verif_<stage>_report.json`，canonical release 由脚本装配、由独立 release worker 复算审计。coordinator 只剩 **control plane**（state/events/spawn/fan-in/retry/escalation），`model: sonnet`、**无 Write/Edit tool**——从不产证据、从不下判决。

### 4B.1 拓扑与状态机

```
[bba-guru-rtl] ─ready-for-verification─► [bba-guru-verification coordinator]（无 Write/Edit）
        │
        ├─(3) bba-verif-contract      验什么/什么 profile/何时闭合 → 编译 plan + requirement/metric map + work packages
        ├─(4) bba-verif-env           THIS server 现在真能跑什么 → capability manifest + 每后端 smoke 证据
        ├─(5) bba-verif-test-author ×N  唯一 fan-out：单 disjoint package 的 TB/SVA/scoreboard/coverage 源（可并发）
        ├─(6) bba-verif-regression    dynamic job 真跑真过否 → scheduler→job_runner→parse，job_result + failure_clusters
        ├─(7) bba-verif-formal        must-prove 属性真实状态 → 全 10 态 per-property（proven 才算证）
        ├─(8) bba-verif-coverage      覆盖率完整/可比/可追溯否 → metric ledger + holes + requirement closure
        └─(9) bba-verif-release       一个 candidate 是否满足提升契约 → 复算审计 + 确定性 release + handoff

状态机（scripts 强制，非记忆）：
NEW → PREFLIGHTED → CONTRACT_COMPILED → ENV_QUALIFIED → AUTHORING_READY
    → DYNAMIC_COMPLETE → FORMAL_COMPLETE → COVERAGE_REVIEWED → RELEASE_AUDITED → ACCEPTED
```

任一 stage 亦可合法转入 `BLOCKED_INPUT | BLOCKED_TOOL | FAILED_TECHNICAL | FAILED_INFRA | PARTIAL | CANCELLED | SUPERSEDED`。从任何非「terminal-pass」态直接跳 `ACCEPTED` 被 `fanin.py` 硬阻。**只有 coordinator 能 spawn**，无 worker 派生子 agent（depth-1）；`bba-verif-test-author` 是唯一 fan-out 点（一 package 一实例，write-set disjoint）。每个 worker 只收其 stage 所需的 typed 输入路径——从不喂整个 wiki、不喂完整 frozen core、不喂全部历史。

### 4B.2 七个 worker 的核心职责与禁区

| Worker | 核心问题 | 主要产物 | 禁区 |
|--------|---------|---------|------|
| `bba-verif-contract` | 验什么、什么 profile、何时闭合 | `verification_plan.json`(+`.md`) / `requirement_verification_map.json` / `verification_work_packages.json` / `contract_diagnostics.json`（经 `compile_plan.py`，从不手写 JSON） | 写 TB / 跑 EDA / promote |
| `bba-verif-env` | THIS server 现在真能可靠跑什么 | 精炼后的 `verification_capability_manifest.json` + 每后端 smoke 信封 | 拿产品声明当探针结果 |
| `bba-verif-test-author` | 一个 package 如何被激励 + 检查 | scoped TB/SVA/scoreboard/coverage 源 patch + `test_package_manifest.json` + 自测 | 改 frozen RTL / 签覆盖率闭合 |
| `bba-verif-regression` | dynamic job 真跑真过否 | `regression_manifest.json` / per-job `job_result.json` / logs / cov-db refs / `failure_clusters.json` / `dynamic_fanin.json` | 捏造 verdict / 改 RTL/TB |
| `bba-verif-formal` | must-prove 属性真实状态 | 渲染 Tcl + per-property 结果 + 反例 + 假设/约束清单 + `formal_fanin.json`（经 `parse_jasper.py`） | 把 not-run/unknown 当 proven |
| `bba-verif-coverage` | 覆盖率完整/可比/可追溯否 | `coverage_metric_ledger.json` / `coverage_holes.json` / `requirement_closure.json` / `coverage_closure_proposal.json` | 自批 waiver / 跨后端并分母 |
| `bba-verif-release` | 一个 candidate 是否满足提升契约 | `release_decision.json` + canonical report + handoff | 写激励 / 改输入 / 忽略 stale 证据 |

`bba-verif-release` 是唯一带 `Write/Skill/TaskCreate` 的 worker（负责 exact-byte 装配与 handoff），其余 6 个是只读/scoped-write 评价者。

### 4B.3 coordinator 工作流（Step 1–9）

```
Step 1  entry gate + preflight：bb-list-issues --label ready-for-verification（提取 design + rtl_candidate_id；
        亦处理 verif-needs-fix resume）→ RTL drift 复算 sha256（stale 拒跑，raise rtl-needs-fix）
        → probe_capabilities.py 冻结 THIS server 能力（xrun/jaspergold/verilator/iverilog/imc + realpath+version+smoke）
        → 选 verification_profile（默认 system-gpgpu-no-uvm；legacy-strict 仅按需）——profile 是全程唯一阈值权威
Step 2  init state + hash-chained journal（state.py --init / event.py --kind …；resume 靠 event.py --replay --rebuild）
Step 3  spawn bba-verif-contract → CONTRACT_COMPILED（每 in-scope requirement 有映射；threshold 冲突→BLOCKED_INPUT，coordinator 不选数）
Step 4  spawn bba-verif-env → ENV_QUALIFIED（每 profile-必需后端 qualified 或 profile 明确允许 documented fallback，如 IMC 缺时 Verilator-primary）
Step 5  fan-out：每 work package 一个 bba-verif-test-author（只喂该 package 切片）→ AUTHORING_READY
        （每 package 门：manifest schema-valid / checker 发机器可读 verdict marker 非 $display / 每 test 有限 timeout+稳定 id / bin 可枚举 / 不改 frozen RTL）
Step 6  spawn bba-verif-regression → DYNAMIC_COMPLETE（missing field/timeout/signal/fatal/unknown/candidate mismatch 皆非 pass；按 cluster 路由 RTL vs TB）
Step 7  spawn bba-verif-formal → FORMAL_COMPLETE（must_prove 只被 proven 满足；bare proven_count 无分母被拒；falsified→rtl-needs-fix）
Step 8  spawn bba-verif-coverage → COVERAGE_REVIEWED（每 metric 带 numerator/denominator/backend/scope/db-digest，非裸 %；unknown 停在 null 不是 0/100）
Step 9  spawn bba-verif-release → RELEASE_AUDITED → ACCEPTED：
        release worker 复算（不信任）→ fanin.py（valid=true）→ assemble_release.py（确定性 rollup + test_report.json 兼容视图）
        → promote_release.py（exact-byte）→ bb-gate domain=verif（PASS）→ /bb-capture-lesson → bb-create-issue ready-for-synth
```

### 4B.4 candidate 模型（两级内容寻址身份）

`candidate.py` 建**两级不可变身份**，任何 `ready-for-synth` 声明只绑定到一个输入集：

```
rtl_candidate_id (RTL-C####)  = digest(规范化 RTL source manifest + include dirs + defines + params
                                        + generated-source manifests + arch-freeze/ADR ids)
verif_candidate_id (VER-C####) = digest(rtl_candidate_id + verification_profile + 编译 plan digest
                                        + TB/formal source manifests + tool capability manifest digest
                                        + exclusion/waiver ledger 快照 digest)
```

任何 source/define/param/property/checker/coverage-model/profile/已批 waiver 变更 ⇒ 新 `verif_candidate_id`（§8.3）。相同输入的重跑得新 `run_tag` 但**绝不**原地覆盖。`seal` 写不可变 manifest 目录；`verify` 复 hash 记录输入，不匹配即 `CANDIDATE_TAMPERED`。`bb-gate domain=verif` 要求 candidate 身份必带 `verif_candidate_id` + `rtl_candidate_id` 两者。

### 4B.5 profile 权威与工具链现实（system-gpgpu-no-uvm）

profile 是全程**唯一**阈值/方法权威（`verification_profile.schema.json`）；解决计划文档里 100/95/90 vs 90/85/80 vs 90/80/70 的三方冲突（§5.10）。没有 parser/template/command 可内嵌这些数——都读 profile 文件。

| 维度 | `system-gpgpu-no-uvm`（active，gpgpu_chiplets） | `legacy-strict` |
|------|-----------------------------------------------|-----------------|
| methodology | `directed_sva_scoreboard_no_uvm`（ADR-009 冻结 directed+scoreboard+SVA+Jasper，非 UVM） | 严格全量 |
| primary dynamic backend | **Verilator 5.050**（license-free，真 line/branch/toggle） | — |
| secondary dynamic backend | Xcelium cov_work（IMC 不在 PATH → 降为次选） | — |
| coverage 目标（frozen-core-EXCLUDED 分母） | line **90** / branch **80** / toggle **70** | 100 / 95 / 90（+functional 100） |
| formal | `required:true`；6 组 must-prove（R-AXI-CHANNEL / R-CTRL-INGRESS / R-CMD-ATOMIC / R-HIPI-REPLAY / R-SRC-ID-REMAP / R-EXACTLY-ONCE），per-property status=proven 才算 | must-prove |
| coverage scope | 分母排除 `EXC-FROZEN-GPGPU-CORE`（每 exclusion id 须回溯 coverage-and-waiver-policy） | — |
| waiver | 仅外部 ledger（`waiver_validator.py`）；`self_authorization_forbidden:true`——report boolean 永不授权 bypass | 同 |

**IMC-free 真覆盖率路径**：server 现实（2026-07-12）覆盖计划——IMC 不在 PATH，故 Verilator + `verilator_coverage` 是 PRIMARY license-free 后端，产出**真实测量**的 line/branch/toggle 进 `test_report.json`；xrun+IMC 在装好时仍是主路径。**一 metric 一 backend，绝不跨后端并分母**；unknown 停在 `null` 从不填 0/100；formal 的 `proven` 与 bounded/vacuous/unreachable 严格区分；requirement closure 是 8 态单调模型。DRAM macro 是 `MEM1G_4H`（计划文档 §16/§21 的 `MEME1G_4H` 是笔误，ADR-004 权威）。

### 4B.6 迭代 / 失败路由（§19；只加相关计数器）

- `RTL_FUNCTIONAL_BUG`（checker fail 可复现、RTL driver 有错）→ `rtl-needs-fix` 带最小失败波形/seed；不拿 TB-timing 搪塞（见 memory `dont-dismiss-failing-assertions-as-tb-timing`）。
- `TB_MODEL_BUG` / `PROPERTY_BUG` → 只重 spawn 该 package 的 `bba-verif-test-author`。
- `ARCH_GAP`（真不可达 bin / 缺 spec）→ `arch-needs-fix`；不 waive。
- `TOOL_ENV` / `LICENSE` / `TIMEOUT` → env blocker；不改 RTL/TB；不 blind same-input 重放。
- `PARSER` → parser-only retry（不重跑 EDA）。
- 覆盖率低于目标且无外部 waiver → 保持 blocked；自签 waiver 被拒。

`design_iteration_limit` 与 per-package author retry 受 profile 约束；tool/parser/setup retry 用独立计数器。**PIPELINE_GATE 阈值必须等于 synthesis COVERAGE_GATE**（两者都从 profile 派生，§18.3）——synthesis 在 release worker 签出绑定到精确 `rtl_candidate_id` 的 accepted `verification_release_report.json` 前不启动。

### 4B.7 write 边界与 5 个强制 hook

coordinator 直接写零文件；worker 只经 approved writer/runner 脚本写自己的 `runs/<run_tag>/<stage>/*`。5 个 verif hook（settings.json 已接线）：

| Hook | 事件 | 作用 |
|------|------|------|
| `bb-hook-verif-bash-runner-policy` | PreToolUse/Bash | **有意窄**：只挡「未经脊柱 runner 的裸 EDA 二进制」（`xrun`/`jaspergold`/`jg`/`verilator`/`iverilog`/`vvp`，词边界锚定，不误伤 `verilator_coverage`、含 `xrun` 的路径名、python 脚本）；已走 `scheduler.py`/`job_runner.py`/`probe_capabilities.py` 直接放行 |
| `bb-hook-verif-stage-artifact-check` | PreToolUse/Write\|Edit | `verif_<stage>_report.json` 写入时 schema 硬校验（envelope allOf + stage 特定） |
| `bb-hook-verif-write-scope` | PreToolUse/Write\|Edit | 校验 worker 只写自己 stage 的 run-local 路径 |
| `bb-hook-verif-promotion-check` | PreToolUse/Write\|Edit | canonical `verification_release_report.json` / `test_report.json` 提升前的 fan-in/candidate 绑定门 |
| `bb-hook-verif-agent-allowlist` | PreToolUse/Agent | 只允许 spawn `bba-verif-*`（spawn-target scoping；非本家 target pass-through） |

`bb-hook-verif-bash-runner-policy` 复用 `bb-hook-rtl-bash-runner-policy` 的模式，与 `bb-hook-verif-write-scope` 互补（前者管 Bash 启的 EDA，后者管 Write/Edit 的产物），因为 Bash 可绕过 Write/Edit。

---

## 四、综合阶段（Stage-0 reshaped）使用分析

`bba-guru-synthesis` 以**单一前台 owner** 驱动：

```
preflight(synth_preflight + validate_synth_profile)
  → flow-state init(synth_state + synth_event)
  → 约束(bb-create-sdc, 语义覆盖)
  → CDC+RDC 分离(bb-check-cdc, JasperGold)
  → Genus logic candidate(synth_candidate build-id → bb-invoke-genus --candidate-dir → seal-logic → derive-release)

**Genus 技能（candidate generator，核心）**：`bb-invoke-genus` 经 `render_genus_tcl.py --candidate-dir` 把所有 Genus 输出（`write_hdl`/`write_sdf`/`report_*`）写入 run-local candidate 目录，**绝不**覆盖 canonical `synth/netlist.v`（S0-03 P0）。strategy 只暴露**可证明**的 lever：`--vt-allowed`/`--vt-dont-use`（发 `set_db / dont_use`）、`--clock-gating`（preserve/approved_insert）、`--retiming`（**默认 disabled**，equivalence SEC capability 验证前不发；S0-05）。`parse_genus.py --time-unit 1ps --build-id --candidate-netlist-sha` 把 native ps slack 归一到 ns（`timing_unit_normalized`）+ 解析 native power report 指针（verdict 归 `bb-analyze-synth-power`）+ 透传 candidate 身份。license/timeout 归 `escalate-user`，**不消耗 design_iteration**。
  → DFT 审计(bb-audit-dft-readiness, architecture-readiness)
  → 等价(bb-invoke-conformal, --golden-file-list)
  → 综合期 STA(bb-invoke-tempus --engine innovus, setup+hold 分离)
  → 范围功耗(bb-analyze-synth-power, vectorless/activity-driven)
  → 确定性 release(synth_fanin → assemble_synth_report → promote_synth_candidate → bb-gate synth → lessons → ready-for-pd)
```

**candidate 模型**：`SYN-LC####`（logic，Genus 完成即 sealed，不可变）→ `SYN-RC####`（release，research DFT 下 bytes==logic）。canonical `synth/netlist.v` 仅由 `promote_synth_candidate.py` exact-byte 提升，tampered candidate 被拒。

**profile 轴**（`synthesis_profile.schema.json`）：functional / timing / power / low_power / dft / release_claim。research baseline = `research-functional / synth-tt-setup-hold / vectorless-estimate / clock-gating-only / architecture-readiness / ready-for-pd-research`。

**单位归一化**：ASAP7 NLDM 声明 `time_unit 1ps`；`parse_genus` 把 native ps slack 归一到 ns（`timing_unit_normalized`，未证实则 fail-closed）。

### 4.1 衔接契约（上/下游边界，2026-07-14 审核已验证）

综合阶段的两个衔接边界经字段级 + 字节级审核，均为**契约一致且哈希锚定**（非名字信任）：

**上游 `bba-guru-verification → synth`（字段契约一致）**：`assemble_release.py` 写出的
`test_report.json` 兼容视图精确 emit synth 入口门读取的字段 —— `coverage_targets`（profile
投影，**单一阈值权威**）、`formal_required`、`formal.{ran, must_prove_not_proven}`、
`functional_coverage`/`code_coverage`。两侧 coverage 权威措辞一致（verif `PROFILE_IS_AUTHORITY`
↔ synth `COVERAGE_GATE` profile-single-authority，同引 §18.3/§11.1），且 `must_prove_not_proven`
取自 formal fan-in 的真实值，synth 门可**独立复检**而非信任手设 flag。synth 入口 legacy 硬编码
floor（functional==100/line==100/branch>=95/toggle>=90）仅在 `coverage_targets` 缺失时兜底。

**下游 `synth → bba-guru-pd`（字节锚定）**：`assemble_synth_report.py` emit 的 `wns_ns` /
`lec_match` / `timing_unit_normalized` / `candidate.{netlist_sha256, release_candidate_id}` 与 PD
`PIPELINE_GATE` 读取字段名逐一匹配；PD `pd_candidate.py build-id` 对 `synth/netlist.v` **重算
sha**（`_sha(Path(netlist_path))`）而非读报告字段 —— 即使报告被篡改也无法伪造衔接。`test_synth_e2e_flow.py`
实证 PD 依赖的核心不变量：**canonical netlist 字节 == 已接受 RC 字节 == 原始 Genus candidate 字节**，
且 synth gate 通过。

**审核修复项（2026-07-14）**：`bb-invoke-genus/Gotcha/genus_pitfalls.md` 的 hierarchical 超时
fallback 曾悬挂到已删除的开源脚本 `run_parallel_synthesis.py` → 改为指向 Genus-native 分层综合。
其余核对项（CLI↔argparse 逐条对齐、`synthesis_check.py` thin-shim 非孤儿、synthesis 域 ruff `F,E9`
零 finding、fan-in 全 provenance 向量守卫）均健康。

---

## 五、物理设计阶段（Stage-0 reshaped）使用分析

`bba-guru-pd` 以**单一前台 owner** 驱动（以工具链现状为核心指导）：

```
preflight(probe_pd_capabilities + validate_pd_profile)
  → flow-state init(pd_flow_state + pd_event_journal)
  → floorplan candidate(bb-create-floorplan + bb-invoke-innovus --profile floorplan → pd_candidate seal-floorplan → PD-FC)
  → implementation candidate(bb-invoke-innovus --profile implementation --restore-design <PD-FC.enc> → pd_candidate seal-physical → PD-PC, immutable physical_revision)
  → extraction(bb-invoke-quantus, shared parasitic set; typ03 去重)
  → Innovus 集成 setup/hold(bb-invoke-tempus --engine innovus --mode post_pd, SS/TT/FF)
  → rail 功耗(bb-invoke-voltus, static/dynamic)
  → in-design physverify(bb-invoke-physverify --deck innovus)
  → Conformal post-route LEC(bb-invoke-conformal)
  → 确定性 release(validate_pd_fanin → aggregate_pd_report → promote_pd_release(exact-byte) → pd_candidate derive-release → bb-gate pd → lessons → signoff)
```

**candidate 模型**：`PD-FC####`（floorplan checkpoint）→ `PD-PC####`（physical checkpoint = immutable `physical_revision`）→ `PD-R####`（release GDS，content-addressed）。所有 closure worker 消费**同一个** PD-PC checkpoint sha。

**profile 轴**（`pd_profile.schema.json`）：physical / timing / power / physverify / lec / release_claim。research baseline = `research-floorplan / post-route-innovus-setup-hold / rail-static / in-design-innovus / conformal-post-route / research-gdsii`。

**Innovus profile（bb-invoke-innovus）**：`floorplan` / `implementation` / `implementation_eco` / `extract` / `physverify` / `release_candidate` / `legacy_full`（默认，字节兼容旧流程）。parser 是 **action-aware**（P0 修复：floorplan/extract/physverify 无 GDS 也 valid）。

---

## 六、确定性脚本参考（`.claude/scripts/`）

### 6.A 架构（architecture_*，17 个 + 3 个 release 脚本）
| 脚本 | 作用 |
|------|------|
| `architecture_preflight.py` | idea 新鲜度 + 下游就位门；fail-closed BLOCKED_INPUT（不猜 KPI） |
| `architecture_state.py` | atomic flow-state FSM（init/set-stage/set-status/invalidate/change-impact/bump-iteration/record-tool-retry/attach-report/**record-user-gate**）；写 flow_state 即激活 write-scope 契约 |
| `architecture_event_journal.py` | hash-chained append-only journal + verify/rebuild（崩溃后从 journal 重建，不靠 transcript） |
| `architecture_workgraph.py` | PRD/ARCH/MAS work-DAG（build/check/frontier/status/set-status/lease/complete/release/**check-write**）；check-write 是 write-scope 授权权威 |
| `architecture_authority.py` | authority registry（build/show/check/check-drift）；一 fact-class 一 owner，drift 检测 |
| `architecture_candidate.py` | seal 不可变 `ARCH-C####`（seal/show/verify-integrity）；digest 折入 acir_id+authority_set_id；tamper 检测 |
| `architecture_contract_ir.py` | **ACIR 唯一写者**（build/generate-views/validate/show）；内容寻址 acir_id + fail-closed 引用解析 + 派生视图 + drift 守卫 |
| `architecture_check_common.py` | 静态检查共享 loader + `make_check_record()`（DERIVE status/severity/reverse_coverage，从不外部传入） |
| `architecture_graph_check.py` | AC-G5/G6 连接守恒（双向；悬空 endpoint=CRITICAL） |
| `architecture_counter_check.py` | AC-G7 计数器死守卫（`count[N:0]==THRESHOLD` 且 2^width<=threshold = CRITICAL） |
| `architecture_transaction_models.py` | AC-G6 事务参考模型（response_path 可解析 / epoch-crossing / 响应环） |
| `architecture_static_gate.py` | §9.2 总 PASS 谓词聚合（0C0H + reverse_coverage + 变异全抓）；写 `architecture_static_report.json` |
| `architecture_mutation_runner.py` | 变异套件（7 变异/5 runnable family + ghost-object）；families_required(10)/covered(5)/pending(5) |
| `architecture_review_manifest.py` | review-input manifest 生成（build）+ reviewer 报告 coverage-check（truncation/无逆向/candidate-mismatch fail） |
| `validate_architecture_fanin.py` | release 门：11 检查 over 7 gating stage（candidate/input-set 一致 + 0C0H + 逆向覆盖 + HIGH+ 复现 + obligation owned + evidence 地板） |
| `assemble_architecture_release.py` | 确定性 `architecture_release_report.json`（MIN evidence-grade）+ `--validate-stage` hook 委托目标 |
| `promote_architecture_candidate.py` | canonical compat 路径（PRD.md/arch_spec/mas）exact-byte 唯一写者；拒 FANIN_INVALID/CANDIDATE_TAMPERED/NO_CANONICAL_OUTPUTS |

### 6.0 RTL（rtl_*）
| 脚本 | 作用 |
|------|------|
| `rtl_preflight.py` | MAS freshness（`mas_set_id`）+ ownership/capability manifest 就位门；`clock-reset` 子命令确定性投影 `clock_domains → clock_reset_domains[]`（Gap-D 桥，两种 MAS 形态） |
| `probe_rtl_capabilities.py` | 冻结 `rtl/capability_manifest.json`（jaspergold/xrun/slang/iverilog/verilator 探针） |
| `rtl_ownership.py` | ownership 分区权威（validate/classify/check-write）；unknown 路径 fail-closed forbidden |
| `rtl_source_manifest.py` | 枚举+hash source set，检测重复/未绑定模块；frozen bytes 引用非复制 |
| `rtl_workgraph.py` | MAS 模块 → 可租用 work package（build/**validate-assignment**/lease/heartbeat/complete/release/status）；`--assignment` seam + `degraded` 塌缩守卫（Gap-B 修复）+ assignment fail-closed 机检 |
| `rtl_candidate.py` | seal immutable candidate（`RTL-C####`）；digest 折入 `mas_set_id`；tamper 检测 |
| `rtl_state.py` | atomic flow-state FSM（stages / invalidation-map / bump-iteration） |
| `rtl_event_journal.py` | hash-chained append-only journal + verify/rebuild |
| `validate_rtl_profile.py` | schema + 跨轴一致性（release_claim ⇒ superlint/compile_elab） |
| `validate_rtl_fanin.py` | release 门：5 gating stage + candidate-id 一致 + blocking finding + input_set_agreement |
| `assemble_rtl_report.py` | 确定性 `rtl_artifact.json`（派生 `lint_clean`，MIN evidence-grade） |
| `promote_rtl_candidate.py` | exact-byte canonical 提升（拒 tampered） |

### 6.V 验证（`.claude/scripts/verification/`，19 个脊柱脚本）
| 脚本 | 作用 |
|------|------|
| `assemble_verification_stage_report.py` | **[HV-EMIT-01]** 确定性 per-stage envelope emitter：把 worker 采集的结构化 evidence 封成 schema-valid `verif_<stage>_report.json`。**verdict 由 binding checks 计算，caller 不得断言 PASS**；hash+freshness 校验；OPEN/UNDETERMINED/NOT_RUN/timeout 永不升级为 passed；canonical JSON + atomic + 幂等。补上了 producer 缺口（此前只有 consumer，无 emitter）。见 §6.V.1 |
| `compile_plan.py` | P0 plan-compiler（§5.1/§11.1/§14.2）：MAS+seed+traceability+ADR+RTL manifest+profile → `verification_plan.json` + requirement/metric map + work packages；threshold 冲突→BLOCKED_INPUT（不自选数） |
| `probe_capabilities.py` | 冻结 `verification_capability_manifest.json`（xrun/jaspergold/verilator/iverilog/imc 探针 + realpath + version + smoke） |
| `build_source_manifest.py` | 枚举+hash 完整验证 source manifest（§13）；喂 candidate 身份 |
| `candidate.py` | 两级不可变身份（§8.3）：`RTL-C####` → `VER-C####`（seal/verify；tamper→CANDIDATE_TAMPERED） |
| `state.py` | atomic flow-state FSM（§8.4/§14）：init/set-stage/set-status/invalidate |
| `event.py` | hash-chained append-only journal + replay/rebuild（崩溃后从 journal 重建，不靠记忆） |
| `scheduler.py` | 从依赖图算 runnable set（§14.1）；喂 job_runner |
| `job_runner.py` | 受控 dynamic-job 执行器（§15.1/§14.3）：捕获 argv + rc + 日志 + cov-db，reproducible |
| `parse_xcelium.py` | 解析一次 Xcelium run → dynamic-evidence 形状（次选覆盖后端） |
| `parse_verilator.py` | 解析一次 Verilator run（IMC-free 真覆盖率主后端，5.050） |
| `parse_jasper.py` | 解析一次 JasperGold formal run → `verification_formal_result`（全 10 态 per-property） |
| `coverage_ledger.py` | per-metric 覆盖率 ledger + profile 比较（**无跨后端并分母**；每 metric 带 num/denom/backend/scope/db-digest） |
| `requirement_closure.py` | 单调 8 态 requirement closure 模型 |
| `waiver_validator.py` | 外部 waiver ledger 校验（**自授权 FORBIDDEN**；report boolean 永不 bypass） |
| `fanin.py` | 依赖感知 fan-in（release 门引擎）：一 candidate 跨全 stage + 精确 expected/observed + 无 PARTIAL→ACCEPTED |
| `assemble_release.py` | 确定性 `verification_release_report.json`（MIN evidence-grade）+ `test_report.json` 兼容视图；**从不手拷字段** |
| `promote_release.py` | accepted release 的 exact-byte canonical 提升 + handoff |
| `validate_stage.py` | schema 校验一份 `verif_<stage>_report.json`（envelope allOf + stage 特定） |

#### 6.V.1 Stage-report producer/consumer 契约（harness change HV-EMIT-01）

验证脊柱的每个 stage 都必须产出一份 **不可变、schema-valid** 的 `verif_<stage>_report.json`
（envelope `verif_stage_envelope.schema.json` + 各 stage 特定 metrics）。此前脊柱只有 **consumer**
（`build_release_flow_join` / `validate_stage` / `fanin` / `assemble_release` 全部 READ 这些 envelope），
却 **没有任何脚本 WRITE 它们**——导致 env 阶段无法 seal、fan-in 拿不到 stage、release 结构上不可达
（RTL-C-0024 轮的 `BLOCKED_TOOL` 根因）。HV-EMIT-01 补上了这个 producer。

**注册的 7 个 stage**（权威来源 `state.py:STAGES`）：`contract, env, test_package, dynamic,
formal, coverage, release`。前 6 个由 `assemble_verification_stage_report.py` 产出；`release`
是 `assemble_release.py` 的 **输出**（不是输入，故 fan-in 前不注入 release stage entry）。

管线（唯一路径，无豁免、无 alternate release path）：

```
worker 采集 evidence(JSON)
   → assemble_verification_stage_report.py  (SEAL: verdict=binding-checks, hash+freshness 校验)
        → runs/<tag>/<dir>/verif_<stage>_report.json   (canonical, atomic, idempotent)
   → build_release_flow_join.py   (input-driven: 从 stage reports 派生 identity/profile/plan/verdict)
        → joined_flow.json
   → fanin.py    (精确 expected/observed set 比较；所有 present stage 必须 passed)
   → assemble_release.py    (MIN evidence-grade → verification_release_report.json + test_report.json)
   → promote_release.py     (exact-byte)
```

| 角色 | 脚本 | 契约 |
|------|------|------|
| **Producer** | `assemble_verification_stage_report.py` | worker 提供 **measured** evidence（metrics/inputs/outputs+sha256/candidate 向量）；**不得** 断言 verdict。`status` 由 stage-specific binding checks 计算（dynamic: `jobs_failed=0 ∧ jobs_not_run=0 ∧ 计数守恒`；formal: `must_prove_proven==must_prove_total ∧ falsified=0`，undetermined/vacuous 不算 proof；coverage: `每轴≥profile 阈值 ∧ critical_holes=0`）。caller 若给出更乐观的 `claimed_status` → `CALLER_ASSERTED_VERDICT` 拒绝。 |
| **Freshness/完整性门** | 同上 | evidence 的 candidate id/digest 必须匹配 sealed manifest（`CANDIDATE_MISMATCH`）；每个 declared input/output 必须存在于 run-root/candidate-root 内并 re-hash 精确匹配（`EVIDENCE_HASH_MISMATCH`/`EVIDENCE_MISSING`）；路径逃逸/worktree fallback → `PATH_ESCAPE`。写前 jsonschema 校验（`SCHEMA_INVALID`）。 |
| **Consumer** | `build_release_flow_join.py` | **input-driven**（不再硬编码 candidate/profile/plan）：identity 来自 env report，profile 来自 `--profile` 或 env provenance，plan expected-set 来自 regression manifest + formal fan-in flow，coverage/requirement verdict 从实际 stage 状态与守恒派生。mandatory stage 缺失 → 硬失败（`load_required`）。 |
| **Gate** | `fanin.py` → `assemble_release.py` → `promote_release.py` | 未变：精确 set 比较、`all([])` 非 vacuous-green、MIN evidence-grade、exact-byte 提升。 |

**输入接口**：`--evidence <json>` 或 `--evidence-list <listfile>`（恰好 1 行）。**禁止** shell `$ARGS`
空格拼接（避免 RTL-C-0023 seal 的 word-splitting 丢 token 类缺陷）。

**回归护栏**：`.claude/tests/test_verif_stage_emitter.py`（42 检查：6 stage 正路 + 幂等 + 全管线
+ N1–N19 负向 + N1/N7/N10/N12/N17 非-vacuity mutation 对）。独立评审通过三个正交 emitter
mutation（fake-green verdict / 停用 hash 校验 / 停用 path-escape）确认每个 check 真正判别（分别使
8/2/1 个 check 翻红）。

### 6.1 综合（synth_*）
| 脚本 | 作用 |
|------|------|
| `synth_preflight.py` | 冻结 `synthesis_capability_manifest.json`（genus/lec/innovus/jaspergold 硬门） |
| `validate_synth_profile.py` | 6 轴正交 profile 策略执行 |
| `synth_state.py` | atomic flow-state 写读（stages/invalidation/bump-iteration） |
| `synth_event.py` | append-only journal + replay + rebuild |
| `synth_candidate.py` | build-id / seal-logic / derive-release / verify（SYN-LC/RC 血缘） |
| `synth_fanin.py` | 依赖感知 fan-in 门（可选 `--profiles-json`，DFT 轴） |
| `synth_job_runner.py` | 确定性 job 执行器 |
| `assemble_synth_report.py` | 8 stage report → `synth_report.json`（MIN evidence-grade） |
| `promote_synth_candidate.py` | exact-byte canonical 提升（拒 tampered） |

### 6.2 物理设计（pd_*）
| 脚本 | 作用 |
|------|------|
| `probe_pd_capabilities.py` | 冻结 `pd/capability_manifest.json`（innovus+lec 硬门；pvs collision 负向 fixture；qrc_unique_techfiles） |
| `validate_pd_profile.py` | 6 轴 PD profile 策略执行（foundry-signoff fail-closed） |
| `pd_flow_state.py` | atomic flow-state（physical_revision + 失效传播） |
| `pd_event_journal.py` | append-only journal + replay + rebuild |
| `pd_candidate.py` | build-id / seal-floorplan / seal-physical / derive-release / verify（PD-FC/PC/R 血缘） |
| `validate_pd_fanin.py` | 依赖感知 fan-in（可选 `--profiles-json`） |
| `aggregate_pd_report.py` | 8 stage report → `pd_report.json`（MIN evidence-grade；可选 `--profiles-json`） |
| `promote_pd_release.py` | export / promote（exact-byte GDS；拒 tampered） |
| `pd_resource_lock.py` | fcntl OS 级 innovus/conformal slot 锁 |

### 6.3 共享
`run_manifest.py`（每次 EDA 调用的 provenance bundle）、`cadence_tcl_helpers.py`（restoreDesign 等）、`knowledge/*.py`（catalog/search/PDF-cache 维护）、`audit_harness_layout.py`、`maintain_project_layout.py`、`lint_harness.py`。

---

## 七、Schema 参考（`.claude/schemas/`）

- **architecture（17 个，本版新增）**：`architecture_stage_envelope`（7 个 stage report 的公共基底：artifact_type/
  flow_id/stage/worker/status/evidence_grade/input_ids{acir_id,authority_set_id,architecture_candidate_id}/
  timestamps）+ `architecture_{start_request,flow_state,event,work_package,user_gate,change_impact,
  authority_registry}`（控制面）+ **ACIR 层** `architecture_{requirement,module_contract,connection_graph,
  obligation,contract_ir}`（KPI 必带 unit+comparator+corner+source_status；counter comparator 是 enum 拒 `LIKE`；
  obligation 必带 owner_stage；port 必带 name/direction/width/semantic/connection_id）+ **证据层**
  `architecture_{static_report,review_report,review_input_manifest,release_report}`。全部 draft-07 +
  `additionalProperties:false`；`release_report.handoff` 用 if/then 强制 opened⟹完整绑定。
- **envelope**：`rtl_stage_envelope` / `synth_stage_envelope` / `pd_stage_envelope`——每 stage report 的公共基底（artifact_type / flow_id / candidate / provenance vector / evidence_grade / attempt / failure / change_request / lesson_candidates）。
- **RTL stage reports**：`rtl_contract_report` / `rtl_implementation_report` / `rtl_integration_report` / `rtl_static_report` / `rtl_review_report` / `rtl_release_report`（6 worker 各一）+ `rtl_work_package` / `rtl_workgraph_assignment`（Gap-B 判定 artifact，`validate-assignment` 机检）/ `rtl_fanin` / `rtl_profile` / `rtl_ownership_manifest` / `rtl_capability_manifest` / `rtl_flow_state` / `rtl_flow_event` / `rtl_artifact`。
- **verification（26 个，本版新增）**：公共基底 `verif_stage_envelope`（7 stage report 的 allOf 基底）+ **worker stage reports** `verif_{contract,env,test_package,dynamic,formal,coverage,release}_report` + **契约层** `verification_{plan,work_packages,profile,requirement_closure,test_package,property_manifest}` + **证据层** `verification_{job,job_result,metric_ledger,formal_result,waiver_ledger}` + **fan-in** `verif_fanin` / `verification_{dynamic_fanin,formal_fanin}` + **控制面** `verification_{flow_state,flow_event,capability_manifest,handoff}`。全部 draft-07 `check_schema` 通过；`system-gpgpu-no-uvm` / `legacy-strict` 两 profile 实例校验 `verification_profile.schema.json`。
- **stage reports**：`synth_<stage>_report` ×8（constraints/cdc/implementation/dft/equivalence/timing/power/release）+ `pd_<stage>_report` ×8（floorplan/implementation/extraction/timing/power/physverify/lec/release）。
- **profile**：`rtl_profile`（5 轴）/ `synthesis_profile` / `pd_profile`（各 6 轴枚举）。
- **flow state/event**：`synthesis_flow_state` / `synthesis_flow_event` / `pd_flow_state` / `pd_flow_event`。
- **capability manifest**：`synthesis_capability_manifest` / `pd_capability_manifest`。
- **set identities**：`synth_activity_set` / `synth_power_intent_set` / `synth_scope_power_budget` / `synth_fanin` / `synth_job`。
- **外部 handoff（gate target）**：`idea` / `mas` / `rtl_artifact` / `test_report` / `synth_report`(v1.1) / `pd_report`（`lec_match` canonical, `evidence_grade`, `em_evidence_status`）。
- **基础设施**：`fix_iter` / `run_manifest` / `wiki_entry` / `knowledge_catalog` / `knowledge_source`。

---

## 八、Skills（35 个原子能力）

| 类别 | skills |
|------|--------|
| 规格生成 | `bb-prd` `bb-arch` `bb-mas` `bb-spec-review`（legacy 撰写技能——architecture 阶段重塑后由 `bba-arch-*` worker + `architecture_*.py` 取代；在设计未 `architecture_state.py init` 前仍可用于旧设计，shadow-mode 共存，见 §3A.9） |
| RTL | `bb-rtl-coder` `bb-find-module-deps` `bb-check-lint`（Jasper `check_superlint` API + `-batch`，非旧 `checklint`；rc/timeout/fatal/missing-report 全 fail-closed）`bb-code-review` |
| 验证 | `bb-create-verif-plan` `bb-generate-tb`（engine=xcelium/verilator）`bb-invoke-xcelium` `bb-invoke-verilator` `bb-collect-coverage`（验证阶段重塑后由 `bba-verif-*` worker + `.claude/scripts/verification/*.py` 脊柱统筹调用；见 §四·B） |
| 综合 | `bb-create-sdc` `bb-check-cdc` `bb-invoke-genus` `bb-invoke-tempus` `bb-invoke-conformal` `bb-analyze-synth-power` `bb-audit-dft-readiness` |
| 物理设计 | `bb-create-floorplan` `bb-invoke-innovus` `bb-invoke-quantus` `bb-invoke-voltus` `bb-invoke-physverify` |
| 形式 | `bb-invoke-jaspergold` |
| 知识层 | `bb-search-knowledge` `bb-search-cbb` `bb-search-protocol` `bb-get-interface-template` `bb-capture-lesson` |
| 流水线设施 | `bb-gate` `bb-create-issue` `bb-close-issue` `bb-list-issues` |

每个 skill 是 deterministic leaf（render → run → parse），**不含 iteration policy**（决策归 agent；`bb-invoke-*` 只返回 evidence + suggested failure class）。多个 `bb-invoke-*` 带 `--engine` / `--deck` / `--mode` / `--profile` 开关，便于未来 license slot in。

---

## 九、Hooks 与执行模型（`.claude/hooks/`）

| Hook | 事件 | 作用 |
|------|------|------|
| `bb-hook-validate-input-schema` | UserPromptSubmit | 上游 artifact 进入时 schema 硬校验（exit 2 block） |
| `bb-hook-validate-bash-cmd` | PreToolUse/Bash | bash 命令校验 + recoverability-ban（禁 `rm`） |
| `bb-hook-commit-quality-gate` | PreToolUse/Bash(`git commit`) | feature/dev 分支须 pass=true quality_gate（master 不触发） |
| `bb-hook-write-arch-freeze-check` | PreToolUse/Write\|Edit | MAS frozen 后编辑 RTL/MAS 警告 |
| `bb-hook-handoff-lesson-check` | PreToolUse/Write\|Edit | handoff 前强制 `lesson_captured`（学习闭环） |
| `bb-hook-pipeline-advance` | PostToolUse/Write\|Edit | handoff 文件 → 下游 `/bba-*` 提示 |
| `bb-hook-change-propagate` | PostToolUse/Write\|Edit | 变更传播提示 |
| `bb-hook-session-summarize` | SessionEnd | 会话总结 |
| `bb-hook-architect-agent-allowlist` | PreToolUse/Agent | 只允许 spawn `bba-arch-*`（8 worker allowlist）；bogus `bba-arch-x` → exit 2；非本家 target pass-through（spawn-target scoping） |
| `bb-hook-architect-write-scope` | PreToolUse/Write\|Edit | 委托 `architecture_workgraph.py check-write` 判类；COMPAT_PATH/SCRIPT_OWNED/UNGRANTED 拒（exit 2）；state 文件不存在时休眠（LEGACY_FLOW） |
| `bb-hook-architect-bash-runner-policy` | PreToolUse/Bash | 允许 approved `architecture_*.py`；仅当命令用 mutating 构造触碰 `designs/*/{architecture,arch_spec,mas}/` 才 exit 2 |
| `bb-hook-architect-stage-artifact-check` | PostToolUse/Write\|Edit | `architecture_<stage>_report.json` 校验，委托 `assemble_architecture_release.py --validate-stage`（bad-enum → exit 2；`set -e` 已加 `&&/||` 守卫） |
| `bb-hook-architect-fanin-check` | PreToolUse/Write\|Edit | `ready-for-rtl` handoff 前跑 `validate_architecture_fanin`；invalid → exit 2；无 report 时休眠 |
| `bb-hook-architect-subagent-stop` | SubagentStop | `bba-arch-*` worker 未产 expected report 时 **advisory 警告**（exit 0；payload schema 确认前不 flip exit 2） |
| `bb-hook-synthesis-stage-artifact-check` | PreToolUse/Write\|Edit | `synth_<stage>_report.json` schema 校验 |
| `bb-hook-synthesis-fanin-check` | PreToolUse/Write\|Edit | `ready-for-pd` handoff 前 `synth_fanin` 门 |
| `bb-hook-synthesis-agent-allowlist` | PreToolUse/Agent | 综合 worker allowlist（Stage 1 前 dormant，spawn-target scoping） |
| `bb-hook-pd-stage-artifact-check` | PreToolUse/Write\|Edit | `pd_<stage>_report.json` schema 校验 |
| `bb-hook-pd-fanin-check` | PreToolUse/Write\|Edit | `signoff` handoff 前 `validate_pd_fanin` 门 |
| `bb-hook-pd-agent-spawn-policy` | PreToolUse/Agent | PD worker allowlist（Stage 1 前 dormant） |
| `bb-hook-rtl-agent-spawn-policy` | PreToolUse/Agent | 只允许 coordinator spawn `bba-rtl-*`；限制 depth/role |
| `bb-hook-rtl-write-scope` | PreToolUse/Write\|Edit | 校验 active lease + owner + path + frozen deny（越权写拒绝） |
| `bb-hook-rtl-bash-runner-policy` | PreToolUse/Bash | 只允许 approved runner + job token；拒绝任意写盘 shell |
| `bb-hook-rtl-stage-artifact-check` | PreToolUse/Write\|Edit | `rtl_<stage>_report.json` schema 校验 |
| `bb-hook-rtl-frozen-digest-check` | pre/post integration+release | frozen source exact digest 校验 |
| `bb-hook-rtl-fanin-check` | Write\|Edit（handoff 前） | `ready-for-verification` 前 `validate_rtl_fanin` 门 |
| `bb-hook-rtl-subagent-stop` | SubagentStop | worker 未产 expected report 时阻断 coordinator 继续 |
| `bb-hook-verif-agent-allowlist` | PreToolUse/Agent | 只允许 spawn `bba-verif-*`（spawn-target scoping；非本家 pass-through） |
| `bb-hook-verif-bash-runner-policy` | PreToolUse/Bash | **有意窄**：只挡未经脊柱 runner 的裸 EDA 二进制（xrun/jaspergold/jg/verilator/iverilog/vvp，词边界锚定）；已走 scheduler/job_runner/probe 放行 |
| `bb-hook-verif-stage-artifact-check` | PreToolUse/Write\|Edit | `verif_<stage>_report.json` schema 校验（envelope allOf + stage 特定） |
| `bb-hook-verif-write-scope` | PreToolUse/Write\|Edit | worker 只写自己 stage 的 run-local 路径 |
| `bb-hook-verif-promotion-check` | PreToolUse/Write\|Edit | canonical release/test_report 提升前 fan-in/candidate 绑定门 |

**原则**（重构计划 §4.15）：hook 只做策略 + fail-closed 校验 + 通知，**不是 EDA 完成事实源**。唯一事实源是确定性脚本的 manifest / native report / parsed artifact / event journal / atomic state snapshot。agent-allowlist hook 用 **spawn-target scoping**（只在目标是 `bba-arch-*` / `bba-rtl-*` / `bba-verif-*` / `bba-synth-*` / `bba-pd-*` 时才跑 allowlist，避免误伤主线程派发其他 agent）——架构、RTL、验证 hook 因此**已激活**（三阶段的 nested worker 均已建），而 synth/PD 的 allowlist 在 worker 落地前仍 dormant。架构 hook 是**路径/spawn-target scoped 而非 agent-scoped**（PreToolUse 看不到调用方 agent），write-scope 靠 `architecture_flow_state.json` 存在与否做 shadow-gate（§3A.9）。

---

## 十、本地知识层（grep-based，无 RAG）

- **检索（READ）**：`/bb-search-knowledge`（unified，glob `wiki/**/*.md` + references + PDF cache）；`bb-search-cbb` / `bb-search-protocol` / `bb-get-interface-template`（定向）。无 WebSearch/MCP/网络。
- **写回（WRITE，学习闭环）**：`/bb-capture-lesson` 把阶段洞察落到 `wiki/lessons/<stage>/`（`type: lesson-note`，fail-closed frontmatter 校验 + catalog 重建），立即被 `bb-search-knowledge --category lessons` 检索。由 `lesson_captured` gate + handoff hook 强制。
- **维护**：`maintain_knowledge_architecture.py --check`（目录）、`validate_wiki_frontmatter.py`、`build_knowledge_catalog.py`、`search_knowledge.py`、`normalize_wiki_frontmatter.py`。
- **surface**：`wiki/{cbb,protocols,interfaces,verification,synthesis,physical-design,pdk,tools,design-patterns,codingstyle,glossary,source-digests,lessons}/`。

---

## 十一、使用方式

### 11.1 环境与入口
```bash
cd ~/Babel && claude                       # 项目根 = Babel
source .claude/scripts/cadence_env.sh      # 接 Cadence + ASAP7
```
入口命令（`.claude/commands/`，thin trampoline 派发 agent）：
```
/bba-architect <name>      # idea → PRD/ARCH/MAS → ready-for-rtl（3 durable user gate: PRD/ARCH/MAS + release 授权；见 §三·A）
/bba-guru-rtl              # MAS → RTL → ready-for-verification
/bba-guru-verification     # RTL → test_report → ready-for-synth
/bba-guru-synthesis        # → synth_report + netlist → ready-for-pd
/bba-guru-pd               # → pd_report + GDSII → signoff
```
所有阶段产物落在 `designs/<name>/`；run-local 证据在 `designs/<name>/{synthesis,pd}/`（candidate lineage + flow-state + events + stage reports）。

### 11.2 目录结构
```
designs/<name>/
  idea/ PRD.md arch_spec/ mas/ rtl/ rtl_artifact.json
  architecture/                 # architecture Stage-0 run-local（NOT promoted — fan-in/恢复的真值源）
    architecture_flow_state.json events.jsonl(hash-chained) architecture_preflight.json
    work_packages/ authority_registry.yaml retrieval_manifest.json
    contracts/{requirements,modules/<M>,connections,obligations}/   # 各 worker 的 write-set
    generated/{architecture_contract_ir.json,module_tree.md,port_tables.md,system_graph.md,interface_skeleton/*.sv,sva_templates/*.sva}
    reports/architecture_<stage>_report*.json  candidates/ARCH-Cxxxx/  releases/ARCH-Rxxxx/
  test_report.json synth_report.json synth/{netlist.v,...}
  verification/                 # verification Stage-0 run-local（NOT promoted — fan-in/恢复的真值源）
    verification_flow_state.json events.jsonl(hash-chained) verification_capability_manifest.json
    runs/<run_tag>/{contract,env,packages,regression,formal,coverage,release}/
    reports/verif_<stage>_report.json  candidates/VER-Cxxxx/
  verification_release_report.json  # canonical（promote_release.py exact-byte）
  synthesis/                    # synth Stage-0 run-local（candidate 血缘 + flow-state + 8 stage reports）
  pd/ pd_report.json            # PD Stage-0 run-local（candidates + flow-state + 8 stage reports）
  gdsii/{candidates,releases,current.json}
  constraints/ cdc/ synth/ lec/ sta/ power/ physverify/ coverage/ formal/ tb/ verif/
  runs/<tag>_<stage>/{manifest.json,scripts,log,report,data,work}
  .handoff/<label>.md handoff_log.jsonl
```
> canonical `PRD.md` / `arch_spec/` / `mas/` 由 `promote_architecture_candidate.py` 从 `architecture/candidates/`
> **exact-byte** 提升（flow 激活后是这些路径的唯一写者）；`architecture/` 下的其余内容是 run-local 证据，不提升。

### 11.3 质量门
```
/bb-gate <domain>   # domain ∈ rtl|test|synth|pd；读 artifact，谓词式验收
```
gate 耦合契约：`gate_runner.py` ↔ `schemas/*.schema.json` ↔ `render_gate_config.py` 三处原子一致。

### 11.4 崩溃/恢复
agent transcript/resume 只是优化；恢复以 `events.jsonl` + 各 candidate manifest + run-manifests 重建（`synth_event --rebuild` / `pd_event_journal replay`）。`pd_flow_state --bump` / `synth_state --bump-iteration` 自动失效下游证据。

---

## 十二、验证与测试

| 检查 | 命令 |
|------|------|
| **架构 Stage-0 门（H0→H6，7 fixture / 284 guard）** | `for t in h0_contracts h1_spine h2_topology h3_acir h4_gate h5_review_fanin h6_release; do $BB_CAD_PYTHON .claude/tests/test_arch_$t.py; done`（**main()-runner 非 pytest**：H0 契约/路径/谓词 8 + H1 脊柱 **27**（含 journal-replay 迭代计数恢复守卫）+ H2 coordinator/8-worker/hook 拓扑 76 + H3 ACIR 54 + H4 静态门/变异 40 + H5 manifest-评审/fan-in 45 + H6 release/promote/gate/handoff-binding 34） |
| **RTL Stage-0 单元门** | `$BB_CAD_PYTHON -m pytest tests/test_rtl_stage0.py -q`（35 项：profile schema+跨轴一致性 / ownership classify+check-write（unknown fail-closed）/ candidate seal→digest→tamper / fan-in（5 gating stage + candidate-id 一致 + blocking + **exact-byte promotion 匹配/失配**）/ assemble lint_clean 谓词 / **work-DAG assignment fan-out + degraded 塌缩守卫（Gap B）** / **validate-assignment（非可写 set / 幽灵模块 / 自环 fail-closed）** / **clock-reset 双形态桥 + 同频异步默认 + 长度不匹配安全忽略（Gap D）**） |
| Stage-0 退出门（PD） | `$BB_CAD_PYTHON -m pytest tests/test_pd_stage0.py -v`（13 项：profile/candidate/parser/QRC 去重/promotion/probe/schema/fanin/grade/state-journal/gate） |
| 综合 Stage-0 单元 | `$BB_CAD_PYTHON -m pytest tests/test_synth_stage0.py -v`（18 项：单位归一化/candidate-report/setup-hold 分立/CDC+RDC 分立/DFT profile/功耗/joules wrapper-only/probe/fanin/state-journal/gate） |
| **综合 e2e（§18.1 出口门）** | `$BB_CAD_PYTHON -m pytest tests/test_synth_e2e_flow.py -v`（5 项：完整 preflight→promote dry-fixture 链 candidate-safe + strategy-diff build_id + retiming-disabled + post-DFT 拒 pre-DFT 证据 + license-no-iteration） |
| **验证 Stage-0 静态验证** | schema：`for s in .claude/schemas/verif*.json .claude/schemas/verification*.json; do $BB_CAD_PYTHON -c "import json,jsonschema; jsonschema.Draft7Validator.check_schema(json.load(open('$s')))"; done`（26 全过）；脚本：`$BB_CAD_PYTHON -m pyright .claude/scripts/verification/`（0/0/0）+ `for f in .claude/scripts/verification/*.py; do $BB_CAD_PYTHON -m py_compile "$f"; done`；hook：`shellcheck -x .claude/hooks/bb-hook-verif-*.sh`（仅 SC1091 info）。Stage 1-4 live-EDA 端到端门待建 |
| surface 完整性 | `$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-surface-integrity` |
| 目录契约 | `$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --check` |
| harness 自 lint | `$BB_CAD_PYTHON .claude/scripts/lint_harness.py --check` |
| knowledge 架构 | `$BB_CAD_PYTHON .claude/scripts/knowledge/maintain_knowledge_architecture.py --root . --check` |
| 知识 frontmatter | `$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .` |

`tests/test_pd_stage0.py` / `test_synth_stage0.py` 是 Stage-0 的单元退出门：action-aware parser、QRC 去重、exact-byte promotion+tamper、capability probe（含 pvs 负向 fixture）、schema fixtures、依赖感知 fan-in（混合 revision 拒绝）、evidence-grade MIN、atomic state+journal 重建、gate（lec_match canonical + em_evidence_status ban）、profile 轴、candidate 血缘。`tests/test_synth_e2e_flow.py` 是综合 §18.1 **端到端**退出门——不跑 live EDA，用 fixture 串完整 `preflight → state → SDC → CDC → render_genus(--candidate-dir) → parse_genus → seal → derive → 8 stage reports → fan-in → assemble → promote → gate`，断言 canonical netlist sha == accepted release candidate sha（candidate-safe）；并覆盖 strategy-diff build_id、retiming 默认禁用、post-DFT RC 拒 pre-DFT 证据、license 不消耗 design_iteration 四个 §19.5 场景。

---

## 十三、状态与路线图

| 阶段 | 状态 | 说明 |
|------|------|------|
| **Stage 0** 确定性契约 | ✅ 完成 + 测试 | architecture / RTL / 验证 / 综合 / PD 均重塑为 Stage-0；architecture、RTL、验证已建 nested worker，synth/PD 单前台跑通；fixture：**architecture 284（7 门）** + RTL 35 + PD 13 + 综合 18 单元 + 5 端到端；验证 26 schema + 18 脚本静态验证（check_schema/pyright/shellcheck） |
| **architecture nested workers（本版新建）** | ✅ 已构建 + 已审计 | `bba-architect` coordinator（无 Write/Edit）+ `bba-arch-{contract,prd,system,module,integrator,static,review,release}` + 6 hook + ACIR + 静态门/变异 + manifest-评审 + 确定性 release；H0→H6 全落地，重塑后全子系统 read-audit 修复 2 个真实缺陷（workgraph 硬编码 PYTHON、journal-replay 迭代计数恒 0），284 guard 全绿（见 §3A.10）；下一步 H7 复杂设计 canary（gpgpu_chiplets，需 live 派发 nested-spawn smoke） |
| **RTL nested workers** | ✅ 已构建 | `bba-rtl-{contract,implementer,integrator,static,review,release}` + coordinator + 7 hook + gpgpu 绑定（4 gap 已闭合 + round-2 seam-wiring 修复）；Stage 1-4 需 live EDA + 2.1.195 nested-spawn fixture smoke |
| **verification nested workers（本版新建，1+7）** | ✅ 已构建 | `bba-guru-verification` coordinator（无 Write/Edit）+ `bba-verif-{contract,env,test-author,regression,formal,coverage,release}` + 26 schema（check_schema 全过）+ 18 脊柱脚本（pyright 0/0/0）+ 5 hook（settings.json 已接线，shellcheck clean）+ 9 reference 文档；profile `system-gpgpu-no-uvm`（90/80/70，Verilator-primary，IMC 缺）与 `legacy-strict`（100/95/90）；DRAM `MEM1G_4H`；Stage 1-4 需 live EDA smoke |
| **synth/PD Stage 1** nested workers | ⏳ 待建 | `bba-synth-*` / `bba-pd-*` worker + coordinator；需 2.1.195 nested-spawn fixture smoke（allowlist hook 已就位 dormant） |
| **Stage 2** shadow eval | ⏳ 待跑 | legacy vs split 在 chiplet_example 对照（RTL 需 A/B/C 三组 eval；synth/PD 需真实 Innovus P&R + license） |
| **Stage 3/4** cutover/retire | ⏳ 待跑 | 连续 3 次 split 通过后切默认 + 退役 legacy（architecture 的 legacy bb-prd/bb-arch/bb-mas 经 shadow-gate 共存至 cutover，§3A.9） |

**已知限制**：standalone Tempus/Voltus/Pegasus/Quantus/Modus/IMC 不在 PATH → Innovus-integrated + research-flow 上限；无 foundry-qualified ASAP7 signoff deck → 不得声明 tapeout/foundry signoff；license 2026-07-31 到期。

---

## 附：关键文件索引

- 设计文档：`doc/cadence_harness/bba-architect-audit-and-optimization-development-plan.md` + `bba-guru-{rtl-audit-and-optimization-development-plan,synthesis,pd,verification-audit-and-optimization-development-plan}-*.md`
- agents：`.claude/agents/bba-*.md`（5 coordinator + 8 `bba-arch-*` + 6 `bba-rtl-*` + 7 `bba-verif-*` worker）
- scripts：`.claude/scripts/{architecture_*,rtl_*,synth_*,pd_*,probe_*,validate_*,assemble_*,promote_*,aggregate_*,run_manifest,cadence_tcl_helpers,knowledge/*}.py` + `.claude/scripts/verification/*.py`（18 脊柱）
- schemas：`.claude/schemas/{architecture_*,rtl_*,verif_*,verification_*,synth_*,pd_*,synthesis_*,*_profile,*_stage_envelope,rtl_artifact,test_report,mas,idea,fix_iter,run_manifest,wiki_entry,knowledge_*}.json`
- hooks：`.claude/hooks/bb-hook-*.sh`（含 6 个 `bb-hook-architect-*` + 7 个 `bb-hook-rtl-*` + 5 个 `bb-hook-verif-*`）
- skills：`.claude/skills/bb-*/SKILL.md`（35）
- 测试：**`.claude/tests/test_arch_h{0..6}_*.py`（architecture 284 guard，main()-runner）** + `tests/test_rtl_stage0.py`（RTL 35）+ `tests/test_{pd,synth}_stage0.py`（Stage-0 单元门）+ `tests/test_synth_e2e_flow.py`（综合 §18.1 端到端 candidate-safe 门）+ 验证 26 schema `check_schema` + 18 脚本 pyright/py_compile 静态门
- 验证 reference：`.claude/references/verification/{methodology,evidence-model,coverage-and-waiver-policy,jasper-fpv-policy,xcelium-run-policy,verilator-native-policy,icarus-native-policy,profile-authoring,gpgpu-chiplets-verification-policy}.md` + `profiles/{system-gpgpu-no-uvm,legacy-strict}.yaml`
- 运行时：`.claude/settings.json`、`.claude/scripts/cadence_env.sh`、`/home/s8/Babel/.venv/bin/python`
