---
title: "HIPI 架构证据审核、纠错与关闭计划"
type: architecture-review
status: reviewed
created: 2026-07-14
updated: 2026-07-14
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 10
claude_code_load_id: CC-LOAD-10
claude_code_load_class: required-informative-audit
claude_code_previous: 08-optimization-and-change-control.md
claude_code_next: 10-full-system-architecture-audit-and-closure-plan.md
confidence: medium
evidence_status: official-metadata-verified-clause-extraction-provisional
---

# HIPI 架构证据审核、纠错与关闭计划

> **Claude Code load marker | CC-LOAD-10 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-09 | Change Control](08-optimization-and-change-control.md) · next: [CC-LOAD-11 | Full-System Audit](10-full-system-architecture-audit-and-closure-plan.md)。读取动作：将本文与 [CC-LOAD-03 | HIPI normative contract](02-hipi-interconnect-and-host-contract.md)成对装载；audit 只提供证据分级、纠错理由和 blocker，不建立第二套 HIPI 规范。

> 本文记录 HIPI 规划的证据分级、发现、纠错理由和关闭条件。它不覆盖 `gpgpu-chiplets.md`、`02-hipi-interconnect-and-host-contract.md` 或 `SYS-001..SYS-081` 的规范真值，也不构成 GB/T 46280 合规声明。

## 1. 审核结论

HIPI-only、AXI-only、GB/T 46280.5 2.5D NRZ behavioral target、CRC9 + ARQ、no ECC10/FEC、U0-only 和 GPGPU-to-DRAM non-path 仍符合项目目标，应保留。原规划中的主要问题是证据层级和协议分层失真，而不是 HIPI 选型本身：

1. 课程示例的 PAIF、Flit、Lane、IO、line-rate 和 clock 值被误写为 architecture authority。
2. ARQ 被错误简化为“每个错误 Flit 单独重传”，忽略 discard mode、指针和窗口重放。
3. 为实现 exactly-once，在标准 Flit payload 内插入 project transport sequence，破坏了标准 wire format。
4. Link-local sideband 与 U0 后的 in-band AXI CSR/MMIO 被混成同一 management path。
5. HIPI bandwidth 被错误要求覆盖 GPGPU-to-DRAM local-memory target，导致不必要的 48/128 GB/s 冻结。
6. Disabled ECC/FEC、未实现 loopback 与未关闭 physical profile 被错误投影为 counter、test 或 capability。
7. “16 AXI beats”曾同时指代128-bit standard side与1024-bit internal side；两者相差8倍，若不分开会生成错误`AxLEN/AxSIZE/WLAST/RLAST`与buffer sizing。

修订后入口状态为 `architecture-entry-ready-with-HIPI-profile-blockers`。可以继续 PRD 和不依赖 blocker 的系统规划，但不得把当前 HIPI `arch_spec`/MAS projection 下发到 RTL。

## 2. 证据层级与使用规则

| 等级 | 证据 | 可支持的结论 | 不可支持的结论 |
|---|---|---|---|
| A0 | 现行正式标准的授权全文、勘误和明确条款/表格 | bit-exact interface、normative shall/should、合规 profile | 当前本地尚未具备完整 A0 文本，不能虚构条款号或 final wording |
| A1 | 全国标准信息公共服务平台的 P1-P5 元数据页 | 标准编号、名称、现行状态、发布日期、实施日期、归口单位 | 不提供完整字段、时序、CRC/ARQ 或 PHY 参数 |
| A2 | SAMR/标准项目公开的 P3 征求意见稿 | provisional Flit、CRC9、ARQ、PAIF 语义，用于发现明显设计错误 | 不能替代 2025 正式文本或用于 compliance signoff |
| A3 | 项目提供的《HIPI协议与实现》课程资料 | 教学示例、实现线索、验证候选和检索关键词 | 不能把 768 bit、48-byte、4x32x8G、固定 clock 等示例提升为标准要求 |
| A4 | `wiki/protocols/chiplet/` 的综合笔记 | 项目内检索导航、跨源解释、gap 和设计 checklist | 不能覆盖 A0/A1，也不能作为唯一 normative source |
| A5 | 既有 idea、arch_spec、MAS、RTL projection | 项目设计意图与历史实现状态 | 发生上游证据冲突时必须回退、隔离并重新生成 |

Source claim、project selection、implementation value 和 verification evidence 必须分别存储。每个 bit-exact 值至少记录 `source_version`、`clause_or_table`、`extraction_status`、`reviewer`、`project_status` 和 `evidence_path`。

## 3. 审核覆盖

本次逐项检查了以下 HIPI 投影：

- 主入口、系统总览、产品范围、HIPI/host、lifecycle/RAS/DFT、clock/reset/physical、performance、requirements/gates、optimization 和 workload annex。
- `parsed_idea.json` 的 clock、reset、interface、profile、physical intent、open item、claim、artifact 和 assumption 字段。
- 三张 SVG 中的 profile、clock、bandwidth、lifecycle 与 gate 文本。
- 现有下游 `arch_spec/SYS/hipi_standard_profile_matrix.yaml` 与 `mas/interfaces/hipi_external_paif_flit.yaml` 的关键字段。
- 项目 wiki 的 HIPI protocol、phase-A profile、courseware gap audit、security/debug/management 和 PAIF/CPIF adapter notes。

`03-memory-and-dram-architecture.md` 只把 HIPI 作为明确 non-path，没有发现需要改变的 HIPI wire/profile 事实，因此保持原文。

## 4. 发现与修正

| ID | 严重度 | 原规划问题 | 修正后的 architecture rule |
|---|---|---|---|
| HIPI-AUD-001 | critical | 768-bit PAIF、48-byte Payload、4 TX + 4 RX、32+1 IO/Lane、8 Gbit/s/IO、250 MHz sideband、4 GHz DDR 被标为 frozen | 全部恢复为 `TBD-blocking`，由正式条款、P0/P1 traffic、buffer/latency、PHY/package evidence 共同关闭 |
| HIPI-AUD-002 | critical | “按 Flit ARQ 重传”暗示只重发错误 Flit | 标准 ARQ 按 Request pointer 从 replay buffer 重放全部待重传数据，并以 Done 结束；接收 discard/replay 状态不得重复上交 PAIF |
| HIPI-AUD-003 | critical | 每个 side-effecting request 携带 custom transport sequence | 禁止修改标准 Packet/Flit payload；link ARQ sequence/pointer 与 ABI `launch_sequence` 分层，software retry 由 atomic doorbell/operation ID 处理 |
| HIPI-AUD-004 | critical | 下游 CRC9 使用非 `0x119` 多项式和 zero seed | provisional extraction 使用 `0x119 = x^9+x^5+x^4+x+1`，默认 seed 建议全 1；最终以 A0 文本为准，生成前必须 clause-review |
| HIPI-AUD-005 | high | sideband 可访问任意 CSR/ABI，并在 data-lane failure 时仍声称 host MMIO 可用 | sideband 仅承担 link-local presence/profile/training/fault/recovery；software CSR/MMIO 在 U0 Packet path 建立后开放 allowlist |
| HIPI-AUD-006 | high | HIPI 需覆盖 38.4 GB/s local-memory target | HIPI 只按 provisioning、command、result、debug/RAS sizing；P0/P1 provision-only 无开销下界约 0.608/0.385 GB/s |
| HIPI-AUD-007 | high | CRC/ECC correction counter 与 CRC9+ARQ/no-ECC baseline 冲突 | 只暴露 CRC/ARQ/replay/retrain counter；HIPI ECC counter/capability 为 absent，memory ECC 单独命名 |
| HIPI-AUD-008 | high | protocol/remote loopback 被当作 baseline DFT capability | 保留 gated test hook 规划；未实现、未授权、未验证时 disabled/unadvertised，不计入 baseline coverage |
| HIPI-AUD-009 | high | `COLD-PROVISION` 同时包含 load、launch、first output，却比 warm TTFT 更短 | 拆成 `PROVISION-ONLY`、`WARM-*` 和 `COLD-E2E`；后者按组成项加 margin，当前 target blocker |

## 5. 修正后的 profile 状态矩阵

| 层/能力 | 本项目状态 | 证据/关闭条件 |
|---|---|---|
| D2D family | HIPI-only selected | 非 HIPI D2D/host attach 禁止进入 baseline |
| Protocol mode | AXI-only selected；HAI、UDI、custom disabled | P2 final clause/table extraction required |
| AXI unit / Packet / CN | 128 bit / 256 bit / CN 1..5 project selection | `selected-with-clause-evidence-blocker`，不得在 final text 复核前宣称 compliance |
| AXI width conversion | project ratio=8:1；16-byte standard beat，8..128 beats -> 128-byte internal beat，1..16 beats；只接受128-byte aligned/full-line INCR | Byte/strobe/LAST/RESP mapping是project contract；standard-side范围仍须P2 final clause复核，不得把internal 16-beat上限写成标准固有限值 |
| Project traffic class | `TC_CTRL/TC_WR/TC_RD/TC_RAS` internal only | 不得成为 wire CN/VC/Lane |
| PAIF ready | `1=backpressure/pause` provisional extraction | P3 final PAIF table复核；adapter 必须做 polarity assertion |
| PAIF width / Packet slots | `TBD-blocking` | workload、Packet packing、Flit/CPIF、500 MHz digital timing共同决定 |
| Flit payload | `TBD-blocking`；draft 支持 16/32/48/60-byte payload | payload 不等于 full Flit；例如 16-byte payload + 5-bit Header + 11-bit Tail = 18-byte Flit |
| Reliability | CRC9 + standard ARQ selected | CRC/ECC mode and retry mode must match both endpoints |
| CRC9 | provisional `0x119`，all-ones seed recommended | final P3 clause plus golden-vector evidence required |
| ARQ | pointer/window replay selected | Request/ACK/Done、discard、buffer、timeout、negotiation、retrain 需要完整 FSM/assertion |
| ECC10/FEC | disabled/unadvertised | 无 correction counter；未来启用需新 profile |
| Packet/Flit credit | disabled | 未来启用需新 profile、deadlock/flow-control proof |
| Link power | U0-only；U1/U2 disabled/unadvertised | 不生成 LPW capability，除非新 profile补齐时序与验证 |
| Physical part | GB/T 46280.5 2.5D NRZ behavioral target | P4 2D not selected；不构成 SI/PI 或 compliance claim |
| Lane/IO/rate/repair | `TBD-blocking` | P5 final clause、package、BER、bandwidth、clock/power evidence |
| Sideband mode/frequency | `TBD-blocking` | serial/parallel、clock、packet/gap、always-on power联合关闭 |
| Forwarded/recovered clock | `TBD-blocking` | 从 modulation、line rate 和 edge convention 推导，不能独立冻结 |
| Loopback | gated optional DFT profile | baseline disabled/unadvertised；需要 lifecycle、mux/isolation 和 test evidence |

## 6. ARQ 必须实现的语义

P3 征求意见稿的 provisional evidence 支持以下最小行为，最终仍需 A0 条款复核：

1. Receiver 发现 Flit Tail CRC error 或 Header TYPE error 后进入 discard mode。
2. Receiver 发送带 replay pointer 的 ARQ Request，并按 `ARQ_TX_NUM/ARQ_DET_NUM` 规则完成协商。
3. Sender 在完成当前 Flit 后停止新业务数据，从 Request pointer 指定位置重放 replay buffer 中的全部数据。
4. Sender 重放到原写指针后发送 ARQ Done；Receiver 校验 Done pointer 后恢复 normal receive。
5. `ARQ_TIMEOUT` 的 draft 参考上限为 500 ns；`ARQ_MAX_NUM` draft 最大值 3 表示一个 ARQ 进程的最大连续协商次数，不是单 Flit retry count。
6. Replay buffer depth 必须覆盖链路处理时延和最大带宽；双方配置必须一致。
7. PAIF 上层只能看到一次有序数据交付。Link ARQ 不能要求 AXI/ABI 理解 Flit pointer，也不能把 project sequence 放入用户 payload。

建议的 verification object：CRC golden vectors、TYPE error、Request loss/duplication、ACK threshold、timeout、pointer wrap、buffer near-full、error-during-replay、Done mismatch、retrain escalation、reset-during-ARQ、PAIF no-duplicate/no-gap assertions。

AXI width converter另行验证：source `AxSIZE=4`、`AxLEN=7,15,...,127`与internal `AxSIZE=7`、`AxLEN=0..15`一一对应；write每八拍按byte address pack且full strobe，read每个internal R beat展开八拍；source/internal LAST位置、ID与RESP保持；error read不截短，write B不早于source WLAST和internal B。Baseline拒绝非128-byte alignment、非8倍数beat、partial host strobe和大于2 KiB transaction，以避免未获证据的partial-line merge和multi-segment response aggregation。

## 7. Management 与 compatibility 分层

| 阶段 | 可用通道 | 允许行为 | 禁止行为 |
|---|---|---|---|
| `SIDEBAND_ALIVE` | 已选 P5 link-local sideband | presence、role/profile、training/fault/recovery event | 任意 AXI CSR、doorbell、bulk memory |
| `LINK_PROFILE_CHECK` | sideband | physical/data-link mode、width/rate/profile compatibility | software ABI/build compatibility |
| `TRAINING` | sideband + PHY training path | deskew、lane alignment、repair/degrade | Packet data acceptance |
| `U0_MGMT_SERVICE` | allowlisted AXI Packet management aperture | identity、version、capability、build/status reads | command、doorbell、bulk DRAM |
| `SW_COMPAT_CHECK` | allowlisted in-band management | ABI/register-map/build/policy fail-closed match | opening data aperture before pass |
| `READY` | in-band control/bulk + link-local event | authorized command、provisioning、readback、debug | lifecycle/policy bypass |

Data-lane training failure时，host MMIO不可用；可用路径只能是 JTAG 和 P5 profile 明确定义的 link-local status/event。Memory init failure发生在 U0 之后时，可以保留 allowlisted in-band management，但 bulk aperture保持关闭。

## 8. Bandwidth 与 clock 关闭方法

HIPI sustained payload 应按瓶颈计算：

```text
B_hipi_sust = min(B_paif, B_cpif, B_phy_raw)
              * eta_phy * eta_link * eta_protocol * eta_scheduler
```

`B_paif` 必须使用选定 PAIF width、500 MHz `clk_hipi` 与真实 valid/backpressure trace；`B_cpif` 使用选定 parallelization/serialization；`B_phy_raw` 使用最终 Lane、IO 和 line-rate。三者都未关闭前，不报告单一 peak 值。

Provision-only 最低 payload rate：

```text
P0 = 60,816,028 bytes / 0.100 s = 0.608 GB/s
P1 = 384,618,240 bytes / 1.000 s = 0.385 GB/s
```

这只是无 Packet/Flit/control/retry/backpressure 开销的下界。Architecture artifact 还必须给出 margin、tail latency、ARQ/retrain penalty、command/result/debug reserve 和 effective bandwidth evidence。HIPI sideband/PHY clock 从 profile 推导；`clk_hipi=500 MHz` 不能推出 250 MHz sideband、8 Gbit/s/IO 或 4 GHz DDR。

## 9. 新增必需 artifact 与关闭 gate

原 63 项 required architecture artifacts 增加以下 4 项，合计 67 项：

| Artifact | 最小内容 | Close-by gate |
|---|---|---|
| `hipi_paif_cpif_data_type_and_width_contract.yaml` | PAIF/CPIF signal、direction、polarity、data type、width/slots、clock/reset、packing、CDC、owner | clause evidence at `G2_ARCH`; port-affecting values by `G4_READY_FOR_RTL` |
| `hipi_crc_arq_replay_profile.yaml` | CRC polynomial/seed/order/golden vectors、ARQ FSM、pointer、buffer、timeout/config、retrain | `G2_ARCH/G3_MAS`; all RTL values by `G4_READY_FOR_RTL` |
| `hipi_link_lifecycle_training_contract.md` | sideband/link/training/U0/retrain/fatal state、timeout、rollback、capability | `G2_ARCH/G3_MAS` |
| `hipi_management_debug_trace_contract.md` | sideband vs in-band vs JTAG boundary、CSR allowlist、event/counter/trace、lifecycle/DFT gate | `G2_ARCH/G3_MAS` |

`OI-HIPI-001..006` 分别覆盖 final-clause provenance、PAIF/Flit/CPIF、CRC/ARQ、Lane/rate/sideband/clock、package/SI/PI、management/debug/test capability。任何影响端口、buffer、timeout、clock、capability 或 verification 的空值在 `G4_READY_FOR_RTL` 前未关闭，必须阻止 RTL handoff。

## 10. 下游 projection 隔离

本次只修订 `idea` authority，不静默覆盖已存在的 PRD/arch_spec/MAS。以下现有 projection 已确认 stale：

| Path | 已知问题 | 处理要求 |
|---|---|---|
| `arch_spec/SYS/hipi_standard_profile_matrix.yaml` | custom 16-bit sequence 占用 payload、错误 CRC9 polynomial/zero seed、per-Flit replay、未证实 width/lane/rate | 禁止作为 RTL authority；由73-artifact入口重新生成并逐字段diff |
| `mas/interfaces/hipi_external_paif_flit.yaml` | 继承 custom wire field 与错误固定 profile | 在新的 PAIF/CPIF 和 CRC/ARQ contract 通过 review 后再生成 |

Regeneration 必须保持当前 Git index 不变，先生成 side-by-side diff，再由用户 gate 决定是否替换。旧产物不得通过“已有实现”反向覆盖 corrected idea。

## 11. Gate 检查清单

- [ ] A0 final text 的 P2/P3/P5 clause/table provenance 已归档。
- [ ] 128-bit AXI unit、256-bit Packet、CN mapping 与 PAIF polarity 已复核。
- [ ] 16-byte standard beat与128-byte internal beat分开计量；8..128 source beats到1..16 internal beats的8:1 mapping、byte/strobe/LAST/RESP scoreboard已通过。
- [ ] Flit payload 与 full Flit width 未混淆；Header/Tail 位宽与校验模式一致。
- [ ] CRC9 polynomial、seed、bit order、coverage range 与 golden vectors 唯一。
- [ ] ARQ Request/ACK/Done、discard、pointer/window replay、timeout、wrap 和 retrain 语义完整。
- [ ] 标准 Packet/Flit 中不存在 custom transport sequence 或缩减 user payload。
- [ ] Link ARQ、AXI ordering 与 ABI `launch_sequence` 三个 sequence/order domain 分离。
- [ ] Sideband、in-band CSR/MMIO 与 JTAG 的可用阶段和授权边界分离。
- [ ] PAIF/CPIF/Lane/rate/sideband/clock 由 workload 和 implementation evidence推导。
- [ ] ECC10/FEC、credit、UDI、U1/U2、loopback 等 disabled capability 未被广告。
- [ ] P0/P1 `PROVISION-ONLY`、`WARM-*`、`COLD-E2E` 指标边界一致。
- [ ] Markdown、JSON、SVG、artifact count、open item 和 downstream stale marker 一致。

## 12. Sources

访问日期：2026-07-14。

- [GB/T 46280.1-2025 国家标准信息](https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2646756E06397BE0A0A5991)
- [GB/T 46280.2-2025 国家标准信息](https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991)
- [GB/T 46280.3-2025 国家标准信息](https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991)
- [GB/T 46280.4-2025 国家标准信息](https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991)
- [GB/T 46280.5-2025 国家标准信息](https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991)
- [SAMR/标准项目公开的《芯粒互联接口规范 第3部分：数据链路层技术要求》征求意见稿（官方 PDF）](https://std.samr.gov.cn/dcpspTools/gbPlan/download?path=%2Fzxd%2F2024002743%2F20_%E6%A0%87%E5%87%86%E8%B5%B7%E8%8D%89%2F20_WD_2024002743_%E8%8A%AF%E7%B2%92%E4%BA%92%E8%81%94%E6%8E%A5%E5%8F%A3%E8%A7%84%E8%8C%83+%E7%AC%AC3%E9%83%A8%E5%88%86%EF%BC%9A%E6%95%B0%E6%8D%AE%E9%93%BE%E8%B7%AF%E5%B1%82%E6%8A%80.pdf)：PDF page 6（Flit）、10（CRC/ECC）、12-13（ARQ）、21（PAIF）。该稿仅作 provisional corroboration。
- 项目内部证据综合：`wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md`、`hipi-phase-a-profile-and-traffic-class-contract.md`、`hipi-protocol.md`、`hipi-paif-cpif-adapter-boundary-contract.md`、`hipi-security-debug-management-channel-contract.md`。

全国标准信息平台确认 P1-P5 均为现行推荐性国家标准，发布日期为 2025-08-19、实施日期为 2026-03-01。平台元数据本身不包含完整 technical clauses；在取得授权正式文本前，本审核对 bit-exact 内容保持 provisional 状态。
