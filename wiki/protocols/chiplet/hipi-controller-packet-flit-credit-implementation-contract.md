---
title: "HIPI Controller Packet Flit and Credit Implementation Contract"
type: protocol-note
status: reviewed
scope: "Babel/cadence_harness gpgpu_chiplets HIPI controller"
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=15-65"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, synthesis]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "area/verification"
  - "concept/hipi"
  - "concept/packetization"
  - "concept/credit-flow-control"
  - "status/design-relevant"
confidence: high
created: 2026-07-14
updated: 2026-07-14
aliases: [HIPI Controller contract, HIPI Packet Flit Credit microarchitecture]
---

# HIPI Controller Packet Flit and Credit Implementation Contract

## Purpose and Normative Boundary

本文把 PDF p.15-p.65 的 AXI/UDI、Packet、Flit、PAIF、Credit、ARQ 和 Loopback 信息整理为可实现、可验证的 Controller contract。它补充微架构约束，但不把课程 profile 伪装为 GB/T 46280 强制项。

来源解释：

- `P2` authority: Packet、CN、AXI 适配和配置一致性，以 GB/T 46280.2 正式文本为准。
- `P3` authority: Flit、CRC/ECC、ARQ、PAIF、链路状态和低功耗，以 GB/T 46280.3 正式文本为准。
- `L1` implementation profile: PDF p.47-p.65 的模块拆分、UDI、双层 Credit、768-bit 并行面和 Loopback。
- `Project` authority: HIPI-only 外部接口、内部 AXI、Phase A traffic classes、security/requester metadata 和冻结 GPGPU/DRAM 边界。

## Architecture Context

```text
AXI4 / AXI4-Lite / optional UDI
  -> ingress protocol checks and width adaptation
  -> per-channel queues
  -> packet scheduler
  -> Packet assembler (CN + payload + padding)
  -> Packet queue / implementation-profile Packet Credit
  -> PAIF TX
  -> Flit segmenter and formatter
  -> CRC/ECC and optional ARQ replay
  -> link-state / LPW / bandwidth controller
  -> CPIF TX

CPIF RX
  -> Flit checker and optional ARQ receive
  -> Packet reassembler
  -> PAIF RX
  -> Packet parser and CN dispatch
  -> AXI response/request queues or UDI egress
```

协议层、数据链路层和 PHY-facing wrapper 可以处于同一 RTL hierarchy，但必须保留独立类型、错误域、计数器和验证接口。不得使用一个无类型的 `payload` 同时表示 AXI beat、Packet、Flit payload 和 CPIF data。

## Required Module Partition

| module | responsibility | must not own |
|---|---|---|
| `axi_ingress_adapter` | AW/W/AR 接收、字段检查、128-bit protocol profile 适配、USER width 配置 | Flit CRC、Lane mapping |
| `axi_egress_adapter` | B/R 生成、ID/RESP/LAST 恢复、错误映射 | Packet CN 解析以外的 link recovery |
| `udi_adapter` | 可选已封装 Packet 入口/出口、profile/version 检查 | 默认绕过 security、ordering 或 backpressure |
| `channel_queue_bank` | AW/W/WRSP/AR/RDATA 独立队列和水位 | 隐式跨通道顺序推断 |
| `packet_scheduler` | 选择可完整装入 Packet 的通道段，执行公平和优先级策略 | 在未锁定全段前消费队列 |
| `packet_assembler` | CN 注入、8-bit 对齐、Padding、256-bit 原子提交 | CRC/ECC/ARQ |
| `packet_parser` | CN 递推、长度表查询、边界检查和原子 dispatch | 遇到 malformed Packet 后继续局部发 AXI |
| `paif_adapter` | Packet transport、规范反压和可选 Credit extension 隔离 | 直接把反常 ready 极性暴露给普通 ready/valid 模块 |
| `flit_formatter` | Packet segmentation/reassembly、Header/Tail、四种 payload size | 把 16B payload 当成完整 16B Flit |
| `integrity_engine` | CRC9 或 ECC10/FEC 生成、检查、syndrome/status | PHY training PRBS/BER |
| `arq_engine` | replay buffer、Pointer、Request/ACK/Done、timeout/exhaustion | 重放未提交或已取消的 Packet |
| `link_lifecycle` | U0/U1/U2、bandwidth mode、retrain、traffic gate | 模拟校准算法 |
| `cpif_wrapper` | Data/Control/Event/Ready/ResetN | 跨 Die sideband wire protocol |
| `ras_debug` | sticky fault、first-error snapshot、counters、trace event | 改写数据路径状态以掩盖错误 |

## Data Object Contract

| object | width/shape | lifecycle | error owner |
|---|---|---|---|
| AXI channel item | P2 profile-defined fields; local adapter may be wider | enqueue to response completion | AXI adapter |
| HIPI Packet | 256 bit for the AXI profile summarized in P2 | assembler commit to parser dispatch | protocol layer |
| Flit payload | 16/32/48/60 Byte | segment allocation to reassembly commit | data-link layer |
| Framed Flit | 5-bit Header + payload + 11-bit Tail | transmit/replay/check | data-link layer |
| Internal parallel slice | MAS-selected, for example 768 bit | one implementation cycle | local datapath only |
| CPIF data/event | profile-defined interface bundle | LINK-PHY transfer | CPIF wrapper |

### 768-Bit Claim Control

PDF p.53 uses `768 = 3 x 256 = 6 x 128` and calls the latter six 16B Flits. PDF p.20 separately says a 16B payload Flit has 5-bit Header and 11-bit Tail, totaling 18B. Therefore:

- `3 x 256` can represent three complete Packet slots on a 768-bit internal Packet plane.
- `6 x 128` can represent six 16B payload slices only.
- Header/Tail storage and serialization must be modeled separately unless the selected CPIF profile explicitly defines a packed representation.
- MAS must record `packet_slots_per_cycle`, `flit_payload_slots_per_cycle`, `framing_storage_bits` and byte/lane ordering separately.
- No document may infer HIPI compliance from width equality alone.

## Packet Assembly Contract

### Input Readiness

An input channel item is eligible only when:

1. Its complete protocol item is buffered, including all fields needed to determine static CN length.
2. Associated AXI semantics are valid, such as WSTRB/WLAST or RRESP/RLAST.
3. The item fits entirely in the remaining Packet space after CN and required byte alignment.
4. Downstream Packet storage has a reserved slot.
5. Lifecycle, security and profile checks permit the traffic class.

The assembler must not consume part of an item and later discover that the segment does not fit. Reservation and commit are separate operations.

### Construction Rules

```text
cursor = 0
for each selected channel item:
  require channel CN is supported
  require complete encoded segment fits
  write CN at cursor
  write channel payload at cursor + CN_WIDTH
  advance to the profile-defined aligned boundary
if no more complete segment fits:
  insert CN=0 padding and zero-fill remaining bits
commit exactly one 256-bit Packet atomically
```

Required invariants:

- A Packet is immutable after commit.
- No segment crosses the 256-bit Packet boundary unless P2 explicitly defines such continuation semantics.
- Padding bits are deterministic zero unless the formal profile states otherwise.
- CN and payload ordering are deterministic for the same queue state.
- A scheduler stall cannot expose a partially updated Packet.
- Packet commit decrements any implementation Packet Credit exactly once.

PDF p.60 的 `N = 256 / channel_width` 只能作为示意；实际最大段数必须按每段 CN、对齐和 payload 长度逐项计算。

## Packet Parsing Contract

Parser 使用 profile-owned `CN -> encoded_length` 只读表。处理步骤：

1. 从 cursor 读取完整 CN。
2. `CN=0` 时结束有效内容并验证剩余位满足 Padding policy。
3. 未实现、保留或 profile 禁止的 CN 产生 `MALFORMED_CN`，不得发出局部 AXI side effect。
4. 检查 `cursor + CN_WIDTH + encoded_length <= 256`。
5. 把 segment 写入 temporary dispatch set，而不是立即 issue。
6. 整个 Packet 验证通过后，一次性提交 dispatch set。

错误 Packet 必须按 Packet 粒度丢弃或隔离。若前半 Packet 已产生写副作用，后半才发现 malformed，接收端就无法提供确定性恢复，因此禁止边解析边无条件 issue。

## AXI Adaptation and Ordering

Arm AXI 五通道各自使用 VALID/READY，通道间不存在默认同拍关系。HIPI adapter 必须显式处理：

- AW 和 W 可独立到达；不得用队列当前位置隐式绑定错误 transaction。
- WLAST/RLAST 必须在 width split/coalesce 后保持 burst 末拍语义。
- WSTRB 必须与 byte lane 变换同步，禁止只转换 WDATA。
- BID/RID、BRESP/RRESP 和 USER 字段必须按配置宽度恢复。
- 同 ID、不同 ID 和不同方向的 ordering policy 必须写入 MAS。
- reset、link error 或 malformed Packet 不能产生重复 response。
- decode/security denial 在本地形成确定性错误 response，不把非法 transaction 送入冻结 IP。

若本地总线宽度为 256/512/1024 bit，而 P2 profile 以 128-bit AXI data item 表示，width adapter 必须具备 byte offset、beat count、last、strobe 和 error aggregation scoreboard。

## Scheduling and Traffic Isolation

课程 p.16、p.27、p.53 使用 VC 或各 AXI channel 并行解释减少 HoL。项目实现至少需要：

- 每个支持的 CN 独立 queue 或等效无 HoL 结构。
- Packet scheduler 有明确的 fixed-priority、round-robin 或 deficit policy。
- TC0 management 的项目级保活不能被 TC2 bulk 饱和阻塞。
- TC3 debug 只在 lifecycle 允许时进入候选集合。
- Scheduler 决策、queue dequeue 和 Packet commit 同一事务原子化。
- 可配置仲裁必须有 reset default、合法值检查和 starvation bound。

`TC0-TC3` 是本项目流量类，不等于 HIPI 标准的 CN/VC 编码。映射必须由 `profile_version` 控制，不可直接复用数字编号。

## Credit and Backpressure Contract

### Classification

PDF p.27-p.31、p.55-p.58 的 Packet/Flit Credit 是实现模型。特别是协议层 Credit 在 PDF p.56 明确为自定义。正式 P2/P3 条款未复核前：

- `paif_*_credit_*` 信号属于 local extension。
- 规范 PAIF ready/backpressure 语义与 Credit extension 分开实现。
- 对外文档使用 `implementation-profile`，不得写 `HIPI requires dual credit`。

### Accounting Invariant

对每个独立资源池：

```text
0 <= available <= capacity
0 <= outstanding <= capacity
available + outstanding + reserved = capacity
```

事件更新：

| send/commit | credit return | delta available | delta outstanding |
|---:|---:|---:|---:|
| 0 | 0 | 0 | 0 |
| 1 | 0 | -1 | +1 |
| 0 | 1 | +1 | -1 |
| 1 | 1 | 0 | 0 |

计数器必须饱和检测，不能依赖自然回绕。Underflow/overflow、unknown return source、重复 return 和 return while disabled 都是 sticky fault。

### Initialization and Epoch

Reset 或 retrain 会使两端对 outstanding 的认知失配。Credit enable 前必须完成：

1. 本地 queue/replay state 清空或完成持久化恢复。
2. 两端交换 `credit_epoch/profile_version/capacity` 或等效初始化握手。
3. 忽略旧 epoch 的 late return。
4. 将 capacity 装载为已协商值，而不是未经证明的 RTL parameter default。
5. 在 `credit_valid` 之前保持 upstream backpressure。

若 profile 没有 epoch 字段，reset 必须升级为链路级 quiesce + bilateral reinitialization，不允许单端静默复位计数器。

### Ready Polarity Isolation

现有 P3 摘要记录 PAIF `ready=1` 表示反压，与普通 ready/valid 的 `ready=1` 表示接受相反。RTL wrapper 应在边界立即改名：

```text
paif_tx_ready_from_spec -> paif_tx_stop
internal_ready          = !paif_tx_stop
```

最终极性必须依据授权 P3 正式文本复核。SVA 同时检查边界极性和内部 standard ready/valid，不得靠注释约定。

## Flit Formatting and Reliability

- Segmenter 根据选定 payload size 把 Packet 完整切片；最后不足部分确定性补 0。
- Header/Tail 在 data-link domain 生成，不能在 Packet assembler 内隐式占位。
- CRC/ECC mode 是双方 profile 的一致性项；mode mismatch 在 traffic enable 前阻断。
- ARQ replay buffer 保存 framed Flit 或足以无歧义重建 framed Flit 的 immutable representation。
- Replay pointer 不得指向已回收、未提交或跨 reset epoch 的 entry。
- Retransmission 优先级、new traffic pause 和 control Flit insertion 必须避免循环依赖。
- Corrected ECC、uncorrectable ECC、CRC fail、ARQ request、timeout 和 exhaustion 分别计数。

Credit 解决容量问题，ARQ 解决错误恢复问题。Credit return 不能被误当作 ARQ ACK，ARQ ACK 也不能释放上层 transaction ownership，除非 profile 明确定义该 completion point。

## Loopback Boundary

PDF p.62 区分 Protocol Loopback 和 Remote Loopback。实现必须声明回环点：

| mode | insertion point | covered logic | excluded logic |
|---|---|---|---|
| protocol loopback | Packet/PAIF-side local return | protocol queues、Packet parser/assembler，可选 link logic | 远端 die、package 和完整 EPHY path |
| remote loopback | remote PHY/link return | local TX、package/PHY path、remote loopback、local RX | 远端协议业务处理 |

进入 loopback 前必须 drain 或 cancel 正常流量，锁定 profile，清空旧 capture/replay state，并在退出后重新训练或证明状态连续性。

## Reset, Low-Power and Retrain Behavior

| event | acceptance | buffered data | credit/replay | required outcome |
|---|---|---|---|---|
| local soft reset | stop new traffic | drain or deterministic cancel | invalidate epoch | no orphan response |
| link retrain request | stop bulk; keep health if possible | freeze at committed boundary | retain only if profile proves validity | retrain then reconcile |
| enter U1/U2 | quiesce per policy | no partial Packet/Flit | preserve or checkpoint counters | sideband/EventClk remains usable |
| exit U1/U2 | blocked until ready | unchanged or recovered | validate epoch | training/lite-training as profile requires |
| fatal CRC/ECC/ARQ | block affected path | quarantine | snapshot pointers | host-visible deterministic fault |

## RAS and Observability

Minimum counters/status:

```yaml
hipi_controller_ras:
  packet_tx_by_cn: []
  packet_rx_by_cn: []
  packet_padding_count: 0
  malformed_cn: 0
  packet_truncated: 0
  packet_dispatch_abort: 0
  credit_underflow: 0
  credit_overflow: 0
  credit_epoch_mismatch: 0
  flit_tx_by_len: []
  flit_rx_by_len: []
  crc_error: 0
  ecc_corrected: 0
  ecc_uncorrectable: 0
  arq_request: 0
  arq_timeout: 0
  arq_exhausted: 0
  loopback_entry: 0
  reset_during_outstanding: 0
```

First-error snapshot 至少包含 profile version、lifecycle state、CN、Packet cursor、Flit Header、integrity mode、ARQ pointers、Credit epoch 和 outstanding counts。敏感 payload 默认不进入生产日志。

## Verification Contract

### Directed and Random Tests

- 每个合法 CN 的最小、最大 USER width 和边界对齐。
- 一个 Packet 装一个、多个和不能再装入的 channel segment。
- `CN=0`、未知 CN、截断 segment、非零 Padding、重复 CN 和全 Padding Packet。
- 128/256/512/1024-bit AXI width conversion，包括非全 WSTRB 和 burst end。
- AW/W 不同到达顺序、B/R backpressure、同 ID/不同 ID response ordering。
- Credit send/return 四种同拍组合、capacity 0/1/max、epoch mismatch 和 late return。
- CRC/ECC fault、ARQ Request/ACK/Done、timeout、replay wrap 和 exhaustion。
- reset/retrain/U1/U2 发生在 Packet build、Flit transmit、ARQ replay 和 AXI outstanding 各阶段。
- Protocol/Remote Loopback entry、exit、timeout 和 normal traffic exclusion。

### Assertions

```text
Packet commit -> every consumed queue item is represented exactly once
Malformed Packet -> no local AXI side effect
available_credit never underflows or exceeds capacity
old credit_epoch return -> no counter update
internal valid && !internal ready -> payload remains stable
ARQ replay -> replayed framed data equals original committed data
traffic_enabled -> profile_match && link_ready && reset_released
reset -> eventually outstanding == 0 or deterministic cancel status
```

### Coverage

Coverage cross 至少包括：

- `CN x USER width x Packet occupancy x scheduler source`。
- `Flit length x CRC/ECC mode x ARQ enabled x injected error position`。
- `Credit level x send/return combination x reset/retrain state`。
- `AXI burst type x width conversion x WSTRB pattern x response`。
- `loopback mode x fault type x lifecycle state`。

## Requirements

- `REQ-HIPI-CTRL-001`: Controller shall keep AXI item, Packet, Flit payload, framed Flit and CPIF data as distinct typed objects. Source: P2/P3 + PDF p.20/p.53; normativity: project requirement.
- `REQ-HIPI-CTRL-002`: Packet parser shall validate the complete Packet before issuing any side-effecting local transaction. Source: engineering synthesis; normativity: project requirement.
- `REQ-HIPI-CTRL-003`: Credit extension shall implement bounded accounting, epoch initialization and underflow/overflow detection. Source: PDF p.25-p.31/p.55-p.58; normativity: implementation-profile.
- `REQ-HIPI-CTRL-004`: PAIF ready polarity shall be isolated and assertion-checked at the boundary. Source: P3 summary; normativity: open pending formal clause check.
- `REQ-HIPI-CTRL-005`: Width adaptation shall preserve byte enables, ID, LAST, response and ordering semantics. Source: P2 + Arm IHI 0022H; normativity: project requirement.
- `REQ-HIPI-CTRL-006`: Reset or retrain shall not leave orphan AXI operations, stale replay entries or stale Credit returns. Source: engineering synthesis; normativity: project requirement.

## Signoff Evidence

This contract is not satisfied by RTL compilation alone. Required evidence includes:

- MAS profile with every width, CN table, USER width, queue depth and ordering policy frozen.
- Verilator+C++ reference-model comparison and negative tests.
- SVA/formal proof for accounting, stability, no side effect on malformed input and reset progress.
- CDC/RDC report for PAIF/CPIF/config/debug crossings.
- Synthesis/STA evidence for wide Packet/Flit datapaths and queue memories.
- Integration test showing HIPI endpoint to local AXI target behavior without modifying frozen GPGPU/DRAM RTL.
