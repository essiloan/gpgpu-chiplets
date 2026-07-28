---
title: "GPGPU Chiplets RTL 架构缺陷审计"
type: design-note
status: reviewed
aliases:
  - "RTL-C-0027 defect audit"
  - "GPGPU Chiplets RTL closure register"
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - area/rtl
  - area/verification
  - concept/axi
  - concept/cdc
  - concept/ras
  - concept/dft
  - status/design-relevant
source_links:
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/architecture/releases/ARCH-R-0004/architecture_release_report.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/mas/mas.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/mas/M02_clock_reset_manager/"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/rtl_flow_state.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl_artifact.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/rtl_static_report.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/.handoff/ready-for-verification.md"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/verification/verification_flow_state.json"
  - "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/architecture/contracts/modules/"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala"
created: 2026-07-22
updated: 2026-07-23
confidence: medium
server_mirror: "Chiplet_Server:/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/audits/RTL-C-0027/architecture-defect-audit.md"
server_mirror_role: "evidence-only; non-authoritative"
rtl_candidate_id: "RTL-C-0027"
rtl_candidate_digest: "d-f83a3cec669e693a9784e74f"
document_role: "candidate-scoped implementation evidence"
architecture_authority: false
claude_code_entry_id: "CC-RTL-AUDIT-C0027"
audit_input_snapshot_sha256: "4af1a941dadb49f64acfb0cd1520a27cd15b90ae38d075697f2af53d8d371534"
audit_input_snapshot_scope: "pre-correction server bytes captured 2026-07-23T16:00:10+08:00; not a self-hash"
integrity_note: "The current-file SHA-256 must be recorded in an external evidence record; an embedded self-hash is not authoritative."
---

# GPGPU Chiplets RTL 架构缺陷审计

> [!abstract] 文档定位
> 本文以 Chiplet_Server 当前 accepted 对象 `RTL-C-0027` 的 **sealed RTL bytes** 为实现基准，以其绑定的 `mas-fa77ab3aa8878954ccf5555c` 及 canonical module/system contracts 为目标契约。`ARCH-R-0004` 仅是 `verification_seed_successor`，`promotes_mas_bytes=false` 且声明无 RTL semantic impact，因此不能被解释为对 C27 新 RTL 语义的架构追认。本文是独立的 architecture/RTL closure register，配套阅读 [CC-ENTRY-ARCH | GPGPU Chiplets 全系统架构入口](../../../../idea/gpgpu-chiplets.md) 与 [CC-LOAD-17 | 参数/RTL 一致性审核](../../../../idea/16-full-system-integration-consistency-audit-and-closure-plan.md)，不替代 candidate manifest、SystemVerilog 源码、结构化架构契约或验证结果。
>
> “全部缺陷”在本文中的严格含义是：截至 2026-07-23，对 C27 的 304 个封存文件、M01-M18 canonical RTL、CBB、Ventus 集成边界、C24→C27 差异和现有验证证据进行静态审计后，可识别并可定位的缺陷全集。C27 已有 RTL-stage WP-SYS smoke，但尚无绑定 C27 的完整 verification flow；formal、coverage、CDC/RDC、STA/PPA 和 DFT signoff 仍未完成，因此本文不能证明不存在其他潜伏缺陷。

> [!note] 2026-07-23 latest-state correction
> Durable RTL journal events 186-188, the current C27 integration/static/review/release reports, `rtl_artifact.json`, and the active `ready-for-verification.md` consistently bind the promotion and handoff to `RTL-C-0027`. `rtl_flow_state.json` still contains stale mirror fields (`active_rtl_candidate_id=RTL-C-0013-pending` and stage bindings to C26/C12), while the canonical full-verification state remains bound to C24. The stale mirror is an evidence-ledger defect; it does not negate the durable C27 promotion. This correction changes no RTL finding status.

> [!important] Claude Code 读取边界
> 本文是 `RTL-C-0027` candidate-scoped implementation evidence，不是 idea、ARCH release、MAS 或 RTL flow state 的替代权威。阅读顺序：先读 [CC-ENTRY-ARCH](../../../../idea/gpgpu-chiplets.md)，再读本文；涉及具体结论时必须回到 [C27 manifest](../../../candidates/RTL-C-0027/manifest.json)、[RTL static report](../../rtl_static_report.json)、[RTL artifact](../../../../rtl_artifact.json) 与 sealed source 复核。本文不得用于静默关闭 finding、提升 capability 或生成 `ready-for-synth`。

## 0. 执行结论

### 0.1 一句话结论

`RTL-C-0027` 是一个 **manifest 完整、能够静态 elaboration、已解除 M02/M03 首根 reset 环依赖并修复 M01 SEC first-fault leg，但仍不可到达可信 OPERATIONAL、不可完成真实端到端事务、不可依赖 RAS/DFT，且尚未进入 candidate-bound 全量 verification 的 integration-repair candidate**。它可以作为下一轮 RTL 修复输入，不应作为 workload、性能、CDC、DFT、physical design 或 product release signoff 的功能基线。

### 0.2 当前对象身份

| 属性 | 核验结果 |
|---|---|
| Candidate | `RTL-C-0027`，manifest design iteration 7，`immutable=true` |
| 封存时间 | `2026-07-23T04:27:21.258087+00:00`，即北京时间 12:27:21 |
| Candidate digest | `d-f83a3cec669e693a9784e74f` |
| MAS binding | `mas-fa77ab3aa8878954ccf5555c` |
| Architecture binding | `ARCH-R-0004`；仅更新 verification seed，不提升 MAS bytes、不改变产品语义 |
| Work package | manifest：`WP-generated_top`；本轮 static/review：`WP-FFARB-PRIORITY-RTL-C-0027` |
| 文件数 | 304 = 285 Ventus generated SV + 18 canonical M01-M18 SV + 1 CBB SV |
| Manifest/canonical integrity | 304/304 manifest SHA-256 自洽，canonical `source_path` 与 C27 逐项相同，0 mismatch |
| 与 C24 关系 | 仅 3/304 文件变化：M02、M03、M01 top；其余 301 文件 byte-identical |
| RTL-stage evidence | static/review/release report 均指向 C27，grade=`compile-elaborated`；WP-SYS smoke `errors=0`；ready-for-synth 不存在 |
| Full verification state | `verification_flow_state.json` 仍绑定 C24 revision 10 / `FAILED_TECHNICAL`；不存在 C27 full-flow formal/coverage/release |
| Durable release identity | RTL journal seq 186-188 records `RELEASE_VALIDATED` -> `CANDIDATE_PROMOTED` -> `HANDOFF_WRITTEN`; current integration/static/review/release reports, `rtl_artifact.json` and handoff all bind C27 |
| Flow-state mirror consistency | `rtl_flow_state.json` top-level accepted=C27/status=RELEASED, but active remains C13-pending and stage mirrors remain C26/C12. This is a stale-snapshot defect, not evidence that durable C27 promotion failed |
| Audit integrity baseline | Pre-correction server bytes SHA-256=`4af1a941...`; the prior embedded `e9c205da...` value was stale and has been replaced by a scoped input-snapshot hash. Current-file integrity must be recorded externally |

### 0.3 发布阻断判定

本文保留 **159 条历史 closure findings**，其中 C27 已关闭 2 条，当前 **active 157 条**：P0 84 条、P1 70 条、P2 3 条；active 状态为 Confirmed 106 条、Contract gap 24 条、Potential 16 条、Evidence gap 11 条，另有 Closed 2 条。数量表示可独立分派和验收的整改单元，不等同于彼此独立的根因。C27 关闭的是同一 reset-bootstrap 根因在 M02/M03 两个责任边界上的记录；新增两条则是 C27 证据状态归一化和 candidate provenance 问题。

| 平面 | 当前判定 | 直接原因 |
|---|---|---|
| Cold boot | **RESET RELEASE PASS / P0 SYSTEM BOOT BLOCKED** | C27 已释放四域 reset；但 M03 仅到 EARLY_MGMT，M11 U0 与 M08 initialized-ready 仍不可达，且 GPGPU reset 在功能 milestone 前已释放 |
| Host control | **P0 BLOCKED** | 352-bit host request 未消费；M11 AXI-Lite tie-off；M06/M07 五通道语义错误 |
| GPGPU launch | **P0 BLOCKED** | launch 输入没有真实 host 来源；M08 gate/recovery 未接；wrapper ready 定义错误 |
| Memory traffic | **P0 BLOCKED** | M10 ownership/仲裁/错误终止错误；M14 burst/ECC/commit 语义不合规 |
| HIPI | **P0 BLOCKED** | M11 明确 partial fail-closed，停在 `SIDEBAND_ALIVE`，PAIF/AXI/ARQ/CRC datapath 未实现 |
| CDC/RDC | **P0 BLOCKED** | epoch/reset/status/event crossing 不闭合，M12 存在直接 mixed-domain combinational logic |
| RAS/first-fault | **P0 BLOCKED** | 多数 producer 端口未接，winner/ACK/epoch/source-leg 逻辑错误 |
| Security/debug | **P1 MODEL-ONLY** | lifecycle/profile 被硬绑；aperture 分支错误；JTAG opcode/evidence 未冻结 |
| DFT/stack test | **P1 EVIDENCE-PENDING** | width=1、sentinel=0、结果输入未形成 verdict，测试控制没有真实 scan/MBIST/FPP 连接 |
| Verification | **RTL-STAGE SMOKE PASS / P0 FULL FLOW ABSENT** | C27 WP-SYS 只证明 reset smoke 等浅层条件；raw log 候选标签、stage ledger、lint typed status 不一致，formal/coverage/release 未绑定 C27 |

### 0.4 必须优先关闭的十个问题

1. 保留 C27 的 SYS self-release 修复，同时把 HIPI training/compatibility、DRAM init、M08 initialized-ready 纳入 downstream reset/launch milestone，禁止“reset 已释放”冒充“系统已启动”。
2. 对齐 M02 detailed MAS、structured `mas.json`、RTL 与 test 的 epoch policy；禁止把 `before==after` 标为 `EPOCH_ADVANCED`。
3. 明确 M11 partial profile 的 management-ready / simulation bypass 语义，不能把 fail-closed stub 当作 U0。
4. 由 MAS/contract 生成并 machine-check M01 connection map，关闭 103 个非预期 omitted ports。
5. 重构 M06/M07 AXI4-Lite ownership、AW/W 解耦、terminal response 和 backpressure。
6. 重构 M10 为真实 per-transaction/per-ID context，并修复仲裁、error sink、burst 和 timeout。
7. 使 M14 实现契约一致的 burst、ECC SECDED、地址合法性、TSV acceptance/commit 和 status propagation。
8. 重建 M01 seven-leg first-fault：锁存 winner、仅 ACK captured source、拆分 MEM/HIPI producer、正确分发 epoch。
9. 统一 M09/M12/M13/M16 CDC primitive 与 reset/epoch protocol，完成 CDC/RDC 与 mailbox formal。
10. 修正 C27 evidence ledger 与测试 vacuity，随后以 Verilator+C++ 重跑 AXI、fault/recovery、SEC-priority 和 Ventus workload；禁止用 cocotb 替代该基线。

## 1. 审计方法与判定规则

### 1.1 权威优先级

1. `RTL-C-0027/manifest.json` 与 `src/**/*.sv`：当前实现行为的第一权威。
2. `mas-fa77...` 对应的 detailed module MAS/FSM、structured `mas.json` 和 sealed module/interface contracts：目标行为与 interface inventory 的权威集合；集合内部冲突必须显式登记，不能择一静默覆盖。
3. `ARCH-R-0004` 仅授权 verification seed successor；其 `promotes_mas_bytes=false` / no-semantic-impact 声明不能修复或覆盖已有 architecture/RTL 冲突。
4. 独立 candidate-local Verilator elaboration、named-port coverage、module reachability 和 warning inventory：可复现静态证据。
5. 项目 static/review/release 与 handoff：仅在检查范围和 candidate binding 自洽时采用；与 sealed source/raw log 冲突时不得放大结论。
6. dynamic/formal/coverage/CDC/RDC/physical result：C27 当前只有 RTL-stage WP-SYS smoke；完整 verification state 仍在 C24，不允许推定 C27 已通过 full flow。

### 1.2 Severity

| 等级 | 定义 | 处理要求 |
|---|---|---|
| **P0** | 阻止 cold boot、端到端事务、数据正确性、错误隔离或基本验证进入 | 下一 candidate 前必须关闭；不得 waiver-only |
| **P1** | 安全、恢复、诊断、DFT、并发角落或能力声明不可信 | system verification baseline 前关闭，或明确 capability fail-closed |
| **P2** | 可维护性、复现性、lint policy、结构一致性或未来集成风险 | release candidate 前关闭 |
| **P3** | 注释、命名、文档漂移，不直接改变当前功能 | 与相关功能修改一并清理 |

### 1.3 Finding 状态

| 状态 | 含义 |
|---|---|
| **Confirmed** | 可从 sealed bytes、端口连接或确定性静态结果直接证明 |
| **Contract gap** | 当前实现与 sealed architecture/MAS contract 不一致 |
| **Potential** | 源码存在明确失效条件，但触发概率/范围需 dynamic 或 formal 量化 |
| **Evidence gap** | 缺少供应商、工具、验证或物理证据，不能声明能力，也不能直接判定实现逻辑错误 |
| **Closed** | 指定 candidate 已从 sealed diff 与有判别力证据证明关闭；保留历史 ID，不计入 active 总数 |

### 1.4 源码引用约定

本文的 `src/...:Lx-Ly` 均相对于：

```text
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/
```

行号对应 sealed `RTL-C-0027`。301 个 byte-identical 文件沿用经复核的定位；M01/M02/M03 的引用已按 C27 重新定位，后续 candidate 修改后仍须重算。

### 1.5 RTL-C-0027 re-baseline 范围

C24 深审形成的 157 条台账保持为 predecessor baseline。本轮先对 manifest SHA、canonical source 和 C24→C27 diff 做集合级复核，再按变更影响面逐条重判；没有用“新 candidate”自动重置未改源码的 finding。

| 迁移 | 变化文件 | 实际语义 |
|---|---|---|
| C24→C25 | M02、M03 | M02 自主释放 SYS；M03 step 0 改为等待 level ACK，再发 downstream requests |
| C25→C26 | M02 | `epoch_broadcast_valid` 从 one-cycle pulse 改为 cold-POR 前持续 level |
| C26→C27 | M01 top | SEC leg 直接消费 M04 packed 168-bit payload，删除未驱动 per-field reconstruction |
| C24→C27 直接比较 | **3/304 changed，301/304 byte-identical** | 改动面严格限制在上述三文件；其余模块 finding 不因版本号变化而关闭 |

本轮关闭 `RTLDEF-M02-001`、`RTLDEF-M03-001` 两条历史 P0；C27 同时关闭此前未独立编号的 `FF_ARB_SEC_PRIORITY` 回归。新增 `RTLDEF-VER-009`、`RTLDEF-VER-010` 两条 evidence-control finding。除 M02 epoch finding 按新事实重写、VER-005 由 Evidence gap 精确化为 Confirmed 外，其余 301 文件及相关 finding 保持原结论。

## 2. 系统级失效链

### 2.1 Reset release 已修复，但 system boot 仍不可达

```mermaid
flowchart LR
  P["POR deassert"] --> Q["M02 qualifies clk_sys"]
  Q --> S["M02 self-releases rst_sys_n"]
  S --> A0["M03 observes level ACK[0]"]
  A0 --> D["M03 requests HIPI -> MEM -> GPGPU reset release"]
  D --> R["Four resets deasserted: WP-SYS PASS"]
  S --> E["M03 activity FSM: EARLY_MGMT"]
  E -->|requires real U0| H["M11 remains SIDEBAND_ALIVE"]
  H --> B["OPERATIONAL blocked"]
  R --> G["GPGPU reset released before HIPI/DRAM/M08 functional milestones"]
```

C27 改变了第一段失效链，但没有关闭系统启动：

1. M02 在 `qual_sys_r` 后自主置 `rst_sys_released`，level ACK 使 M03 能在 SYS reset 解除后继续，原 M02/M03 circular wait 已关闭。
2. C27 WP-SYS 观察到 `sys/hipi/mem/gpgpu=1`、epoch=`0x0002`；这是 reset deassert smoke 的有效证据。
3. 同一 log 的系统状态仍是 `boot_status=0x01`、`activity_state=EARLY_MGMT`。M11 从 RESET 进入 `SIDEBAND_ALIVE` 后仍不到 U0，M03 无法进入 INITIALIZING。
4. M03 reset sequencer 与 activity milestone 解耦，仅按 ACK 释放 HIPI/MEM/GPGPU；因此 GPGPU reset 可在 HIPI training、compatibility、DRAM init 和 M08 initialized-ready 之前解除。
5. 即使绕过 M11，M01 的 `gpgpu_wrapper_ready=m08_gpu_busy || launch_gate` 在 idle initialization 阶段仍不可满足。

因此 C27 可以声明“首根 reset 环依赖已修复、四域 reset smoke 通过”，不能声明“cold boot 到 OPERATIONAL 已通过”。

### 2.2 Host 到 CSR 的控制路径不可用

目标路径应为 Host -> HIPI M11 -> M13 -> M06 -> M07 -> M05/M08。当前实际为：

- top-level `io_host_req_bits[351:0]` 没有任何 consumer；
- M11 control AXI-Lite 的 AW/W/AR valid 均固定 0；
- M13 即使单独激励，也可能被固定 timeout、窄脉冲 abort 和 response correlation 问题破坏；
- M06 可能在 owner 与 registered payload 不一致时接受或返回事务；
- M07 在 downstream 接受请求前即可返回 B，并可能重复发出 AR；
- top-level `io_host_rsp` 只保存“最近一次 AXI read data/resp”，没有 request/response valid、tag 或 completion 语义。

因此当前不存在可验证的 host command transport。

### 2.3 GPGPU 到 DRAM 的数据路径不保序、不保数

目标路径为 Ventus TL-like A/D -> M08 -> M09 -> M10 -> M14 -> M15/native TSV。当前多个位置同时破坏 conservation：

- M08 把 16-bit TileLink source 截成 8-bit AXI ID，只支持一个 read/一个 write 和 `LEN=0`；
- M08 可在 `tl_a_ready=0` 时内部接受请求，并把 AXI `BRESP/RRESP/RLAST` 当作成功 completion；
- M09 只有 FIFO 结构，epoch reset、drain 与 transaction completion 不闭合；
- M10 用单个 AW/AR source register 路由多个 outstanding response，并存在 request 丢失、starvation、同 ID 双分配、非法 ID 永久 backpressure以及 forwarded/error response 竞争；
- M14 接受 burst，却只保留最后一个 W beat、只发一次 TSV op、只返一个 R beat；固定 write-before-read 调度又可使 read 永久饥饿；
- M15 sparse store 满时可静默丢写但仍安排 completion，latency pipe 满时还会阻断 mandatory refresh。

任何单点 smoke pass 都不能证明该链路支持并发、burst、backpressure 或错误终止。

### 2.4 First-fault 记录不满足 first-event-wins

> [!note] Server evidence route
> 目标 RAS 合同见 [Lifecycle/Security/RAS/DFT](../../../../idea/04-lifecycle-security-ras-and-dft.md) 与 [M01 MAS](../../../../mas/M01_gpgpu_chiplet_top/MAS.md)；实现证据见 [C27 sealed top](../../../candidates/RTL-C-0027/src/rtl/top/gpgpu_chiplet_top.sv)。C27 已修复 SEC leg packed-payload 数据源，其余 producer omission、双腿复用、winner/ACK/epoch 缺口未变化。

顶层实现了 seven-leg priority skeleton，但至少存在以下系统性破坏：

- C27 已把 SEC leg 改为直接使用 M04 packed payload，关闭未驱动 per-field 重构导致的 `FF_ARB_SEC_PRIORITY` 回归；该局部修复不改变下列系统性缺口；
- 103 个 omitted child ports 中包含多数 producer 的 `valid/code/reqid/addr/syndrome/epoch/ack`；
- M12 同一个 HIPI-domain bundle 同时被当作 MEM 和 HIPI 两个 producer；
- M13/M03 没有 valid/ack，top 以 `event_epoch != 0` 猜测 valid；
- winner leg 没有与 sticky payload 一起锁存，clear 时 ACK 的是“当前组合 winner”；
- stale 分支给非 winner leg 也送 ACK，可能清除未被记录的 fault；
- `m08_launch_sequence_snapshot` 未驱动，M02 reset cause 也不是 latched cause；
- M05 `snapshot_request` 同时承担 counter snapshot、first-fault clear 和 producer ACK。
- M14 legacy snapshot 与 syndrome 多处发生 129->128、34->32、33->32 截断，autonomous scrub ECC 又可能借用 stale host context。

这意味着 fault 可能丢失、错 ACK、重复出现在两腿、带错误 epoch/sequence/cause，或在软件读取/触发 snapshot 时被意外清除。

### 2.5 Verification gate 与 RTL 事实不一致

旧 C24 semantic gate 的 23/23 PASS 主要验证 YAML、RDL、字段宽度、文本化 source rows 和 contract set equality，未发现 sealed M01 的 103 个 omitted ports。C27 `rtl_artifact.json` 继续声明 `lint_clean=true`，但官方 Slang 304-file job 的 raw stdout 是 `Build failed: 20 errors`、`rc=5`，随后由 report prose 归类为 20 个 waived timescale advisories；独立 C27 full-top Verilator 又报告 3,881 条 warning，其中 103 `PINMISSING`、64 `UNDRIVEN` 和 5 `SYNCASYNCNET`。同时，C27 WP-SYS 把 `epoch_before=0x0002, epoch_after=0x0002` 标为 `EPOCH_ADVANCED PASS`，并在 `multi_prod=0`、`L3_live=0`、`L4_cap=0` 时通过 first-fault conservation。

结论是：现有 RTL-stage evidence 可证明指定 compile/smoke 步骤运行并关闭两个局部回归，不能证明 candidate connectivity、事务功能、epoch 语义或 RAS 端到端正确。

## 3. M01 顶层集成缺陷

> [!note] Server evidence route
> 目标拓扑见 [全系统架构视图](../../../../idea/00-system-architecture-overview.md)，实现拓扑见 [C27 sealed top](../../../candidates/RTL-C-0027/src/rtl/top/gpgpu_chiplet_top.sv)。C27 的 17 个 canonical child instance 拓扑未变；变化限于 M01 SEC first-fault leg 数据源、M02 reset/epoch 与 M03 reset handshake。下表定位已按 C27 重算。

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M01-001` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L1321-L2250`；Verilator `PINMISSING=103` | 11 个 child 共遗漏 103 个 named ports：M02 9、M04 4、M06 8、M07 8、M08 4、M09 16、M10 8、M14 11、M16 9、M17 13、M18 13。主要损失 epoch、first-fault、PLL/reset cause、thermal/power 和 DFT evidence。必须从 MAS 生成 machine-readable port map，并做到 0 个非授权 omission。 |
| `RTLDEF-M01-002` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L43-L50`；无 `io_host_req_bits` consumer | 352-bit host request 完全未消费；HIPI 外部边界又没有独立 PAIF valid/ready pins。当前 host 输入不是事务接口，`io_host_rsp` 不能代表其 completion。必须冻结外部 transaction envelope 或删除伪接口，禁止靠未解释 packed bus 暗示可用 host transport。 |
| `RTLDEF-M01-003` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L143-L189,L1644-L1649,L1851-L1853,L1949` | watchdog、recovery、completion、counter snapshot、I-cache invalidate、M12 drain 被绑 0；PAIF ready/valid 被常量化。多个 architecture owner 因而永远无事件或持续伪事件。每个 tie-off 必须有 capability state、fail-closed rationale 和 verification test，否则连接真实 producer。 |
| `RTLDEF-M01-004` | P1 / Contract gap | M04/M17/M18 instances；`src/rtl/top/gpgpu_chiplet_top.sv:L2177-L2249` | lifecycle strap 固定 TEST，manifest/profile compatibility 固定 true，DFT/MBIST/FPP evidence 固定 0。它绕过负向 compatibility/security path，同时让 DFT 只能是 compile stub。必须由 POR-latched strap/config owner 驱动，并覆盖 TEST/DEV/LOCKED 和 mismatch tests。 |
| `RTLDEF-M01-005` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L730-L741,L993-L1083` | current epoch 只同步到 HIPI；gpgpu/mem/dft producer 所需 epoch 没有独立 coherent distribution。将多位 epoch 用裸 2FF 采样也可能 torn。必须为每个 source domain 建立 stable mailbox/handshake，并提供 reset-epoch assertion。 |
| `RTLDEF-M01-006` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L635,L1243-L1254` | `m08_launch_sequence_snapshot` 无驱动，M02 reset cause 为 live `~por_n` 而非事件 cause，聚合时又以 live fill 拼入 sticky payload。first-fault 的 sequence/cause 既不 producer-atomic，也可能恒 0/X。必须由真实 owner 在事件 capture 时提供稳定快照。 |
| `RTLDEF-M01-007` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L896-L1051` | 多个 producer wire 在 top 声明但 child port 未连接；M13/M03 valid 由 epoch 非零推导，二者又无 ACK；M03 legacy epoch 固定 0。系统不能区分 no-event、epoch 0 event 和 stale payload。所有 producer 必须使用统一 valid/payload/ack mailbox。C27 对 SEC leg 的 packed-payload 修复只关闭一个局部 undriven reconstruction，不关闭本项。 |
| `RTLDEF-M01-008` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L961-L1033` | M12 单一 `clk_hipi` bundle 被复制到 MEM/HIPI 两腿，MEM leg 甚至以 `clk_mem` 作为 source clock。一个事件可能双重参与仲裁，且 MEM CDC 从错误时钟采样。必须把 M12 拆成真正的 HIPI-side 与 MEM-side endpoints。 |
| `RTLDEF-M01-009` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L1158-L1222` | winner 由组合 valid/rank 实时计算，没有与 `ff_agg_payload_q` 一起锁存；软件 clear 时 winner 可能已经变化，ACK 将发给另一个 source。必须锁存 `{winner_leg,winner_member,event_epoch,payload}` 并以该 context 路由唯一 ACK。 |
| `RTLDEF-M01-010` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L1215-L1222` | 每个 ACK assignment 的非 winner 分支仍直接等于 `ff_event_stale`。当 winner stale 时，所有其他 legs 都可能收到 ACK，未被记录的 pending fault 被清除。非 winner ACK 必须恒 0，并以 formal 证明 onehot0。 |
| `RTLDEF-M01-011` | P0 / Contract gap | `src/rtl/top/gpgpu_chiplet_top.sv:L1225-L1269` | sticky register 只存 payload，不存 source context、后续事件计数或 guarded-clear 状态；`snapshot_request` 直接 clear。必须实现 source-inactive、drain complete、epoch/sequence match、authorized write 和 all-leg-idle 等 clear guards。 |
| `RTLDEF-M01-012` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L1290-L1318` | `gpgpu_wrapper_ready` 采用 busy-or-gate 逻辑，导致 idle initialized GPU 被判 not-ready；`io_host_rsp` 只记录最近 read，无 valid/tag；`gpgpu_wg_done=!busy` 把 idle 当作 workgroup done。必须分别定义 `initialized_ready`、`active/busy`、`completion` 和 host response handshake。 |
| `RTLDEF-M01-013` | P0 / Confirmed | `src/rtl/top/gpgpu_chiplet_top.sv:L576,L2018-L2021,L2075,L2094-L2096`；Verilator `WIDTHEXPAND` | M15 返回 72-bit `rcheck[71:0]`，top 却把 M14 leg 声明为 71 bit并在实例口与额外 assign 中两次截取 `[70:0]`，永久丢弃第 72 个 check bit。当前 M14 的伪 ECC 恰好掩盖了影响，但任何合规 8 x 9-bit SECDED 修复都会在边界被破坏；必须端到端保持 72 bit并增加逐 slice error injection。 |

### 3.1 103 个 omitted ports 的分布

| Child | 数量 | 主要类别 |
|---|---:|---|
| M02 | 9 | `pll_lock_i`、reset cause、first-fault |
| M04 | 4 | first-fault、epoch |
| M06 | 8 | first-fault、epoch |
| M07 | 8 | first-fault、epoch |
| M08 | 4 | first-fault、epoch/launch snapshot |
| M09 | 16 | gpgpu/mem 双域 first-fault、epoch |
| M10 | 8 | first-fault、epoch |
| M14 | 11 | thermal/power、first-fault、epoch |
| M16 | 9 | first-fault、epoch-stable |
| M17 | 13 | DFT diagnosis、first-fault、epoch |
| M18 | 13 | FPP diagnosis、first-fault、epoch |
| **合计** | **103** | canonical connectivity 未闭合 |

## 4. M02-M07 时钟、系统控制、安全与 AXI4-Lite

### 4.1 M02 `clock_reset_manager`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M02-001` | P0 / **Closed (C27)** | `clock_reset_manager.sv:L201-L284`；C27 WP-SYS `ALL_RESETS_RELEASED` | C27 已令 M02 在 `qual_sys_r` 后自主置 `rst_sys_released`，不再等待 M03 req[0]；ACK[0] 改为 released-state level。sealed diff 与 no-force smoke 均证明原 circular wait 已关闭。保持 regression assertion：M02 SYS release 不得依赖任何受 `rst_sys_n` 控制的 producer。 |
| `RTLDEF-M02-002` | P1 / Confirmed | `clock_reset_manager.sv:L72-L121` | 注释称以 `ref_clk` 监测，实际只在每个被监测时钟本域计满 200 cycles；`ref_clk` 未参与任何 health measurement。缺钟时 counter 不前进，已停止的 `clk_sys` 也无法在自身 domain 报警。必须使用独立 must-run/ref domain heartbeat/window monitor。 |
| `RTLDEF-M02-003` | P0 / Confirmed | `clock_reset_manager.sv:L24-L26,L123-L170`；M01 omission | PLL deadline FSM 依赖 `pll_lock_i`，但 M01 未连接该端口。该信号可能为 X/Z，boot/fault 结果不可确定。必须连接真实 lock source；无 PLL profile 时以明确 parameter/bypass contract 替代浮空输入。 |
| `RTLDEF-M02-004` | P0 / Confirmed | `clock_reset_manager.sv:L398-L430` | `clock_loss_d=~clock_health_status[0]` 在 200-cycle qualification 前为 1，因此启动即触发 CLOCK_LOSS；qualification 后若 sys clock真停，逻辑也停止，无法触发。需要 qualification-valid gate、独立 observer 和 loss debounce。 |
| `RTLDEF-M02-005` | P1 / Contract gap | `clock_reset_manager.sv:L327-L357`；`mas.json:L500-L519`；M02 `MAS.md:§7` / `FSM.md:§6`；C27 WP-SYS line 20 | C27 实现冷 POR 时 `0x0001→0x0002` 一次、valid 此后保持高，匹配 M02 detailed MAS/FSM 的 cold-POR-only policy；但 structured `mas.json` 与 module JSON 仍写“each domain reset release cycle”，本地验收规则此前也要求 warm/recovery advance。WP-SYS 更把 `before=after=0x0002` 命名为 `EPOCH_ADVANCED PASS`。同时 14-consumer coherent fan-out 仍因 M01 omissions 未闭合。必须统一 machine contract、detailed MAS、RTL、test name/predicate 与 bridge-local reset generation；在统一前不得声明 epoch contract closed。 |
| `RTLDEF-M02-006` | P1 / Confirmed | `clock_reset_manager.sv:L360-L363` | `reset_cause={7'b0,~por_n}` 不是 latched cause；POR 释放后读值立即归 0，first-fault 聚合时无法重建复位原因。必须在 always-on/ref domain sticky capture，并由授权 clear。 |
| `RTLDEF-M02-007` | P1 / Potential | reset synchronizer logic；Verilator `SYNCASYNCNET=5` | 同一 reset 网络被同步和异步使用/重汇聚，静态工具已标出 5 个 mixed sync/async nets。必须按 async-assert/sync-deassert 模板重写，并以 RDC 检查 removal、reconvergence 和 partial-domain reset。 |

### 4.2 M03 `local_system_controller`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M03-001` | P0 / **Closed (C27)** | `local_system_controller.sv:L85-L129`；C27 WP-SYS `ALL_RESETS_RELEASED` | M03 仍运行在 `rst_sys_n` 下，但 step 0 已不再负责首根 reset；它等待 M02 level ACK[0] 后才请求 HIPI/MEM/GPGPU。该 ownership 切分与 M02 self-release 共同关闭原环依赖。关闭不代表 M03 functional milestone 已正确。 |
| `RTLDEF-M03-002` | P0 / Confirmed | `local_system_controller.sv:L163-L181`；`hipi_endpoint.sv:L178-L201` | EARLY_MGMT 要求 `hipi_profile_match && hipi_u0_ready`，但 M11 永远停在 SIDEBAND_ALIVE。C27 WP-SYS 也只到 `boot_status=0x01/activity_state=0x1`。必须提供 truthful partial-profile milestone，或完成可达 U0；不可在 top 强行伪造 READY。 |
| `RTLDEF-M03-003` | P0 / Confirmed | `local_system_controller.sv:L175-L183`；M01 `L1291-L1293` | INITIALIZING 要求 `gpgpu_wrapper_ready`，top 却以 busy/gate 组合生成，idle boot 永远为 0。readiness 应来自 M08 init/epoch-stable/adapter-idle 状态。 |
| `RTLDEF-M03-004` | P0 / Confirmed | `local_system_controller.sv:L206-L217`；M01 recovery tie-off | RECOVERY 只接受新的 `recovery_req/sequence`，而 top 把 request 固定 0；状态无 watchdog/autonomous exit。必须定义 recovery owner、authorization、sequence、timeout、terminal fail state和可重入流程。 |
| `RTLDEF-M03-005` | P1 / Contract gap | `local_system_controller.sv:L151-L153,L206-L233` | `dram_init_req`、`hipi_retrain_req` 和 `gpgpu_scoped_reset_req` 是短 pulse，但没有完整连接/ack；当前 scoped reset 实质只触及 M09 epoch-reset，不会重置 M08/GPU。必须改为 req/ack 或 level-until-accepted transaction。 |
| `RTLDEF-M03-006` | P1 / Confirmed | `local_system_controller.sv:L196-L203,L255-L263` | DEGRADED 无任何 throttle/repair 条件便无条件下一周期回 OPERATIONAL；legacy first-fault payload 使用固定/不完整 epoch 且无 ACK。需要定义 degraded entry/exit hysteresis，并迁移到统一 first-fault producer interface。 |
| `RTLDEF-M03-007` | P0 / Contract gap | `local_system_controller.sv:L95-L129`；`clock_reset_contract.json:L128-L142`；C27 WP-SYS reset trace | reset sequencer 只按 level ACK 机械执行 SYS -> HIPI -> MEM -> GPGPU，没有以 HIPI sideband/training、software compatibility、`dram_init_valid` 和 wrapper initialized-ready 作为 release milestone。C27 smoke 已实际证明四域 reset 可在 activity FSM 仍为 EARLY_MGMT 时全部解除。必须把 release intent 与 milestone FSM 合并，或以 machine-checkable precondition 证明 GPGPU release 前 memory/control plane ready。 |
| `RTLDEF-M03-008` | P1 / Contract gap | `local_system_controller.sv:L155-L161`；`m03_local_system_controller.json:L47-L57` | 实现仅检查 `clk_qualified[0]` 即离开 RESET，完全不使用 `lifecycle_state`，也不证明 default-deny 已生效或 lifecycle encoding 已解码；这违反管理面 fail-closed 启动 guard。必须以显式 `policy_ready/lifecycle_valid` milestone 门控，并对非法 lifecycle 保持 RESET/安全故障态。 |

### 4.3 M04 `security_policy_agent`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M04-001` | P1 / Confirmed | `security_policy_agent.sv:L43-L59`；M01 strap tie | top 固定 TEST，导致 debug/JTAG/DFT 默认放行，DEV/LOCKED 负向路径无法在系统级出现。必须来自 POR-latched lifecycle strap/config，并禁止软件在运行期任意改写。 |
| `RTLDEF-M04-002` | P0 / Confirmed | `security_policy_agent.sv:L127-L136` | `compat_pass` 分支先把全部 aperture 置 1，LOCKED close 位于后续 `else if`；compat=true 时 LOCKED 分支不可达。必须令 lifecycle deny 具有最高优先级，并用 assertions 保证 LOCKED aperture=0。 |
| `RTLDEF-M04-003` | P1 / Evidence gap | `security_policy_agent.sv:L2-L4,L62-L103` | auth 仅是 verification injection，不含 RoT/credential/anti-replay。研究型 non-goal 可以保留，但所有 capability/文档必须标为 modeled auth，且 product-like secure debug 声明必须 fail-closed。 |
| `RTLDEF-M04-004` | P1 / Confirmed | `security_policy_agent.sv:L167-L225` | first-fault 在 ACK 之外还会在 4 cycles 后自清，违反 hold-until-ack；跨域/软件延迟可导致安全事件丢失。删除 timer auto-clear，仅允许 captured-source ACK 或 reset policy 清除。 |
| `RTLDEF-M04-005` | P1 / Contract gap | M01 instance；M04 policy outputs | firewall aperture、DFT enable、audit/alert 等多项输出未接到实际 enforcement point，profile/match 又硬绑 true。必须建立 policy-to-consumer connectivity matrix 和 deny-path negative tests。 |
| `RTLDEF-M04-006` | P1 / Contract gap | `security_policy_agent.sv:L43-L59,L94-L141`；`m04_security_policy_agent.json:L13-L21,L30-L40,L70-L77` | async reset 把 `lifecycle_r` 固定为 TEST，随后第一个 `clk_sys` 边沿才采 strap；因此 reset 期间及采样前窗口中 `jtag_bus_grant/sysdbg_access_grant/dft_enable` 均按 TEST 放行，而契约要求 POR 状态由 strap 决定且默认拒绝。必须使用 POR/AON 采样的合法 lifecycle latch，或在 `lifecycle_valid` 前强制所有授权输出为 0。 |
| `RTLDEF-M04-007` | P1 / Potential | `security_policy_agent.sv:L46-L59,L127-L136`；`m04_security_policy_agent.json:L13-L20,L38-L40,L71-L77` | async strap 直接在首个 `clk_sys` 边沿采样，无同步、稳定窗口或 illegal-code sticky alert；`2'b11` 虽使 debug auth deny，却仍可能因 `compat_pass_w` 打开全部 firewall aperture。必须定义 strap 电气/采样时序，验证合法编码，并令 invalid/unknown lifecycle 全路径 fail-closed。 |

### 4.4 M05 `system_csr`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M05-001` | P1 / Confirmed | M01 `completion_pending/counter_snapshot*=0`；`system_csr.sv:L34-L45` | completion、counter snapshot 和关联 IRQ 永远无真实 producer，CSR 可读但不反映系统活动。必须连接 M08/M10/M14/RAS 的明确 owner，并定义原子 snapshot sequence。 |
| `RTLDEF-M05-002` | P0 / Confirmed | `system_csr.sv:L162-L197,L295-L305`；M01 `L1215,L1239` | `snapshot_request` 同时触发 counter snapshot、M01 sticky clear 和 producer ACK，capture/read/clear 语义混叠。必须拆分 `SNAPSHOT_TRIGGER`、`FIRST_FAULT_ACK/CLEAR`，clear 还要带 sequence/epoch guard。 |
| `RTLDEF-M05-003` | P1 / Contract gap | `system_csr.sv:L237-L285` | 映射 page 内的 reserved/unimplemented read 默认返回 `OKAY+0`，掩盖软件 offset/version 错误。若 contract 要 default-deny，应返回 DECERR/SLVERR；若保留 RAZ/WI，必须在 RDL/capability 中逐项声明。 |
| `RTLDEF-M05-004` | P1 / Contract gap | `system_csr.sv:L243-L283` | 当前 handwritten CSR 与 sealed RDL 中更完整的 capability、first-fault write-enable/clear 语义没有 machine-generated equivalence 证明。应由 SystemRDL 生成或执行 field-by-field RTL equivalence/read-write test。 |
| `RTLDEF-M05-005` | P0 / Confirmed | `system_csr.sv:L157-L179`；M01 snapshot/clear wiring | `SNAPSHOT_REQUEST` 不检查任何 `WSTRB`，全零 strobe 或未覆盖目标 byte 的 write 仍产生 pulse并更新完整 sequence；在 top 中该 pulse还会清 first-fault sticky。必须按 byte enable 合并数据，并证明 zero-strobe write 无任何 side effect，尤其不能 clear/ACK fault。 |

### 4.5 M06 `ctrl_ingress_mux`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M06-001` | P0 / Confirmed | `ctrl_ingress_mux.sv:L104-L116` | SYSDBG 只有 `awvalid` 能 claim owner，AR-only debug read 永远无法取得 ownership。owner request 必须由任一合法 channel/context 发起，且明确 read/write fairness。 |
| `RTLDEF-M06-002` | P0 / Confirmed | `ctrl_ingress_mux.sv:L91-L140` | quiescence 只跟踪 AW->B 和 AR->R 两个 bit，不跟踪独立 W、buffered request、side effect、B/R backlog；owner 可能在 W-only 半事务或 response 期间切换。需使用完整五通道 context/transaction scoreboard。 |
| `RTLDEF-M06-003` | P0 / Confirmed | `ctrl_ingress_mux.sv:L109-L116` | SYSDBG valid 暂时撤销即可回到 HIPI；policy grant 撤销还会无视 quiescence强制切 owner。未完成 response 可能送到错误 ingress。owner 只能在全部 context terminal handshake 后切换。 |
| `RTLDEF-M06-004` | P0 / Confirmed | `ctrl_ingress_mux.sv:L145-L204,L207-L227` | downstream payload/valid 在 always_ff 注册，source ready 和 response 却按当前组合 owner 直接转接。source 可在 payload 尚未进入 downstream 的周期被告知 handshake，或 response 按新 owner 返回。统一使用 skid buffers，并锁存 response owner。 |
| `RTLDEF-M06-005` | P1 / Contract gap | `ctrl_ingress_mux.sv:L96-L140` | 单一 owner 同时覆盖 read/write，但 AXI-Lite AW/W 可独立，且没有 admission token、timeout、abort/error completion。必须证明 channel conservation 与 owner immutability，或把每个 ingress 封装成完整 single-outstanding transaction。 |
| `RTLDEF-M06-006` | P1 / Confirmed | M01 omitted ports | M06 的 epoch/first-fault producer 未接，因非法 PA、ownership timeout 等事件无法进入系统 RAS。连接后还必须保证 payload hold-until-ack。 |

### 4.6 M07 `axil_ctrl_fabric_1m2s`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M07-001` | P0 / Confirmed | `axil_ctrl_fabric_1m2s.sv:L163-L183` | AW/W 都 buffered 后立即置 BVALID，只在同周期采样 downstream BVALID，否则返回 OKAY；没有等待下游 terminal response。上游可在实际写失败或尚未执行时收到成功。 |
| `RTLDEF-M07-002` | P0 / Confirmed | `axil_ctrl_fabric_1m2s.sv:L170-L199` | 产生 BVALID 后，downstream AWVALID/WVALID 又由 `!b_valid_r` 门控，可能在获得 AWREADY/WREADY 前就被抑制，造成“已回复但未下发”。必须让各 valid 保持到对应 handshake。 |
| `RTLDEF-M07-003` | P0 / Confirmed | `axil_ctrl_fabric_1m2s.sv:L206-L268` | `ar_pend && !r_valid_r` 期间 ARVALID 持续拉高，若 slave ready 常高，同一读地址可重复接受；没有 `ar_sent`。增加 request-sent state，并仅在 downstream R handshake 后返回/释放。 |
| `RTLDEF-M07-004` | P1 / Potential | `axil_ctrl_fabric_1m2s.sv:L230-L268` | RDATA/RRESP 只在采样到下游 RVALID 时注册，没有协议 checker、timeout 或 response owner token；重复 AR 与 backpressure 组合可产生重复 side effect 或 response ambiguity。需 formal 证明 one request -> one terminal response。 |
| `RTLDEF-M07-005` | P1 / Confirmed | M01 omitted ports；M07 first-fault logic | M07 first-fault/epoch 没有顶层连接；fabric hang/illegal access 不可形成系统可见、可 ACK 的 fault。连接前不得依赖其 RAS 声明。 |

## 5. M08-M10 GPGPU wrapper、CDC 与 AXI memory fabric

### 5.1 M08 `gpgpu_subsystem_wrapper`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M08-001` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L384-L450` | FSM 声明 IDLE/PENDING/ACTIVE/DRAIN/FAULT/RESET_RECOVERY，但 ACTIVE 只在 response 后回 IDLE，没有进入 DRAIN/FAULT 的路径，后三态及 recovery 行为不可达。必须连接 fault/drain/reset events并做 state reachability formal。 |
| `RTLDEF-M08-002` | P0 / Contract gap | M08 ports/M01 wiring | M03 的 `launch_gate` 没有成为 M08 admission gate；doorbell 可与 system lifecycle/recovery 脱钩。M08 应拒绝非 OPERATIONAL、epoch 不稳或 quiesce 中的 launch，并返回明确 error completion。 |
| `RTLDEF-M08-003` | P1 / Potential | `gpgpu_subsystem_wrapper.sv:L291-L355` | 349-bit CSR/doorbell 采用本地 toggle/bundled-data mailbox，缺少统一 CBB contract、sequence/epoch correlation 和 reset skew proof。必须复用已验证 mailbox 并断言 source hold、single capture、ack 后 release。 |
| `RTLDEF-M08-004` | P0 / Contract gap | `gpgpu_subsystem_wrapper.sv:L467-L574` | TL-like adapter 仅支持一个 read/一个 write，强制 AXI `LEN=0/SIZE=128B`，忽略 TL size/burst 语义。若系统只允许 single-beat，必须在 ingress capability 强制；否则实现完整 beat/response handling。 |
| `RTLDEF-M08-005` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L530-L546` | 16-bit TileLink `source` 被截为 8-bit AXI ID，且没有 source-ID scoreboard；高 8 位不同的并发 source 可 alias。必须保持完整 source context或建立 bijective allocation/free table。 |
| `RTLDEF-M08-006` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L650-L710` | generated GPU 的 D-ready 连接到 `tl_d_ready`，wrapper 又 `assign tl_d_ready=1`，形成 duplicate driver；response backpressure 与消费语义不可信。该 net 必须只有 GPU consumer 驱动，adapter据此保持 D payload。 |
| `RTLDEF-M08-007` | P1 / Confirmed | `gpgpu_subsystem_wrapper.sv:L585-L647` | fault 仅在不可达 `L_FAULT` 触发，而且在 ACK 外 4 cycles 自动清除，违反 hold-until-ack。修复状态可达性并删除 timer clear。 |
| `RTLDEF-M08-008` | P0 / Confirmed | M01 `L1291-L1293`；M08 `L278-L281` 与 busy sync | `gpu_busy` 被顶层误用为 wrapper-ready、`!busy` 被误用为 workgroup done；completion 的 `RSP_WG_ID` 又固定返回 0。没有独立 initialized、accepted、active、done、fault 状态，也不能把 completion 关联到已接受的 workgroup。必须建立正交 status signals 和 sequence-tagged completion。 |
| `RTLDEF-M08-009` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L148-L233`；Verilator `w_strb_csr` unused | CSR path 虽锁存 `w_strb_csr`，所有 descriptor/doorbell case 却直接写完整字段；全零或 partial strobe 可修改 launch descriptor并触发 doorbell。必须逐 byte 合并 RW 字段，并保证 doorbell 只在其定义 byte lane 有效且 zero-strobe 无副作用。 |
| `RTLDEF-M08-010` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L509-L583`；Verilator unused `m_axi_bresp/rresp/rlast` | TL adapter 看到任意 B/R valid 就清 pending并生成正常 `AccessAck/AccessAckData`，完全忽略 AXI error response、`RLAST` 和期望 `BID/RID`；decode/ECC/协议错误会被静默升级为成功，stray response也可完成错误事务。必须保存 expected context并把 AXI error 映射为 TL denied/corrupt 语义。 |
| `RTLDEF-M08-011` | P0 / Confirmed | `gpgpu_subsystem_wrapper.sv:L529-L554,L576-L583` | request capture 以 `tl_a_valid` 而非 `tl_a_valid && tl_a_ready` 为准；当另一方向 pending 使 `tl_a_ready=0` 时，仍可内部接受新请求并令 read/write 同时 pending，随后 D response mux以 write pending优先，可能错分 opcode/source。所有状态改变必须只发生在 A-channel handshake，并用统一单项 context或经证明的双向 scoreboard。 |

### 5.2 M09 `gpgpu_mem_cdc_bridge`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M09-001` | P1 / Confirmed | `gpgpu_mem_cdc_bridge.sv:L148-L294` | 五个 depth-32 CBB async FIFO 是合理骨架，但只保证 channel element crossing，不自动保证 AXI transaction/epoch conservation。需要跨 AW/W/B 与 AR/R 的 protocol properties。 |
| `RTLDEF-M09-002` | P0 / Potential | `gpgpu_mem_cdc_bridge.sv:L301-L329` | `epoch_reset` 是 gpgpu-domain level/pulse，若 sys 发出的 pulse 短于目标时钟采样窗即可漏采；不能作为 cross-domain flush command。改为 toggle/req-ack，且两侧确认 FIFO/context idle。 |
| `RTLDEF-M09-003` | P1 / Potential | `gpgpu_mem_cdc_bridge.sv:L331-L340` | 8-bit epoch 直接逐位 2FF 到 mem，increment 时可 torn；消费者可能观察不存在的中间 epoch。应使用 Gray generation 或 bundled stable handshake。 |
| `RTLDEF-M09-004` | P0 / Contract gap | `gpgpu_mem_cdc_bridge.sv:L431-L500` | drain 使用固定 32-cycle window，不基于 FIFO empty、B/R completion 或 outstanding table；mem stall/drain 主要看 AW/AR，忽略 W/B/R。不能证明 epoch boundary 上无旧事务。 |
| `RTLDEF-M09-005` | P1 / Confirmed | M01 omitted ports | gpgpu/mem 双域的 epoch 和 first-fault 共 16 个端口未接；overflow/stall/epoch fault 不能可靠上报。连接后必须分别使用对应 source clock。 |

### 5.3 M10 `axi_mem_fabric_2m1s`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M10-001` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L558-L595,L655-L688,L733-L745,L783-L793` | master ready/grant 没有受现有 `s0_aw/ar_pending_q` 门控；当 pending slot 忙但 owner 已空闲时，新 request 可在 master 侧 handshake，却因 capture guard为 false而丢失。ready 必须等于“本周期能持久接收”。 |
| `RTLDEF-M10-002` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L405-L424,L764-L815` | 只有单个 `s0_aw_src_q` 和 `s0_ar_src_q` 路由 response，不是 24-entry per-ID/per-transaction owner table。多个 outstanding 会覆盖 owner并错投 B/R。 |
| `RTLDEF-M10-003` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L440-L482,L764-L778` | W owner 在 WLAST handshake 即释放，但 B 尚未返回；新 AW 可覆盖 `s0_aw_src_q`，旧 B 被路由给新 master。write context 必须保持到 B terminal handshake。 |
| `RTLDEF-M10-004` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L298-L329,L365-L392` | 双请求同时有效时的 round-robin 条件反向：last=M1 时 `!last_grant_m0` 继续选 M1，M0 可长期 starvation；AR 同类。使用经过证明的 CBB RR arbiter并做 bounded fairness assertion。 |
| `RTLDEF-M10-005` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L245-L251,L284-L300,L352-L367` | ID 只允许 0..23；非法 ID 因 `can_accept=0` 永久 backpressure，根本进不了 DECERR sink。所有不支持请求必须在有界时间被接受并返回 error，不能无限 stall。 |
| `RTLDEF-M10-006` | P0 / Potential | `axi_mem_fabric_2m1s.sv:L331-L405,L599-L730` | DECERR write/read sink 各为单 context，但 upstream ready 未完整受 sink busy 门控；连续非法请求可能 handshake 后丢失。需要 error context queue或严格 backpressure。 |
| `RTLDEF-M10-007` | P0 / Contract gap | legality logic `L210-L251` | shape/address 检查主要看起始地址、SIZE/BURST，不完整验证 burst end、aperture end、4 KiB boundary、wrap length/alignment。必须按每个 beat或安全端点算术验证，并处理 overflow。 |
| `RTLDEF-M10-008` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L331-L344,L627-L638,L749-L761` | W sink/owner以 observed WLAST 结束，不证明与 AWLEN 一致；early/late/missing WLAST 均没有 beat conservation/error termination。需显式 expected-beat counter和 WLAST assertion。 |
| `RTLDEF-M10-009` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L257-L269,L468-L482,L893-L907` | `w_owner_epoch_count_q` 在每个历史 burst 完成后累加且不清零，却被当作当前 W stall timeout；累计 32 个 burst 后，只要有 live owner即可误报 timeout。应使用 per-current-transaction age counter，在 AW grant/W progress/terminal 时正确 reset。 |
| `RTLDEF-M10-010` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L764-L817` | forwarded S0 response 与本地 DECERR response 对同一 master 直接 OR `VALID`，没有 arbitration/queue；两者同周期出现时 payload mux选择 DECERR，但 `s0_bready/s0_rready` 仍可消费 forwarded response，造成真实 B/R 静默丢失。必须用统一 response queue/arbitration并证明每个 terminal response只被消费一次。 |
| `RTLDEF-M10-011` | P0 / Confirmed | `axi_mem_fabric_2m1s.sv:L245-L251,L284-L367,L517-L549` | AW 与 AR 独立基于同一个 `id_slot_used_q` 旧值仲裁；同一 ID 的 AW/AR 可在同周期同时获准，之后任一 B 或末拍 R 都会清共享 bit，即使另一事务仍 live，从而允许第三次提前复用。必须分别追踪 read/write context或在联合 allocator 中原子裁决同 ID 冲突，并按各事务 terminal 生命周期释放。 |

## 6. M11-M13 HIPI 与跨域桥

### 6.1 M11 `hipi_endpoint`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M11-001` | P0 / Confirmed | `hipi_endpoint.sv:L178-L201` | RESET 后进入 `SIDEBAND_ALIVE` 并自环；LINK_PROFILE/TRAINING/U0/COMPAT/READY 全不可达。作为 partial fail-closed 本身是诚实行为，但全系统又要求 U0 才 boot，形成集成 P0。 |
| `RTLDEF-M11-002` | P0 / Confirmed | `hipi_endpoint.sv:L353-L379` | PAIF TX/RX、AXI memory master、AXI-Lite control master全部 tie-off；当前没有 flit packing、credit、replay、bulk/control transport。不能宣称 HIPI 数据或管理平面可用。 |
| `RTLDEF-M11-003` | P1 / Confirmed | `hipi_endpoint.sv:L139-L170` | CRC9 输入固定 0、RX error 固定 0；CRC state 与真实 PAIF payload 无关。CRC counters/first-fault 无法验证链路完整性。 |
| `RTLDEF-M11-004` | P1 / Confirmed | `hipi_endpoint.sv:L213-L237` | ARQ replay/timeout counters仅复位、不递增；replay window、sequence、credit、timeout recovery未实现。相关 threshold/fault code 是 dead capability。 |
| `RTLDEF-M11-005` | P1 / Evidence gap | file header/OI-HIPI blockers | 物理 field layout、lane/rate、training/replay evidence 尚未冻结。必须保持 fail-closed并提供明确 digital partial profile；不可用 provisional 数值做 buffer、bandwidth、package 或 PHY 声明。 |

### 6.2 M12 `hipi_mem_cdc_bridge`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M12-001` | P1 / Contract gap | `hipi_mem_cdc_bridge.sv:L138-L168,L289-L396` | 自定义 `async_gray_fifo` 替代项目 CBB，形成第二套 reset、pointer、constraint 和 formal ownership。应统一到 CBB，或给出独立 CDC signoff/parameter legality。 |
| `RTLDEF-M12-002` | P0 / Confirmed | `hipi_mem_cdc_bridge.sv:L171-L180` | HIPI-domain `fifo_overflow_pulse` 组合了 HIPI push-side AW/W/AR full 与 MEM push-side B/R full，直接跨域重汇聚。可能亚稳、毛刺或错误计数，必须在每个 source domain 本地捕获后通过 mailbox 汇总。 |
| `RTLDEF-M12-003` | P1 / Confirmed | `hipi_mem_cdc_bridge.sv:L102-L132,L175-L191` | `valid && full` 其实是合法 backpressure，不是数据溢出；同一 stalled beat 每周期都会增加计数，128 cycles 后制造假 overflow fault。只有 upstream 违反 ready/valid stability或内部丢数据才应计错。 |
| `RTLDEF-M12-004` | P0 / Confirmed | `hipi_mem_cdc_bridge.sv:L193-L230` | `drain_complete` 在 HIPI domain 直接读取 MEM-domain `aw/w/ar_pop_empty`，没有同步；判断可亚稳或过早。应由 MEM 本地形成 drained 状态再 req/ack 返回。 |
| `RTLDEF-M12-005` | P0 / Contract gap | `hipi_mem_cdc_bridge.sv:L102-L132,L209-L230` | drain request 不阻止新 AW/W/AR ingress，且只看 request FIFO，不看 B/R、W association、downstream outstanding。即使三个 empty 同时为真也不代表 transaction drain。 |
| `RTLDEF-M12-006` | P1 / Confirmed | M01 `drain_request_i=0` | 系统永远不会请求 M12 drain；recovery/epoch transition 无法使用该 FSM。必须连接 M03/M11/M01 recovery coordinator 并加入 timeout/error completion。 |
| `RTLDEF-M12-007` | P0 / Confirmed | M01 first-fault `L961-L1033` | 一个 HIPI-domain first-fault bundle 被同时送入 HIPI/MEM legs，MEM leg使用错误 source clock且 ACK ownership冲突。必须拆分双域 producer，分别持有 valid/payload/ack。 |

### 6.3 M13 `hipi_ctrl_cdc_bridge`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M13-001` | P0 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L281-L299,L431-L445` | HIPI 等待固定 32 cycles即 abort，SYS 侧又有约 48-cycle backup timeout；合法慢速 AXI-Lite/backpressure 可被错误截断，且两侧 timeout 可能竞争。timeout 必须从 contract 派生并以 transaction abort handshake协调。 |
| `RTLDEF-M13-002` | P2 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L310-L320` | 直接引用 `u_req_mbox.src_idle` 的层次内部信号，破坏模块封装、工具可移植性和综合重构。将 `src_idle/busy` 作为正式 output port。 |
| `RTLDEF-M13-003` | P0 / Potential | `hipi_ctrl_cdc_bridge.sv:L387-L435` | one-cycle HIPI abort pulse仅经普通 2FF同步到 SYS；慢/相位不利时可完全漏采，`req_pending`永久残留。改用 toggle/req-ack或异步事件 FIFO。 |
| `RTLDEF-M13-004` | P0 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L472-L505` | B/R 只要 valid 就被捕获，没有严格要求 `req_pending`、方向、sequence、epoch与当前 context一致；stray/late response 可被包装为当前 response。必须校验 type + sequence + epoch并对 mismatch error completion。 |
| `RTLDEF-M13-005` | P1 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L518-L526` | response 携带 epoch/type，但 HIPI 侧仅解包并直接驱动 B/R，未与发起 request correlation；stale response 可被接受。保留 expected context直到 terminal handshake。 |
| `RTLDEF-M13-006` | P0 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L534-L569` | 64-bit `link_status_snapshot_i` 从 HIPI 直接在 SYS 采样，没有 bundled-data handshake；`link_event_o` 是拉伸后的 level而非 one-cycle event，声明的 `evt_prev` 未使用。可能 torn、重复 snapshot 或漏事件。 |
| `RTLDEF-M13-007` | P1 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L571-L599`；M01 `L901-L928` | first-fault 只有 payload，没有 valid/ack；top 以 epoch 非零猜 valid。首次 epoch=0或短 timeout event会丢失，且不能 hold-until-ack。迁移到 canonical producer interface。 |
| `RTLDEF-M13-008` | P0 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L248-L279,L309-L320` | HIPI-side FSM 以 AW/AR/W `VALID` 单独推进，而 READY 还受对向 VALID、FSM state 和 mailbox `src_idle` 门控；双 valid 或 mailbox busy 时即使 `READY=0`，FSM仍会捕获/发出请求，违反 AXI handshake并可丢事务。状态与 payload只能在对应 `VALID && READY` 上改变。 |
| `RTLDEF-M13-009` | P0 / Potential | `hipi_ctrl_cdc_bridge.sv:L477-L515`；Verilator `rsp_ack_sys` unused | SYS 侧 `rsp_valid_sys` 只脉冲一周期，送入 req/ack mailbox 后从不等待 `rsp_ack_sys`；若前一 response 的 toggle ACK尚未返回，下一脉冲可能在 source busy 时消失。必须 hold-until-ack或在 source 放置有深度、可溢出上报的 response queue，并形式化最小响应间隔。 |
| `RTLDEF-M13-010` | P0 / Confirmed | `hipi_ctrl_cdc_bridge.sv:L227-L230,L509-L526` | response mailbox `dst_ack` 和 `rsp_received_hipi` 均使用 `(BREADY \|\| RREADY)`，未按 `rsp_is_read` 选择实际 channel；例如 read response 遇到 `BREADY=1,RREADY=0` 会被 mailbox/FSM消费，但 `RVALID` 尚未握手。必须使用 `(is_read && RREADY) \|\| (!is_read && BREADY)` 并保持 typed response 到真正 terminal handshake。 |

## 7. M14-M15 DRAM controller 与行为模型

> [!note] Server evidence route
> 目标 memory/DRAM 合同见 [Memory/DRAM 架构](../../../../idea/03-memory-and-dram-architecture.md)、[M14 MAS](../../../../mas/M14_dram_stack_controller/MAS.md) 与 [M15 MAS](../../../../mas/M15_dram_stack_blackbox/MAS.md)；本节实现结论绑定 C27 sealed source。

### 7.1 M14 `dram_stack_controller`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M14-001` | P0 / Confirmed | `dram_stack_controller.sv:L843-L901,L1859-L1878` | 接受 AWLEN/ARLEN，但 W 只保留最后一拍，等 WLAST 后只执行一次 TSV write；read 永远只返回一个 beat并令 `RLAST=RVALID`。所有 `LEN>0` 都违反 beat conservation。 |
| `RTLDEF-M14-002` | P0 / Contract gap | ports `L44-L76`；dispatch `L1530-L1710` | AW/AR size、burst、cache、prot 基本未参与 legality/地址推进；没有逐 beat 地址、wrap、4 KiB 或 unsupported-shape error。必须在 admission 明确拒绝并终止，或完整实现。 |
| `RTLDEF-M14-003` | P0 / Confirmed | `dram_stack_controller.sv:L535-L556` | 所谓 ECC 只检查每个 9-bit check slice中的 8 bits，再按 syndrome parity 猜 CE/UE；`ecc_corrected_data`未实际翻转纠错位。它不是 8 x (128+9) SECDED。需要选定 H-matrix、encode/decode/correct、poison和SVA。 |
| `RTLDEF-M14-004` | P0 / Confirmed | `dram_stack_controller.sv:L1414-L1484` | 30-bit DPA canonicality只检查 `addr[47:30]`，忽略 `addr[63:48]`；并且 same-cycle capture使用旧 `aw_id_q/ar_id_q` 而非当前 AXI ID，fault requester可能错位。应检查全部 `[63:30]`并直接捕获当前 handshake ID。 |
| `RTLDEF-M14-005` | P0 / Confirmed | `dram_stack_controller.sv:L1436-L1449` | hang counter在 READY idle、无任何 transaction时仍持续计数，4096 cycles后触发 controller hang。progress watchdog必须仅在存在应完成的 outstanding context时运行，并在真实 forward progress上重置。 |
| `RTLDEF-M14-006` | P0 / Confirmed | `dram_stack_controller.sv:L1558-L1683,L1823-L1829,L1850-L1862` | DEGRADED仍接受 AW/AR/W，但 demand dispatch只允许 ST_READY，已接受事务会停留、age并最终误 fault。要么 DEGRADED backpressure所有新请求并drain旧请求，要么允许受限dispatch。 |
| `RTLDEF-M14-007` | P0 / Confirmed | `dram_stack_controller.sv:L108-L109,L433,L1388-L1403` | `tsv_status_valid/status` 从未消费，`uninit_read_q[]`只有 reset赋值、无 set path；M15 uninitialized read 的 FAILED status不会形成host-visible error，可能返回 OKAY+0。必须关联 tag/status到原 transaction并返回 SLVERR/poison。 |
| `RTLDEF-M14-008` | P0 / Potential | dispatch/latency allocation `L1530-L1710`；write self-completion `L677-L718` | write commit countdown在 command被排入/发出时启动，不以 M15 `cmd_valid&&cmd_ready` acceptance或真实commit ack为锚；backpressure下可能在TSV未接受前返回 B。增加 accepted token和明确 write completion。 |
| `RTLDEF-M14-009` | P1 / Contract gap | M14/M15 write path | partial write没有 controller-owned RMW+ECC流程；M15直接按 mask改 sparse line并覆盖整条 check。未写 bytes与新 check可能不一致。必须在 M14 做 read-modify-encode-write，或收窄 capability。 |
| `RTLDEF-M14-010` | P1 / Confirmed | M14 ports `L114-L146`；M01 omission | legacy `temp_warn/temp_crit` 影响 FSM，但 canonical thermal/power first-fault inputs未接；thermal alert可能降级状态却没有统一 fault envelope，power emergency永远不可见。统一 sensor owner、CDC、policy和RAS上报。 |
| `RTLDEF-M14-011` | P0 / Confirmed | `dram_stack_controller.sv:L629-L651,L1529-L1709`；`m14_dram_stack_controller.json:L149-L165` | scheduler 固定为 refresh -> write -> read -> scrub；`QUEUE_AGE_THRESH`、`sched_dir_q`、`drain_ctr_q` 不参与选择。持续可调度 write 可使早已入队的 read 永久饥饿，违反 age-limit override 与 bounded read/write batching。必须实现 age/row-hit/direction policy并用 bounded-liveness assertion证明两类 demand均前进。 |
| `RTLDEF-M14-012` | P1 / Confirmed | `dram_stack_controller.sv:L1372-L1400,L1481-L1497`；Verilator `WIDTHTRUNC` | 两个 legacy first-fault concat 实际为 129 bit写入128-bit snapshot；canonicality syndrome把18-bit violation mask与16-bit pad拼成34 bit写入32 bit，controller-state syndrome也为33->32。静默截断使文档位域、地址/综合症和诊断解析错位；必须用 typed struct/显式 width并做 pack/unpack round-trip test。 |
| `RTLDEF-M14-013` | P1 / Potential | `dram_stack_controller.sv:L1462-L1491,L1673-L1706` | ECC first-fault 直接以 `lat_slot_q[tsv_rtag]` 索引 host `txn_addr_q/txn_id_q`，未检查对应 `lat_valid_q`、tag一致或 `lat_auto_q`；autonomous scrub response明确使用 `lat_auto_q=1` 和零 slot。scrub ECC 或 stale tag可被错误归因给任意 host事务。必须从 completion context携带 `{auto,slot,id,addr,epoch}` 并对 invalid/stale response fail-closed。 |

### 7.2 M15 `dram_stack_blackbox`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M15-001` | P1 / Contract gap | `dram_stack_blackbox.sv:L39,L124-L137` | sparse depth 256 最多保存 256 x 128 B = 32 KiB payload，不代表 1 GiB capacity。作为仿真模型可以稀疏，但必须用 associative backing store/明确 eviction-error，不能将 depth 当真实容量。 |
| `RTLDEF-M15-002` | P0 / Confirmed | `dram_stack_blackbox.sv:L377-L415` | sparse store 满时找不到 free entry，写数据不发生，但仍无条件安排 write-commit latency；M14随后可返回成功 B，形成静默数据丢失。必须返回显式 resource/error status并阻止成功 completion。 |
| `RTLDEF-M15-003` | P0 / Potential | `dram_stack_blackbox.sv:L392-L405` | 对新 entry 的 partial write只更新 mask bytes，其他 data bits未初始化；check却整条覆盖为新 `wcheck`。后续 read可包含 X/旧未知并产生无意义ECC。新line必须先零化/读取旧值或拒绝partial。 |
| `RTLDEF-M15-004` | P1 / Contract gap | `dram_stack_blackbox.sv:L377-L415` | store在 command acceptance 当周期立即被修改，write commit只是延迟返回标记；reset/fault/abort期间不可回滚，时序语义与“commit latency”不一致。行为模型应在commit点原子更新或明确posted-write语义。 |
| `RTLDEF-M15-005` | P0 / Confirmed | `dram_stack_blackbox.sv:L558-L595`；M14不消费status | 未初始化read返回全0和 `STATUS_FAILED`，但仍assert `rvalid`；M14忽略status并可能按成功数据向host返回。必须传播显式 SLVERR/poison且保持tag correlation。 |
| `RTLDEF-M15-006` | P1 / Confirmed | `dram_stack_blackbox.sv:L121,L166-L187,L264-L273,L484-L487,L580-L608`；`m15_dram_stack_blackbox.json:L75-L80` | `fault_inject` 仅reset为0且无任何 set path，`thermal_inject_ctr_q` 也只reset/递减而从未装载，故 contract 所列 single/double-bit、stuck-at 与 thermal injection 在当前模型全部不可达。必须提供显式、受控且可审计的 injection API，并验证 selector、持续时间、清除和计数语义。 |
| `RTLDEF-M15-007` | P1 / Confirmed | `dram_stack_blackbox.sv:L427-L430`；Verilator `WIDTHTRUNC` | `OP_ACTIVATE` 先把 10-bit `cmd_row` 写入 1-bit `row_open_q`，同一 always block下一句又覆盖为1，却从不更新 `open_row_q`；后续 row-hit比较仍使用旧 row identity。必须写 `open_row_q <= cmd_row` 与 `row_open_q <= 1`，并覆盖 ACTIVATE/PRECHARGE/row-hit/miss 序列。 |
| `RTLDEF-M15-008` | P0 / Confirmed | `dram_stack_blackbox.sv:L352-L355,L417-L425,L613-L618`；`m14_dram_stack_controller.json:L149-L165` | `cmd_ready` 以及 acceptance block对所有 opcode都要求 `lat_free_valid`，但 `OP_REFRESH` 根本不分配 latency slot；当 read/write/scrub占满 pipe 时，mandatory refresh无法被接受，demand可反向阻断 refresh并触发 overdue failure。应按 opcode计算资源条件，使 refresh独立于无关 completion slot。 |
| `RTLDEF-M15-009` | P1 / Contract gap | `dram_stack_blackbox.sv:L225-L248`；`m15_dram_stack_blackbox.json:L89-L102` | 没有任何 transition 进入 `BS_QUIESCED`，即使外部强制进入，该状态也无条件下一周期回 READY而不等待 resume command；quiesce/drain lifecycle 因而不可建模。必须定义进入请求、完成条件、resume handshake和 command admission policy，并做 reachability/hold property。 |

## 8. M16-M18 JTAG、DFT 与 multidie test

### 8.1 M16 `jtag_tap_debug_gateway`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M16-001` | P1 / Evidence gap | `jtag_tap_debug_gateway.sv:L26-L42` | IR width/opcode/IDCODE 为TBD/default zero；没有 BSDL、边界单元或生产ID证据。16-state TAP结构不等于 IEEE 1149.1 compliance。 |
| `RTLDEF-M16-002` | P1 / Confirmed | `jtag_tap_debug_gateway.sv:L200-L282,L754-L779` | Update-IR时 `ir_update_q` 与permission在NBA前仍是旧指令，illegal-IR判定可能针对旧值，capture却记录新shift值；安全审计与effective opcode不同步。应以 `ir_shift_q` 作为 update candidate原子检查/提交。 |
| `RTLDEF-M16-003` | P0 / Potential | `jtag_tap_debug_gateway.sv:L481-L496` | request valid只在一个 Update-DR周期组合assert；若async FIFO `w_ready=0`，TCK离开UDR后valid消失且没有retry/error。必须锁存 pending request直到ready或产生可见busy/error。 |
| `RTLDEF-M16-004` | P0 / Potential | `jtag_tap_debug_gateway.sv:L628-L720` | SYS侧 response FIFO `w_valid`为one-cycle pulse，没有在`w_ready=0`时保持；FIFO满可丢response，TCK永久outstanding。采用standard ready/valid holding register。 |
| `RTLDEF-M16-005` | P1 / Confirmed | `jtag_tap_debug_gateway.sv:L503-L512,L576-L720` | response带 seq/epoch，但TCK只取data/resp，不校验返回seq/epoch与outstanding context；reset后的stale response可能被误接收。必须比较并对mismatch产生fault。 |
| `RTLDEF-M16-006` | P1 / Potential | illegal-IR event sync `L754-L869` | toggle事件不能无损承载两个快于SYS采样的TCK事件；多位 offending IR/epoch依赖“长时间稳定”而非req/ack mailbox。改用event FIFO/mailbox并定义overflow。 |
| `RTLDEF-M16-007` | P1 / Confirmed | M01 instance `L2133-L2171` | ingress owner informational output未接，epoch/epoch-stable/first-fault 9个canonical ports遗漏；TRST固定高。debug ownership、stale-epoch fault和reset evidence未闭合。 |

### 8.2 M17 `dft_scan_mbist_controller`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M17-001` | P1 / Evidence gap | `dft_scan_mbist_controller.sv:L31-L43` | scan/MBIST/fail widths全为1且 `DFT_PROFILE_EVIDENCE_VALID=0`。它只保证compile，不是scan chain或MBIST instance inventory。 |
| `RTLDEF-M17-002` | P1 / Confirmed | top `gpgpu_chiplet_top.sv:L2199-L2201`；M17 `L225-L233` | top注释称 `3'b001` 是 MISSION，M17实际解释为 JTAG_BOUNDARY；POR后会尝试进入测试态并assert functional clamp。修正编码并以typedef/共享package消除注释漂移。 |
| `RTLDEF-M17-003` | P1 / Confirmed | `dft_scan_mbist_controller.sv:L197-L210` | 注释称test entry/exit均递增epoch，RTL只检测active falling edge，在exit递增一次。必须冻结语义并为entry/exit分别产生generation或event。 |
| `RTLDEF-M17-004` | P1 / Confirmed | `dft_scan_mbist_controller.sv:L172-L193` | `test_fault_sticky`只在illegal encoding置位，注释所称guard breach并未置位；lifecycle/quiesce失效只退回MISSION，诊断丢失。应记录guard failure cause并进入安全恢复。 |
| `RTLDEF-M17-005` | P1 / Contract gap | `dft_scan_mbist_controller.sv:L332-L349` | 四域OCC capture pulse由`clk_sys`同一always_ff生成，未经过各目标clock controller/OCC/CDC；不能作为at-speed capture。需要每域真实OCC、glitch-free gating和post-insertion时序证据。 |
| `RTLDEF-M17-006` | P1 / Confirmed | `dft_scan_mbist_controller.sv:L353-L367` | `mbist_start`在MEMORY_TEST期间保持level直到all done，不是每实例accepted launch pulse/handshake；done/fail又来自不同scan/MBIST domain却无CDC。需要per-instance controller和result capture。 |
| `RTLDEF-M17-007` | P1 / Confirmed | top `L2177-L2211`；M01 omissions | scan out、MBIST start/diagnosis、OCC outputs无consumer；done/fail绑0；13个canonical ports含first-fault未接。当前无法执行或判定任何真实scan/MBIST。 |

### 8.3 M18 `multidie_stack_test_wrapper`

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-M18-001` | P1 / Evidence gap | `multidie_stack_test_wrapper.sv:L27-L40` | FPP、wrapper bypass/select widths均为1，evidence sentinel=0；不能代表6-die wrapper/FPP topology。 |
| `RTLDEF-M18-002` | P1 / Confirmed | `multidie_stack_test_wrapper.sv:L145-L170` | topology只比较 `assembly_topology_id[2:0]` 与present bitmap popcount；不同die身份/顺序/repair拓扑只要数量相同就通过。必须使用assembly manifest/chain descriptor。 |
| `RTLDEF-M18-003` | P1 / Confirmed | `multidie_stack_test_wrapper.sv:L178-L240` | 没有任何状态转入 `SS_FPP_ACCESS`，该能力不可达；SERIAL直接跳TSV loopback。需由selected instruction/profile明确选择serial/FPP path。 |
| `RTLDEF-M18-004` | P0 / Confirmed | `multidie_stack_test_wrapper.sv:L195-L239,L367-L373` | `tsv_loopback_result`、`tsv_stuck_at_detected`、`fpp_rx`只异或到unused diagnostic，不参与state/verdict；只要instrument bits推进就能进入DONE，可能伪PASS。所有test result必须控制DONE/ERROR并留下diagnosis。 |
| `RTLDEF-M18-005` | P1 / Confirmed | `multidie_stack_test_wrapper.sv:L338-L365` | evidence=0时FPP输出固定0；result TDR只是本地shift register，stack final TDO在top未接回TAP。不存在可观测的FPP/stack result transport。 |
| `RTLDEF-M18-006` | P1 / Confirmed | top `L2218-L2249`；M01 omissions | loopback enables、wrapper controls、FPP TX/clock和instrument terminus均未接；13个diagnostic/first-fault ports遗漏。当前M18仅是不可验收的control skeleton。 |

## 9. CBB 与 Ventus 集成缺陷

### 9.1 CBB library

> [!note] Server evidence route
> 目标 clock/reset/CDC 合同见 [Clock/Reset/Physical](../../../../idea/05-clock-reset-power-and-physical-closure.md)，复用 primitive 入口见 [CBB README](../../../../cbb/README.md)；本节实现结论绑定 C27 sealed source。

| ID | Severity / 状态 | 源码证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-CBB-001` | P1 / Confirmed | `src/cbb/rtl/gpgpu_chiplets_cbb.sv:L343-L386` | `alloc_id_i < IdWidth'(MaxOutstanding)` 在 `MaxOutstanding`为2的幂且等于ID空间上界时截断为0，例如8转成3-bit `0`，所有ID均判非法。比较常量必须扩到`IdWidth+1`或使用integer-safe arithmetic。 |
| `RTLDEF-CBB-002` | P1 / Contract gap | M09/M12/M13/M16/M01 usage | CBB虽有10个modules，实际crossing仍混用M12私有FIFO、M13私有mailbox、M01跨文件引用M13 helper。编译顺序、constraint pattern、waiver和formal ownership不统一。 |
| `RTLDEF-CBB-003` | P1 / Potential | `cbb_pulse_toggle_sync`、`cbb_async_fifo_gray` | pulse toggle无法承载两个快于destination采样的事件；async FIFO independent reset没有system-level epoch/flush handshake。primitive需要usage precondition、reset contract和SVA，不能只靠结构模板。 |
| `RTLDEF-CBB-004` | P2 / Evidence gap | CBB file and reports | 除parameter `initial assert`外，缺少独立unit formal、CDC constraints、mutation tests和版本化API。CBB被用于first-fault/AXI关键路径前应建立复用级qualification。 |

### 9.2 Ventus generated RTL 与生成复现

| ID | Severity / 状态 | 证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-VGPU-001` | P1 / Confirmed | server `parameters.scala` git status/hash；candidate manifest | 权威 `parameters.scala` 在server worktree为modified，SHA-256 `7e1f31...36379`，但未被candidate封存；candidate也未封存resolved `parameters.json`、generator tool/version/command。285个generated SV存在，但bit-exact regeneration不可证明。 |
| `RTLDEF-VGPU-002` | P2 / Evidence gap | Verilator warnings | generated tree贡献大量`PINCONNECTEMPTY/UNUSEDSIGNAL`，但没有generator-owned warning baseline、分类waiver和版本对比。不能简单清零，也不能全部忽略；需把generated/canonical warning ownership分开。 |
| `RTLDEF-VGPU-003` | P0 / Evidence gap | M08 boundary；verification state | 285个modules全层级可达只能证明结构展开；没有candidate-bound Ventus kernel/workgroup、cache/memory、completion或numeric workload结果。必须以server parameters生成的RTL运行Verilator+C++ P0 functional workload。 |

## 10. Verification 与质量证据缺陷

### 10.1 静态 warning inventory

2026-07-23 独立 Verilator 5.050 以 `gpgpu_chiplet_top` 为 top，直接读取 C27 static artifact 内的 sealed 304-file candidate-local 清单，在 69.51 秒内完成 317-module lint/elaboration，exit 0。filelist SHA-256 为 `1d9be7e5490a21684f5dfcea6c2592371158d92f352ba9770c5a175d483dc747`，因此该次运行可直接绑定 `RTL-C-0027`。完整命令为：

```bash
/home/s8/.local/bin/verilator \
  --lint-only --sv --top-module gpgpu_chiplet_top \
  -Wall -Wno-fatal --error-limit 0 \
  -f /home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0027/src/lint_full_304.f
```

stdout SHA-256 为 `28105142b5633a4c5177c9da6d49b6a8e921361125740c0d58cd2830dc2bc1a9`，stderr SHA-256 为 `891d08686164935e36d5a53faea982a8d0eb9eb4bd82fc26a5866f0dc70be9e6`，warning 共 3,881 条、error 0：

| Class | 数量 | 处理结论 |
|---|---:|---|
| `PINCONNECTEMPTY` | 2,949 | 主要是generated Ventus空输出；需generator baseline，不等于2,949个功能bug |
| `UNUSEDSIGNAL` | 643 | generated/canonical混合；canonical逐项解释 |
| `PINMISSING` | 103 | 与M01 named-port audit完全一致，属于直接集成缺陷 |
| `UNDRIVEN` | 64 | C27 删除 M01 的 `valid+5 fields` 六个 SEC undriven reconstruction nets 后下降 6；其余关键网络仍须清零或合法 tie-off |
| `UNUSEDPARAM` | 47 | 区分specialization与失效contract |
| `WIDTHEXPAND` | 41 | 检查ID/counter/parameter arithmetic |
| `TIMESCALEMOD` | 10 | 当前 candidate-local compile order 下仍存在 timebase 不一致；数量不可脱离 filelist order 与 tool command比较 |
| `WIDTHTRUNC` | 6 | 已包含CBB/ID等高风险边界 |
| `VARHIDDEN` | 5 | 避免review/formal误读 |
| `SYNCASYNCNET` | 5 | reset/RDC结构问题，不接受普通lint waiver |
| `UNSIGNED` | 3 | 检查比较/算术符号 |
| `DECLFILENAME` | 3 | helper module ownership/编译单元问题 |
| `CMPCONST` | 2 | 检查不可达条件/参数截断 |

### 10.2 证据 finding

| ID | Severity / 状态 | 证据 | 缺陷、影响与关闭条件 |
|---|---|---|---|
| `RTLDEF-VER-001` | P0 / Confirmed | `verification_flow_state.json` revision 10；C27 ready-for-verification | canonical full verification state 仍绑定 C24 / `FAILED_TECHNICAL`：formal/coverage/release 未运行。C27 只有 RTL-stage static/WP-SYS evidence 和新的 handoff，尚未发生“clean re-run, no freshness inheritance”。因此不存在可用于 C27 system functional acceptance 的 full-flow 通过结果。 |
| `RTLDEF-VER-002` | P1 / Confirmed | semantic gate C1-C23 | 23项检查主要解析YAML/RDL/文本source rows，却把“port在contract中存在”当成“sealed top已连接”，因而与103个PINMISSING冲突。gate必须直接解析candidate elaborated hierarchy/netlist。 |
| `RTLDEF-VER-003` | P1 / Confirmed | C27 `rtl_artifact.json`；official Slang job；independent Verilator lint | artifact 声明 `lint_clean=true`，但 official 304-file Slang raw job 有20个 waived errors，独立 Verilator 有3,881 warnings。现有 artifact 没有按 tool/class 区分 clean、waived-clean、warning-baseline 与 compile-only。需绑定命令、版本、filelist、native-log hash、threshold 和 waiver policy，禁止单一布尔值覆盖不同证据等级。 |
| `RTLDEF-VER-004` | P1 / Confirmed | 本目录 `evidence/`；本轮 lint digests | 本轮 C27 candidate-local 304-file lint 原始结果已随本审计归档到 `evidence/`，但它不是 RTL flow 生成的 immutable candidate artifact。正式关闭仍要求 flow 内封存 command/result/native logs/filelist digest，不能用审计归档替代 candidate evidence。 |
| `RTLDEF-VER-005` | P0 / Confirmed | C27 WP-SYS stdout lines 11-26；mutation report | 多个名为 E2E 的 check 实际为 vacuous/shallow pass：kernel launch 仅看到 `gpu_stub_state=0`，completion 只看到常量 `io_host_rsp=0`，`EPOCH_ADVANCED` 在 `before==after==0x0002` 时通过，first-fault 在 `L3_live=0/L4_cap=0/multi_prod=0` 时通过，`m_ff1` 因无 SEC competing stimulus 逃逸。该 test package 不能证明 host control、真实 launch、AXI backpressure、DRAM persistence 或 live first-fault；必须为每个场景定义非空 antecedent、事务 conservation 和 positive-control mutation。 |
| `RTLDEF-VER-006` | P0 / Evidence gap | no formal results | 无AXI4/AXI4-Lite protocol properties、request/response conservation、arbiter fairness、first-fault onehot ACK、mailbox stability、FSM reachability证明。 |
| `RTLDEF-VER-007` | P0 / Evidence gap | no CDC/RDC results | 19条architecture crossing未形成candidate-bound CDC inventory/constraints/report；reset removal、epoch distribution、M12/M13 mixed-domain问题未signoff。 |
| `RTLDEF-VER-008` | P1 / Evidence gap | C27 ready-for-synth absent；no full coverage/physical/DFT results | 无 candidate-bound functional/code/assertion coverage、STA/PPA、DFT insertion/ATPG/MBIST、BSDL/IEEE1838、supplier DRAM/TSV证据；`ready-for-synth` 明确不存在。不得声明性能、时序、功耗、coverage或standard compliance。 |
| `RTLDEF-VER-009` | P1 / Confirmed | `RTL-C-0027-LINT-304.result.json`；stdout；`rtl_static_report.json` | raw job 同时记录 `runner_status=pass`、`rc=5`、`expect_rc=0`、`declared_typed_status=unknown`，stdout 为 `Build failed: 20 errors`；stage report 随后以 prose 将20项设为 waived/status=pass。当前无独立 waiver ID、owner、expiry、scope 或 approval artifact。必须把 runner execution、tool verdict、waiver decision 和 stage verdict拆成 typed fields，并让 `expect_rc` mismatch 不能自动呈现 pass。 |
| `RTLDEF-VER-010` | P1 / Confirmed | RTL journal seq 186-188；`rtl_flow_state.json`；C27 WP-SYS stdout line 1；C27 reports/handoff | Durable journal events and current integration/static/review/release reports, artifact and handoff consistently prove that C27 was promoted. The defect is narrower but still real: the mutable flow-state mirror retains active=C13-pending and stage bindings to C26/C12, while the C27 raw simulation header labels candidate/verif_candidate as C24. These stale labels break evidence self-description but do not invalidate the durable promotion. Promotion must atomically update all mirror candidate IDs/digests/run tags, and gates must reject inconsistent snapshots or raw headers. |

### 10.3 当前 verification 终止点

C24 full flow 的 revision 10 / events 20-24 是历史失败证据，已正确路由到 RTL repair；不能继承为 C27 结果。C27 当前可复核进展为：

- manifest 304/304 与 canonical bytes 一致，C27 被 accepted；
- RTL-stage static/review/release grade 为 `compile-elaborated`，WP-SYS `errors=0`；
- predecessor C26 的 `FF_ARB_SEC_PRIORITY x924` 可复现，C27 已关闭；
- mutation 5/6 caught，`m_ff1` 因 `multi_prod=0` 逃逸并被 handoff 明确列为 verification-owned gap；
- handoff 要求 clean C27 re-run / no freshness inheritance，且 `ready-for-synth` 未生成；
- full `verification_flow_state.json` 尚未切换到 C27，formal/coverage/release 仍无 C27 结果。

因此 C27 当前不应直接进入 acceptance-oriented full verification。下一步先修 evidence ledger、非判别性 tests，并按第11节依赖顺序关闭或裁定 active P0 work packages；每个修复 candidate 可运行 candidate-bound targeted regression。只有 boot/top connectivity、control、memory/DRAM 和 RAS/CDC 的 mandatory P0 closure 达到第12节门槛后，才以最终 successor digest 启动完整 Verilator+C++、formal、coverage、CDC/RDC 与 release flow。不得把 RTL-stage smoke 等同 verification signoff，也不得在已知 P0 尚存时用一次 full-flow BLOCKED 代替修复。

## 11. 缺陷依赖与修复顺序

### 11.1 依赖原则

1. **先关闭 functional boot，再修业务路径。** C27 已解除 reset 环依赖，但 activity FSM 仍未到可信 milestone；仅有 reset deassert 的 system test 没有 release 价值。
2. **先修top connectivity，再评价child功能。** child端口未接时，module-local test不能证明system behavior。
3. **先修protocol correctness，再做性能。** burst/ownership/error completion错误未关闭前，throughput/PPA优化会固化错误架构。
4. **CDC与RAS必须伴随功能修复。** 不能先用裸pulse/2FF“跑通”，再把CDC当末期waiver工作。
5. **evidence-pending能力必须truthful fail-closed。** HIPI PHY、supplier DRAM、DFT/FPP未知时，不猜参数、不制造伪PASS。

### 11.2 建议工作包

| 顺序 | 工作包 | 范围 | 最小产物 |
|---:|---|---|---|
| 0 | `WP-RTL-EVIDENCE-FREEZE` | 封存parameters/generator/tool/command、candidate filelist、warning/waiver baseline并修复candidate ledger | reproducibility manifest + atomic candidate binding + typed result/waiver records |
| 1 | `WP-RTL-BOOT` | M02/M03 reset、epoch contract、HIPI/compat/DRAM milestone、M04 policy-ready、M08 readiness | 无force trace到OPERATIONAL或truthful PARTIAL_READY；GPGPU reset仅在memory ready后释放；epoch policy全栈一致 |
| 2 | `WP-RTL-M01-CONNECTIVITY` | 103 ports、tie-off rationale、external host/HIPI interface | MAS->top generated map；0 unintended omissions |
| 3 | `WP-RTL-AXIL` | M06/M07/M05/M08 CSR、M13 typed response | AXI4-Lite checker；WSTRB no-op/partial-write、W-before-AW、backpressure、typed B/R ACK、DECERR tests |
| 4 | `WP-RTL-AXI-MEM` | M08/M09/M10/M14 | TL handshake/error mapping、per-ID context、same-ID AW/AR exclusion、response arbitration、beat conservation、fairness、error sinks、drain |
| 5 | `WP-RTL-DRAM-MODEL` | M14 ECC/RMW/status/scheduler，M15 row/refresh/quiesce/persistence/error | SECDED unit proof；bounded R/W progress；full-latency-pipe refresh；ACTIVATE/PRECHARGE；sparse-full/uninit/partial-write deterministic tests |
| 6 | `WP-RTL-RAS-CDC` | seven-leg first-fault、epoch、reset、M12/M13/M16 CDC | CDC/RDC clean + request/response mailbox formal + autonomous/host fault-context conservation assertions |
| 7 | `WP-RTL-HIPI-PARTIAL` | M11 truthful digital partial profile | capability CSR、U0/bypass contract、fail-closed negative tests |
| 8 | `WP-RTL-SEC-DFT` | M04 lifecycle、M16 TAP、M17/M18 evidence ports | lifecycle negatives、TAP tests、post-insertion evidence manifest |
| 9 | `WP-RTL-SYSTEM-VERIF` | Verilator+C++ dynamic/formal/coverage；positive-control mutation | candidate-bound、non-vacuous regression/coverage/release report |

### 11.3 建议依赖图

```mermaid
flowchart LR
  E["Evidence freeze"] --> B["Boot/reset closure"]
  E --> T["M01 connectivity"]
  B --> C["AXI-Lite control"]
  T --> C
  B --> D["AXI memory path"]
  T --> D
  D --> M["DRAM/ECC model"]
  T --> R["RAS + CDC/RDC"]
  C --> R
  D --> R
  B --> H["HIPI partial profile"]
  T --> S["Security/JTAG/DFT"]
  C --> V["System verification"]
  M --> V
  R --> V
  H --> V
  S --> V
```

## 12. C27 后继 RTL baseline 的验收门槛

### 12.1 Build 与复现

- candidate同时封存canonical RTL、generated RTL、`parameters.scala`、resolved parameter manifest、generator commit/tool/version/command；
- clean workspace从封存输入生成相同285-file digest；
- full-top Verilator与secondary Xcelium compile均绑定candidate digest；
- warning baseline按generated/canonical/tool分类，`PINMISSING=0`、关键`UNDRIVEN=0`、`SYNCASYNCNET=0`；
- `runner_status`、tool exit、typed verdict、waiver verdict分字段记录；任何 `expect_rc` mismatch 必须先失败，再由带ID/owner/scope/expiry的审批记录显式处置。

### 12.2 Cold boot 与 recovery

- POR后无人工force，在有界cycles到达定义明确的system milestone；
- 每根reset满足async assert/sync deassert，释放顺序无环；
- HIPI sideband/training、compatibility、DRAM init和wrapper initialized-ready分别形成可观察 milestone，`rst_gpgpu_n` 只在 memory ready 后释放；
- lifecycle strap合法并完成POR采样前，debug/JTAG/DFT与firewall aperture全部保持deny；
- PLL absent/never-lock、clock stop、partial-domain reset均有可重复fault/recovery结果；
- epoch owner/event/wrap/valid policy在 structured MAS、M02 detailed MAS/FSM、RTL和test中完全一致；若保留 cold-POR-only system epoch，则 warm/fault reset 必须由独立 bridge-local generation/drain protocol隔离 stale transaction；
- test 名称和 predicate 一致，禁止 `before==after` 通过 `EPOCH_ADVANCED`；
- recovery req/ack/sequence、drain、scoped reset和terminal fail均有trace。

### 12.3 AXI4-Lite

- AW/W任意顺序、AR-only、B/R backpressure、owner切换和policy revoke均通过；
- source handshake必然对应一个且仅一个terminal response；
- unsupported/unmapped request在有界时间DECERR/SLVERR；
- owner在terminal handshake前不变，response不跨owner；
- M05/M08 CSR与SystemRDL/capability逐字段一致；全零WSTRB无副作用，partial WSTRB只修改选中bytes；
- M13只在对应`VALID&&READY`时接收请求，typed B/R response必须在实际channel READY后才ACK mailbox。

### 12.4 AXI4 memory 与 DRAM

- 每个AW有`LEN+1`个W beat且最后一拍WLAST，每个AR有`LEN+1`个R beat且仅末拍RLAST；
- per-ID/source ordering、多个outstanding和两个masters并发通过；
- 同一ID的AW/AR同周期竞争被原子裁决，任一terminal response都不会提前释放仍live的同ID context；
- invalid ID、decode miss、4KiB crossing、unsupported burst/size均有正确终止；
- forwarded与本地error response同周期出现时均不丢失、不混合payload；TL side准确传播AXI error/last/ID语义；
- fairness有界，timeout只度量当前live context；
- M14 command acceptance、write commit、B/R response和M15 status/tag严格关联；
- M14读写调度满足age-limit和bounded direction batching；M15在latency pipe满时仍能接受mandatory refresh；
- SECDED CE correction、UE poison/error、72-bit check端到端、partial-write RMW、uninitialized/full-store错误均通过；
- ACTIVATE/PRECHARGE open-row状态、QUIESCED进入/保持/resume以及受控fault/thermal injection均可达且可检查。

### 12.5 CDC/RDC 与 first-fault

- 19条crossing逐条绑定source/destination clock、primitive、reset、constraint、waiver owner；
- multi-bit epoch/status/payload只经coherent mailbox/Gray-safe protocol；
- pulse crossing使用toggle/handshake且定义最大event rate/overflow；
- first-fault满足first-event-wins、payload stable、captured-source-only ACK、stale-source-only drop；
- clear必须授权且带epoch/sequence/drain/all-leg-idle guard；
- simultaneous fault、winner变化、source reset、destination reset和back-to-back事件有formal/dynamic覆盖。

### 12.6 HIPI、Security、JTAG/DFT

- M11 capability准确标示implemented/blocked字段，partial profile可验证且不伪装PHY/READY；
- lifecycle三态和mismatch默认deny，LOCKED aperture/debug不可绕过；
- M16 opcode/IDCODE/BSDL/边界寄存器由证据冻结，request/response CDC不丢；
- M17/M18只有在scan/MBIST/FPP/topology evidence封存后才将width/sentinel升级；
- test verdict必须由真实result输入产生，伪DONE路径被assertion禁止。

### 12.7 Verification backend

主动态后端保持 **Verilator + C++**，secondary backend为Xcelium，并配合formal与CDC/RDC工具。不得新增或恢复cocotb目录、依赖或结果作为验收替代。

- full flow state、stage reports、raw log header和artifact必须同时绑定同一candidate ID、digest与run tag；
- 每个 E2E check 必须有非空 antecedent、至少一个真实 accepted transaction 和可观察 terminal effect；
- SEC-priority 必须在 `multi_prod>0` 下命中，first-fault 必须产生至少一个 live capture，`m_ff1` 类 mutation 必须被抓获；
- verification release 前 formal/coverage/CDC-RDC debt不得由 dynamic smoke 代偿，`ready-for-synth` 只能在完整 gate 通过后生成。

## 13. 建议 assertion / test inventory

| 类别 | 必需性质或场景 |
|---|---|
| Reset | POR eventually releases must-run SYS；no circular wait；reset deassert only on local clock edge |
| Epoch | single reconciled owner/event policy；cold-POR system epoch与bridge-local warm/fault generation职责分离；payload stable；stale only ACKs stale source |
| AXI-Lite | AW/W independent；VALID stable until READY；zero/partial WSTRB；one request-one response；typed B/R mailbox ACK；owner stable |
| AXI4 | ID/source conservation；same-ID AW/AR atomic allocation；LEN/WLAST/RLAST conservation；error propagation；forwarded/error response collision；4KiB legality；fairness；DECERR bounded completion |
| CDC FIFO | no overflow/underflow；pointer Gray one-bit transition；reset convergence；no data duplication/loss |
| Mailbox | source holds payload until ACK；busy source不丢back-to-back event；destination captures once；response只由匹配channel READY消费；reset/abort does not fabricate ACK |
| First-fault | sticky first-event-wins；onehot0 ACK；payload/source context immutable；authorized clear only |
| DRAM | command accepted before completion；R/W bounded progress；refresh independent of demand-latency slots；open-row identity；quiesce/resume；partial RMW；SECDED CE/UE与scrub context；uninitialized/full model error propagation |
| HIPI partial | fail-closed data plane；truthful milestone；blocked fields cannot toggle capability |
| JTAG/DFT | Update-IR atomic permission；FIFO backpressure；seq/epoch match；test result required for DONE |
| System | cold boot到truthful milestone、CSR R/W、real launch、memory read/write、tagged completion、fault/recovery end-to-end；每项具positive control与non-vacuity assertion |

## 14. 仍属未知而非已实现缺陷的事项

以下项目缺少权威输入。它们必须保持blocked/evidence-pending，但不能仅凭当前RTL骨架判定最终实现方案错误：

1. HIPI PAIF精确field packing、lane rate、PHY macro、sideband、replay depth和package/SI/PI；
2. DRAM supplier base/data die、native TSV electrical/timing/repair、真实array和thermal model；
3. scan insertion后的chain数/长度、compression、OCC、ATPG coverage和MBIST instance inventory；
4. IEEE 1149.1 BSDL/IDCODE/boundary cells与IEEE 1838 wrapper/FPP description；
5. quantitative CDC MTBF、STA/PPA、IR/EM、DRC/LVS、power/thermal和silicon capability；
6. LLM workload性能、TTFT、token/s、带宽和功耗目标是否满足。

这些unknown不能用默认值1、固定常量、behavioral timer或注释“支持”来关闭。

## 15. 审计限制与剩余风险

1. 本次没有修改、综合或重新发布远端RTL；审计对象为immutable C27 candidate和只读 flow/verification evidence。
2. 静态source reasoning可高置信确认tie-off、omitted port、不可达state和明显protocol错误；C27 reset deadlock closure另有sealed diff与WP-SYS smoke支持，但并发触发概率仍需formal/dynamic trace量化。
3. Verilator exit 0仅证明parser/elaborator接受设计；`--Wno-fatal`意味着warning不会阻止exit 0。
4. C27 WP-SYS 运行到13个浅层check，但没有真实host transaction、launch、memory read/write、live first-fault或candidate-bound full verification；CDC/RDC、formal、coverage、STA/PPA/DFT仍未运行。
5. M11/M17/M18的部分stub是架构有意的fail-closed/evidence-pending，不应被“补齐”为猜测参数；其系统集成仍必须truthful处理。
6. 修复任一P0后都要重新审计失效链；局部修复可能暴露此前被boot blocker掩盖的后续bug。
7. 本文不再保存“当前文件自身 SHA-256”。pre-correction input snapshot 为 `4af1a941...`；任何 post-edit/current-file hash 必须由外部 evidence manifest 或发布记录保存，避免嵌入式 self-hash 在编辑后立即失效。

## 16. 来源与复核记录

### 16.1 主要路径

```text
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/manifest.json
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/src/rtl/top/gpgpu_chiplet_top.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/src/rtl/{ctrl,io,dram,mgmt,dft}/
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/src/cbb/rtl/gpgpu_chiplets_cbb.sv
/home/s8/Babel/designs/gpgpu_chiplets/architecture/releases/ARCH-R-0004/architecture_release_report.json
/home/s8/Babel/designs/gpgpu_chiplets/mas/mas.json
/home/s8/Babel/designs/gpgpu_chiplets/mas/M02_clock_reset_manager/{MAS.md,FSM.md}
/home/s8/Babel/designs/gpgpu_chiplets/architecture/contracts/system/clock_reset_contract.json
/home/s8/Babel/designs/gpgpu_chiplets/architecture/contracts/modules/{mgmt,io,memory}/
/home/s8/Babel/designs/gpgpu_chiplets/rtl/rtl_flow_state.json
/home/s8/Babel/designs/gpgpu_chiplets/rtl_artifact.json
/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/rtl_{static,review,release}_report.json
/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0027/
/home/s8/Babel/designs/gpgpu_chiplets/.handoff/ready-for-verification.md
/home/s8/Babel/designs/gpgpu_chiplets/verification/verification_flow_state.json
/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala
```

### 16.2 Retrieval log

```yaml
retrieval_log:
  task: "以RTL-C-0027重新审核本地RTL架构缺陷台账"
  date: "2026-07-23"
  candidate: "RTL-C-0027"
  candidate_digest: "d-f83a3cec669e693a9784e74f"
  methods:
    - "SSH核验C27 manifest、rtl_flow_state、rtl_artifact、handoff与full verification state"
    - "复核RTL journal seq 186-188及当前integration/static/review/release reports：durable promotion/handoff均绑定C27"
    - "304/304 manifest SHA和canonical source_path复核，0 mismatch"
    - "C24→C25→C26→C27逐候选diff；直接C24→C27仅M01/M02/M03三文件变化"
    - "按changed-file影响面重判既有157条finding；关闭2条、重写M02-005与VER-005"
    - "C27 M01 named child-port coverage复核：PINMISSING仍为103"
    - "Verilator 5.050 candidate-local full-top lint/elaboration：304 files、317 modules、3881 warnings、0 errors、stdout/stderr digest已记录"
    - "official Slang raw result、rtl_static_report、WP-SYS raw log和mutation evidence交叉核验"
    - "ARCH-R-0004 no-semantic-impact边界与structured/detailed M02 epoch contract交叉核验"
    - "统计159条历史finding：157 active + 2 Closed；active severity=P0 84/P1 70/P2 3"
  strongest_evidence:
    - "C27 sealed RTL source bytes and manifest"
    - "candidate-local independent Verilator result"
    - "raw WP-SYS/Slang logs plus typed reports"
    - "canonical structured and detailed MAS contracts"
  gaps:
    - "full verification state still binds RTL-C-0024"
    - "rtl_flow_state mirror remains stale despite durable C27 promotion and C27-bound reports/handoff"
    - "C27 dynamic is shallow and contains vacuous checks"
    - "formal/coverage/full release not run for C27"
    - "CDC/RDC/STA/PPA/DFT evidence absent"
    - "HIPI physical, supplier DRAM and post-insertion DFT inputs unresolved"
```

## 17. 修订记录

| 日期 | 修订 |
|---|---|
| 2026-07-23 | Latest-state factual correction。以pre-correction server SHA `4af1a941...`、RTL journal seq 186-188、当前C27 reports/artifact/handoff及C24-bound verification state重新核验。明确C27 durable promotion成立、`rtl_flow_state`与raw header仅为stale mirror/provenance缺陷；移除误导性的embedded self-hash语义；固定当前统计为159 historical / 157 active与3881 Verilator warnings；修正执行顺序为先关闭mandatory P0 repair packages、再启动最终successor的full verification。本次不关闭或新增任何RTL finding。 |
| 2026-07-23 | C27 re-baseline。核验`RTL-C-0027` 304/304 integrity与C24→C27三文件差异；关闭M02-001/M03-001，保留其余155条旧finding，新增VER-009/010，形成159条历史/157条active台账。重写reset-release与system-boot边界、M02 epoch contract冲突、M01 SEC-leg影响和full verification成熟度；以candidate-local Verilator复跑得到317 modules、3881 warnings、0 errors，并登记official Slang typed-status及candidate ledger不一致。 |
| 2026-07-23 | Superseded intermediate revision。复核304/304 sealed/canonical字节，新增20条不重复finding并将M15-006由Evidence gap精确化为Confirmed；覆盖reset milestone、lifecycle POR窗口、WSTRB、TL/AXI error与handshake、同ID并发、M13 mailbox、DRAM调度/ECC上下文/refresh/quiesce。该中间版本曾记录157 total / 4174 warnings；已由后续C27 re-baseline的159 historical / 157 active与3881-warning candidate-local结果取代，不得作为current count引用。 |
| 2026-07-22 | 首版。以`RTL-C-0024` sealed bytes为实现权威，建立M01-M18、CBB、Ventus和verification的分级缺陷台账；补充系统失效链、源码定位、整改依赖、acceptance gates与审计边界。 |
