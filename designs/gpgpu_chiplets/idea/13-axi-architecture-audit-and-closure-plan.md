---
title: "GPGPU Chiplets AXI 架构审核、纠错与证据关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-14
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 14
claude_code_load_id: CC-LOAD-14
claude_code_load_class: required-informative-audit
claude_code_previous: 12-dram-architecture-audit-and-closure-plan.md
claude_code_next: 14-address-map-and-system-control-audit-and-closure-plan.md
confidence: high-for-axi-protocol-rules-and-current-rtl-facts-medium-for-unimplemented-project-contracts
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - area/rtl
  - concept/axi4
  - concept/axi4-lite
  - concept/cdc
  - concept/fault-containment
  - status/design-relevant
source_links:
  - "https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "https://developer.arm.com/documentation/dui0534/b/DUI0534B_amba_4_axi4_protocol_assertions_ug.pdf"
  - "https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion"
  - "https://docs.amd.com/r/en-US/pg059-axi-interconnect/Clock-Conversion"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations"
  - "https://www.accellera.org/images/downloads/standards/systemrdl/SystemRDL_2.0_Jan2018.pdf"
---

# GPGPU Chiplets AXI 架构审核、纠错与证据关闭计划

> **Claude Code load marker | CC-LOAD-14 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-13 | DRAM Audit](12-dram-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-15 | Address/System-Control Audit](14-address-map-and-system-control-audit-and-closure-plan.md)。读取动作：与 [CC-LOAD-03 | Interconnect normative contract](02-hipi-interconnect-and-host-contract.md)及[CC-LOAD-04 | DRAM contract](03-memory-and-dram-architecture.md)联合读取；不得从 audit 自行放宽 AXI profile。

> 本文记录本轮 AXI 专项审核的证据、问题、纠错理由、统一合同与关闭计划。规范真值仍由 `gpgpu-chiplets.md`、`01..07`、`SYS-001..SYS-081` 和对应机器投影共同承载；本文不得覆盖这些 authority，也不表示 AXI RTL、formal、性能或物理闭合已经完成。

## 0. 审核结论

本轮对 `idea` 中所有 AXI4、AXI4-Lite、HIPI AXI width conversion、GPGPU raw-to-AXI、DRAM AXI target、CDC/reset、RAS、performance 和 verification 规划进行了跨文档审核。系统拓扑不需要扩大，原有“1024-bit AXI4 data fabric + 32-bit AXI4-Lite control fabric”方向成立；主要问题是五通道依赖、单位、ordering、error 和 reset 语义不够精确，且部分表述彼此冲突。

纠错后冻结以下项目级基线：

1. Data fabric 保持 AXI4 `2M x 1S`，1024-bit data、64-bit byte address、8-bit downstream ID、`clk_mem=500 MHz`。
2. Full AXI 只支持 128-byte aligned INCR、internal `AxSIZE=7`、1..16 beats、最大 2 KiB；4 KiB、aperture、region 和 ownership boundary 均不可跨越。
3. GPGPU 与 HIPI 分别使用 ID `0x00..0x0F`、`0x10..0x17`；每个 numeric ID 在 read/write 两类中合计最多一个 live transaction，24 个 slot 动态共享。
4. Same-ID 严格有序；different-ID 允许完整 burst 的完成顺序重排；baseline 禁止 R beat interleave。Read/write 之间没有隐含依赖顺序。
5. Write ingress 全局只有一个 active W burst。AW handshake 建立 owner 和 expected-beat context；W 可早于 AW 出现但 central ingress 可反压，不能将 W-before-AW 视为错误。
6. W owner 在 expected WLAST handshake 后释放；transaction ID slot 继续保留到 B handshake。B 不能早于 AW、全部 W 和 logical commit/failure。
7. Address decode miss 使用 `DECERR`；已 decode 的 policy、shape、disabled-target、DRAM/ECC/init fault 使用 `SLVERR`；baseline 不产生 `EXOKAY`。
8. Read error 仍返回 `ARLEN+1` beats；write error 仍完整吸收 expected W beats并只返回一个 B。AXI 不存在协议 timeout，watchdog 不得制造 early B 或 short R。
9. HIPI converter 明确区分 16-byte standard-side beat 与 128-byte internal beat：8..128 source beats 按 8:1 映射为 1..16 internal beats。
10. AXI4-Lite 保持 32-bit/64-bit/no-ID，baseline 全局最多一个 accepted operation，read/write 不同时 outstanding，AW/W half transaction 阻止 HIPI/`SYSDBG_ACCESS` owner handover；`LOCKED` 不授予 JTAG 任何 bus ownership。
11. CDC 可用 per-channel async FIFO，但必须保持 channel order、payload stability、ID、beat count、AW/W association 和 reset epoch；不能假定 AW/W 固定相对延迟。
12. 当前只完成 architecture correction。`rtl/gpgpu` 没有标准 AXI top，`rtl/dram` 仍是旧 VIP；所有实现与证明继续是 blocker。

## 1. 范围、方法与证据边界

### 1.1 审核范围

本次覆盖：

- `idea/*.md`、`parsed_idea.json`、规范参数附件和三张 SVG 中的 AXI 相关事实；
- GPGPU raw A/D port、source/address/mask/size/error/reset 事实；
- 旧 DRAM AXI VIP，作为 migration evidence，而不是目标 authority；
- HIPI 128-bit standard-side AXI 与 internal 1024-bit data fabric 的 width conversion；
- AXI4-Lite command/CSR/debug ingress、HIPI/`SYSDBG_ACCESS` owner handover、TAP-local `SAFE_STATUS`隔离和doorbell side effects；
- channel dependency、burst、attribute、ID/order、WSTRB、RESP、CDC/reset、watchdog、liveness、performance 和 verification。

未执行：AXI fabric/adapter/controller RTL 修改、Verilator functional test、formal proof、CDC/RDC tool run、synthesis、P&R、STA 或性能测量。文档中的 `selected` 表示架构合同已经选择，不表示 implemented 或 verified。

### 1.2 证据优先级

| 优先级 | 证据 | 本轮用途 |
|---:|---|---|
| 1 | Arm `IHI 0022H` Issue H | AXI4/AXI4-Lite protocol legality、channel dependency、burst、attribute、ID/order、response |
| 2 | 当前远端 GPGPU/DRAM SystemVerilog | 当前 port、width、reset、error capability 和 legacy behavior事实 |
| 3 | 项目 normative Markdown 与 SYS requirements | 产品范围、拓扑、subset、fault policy 和 phase gate |
| 4 | Arm AXI4 protocol assertions guide | assertion taxonomy 与 verification completeness交叉检查 |
| 5 | AMD PG059/PG276 官方文档 | width/clock conversion、ECC partial-write RMW 工程参考 |
| 6 | 旧 VIP、旧 downstream PRD/arch_spec/MAS | 仅用于发现 migration/stale 风险，不可覆盖新 authority |

## 2. 当前 RTL 直接证据

### 2.1 Frozen GPGPU

审核使用远端 `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/top/GPU.sv`，审计时 SHA-256 为 `553a79a841816f8876e39c266f092a8d80bb34c9732184a91bda7202e8971322`。直接观察到：

| Raw port fact | Architecture consequence |
|---|---|
| A channel为valid/ready，含`opcode[2:0]`、`size[6:0]`、`source[15:0]`、`address[31:0]`、`mask[127:0]`、`data[1023:0]`、`param[2:0]` | 不是标准AXI top；必须在frozen core外新建adapter，raw `size[6:0]`不能直连3-bit `AxSIZE` |
| D channel含valid/ready、opcode/size/source/data/param，但无denied/corrupt/error/poison | AXI `SLVERR/DECERR`不能包装为看似成功D；必须走wrapper fail-stop/reset |
| `io_out_d_0_ready`恒为1 | Adapter必须能持续接收或缓存raw response，不能依赖core侧backpressure |
| A `param`恒零，D `size/param`未被core消费 | 不可据此推导完整TileLink compliance或放宽raw truth-table blocker |
| `SourceA.sv`形成32-bit byte address并传递source/mask/data | Candidate 128-byte line mapping有结构依据，但opcode/size/alignment allowlist仍须directed RTL test |

因此，GPGPU baseline仍是“候选每个allowlisted line request映射一个internal AXI beat”；在`G4_READY_FOR_RTL`前不能将所有raw request都宣称为128-byte line transaction。

### 2.2 Legacy DRAM VIP

远端 `rtl/dram/DRAM_AXI_VIP.sv` 审计时 SHA-256 为 `1dad308e3ab6dcfe7fd0d57ff3dd992ae06a6119a6b1d347489fe22fd396d893`。它有1024-bit data、8-bit ID、旧256 MiB storage、一个read context和一个write context，但没有目标1 GiB/64-bank geometry、24 slots、ECC/RMW/init/refresh或新的owner/error contract。

旧 VIP 只能说明迁移起点：

- 不能继承其FIXED/WRAP support到baseline；
- 不能以单read/单write context覆盖24-slot目标；
- 不能以旧response timing替代B-after-commit和complete-error-burst规则；
- 不能把testbench task或parameter mutation当runtime RAS接口。

## 3. 审核发现与纠错决策

| ID | 严重度 | 原问题 | 修正决策 | 关闭证据 |
|---|---|---|---|---|
| AXI-AUD-001 | critical | 写成subordinate必须独立接受AW/W、不能等待另一channel VALID才assert READY，强于且偏离AXI规则。 | Manager VALID不得依赖READY；subordinate可等待VALID才READY；W可早于AW。 | Five-channel dependency assertions；W-before-AW/AW-before-W tests。 |
| AXI-AUD-002 | critical | 只写“AW owner到WLAST”，没有说明是否允许多个AW先行、如何绑定无WID的W。 | 全局one-active-W-burst；下一AW只在expected WLAST后接受。 | Owner FSM formal；dual-master random skew。 |
| AXI-AUD-003 | high | Write owner与ID context被描述为一起在B后释放。 | W owner在WLAST后释放，ID slot在B后释放；允许多个data-complete writes等待B。 | B-stall和后续AW acceptance test。 |
| AXI-AUD-004 | high | 一处禁止cross-ID reorder，另一处允许bank scheduler跨ID重排。 | Same-ID ordered；cross-ID只允许burst-level completion reorder；R beat interleave关闭。 | RID/BID scoreboard；cross-ID completion cover。 |
| AXI-AUD-005 | critical | `HIPI_BULK_MAX_AXI_BEATS=16`同时被理解为128-bit和1024-bit两侧，容量相差8倍。 | 参数改为`INTERNAL_AXI_MAX_BEATS=16`；standard side单列8..128 beats。 | Width conversion schema和boundary scoreboard。 |
| AXI-AUD-006 | high | Firewall deny、decode miss和target fault普遍都写成DECERR。 | Decode miss=`DECERR`；known-target deny/shape/service fault=`SLVERR`。 | Error map directed tests和first-fault cause audit。 |
| AXI-AUD-007 | critical | Watchdog/reset文字暗示可随时返回AXI error，可能产生early B或short R。 | AXI无protocol timeout；只有仍能完成channel obligation时才返回SLVERR，否则isolate/fail-stop/reset。 | Reset/watchdog properties覆盖每个phase。 |
| AXI-AUD-008 | high | `AxCACHE/AxPROT/AxLOCK/AxQOS/AxREGION/USER`未定义。 | 冻结attribute profile并明确AxPROT不是授权authority。 | Interface inventory/MAS/RTL constant diff。 |
| AXI-AUD-009 | high | Partial WSTRB只描述RMW，未定义all-zero strobe。 | 全0为legal no-op且仍返回B；非0partial进入atomic ECC RMW；HIPI bulk只接受full strobe。 | Strobe class regression和no-RMW-on-zero assertion。 |
| AXI-AUD-010 | high | Error read是否返回完整beat、BVALID/RVALID是否依赖READY未定义。 | Error read返回全部beats；B/R VALID不能等待READY且stall稳定。 | Complete-error-burst和stability assertions。 |
| AXI-AUD-011 | high | AXI4-Lite只写no-ID/no-posted，未定义global outstanding、half transaction、strobe/error。 | One global operation、无read/write并发、AW/W同owner/epoch配对、quiescent handover和确定error map。 | Half-transaction handover、doorbell strobe、R/B stall tests。 |
| AXI-AUD-012 | medium-high | 写成“五channel不能独立CDC”，容易误解为不能使用per-channel FIFO。 | Per-channel async FIFO可用，但协议上下文必须端到端完整，destination处理任意AW/W skew。 | FIFO order/epoch/association formal和CDC static checks。 |
| AXI-AUD-013 | medium | `qos_class`易被误认为`AxQOS` wire priority。 | `AxQOS=0`；project traffic class只用于scheduler/accounting。 | Signal constant和naming audit。 |
| AXI-AUD-014 | high | 未清楚区分unsupported shape与malformed manager。 | Supported-but-illegal shape在accepted transaction上返回SLVERR；VALID instability/bad WLAST/ID reuse走protocol fail-stop。 | Negative classification matrix。 |
| AXI-AUD-015 | high | Verification列表缺少one-active-W、complete error、width conversion和AXI-Lite handover。 | 建立分层Verilator+C++、SVA、formal和CDC/RDC closure matrix。 | Test/coverage/waiver/report traceability。 |

## 4. 统一 AXI4 data profile

### 4.1 Interface 与 topology

| Field | Frozen baseline |
|---|---|
| Fabric | `axi_mem_fabric_2m1s` |
| Managers | M0 GPGPU adapter；M1 HIPI bulk adapter |
| Subordinate | `dram_stack_controller` |
| Clock/reset | `clk_mem` / `rst_mem_n`；其他域经protocol-aware CDC |
| Data/address/ID | 1024/64/8 bits；address为byte address |
| WSTRB | 128 bits，one bit per byte |
| Transaction slots | 24 shared across read/write，one per legal numeric ID |
| IDs | GPGPU `00..0F`；HIPI `10..17`；`18..FF` illegal |

### 4.2 Legal transaction shape

```text
AxBURST = INCR
AxSIZE  = 3'b111       # 128 bytes per internal beat
AxLEN   = 0..15        # 1..16 internal beats
AxADDR[6:0] = 0
total bytes = 128..2048
no 4 KiB / aperture / region / ownership-boundary crossing
```

Unsupported `FIXED/WRAP/narrow/unaligned/exclusive/locked/atomic/barrier/CMO`不得被静默修正为另一事务。若address已decode且request本身可按AXI完整接收，返回`SLVERR`；若没有target decode，返回`DECERR`。Malformed channel行为不能保证可用RESP完成，按protocol fault处理。

### 4.3 Attributes

| Signal | Value | Reason / restriction |
|---|---|---|
| `AxCACHE` | `0010` | Normal Non-cacheable Non-bufferable；write response来自final destination；允许width conversion所需的modifiable transaction。Project仍禁止跨独立transaction merge和prefetch。 |
| GPGPU `AxPROT` | `001` | Privileged、secure-label、data。仅是internal label。 |
| HIPI bulk `AxPROT` | `010` | Unprivileged、nonsecure-label、data。仅是ingress label。 |
| `AxLOCK` | `0` | 无exclusive/locked。 |
| `AxQOS` | `0` | Fairness由project arbiter完成，不冻结wire priority。 |
| `AxREGION` | `0` | 单DRAM target，无region alias。 |
| `AxUSER` | absent | 不建立不可验证sideband语义。 |

`AxPROT`不能单独授予访问。真实decision同时依赖ingress owner、lifecycle、compatibility、generated address window和buffer ownership；当前项目不因此声称TrustZone或产品安全。

## 5. 五通道 transaction contract

### 5.1 Manager与subordinate依赖

必须满足：

- `AWVALID/WVALID/ARVALID`由manager在payload有效时assert，不等待对应READY；
- VALID为1而READY为0时，payload和控制字段稳定；
- subordinate可以在看到VALID后再assert READY；
- W可以早于AW、同周期或晚于AW；
- `BVALID`晚于AW handshake和最后W handshake，且不等待`BREADY`；
- `RVALID`只响应已接受AR，且不等待`RREADY`；
- B/R payload在backpressure期间稳定。

### 5.2 Write ingress FSM

```text
W_IDLE
  if legal AW handshake:
    capture owner, ID, address, attrs, expected_beats, sink/target, epoch
    -> W_ACTIVE

W_ACTIVE
  accept only owner W
  count each W handshake
  if WLAST before/after expected final beat:
    protocol_fault -> isolate/fail-stop
  if expected final WLAST handshake:
    release W owner
    keep ID transaction slot
    -> W_IDLE

COMMIT/FAIL
  after target commit or deterministic failure:
    assert one B for captured ID
  on B handshake:
    free ID transaction slot
```

这项约束故意不接受多个active AW。它减少AW FIFO、W steering和malformed W recovery空间，同时仍允许前一write在B stall时接受下一write，因为W owner和ID slot分离。

### 5.3 WSTRB

| WSTRB class | Behavior |
|---|---|
| all ones | Full 128-byte line write；每个slice重新编码ECC |
| all zeros | Legal no-op；仍完成burst和B；不读旧line、不RMW、不修改data/check/valid |
| nonzero partial | GPGPU allowlist可进入line-locked slice-level RMW；old-data UE时SLVERR且零partial commit |
| HIPI partial | Baseline不支持；完整吸收source W后SLVERR，不发internal partial write |

### 5.4 Read response

AR handshake建立`owner/ID/address/expected beats/epoch`。Subordinate对每个transaction必须发送恰好`ARLEN+1` beats，最后一拍`RLAST=1`。发生decode/service/ECC error时不能early terminate；host必须根据RRESP丢弃错误数据。Baseline一旦开始某个RID burst即服务到RLAST，不与另一RID做beat interleave。

## 6. ID、ordering 与 memory hazard

### 6.1 ID policy

- GPGPU 16-entry remap保存完整raw `source[15:0]`，不得截断到8 bit。
- HIPI 8-entry context保存source-side ID、transaction type、width-conversion progress和error state。
- Numeric ID在read/write两类中合计只能有一个live transaction。
- Read slot在terminal R handshake释放；write slot在B handshake释放。
- Reset前不得直接清空并复用ID；必须drain或epoch quarantine。

### 6.2 Ordering policy

| Relation | Guarantee |
|---|---|
| Same manager, same ID, read-read | response保持request order |
| Same manager, same ID, write-write | response保持request order |
| Different ID | 可按完整burst重排完成 |
| Read vs write | 无AXI隐含顺序；依赖者等待terminal response或project fence |
| Same/overlapping address | Controller hazard/RMW lock提供比AXI更强的project ordering |
| W data | 按AW acceptance order；baseline只有一个active W burst |

Cross-ID reorder不是要求，而是允许。初版controller可以保守按序实现；但文档和checker不得将跨ID完成顺序固定成协议义务，防止后续bank scheduling优化被误判。

## 7. HIPI 128-to-1024 width conversion

### 7.1 两侧计量

| Parameter | Standard side | Internal side |
|---|---:|---:|
| Data width | 128 bit | 1024 bit |
| Beat bytes | 16 | 128 |
| `AxSIZE` | 4 | 7 |
| Beats | 8..128，multiple of 8 | 1..16 |
| Bytes | 128..2048 | 128..2048 |
| Address | 128-byte aligned | same byte range |
| Burst | INCR | INCR |

Standard-side数值是项目selected profile，仍受HIPI final clause evidence约束；internal数值是项目AXI architecture authority。

### 7.2 Write packing

对每个internal beat `k`：

```text
internal_byte[128*k + j]
  <- source_byte[128*k + j], j=0..127

internal_wstrb[j]
  <- source_strobe_stream[128*k + j]
```

实现上可按8个16-byte source beats顺序写入128-byte assembly buffer。只有第8个source beat到达后才形成一个internal W beat。Source `WLAST`必须位于整个source transaction最后beat；internal `WLAST`位于最后assembled beat。Baseline要求source full strobe，因此正常路径internal `WSTRB`全1。

### 7.3 Read serialization与RESP

一个internal R beat展开为八个source R beats，低地址16 bytes先返回。Internal RRESP复制到对应八拍；如果不同internal beats有不同RRESP，各自只影响其展开的八拍。Source RLAST只出现在整个source transaction最后拍。一个source write映射一个internal write并只产生一个source B，source B等待internal B；不做multi-segment aggregation。

### 7.4 Deferred cases

以下内容删除出baseline：

- 非128-byte alignment；
- 小于一条line或byte count不是128倍数；
- source partial write；
- source transaction大于2 KiB后拆成多个internal bursts；
- 跨segment B aggregation和error precedence；
- unaligned lane steering与partial-line read-modify-write。

如trace证明这些功能必要，必须新profile并同时更新HIPI clause matrix、buffer sizing、response aggregation、RAS、verification和PPA。

## 8. AXI4-Lite control contract

| Field | Baseline |
|---|---|
| Topology | one `ctrl_ingress_mux` master -> GPGPU command CSR + system CSR；可选 `SYSDBG_ACCESS` 仅在 TEST/authorized DEV 作为受限 ingress，TAP-local `SAFE_STATUS` 不发 AXI request |
| Width | 32-bit data、64-bit byte address、no ID |
| Outstanding | one accepted operation globally；read/write不同时outstanding |
| Write | AW/W独立到达，在同一owner/epoch配对；no posted write |
| Handover | HIPI/`SYSDBG_ACCESS`只在无AW-only、W-only、B、AR、R context和pending side effect时切换；`LOCKED` 不进入 owner set |
| Alignment | 32-bit word aligned |
| WSTRB | generated SystemRDL定义；doorbell和side-effect register要求`1111` |
| Error | unknown=`DECERR`；known unauthorized/unaligned/RO-write/unsupported-strobe=`SLVERR` |
| Authorization | owner+lifecycle+address allowlist；AxPROT不是单独authority |
| Address aperture | only `[0x4000_0000,0x4000_5000)`；保留完整64-bit PA到full decode，任何high-bit/prefix/page/offset miss禁止alias |
| Slave ownership | page 1 (`0x4000_1000`)仅GPGPU command slave；pages 0/2/3/4仅system slave；一个write的accept/side-effect/BRESP不得跨slave拆分 |
| Register semantics | 32-bit little-endian；RO/RW/WO/W1C/W1S/write-pulse由SystemRDL定义；reserved bits RAZ/WI；completion/fault/audit禁止clear-on-read |
| Atomic value | first-fault 64-bit address、64-bit counters与跨域状态使用stable snapshot/sequence后读LO/HI；不得跨epoch torn read |
| Disruptive action | reset/retrain/reinitialize write先完成B handshake，再由pending sequencer执行；duplicate sequence无第二次side effect |

AXI4-Lite的one-operation限制是项目复杂度选择，不是协议固有限制。它保证无ID情况下的response correlation、authorized `SYSDBG_ACCESS` handover和side-effect审计可证明。

Full decode至少等价于`PA[63:32]==0 && PA[31:16]==16'h4000 && PA[15:12] inside {0..4}`，但RTL应由`address_map.yaml`生成base/size comparator而非手写低位case。页内offset再由SystemRDL生成；先截断到32位、只比较`PA[15:12]`或把`0xFFFF_FFFF_FFFF_FFFF`写成end-exclusive均会形成alias/off-by-one，属于blocking fault。

## 9. Error、reset 与 watchdog

### 9.1 Response map

| Cause | External response | Internal evidence |
|---|---|---|
| No target decode / generated hole | `DECERR` | address、owner、ID、epoch |
| Firewall/lifecycle/ownership deny on known target | `SLVERR` | policy rule与activity/lifecycle state |
| Unsupported size/burst/alignment/attribute/strobe | `SLVERR` | offending fields |
| Disabled/init-incomplete target | `SLVERR` | target state/init status |
| ECC UE、invalid read、RMW abort、DRAM/refresh/thermal failure | `SLVERR` | syndrome、DPA、bank、operation和fault class |
| Exclusive success | unsupported；不产生`EXOKAY` | capability remains false |
| Manager channel violation | 不保证RESP；isolate/fail-stop/reset | channel snapshot与protocol assertion ID |

External RESP只有2 bit，不承担细分诊断。First-fault必须保存cause，避免软件把所有`SLVERR`解释成同一问题。

### 9.2 Reset sequence

1. Stop new launch、AR和AW allocation。
2. Keep existing owner/ID/epoch context。
3. Drain transactions that can complete legally。
4. If a well-formed request can still satisfy all beats, return complete error response as policy permits。
5. Otherwise isolate interface, latch fault and coordinate domain/system reset。
6. Increment epoch, converge async FIFOs, quarantine all late responses。
7. Re-open only after clock/reset/compatibility/memory-init gates pass。

禁止在reset时直接清零scoreboard然后复用ID。AXI reset不会自动保证in-flight transaction对peer可恢复，项目必须在isolation和epoch层解决。

TAP 的 Test-Logic-Reset、可选 `TRST_n` 或 instruction change 只允许清除 TAP-local state 与尚未被 `clk_sys` 接受的 request staging。请求一旦在 AXI4-Lite ingress 完成 protocol acceptance，其 completion、error、side effect 与审计由 `clk_sys` owner/epoch 负责；TAP reset 不得制造 timeout、early response、silent abort 或重复执行，owner handover必须等待该 context 关闭。

### 9.3 Watchdog

AXI没有protocol timeout。Project watchdog可以检测manager W stall、target service stall、CDC/link loss或controller hang，但动作必须分两类：

- **Legally completable**：read仍可发送全部beats，或write已经接受全部W，返回`SLVERR`并保留normal channel dependency。
- **Not legally completable**：隔离、fail-stop、coordinated reset和out-of-band status；不得伪造B/R completion。

## 10. CDC、timing 与 physical closure

### 10.1 CDC

HIPI AXI在`clk_hipi <-> clk_mem`间可为AW/W/B/AR/R各设async FIFO。正确性条件不是“五channel一起跨越”，而是：

- 每channel顺序不变；
- VALID payload在stall期间稳定；
- AW/W可产生任意额外skew；
- destination owner FSM按AW context消费W；
- ID、expected beats、LAST、RESP和epoch不丢失；
- 双侧reset convergence前不接新traffic；
- stale generation response不能进入新context。

### 10.2 Timing

每个interface不得有input-to-output combinational path。1024-bit data、128-bit strobe、READY fanout、owner mux和CDC FIFO必须在`wide_datapath_pipeline_budget.yaml`中逐channel记录register slice、depth、latency和physical owner。增加pipeline stage时同步更新performance和system-watchdog accounting，但不能改变protocol dependency。

### 10.3 Liveness

AR/AW two-requester round-robin按eligible opportunity定义：若两个requester持续VALID，target可接受且资源可分配，则任一requester在最多两个eligible grant opportunities内获grant。Downstream stall、reset/isolation和unfinished W owner不计机会。

Formal liveness必须显式假设project-owned manager在AW接受后最终提供全部W、response receiver最终拉高READY、DRAM model最终complete/escalate，以及operational proof中reset不永久assert。没有这些assumption时不得给出伪造的绝对cycle bound。

## 11. Verification closure

### 11.1 Tool policy

验证工具固定为Verilator + C++、SystemVerilog assertions、formal apps、CDC/RDC static analysis和lint。项目明确不用cocotb。Arm assertion guide用于覆盖分类，不代表assertions已经运行。

### 11.2 Required matrix

| Domain | Required stimulus/property | Pass condition |
|---|---|---|
| VALID/READY | 每channel独立stall；VALID先/READY先/同周期 | Payload稳定、无combinational dependency、无drop/duplicate |
| AW/W | W-before-AW、AW-before-W、simultaneous、dual-master contention | One active W；owner正确；无interleave |
| WLAST | early、missing、late、extra beat | Protocol fault；无early B或silent repair |
| B | BREADY long stall、多个writes等待B、wrong BID | Exactly one B；ID只在handshake后free；wrong/stale fatal |
| R | 1..16 internal beats、RREADY stall、error on first/middle/last beat | Exact count和RLAST；error不short；no beat interleave |
| ID/order | all 24 IDs、read/write same-ID collision、cross-ID bank reorder | One live per ID；same-ID ordered；allowed cross-ID behavior |
| Shape | boundary、unaligned、narrow、FIXED/WRAP、illegal attrs | DECERR/SLVERR分类正确；无target side effect |
| WSTRB | all-one、all-zero、每slice/byte partial、same-line race | Zero no-op；partial atomic RMW；no lost update |
| HIPI width | 8/16/120/128 source beats、backpressure every phase | 8:1 byte/strobe/LAST/RESP exact；one B；full R |
| AXI4-Lite | AW-only、W-only、read/write collision、HIPI/SYSDBG owner switch、LOCKED denial、TAP reset before/after system acceptance、doorbell strobe | One operation；no half-context handover；LOCKED no bus request；accepted operation不被TAP reset中止；exactly-once side effect |
| CDC/reset | reset/clock loss at AW-only、W-active、commit、B/R stall | Epoch isolation、no stale response、no fabricated completion |
| Progress | dual saturation、W owner stall、read progress、DRAM stall | Opportunity fairness；assumptions和non-opportunity周期可追踪 |

### 11.3 Assertion families

至少生成以下project assertions：

```text
AXI_VALID_PAYLOAD_STABLE(channel)
AXI_MANAGER_VALID_INDEPENDENT_OF_READY(channel)
AXI_ONE_ACTIVE_W_OWNER
AXI_W_ACCEPT_ONLY_OWNER
AXI_WLAST_EXACT_EXPECTED_BEAT
AXI_B_AFTER_AW_AND_FINAL_W
AXI_EXACTLY_ONE_B_PER_AW
AXI_R_EXACT_BEAT_COUNT_AND_RLAST
AXI_ERROR_DOES_NOT_TRUNCATE_R
AXI_ONE_LIVE_CONTEXT_PER_NUMERIC_ID
AXI_SAME_ID_ORDER
AXI_NO_R_BEAT_INTERLEAVE
AXI_DECERR_ONLY_FOR_DECODE_MISS
AXI_NO_ID_REUSE_BEFORE_TERMINAL_HANDSHAKE
AXI_EPOCH_REJECTS_STALE_RESPONSE
AXIL_ONE_GLOBAL_OPERATION
AXIL_NO_OWNER_SWITCH_WITH_HALF_TRANSACTION
HIPI_AXI_WIDTH_CONVERSION_BYTE_EXACT
WATCHDOG_NO_EARLY_B_NO_SHORT_R
GPGPU_NO_AXI_ERROR_TO_SUCCESS_D
```

## 12. Downstream artifact与gate责任

不因本AXI专项单独增加73项规范工件数量。已有工件需要吸收本次contract：

| Artifact | Required AXI content | Gate |
|---|---|---|
| `gpgpu_tl_to_axi_adapter_contract.md` | raw truth table、source remap、AxSIZE/mask、GPGPU error fail-stop | G2/G4 |
| `source_id_remap_contract.md` | 16+8 pools、one-live-across-read/write、release/epoch | G2/G3 |
| `dual_axi_fabric_contract.md` | topology、attributes、fairness、error map、AXI4-Lite one-operation | G2/G3 |
| `axi_channel_ownership_and_burst_contract.md` | five-channel dependency、one-active-W、complete error、no R interleave | G2/G3 |
| `wide_datapath_pipeline_budget.yaml` | per-channel register/FIFO/depth/latency/CDC/physical owner | G3 |
| `traffic_matrix.yaml` | GPGPU16、HIPI bulk8、AXI-Lite1分开计量；watchdog不是protocol timeout | G2/G3 |
| `hipi_paif_cpif_data_type_and_width_contract.yaml` | 16-byte source/128-byte internal、8:1、LAST/RESP/strobe | G2/G4 |
| `dram_stack_controller_contract.md` | 24 shared slots、owner/queue/R buffer、error/ECC/RMW | G2/G3 |
| `system_registers.rdl` | AXI-Lite strobe、side effect、error/audit和owner visibility | G2/G3 |
| `requirement_traceability.yaml` | SYS-015/022/028/046/047/051/052/055/062/064到test/assertion/report | G2/G4 |

`G4_READY_FOR_RTL`前必须关闭raw A/D truth table、final HIPI P2 width/attribute条款、AW/W/ID/RESP contract、CDC depth/reset epoch、read-return buffer、AXI4-Lite CSR strobe语义和所有blocking assertions。任何下游旧projection继续使用“deny always DECERR”“16 HIPI beats=2 KiB但未写side”“不能等待另一channel VALID才READY”均视为stale gate failure。

## 13. 本轮删除或收敛的信息

- 删除含糊的`HIPI_BULK_MAX_AXI_BEATS=16`，改为internal与standard-side两个命名空间。
- 删除“subordinate不能等待另一channel VALID才assert READY”的错误约束。
- 删除“所有deny都返回DECERR”，建立DECERR/SLVERR分类。
- 删除“完全不做cross-ID reorder”，改为不做R beat interleave但允许burst-level completion reorder。
- 删除AXI watchdog可任意“error completion”的暗示，禁止early B/short R。
- 删除跨transaction write combining；只保留同一HIPI transaction内的8:1 packing。
- 删除AxQOS与project scheduler class混用；wire `AxQOS=0`。
- 删除HIPI partial-line/unaligned/multi-segment conversion和response aggregation配置，保留新profile晋级条件。
- 删除AXI4-Lite read/write并发自由度，收敛为one global operation。
- 删除可配置`gpgpu_mem_window_base`与低位page-only decode；冻结DRAM identity map、五页control full-decode和65-bit no-wrap end-exclusive检查。
- 删除无RTL消费路径的ASID/GDS可写CSR、绑零instruction counter、generic poison/lane-repair和`FABRIC_TIMEOUT`能力；保留真实wrapper/RAS/progress-watchdog来源。
- 保留24 shared slots、32-entry memory-op queue seed、GPGPU16/HIPI8 ID预算、4 KiB规则和raw truth-table blocker，不因文档重写漂移。

## 14. Open items

| Open item | Owner | Required evidence | Fail criterion |
|---|---|---|---|
| `OI-AXI-001` | gpgpu_wrapper_owner | raw opcode/address/size/mask/D truth table与directed RTL regression | raw size直连AxSIZE、unsupported request误发AXI、error伪装success D |
| `OI-AXI-002` | interconnect_owner | one-active-W RTL/FSM、ID/owner/response formal、dual-master stress | W错配、ID提前free、early B、short R |
| `OI-AXI-003` | d2d_architect | final HIPI P2 clause/table与8:1 converter profile | source beat/length/attribute与正式文本冲突 |
| `OI-AXI-004` | memory_architect | 24-slot admission、R return depth、B/R buffering、ECC/RMW integration | R backpressure overflow、all-write deadlock、partial commit |
| `OI-AXI-005` | control_security_owner | AXI4-Lite full 64-bit page decode、owner/half-transaction、SystemRDL access/strobe/snapshot和error map | high-bit/page alias、owner handover drop/duplicate、doorbell torn side effect、disruptive action早于B handshake |
| `OI-AXI-006` | clock_reset_owner | per-channel CDC depth/order/epoch、reset/watchdog proof | AW/W association丢失、stale response进入新epoch、synthetic completion |
| `OI-AXI-007` | verification_owner | SVA/formal/Verilator+C++ matrix、coverage和waiver DB | 只跑smoke test或把assertion guide当通过证据 |
| `OI-AXI-008` | physical/performance_owner | 500 MHz pipeline、READY fanout、1024-bit mux、FIFO/PPA和latency report | 未闭合timing仍宣称500 MHz或38.4 GB/s achieved |

这些AXI open items可在下游`open_item_ledger.yaml`中映射到已有领域OI，避免新增第二套authority ID；本表是审计索引。

## 15. 检索记录与来源评价

检索日期：2026-07-14，地址/CSR补充复核于2026-07-15。查询目标包括AXI channel dependency、W-before-AW、B/R response dependency、burst/4 KiB/WSTRB、ID/order、response code、AXI4-Lite、full address decode、SystemRDL access/side effect、width conversion、async clock conversion和ECC partial-write RMW。

| Source | 类型/版本 | 采用内容 | 限制 |
|---|---|---|---|
| [Arm AMBA AXI and ACE Protocol Specification IHI 0022H](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf) | Primary official specification，Issue H | A3.1 no combinational path/reset；A3.3 channel dependency/W-before-AW/B/R；A3.4 burst/WSTRB/RESP；A4 attributes；A5 ID；A6 ordering；B1 AXI4-Lite | 不定义本项目topology、ID pool、one-active-W或DRAM geometry |
| [Arm AMBA 4 AXI4 Protocol Assertions User Guide DUI 0534B](https://developer.arm.com/documentation/dui0534/b/DUI0534B_amba_4_axi4_protocol_assertions_ug.pdf) | Primary official verification guide | Channel/burst/ID assertion completeness与命名参考 | 不表示project assertions已实现或通过 |
| [AMD PG059 Width Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion) | Official vendor IP documentation | 32..1024-bit upsize/downsize、pack/serialize、byte-range/length formulas | AMD IP实现和256-beat behavior不是HIPI标准authority |
| [AMD PG059 Clock Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Clock-Conversion) | Official vendor IP documentation | Async mode按channel FIFO、system clock constraint和latency trade-off | 不证明project CDC bridge或MTBF closure |
| [AMD PG276 AXI Considerations](https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations) | Official vendor memory-controller documentation | ECC下undersized/unaligned write的RMW与performance caveat | 不复制HBM topology、width或timing到本项目 |

### Retrieval log

```yaml
retrieval_log:
  task: "audit every AXI-related architecture plan in gpgpu_chiplets idea"
  date: "2026-07-14"
  queries:
    - "Arm IHI0022H AXI channel dependencies W before AW BVALID WLAST"
    - "Arm IHI0022H 4KB burst early termination WSTRB response codes"
    - "Arm IHI0022H AXI ID response ordering different IDs read write"
    - "Arm AXI4 protocol assertions DUI0534B"
    - "AMD PG059 AXI width conversion 128 1024 packing serialization"
    - "AMD PG059 AXI asynchronous clock conversion channel FIFO"
    - "AMD PG276 AXI ECC partial write RMW"
  sources_checked:
    - title: "Arm AMBA AXI and ACE Protocol Specification IHI 0022H"
      type: standard
      status: used
      reason: "normative protocol authority"
    - title: "Arm AMBA 4 AXI4 Protocol Assertions User Guide"
      type: manual
      status: used
      reason: "official assertion taxonomy"
    - title: "AMD PG059 Width Conversion and Clock Conversion"
      type: manual
      status: used
      reason: "official engineering cross-check"
    - title: "AMD PG276 AXI Considerations"
      type: manual
      status: used
      reason: "ECC partial-write RMW cross-check"
  gaps:
    - "HIPI current final P2 clause/table text is not archived in the project evidence set"
    - "GPGPU raw opcode/size/mask/D truth table is not closed"
    - "AXI adapter/fabric/controller/CDC RTL and formal evidence do not yet exist"
    - "read-return/response buffer depth and 500 MHz physical closure are open"
```

## 16. Remaining uncertainty

协议规则和本轮文档纠错的置信度为high；项目实现合同的可行性置信度为medium，因为RTL、formal、buffer sizing、CDC/RDC和physical evidence尚未产生。尤其不能从本文推断：

- frozen GPGPU所有raw transaction都已证明可映射single-beat AXI；
- HIPI final standard已确认8..128 source-beat profile；
- 24 slots、one-active-W和no-R-interleave满足P0/P1性能；
- DRAM controller能在任意R/B backpressure下无损工作；
- watchdog/reset能在所有phase有界恢复；
- 500 MHz或38.4 GB/s sustained target已经实现。

下一步应由73项source set重新生成新的PRD/arch_spec/MAS，并将本轮AXI合同逐字段投影到interface、FSM、assertion、test和report；旧downstream projection在semantic diff通过前继续保持stale/non-authoritative。
