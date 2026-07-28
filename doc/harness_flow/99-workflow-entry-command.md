---
title: "GPGPU Chiplets Harness 推荐入口命令"
type: workflow-entry
status: reviewed
created: 2026-07-11
updated: 2026-07-11
document_role: operational-only
architecture_authority: false
design_name: gpgpu_chiplets
entry_agent: bba-architect
---

# GPGPU Chiplets Harness 推荐入口命令

## 1. 适用范围

本文只规定 `gpgpu_chiplets` 从 idea 进入 Babel architecture workflow 的启动方式、交互门禁、预期产物与失败处理，不增加、复制或覆盖任何 architecture fact。发生冲突时，`gpgpu-chiplets.md`、领域规范子文档、`SYS` requirements 与 `parsed_idea.json` 优先；本文不得被解释为第二份 architecture prompt。

## 2. 命令评估结论

推荐入口保持为 `/bba-architect gpgpu_chiplets`，理由如下：

1. `.claude/commands/bba-architect.md` 明确把该命令映射到 `bba-architect` orchestration agent。
2. `bba-architect` 的输入合同是 `designs/<name>/idea/*.md`，能原生读取本目录的主文档和全部子文档。
3. 该 agent 按 `parsed idea -> PRD -> arch_spec -> MAS -> spec review -> ready-for-rtl` 推进，并在 PRD、ARCH、MAS 后设置用户确认门禁。
4. `/bb-prd`、`/bb-arch`、`/bb-mas` 是单阶段 skill 入口，适合诊断或受控重跑，不应取代初次全流程 orchestration。
5. Architecture 阶段本身 tool-agnostic；启动前不需要手动 source Cadence 环境。Cadence tool environment 由后续 RTL/synthesis/PD 阶段按 harness 合同加载。
6. 不再推荐粘贴长篇初始 prompt。架构约束已经由 `idea/*.md` 文档集提供，重复 prompt 会形成漂移、截断和优先级歧义。

## 3. 唯一推荐启动方式

在服务器 shell 中：

```bash
cd ~/Babel
claude
```

进入 Claude Code 后执行：

```text
/bba-architect gpgpu_chiplets
```

命令参数必须使用项目目录名 `gpgpu_chiplets`。不附加自由文本架构描述，不把单个子文档指定为唯一输入，不要求 agent 跳过 `parsed_idea.json` 或用户门禁。

## 4. 启动前检查

启动前确认：

- 当前目录为 `/home/s8/Babel`，活动 harness 位于 `.claude`；
- `designs/gpgpu_chiplets/idea/` 至少包含主文档、领域子文档和 `parsed_idea.json`；
- `parsed_idea.json` 能通过 `.claude/schemas/idea.schema.json`；
- 主文档、JSON、SVG、profile、`SYS-001..SYS-075` 和 63 个 required artifacts 没有已知冲突；
- 现有 PRD/`arch_spec`/MAS 如需替换，先在用户门禁中明确确认，不静默覆盖已接受产物。

## 5. 预期交互与产物

| 阶段 | Agent action | 用户门禁 | 主要产物 |
|---|---|---|---|
| Parse | 读取全部 `idea/*.md`，更新并校验 `parsed_idea.json` | 缺少必需值时停止并询问 | `idea/parsed_idea.json` |
| PRD | 收敛 product scope、KPI、non-goals、acceptance | 必须显式“继续” | `PRD.md` |
| ARCH | 生成 system/interface/data-flow/workflow 规范 | 必须显式“继续” | `arch_spec/` |
| MAS | 生成 module/FSM/datapath/verification/DFT seed | 必须显式“继续” | `mas/` |
| Review | schema adapter、local knowledge reuse、HIGH+ spec review | HIGH+ 必须清零 | schema-valid `mas.json` |
| Handoff | 建立 RTL 可消费的 issue/handoff | 仅在前述 gate 通过后 | `.handoff/ready-for-rtl.md` |

首次调用不得要求生成 RTL。Architecture handoff 完成并经用户批准后，下一阶段入口才是：

```text
/bba-guru-rtl
```

## 6. 失败与恢复

`bba-architect` 失败时不自动重复执行同一长流程。先读取 agent 报告和 `.handoff/` 中的 `idea-needs-fix`、`arch-needs-fix` 或 `escalate-user`，再使用：

```text
/bb-list-issues
```

修复上游规范或 schema 后，从被阻塞阶段重新进入。不得通过手工修改下游 RTL、MAS JSON 或验证结果来绕过 PRD/ARCH/MAS 的不一致。

## 7. 不推荐入口

| 方式 | 不推荐原因 |
|---|---|
| `/bba-architect` 后粘贴旧版超长 architecture prompt | 与模块化 `idea/*.md` 重复，容易产生双重事实源 |
| 直接 `/bb-prd` -> `/bb-arch` -> `/bb-mas` | 绕过 orchestration、统一失败处理和用户门禁 |
| 直接 `/bba-guru-rtl` | 尚未证明 `G4_READY_FOR_RTL` |
| 直接要求生成 RTL/GDS | 跳过 PRD、architecture、MAS、verification 和 evidence gates |
| 只读取 `gpgpu-chiplets.md` 而忽略子文档 | 主文档可独立理解，但不足以生成完整领域合同与 63 个 architecture artifacts |
