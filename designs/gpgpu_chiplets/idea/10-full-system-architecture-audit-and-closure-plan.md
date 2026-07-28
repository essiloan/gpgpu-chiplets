---
title: "GPGPU Chiplets 全系统架构审核、纠错与证据关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-14
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 11
claude_code_load_id: CC-LOAD-11
claude_code_load_class: required-informative-audit
claude_code_previous: 09-hipi-architecture-audit-and-closure-plan.md
claude_code_next: 11-clock-domain-architecture-audit-and-closure-plan.md
confidence: high-for-local-rtl-facts-medium-for-unimplemented-system-contracts
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - area/gpgpu
  - concept/architecture-evidence
  - concept/interface-contract
  - concept/fault-containment
  - status/design-relevant
---

# GPGPU Chiplets 全系统架构审核、纠错与证据关闭计划

> **Claude Code load marker | CC-LOAD-11 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-10 | HIPI Audit](09-hipi-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-12 | Clock-Domain Audit](11-clock-domain-architecture-audit-and-closure-plan.md)。读取动作：装载 server RTL 事实、跨域冲突和关闭计划，并始终服从 CC-ENTRY-ARCH、CC-LOAD-01..08 与参数 source authority。

## 0. 审核结论

本文件记录 2026-07-14 对 `designs/gpgpu_chiplets/idea` 全系统规划的逐域审核。它解释纠错依据、证据强度和关闭条件，不覆盖 `gpgpu-chiplets.md`、`00..07` 与 `SYS-001..SYS-081` 的规范权威。

本轮得到六项必须进入系统基线的结论：

1. **Ventus 实例事实必须来自受控生成投影。** 当前 `rtl/gpgpu/filelist.f` 是285个唯一source/module，不是历史记录中的287。Server Chisel/Scala是source authority；通过compile、manifest/hash、Verilator lint和C++ model build的SV tree及四类manifest共同构成integration-instance projection。二者不一致时阻断`G0_ENTRY/G4_READY_FOR_RTL`，按`16-full-system-integration-consistency-audit-and-closure-plan.md`联合修正并原子再生成。
2. **当前 raw D 不能表达 AXI error。** D 端口没有 `denied/corrupt/error/poison`，`io_out_d_0_ready` 恒为 1；不得把 `SLVERR/DECERR` 包装成看似成功的 raw D response。GPGPU fault baseline 必须是 wrapper first-fault、launch/request gate、downstream drain、epoch quarantine 和 synchronous core reset。
3. **raw `size` 不是 AXI `AxSIZE`。** 当前 A `size[6:0]` 是项目内部字段；D `size/param` 未被 core 消费。1024-bit AXI single beat 的 `ARSIZE/AWSIZE` 必须固定为 `3'b111`，而不是透传 raw size。raw opcode/address/mask/D-response truth table 是 `G4` blocker。
4. **现有 raw counter 不能支撑 KPI。** `io_inst_cnt_0/1` 在当前 SV 中绑零；`io_cycle_cnt[19:0]` 是 trace 输入。有效性能证据必须由 wrapper-owned 64-bit counter、trace 和 benchmark report产生。
5. **reset 与 DFT/PPA claim 需要降级到真实证据边界。** 冻结 core 使用 active-high synchronous reset；project-owned active-low domain reset必须经 wrapper适配。本审核当时只把六scan partitions、8 channels、16 chains/partition、16:1 compression、16-bit FPP与99%/90%降级为planning seeds；后续DFT专项审核进一步确认这些值没有netlist/tester/package依据，已从active architecture删除。`80 mm2/20 W`仍只是PPA planning ceiling。
6. **旧下游投影整体 stale。** 现有 `PRD.md`、`arch_spec` 和 MAS 均早于本 full-system revision；不仅 HIPI 文件失效。它们在全量重新生成和逐字段 diff 前不得作为 RTL authority。

当前结论是 `architecture-entry-reviewed-with-system-evidence-blockers`。这允许重新生成 PRD，不允许直接进入 RTL。

## 1. 证据方法与优先级

### 1.1 审核对象

| 对象 | 用途 | 证据等级 |
|---|---|---|
| `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/**/*.sv` | 当前端口、层级、实例数量、位宽、reset、组合/时序行为 | primary local implementation evidence |
| `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/filelist.f` | 当前编译闭包与 source count | primary local release evidence |
| `/home/s8/Babel/ventus-gpgpu/ventus/src/**/*.scala` | 生成意图、可再生成参数与 source annotations | primary generation evidence |
| `/home/s8/Babel/designs/gpgpu_chiplets/idea/*.md`、JSON、SVG | 当前 architecture intent 与 projection | project normative/informative evidence |
| `/home/s8/Babel/.claude`、`/home/s8/Babel/doc/cadence_harness` | harness gate、stale projection、阶段职责 | process authority |
| 标准组织、官方仓库、官方模型配置 | 外部协议、PDK、test、workload边界 | external primary evidence |

### 1.2 裁决规则

- 当前实例的端口、位宽、reset、层级与单元数量，以当前 SV/filelist/elaboration 为准。
- 参数生成意图与再生成流程，以 Chisel/Scala 为准；但再生成结果必须等价于已审核 SV，不能用 source 设想覆盖实例事实。
- 系统新增 wrapper/fabric/controller 行为，以 `SYS` requirement 和规范正文为准；未实现内容必须标为 `planned`、`modeled`、`target-not-demonstrated` 或 `TBD-blocking`。
- 外部协议只采用标准/官方一手来源。课程资料、旧 wiki、旧下游 projection 和上游示例 adapter只能作为线索或反例。
- HIPI bit-exact 结论继续由 `09-hipi-architecture-audit-and-closure-plan.md` 管理；本文件只审核其系统集成影响。

### 1.3 可复现方法

2026-07-14 执行了下列只读检查：

- `filelist.f` entry、重复项、缺失文件、module declaration 与一模块一文件检查；
- SHA-256 digest；
- Verilator 5.050 `--json-only --top-module GPU` 完整 elaboration；
- 顶层 port、cell、常量绑定、raw A/D connectivity 与 reset event-control scan；
- 2-SM、warp slot、FP lane、L2 MSHR、L1/shared-memory bank 的 elaborated hierarchy计数；
- 上游 `AXI4Adapter.scala` 的 AXI width、AW/W、R/B response和raw D行为审核；
- Markdown/JSON/SVG stale-term 与跨文档一致性扫描。

## 2. 当前 SystemVerilog 实例事实

### 2.1 Release identity

| Evidence | Reviewed value | Interpretation |
|---|---|---|
| `filelist.f` entries | 285 lines、285 unique paths、0 missing | 当前完整 compilation closure |
| source modules | 285 declarations、285 unique names、one module/file | source-level module count=285 |
| Verilator AST | 285 design modules；parser summary 286 including compilation unit | 不得把 compilation unit计为 source module |
| `filelist.f` SHA-256 | `6413c4980c874408cc2e7b6ac6e12e3b7bf7780ecb449363bfe4ef8ddac850e7` | G0/G4 identity input |
| `top/GPU.sv` SHA-256 | `553a79a841816f8876e39c266f092a8d80bb34c9732184a91bda7202e8971322` | exact top-port/body identity input |
| Verilator | 5.050；完整 JSON elaboration exit 0、无 warning | syntax/elaboration evidence only，不证明功能 |

当前 top-level directory partition 为：

| Partition | Module/file count |
|---|---:|
| `top` | 7 |
| `scheduler` | 28 |
| `pipeline` | 57 |
| `cache` | 42 |
| `memory` | 13 |
| `compute` | 57 |
| `support` | 81 |
| **Total** | **285** |

历史 `pipeline=58`、`support=82`、total=287 与当前 tree 不一致，已从 active architecture facts 删除。任何未来 count变化都必须同时给出 commit/digest、生成日志、module diff 与 reason，不允许只改文档数字。

### 2.2 Top hierarchy

当前 `GPU` 直接实例化：

- `CTAinterface` x1；
- `SM_wrapper` x2；
- `Scheduler` x1；
- `SM2clusterArbiter` x1；
- `l2Distribute` x1；
- `cluster2L2Arbiter` x1。

这证明当前实例是 2 SM、单 cluster/L2 scheduling path。每个 SM wrapper包含 CTA-to-warp、pipeline、L1-to-L2 arbiter、instruction cache、data cache和shared memory。Elaborated hierarchy还观察到：

| Fact | SV evidence interpretation | Claim limit |
|---|---|---|
| 8 `PCcontrol`/SM | 8 warp scheduling slots per SM | 不自动证明8 warp持续并发或occupancy |
| 32 scalar FP lanes/SM | vector FP execution lane count | 不自动证明每cycle一个FMA或64 GFLOP/s achieved |
| 16 tensor dot-product blocks x8 multipliers | 与项目4x8x4 shape相容 | 不证明LLM kernel mapping、throughput或精度 |
| 32 L2 MSHR instances | current L2 miss context structure | 不等于system wrapper允许32个AXI outstanding |
| 32 data-cache data-bank instances/SM | current L1D bank structure | 不推导bank conflict-free bandwidth |
| 32 shared-memory banks/SM | current shared-memory bank structure | 不推导kernel实际利用率 |

所有性能推导都必须把“实例数量”“可发射上界”“可持续吞吐”和“workload实测”分开。

### 2.3 Exact top-port contract

`top/GPU.sv:82-128` 给出当前集成端口：

| Port group | Exact current meaning | System consequence |
|---|---|---|
| `clock`, `reset` | single clock；active-high synchronous reset | wrapper适配 `rst_gpgpu_n`，不可宣称 raw core async reset |
| `io_host_req_valid/ready` | decoupled workgroup launch | shadow descriptor + atomic doorbell + field packer |
| host request fields | 19个ports：WG ID32、num_wf4、wf_size6、start_pc32、kernel_asid16、3D size各11、csr32、VGPR total/per-WF各11、SGPR total/per-WF各12、LDS/PDS18、PDS/GDS base/size32、asid16 | Port manifest必须19/19覆盖；仅15个当前有消费路径的字段可由descriptor配置，`kernel_asid/asid/gds_baseaddr/gds_size_total`固定0且不生成writable CSR；`START_PC`另做kernel-text suballocation检查。 |
| `io_host_rsp` | valid/ready + completed WG ID32 only | completion code/fault/launch sequence均由wrapper生成；必须匹配expected WG ID |
| raw A | opcode3、size7、source16、address32、mask128、data1024、param3 | project-local contract；不能凭名称宣称完整 TileLink compliance |
| raw D | opcode3、size7、source16、data1024、param3 | 没有 error/denied/corrupt/poison |
| `io_inst_cnt_0/1` | output32，当前均绑 `32'h0` | 不是有效performance counter |
| `io_cycle_cnt` | input20，只用于trace `$fwrite` | wrapper-owned 64-bit cycle counter可驱动低20位，但KPI读wrapper snapshot |
| `io_icache_invalidate` | input1，fanout到两个SM | 由受权wrapper control产生 |

`top/GPU.sv:1357-1360` 还证明 A `param` 恒零、D `ready` 恒 1、两个 instruction count output恒零；`io_out_d_0_bits_size/param` 仅出现在top declaration，未连接到内部 `Scheduler`。这些是 adapter contract的强约束，不是可忽略的优化细节。

### 2.4 Raw A/D semantics blocker

当前 tree 只允许冻结以下**结构事实**：

- 1024-bit payload与128-bit byte mask；
- 16-bit source必须完整保存；
- 32-bit raw byte address只在`[31:30]==0`时zero-extend为30-bit DPA/system PA；不保留可配置base；
- request侧可backpressure；response侧core ready恒高；
- A `param=0`；D无error signaling；
- normal/flush path观察到的raw size并不等价于AXI size encoding。

在 directed RTL regression完成前，不得声称所有opcode、size、address offset与mask组合的语义已经冻结。73项规范工件中的 `gpgpu_tl_to_axi_adapter_contract.md` 必须在 `G4_READY_FOR_RTL` 前冻结以下真值表；验证 flow 可从该规范工件生成 `gpgpu_raw_memory_contract.yaml` 作为机器可读派生投影。该 YAML 不增加规范工件计数，也不得反向覆盖 Markdown authority：

```yaml
request_classes:
  - raw_opcode
  - observed_raw_size
  - address_alignment_and_offset
  - read_or_write
  - mask_legality
  - expected_raw_d_opcode
  - expected_source_return
  - data_significance
axi_mapping:
  data_width_bits: 1024
  single_beat_axlen: 0
  single_beat_axsize: 7
  write_strobe_width: 128
error_policy:
  raw_d_error_field: absent
  policy: wrapper_fail_stop_drain_epoch_quarantine_synchronous_core_reset
```

测试必须覆盖 normal hit/miss/refill/writeback、partial mask、unaligned/illegal stimulus、source reuse/backpressure、R/B error、reset-with-outstanding和late response。只有被当前 core真实接受/产生的组合才能进入allowlist。

### 2.5 Reset implementation fact

全 285-file scan未发现 asynchronous reset event-control；观察到164个 `always @(posedge clock)` block，122个文件包含 `if (reset)`。因此：

- raw core reset按active-high synchronous处理；
- top-level `por_n`与domain reset仍可采用async-assert/sync-release policy，但core adapter只能在`clk_gpgpu`有效时同步assert/deassert `GPU.reset`；
- 若系统要求在clock loss时立即隔离，必须由wrapper isolation/launch gate完成，不能依赖core register异步清零；
- reset sequence必须先保证对应source clocks稳定，再释放domain/core reset和traffic enable。

## 3. 系统纠错决策

### 3.1 新 GPGPU-to-AXI adapter

上游 `/home/s8/Babel/ventus-gpgpu/ventus/src/axi/AXI4Adapter.scala` 不能直接作为项目 adapter：

- `GPGPU_top.scala:117/139` 当前把它配置为32-bit address、64-bit data；项目合同是64-bit system address、1024-bit AXI data；
- `AXI4Adapter.scala:65-88` 的AW/AR和burst转换针对64-bit AXI分拍；
- `:145-159` 对write capture/W channel的组合需要重新证明partial write和AW/W独立握手；
- `:164-172` 明确忽略 `RRESP/BRESP`，并无条件生成 `AccessAck/AccessAckData`；这与项目fault containment冲突。

项目必须新建1024-bit adapter，遵循Arm AXI4规则：AW/W channel无固定相对时序，W可早于AW；manager的VALID不能等待READY且stall时payload稳定；B response在AW和expected final W均被接受后产生且不能等待BREADY；read error仍返回完整beat count；burst不得跨4 KiB；128-byte beat用`AxSIZE=0b111`。项目进一步采用one-active-W-burst、24个跨read/write共享ID slots、same-ID order、cross-ID burst-level completion reorder、no-R-beat-interleave和明确DECERR/SLVERR map。这些规则来自Arm `IHI 0022H` A3.3/A3.4/A5/A6及项目复杂度收敛，不能从旧adapter行为反推。

### 3.2 Requester-aware fault containment

| Requester | Error-visible mechanism | Required containment |
|---|---|---|
| external host through HIPI/AXI | `RRESP/BRESP`、management first-fault | 对accepted well-formed transaction完成完整AXI error response：read保持beat count，write等到expected WLAST；decode miss=`DECERR`，known-target fault=`SLVERR`；保持control/status可读 |
| local management AXI-Lite | `RRESP/BRESP` + audit | one global operation；unknown=`DECERR`，known-target policy/shape/strobe fault=`SLVERR`；不posted、不silent drop |
| frozen GPGPU raw A/D | no raw error bit | stop new launch/request acceptance；invalidate active launch；record first-fault；drain/terminate project-owned downstream contexts；epoch-quarantine late response；synchronously reset core |
| DRAM model internal | syndrome/status | route to requester policy above；faulted inference output永不valid |

禁止策略：

- 把AXI error response改写为normal raw D opcode；
- 向不存在的poison位写值；
- 在failed read后返回全零/旧数据并标记完成；
- 未排空/隔离迟到response就清空scoreboard并复用ID；
- 宣称core有halt/kill/single-step接口。

精确“failed transaction是否永不返回raw D、何时assert core reset、write已部分提交时如何标记buffer”的状态机仍需formal/MAS关闭；在此之前是`TBD-blocking`，但上述禁止项已经规范冻结。

### 3.3 Host completion与telemetry

raw host response只有WG ID，没有error/status。Wrapper completion必须至少记录：

- active `launch_sequence`；
- expected/returned WG ID和match status；
- wrapper completion/fault code；
- result byte count/integrity status；
- wrapper 64-bit cycle、memory request/response/stall/error snapshot；
- first-fault reference与reset epoch。

正常完成要求matching WG ID、no fatal fault、all required contexts drained和result fence。任何raw host response都不能覆盖已锁存的fatal wrapper fault。`io_inst_cnt_0/1`只有在未来SV不再绑零且有counter validation manifest后才可升级为capability。

### 3.4 Boot与firewall

正确boot不允许先开放doorbell再释放core，也不允许在后期才启用default-deny：

```text
POR
  -> firewall/default-deny active
  -> ADDRMAP_V1 full 64-bit decode/high-bit/page-owner self-check
  -> required source clocks stable
  -> clk_sys reset release + lifecycle/policy model
  -> HIPI sideband/profile check + training/U0 management
  -> in-band identity/ABI/build compatibility
  -> clk_mem reset release + DRAM ECC-valid init or verified preload; optional repair-profile/BIST
  -> clk_gpgpu wrapper reset release + synchronous GPU.reset deassert
  -> OPERATIONAL
  -> fixed apertures + command/bulk/doorbell enable
```

任何失败都保持data plane closed，并通过JTAG、已选link-local status或U0 allowlisted management中仍可用的路径暴露first-fault。

Local system controller在该流程中只是无firmware的fixed-function FSM/sequencer；它不通过AXI隐藏访问DRAM，也不提供runtime clock、address-base或raw reset寄存器。Software-visible activity state只保留`RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY`，boot步骤不是另一套状态编码。

### 3.5 DFT与multidie test

IEEE 1149.1-oriented TAP、dedicated compressed scan、IEEE 1687-oriented instrument network、per-instance memory test与IEEE 1838-2019-referenced multidie access是不同层级。当前可以冻结test capability boundary和需要的collateral，不能冻结未经综合/insertion/provider支持的规模，也不能由标准引用推导compliance。

2026-07-15 DFT专项审核 [15-dft-jtag-test-architecture-audit-and-closure-plan.md](15-dft-jtag-test-architecture-audit-and-closure-plan.md) supersede本节的规模seed：

| Historical item | Current disposition | Reintroduction evidence |
|---|---|---|
| Six planning partitions | deleted | post-synthesis clock/reset/power/physical/hierarchy partition report |
| 8 external channels | deleted | package pad + ATE channel/memory/frequency + test-time/power budget |
| 16 chains/partition、16:1 | deleted | immutable inserted-netlist chain/compression/route/hold report |
| 16-bit project FPP/fixed chain | deleted | supplier/package topology、microbump/routing/test-time sizing与IEEE 1838 collateral |
| stuck-at>=99%、transition>=90% | deleted | first ATPG baseline、named denominator、quality/yield/cost owner与accepted threshold |
| PRBS10/lane repair/missing-die bypass | prohibited | selected HIPI/PHY/repair capability；missing die本身永远不能执行bypass |
| IEEE 1149.1/1500/1687/1838 compliance | not claimed | implementation、actual BSDL/CTL/ICL/PDL/provider collateral、patterns、retarget和验证 |

没有IEEE 1687 ICL/PDL/network DRC/retarget evidence时使用“project instrument network”，不宣称IJTAG compliance。Frozen GPGPU source不自动从scan denominator排除，须先评估netlist/hierarchical DFT。

### 3.6 ASAP7、PPA与package

ASAP7是predictive PDK。`80 mm2/20 W`是project planning ceiling，`72 mm2/18 W`是implementation planning target；两者都不证明2.0 ns closure、power feasibility、thermal feasibility或production silicon。

必须分别标记：

- logic-die standard-cell implementation：measured/estimated/unknown；
- frozen GPGPU hierarchy：hierarchical synthesis report；
- wrapper/fabric/HIPI/controller/DFT：residual budget；
- DRAM arrays、base/data die、TSV/package、PHY/PLL：blackbox/not counted，不能按零面积或零功耗；
- corner/voltage/temperature/activity、clock tree、IR/EM、thermal/SI/PI：named evidence only。

`38.4 GB/s` 是synthetic target；`64 GFLOP/s`是条件性issue-width ceiling；都不是achieved KPI。

## 4. 跨域系统不变量

| Invariant | Required proof |
|---|---|
| 单logic die、单frozen GPU、单MEM1G_4H、external host only through HIPI | hierarchy/interface inventory diff |
| GPGPU local memory path不经过HIPI | connectivity/liveness test |
| DRAM PA `[0,0x4000_0000)`、五个CSR页和default-deny hole完整64-bit无alias；LDS `[0x7000_0000,0x7002_0000)`只在core内终止 | generated-map diff、65-bit range proof、high-bit/page/LDS negative test |
| 4个500 MHz domain内部同步、彼此async-by-default | SDC/CDC/RDC与clock-source evidence |
| raw GPU source16不截断；AXI ID在terminal response前不复用 | remap scoreboard assertions |
| GPGPU/HIPI任一write的AW owner保持到expected WLAST，one active W burst；R/B按valid context路由 | AXI protocol assertions/stress |
| buffer DEVICE_OWNED期间host bulk read/write均拒绝 | ownership negative tests |
| raw GPGPU error采用fail-stop/reset，不fabricate success | error injection/formal property |
| firewall从POR默认deny，兼容/init/core release后才开放 | boot/access-state assertions |
| wrapper counters而非raw绑零counter形成KPI | counter validation/trace reconciliation |
| model/PDK/DFT/package claim不超过证据状态 | claim-to-evidence scan |
| Scala regeneration与reviewed SV一致 | deterministic hash/structural/equivalence gate |

## 5. 新增关闭项

| ID | State | Owner | Close-by | Required evidence | Fail criterion |
|---|---|---|---|---|---|
| `OI-GPU-SV-001` | blocking | rtl_release_owner | G0/G4 | 285-entry manifest、hash、top port/hierarchy/partition diff | 287历史值、hash漂移或未解释module变化 |
| `OI-GPU-RAW-001` | blocking | gpgpu_wrapper_owner | G4 | opcode/address/size/mask/D truth table + directed regression | raw size直连AxSIZE、未覆盖partial/flush/error |
| `OI-GPU-ERR-001` | blocking | ras_interconnect_owner | G2/G4 | fault FSM、formal properties、AXI error/reset-with-outstanding tests | fabricated success D、stale response进入新epoch |
| `OI-GPU-RST-001` | blocking | clock_reset_owner | G3/G4 | active-low domain to active-high synchronous core reset adapter、RDC evidence | raw core被误当async reset或clock-loss时无isolation |
| `OI-GPU-PERF-001` | blocking for KPI | performance_owner | G3 | wrapper 64-bit counter spec、validation manifest、trace reconciliation | 使用绑零inst count或20-bit input作KPI authority |
| `OI-DFT-SIZE-001` | blocking for insertion | dft_owner | G3/G4 | synthesis-driven partition/channel/chain/compression/FPP sizing | planning seed被当实现值 |
| `OI-DOWNSTREAM-001` | blocking | architecture_release_owner | before G1/G2 reuse | full PRD/arch_spec/MAS regeneration and semantic diff | 任一旧projection继续作为authority |

## 6. Downstream stale quarantine

本 revision 修改了SV module count、source-of-truth、raw memory error语义、counter能力、reset adapter、boot顺序、DFT sizing状态和PPA claim边界。由于这些内容贯穿SYS/ID/REG/MAS，旧投影必须整体隔离：

1. `PRD.md`、`arch_spec/**`、`mas/**`、`.handoff/**` 标记 `stale/non-authoritative`；
2. 旧文件可以保留历史，但不得合并、下发或被RTL agent读取为当前合同；
3. 从本 `idea/*.md`、`parsed_idea.json` 与73项required source set重新生成；
4. 对 requirement、top port、clock/reset、raw A/D、AXI、DFT、KPI、claim/evidence做逐字段semantic diff；
5. 只有schema、orphan/stale scan、用户gate和review通过后恢复authority。

旧 `arch_spec/SYS/hipi_crc9_reference_generator.md` 的多项式/seed/sequence错误继续按HIPI审核隔离；它不能反向修改本入口。

## 7. Verification acceptance

### 7.1 Static/elaboration

- filelist 285 unique/existing、one module/file、hash match；
- Verilator top elaboration、no unresolved module、top-port manifest match；
- no manual generated-SV mutation；
- Scala regeneration structural/behavioral equivalence；
- no async reset claim inside frozen core；
- no advertised raw halt/kill/single-step/error/valid inst-counter capability。

### 7.2 Protocol and fault

- raw A opcode/size/address/mask/source cross product within allowlist；
- AXI `AxSIZE=7`、1..16 internal beats、attributes/4 KiB legality、W-before-AW/AW-before-W、one-active-W、early/late WLAST、B/R backpressure；
- GPGPU source remap full/empty、ID reuse、reset epoch；
- `SLVERR/DECERR` map、complete read error burst、no B before expected WLAST、DRAM uninitialized read/uncorrectable ECC/partial-RMW abort、system watchdog、unexpected response；
- assertion that no failed AXI transaction generates a raw D classified as successful；
- drain timeout -> fail-stop escalation；late response quarantine；
- WG ID mismatch/stale completion rejection。

### 7.3 Boot/CDC/RDC

- firewall deny from POR；doorbell remains disabled before core release；
- every source clock stable before corresponding reset release；
- active-high synchronous core reset adapter waveform；
- four async-by-default domain CDC/RDC static checks；
- reset during every outstanding phase；management/JTAG visibility under failure。

### 7.4 KPI/physical/DFT

- wrapper 64-bit counter saturation/overflow-sticky、snapshot与cross-domain coherence；
- 5 warmup +30 measured runs with build/model/clock/DRAM provenance；
- 38.4 GB/s仅属于`MEM-SEQ-RD` target，其他write/mixed/random/RMW/RAS/thermal profile分别报告；全部workload KPI在证据产生前保持target-not-demonstrated；
- PPA report names hierarchy/corner/activity and lists blackboxes/unknowns；
- DFT plan distinguishes seed, inserted configuration, coverage denominator and compliance status。

## 8. Primary sources consulted

Access date: 2026-07-14.

| Source | Authority/use | Limitation |
|---|---|---|
| [Arm AMBA AXI and ACE Protocol Specification, IHI 0022H](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf) | AXI channel dependencies、4 KiB rule、`AxSIZE=0b111` means 128 B、RRESP/BRESP | 只用于AXI，不赋予raw A/D TileLink compliance |
| [Arm AMBA 4 AXI4 Protocol Assertions, DUI 0534B](https://developer.arm.com/documentation/dui0534/b/DUI0534B_amba_4_axi4_protocol_assertions_ug.pdf) | 官方AXI assertion分类与channel/burst检查参考 | 不替代本项目formal/Verilator运行证据 |
| [AMD PG059 Width Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion) | 官方32..1024-bit pack/serialize与length转换参考 | 不把AMD IP行为或上限写成HIPI标准事实 |
| [Ventus official repository](https://github.com/THU-DSP-LAB/ventus-gpgpu) | 上游项目身份、Chisel生成与Verilator workflow | 当前Babel实例参数仍以本地reviewed SV为准 |
| [OpenROAD ASAP7 repository](https://github.com/The-OpenROAD-Project/asap7) | ASAP7 v1.7与predictive PDK/cell-library定位 | 不证明本设计可流片或PPA closure |
| [IEEE 1149.1 standard page](https://standards.ieee.org/ieee/1149.1/10977/) | TAP/boundary-scan scope与active revision context | 未取得完整标准collateral时不做compliance claim |
| [IEEE 1838-2019 standard page](https://standards.ieee.org/ieee/1838/5073/) | die-centric 3D stack test、pre/post stacking scope | FPP width、wrapper实现与patterns仍属项目证据 |
| [SmolLM2-360M-Instruct pinned config](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct/blob/a10cc1512eabd3dde888204e902eca88bddb4951/config.json) | 项目冻结 revision；Llama、hidden=960、intermediate=2560、layers=32、heads=15、KV heads=5、vocab=49152、max position=8192 | device context=1024及image packing/quantization是项目合同，不是模型仓库默认 |
| [karpathy/tinyllamas pinned tree](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add) | P0 stories15M artifact与MIT license provenance | 不是P1性能证据 |

## 9. Remaining uncertainty

当前仍未证明：raw完整功能真值表、adapter formal correctness、DRAM controller/blackbox实现与exhaustive mapping、AXI return-buffer sizing、ECC/RMW/init/refresh/scrub closure、LLM converter/kernel/runtime、P1 numerical quality、TTFT/TPS、`MEM-SEQ-RD` 38.4 GB/s、500 MHz timing closure、PPA/thermal/package、DFT insertion/coverage、真实DRAM/TSV/PHY、产品security与任何标准compliance。所有这些缺口已保留owner、gate和required evidence；不得由文档完整度替代实现证据。DRAM专项问题与关闭顺序以`12-dram-architecture-audit-and-closure-plan.md`为审计索引。
