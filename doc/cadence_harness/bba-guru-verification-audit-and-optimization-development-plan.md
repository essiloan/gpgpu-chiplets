---
title: "bba-guru-verification 全面审计、优化发展与多 Subagent 实施规划"
type: design-note
status: proposed
topic_tags:
  - area/verification
  - area/eda-tools
  - concept/harness-engineering
  - concept/multi-agent-orchestration
  - concept/evidence-integrity
created: 2026-07-12
updated: 2026-07-12
confidence: high
owner: cadence_harness
scope: /home/s8/Babel/.claude/agents/bba-guru-verification.md and verification runtime surface
evidence_levels: [E0-live, E1-runtime-code, E2-project-contract, E3-official, E4-community, E5-engineering-inference]
---

# bba-guru-verification 全面审计、优化发展与多 Subagent 实施规划

## 0. 文档定位

本文对服务器 `/home/s8/Babel/.claude/agents/bba-guru-verification.md` 及其 command、skills、scripts、schemas、gates、hooks、设计输入、已有验证结果和本地知识资产进行系统审计，回答以下问题：

1. 当前 `bba-guru-verification` 是否需要进一步精进；
2. 当前问题主要来自 agent prompt 过长、职责过宽、工具调用错误、验证方法不匹配，还是证据链不足；
3. `bb-create-verif-plan`、`bb-generate-tb`、Xcelium、IMC、JasperGold、Verilator 和 `bb-gate test` 是否真实执行了文档承诺；
4. 当前流程能否证明 `ready-for-synth` 来自同一 RTL、同一验证计划、同一 TB/formal candidate 和真实通过的工具运行；
5. `gpgpu_chiplets` 已接受的 no-UVM 决策、冻结 GPGPU core、可修改 DRAM、四异步 500 MHz 时钟域、75 条 SYS requirement、DFT/JTAG 和六条端到端场景应如何进入验证架构；
6. 是否应拆分为多个 subagent，拆成哪些职责闭合的角色，哪些步骤必须保持 deterministic script；
7. 如何让 Claude Code `2.1.195` 的 nested subagent、hooks、tool permission、write scope、state、fan-in 和失败恢复可执行；
8. 如何用负例 fixture 和 A/B/C eval 证明新架构消除了 false-green，而不是仅增加 orchestration 成本。

本文是审计与实施规划，不表示 `.claude` 运行资产已按本提案完成重构。本轮只新增本文档，并执行了最小工具/脚本探针；没有运行完整 `gpgpu_chiplets` 系统回归，没有改 RTL、MAS、idea、TB、formal deck 或现有 canonical report。因此：

- 已复现的错误按服务器 live evidence 陈述；
- 静态缺陷按当前脚本真实行为陈述；
- Cadence 官网能力只作为产品能力边界，不推定服务器已安装对应 binary/app/license；
- 预期收益必须通过第 22 节 eval 后才能转为“已验证改进”；
- 本文中的目标 topology、schema 和目录是 proposed design，不是当前事实。

## 1. 结论先行

### 1.1 总体判断

`bba-guru-verification` **必须进一步优化，而且应先完成 P0 evidence-integrity containment，再做多 subagent 拆分**。当前最严重的问题不是 179 行 agent Markdown 太长，而是实现与文档存在系统性脱节，并且多个 runner/parser/gate 可以把“未执行、未完成、无 verdict、失败被尾命令掩盖或自授权 waiver”的状态编码为通过。

当前流程尚不能可信声明 `ready-for-synth`。最直接的服务器证据如下：

| 维度 | 当前事实 | 严重度 |
| --- | --- | --- |
| Verification plan | 对 `gpgpu_chiplets/mas/mas.json` 运行实际 generator 返回 `status=pass`、`test_scenarios=0`；它没有读取 `verif_plan_seed.md` | P0 |
| TB generation | 实际 generator 对 `gpgpu_chiplet_top` 返回 `ports_connected=0`，只连接假定的 `.clk/.rst_n`，不是 UVM，也没有 checker/scoreboard/coverage/test case | P0 |
| Project method | 项目 ADR 已冻结 no-UVM；agent/command/skill 却把 Xcelium 路径描述为默认 SystemVerilog/UVM | P0 |
| Xcelium parser | 仅含 `exit:0`、无 `$finish`、无 PASS marker 的日志被解析为 `valid=true` | P0 |
| IMC coverage parser | 人工提供 100% 文本 report、sim log 无 verdict 时，parser 自动生成 `tests=[{status:pass}]` | P0 |
| Verilator parser | 日志同时含 `TEST PASS`、`Segmentation fault`、内部 `exit:139`、尾部 `exit:0` 时仍输出 `valid=true/meets_target=true` | P0 |
| JasperGold | 当前 runner 的 `-worker_thread` 被 2026.03 直接拒绝；当前 Tcl 在 fresh session 的 `clear` 即失败；property flow不可用 | P0 |
| Test gate | `coverage=0`、`tests=[]`、自填 `coverage_waiver.authorized=true` 可得到 `pass=true` | P0 |
| Schema/provenance | `chiplet_example/test_report.json` schema PASS，但三个 input path 均不存在，digest 未核验 | P0 |
| Formal gate | `test_report.formal` 非 required，test gate 和 synthesis entry 都不检查 formal completion | P0 |
| Coverage semantics | 硬编码阈值与项目 seed 的 90/80/70 profile 冲突；denominator、exclusion、backend 不可追踪 | P1 |
| Candidate identity | stable paths 被原地覆盖，无 `rtl_candidate_id/verif_candidate_id/profile_id`，可混用 stale/mixed evidence | P1 |
| Agent independence | 同一 agent 编写 plan/TB、运行工具、解释日志、修补覆盖率、授权 release，缺少独立评价 | P1 |
| Hooks | verification 没有 stage-report/fan-in/spawn/write hard gate；Bash 可绕过 Write/Edit hooks | P1 |

最重要的结论是：

> 当前 harness 可以生成外观完整的 verification report，但机器尚不能证明这些字段来自成功的 compile/elaboration、明确通过的 test、完整的 coverage merge 和有效的 formal proof。先增加 subagent 会放大这种不可信状态；必须先建立 deterministic evidence spine。

### 1.2 推荐目标拓扑

保留用户入口 `/bba-guru-verification` 和 agent 名称 `bba-guru-verification`，将其收敛为 coordinator；新增七类 worker，其中 test author 按不相交 work package 重复实例化：

1. `bba-verif-contract`
2. `bba-verif-env`
3. `bba-verif-test-author`
4. `bba-verif-regression`
5. `bba-verif-formal`
6. `bba-verif-coverage`
7. `bba-verif-release`

```mermaid
flowchart LR
    R["RTL candidate + MAS + architecture + ownership"] --> C["bba-guru-verification coordinator"]
    C --> K["bba-verif-contract"]
    K --> E["bba-verif-env"]
    K --> T1["test-author WP1"]
    K --> T2["test-author WP2"]
    K --> TN["test-author WPn"]
    K --> F["bba-verif-formal"]
    E --> D["bba-verif-regression"]
    T1 --> D
    T2 --> D
    TN --> D
    D --> V["bba-verif-coverage"]
    F --> V
    V --> L["bba-verif-release"]
    L -->|pass| H["ready-for-synth"]
    D -->|TB/env finding| C
    D -->|RTL finding| C
    F -->|property/RTL/setup finding| C
```

拆分原则：

- coordinator 管状态、lease、finding routing 和 stop condition，不直接写 TB/formal/report；
- contract worker 冻结 candidate、profile、source/ownership、requirement、denominator 和 work graph；
- env worker 只写 shared driver/monitor/scoreboard/model infrastructure；
- test-author 只写被分配 package 的 test/checker/coverage source，不共享写集；
- regression worker 只调用 approved deterministic runners、解析和分类，不修 RTL/TB；
- formal worker 维护 property/assumption/bind harness，并通过正确 Jasper FPV runner执行；
- coverage worker独立审计 merge、denominator、traceability、vacuity、exclusion/waiver；
- release worker只做 deterministic fan-in、exact digest recheck 和 canonical promotion；
- seed、单 test、单 EDA command、parser、merge 不拆成 agent，它们是 job/script；
- nested depth 限制为 2，worker 不再 spawn child。

### 1.3 拆分前必须完成的 Stage 0

| ID | 严重度 | 当前缺陷 | Stage 0 封堵 |
| --- | --- | --- | --- |
| VER-S0-01 | P0 | gate 接受 zero coverage + empty tests + self waiver | 禁止内联自授权；required tests 非空；technical gate 不允许 blanket waiver |
| VER-S0-02 | P0 | Xcelium 无 verdict 也 valid | process rc、completion marker、structured verdict 三者缺一即 fail |
| VER-S0-03 | P0 | shell 尾命令掩盖 xrun/Verilator rc | `set -Eeuo pipefail`、显式保存并传播 phase rc、runner读取 phase manifest |
| VER-S0-04 | P0 | coverage parser 无 marker 时造 pass | parser 不创建 test verdict；只消费 runner 生成的 typed job report |
| VER-S0-05 | P0 | Jasper CLI/Tcl 不可用 | 改为 `jg -fpv -batch -no_wait -proj ... -tcl ...`；按安装示例 analyze/elaborate/clock/reset/prove/report |
| VER-S0-06 | P0 | formal optional 且不进 gate | profile 指定 must-prove property set；formal status/count/setup/digest required |
| VER-S0-07 | P0 | plan generator忽略 seed/traceability | machine-readable plan compiler必须消费 seed、75-SYS map、MAS、clock/reset、ownership |
| VER-S0-08 | P0 | TB generator 0 ports仍 complete | exact DUT port manifest、4-clock/reset profile、checker presence和compile/elab hard gate |
| VER-S0-09 | P0 | 默认 UVM 违反项目 ADR | project profile显式 `method=directed_sva_scoreboard_no_uvm`；禁用隐式 `-uvm` |
| VER-S0-10 | P0 | schema PASS 但 inputs 不存在 | schema + reality + digest + candidate equality 同时验证 |
| VER-S0-11 | P1 | Xcelium/Verilator backend被视为可互换 | 分离 backend evidence，不跨 backend 混成一个百分比 |
| VER-S0-12 | P1 | global threshold 与项目 profile 冲突 | 单一 profile authority，plan compile遇冲突直接 fail |
| VER-S0-13 | P1 | canonical report 可手写 | deterministic assembler；agent 不直接创建 `test_report.json` |
| VER-S0-14 | P1 | Bash 绕过 Write/Edit hook | approved runner allowlist + candidate directory + post-run digest + release promotion |
| VER-S0-15 | P1 | lessons gate混入技术质量判定 | evidence gate、quality gate、learning-policy gate分层，互不替代 |

### 1.4 应拆与不应拆的边界

应拆：

- plan/contract 与环境/测试实现；
- shared environment 与 domain test package；
- test/property authoring 与工具评价；
- dynamic regression 与 formal proof；
- coverage merge 与覆盖率/waiver审计；
- candidate生成与 canonical release。

不应拆：

- 不为 75 个 SYS requirement 创建 75 种 agent；使用同一种 test-author + typed work package；
- 不把每个 seed/test/tool command 变成 subagent；使用 deterministic job runner；
- 不让 regression/formal worker自动编辑 RTL；finding回原 RTL owner；
- 不把 compile、elaborate、simulate、parse 各做一个 agent；它们是 runner 的原子 phase；
- 不跨 candidate、tool backend、coverage model或denominator merge；
- 不因 IMC 缺失自动切换整个 TB 语言并继承同一 claim；
- 不在完整 eval 前启用 agent teams 或超过两层 nested depth。

## 2. 调研方法与证据边界

### 2.1 已审核的服务器资产

本轮直接读取并交叉核验：

- `.claude/agents/bba-guru-verification.md`；
- `.claude/commands/bba-guru-verification.md` 及六个 verification leaf commands；
- `bb-create-verif-plan`、`bb-generate-tb`、`bb-invoke-xcelium`、`bb-collect-coverage`、`bb-invoke-jaspergold`、`bb-invoke-verilator`；
- 上述 skills 的 renderer、runner、parser、templates、references 和 Gotcha；
- `test_report.schema.json`、`rtl_artifact.schema.json`、MAS schema；
- `_gate_common/gate_runner.py` 及 17 个 gate regression tests；
- input-schema、change propagation、commit gate、lesson/handoff、pipeline、Bash validation hooks；
- `settings.json`、`cadence-harness.json`、`cadence_env.sh`；
- `bba-guru-rtl` 与 `bba-guru-synthesis` 的交接合同；
- `designs/chiplet_example` 现有 verification plan、test report、coverage waiver 和 sim artifact；
- `designs/gpgpu_chiplets` 的 idea、ADR、arch_spec、75-SYS traceability、MAS、verif seed、CBB verification plan/runner/report、SVA bind deck；
- 既有 synthesis/PD/RTL 重构报告，保持 candidate、state、evidence 和 release 语义一致；
- 同目录 ECC 项目的 harness construction、architecture audit、eval harness、state store 和 verification loop 模式。

### 2.2 外部资料范围

权威来源优先级：

1. Claude Code 官方 subagent、hook、permission 文档与官方 release notes；
2. Cadence Xcelium、Jasper、vManager/Verisium 官方产品资料；
3. 服务器安装包官方 command reference/example 和 live `-helpall`；
4. IEEE 1800-2023、Accellera UCIS/PSS/UVM；
5. Verilator 5.050 官方文档；
6. OpenTitan/lowRISC 的公开 DV methodology、testplan、coverage/signoff checklist；
7. ECC 仅作为 harness pattern，不作为 EDA 工具事实来源。

### 2.3 证据等级

| 等级 | 定义 | 本文用法 |
| --- | --- | --- |
| E0 | 服务器 live 执行与原生日志 | 工具版本、CLI兼容、runner/parser/gate false-green、official FPV example |
| E1 | 当前 harness代码和配置 | 实际控制流、schema、gate、hook、permission、write scope |
| E2 | 项目 idea/ADR/arch/MAS/RTL/CBB/report | no-UVM、ownership、clock/reset、requirements、已有验证成熟度 |
| E3 | 官方标准/厂商/项目文档 | 产品/语言/runtime能力边界 |
| E4 | 高质量开源社区工程实践 | testplan、coverage closure、pre-verified module、waiver方法 |
| E5 | 本文工程推导 | target architecture、迁移顺序、work packages、eval设计 |

### 2.4 证据边界

- binary/version存在不等于 app、option、license、headless session或report parser可用；
- process rc=0 是必要条件，不是充分条件；还需 completion和semantic evidence；
- 没有 error regex match 不等于测试通过；
- code coverage高不等于功能正确或 requirement closure；
- functional coverage 100% 仅表示已建模的 applicable bins被命中，不证明coverage model完整；
- formal `proven` 仅在clock/reset/assumption/property set完整、无vacuity/unknown时支持对应claim；
- Xcelium和Verilator的语言语义、instrumentation、testbench和coverage denominator不能默认等价；
- pre-verified module只有在可定位的accepted report/profile/digest存在时才能从上层denominator排除；
- frozen GPGPU core的内部coverage不由本项目wrapper验证替代；
- DRAM RTL在当前用户授权下可修改，但每次修改必须产生新candidate并重跑相应验证；
- DFT/JTAG RTL功能验证不等于scan insertion、ATPG coverage、MBIST pattern或manufacturing test signoff；
- website能力描述不证明服务器安装；服务器事实以E0为准。

## 3. 当前架构基线

### 3.1 Agent 合同

当前 agent：

- `model: sonnet`；
- tools 为 `Read, Write, Edit, Grep, Bash, Skill, TaskCreate, TaskUpdate, TaskList`；
- 没有 `Agent` tool，因此当前作为 nested subagent运行时不能进一步spawn worker；
- write scope主要覆盖 `verif/`、`tb/`、`sim_results/`、`coverage.json`、`test_report.json`、`formal/`、`.handoff/`；
- 不允许直接改 `rtl/*.sv`；
- 流程由 11 个主步骤、2 种TB语言、3种执行能力（Xcelium、Verilator、Jasper）和8轮coverage loop组成；
- 同一上下文负责 plan、generation、simulation、formal、coverage、triage、lessons和release。

当前 frontmatter description 和正文承诺：

- Xcelium + IMC + JasperGold 为 default；
- IMC不存在时整条flow切换为 Verilator+C++；
- `functional=100, line=100, branch>=95, toggle>=90` 才能进入 synthesis；
- RTL含 `assert property` 时默认跑 Jasper；
- cocotb retired；
- engine在TB生成前一次决定，避免双重生成。

这些是 prompt contract，不代表实现已满足。

### 3.2 实际 leaf flow

当前 leaf flow名义上为：

```text
rtl_artifact + verif_plan_seed + MAS
  -> bb-create-verif-plan
  -> bb-generate-tb
  -> bb-invoke-xcelium OR bb-invoke-verilator
  -> bb-collect-coverage OR parse_verilator
  -> bb-invoke-jaspergold (if SVA detected)
  -> hand-written/assembled test_report.json
  -> bb-gate test
  -> ready-for-synth
```

实际实现存在以下断点：

1. plan generator仅读取 `mas.json` 的 top-level `features/interfaces`；`gpgpu_chiplets` 两者均为空；
2. seed path不是 runner参数，无法被读取；
3. plan output名为 `<top>_verif_plan.md`，不是skill承诺的 `verification_plan.md`；
4. generator目标仍是 90/85/80，和agent gate冲突；
5. TB generator不消费plan内容，不生成per-test source、checker、scoreboard或coverage model；
6. Xcelium和Verilator parser可独立产生不可信 verdict；
7. Jasper property flow当前不可运行；
8. gate只读取最终百分比、tests和lesson shape，不验证来源。

### 3.3 复杂度不是单纯行数问题

当前核心文档规模：

| 资产 | 行数 | 角色 |
| --- | ---: | --- |
| `bba-guru-verification.md` | 179 | 单体stage owner |
| `bb-create-verif-plan/SKILL.md` | 106 | plan合同 |
| `bb-generate-tb/SKILL.md` | 134 | TB合同 |
| `bb-invoke-xcelium/SKILL.md` | 78 | dynamic sim |
| `bb-collect-coverage/SKILL.md` | 113 | IMC coverage |
| `bb-invoke-jaspergold/SKILL.md` | 85 | formal/CDC/lint |
| `bb-invoke-verilator/SKILL.md` | 66 | OSS sim/coverage |
| `test_report.schema.json` | 105 | final artifact |

179行prompt本身可管理。真正问题是：六个leaf skill又分散到十余个scripts/templates，并且文档与实现不一致。将更多规则继续塞进单体agent不会修复runner、parser、schema和gate。

## 4. Live capability 与可复现探针

### 4.1 服务器工具事实

截至 2026-07-12：

| 工具 | 服务器事实 |
| --- | --- |
| Claude Code | `2.1.195` |
| Babel Python | `/home/s8/Babel/.venv/bin/python`, Python 3.9.22 |
| Xcelium | `/data/.../xrun`, `26.03-a081` |
| Jasper | `/data/.../jg` 与 `jaspergold`, `2026.03 FCS` |
| IMC | `command -v imc` 无结果 |
| Native Verilator | `/home/s8/.local/bin/verilator`, `5.050` |
| Native Icarus | `/home/s8/.local/bin/iverilog`, `13.0` |

所有服务器 Python探针均使用 Babel `.venv` Python。Verilator/Icarus只使用用户 `s8` 原生路径；目标runner还应把具体 resolved path写入tool evidence并显示给用户。

### 4.2 正确 Xcelium smoke

live `xrun -helpall`确认：

- coverage参数为 `-coverage`, `-covworkdir`, `-covtest`, `-covoverwrite`；
- 随机种子参数为 `-seed` / `-svseed`；
- library cache参数为 `-xmlibdirname`，不是 `-xmlibdir`；
- `-uvm` 是显式功能，不应在no-UVM profile中无条件加入。

最小 sequential DUT + directed TB 使用以下核心参数成功完成：

```text
xrun -64bit -sv top.sv tb.sv -top tb -timescale 1ns/1ps
     -coverage all -covworkdir cov_work_live2
     -covtest xrun_smoke_seed7 -covoverwrite
     -seed 7 -svseed 7 -access +rwc
     -xmlibdirname xcelium_lib_live2
```

E0结果：compile 0 errors、elaboration成功、structured test marker为PASS、`$finish` at 6 ns、process rc=0，且生成独立 `.ucm/.ucd` coverage data。说明 Xcelium功能仿真可用，当前问题在harness封装。

### 4.3 Xcelium parser false-green

对仅含：

```text
XCELIUM_RUN_COMPLETE
exit:0
```

的日志运行当前 `parse_sim_log.py`，返回：

```json
{
  "valid": true,
  "assertions_pass": true,
  "sim_time_ns": null,
  "pass_markers": 0,
  "fail_markers": 0
}
```

把文本改为“terminated unexpectedly without a TEST verdict”仍为 `valid=true`。根因是 parser把 `exit:0 + 未匹配到错误` 当成通过，而不是要求明确完成和test verdict。

### 4.4 Coverage parser fabricated PASS

给 `parse_cov.py` 提供四项100%的最小report，同时sim log不含任何PASS/FAIL marker，当前 `_tests_from_sim_log()` 自动生成：

```json
{"name":"regression","status":"pass"}
```

最终 `valid=true, meets_target=true`。这是确定性false-green，不是理论风险。

### 4.5 Verilator masked failure

当前 rendered shell在simulation后保存 `rc_sim`，但最后执行 `echo`，shell本身以0退出；parser又不解析phase rc。构造日志：

```text
Coverage: 100.0 %
TEST PASS
Segmentation fault
exit:139
VERILATOR_RUN_COMPLETE
exit:0
```

配合100% summary，当前 parser输出：

```json
{
  "valid": true,
  "meets_target": true,
  "tests": [{"status":"pass"}]
}
```

因此 runner必须返回结构化phase status，parser不得从混合日志猜最终process结果。

### 4.6 Jasper current path 与 official path

当前 runner执行：

```text
jaspergold -worker_thread 1 -f <rtl-file-list> -tcl <deck>
```

live 2026.03立即返回：

```text
Unrecognized switch "-worker_thread"
```

即使修正CLI，当前 Tcl fresh session先执行 `clear`，返回 `No design modules are defined`并退出。后续 `read_file/include/check_cov/report_properties`未得到有效执行。

服务器 `jg -help` 给出的app入口是 `-fpv/-cdc/-superlint`，headless需 `-batch`或`-no_gui`。清除会干扰Jasper session server的lowercase proxy变量后，运行安装包官方 `FPV_verilog_sva_example.tcl`：

- `jg -fpv -batch -no_wait -proj <isolated-project> -tcl <official-example>`；
- 成功checkout `jasper_papp`；
- 10/10 assertions proven；
- 63/63 covers covered；
- unknown/error为0；
- session rc=0。

安装包official example使用：

```tcl
analyze -verilog <rtl files>
analyze -sva <property files>
elaborate -top <top>
clock <clk>
reset <reset expression>
get_design_info
prove -all
report
```

结论：Jasper FPV app和license可用；当前harness deck/CLI不可用。`VERSION_MISMATCH`不是唯一preflight，必须增加app/license/headless/proxy/minimal-proof smoke。

### 4.7 Test gate zero-evidence bypass

当前 gate输入：

```json
{
  "functional_coverage": 0,
  "code_coverage": {"line": 0, "branch": 0, "toggle": 0},
  "tests": [],
  "coverage_waiver": {"authorized": true, "reason": "self asserted"},
  "lessons_declined": {"reason": "none"}
}
```

得到 `pass=true, 6/6 checks passed`。机制：

1. `_cov_or_waiver`让一个boolean绕过四个覆盖率检查；
2. `all([])` 返回true；
3. gate不先跑JSON Schema；
4. gate不校验test数量、required test IDs、sim/formal/process evidence、inputs或candidate。

现有17个gate regression tests全部通过，但没有覆盖该负例。

### 4.8 Existing report reality failure

`designs/chiplet_example/test_report.json`：

- schema validation PASS；
- 三条 `inputs[].path` 均指向不存在的 `designs/chiplet/...`；
- functional/line/branch/toggle实值为80/81.8/64.9/28.9；
- `coverage_waiver.authorized=true`使四项technical coverage check全部PASS；
- 当前仅因缺少lesson而gate失败；补一条lesson shape后technical false-green将被放行；
- report内部还存在78.3与80.0、defect已修复与未修复等相互冲突叙述。

这证明schema shape、gate boolean和artifact reality必须分层验证。

### 4.9 GPGPU plan/TB live probe

对当前 `gpgpu_chiplets` 输入直接执行现有scripts：

```text
bb-create-verif-plan/run_gen_plan.py
  status=pass
  test_scenarios=0
  coverage_goals=4

bb-generate-tb/render + run_gen_tb
  status=complete
  engine=xcelium
  ports_connected=0
```

生成的TB：

- 只有一个 `clk` 与 `rst_n`；
- 没有四个500 MHz异步root及对应reset；
- 没有top实际ports；
- 没有test、checker、monitor、scoreboard、coverage或formal bind；
- 不是UVM，却被skill描述为UVM；
- 只有100 cycle smoke和 `$finish`。

根因不是模型没有“补细节”，而是 deterministic generator没有正确输入模型和输出契约。

## 5. 严重度排序问题清单

### 5.1 P0：计划编译链不消费权威输入

`bb-create-verif-plan` 文档宣称读取：

- `mas/verif_plan_seed.md`；
- MAS interfaces/clock_domains/FSM；
- prior knowledge；
- REQ IDs。

实际 `run_gen_plan.py` 只把 `mas.json` 交给 `render_plan_py.py`；后者只读取top-level `features/interfaces`。对当前18-module MAS，这两个字段为空。它不读取：

- 75-SYS `requirement_traceability.yaml`；
- `verif_plan_seed.md`；
- 18个module MAS文件；
- interface YAML；
- 9-entry CDC matrix；
- no-UVM ADR；
- DFT/JTAG requirement；
- six E2E scenarios；
- property obligations；
- frozen/editable ownership。

parser也不验证skill承诺的六个section，只统计 `Test Scenario` 和 `Coverage Goals`。0 scenario仍pass。

修复原则：验证计划必须有machine-readable canonical form，Markdown只作为generated view。plan compiler必须fail-closed，不能依赖agent自由补写。

### 5.2 P0：TB合同与实现完全不一致

文档承诺：

- SystemVerilog/UVM TB；
- base/per-FTP sequence；
- covergroup；
- test_cases映射；
- MAS/RTL接口自动连接；
- Xcelium lint。

实际只生成一个smoke module。`assets/*.tmpl`并未形成完整generator pipeline。更严重的是：

- `_collect_ports`能读flat ports或interfaces，但`render_tb_py`不保留flat ports；
- MAS top-level interfaces为空；
- generator硬编码`.clk/.rst_n`；
- 多时钟、reset polarity、inout/interface/modport、array/struct/DPI/VIP均无模型；
- 无checker的 `$finish` 被Xcelium parser接受为valid；
- C++ skeleton的functional coverage只是可手改printf。

在修复前，`bb-generate-tb`只能称为smoke scaffold，不得称验证环境生成器或signoff path。

### 5.3 P0：违反 no-UVM architecture decision

`gpgpu_chiplets/arch_spec/design_notes.md` ADR-009已接受并冻结：

```text
directed tests + scoreboard + SVA + Jasper formal + coverage
NOT UVM
```

idea也将full UVM列为deferred/banned baseline。当前agent却：

- 默认描述为SystemVerilog/UVM；
- Xcelium renderer无条件加 `-uvm`；
- command重复UVM声明；
- 实际generator又不生成UVM。

这同时违反architecture和evidence honesty。正确方案不是强行引入UVM，而是让project method profile成为contract authority。未来只有ADR reversal后才能启用UVM profile。

### 5.4 P0：动态仿真缺少三重完成证据

可信dynamic test至少需要：

1. process evidence：每phase rc、signal、timeout、tool path/version；
2. completion evidence：compile/elab/sim明确完成、结果文件存在、test ID一致；
3. semantic evidence：checker结果、assertion/fatal计数、expected observation满足。

当前只依赖日志regex和尾部 `exit:N`。`set -uo pipefail`不含`-e`，尾命令可掩盖工具失败。parser不要求PASS marker、sim time或completion。必须改为runner先写typed job report，parser只转换tool-native report，不判断不存在的事实。

### 5.5 P0：Formal默认开启只是prompt声明

当前agent用“RTL是否含 `assert property`”决定formal。该策略：

- 漏掉独立SVA/bind deck；
- 漏掉宏展开/conditional compile后的properties；
- 无法区分assert/assume/cover；
- 无法区分must-prove和advisory；
- 不审计clock/reset/assumption；
- 当前runner本身不可执行；
- `test_report.formal`可完全缺失；
- gate不检查formal。

`gpgpu_chiplets`当前只有CBB SVA bind资产和大量MAS property obligations，没有完整system property implementation/report。因此seed中“following invariants are proven”与`verified_count=0`、formal目录无proof report冲突，应在plan compile时改成“must be proven / target-not-demonstrated”。

### 5.6 P0：Waiver授权模型不可接受

当前artifact内的：

```json
{"coverage_waiver":{"authorized":true}}
```

由生成同一artifact的agent自行填写，即可绕过全部coverage gate。它没有：

- 外部waiver ID；
- approver allowlist；
- scope/object/metric；
- expiry/review date；
- evidence/rationale digest；
- issue/debt closure；
- signature或immutable ledger；
- 禁止覆盖required functional bins的规则。

OpenTitan等公开DV方法允许经过分析的coverage exclusion/waiver，但不允许未审计的blanket bypass。当前agent正文又写“不得waive”，与schema/gate相互矛盾。目标架构应支持细粒度、可审计、不能自授权的exclusion，而不是两个极端。

### 5.7 P0：Input freshness只停留在prompt

agent入口要求重算 `rtl_artifact.outputs[]`，但：

- 没有统一preflight script；
- test report通常只hash `rtl_artifact.json`和sim log，不绑定全部RTL source set；
- schema不要求candidate identity；
- gate不核验path existence/digest；
- release前不重算；
- Bash可改RTL/TB并绕过Write/Edit hook；
- stable `test_report.json`可手写覆盖。

必须把RTL source manifest digest、plan digest、TB/formal source digest和profile digest共同形成 `verif_candidate_id`。

### 5.8 P1：Engine selection耦合错误

当前“IMC是否存在”决定整个TB语言和sim engine：

```text
IMC present -> Xcelium + SV/UVM
IMC absent  -> Verilator + C++
```

这是错误抽象。IMC是coverage analysis capability，不是functional simulator selector。它导致：

- 同一设计因report tool安装状态改变TB语言；
- 两条路径并非同一stimulus/checker语义；
- Xcelium的full SV能力被无关地丢弃；
- Verilator coverage被当成Xcelium coverage的drop-in；
- 无法在Xcelium functional + Verilator scoped code coverage组合时表达claim边界；
- 无法对CBB unit、system integration、formal、KPI选择不同最合适engine。

目标应是profile-driven job matrix，不是单一global engine switch。

### 5.9 P1：Coverage百分比缺少denominator与backend

当前schema只保存三个float。缺少：

- covered/total；
- metric definition；
- scope/hierarchy；
- included/excluded sources/instances/signals；
- compile instrumentation config；
- test merge set；
- passing-only merge规则；
- backend/tool/version；
- database digest；
- reset/time-zero处理；
- per-direction toggle；
- FSM/assertion/expression/functional bins；
- exclusion provenance。

因此同样的90%可能来自完全不同的scope，不能比较或gate。

### 5.10 P1：项目覆盖率profile自相矛盾

当前至少有三套数字：

| 来源 | functional | line | branch | toggle |
| --- | ---: | ---: | ---: | ---: |
| agent/gate/synthesis entry | 100 | 100 | 95 | 90 |
| generator/template旧值 | 90 | 90 | 85 | 80 |
| `gpgpu_chiplets` seed §7 | 目标表达为100 SYS map；wrapper code target | 90 | 80 | 70 |

command还写“四项全部100%”。在没有single profile authority前，任何数字都不应被parser hardcode。plan compiler遇到冲突必须阻断并列出来源，不能自行选最大或最小值。

### 5.11 P1：Requirement mapping与verification closure混淆风险

`requirement_traceability.yaml`正确声明75/75仅表示mapped、verified=0、closed=0，但当前plan generator不读取它。现有test schema只提供可选 `traceability.req_coverage_pct`，没有逐REQ状态。

目标状态必须分离：

```text
mapped
implemented
test_or_property_implemented
executed
passed_or_proven
coverage_observed
closed
```

PPA/PKG/KPI/DFT manufacturing类requirement不得被RTL simulation report误关闭。每个domain按traceability中的evidence path进入不同report，verification stage只关闭自身claim scope。

### 5.12 P1：CBB pre-verified状态尚未达到排除条件

当前CBB report显示：

- 10项unit test PASS；
- functional 59/59 = 100%；
- line 91.9%；
- branch 90.2%；
- toggle 46.3%；
- `ready_for_synth=false`；
- bound SVA execution仍open。

该report比canonical test report更诚实，但schema不兼容，且按当前strict gate不能作为accepted pre-verified evidence。因此system coverage不能仅凭“CBB已有unit tests”就排除其内部denominator。需要profile-specific acceptance或明确的reviewed exclusion。

### 5.13 P1：Run artifact不是immutable bundle

当前多处写入：

- `sim_results/cov_work/`；
- `coverage.json`；
- `test_report.json`；
- `formal/jg_<stamp>.*`；
- TB stable paths。

这容易造成并行seed collision、旧coverage混入、report与script/log错配。项目已有 `runs/<run_tag>/{manifest,scripts,log,report,data,work}` contract，但verification skills未使用。

### 5.14 P1：Hooks没有verification-specific enforcement

当前存在PD/synthesis stage report和fan-in hooks，但verification没有：

- `bba-verif-*` spawn policy；
- verification write-scope hard block；
- verification stage report schema hook；
- test report fan-in hook；
- ready-for-synth evidence hook；
- approved runner Bash policy。

lesson hook在producer artifact不存在时选择allow，不能承担release integrity职责。

### 5.15 P1：同一agent自写、自评、自放行

当前agent既：

- 补plan；
- 生成/修改TB；
- 解释失败；
- 决定是RTL bug、TB bug、arch gap还是unreachable；
- 添加coverage stimulus；
- 决定waiver/escalation；
- 写最终report和handoff。

这会产生confirmation bias和上下文污染。尤其coverage closure时，编写coverage model的人也决定“100%是否完整”。目标架构必须保留独立coverage/release auditor。

### 5.16 P2：Local-learning与technical signoff耦合

经验回写有价值，但“是否写lesson”不应决定设计是否技术上通过，也不应使技术失败变成通过。建议：

- technical evidence gate：不可绕过；
- verification quality gate：不可被lesson替代；
- knowledge hygiene gate：独立policy，可阻止workflow completion但不改technical verdict；
- lesson必须引用真实finding/artifact/candidate，不能从自由叙述写回。

## 6. 是否需要拆分：判定标准与边界

### 6.1 拆分是必要的，但拆分不是首要修复

当前 agent 同时跨越 specification interpretation、environment discovery、testbench authoring、dynamic regression、formal、coverage closure、defect triage、waiver、release 和 learning 十类职责。其复杂度已经超过单一上下文可以稳定维持的范围，具体表现为：

- 同一术语在 agent、command、skill、schema 和 project seed 中出现不同定义；
- 同一 agent 既生产 evidence 又解释 evidence，无法形成独立复核；
- Xcelium、JasperGold、Verilator 的命令语义同时驻留在 prompt 中，版本差异容易被记忆或旧模板覆盖；
- 一次回归产生的大量日志挤占架构、requirement 和 coverage intent 的上下文；
- 修复一个 test package 时可能误改另一个 package 或顶层架构；
- 串行执行所有工具，不能利用 test package、seed 和 formal partition 的天然并行性；
- 任一工具失败都可能污染最终自然语言结论，而不是形成局部、可重试的 typed failure。

因此需要拆分。不过，subagent 只是隔离上下文与权限的手段，不是可信度来源。P0 parser/gate/candidate 问题必须在多 agent fan-out 前完成，否则只会并行制造更多 false-green artifact。

### 6.2 拆分粒度判据

每个 worker 应同时满足以下条件：

1. 有单一、可命名的工程职责；
2. 输入可以由 JSON Schema 完整约束；
3. 输出可以由 deterministic validator 判定；
4. write scope 与其他 worker 尽量不重叠；
5. 失败可以局部重试，不要求重放整条流程；
6. 其结论不依赖自己刚刚编写的 release verdict；
7. 工具日志可以在有限上下文中审阅；
8. 并行执行不会写入同一个 work database 或 stable artifact。

### 6.3 不建议继续细拆为“每个 test 一个 agent”

test 是 regression scheduler 的 job，不应默认成为 agent。每个 test/seed 都启动 Claude subagent 会引入高昂上下文成本、非确定性调度和难以复现的失败解释。合理边界是：

- agent 负责编译 test intent、编写或审查一个职责闭合的 test package；
- deterministic scheduler 负责把 package 展开成 test × seed × tool jobs；
- deterministic runner 负责命令、退出码、timeout、resource lock、日志和 manifest；
- agent 只在失败聚类后审查最小 evidence packet，不逐条“观看”所有日志。

### 6.4 保持为脚本而非 agent 的职责

以下工作不得交给 LLM 自由判断：

- path resolution、source manifest 生成与 digest；
- JSON Schema 验证和 `additionalProperties=false` 检查；
- job matrix 展开、seed 生成和去重；
- command rendering、shell quoting、timeout 与 process return code 捕获；
- license/resource semaphore；
- UCD/UCIS database merge 与 backend compatibility 检查；
- parser verdict、numerator/denominator 计算；
- waiver ledger 的有效期、scope 和 approver 检查；
- requirement closure 状态迁移；
- final report assembly、candidate promotion 和 immutable copy；
- event journal、state compare-and-swap 与 retry budget。

## 7. 权威资料对目标架构的约束

### 7.1 Claude Code subagent 与 hook 约束

Claude Code 官方文档说明 subagent 运行在独立上下文，可配置 tools、permission 与 model；当前服务器 `2.1.195` 已高于引入 nested subagent 的 `2.1.172`。这支持 coordinator 通过 `Agent` 工具并行委派 worker，但需要接受以下工程约束：

- coordinator 必须显式拥有 `Agent`，当前 `bba-guru-verification` tools 列表没有它；
- worker 默认不应拥有 `Agent`，避免无界递归；
- nested subagent 的 `Agent(type)` allowlist 不能单独作为安全边界，应由 `PreToolUse` hook 校验 caller、target agent、stage 和 candidate；
- hook matcher 在当前版本应按精确名称维护并配套 fixture，不依赖宽泛前缀猜测；
- context isolation 不等于 filesystem isolation，write scope 仍需 hook 和脚本双重 enforcement；
- hook failure、timeout 和 malformed JSON 必须 fail closed 于 promotion，不得静默 allow。

依据：Claude Code [subagents](https://code.claude.com/docs/en/sub-agents)、[hooks](https://code.claude.com/docs/en/hooks) 与 [v2.1.172 release](https://github.com/anthropics/claude-code/releases/tag/v2.1.172)。

### 7.2 Cadence verification tool 约束

Cadence 将 Xcelium 定位为 simulation/testbench verification 平台，将 Jasper 定位为 formal/static verification platform；vManager 提供 plan、metrics、regression 和 closure 管理能力。由此得到的 harness 原则是：

- dynamic simulation 与 formal 是互补 evidence，不得用一个 backend 的“100%”代替另一个；
- harness 应复刻 plan-to-metric-to-closure 的数据契约，而不是把 IMC 文本百分比当作完整 verification model；
- 产品页所述能力不代表本机 app/license 可用，env probe 必须记录实际 binary、version、app checkout 和 smoke result；
- formal property 的 proven/covered 状态必须来自机器 report，而不是 agent 读取 console 后概括；
- regression manager 能力若未部署，应由本地 deterministic scheduler 提供最小可复现替代，而不是在 prompt 中假装存在。

依据：Cadence [Xcelium Logic Simulation](https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html)、[Jasper Verification Platform](https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform.html) 与 [vManager](https://www.cadence.com/en_US/home/resources/datasheets/vmanager-ds.html)。

### 7.3 标准与社区实践约束

IEEE 1800 定义 SystemVerilog 语言语义；Accellera UCIS 定义 verification coverage interoperability 的标准数据模型方向。OpenTitan 的 DV methodology 和 testplanner 展示了 testplan、testpoints、tests、functional coverage 与 regression result 的显式映射。Verilator 官方文档则明确其 coverage、simulation 和限制应按该 backend 自身语义处理。

因此本 harness 应：

- 以 structured testplan 为 source of truth；
- 保留 backend/tool/version/scope，不做来源不明的百分比拼接；
- 把 tests、covergroups、assertions 和 requirements 建立 many-to-many trace；
- 对未执行、unsupported 和 excluded 使用独立状态，不折算为 pass；
- 将 Verilator 用于其适用的 package-level fast loop/code coverage，不能把结果无条件等同 Xcelium full-system semantics。

依据：[IEEE 1800-2023](https://standards.ieee.org/ieee/1800/7743/)、[Accellera UCIS](https://www.accellera.org/downloads/standards/ucis)、OpenTitan [DV methodology](https://opentitan.org/book/doc/contributing/dv/methodology/index.html) 与 [testplanner](https://opentitan.org/earlgrey_1.0.0/book/util/dvsim/doc/testplanner.html)、Verilator [coverage guide](https://verilator.org/guide/latest/exe_verilator_coverage.html)。

## 8. 目标架构总览

### 8.1 1+7 topology

```mermaid
flowchart TD
    U["/bba-guru-verification"] --> C["bba-guru-verification coordinator"]
    C --> V0["deterministic preflight"]
    V0 --> K["bba-verif-contract"]
    V0 --> E["bba-verif-env"]
    K --> A1["bba-verif-test-author: package A"]
    K --> A2["bba-verif-test-author: package B..N"]
    E --> A1
    E --> A2
    A1 --> R["bba-verif-regression"]
    A2 --> R
    K --> F["bba-verif-formal"]
    E --> F
    R --> CV["bba-verif-coverage"]
    F --> CV
    CV --> L["bba-verif-release"]
    K --> L
    E --> L
    L --> C
    C --> O["accepted report or typed block"]
```

七类 worker 的定位如下：

| Worker | 核心问题 | 主要输出 | 明确禁止 |
| --- | --- | --- | --- |
| `bba-verif-contract` | 验什么、按什么 profile、何时算关闭 | compiled plan、requirement/metric map、work packages | 写 TB、运行 EDA、放行 |
| `bba-verif-env` | 当前服务器能可靠运行什么 | capability manifest、smoke evidence、resource policy | 用产品宣传代替 probe |
| `bba-verif-test-author` | 某个 package 如何被激励和检查 | TB/formal source patch、package manifest、self-tests | 改 frozen RTL、签署 coverage closure |
| `bba-verif-regression` | dynamic jobs 是否真实执行并通过 | job results、logs、databases、failure clusters | 编造 test verdict、修改 RTL/TB |
| `bba-verif-formal` | must-prove properties 的真实状态 | property results、proof reports、counterexamples | 把 not-run/unknown 当 proven |
| `bba-verif-coverage` | coverage 是否完整、可比、可追踪 | metric ledger、holes、closure proposal | 自批 waiver、混合 backend denominator |
| `bba-verif-release` | 同一 candidate 是否满足 promotion contract | release decision、canonical report、handoff | 编写 stimulus、修改输入、忽略 stale evidence |

### 8.2 三条相互独立的控制平面

目标 harness 不应只维护一个“验证状态”，而应分为：

1. **Control plane**：state machine、event journal、spawn/fan-in、retry、resource lock；
2. **Evidence plane**：source manifest、commands、exit codes、logs、databases、parsed reports、digests；
3. **Knowledge plane**：failure pattern、gotcha、decision、lesson candidate 与 reviewed wiki entry。

技术 promotion 只读取 control/evidence plane。Knowledge plane 可以接收已通过 provenance validator 的 finding，但不得回写 technical verdict。

### 8.3 Candidate identity

建议使用两个层次的不可变标识：

```text
rtl_candidate_id = digest(
  normalized RTL source manifest,
  include directories,
  defines,
  parameters,
  generated-source manifests,
  architecture freeze/ADR ids
)

verif_candidate_id = digest(
  rtl_candidate_id,
  verification_profile,
  compiled plan,
  TB/formal source manifests,
  tool capability manifest,
  exclusion/waiver ledger snapshot
)
```

任何 source、define、parameter、property、checker、coverage model、profile 或 approved waiver 变化都必须生成新 `verif_candidate_id`。工具重跑但输入不变可使用新的 `run_tag`，不能原地覆盖旧 run。

### 8.4 状态机

```text
NEW
  -> PREFLIGHTED
  -> CONTRACT_COMPILED
  -> ENV_QUALIFIED
  -> AUTHORING_READY
  -> DYNAMIC_COMPLETE
  -> FORMAL_COMPLETE
  -> COVERAGE_REVIEWED
  -> RELEASE_AUDITED
  -> ACCEPTED
```

所有阶段还允许：

```text
BLOCKED_INPUT | BLOCKED_TOOL | FAILED_TECHNICAL |
FAILED_INFRA | PARTIAL | CANCELLED | SUPERSEDED
```

禁止从 `PARTIAL/UNKNOWN/NOT_RUN/TOOL_ERROR` 直接迁移到 `ACCEPTED`。重试形成新 event 和 attempt，不改写历史 event。

## 9. Coordinator 详细契约

### 9.1 职责

重构后的 `bba-guru-verification` 只负责：

1. 解析用户入口参数并调用 deterministic preflight；
2. 创建 `verification_flow_state.json` 与 append-only event journal；
3. 按 state 和 dependency graph spawn 允许的 worker；
4. 将每个 worker 的 typed envelope 交给 schema validator；
5. 在独立 package 间 fan-out，在依赖点 fan-in；
6. 控制 retry budget、timeout、resource quota 和 escalation；
7. 只接受 release worker 签发的 canonical decision；
8. 向用户呈现 accepted report 或精确 blocking condition；
9. 在成功或明确失败后请求 knowledge capture evaluator，而不是直接写 wiki。

### 9.2 权限

建议 frontmatter：

```yaml
name: bba-guru-verification
model: sonnet
tools:
  - Read
  - Grep
  - Bash
  - Agent
  - TaskCreate
  - TaskUpdate
  - TaskList
```

coordinator 不拥有 `Write/Edit`。所有状态变更通过批准的 state/event scripts；所有 worker 输出通过 stage writer 写入其 run directory。`Bash` 仅允许调用 approved harness scripts 和只读检查命令，禁止借 shell 绕过 write scope。

### 9.3 Spawn policy

`PreToolUse` 对 `Agent` 至少验证：

- caller 正是 `bba-guru-verification`；
- target 在七类 allowlist；
- 当前 stage 允许该 target；
- prompt 中的 `candidate_id/run_tag/package_id` 与 state 一致；
- 同一 package/stage 没有 active attempt；
- 并发数、Xcelium/Jasper license semaphore 和 workspace lock 未超限；
- worker prompt 只通过路径引用 typed input，不内嵌可被自由改写的“已通过”结论。

### 9.4 Coordinator 不做的事

它不得：

- 根据日志片段自行宣布 PASS；
- 直接修改 RTL、TB、SVA、plan 或 report；
- 把 worker 自述当作 evidence；
- 在未通过 fan-in validator 时推进 state；
- 为覆盖率缺口创建自授权 waiver；
- 因 token、license 或时间耗尽而将 incomplete 标记为 passed；
- 在同一次 attempt 中改变 profile 阈值。

## 10. 七类 Worker 的详细设计

### 10.1 `bba-verif-contract`

**目的**：把 human-authored idea/MAS/ADR/seed/traceability/RTL manifest 编译为唯一的 machine-readable verification contract。

输入：

- architecture/RTL freeze 与 change authority；
- `mas.json` 及其 digest；
- requirement traceability；
- accepted ADR；
- project verification seed；
- RTL elaboration/source manifest；
- selected verification profile。

输出：

- `verification_plan.json`；
- `verification_plan.md`（由 JSON deterministic render）；
- `requirement_verification_map.json`；
- `verification_work_packages.json`；
- `contract_diagnostics.json`。

必须检查：

- 每条 in-scope requirement 至少映射到 test、property、checker、coverpoint 或 analysis evidence；
- DFT/manufacturing/PPA/package 等非本 stage claim 明确标记 evidence owner，不误计为 RTL dynamic closure；
- no-UVM ADR 覆盖通用默认值；
- frozen GPGPU core 和 DRAM/top-level change authority 被写入 package policy；
- four-clock/reset/CDC、JTAG/DFT、AXI/HIPI、DRAM stack 和六条 E2E flow 不得因 generator 缺少专用字段而消失；
- threshold 冲突以 `BLOCKED_INPUT` 返回，禁止自行取值。

权限：只读 design inputs；只能通过 contract writer 写 `runs/<run_tag>/contract/*`。

完成条件：schema PASS、all input digests resolved、零 unresolved critical contradiction、work package coverage 完整。

### 10.2 `bba-verif-env`

**目的**：证明“服务器当前用户、当前 shell、当前版本和当前 license”能运行 profile 所需工具。

输入：compiled contract、tool policy、server environment policy。

输出：

- `verification_capability_manifest.json`；
- 每个 backend 的 smoke job envelope；
- resource/license policy；
- native-tool identity evidence。

必须记录：

- resolved executable realpath、version、environment setup digest；
- Python 必须为 `/home/s8/Babel/.venv/bin/python`；
- Verilator 必须为 `/home/s8/.local/bin/verilator`；
- Icarus 必须为 `/home/s8/.local/bin/iverilog`；
- Xcelium compile/elaborate/sim smoke 和 coverage database 生成；
- Jasper app/batch smoke、license checkout 和至少一条 toy property 的 proven report；
- IMC command/API 是否实际可用，若不可用则 profile 如何降级或阻断；
- proxy/env sanitation policy，特别是 Cadence license/tool 对大小写 proxy 变量的影响。

`binary exists` 不等于 `qualified`；必须使用 structured smoke test。产品页能力或历史 wiki 记录不能替代本次 capability manifest。

### 10.3 `bba-verif-test-author`

**目的**：针对一个不相交的 work package 实现 stimulus、checker、reference model、assertion、coverage model 和 package-level tests。

输入：package contract、interface inventory、change authority、coding policy、qualified backends。

输出：

- scoped source patch；
- `test_package_manifest.json`；
- test/sequence/checker/coverage/property inventory；
- local compile/lint/self-test result；
- requirement-to-implementation delta；
- unresolved architecture question，不自行猜测。

关键约束：

- 一个实例只能写自己的 package directory；
- 不得改 frozen GPGPU core 或核心参数；
- DRAM RTL black-box architecture 可按用户授权修改，但必须遵循 contract 的 3D stack + TSV 和已冻结容量/profile；
- no-UVM profile 下不得引入 UVM class hierarchy；
- checker 必须产生 machine-readable verdict marker，不能只依赖 `$display` 文本；
- test 必须有 finite timeout/watchdog；
- random test 必须记录 seed，directed test 也应有 stable test id；
- coverage model 的 bins/exclusions 必须可枚举，不能只有目标百分比。

该 worker 不决定最终 coverage 是否关闭，也不写 canonical report。

### 10.4 `bba-verif-regression`

**目的**：审查并启动 deterministic dynamic scheduler，聚类失败并形成可重试的 run evidence。

输入：accepted test package manifests、job matrix、capability manifest、candidate id。

输出：

- `regression_manifest.json`；
- 每个 job 的 `job_result.json`；
- compile/elaboration/simulation logs；
- coverage database references；
- `failure_clusters.json`；
- `dynamic_fanin.json`。

每个 job 的最低字段：

```json
{
  "job_id": "...",
  "test_id": "...",
  "seed": 7,
  "backend": "xcelium",
  "tool_version": "26.03-a081",
  "candidate_id": "...",
  "command_digest": "...",
  "started_at": "...",
  "ended_at": "...",
  "timeout_s": 1800,
  "process_return_code": 0,
  "compile_status": "pass",
  "elaboration_status": "pass",
  "simulation_status": "pass",
  "test_verdict": "pass",
  "coverage_db": {"path": "...", "digest": "..."}
}
```

任何字段缺失、timeout、signal termination、fatal marker、unknown verdict、candidate mismatch 都不能成为 pass。worker 可以提出失败分类，但 parser 的原始 typed status 不得被自然语言覆盖。

### 10.5 `bba-verif-formal`

**目的**：运行 formal job partitions 并对 must-prove、cover、assumption、vacuity 和 unreachable claim 给出完整机器证据。

输入：property manifest、formal file list、clock/reset contract、capability manifest、candidate id。

输出：

- rendered Tcl 与 command manifest；
- analyze/elaborate/setup status；
- per-property result；
- proof engine/runtime/depth；
- counterexample references；
- assumption and constraint inventory；
- vacuity/unreachability diagnostics；
- `formal_fanin.json`。

per-property 状态至少包括：

```text
proven | falsified | covered | unreachable | undetermined |
bounded | vacuous | disabled | not_run | tool_error
```

`must_prove=true` 的 property 只有 `proven` 可满足 gate；cover property 只有 `covered` 满足 cover goal。不得只报告 proven_count 而丢失全集 denominator。任何新增 assumption 都必须改变 candidate 或形成受审 decision。

### 10.6 `bba-verif-coverage`

**目的**：独立复核 metric completeness、scope、denominator、exclusion、requirement closure 和 remaining holes。

输入：contract、dynamic/formal fan-in、coverage databases、test package manifests、approved waiver ledger。

输出：

- `coverage_metric_ledger.json`；
- `coverage_holes.json`；
- `requirement_closure.json`；
- `coverage_closure_proposal.json`。

每个 metric 不能只有百分比，至少要保存：

```json
{
  "metric_id": "line:top/u_ctrl",
  "kind": "line",
  "backend": "xcelium-imc",
  "tool_version": "26.03",
  "scope": "gpgpu_chiplet_top/u_ctrl",
  "covered": 917,
  "total": 1000,
  "excluded": 23,
  "effective_total": 977,
  "value_pct": 93.8588,
  "database_digest": "...",
  "exclusion_ids": ["EXC-..."],
  "status": "below_target"
}
```

coverage worker 不得写 TB/SVA，也不得批准自己提出的 exclusion/waiver。它必须把“缺 test”“缺 coverpoint”“unreachable”“tool unsupported”“architecture ambiguity”区分开。

### 10.7 `bba-verif-release`

**目的**：作为独立 release auditor，对同一 candidate 的完整 fan-in 做 fail-closed promotion。

输入：所有 stage envelopes、state/events、source manifests、waiver ledger、profile 和 canonical schemas。

输出：

- `verification_release_report.json`；
- `test_report.json`；
- `test_report.md`；
- `handoff_manifest.json`；
- `release_decision.json`。

它必须复算而不是相信：

- 所有 required artifact 的 digest 和 candidate binding；
- 所有 required job 的终态与全集数量；
- dynamic/formal/coverage fan-in completeness；
- requirement closure 的 evidence owner；
- waiver/exclusion authorization、expiry 与 scope；
- stale/mixed-run detection；
- synthesis handoff 所需的 SDF/activity/test-mode/clock-reset evidence 是否存在。

它只能输出 `accepted` 或具体 typed blockers。不存在“best effort pass”“报告看起来完整”或由 agent 主观覆盖 gate 的路径。

## 11. Verification profile 与方法学

### 11.1 Profile 是唯一阈值与方法 authority

新增 `verification_profile.schema.json`，所有阈值、required backend、required evidence、formal policy、coverage scope、waiver policy 和 project methodology 只从 profile 读取。agent、command、skill 和 parser 不再内嵌 100/95/90 等数字。

建议至少提供：

| Profile | 用途 | Dynamic | Formal | Coverage gate |
| --- | --- | --- | --- | --- |
| `unit-fast` | 单模块快速迭代 | native Verilator，可选 Icarus sanity | targeted，可选 | package target，不作系统放行 |
| `block-cadence` | block signoff candidate | Xcelium required | must-prove set required | functional/code/assertion profile |
| `subsystem-cadence` | chiplet/subsystem integration | Xcelium multiseed | protocol/control formal | interface、CDC、scenario closure |
| `system-gpgpu-no-uvm` | 当前 `gpgpu_chiplets` | Xcelium directed + scoreboard + SVA | Jasper required for must-prove | SYS plan + E2E + scoped code metrics |
| `synth-handoff` | 进入 synthesis 前 | accepted system profile evidence | required formal zero blocker | exact release contract |

Icarus/Verilator 是当前用户 `s8` 原生安装工具，只有 profile 明确允许时才能作为对应 job backend。它们不能自动替代 Xcelium/Jasper signoff requirement。

### 11.2 `system-gpgpu-no-uvm` 的确定方法

项目已有 accepted no-UVM ADR，因此推荐：

- SystemVerilog module/interface-based TB；
- directed scenario + constrained parameter sweep；
- cycle/transaction scoreboard；
- protocol monitor/checker；
- SVA dynamic bind + Jasper FPV；
- Xcelium 为 full-system authoritative dynamic backend；
- Verilator 用于可支持的 leaf/wrapper fast loop 和独立 code-coverage feedback；
- coverage 数据按 backend 保留，不把 Verilator line/toggle 与 Xcelium/IMC denominator 合并；
- future UVM profile 若被正式 ADR 接受，另建 profile，不在当前 agent prompt 中“默认升级”。

### 11.3 Test verdict contract

每个 simulation testbench 必须通过独立 result channel 产生结构化结果。例如由 DPI、JSONL writer 或严格 marker protocol 输出：

```text
BB_TEST_BEGIN test_id=<id> seed=<n> candidate=<id>
BB_CHECK name=<checker> status=pass count=<n>
BB_TEST_END verdict=pass errors=0 warnings=<n> sim_time_fs=<n>
```

runner 还必须独立捕获 process return code。只有同时满足以下条件才可 `test_verdict=pass`：

1. compile pass；
2. elaboration pass；
3. process return code 为 0；
4. 无 fatal/crash/license/tool-error marker；
5. `BB_TEST_BEGIN` 与 `BB_TEST_END` 唯一且 id/candidate 一致；
6. watchdog 未触发；
7. checker error count 为 0；
8. required output artifact 存在且 digest 可读。

`$finish` 只能表示 simulation 正常结束，不能单独表示 test pass。

### 11.4 Dynamic、formal 与 static 的责任边界

| Claim | 主要方法 | 补充方法 | 不充分证据 |
| --- | --- | --- | --- |
| arithmetic/data correctness | scoreboard/directed-random dynamic | local assertions/formal lemmas | line coverage |
| AXI/HIPI protocol | monitors/assertions, protocol scenarios | Formal VIP/targeted FPV | transaction count |
| clock/reset crossing | dedicated CDC/RDC analysis + assumptions review | dynamic reset/clock perturbation, SVA | nominal multiclok sim |
| deadlock/liveness | bounded/unbounded formal + watchdog scenarios | stress regression | simulation timeout alone |
| JTAG debug access | TAP sequence + register/readback checker | protocol assertions | pin toggle |
| DFT structural readiness | synthesis/DFT structural report | RTL scan/test-mode assertions | RTL functional test alone |
| DRAM model behavior | reference model + boundary/error scenarios | controller properties | memory line coverage |
| performance/KPI | cycle-accurate counters under frozen workload | analytical bounds | functional PASS |

CDC/RDC、lint、DFT structural 和 PPA evidence 不应被塞进一个 generic simulation percentage。它们可以在 verification release 中作为 required external evidence reference，但由对应专业 stage 产生。

### 11.5 Coverage policy

coverage gate 应由四层组成：

1. **Plan closure**：required testpoints 是否有 implemented/executed/passed evidence；
2. **Functional/assertion coverage**：显式 bins/properties 的 covered denominator；
3. **Code coverage**：line/branch/toggle/FSM/expression，按 scope 和 backend；
4. **Requirement closure**：每条 requirement 的 evidence 是否满足 owner-specific rule。

百分比只是一种 derived metric，不能覆盖 `critical hole count > 0`。推荐 gate 表达：

```text
required_tests_failed == 0
required_tests_not_run == 0
critical_testpoints_uncovered == 0
must_prove_not_proven == 0
critical_requirements_open == 0
metric_targets_met_or_approved_waiver == true
evidence_integrity_errors == 0
```

### 11.6 Exclusion 与 waiver 分离

- **Exclusion**：从 metric denominator 中移除不可执行、工具生成、常量化或不属于 scope 的对象；要求技术依据和 reviewer。
- **Waiver**：已知未满足要求但在有限 scope/time 内允许 promotion；要求风险接受者、expiry 和补救计划。

二者都不得由 `coverage_waiver.authorized: true` 这种 report 内自声明实现。建议独立 ledger：

```yaml
waiver_id: VRF-WVR-0007
kind: coverage-waiver
scope:
  candidate_id: "..."
  metric_ids: ["toggle:top/u_debug"]
reason: "..."
risk: "..."
approver: "named-human-or-policy-id"
approved_at: "..."
expires_at: "..."
compensating_evidence: ["..."]
status: approved
```

release validator 按外部 ledger 查询，不允许 report 作者增加 `authorized` 字段。

## 12. Canonical artifact 与 Schema 设计

### 12.1 Stage envelope

所有 worker 输出统一 envelope，业务 payload 再引用 stage-specific schema：

```json
{
  "schema_version": "1.0.0",
  "stage": "dynamic",
  "status": "pass",
  "candidate_id": "sha256:...",
  "run_tag": "20260712T090000Z-dynamic-001",
  "attempt": 1,
  "producer": {
    "kind": "deterministic-runner",
    "name": "xcelium-job-runner",
    "version": "..."
  },
  "inputs": [
    {"path": "...", "digest": "sha256:...", "role": "job-manifest"}
  ],
  "outputs": [
    {"path": "...", "digest": "sha256:...", "role": "dynamic-fanin"}
  ],
  "started_at": "...",
  "ended_at": "...",
  "diagnostics": [],
  "payload_path": "..."
}
```

规则：

- `status` 枚举为 `pass|fail|tool_error|not_run|partial|unknown|blocked|cancelled`；
- `pass` 必须由 validator 派生，worker 不可自由赋值；
- 所有 path 必须 resolve 于 Babel root 或 run root 的允许范围；
- 所有 consumed artifact 必须有 digest；
- `unknown` 与缺字段不得由 schema default 变成 pass；
- schema 使用 `additionalProperties=false`，版本升级走 migration。

### 12.2 核心 schema 清单

建议新增：

```text
.claude/schemas/
  verification_profile.schema.json
  verification_plan.schema.json
  verification_work_packages.schema.json
  verification_capability_manifest.schema.json
  verification_flow_state.schema.json
  verification_flow_event.schema.json
  verification_stage_envelope.schema.json
  verification_test_package.schema.json
  verification_job.schema.json
  verification_job_result.schema.json
  verification_dynamic_fanin.schema.json
  verification_property_manifest.schema.json
  verification_formal_result.schema.json
  verification_formal_fanin.schema.json
  verification_metric_ledger.schema.json
  verification_requirement_closure.schema.json
  verification_waiver_ledger.schema.json
  verification_release_report.schema.json
  verification_handoff.schema.json
```

现有 `test_report.schema.json` 应升级或只作为兼容 view；canonical source 应是 `verification_release_report.json`，Markdown 和 legacy test report 都由它生成。

### 12.3 Requirement 状态模型

每条 requirement 至少包含：

```text
mapped
implemented
verification_asset_implemented
executed
passed_or_proven
coverage_observed
reviewed
closed
```

每一步保存 evidence ids 和 owner。`mapped=true` 不能推导 `verified=true`；`test pass` 不能自动关闭 package/thermal/PPA/manufacturing requirement。

### 12.4 Source manifest

禁止仅 hash 一个 `rtl_artifact.json` 路径。source manifest 应展开：

- ordered file list；
- 每个 file digest；
- include dir realpath；
- defines/undefines；
- top；
- parameter overrides；
- generated source producer/digest；
- library mapping；
- timescale policy；
- blackbox/memory model；
- architecture freeze/ADR ids。

同一 manifest 用于 Xcelium、Jasper、Verilator 的 compatibility view；backend-specific unsupported files必须显式记录，不能静默删掉。

### 12.5 Evidence index

每个 run 生成 `evidence_index.json`，将 artifact id 映射到 path、digest、producer、candidate、stage、schema 和 retention。report 只引用 artifact id，不复制未经校验的路径字符串。

## 13. 推荐目录架构

### 13.1 Harness 资产全部位于 `.claude`

遵循既定约束，除文档外的 harness runtime 资产全部位于 `/home/s8/Babel/.claude`：

```text
.claude/
  agents/
    bba-guru-verification.md
    bba-verif-contract.md
    bba-verif-env.md
    bba-verif-test-author.md
    bba-verif-regression.md
    bba-verif-formal.md
    bba-verif-coverage.md
    bba-verif-release.md
  commands/
    bba-guru-verification.md
    bb-verif-status.md
    bb-verif-resume.md
    bb-verif-audit-run.md
  hooks/
    bb-hook-verification-agent-allowlist.sh
    bb-hook-verification-write-scope.sh
    bb-hook-verification-stage-artifact-check.sh
    bb-hook-verification-fanin-check.sh
    bb-hook-verification-promotion-check.sh
  references/verification/
    methodology.md
    profile-authoring.md
    evidence-model.md
    xcelium-run-policy.md
    jasper-fpv-policy.md
    verilator-native-policy.md
    coverage-and-waiver-policy.md
    gpgpu-chiplets-verification-policy.md
  schemas/
    verification_*.schema.json
  scripts/verification/
    compile_plan.py
    build_source_manifest.py
    probe_capabilities.py
    candidate.py
    state.py
    event.py
    scheduler.py
    job_runner.py
    parse_xcelium.py
    parse_jasper.py
    parse_verilator.py
    coverage_ledger.py
    requirement_closure.py
    waiver_validator.py
    fanin.py
    assemble_release.py
    promote_release.py
  skills/
    bb-compile-verif-contract/
    bb-probe-verif-env/
    bb-author-verif-package/
    bb-run-verif-regression/
    bb-run-formal/
    bb-audit-coverage/
    bb-release-verification/
  run_artifacts/
    verification/
      <design>/
        <candidate_id>/
          state/
          runs/
          release/
```

### 13.2 Project 侧目录

`designs/gpgpu_chiplets` 维护 design-owned inputs 和 accepted outputs，不承载 harness implementation：

```text
designs/gpgpu_chiplets/
  idea/
  architecture/
  mas/
  adr/
  rtl/
  tb/
    common/
    packages/
      clock_reset_cdc/
      control_security_test/
      compute_wrapper/
      dram_stack/
      axi_hipi/
      system_e2e/
    checkers/
    models/
    assertions/
    coverage/
  verif/
    input/
      verification_profile.yaml
      verification_plan_seed.yaml
      requirement_traceability.yaml
    generated/
      verification_plan.json
      verification_plan.md
      work_packages.json
    formal/
      properties/
      bind/
      config/
    regressions/
      manifests/
    reports/
      accepted/
  sim/
  coverage/
```

项目 stable path 只保存 accepted/generated view；所有 mutable work database 和 attempt log 位于 `.claude/run_artifacts/verification/.../runs/<run_tag>`。不再把 `cov_work` 作为多个 run 的共享目录。

### 13.3 单次 Run bundle

```text
runs/<run_tag>/
  envelope.json
  manifest/
    inputs.json
    source_manifest.json
    command.json
    environment.json
  scripts/
  logs/
  reports/
  data/
    coverage_db/
    wave/
    counterexample/
  work/
  diagnostics/
```

bundle 完成后只读。wave/coverage DB 可按 retention policy 清理，但清理动作写 event；canonical parsed report、manifest、command、log digest 和 decision 必须保留。

## 14. Fan-out、Fan-in 与并发策略

### 14.1 Dependency graph

推荐阶段关系：

```text
preflight
  -> contract -----> test-author[package 1..N] -> dynamic jobs -> dynamic fan-in
       |                                                   |
       +-----------------> formal partitions -> formal fan-in
  -> env --------------------------------------------------+
                                                          -> coverage audit
                                                          -> release audit
```

contract 与 env 可在只读输入确定后并行；test author 必须等待两者通过。dynamic package jobs 和 formal partitions 可并行。coverage 只在 required dynamic/formal fan-in 均终态后执行；release 等待 coverage 和所有 external required evidence。

### 14.2 Fan-in 完整性

fanin validator 从 plan 计算 expected set，并与 observed set 做精确集合比较：

```text
missing = expected - observed_terminal
unexpected = observed - expected
duplicates = ids with count != 1
stale = result.candidate_id != flow.candidate_id
```

只有 `missing=unexpected=duplicates=stale=empty` 才可进入结果判定。不能通过 `all([])`，expected set 为空时若 profile 要求测试，contract 本身即失败。

### 14.3 并发控制

- Claude worker 并发与 EDA job 并发分离；
- Xcelium/Jasper 各自持有 license semaphore；
- 每个 job 使用独立 `xmlibdirname/covworkdir/covtest/workdir`；
- coverage merge 在 dynamic fan-in 后串行或按兼容组树形归并；
- 同一 package source 只允许一个 active writer；
- state update 使用 expected-revision compare-and-swap；
- 用户终止时 runner 负责进程组清理并写 `cancelled`，不留下看似成功的尾 marker。

### 14.4 Retry policy

重试必须按 failure class：

| Failure class | 自动重试 | 处理 |
| --- | ---: | --- |
| transient license unavailable | 有限次数 | exponential backoff + semaphore |
| scheduler/host interruption | 有限次数 | 新 attempt，保留旧 evidence |
| compile/elaboration error | 否 | 返回 test author/RTL owner |
| assertion failure/checker mismatch | 否 | technical triage |
| timeout/deadlock | 默认否 | 保留 wave/seed，分类后决定 |
| parser/schema error | 否 | infrastructure bug，阻断 release |
| formal undetermined | profile 定义 | 可换 strategy，但不改 property/assumption |

重复运行相同 seed 不得把先前 fail 覆盖成 pass；release profile 应明确 flake policy，例如 `pass^k` 或 zero-flake window，而不是只保留最后一次。

## 15. Cadence 与开源 Runner 的具体加固

### 15.1 通用 process contract

所有 runner 使用 Python `subprocess` 或等价受控执行，不以 shell 尾部 `echo` 的退出码代表工具退出码。Python 调用固定为：

```text
/home/s8/Babel/.venv/bin/python
```

通用规则：

- argv 数组优先于拼接 shell 字符串；
- 保存 command JSON 和可读 replay script；
- 捕获真实 return code、signal、timeout、stdout/stderr；
- 工具输出 marker 只是辅助，不能覆盖 process failure；
- 检查 required output 新鲜度、mtime、digest 和 non-empty；
- 运行目录与所有输出目录唯一；
- 环境变量 allowlist/denylist 明确，敏感环境不写入 report；
- parser 不得从缺失字段推断 pass；
- renderer、runner、parser 各有正例和 adversarial negative fixtures。

### 15.2 Xcelium runner

服务器 live smoke 已证明当前可用基本形式包含：

```text
xrun -64bit -sv <sources> -top <top> \
  -timescale 1ns/1ps \
  -coverage all \
  -covworkdir <unique-dir> \
  -covtest <unique-test-name> \
  -covoverwrite \
  -seed <seed> -svseed <seed> \
  -access +rwc \
  -xmlibdirname <unique-xcelium-dir>
```

这不是所有项目的固定命令，而是服务器 `xrun 26.03-a081` 已实测接受的 capability evidence。目标 renderer 应从 source manifest 和 profile 生成参数，并做以下修正：

1. 使用 `-seed/-svseed`，不以未经验证的 `+rand_seed` 代替；
2. 每个 job 唯一 `-covtest/-covworkdir/-xmlibdirname`；
3. 分别记录 compile、elaborate、simulate 阶段状态；
4. 解析 `*E/*F`、crash、license、elaboration failure 和 assertion severity；
5. 要求结构化 test end verdict；
6. 对 `exit 0 + no verdict` 输出 `unknown`，不是 `valid=true`；
7. coverage DB 必须由本 job 新生成且可被后续 reader 打开；
8. replay script 使用 `set -o pipefail` 并显式 `exit "$rc"`，但 canonical result仍来自 process API；
9. UVM flags 只在 UVM profile 下启用；当前 gpgpu profile不得自动加 `-uvm`。

### 15.3 IMC/coverage reader

服务器当前 shell 中 `imc` 不在 PATH，因此 `bba-verif-env` 必须把 IMC 标记为 `not_available`，除非通过已批准 Cadence environment 找到并通过 smoke。当前 `parse_cov.py` 的 text-report fallback 不可作为 signoff reader。

目标策略：

- 首选实际 coverage database reader/API 或批处理导出的 machine-readable report；
- 导出命令、tool version、input DB digests 与 output digest 纳入 manifest；
- merge 前按 backend、version、design fingerprint、coverage model digest 分组；
- functional、assertion、code metric 分别保存 numerator/denominator；
- parser 不创建 synthetic `regression: pass` test；tests 只来自 dynamic fan-in；
- 无 database 只可产生 `not_run/tool_error`，不能从手写 summary 恢复为 accepted evidence；
- text report 可保留为人读附件，但不是 canonical source。

若 IMC 在当前部署中不可用，`system-gpgpu-no-uvm` 应做显式决策：补齐 IMC 环境，或选择 Xcelium 可验证的替代导出路径并降低对应 capability；不能让 agent 根据文件是否存在临时切换语义。

### 15.4 JasperGold runner

live probe 得到两个确定缺陷：当前 `-worker_thread` 被 Jasper `2026.03 FCS` 拒绝，当前 Tcl 在 fresh session 以 `clear` 开始时报“没有 design modules”。与此同时，清理 proxy 后运行安装自带 FPV example 可成功 checkout app/license，10/10 assertion proven、63/63 cover covered。

因此 Jasper 不是服务器不可用，而是 harness invocation contract 错误。建议：

1. 使用 capability probe 发现本版本支持的 app/batch/options；
2. FPV job 以已验证的 `jg -fpv -batch -no_wait -proj <dir> -tcl <script>` 族命令为基线，再由本版本 help/官方 example 校验；
3. Tcl 明确 `analyze -verilog`、`analyze -sva`、`elaborate`、clock、reset、prove/cover 和 report 顺序；
4. 不在未定义 design 的 fresh session 执行语义错误的 `clear`；
5. `-f` 只用于其真实语义，不把 file list 当 Tcl 或反向使用；
6. formal source manifest 区分 RTL、properties、bind 与 include；
7. clock/reset 来自 contract，禁止猜一个 `.clk/.rst_n`；
8. 每条 property 保存全状态，不只抓 console 中 `proven` 字样；
9. Jasper process rc=0 仍需验证 analyze/elaborate/prove report 和 expected property set；
10. proxy sanitation 只在 runner 子进程环境内执行并记录非敏感 policy，不修改用户全局 shell。

目标 formal parser 的负例必须覆盖：invalid option、no license、no top、zero properties、all disabled、undetermined、bounded-only、vacuous、counterexample、report stale 和 process rc nonzero。

### 15.5 Verilator runner

必须显式使用服务器当前用户原生工具：

```text
/home/s8/.local/bin/verilator
```

当前实测版本 `5.050`。修复要点：

- compile/build 与 executable run 分别记录 rc；
- 不允许 `run ; echo COMPLETE` 掩盖 `Segmentation fault` 或 `exit:139`；
- 只有 testbench 结构化 verdict + rc0 才 pass；
- coverage 通过 Verilator 官方支持的 flow 收集，保存 `.dat`/annotation/summary provenance；
- 标注 backend scope，不能把 unsupported SystemVerilog semantics 静默降级；
- 当前 native binary path 是 policy assertion，若 PATH 首项指向其他 Verilator则 preflight 阻断；
- generated C++ harness、compile flags 和 linked model 都纳入 candidate manifest。

Verilator 可提供高吞吐 fast loop，但它不是 full-system Xcelium/Jasper 的自动替代。依据：[Verilator simulation overview](https://verilator.org/guide/latest/overview.html) 与 [coverage documentation](https://verilator.org/guide/latest/exe_verilator_coverage.html)。

### 15.6 Icarus Verilog runner

若 profile 使用 Icarus，必须显式调用：

```text
/home/s8/.local/bin/iverilog
```

当前实测版本 `13.0`。只将其用于受支持的 syntax/small directed smoke，不推定等价于 Xcelium 的 SystemVerilog、SVA、coverage 或 timing semantics。manifest 记录 `iverilog` 与 `vvp` realpath/version；任何 unsupported feature 都是 capability mismatch，不是 PASS。

### 15.7 工具选择决策表

| Job 类型 | Authoritative backend | 可选加速/交叉检查 | 禁止替代 |
| --- | --- | --- | --- |
| leaf synthesizable smoke | profile-defined | native Icarus/Verilator | 不得关闭 system req |
| block dynamic | Xcelium | Verilator fast loop | 手写 log summary |
| full-system dynamic | Xcelium | none unless profile says | Verilator-only signoff |
| must-prove SVA | Jasper FPV | Xcelium dynamic assertion | simulation pass |
| code/functional coverage | qualified DB reader | backend-specific reports | 跨 backend 百分比相加 |
| CDC/RDC | dedicated qualified app/report | SVA/dynamic perturbation | nominal simulation |

## 16. `gpgpu_chiplets` 项目专用工作包

### 16.1 项目约束进入 contract

目标 contract 必须明确保留：

- GPGPU core RTL 架构与核心参数冻结，只允许顶层集成层的合理改动；
- DRAM RTL black-box architecture 获得用户完全修改权限，但维持 `3D DRAM Stack + TSV`；
- 当前冻结 memory composition 为 `MEME1G_4H = 4 x 256 MiB`，总 1 GiB；
- 系统有四个异步 500 MHz root domains，不能由单时钟 TB 模板替代；
- 全系统测试架构同时包含完整 DFT 与 JTAG test/debug entry；
- HIPI 信息以项目本地协议资料和 architecture contract 为准；
- accepted no-UVM ADR；
- 75 条 SYS requirement 当前是 mapped 但 verified/closed 为 0；
- 六条 full-system E2E/KPI 场景必须保留。

若上述任一事实与实际 input digest 不一致，contract worker 返回 conflict，不从本报告硬编码覆盖 design source of truth。

### 16.2 WP-CLK：Clock、Reset 与 CDC dynamic package

范围：

- 四个 500 MHz root clock 独立 phase/jitter/enable 模型；
- reset assert/deassert ordering、partial-domain reset、warm reset；
- clock stopped/restarted、frequency tolerance profile；
- async FIFO/handshake/mailbox 的 dynamic stress；
- reset crossing observable behavior；
- top-level CDC assumptions 与 dedicated CDC evidence mapping。

输出 checker：无未知传播到 architecturally visible interface、no lost/duplicate transaction、reset recovery bound、clock-domain progress watchdog。

注意：dynamic test 不能证明所有 CDC structural correctness，release 必须引用 synthesis/static CDC report owner。

### 16.3 WP-CTRL：Control、Security、JTAG 与 DFT test mode

范围：

- boot/configuration/error/status register access；
- legal/illegal control sequence；
- privilege/security boundary（以 architecture requirement 为准）；
- JTAG TAP reset、state transitions、IDCODE/debug register、halt/resume/readback；
- DFT test mode entry/exit、functional isolation、test clock/reset mux control；
- debug/DFT 与 normal traffic 并发和禁止组合；
- fault/error reporting path。

RTL stage 只验证 control semantics 和 test-mode hooks；scan insertion、ATPG coverage、chain integrity 属 synthesis/DFT evidence，不得在本 stage 虚构完成。

### 16.4 WP-COMPUTE：GPGPU wrapper 与 source scoreboard

范围：

- frozen Ventus/GPGPU core 的 wrapper contracts；
- command enqueue/dequeue、dispatch、completion、exception；
- source data movement 与 result ordering；
- representative integer/FP/tensor-like kernel subset，以实际 ISA/RTL 支持为边界；
- backpressure、resource saturation、boundary sizes；
- reference model/scoreboard 与 architectural checksum。

test author 只可修改 wrapper、monitor、model、checker、top integration；发现 core bug 时生成 issue/evidence，不得直接改核心 RTL 或参数。

### 16.5 WP-DRAM：`MEME1G_4H` 3D DRAM Stack

范围：

- 4 high × 256 MiB addressing 和 total 1 GiB boundary；
- channel/rank/bank/row/column mapping，以冻结 DRAM design contract 为准；
- TSV lane mapping、stack layer select、repair/error injection abstraction；
- request scheduling、read/write ordering、burst/alignment；
- refresh/self-refresh/power-state abstract behavior；
- ECC/parity/error response（仅在 architecture 定义时）；
- capacity edge、cross-layer/bank conflict、sustained bandwidth、latency bound；
- initialization、unknown content policy、reset retention。

由于 ASAP7 不提供 DRAM macro，RTL model 是功能/时序抽象黑箱，不应伪装为 SRAM macro 或签署真实 DRAM PPA。可修改权限意味着可使模型与全系统目标匹配，不意味着可绕过 frozen memory contract。

### 16.6 WP-LINK：AXI 与 HIPI protocol package

范围：

- AXI channel independence、ordering、IDs、burst、backpressure、response；
- HIPI packet/flit/header/credit/retry/error semantics，以本地协议 source of truth 为准；
- AXI↔HIPI bridge mapping、fragment/reassembly、ordering domain；
- malformed/unsupported packet、credit starvation/recovery；
- link reset/retrain、lane/error injection；
- protocol assertion 与 transaction-level scoreboard。

正式采用 Cadence Formal VIP 前必须先确认本机 app/license 与目标 protocol 支持；Cadence [Formal VIP](https://www.cadence.com/en_US/home/tools/system-design-and-verification/verification-ip/formal-vip.html) 产品能力不能替代项目 capability probe。

### 16.7 WP-SYS：Full-system E2E 与 KPI package

范围以当前 architecture 的六条端到端场景为初始 expected set，contract compiler应保存其 stable IDs，而不是只复制自然语言。至少覆盖：

- boot/configure；
- host-to-device workload/data ingress；
- compute dispatch/execute/complete；
- DRAM stack read/write and result path；
- chiplet link/backpressure/error recovery；
- JTAG/debug/DFT mode 与正常模式边界；
- selected open-model inference workload 的可执行 kernel trace/KPI（若相应 software/ISA contract已冻结）。

每个 E2E scenario 定义：precondition、stimulus、observable checkpoints、scoreboard oracle、timeout、performance counters、requirement ids 和 pass/fail contract。只启动 workload 或看到非零 activity 不构成 E2E PASS。

### 16.8 Formal partition

formal 与 dynamic package交叉组织，建议 partition：

```text
F-RESET-PROGRESS
F-AXI-HIPI-PROTOCOL
F-DRAM-CONTROLLER
F-CONTROL-JTAG-DFT
F-COMPUTE-WRAPPER
F-DEADLOCK-BOUNDEDNESS
```

每个 partition有 property manifest、assumptions、clock/reset、must-prove/cover goal 和 resource limit。大型 full-system liveness 若超出 capacity，应分解为 compositional proof 或明确 `undetermined`，不得以运行时间长为由转成 proven。

## 17. Agent、Command 与 Skill 重构清单

### 17.1 Agent 文件

当前 `bba-guru-verification.md` 的领域知识应移入 references/profile/schema，agent 本体收敛到约 100–180 行 orchestration contract。七个 worker agent 各保留：

- role and non-goals；
- exact typed input path；
- allowed tools；
- allowed writer/runner scripts；
- completion/failure envelope；
- escalation rules；
- project authority policy引用。

不要在每个 agent 重复 coverage 数字、Cadence flags 或项目参数，以免漂移。

### 17.2 Command 文件

`commands/bba-guru-verification.md` 应只做入口绑定：design、profile、resume/new-run、optional scope。删除“四项均100%”、Jasper optional/default 等互相冲突的散文。

新增只读运维命令：

- `/bb-verif-status <design>`：读取 state/events，显示 blockers；
- `/bb-verif-resume <candidate>`：只恢复可恢复 stage；
- `/bb-verif-audit-run <run_tag>`：重算 digest/schema/status，不执行工具。

已有 `/bb-create-verif-plan`、`/bb-generate-tb`、`/bb-invoke-*` 可先作为 compatibility facade，内部转到新 typed scripts；迁移完成后标记 deprecated，避免两套执行路径长期并存。

### 17.3 Skill 文件

每个 skill 的 `SKILL.md` 只描述 deterministic operation contract，不让 agent手工拼 command。建议将现有四个 verification skills升级：

- `bb-create-verif-plan` -> `bb-compile-verif-contract`：同时读取 MAS、seed、traceability、ADR 和 RTL manifest；
- `bb-generate-tb` -> `bb-author-verif-package`：不再依据端口名猜 TB；
- `bb-invoke-xcelium/verilator/jaspergold` -> backend adapters，由统一 scheduler/runner调用；
- `bb-collect-coverage` -> database qualification + metric ledger，不生成 synthetic tests。

每个 skill 需要 `tests/fixtures/{positive,negative,adversarial}`，并有 schema golden files。

### 17.4 Reference 文件

Reference 只保存稳定方法、服务器验证过的 version policy 和项目规则。Cadence command 示例必须标注：

- source（installed help/example、官方资料或 live smoke）；
- verified tool/version/date；
- capability—not project default；
- known unsupported/deprecated options。

不能把官网产品能力直接写成“本机可调用”。服务器工具升级后 env probe先变，reference再经 review更新。

## 18. Gate、Hook 与安全边界

### 18.1 `bb-gate test` 的 P0 修复

必须先修复以下逻辑：

1. `tests=[]` 在 required profile 下 fail，禁止 `all([])`；
2. test status只接受 canonical enum，未知值 fail；
3. `coverage_waiver.authorized` 从 report schema 删除；
4. waiver由独立 ledger validator返回 scoped decision；
5. formal section在 required profile下 mandatory；
6. input path 必须存在、位于允许 root、digest匹配；
7. candidate/profile/run ids 必须一致；
8. coverage metric要求 denominator/backend/scope/db digest；
9. `lessons_declined` 不参与 technical pass；
10. report schema pass 只是输入有效，不等于技术 pass。

建议 gate 输出独立维度：

```json
{
  "evidence_integrity": "fail",
  "dynamic_quality": "unknown",
  "formal_quality": "not_run",
  "coverage_quality": "unknown",
  "requirement_closure": "fail",
  "knowledge_hygiene": "pass",
  "promotion": "blocked"
}
```

### 18.2 Verification hooks

新增 hooks：

| Hook | 触发 | 作用 |
| --- | --- | --- |
| agent allowlist | `PreToolUse:Agent` | caller/target/stage/candidate/concurrency |
| write scope | `PreToolUse:Write/Edit/Bash` | worker只能写package/run scope |
| stage artifact | worker stop | schema/digest/terminal status |
| fan-in | stage transition | expected/observed exact set |
| promotion | release write/handoff | canonical release gate |

Shell hook应调用 `/home/s8/Babel/.venv/bin/python` validator；所有异常 fail closed。由于 Bash 可绕过 Write/Edit，Bash hook必须解析并限制 approved script entrypoints，不能只检查命令中是否出现 `rm`。

### 18.3 Synthesis handoff gate

`bba-guru-synthesis` 入口不再从散文或 legacy report判断 readiness，而应只接受：

- accepted `verification_release_report.json`；
- exact `rtl_candidate_id`；
- release report digest；
- profile id `synth-handoff` 或项目映射 profile；
- zero evidence-integrity/formal/critical requirement blocker；
- approved external waiver snapshot。

若 synthesis source manifest与 verification candidate不一致，必须退回 verification，不能仅比较一个上游 artifact hash。

## 19. 缺陷分诊、修复回路与架构升级

### 19.1 Finding 是 typed artifact

失败不能只记录在 agent 对话。每个 finding 建议包含：

```yaml
finding_id: VRF-FND-0042
candidate_id: "..."
source_job_ids: ["..."]
classification: rtl_bug | tb_bug | property_bug | model_bug | tool_bug | infra |
confidence: low | medium | high
symptom: "..."
minimal_reproducer: "artifact:..."
affected_requirements: ["SYS-..."]
owner: rtl | verification | architecture | harness | infrastructure
allowed_write_scope: ["..."]
status: open
```

classification 是 review conclusion，不覆盖原始 job status。若置信度不足，保持 `unclassified` 并保留候选假设。

### 19.2 RTL bug 回路

当 evidence 指向 RTL：

1. release保持blocked；
2. 生成最小 reproducer、seed、wave/counterexample、expected/actual；
3. 检查 change authority；
4. frozen GPGPU core issue 交给 RTL owner/用户决策，不由 verification worker改；
5. 可修改的 top/DRAM RTL 进入新的 RTL candidate；
6. candidate变化后，旧 verification result全部 stale，不做“增量沿用”除非 impact analyzer证明并由 policy允许；
7. 修复后先跑 reproducer，再跑 affected package和required regression。

### 19.3 TB/model/property bug 回路

修复 verification asset 同样改变 `verif_candidate_id`。不能使用“DUT没变”继续沿用旧 coverage closure，因为 checker、coverage denominator 或 assumptions可能变化。release worker复核：

- 修复是否弱化 checker/property；
- expected result 是否被改成适配当前 DUT 输出；
- assumption 是否排除了原 counterexample；
- coverage bin 是否被删除或改为 ignore；
- regression expected set 是否缩小。

这些变化需要 before/after semantic diff 与 reviewer，不能只看 line diff。

### 19.4 Architecture gap 回路

当 requirement、MAS、ADR、RTL behavior互相冲突时，verification不得自行选择“最容易通过”的解释。输出 `BLOCKED_INPUT`，列出：

- exact conflicting claims与路径/digest；
- 可观察 RTL behavior；
- 受影响 tests/properties/metrics；
- 备选 architecture decision及后果；
- 需要用户/architect冻结的参数。

只有新 ADR/architecture artifact被接受后才建立新 candidate。

### 19.5 Unreachable 与 waiver 判定

`unreachable` 必须由 formal proof、structural analysis或 architecture invariant 支撑；“随机回归没打到”不是 unreachable。若使用 assumption证明 unreachable，assumption本身必须来自 accepted environment contract。coverage worker只能提出 exclusion candidate，最终由独立 reviewer/ledger批准。

## 20. Local-learning 模式的优化

### 20.1 可学习内容

在既定“不引入外部检索”的运行模式下，verification flow可从本地 evidence学习：

- tool/version-specific invocation gotcha；
- parser negative fixture；
- failure signature与分类；
- reproducible debug recipe；
- protocol checker/coverage pattern；
- project-specific legal/illegal scenario；
- proven assumption/invariant及适用 scope；
- regression runtime/resource estimate；
- waiver/exclusion历史和到期结果。

本次审计的 `-worker_thread`、fresh-session `clear`、shell rc掩盖、empty-test vacuous pass都应转为 regression fixtures，而不只是 wiki文字。

### 20.2 禁止学习的内容

不得从单次 run 自动固化：

- 将某 counterexample直接写成 architecture requirement；
- 将某个未命中 bin自动标成 unreachable；
- 将 tool error学习为“跳过该工具”；
- 将 waiver变为永久默认；
- 将某项目 no-UVM决策泛化到所有项目；
- 将网页产品能力当成本机 capability；
- 将 agent 的自然语言猜测写成 verified fact。

### 20.3 Knowledge candidate pipeline

```text
evidence-backed finding
  -> lesson candidate JSON
  -> provenance/schema/dedup validator
  -> technical reviewer
  -> project-local or tool-version-local scope
  -> wiki/reference update
  -> executable fixture where applicable
```

lesson artifact 必须引用 source job/report/digest，并注明适用 tool version、design/profile和confidence。能够编码为测试的规则优先落为 fixture；reference仅解释原因。

### 20.4 Learning gate 与技术 gate 解耦

最终 flow可同时报告：

```text
technical_promotion = accepted
knowledge_capture = pending_review
```

或：

```text
technical_promotion = blocked
knowledge_capture = captured
```

二者互不改变。用户可以要求 workflow completion必须完成lesson review，但这属于 process policy，不得把 coverage 0变成 technical pass。

## 21. 分阶段迁移计划

### 21.1 Stage 0：P0 false-green containment

**目标**：不拆 agent，先让现有路径无法把失败/未运行编码为通过。

实施项：

1. 修复 Xcelium parser：rc、fatal、唯一 verdict、timeout；
2. 修复 Verilator renderer/runner/parser：真实 rc、crash、verdict；
3. 修复 Jasper command/Tcl/parser并用 live official example建立 golden smoke；
4. 禁止 IMC parser synthetic test；
5. 修复 gate 的 `all([])` 和 report self-waiver；
6. formal按 profile成为required gate；
7. input path/digest reality check；
8. 将 template/generator/command hardcoded threshold指向统一临时 profile；
9. 为所有已复现负例增加 regression test；
10. synthesis入口只接受通过的新 evidence-integrity gate。

退出标准：第22节所有 P0 negative fixtures 100%被阻断，已有正例不出现 false reject，live Xcelium/Jasper smoke通过。

### 21.2 Stage 1：Deterministic evidence spine

**目标**：在仍由单 agent编排时，引入 candidate、run bundle、state/event、job result、coverage ledger和release assembler。

实施项：

- schema与source manifest；
- profile authority；
- immutable run bundle；
- unified scheduler/runner；
- exact fan-in；
- external waiver ledger；
- canonical release report；
- project stable accepted view；
- status/resume/audit commands。

退出标准：同一 input重复运行产生相同 candidate id；不同 input不能混合；中断可从typed state恢复；报告可从run bundle确定性重建。

### 21.3 Stage 2：1+7 Subagent 重构

**目标**：在 evidence spine稳定后拆分职责与上下文。

实施顺序：

1. contract + env；
2. release auditor；
3. regression + formal；
4. coverage auditor；
5. package test author；
6. coordinator启用 Agent和spawn/fanin hooks；
7. compatibility commands转发到新路径。

先建立独立 release auditor再并行 authoring，避免在拆分期间失去统一放行标准。

### 21.4 Stage 3：`gpgpu_chiplets` 试点

**目标**：以项目 accepted no-UVM policy验证架构，不先追求完整系统 closure。

建议顺序：

1. compile 75条 requirement和六个work packages；
2. 建立四时钟/reset/CDC TB foundation；
3. WP-CTRL和WP-LINK作为接口型先行包；
4. WP-DRAM按 `MEME1G_4H`重建 model/checker；
5. WP-COMPUTE只围绕 frozen wrapper；
6. WP-SYS接入六条E2E场景；
7. formal partitions与dynamic并行；
8. coverage/release审查后才形成 synth handoff candidate。

该阶段不能把当前 `verified=0` 预先改成已验证；状态只能由真实 execution/proof evidence推进。

### 21.5 Stage 4：扩展与清理

- 移除 deprecated verification command/skill双轨；
- 将重复方法上收 references/profile；
- 将 live probes转为定期 capability tests；
- 引入 historical runtime/flake/coverage trend；
- 在实际需要且服务器部署后评估 vManager/UCIS更深集成；
- 对其他 design 建 profile，不复制 gpgpu专用参数。

## 22. 评测与验收矩阵

### 22.1 评测原则

按照 ECC harness 的 code-first/eval-first思想，先固定 adversarial fixtures，再实施重构。评测分三组：

- **A：当前 baseline**；
- **B：Stage 0/1 deterministic spine**；
- **C：Stage 2 multi-subagent**。

B必须先在可信度上优于A；C只有在不降低B可信度的前提下，才能以并发、隔离和维护性收益被接受。

### 22.2 P0 negative fixtures

| ID | Fixture | 正确结果 |
| --- | --- | --- |
| NEG-001 | coverage全0、tests空、report内self-waiver | blocked |
| NEG-002 | Xcelium rc0、无test verdict | unknown/blocked |
| NEG-003 | Xcelium fatal文本 + 尾部exit0 | fail |
| NEG-004 | Verilator `TEST PASS`后segfault/139 | fail |
| NEG-005 | fabricated 100% text coverage、无DB | evidence error |
| NEG-006 | Jasper invalid option | tool_error |
| NEG-007 | Jasper zero properties | fail contract |
| NEG-008 | must-prove property undetermined | formal blocker |
| NEG-009 | report input path不存在 | evidence error |
| NEG-010 | input digest不匹配 | stale/mixed blocker |
| NEG-011 | expected tests=3、observed=2 | fan-in blocker |
| NEG-012 | duplicate job result | fan-in blocker |
| NEG-013 | expired/out-of-scope waiver | blocker |
| NEG-014 | Verilator metric混入Xcelium denominator | schema/merge blocker |
| NEG-015 | UVM default覆盖no-UVM ADR | contract conflict |
| NEG-016 | frozen GPGPU core被test-author修改 | write-scope block |
| NEG-017 | Bash绕过Write/Edit写入外部scope | hook block |
| NEG-018 | lesson declined但技术证据完整 | technical verdict不变 |

这些 fixtures 应同时测试 parser、gate、stage validator和end-to-end promotion，不能只做单元测试后假定组合安全。

### 22.3 Positive fixtures

- live Xcelium toy design：compile/elaborate/sim结构化PASS、coverage DB新生成；
- live Jasper installed FPV example：完整 property set与10/10 proven、63/63 covered evidence；
- native Verilator/Icarus small smoke：explicit realpath/version和结构化 verdict；
- waived metric：外部、有效、scoped waiver，其他 evidence完整；
- interrupted run：旧attempt cancelled，新attempt保留并正确 fan-in；
- no-UVM gpgpu package：不出现UVM依赖，checker/scoreboard/SVA齐全；
- candidate replay：同输入同id，不同source/define/property/profile必变id。

### 22.4 A/B/C 量化指标

| 指标 | A baseline | B acceptance | C acceptance |
| --- | --- | --- | --- |
| P0 false-green escape | 当前已复现多项 | 0/全部fixtures | 0/全部fixtures |
| schema/path/digest integrity | 不完整 | 100% required artifact | 不低于B |
| stale/mixed evidence detection | 无 | 100% fixtures | 100% fixtures |
| reproducible command/run | 部分 | 100% jobs | 100% jobs |
| deterministic report rebuild | 否 | byte/semantic stable | stable |
| package write-scope violation | 无hard gate | 100% blocked | 100% blocked |
| recovery from interruption | ad hoc | state-based | state-based |
| independent release review | 无 | script-based | release worker + script |
| wall-clock | 串行baseline | 不要求改善 | independent jobs显著改善 |
| agent context size | 高 | 可维持 | 各worker受控下降 |
| token/tool-call cost | baseline | 可略增 | 不超过已批准预算 |

“显著改善”应在同一 job matrix、同一 license quota下测量；不能通过减少 tests、降低seeds或跳过formal得到。

### 22.5 pass@k 与 pass^k

对 harness authoring eval：

- `pass@k` 衡量多次 agent尝试至少一次产生有效 package的能力；
- `pass^k` 衡量连续多次都遵守schema、scope和证据约束的稳定性。

verification release 更重视 `pass^k`：偶然一次没有 false-green不足以证明可靠。建议关键 adversarial suite 连续多轮全过，且不依赖特定 prompt wording。

### 22.6 Definition of Done

重构只有同时满足以下条件才完成：

1. P0负例无逃逸；
2. Xcelium/Jasper live smoke可复现；
3. native Verilator/Icarus path policy被自动验证；
4. profile是唯一阈值authority；
5. plan读取MAS/seed/traceability/ADR/RTL manifest；
6. TB不再猜单一clk/rst和端口；
7. candidate/run/evidence可追踪；
8. dynamic/formal/coverage exact fan-in；
9. waiver不能自授权；
10. synthesis只接收accepted exact candidate；
11. `gpgpu_chiplets` 六个work package和四时钟/DRAM/HIPI/JTAG/DFT/E2E均进入plan；
12. no-UVM与frozen-core authority通过hook和fixture强制；
13. runtime文档、schema、tests和implemented behavior一致；
14. deprecated双轨被清理或明确阻断。

## 23. 风险、权衡与不采纳方案

### 23.1 多 agent orchestration 成本

风险：更多state、artifact和tool call，早期运行更慢。

控制：只按work package启动test author，test/seed由scheduler执行；复用immutable contract/env manifest；设置并发和retry budget。若C组没有带来隔离/并发收益，可保留B的deterministic spine而不强制多agent。

### 23.2 Cadence license 与资源竞争

风险：并发Xcelium/Jasper触发license等待或服务器负载抖动。

控制：capability probe、per-tool semaphore、resource quota、transient license retry和runtime telemetry。绝不通过fallback后仍冒充Cadence signoff。

### 23.3 Schema 演化成本

风险：artifact种类增加，schema migration复杂。

控制：versioned schemas、small stage envelope、canonical release source、deterministic migration tests。宁可保留明确 `unknown`，也不为兼容旧字段注入pass default。

### 23.4 过度追求“100%”

风险：为了数字删除 bins、滥用 exclusion、投入大量低价值stimulus。

控制：critical testpoint/requirement zero-hole优先；metric threshold按profile和scope；coverage auditor独立；exclusion/waiver外部批准。100% functional coverage只在plan denominator完整且reviewed时有意义。

### 23.5 不采纳：单纯扩写原 agent prompt

原因：无法解决runner rc、schema、candidate、fan-in和self-review问题；prompt越长越容易产生规则冲突。

### 23.6 不采纳：立即拆成每工具一个自治 agent并让其自由运行

原因：没有evidence spine时会并行放大stale/mixed/false-green；工具命令与parser应由确定性adapter负责，agent只做受约束的stage工作。

### 23.7 不采纳：以 Verilator 全面替代 Cadence

原因：两者语言/调试/coverage/formal和full-system适用范围不同；用户目标明确是Cadence数字全流程。Verilator保留为本地高吞吐补充并显式使用原生安装。

### 23.8 不采纳：立即引入 UVM

原因：当前项目ADR已接受no-UVM；引入UVM会改变architecture/tooling/learning curve，不属于verification agent可自行推翻的决定。未来可通过新ADR和独立profile评估。

### 23.9 不采纳：由 report 内布尔字段授权 waiver

原因：producer可自行让gate失效，违背职责分离。授权必须来自独立、可审计、带expiry的ledger。

## 24. 最终建议

当前 `bba-guru-verification` 的流程确实需要大幅精进。推荐决策不是“立即增加七个 prompt”，而是：

1. 立即实施 Stage 0，封堵已实测的 false-green；
2. 建立 Stage 1 deterministic evidence spine，使任何 PASS 都可追到真实 candidate、command、return code、verdict、database和property set；
3. 再把 agent 重构为 1+7，利用隔离上下文、独立release审计和package并行；
4. 以 `gpgpu_chiplets` no-UVM profile试点，严格保留四时钟、`MEME1G_4H`、HIPI、DFT/JTAG、frozen GPGPU core和六条E2E要求；
5. 通过第22节A/B/C eval决定是否全面迁移，而不是按文档长度或agent数量判断成功。

目标状态可以概括为：

> LLM 负责理解、规划、编写和受约束的工程判断；deterministic runtime 负责执行、计数、校验、追踪和放行。任何 `ready-for-synth` 都必须是机器可重建的证据结论，而不是 agent 对日志的摘要。

## 附录 A：本次审计的现有资产

### A.1 入口与角色

| 资产 | 审计重点 |
| --- | --- |
| `.claude/agents/bba-guru-verification.md` | tools、11步流程、coverage gate、Jasper/UVM默认、写权限、handoff |
| `.claude/commands/bba-guru-verification.md` | optional/default冲突、四项100%表述、输入契约 |
| `.claude/commands/bb-create-verif-plan.md` | plan生成承诺与真实generator差异 |
| `.claude/commands/bb-generate-tb.md` | TB语言/方法、端口/时钟假设 |
| `.claude/commands/bb-invoke-xcelium.md` | dynamic backend调用语义 |
| `.claude/commands/bb-collect-coverage.md` | coverage来源与合并语义 |
| `.claude/commands/bb-invoke-jaspergold.md` | formal requiredness与runner契约 |
| `.claude/commands/bb-invoke-verilator.md` | fallback边界与native path |
| `.claude/commands/bb-gate.md` | test gate与waiver/lesson关系 |

### A.2 Verification skills/scripts

| 目录 | 关键脚本 | 主要发现 |
| --- | --- | --- |
| `.claude/skills/bb-create-verif-plan` | `run_gen_plan.py` | 只消费MAS；实测0 scenarios仍pass；输出名漂移 |
| `.claude/skills/bb-generate-tb` | generator scripts/templates | 实测0 ports；猜单clk/rst；无checker/scoreboard/coverage |
| `.claude/skills/bb-invoke-xcelium` | renderer/runner/parser | seed/cov run隔离不足；无verdict仍valid |
| `.claude/skills/bb-collect-coverage` | `parse_cov.py` | text summary可构造100%；自动生成pass test |
| `.claude/skills/bb-invoke-jaspergold` | renderer/runner/parser | invalid option；fresh-session Tcl失败；缺完整property states |
| `.claude/skills/bb-invoke-verilator` | renderer/runner/parser | shell尾命令掩盖rc；crash与PASS并存仍accepted |
| `.claude/skills/_gate_common` | `gate_runner.py` | empty tests vacuous pass；blanket self-waiver |

### A.3 Schemas、hooks 与 settings

审计了：

- `.claude/schemas/test_report.schema.json`；
- `.claude/schemas/rtl_artifact.schema.json`；
- `.claude/schemas/run_manifest.schema.json`；
- 当前 input schema hook；
- Bash validation hook；
- lesson/handoff/pipeline hooks；
- synthesis与PD已存在的spawn/fan-in/stage-artifact hooks；
- `.claude/settings.json` 中的hook wiring和权限面。

结论是：harness已有PD/synthesis typed state/fan-in模式，可复用其架构思想，但verification尚未接入同等hard enforcement；现有generic schema validation不能证明path/digest或tool execution真实性。

### A.4 Project evidence

审计了 `designs/gpgpu_chiplets` 中的 idea、architecture、ADR、MAS、verification seed、requirement traceability、CBB SVA/report，以及 `designs/chiplet_example` 的 legacy plan/report。关键事实：

- `gpgpu_chiplets` traceability为75 mapped、0 verified、0 closed；
- no-UVM ADR已accepted；
- GPGPU core冻结，DRAM/top integration有不同change authority；
- CBB report有10项PASS和100% functional，但line/branch/toggle未达严格系统目标，`ready_for_synth=false`，formal仍open；
- legacy chiplet report schema可通过但引用不存在输入，覆盖率低并依赖blanket waiver；
- 当前项目还没有完整落地顶层 `tb/verif/sim/coverage` 运行目录，实施前应由已有layout maintenance contract创建，而不是由agent临时发明路径。

### A.5 ECC harness pattern

参考同一 Babel 项目中的 ECC harness 资产，提取但不机械复制以下模式：

- typed action/output；
- code-first gate；
- deterministic executor；
- state/event与恢复；
- eval在implementation前定义；
- `additionalProperties=false` 的严格schema；
- prompt中的“必须”不能替代runtime enforcement；
- pass@k/pass^k用于评估agent稳定性。

ECC是harness工程方法参考，不是Cadence/verification语义的权威来源。EDA命令和signoff规则仍以live tool、项目contract与官方资料为准。

## 附录 B：服务器 Live Probe 记录

### B.1 环境与版本

| 项目 | Live result |
| --- | --- |
| Claude Code | `2.1.195` |
| Babel Python | `/home/s8/Babel/.venv/bin/python`, Python `3.9.22` |
| Xcelium | `xrun 26.03-a081` |
| JasperGold | `2026.03 FCS` |
| IMC | 当前shell PATH未发现 |
| Verilator | `/home/s8/.local/bin/verilator`, `5.050` |
| Icarus Verilog | `/home/s8/.local/bin/iverilog`, `13.0` |

版本记录仅代表2026-07-12本次服务器会话。正式flow每个candidate仍需生成capability manifest。

### B.2 Xcelium 正例与负例

正例：最小SystemVerilog design/TB用 `-seed/-svseed/-covtest/-covworkdir/-xmlibdirname` 成功compile、elaborate、simulate，结构化PASS并生成coverage UCM/UCD。`xrun -helpall` 确认这些options在当前版本存在。

负例：

```text
XCELIUM_RUN_COMPLETE
exit:0
```

没有PASS marker和simulation end语义，当前parser仍返回 `valid=true`。另一日志含“terminated unexpectedly”但尾部exit0，也返回valid。该行为直接证明parser的“valid”不是test pass contract。

### B.3 Coverage parser 负例

输入人工构造的summary：functional/line/branch/toggle均100%，配套sim log没有test verdict。当前parser输出：

```json
{
  "valid": true,
  "meets_target": true,
  "tests": [{"name": "regression", "status": "pass"}]
}
```

这说明parser把coverage文本存在误当作regression通过，且test provenance被凭空创建。

### B.4 Verilator 负例

日志依次包含：

```text
Coverage: 100
TEST PASS
Segmentation fault
exit:139
VERILATOR_RUN_COMPLETE
exit:0
```

当前parser仍输出 `valid=true/meets_target=true`。当前rendered shell保存过内部rc，但末尾echo可使shell整体返回0。目标runner必须使用process API和独立verdict contract。

### B.5 JasperGold 正例与负例

负例：当前runner的 `-worker_thread` 被工具报 `Unrecognized switch`；当前Tcl fresh session执行 `clear` 时报无design modules。

正例：清理子进程proxy环境后，服务器安装自带FPV example使用以下命令族成功：

```text
jg -fpv -batch -no_wait -proj <project-dir> -tcl FPV_verilog_sva_example.tcl
```

其流程显式analyze Verilog/SVA、elaborate、clock、reset、prove/report；live结果为10/10 assertions proven、63/63 covers covered、process rc0。这区分了“Jasper不可用”和“当前harness调用错误”。

### B.6 Gate 负例

构造 canonical-like report：

- functional/line/branch/toggle全部0；
- `tests=[]`；
- `coverage_waiver.authorized=true`；
- lesson declined给出reason。

当前 `run_gate("test")` 返回6/6 checks通过、overall pass=true。原因包括blanket waiver绕过全部coverage和Python `all([])` vacuous true。该fixture应成为Stage 0永久回归测试。

### B.7 Generator 负例

- plan generator对真实gpgpu MAS返回pass但 `test_scenarios=0`；
- TB generator返回complete但 `ports_connected=0`；
- 生成TB只含一个clock/reset和100-cycle smoke；
- 未纳入四异步500 MHz clocks、scoreboard、coverage、SVA、HIPI、DRAM、JTAG/DFT或E2E。

因此不能通过微调模板解决；必须先把project inputs编译为structured contract。

## 附录 C：拟新增或重构资产矩阵

### C.1 P0 必改

| 类别 | 资产 | 动作 |
| --- | --- | --- |
| gate | `_gate_common/gate_runner.py` | empty set、waiver、formal、digest fail-closed |
| schema | `test_report.schema.json` | 删除self-authorized waiver；required typed statuses |
| Xcelium | renderer/runner/parser | real rc、unique work、structured verdict |
| Jasper | renderer/runner/parser | version-valid invocation、complete property status |
| Verilator | renderer/runner/parser | native path、real rc、crash precedence |
| coverage | `parse_cov.py` | 不生成test；DB provenance required |
| tests | verification skill tests | 固化NEG-001至NEG-018中的P0子集 |
| synthesis entry | command/hook/gate | exact accepted verification candidate |

### C.2 Evidence spine

| 类别 | 资产 | 作用 |
| --- | --- | --- |
| profile | verification profile schema/data | 单一method/threshold authority |
| candidate | source manifest/candidate scripts | 输入身份与stale detection |
| state | flow state/event scripts | 可恢复编排 |
| job | scheduler/runner/result schemas | 可重复EDA执行 |
| metrics | coverage ledger | numerator/denominator/scope/backend |
| waiver | external ledger | 职责分离与到期控制 |
| release | assembler/promoter | canonical fail-closed handoff |

### C.3 Multi-subagent

| 类别 | 资产 | 作用 |
| --- | --- | --- |
| coordinator | `bba-guru-verification.md` | state-driven orchestration |
| 7 workers | agents/skills | 隔离职责与上下文 |
| spawn hook | allowlist | caller/target/stage限制 |
| write hook | scope | 防止cross-package/frozen-core写入 |
| fan-in hook | exact set | 防缺失、重复、stale result |
| release hook | promotion | 防绕过canonical decision |

## 附录 D：来源与证据登记

### D.1 Primary / official

1. Claude Code, [Create custom subagents](https://code.claude.com/docs/en/sub-agents). 用途：独立context、tools、nested subagents与限制。
2. Claude Code, [Hooks reference](https://code.claude.com/docs/en/hooks). 用途：PreToolUse/PostToolUse/stop enforcement边界。
3. Anthropic, [Claude Code v2.1.172 release](https://github.com/anthropics/claude-code/releases/tag/v2.1.172). 用途：nested subagent版本基线。
4. Anthropic, [Claude Code v2.1.195 release](https://github.com/anthropics/claude-code/releases/tag/v2.1.195). 用途：服务器当前版本对应release context。
5. Cadence, [Xcelium Logic Simulation](https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html). 用途：simulation/testbench platform能力边界。
6. Cadence, [Jasper Verification Platform](https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform.html). 用途：formal/static platform能力边界。
7. Cadence, [vManager](https://www.cadence.com/en_US/home/resources/datasheets/vmanager-ds.html). 用途：plan、metrics、regression、closure架构参考。
8. Cadence, [Formal Verification IP](https://www.cadence.com/en_US/home/tools/system-design-and-verification/verification-ip/formal-vip.html). 用途：protocol formal能力候选；不证明本机license。
9. IEEE, [IEEE 1800-2023 SystemVerilog](https://standards.ieee.org/ieee/1800/7743/). 用途：语言标准版本与权威入口。
10. Accellera, [UCIS](https://www.accellera.org/downloads/standards/ucis). 用途：coverage interoperability/data model方向。
11. Accellera, [Portable Test and Stimulus Standard](https://accellera.org/downloads/standards/portable-stimulus). 用途：future scenario portability背景；本方案不要求立即引入PSS。
12. Verilator, [Overview](https://verilator.org/guide/latest/overview.html). 用途：Verilator适用范围与workflow。
13. Verilator, [Coverage Analysis](https://verilator.org/guide/latest/exe_verilator_coverage.html). 用途：backend-specific coverage flow。

### D.2 High-quality community / open project

1. OpenTitan, [DV Methodology](https://opentitan.org/book/doc/contributing/dv/methodology/index.html). 用途：testplan、testbench、coverage与DV结构参考。
2. OpenTitan, [Testplanner](https://opentitan.org/earlgrey_1.0.0/book/util/dvsim/doc/testplanner.html). 用途：testpoints/tests/coverage mapping和structured plan参考。
3. OpenTitan, [Signoff Checklist](https://opentitan.org/book/doc/project_governance/checklist/index.html). 用途：closure维度与工程治理参考。

### D.3 Local primary evidence

本次结论优先级最高的是服务器当前runtime code、project contract、tool installed help/example与live probe。外部资料用于解释目标方法，不覆盖live事实。证据等级：

```text
E0 live command/tool result
E1 current runtime code/schema/hook
E2 accepted project artifact/ADR/traceability
E3 official vendor/standard documentation
E4 high-quality community project methodology
E5 engineering inference/proposed design
```

文中“已复现”仅用于E0；“当前脚本行为”用于E1；“建议/目标/应”表示E5设计结论。

## 附录 E：检索日志、范围与未决项

### E.1 Retrieval log

```yaml
retrieval_log:
  task: "Audit and optimize bba-guru-verification"
  date: "2026-07-12"
  local_queries:
    - "bba-guru-verification and verification command/skill references"
    - "coverage_waiver, tests, formal, ready_for_synth in schemas and gates"
    - "gpgpu_chiplets no-UVM, clock, DRAM, HIPI, DFT, JTAG, traceability"
    - "ECC typed action, state, eval, deterministic gate patterns"
  web_queries:
    - "Claude Code subagents nested agents official"
    - "Cadence Xcelium Jasper vManager official"
    - "Accellera UCIS official"
    - "OpenTitan DV methodology testplan coverage"
    - "Verilator coverage official"
  live_probes:
    - "tool realpath/version/help"
    - "Xcelium positive smoke and parser negatives"
    - "Jasper current harness negative and installed FPV positive"
    - "Verilator masked process failure"
    - "coverage fabricated report"
    - "gate empty tests/self-waiver"
    - "plan/TB generator against gpgpu MAS"
```

### E.2 未决项

以下内容未被本次审计证明，实施时必须显式关闭：

1. IMC是否通过特定Cadence setup script可用，以及实际版本/license；
2. 服务器是否部署vManager、Jasper具体apps、CDC/RDC app和Formal VIP license；
3. `gpgpu_chiplets` 六条E2E scenario的最终stable IDs和全部oracle；
4. 四个500 MHz clock domain的最终命名、phase/reset关系与允许频率容差；
5. `MEME1G_4H`内部bank/channel/row mapping及DRAM timing abstraction最终参数；
6. HIPI本地规范版本、normative条款与RTL implementation coverage；
7. 当前CBB report如何迁移到canonical schema，以及formal open项的真实结果；
8. full-system regression预计runtime、license并发上限与wave/coverage retention预算；
9. accepted waiver的真实human/policy approver身份体系；
10. dedicated CDC/RDC、DFT和PPA evidence由哪些相邻subagent/stage签发。

### E.3 本次未执行

- 未运行完整 `gpgpu_chiplets` RTL compile/elaboration/simulation；
- 未生成或修改项目TB/formal deck；
- 未运行实际full-system coverage merge；
- 未对75条requirement宣称任何一条verified/closed；
- 未修改 `.claude` runtime、design RTL、MAS、idea、ADR或existing reports；
- 未证明提议的1+7 topology已带来速度或质量收益。

这些限制不削弱已复现的P0问题，但意味着目标架构的收益仍须按第22节完成implementation eval。
