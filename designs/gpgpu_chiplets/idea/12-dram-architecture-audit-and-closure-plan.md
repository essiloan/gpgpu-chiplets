---
title: "GPGPU Chiplets DRAM 架构审核、纠错与证据关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-14
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 13
claude_code_load_id: CC-LOAD-13
claude_code_load_class: required-informative-audit
claude_code_previous: 11-clock-domain-architecture-audit-and-closure-plan.md
claude_code_next: 13-axi-architecture-audit-and-closure-plan.md
confidence: high-for-current-rtl-and-logical-arithmetic-medium-for-unimplemented-controller-contracts
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - concept/dram-controller
  - concept/ecc
  - concept/address-mapping
  - concept/refresh
  - status/design-relevant
source_links:
  - "https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/Reliability-Options-Tab"
  - "https://www.intel.com/content/www/us/en/docs/programmable/773264/23-2-1-3-0/initialization-control-register-and.html"
  - "https://ddr-phy.org/"
  - "https://standards.ieee.org/standard/1838-2019.html"
  - "https://github.com/CMU-SAFARI/ramulator2"
  - "https://arxiv.org/abs/1603.00747"
---

# GPGPU Chiplets DRAM 架构审核、纠错与证据关闭计划

> **Claude Code load marker | CC-LOAD-13 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-12 | Clock-Domain Audit](11-clock-domain-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-14 | AXI Audit](13-axi-architecture-audit-and-closure-plan.md)。读取动作：将本文与 [CC-LOAD-04 | DRAM normative contract](03-memory-and-dram-architecture.md)成对装载；legacy、model seed、logical model 与 product memory claim 必须保持分层。

> 本文记录 2026-07-14 对 `idea` 内 DRAM 规划的专项审核证据、错误修正与关闭顺序。规范性结论以 `gpgpu-chiplets.md`、`03-memory-and-dram-architecture.md` 和 `SYS-001..SYS-081` 为准；本文不能覆盖这些 authority，也不表示 controller、stack、PHY、package 或 signoff 已实现。

## 1. 审核范围与方法

### 1.1 范围

本次覆盖：

1. `idea/*.md`、`parsed_idea.json` 与三张 SVG 中的 DRAM topology、capacity、mapping、region、queue、AXI、ECC、scrub、repair、timing、refresh、thermal、DFT、KPI 与 claim。
2. 远端当前 `rtl/dram` 的配置、SystemVerilog VIP 与 testbench，作为 implementation migration evidence。
3. 当前 frozen GPGPU raw A/D interface 和 system AXI ID/outstanding budget，作为 controller ingress 约束。
4. Arm AXI 官方规范、vendor HBM controller 官方文档、DFI Group、IEEE 1838、原始 DRAM simulator 与 reliability research，作为外部设计检查依据。

未执行 controller RTL 重写、Verilator functional regression、formal、CDC/RDC、synthesis、P&R、STA、SI/PI、thermal、DFT insertion 或 package analysis。本文只提升 architecture specification quality；实现状态保持 open。

### 1.2 证据优先级

| 等级 | 证据 | 可支持的结论 |
|---|---|---|
| E0 | 当前服务器 RTL、file hash、端口与行为 scan | 已存在/不存在什么，当前迁移风险 |
| E1 | 项目 normative requirement、address/ID/workload authority | 本项目必须实现什么 |
| E2 | 官方规范、官方 controller文档、原始论文/仓库 | legality、典型机制、验证检查点 |
| E3 | 架构推导与容量算术 | 候选设计；必须被test/schema复核 |
| E4 | 尚未取得的memory/PHY/package collateral | 不得推断；保持 blocker |

## 2. 当前 RTL 迁移基线

审计时远端 `designs/gpgpu_chiplets/rtl/dram` 只有以下对象：

| 文件 | SHA-256 | 直接证据 |
|---|---|---|
| `DRAM_AXI_VIP_config.json` | `5f21c43367fe631f038c24ea2534516b3b72fee3bdd5f0b704684b506978f349` | 旧1024-bit/256 MiB/1 GHz/50-read/20-write配置 |
| `DRAM_AXI_VIP.sv` | `1dad308e3ab6dcfe7fd0d57ff3dd992ae06a6119a6b1d347489fe22fd396d893` | sparse storage、单read+单write context、FIXED/INCR/WRAP；无bank/refresh/ECC |
| `tb_DRAM_AXI_VIP.sv` | `2fe1517de7ba4f99cc9f65510abbb6c5e6cf6d25ff15789c8c4f0e60e56c546a` | testbench backdoor与基础AXI stimulus；不是product ABI |

旧VIP不具备1 GiB/64-bank geometry、ECC check storage、partial-write ECC RMW、valid initialization、refresh debt、scrub、repair、thermal、training或physical PHY。其`force_error`路径尝试改变parameter，不能作为合法runtime fault control。结论是整体替换或深度重构，而不是在旧配置上继续堆参数。

## 3. 审核发现与纠错决策

| ID | 严重度 | 原规划问题 | 纠错后的architecture decision | 关闭证据 |
|---|---|---|---|---|
| DRAM-AUD-001 | critical / prior finding superseded | 先前审核只观察aligned `AxADDR[6:0]=0`，错误地推断`dpa[6:4]`不能是bank identity，忽略一个128-byte beat覆盖`base+0..127`且该字段会在beat内遍历0..7。 | 恢复与server `parameters.scala`一致的striped-bank mapping：`[3:0]`为bank slice内byte，`[6:4]`同时是beat内16-byte chunk和bank-within-group，`[8:7]`layer、`[9]`group、`[19:10]`column、`[29:20]`row；每个full beat跨一个gang的8个bank。 | Exhaustive `2^23` aligned-line bijection + 每line 128-byte lane/bank coverage + inverse encode/decode。 |
| DRAM-AUD-002 | critical | `32/24/8 total/read/write contexts`混合requester ID、AXI transaction table与scheduler queue；8 write slots不能表达合法24-ID all-write流量。 | 24 shared/dynamic AXI slots；32-entry memory-op queue仅为seed；read-return与maintenance reserve单独推导。 | AXI slot/ID assertions、all-read/all-write/mixed/R-stall trace、queue sizing report。 |
| DRAM-AUD-003 | high | 声称controller ECC，却只描述`rdata+ecc_status`，没有check-bit存取路径。 | Logical native interface增加`wcheck[71:0]`/`rcheck[71:0]`；1024 bits只计user payload。 | Encode/store/read/decode end-to-end test；interface/MAS/RTL port diff。 |
| DRAM-AUD-004 | critical | Partial `WSTRB`与full-slice ECC并存，却没有原子RMW和同line hazard policy。 | Partial write执行line-locked read-check-modify-encode-write；old-data UE禁止commit。 | Mask-class、same-line race、UE-on-old-data、no-lost-update assertions。 |
| DRAM-AUD-005 | high | 未定义ECC-valid initialization；sparse storage可能把uninitialized read静默当零。 | Zero-init必须计算valid ECC，或preload携带digest/format/validity evidence；invalid read返回error。 | Init fence/pass/fail、invalid read、preload ECC与reset/re-init tests。 |
| DRAM-AUD-006 | high | DRAM diagnostic region被用于first-fault，故障/未初始化/reset时不可依赖。 | Controller-local protected first-fault是authority；以coherent snapshot/mailbox导出到`clk_sys`；diagnostic buffer只存副本。 | Atomic/versioned snapshot、clock/reset/fault injection；no-AON claim scan。 |
| DRAM-AUD-007 | high | Memory profile重复冻结`system_pa_base=0`，与全局address map形成双authority。 | `address_map.yaml`唯一生成`DRAM_SYS_BASE`；`parameters.scala`仅保留`ADDRMAP_V1`/base mirror供build-time一致性检查，不得独立配置。 | Sole-authority schema、mirror mismatch build failure、RTL/header/RAL/doc generated diff。 |
| DRAM-AUD-008 | high | 24/48/20/4/3900/32/4096被整体称为frozen product timing。 | 七项均以`*_ModelSeed`语义归入named deterministic profile；4096只控制regression scrub issue，产品scrub仍由full-pass deadline/bandwidth/power约束。 | Cycle assertions、run-manifest profile ID、product-claim stale scan。 |
| DRAM-AUD-009 | high | 固定`2 spare rows/bank`与`1 spare TSV path/slice`，缺少compiler/yield/fuse/package依据。 | Product数量不冻结；仅允许显式run-manifest seed验证remap/exhaustion/retest。 | Repair-disabled/enabled matrix、manifest digest、capability-negative test。 |
| DRAM-AUD-010 | high | Refresh只给interval/block，没有debt/deadline/forced/overdue与maintenance progress。 | 每layer维护deadline/debt/in-progress/forced/overdue；overdue为fatal model fault。 | Demand saturation + refresh collision + bounded progress assertions。 |
| DRAM-AUD-011 | medium | `38.4 GB/s`被写成通用DRAM target。 | 只保留为`MEM-SEQ-RD` target；write/mixed/random/RMW/RAS/thermal各有独立profile。 | Trace/counter schema、30-run report、profile provenance。 |
| DRAM-AUD-012 | critical | 500 MHz logic/model clock和1024-bit logical payload可能被解释为physical stack/DDR/TSV实现。 | Technology、PHY、DFI/vendor-native interface、training、clock/strobe、SI/PI/thermal/mechanical/KGD全为blocker；无HBM/Wide I/O/DFI claim。 | Selected collateral、interface revision、package/PHY/signoff evidence。 |

## 4. 修正后的逻辑架构基线

### 4.1 Geometry 与 mapping

```text
stack = 1 base/interface die + 4 data dies
data capacity = 4 x 256 MiB = 1 GiB
banks = 4 layers x 2 groups/layer x 8 banks/group = 64
bank capacity = 1024 rows x 1024 columns x 16 user bytes = 16 MiB
selected layer/group gang = 8 banks x 128-bit contribution = 1024 bits
```

```yaml
dpa:
  byte_in_beat: "[6:0]"
  byte_in_bank_slice: "[3:0]"
  bank_within_group_and_beat_chunk: "[6:4]"
  layer: "[8:7]"
  bank_group: "[9]"
  column: "[19:10]"
  row: "[29:20]"
```

完整1 GiB包含`2^30`bytes或`2^23`个128-byte lines。Aligned line index的23 bits分解为`2 layer + 1 group + 10 column + 10 row`；每条line内部的`[6:4]`再覆盖gang内8个bank。验证必须同时枚举所有line tuple和每line byte lanes，不能用随机sample或仅检查line base代替bijection proof。

### 4.2 AXI 与 controller admission

Baseline AXI4 contract：1024-bit data、64-bit byte address、8-bit downstream ID、INCR only、1..16 internal beats、`AxSIZE=7`、128-byte aligned，不跨4 KiB/aperture/ownership boundary；`AxCACHE=0010`、`AxLOCK/QOS/REGION=0`、USER absent。Arm IHI 0022H A3.3允许W早于AW且规定VALID/READY依赖，A3.4禁止4 KiB crossing和early burst termination，A5/A6要求same-ID ordering并允许different-ID独立完成。因此controller必须：

- Manager不得等待READY才assert AWVALID/WVALID；subordinate可以等待VALID才assert READY。W可早于AW出现且不能被判错。
- Baseline全局one-active-W-burst：AW仅在owner/slot/resource可用时接受并记录expected beats；无owner时中央WREADY可保持0；只允许owner W前进到expected WLAST，禁止interleave。W owner随后释放，ID slot保留到B。
- 24个AXI transaction slots在read/write间动态共享；每个numeric ID跨read/write合计最多一个live transaction。
- Same-ID response ordered；跨ID可按完整burst重排到空闲bank，但baseline不做R beat interleave；read/write依赖必须等待terminal response/fence。
- B只在AW和全部W已接受、write真正commit或确定失败后返回，且BVALID不等待BREADY；read error仍返回`ARLEN+1` beats并正确RLAST，RVALID不等待RREADY。
- Decode miss=`DECERR`；known-target policy/shape/disabled/init/DRAM/ECC fault=`SLVERR`；EXOKAY不生成。Denied write由sink完整消费W，不提前B。
- R-return buffer必须覆盖native return、最大burst与任意合法R backpressure；具体深度在G3关闭。
- Exclusive、locked、atomic、WRAP、FIXED、narrow均disabled/unadvertised，直至raw opcode truth table和新profile共同批准。

### 4.3 ECC、RMW 与 integrity

对128-bit data，8个Hamming position bits覆盖`128 + 8 + 1 <= 2^8`，再加1个overall parity，共9 check bits；八个slice合计72 bits。该算术支持extended-Hamming SECDED结构，但不替代选定generator matrix、bit ordering与formal proof。

必须分别定义：

1. Data SECDED：single-bit correction、double-bit detection；不承诺检测全部三位及以上错误。
2. Partial-write RMW：old data/check先decode；UE时line invalid且write不commit。
3. Metadata protection：command/address/tag/epoch、queue pointers、validity和first-fault state采用独立parity/ECC/duplication策略。
4. End-to-end boundary：controller到blackbox的check transport和fault injection点明确；data ECC不自动证明TSV或fabric end-to-end integrity。

AMD PG276把ECC correction、scrubbing、初始化与status作为显式controller选项，并指出ECC下unaligned write可触发RMW；Intel HBM2E controller以fence和PASS/FAIL公开初始化状态。这些是机制与验证参考，不把本项目变成AMD/Intel HBM实现。

### 4.4 Initialization、refresh、scrub 与 power

Memory data-plane enable条件至少为：controller reset完成、geometry/profile match、valid initialization/preload完成、ECC configuration stable、optional repair manifest result明确、无fatal init/thermal/refresh fault。Init期间AXI被fence或返回确定error，不能进入undefined state。

Refresh scheduler维护per-layer deadline/debt/forced/overdue；demand queue满不能阻止maintenance。Scrub与refresh不同：refresh维持存储模型有效性，scrub读出并纠正/重写ECC codeword。Scrub profile必须定义coverage、full-pass deadline、带宽/功耗上限、temperature mode、pause/resume、CE rewrite、UE policy和progress telemetry。

Baseline不实现self-refresh、power-down、retention或runtime DVFS。Memory/controller reset使所有transaction、allocation、validity和open-row authority失效；是否保留payload不能被系统依赖，恢复前必须重新验证或初始化。

### 4.5 RAS 与 first-fault

First-fault最小字段：`valid/version/epoch/severity/class/op/requester/id/dpa/layer/bg/bank/row/column/slice/syndrome/timestamp`。首次fatal记录sticky；后续事件进入saturating counters或bounded log，不覆盖根因。清除只允许在fault containment、context drain、snapshot acknowledgement与授权reset之后发生。

RowHammer属于architecture risk，不等同于已选择的mitigation。当前只要求activation计数/threshold hook、aggressor/victim fault-injection profile和open-item；在真实technology/retention/row adjacency不存在时，不冻结TRR或刷新倍率。

## 5. OI-MEM 工作包

| Open item | Owner | 关闭内容 | 最晚gate | 必需证据 |
|---|---|---|---|---|
| `OI-MEM-001` | memory_architect / rtl_release_owner | Authority、schema、profile、旧VIP迁移与synthesis boundary | G2 | Current-RTL manifest；single-source schema；old-config quarantine；claim scan |
| `OI-MEM-002` | interconnect_owner / memory_architect | AXI admission、24 slots、32-op seed、AW/W buffers、R-return、maintenance reserve、native tag/integrity | G3/G4 | Traffic trace、queue model、AXI assertions、port/depth freeze、formal deadlock/progress |
| `OI-MEM-003` | memory_architect / address_map_owner | Geometry、mapping、regions、global PA base、bijection | G2/G3 | Exhaustive decode/encode proof、boundary tests、generated map diff |
| `OI-MEM-004` | memory_architect / clock_reset_owner / package_architect | Timing profile、refresh、init/training、power states、physical clock/PHY | G3 for model; product gate for physical | Cycle tests、refresh deadline proof、init FSM；technology/PHY/package collateral |
| `OI-MEM-005` | ras_owner / memory_verification_owner | ECC matrix、RMW、validity、scrub、first-fault、repair profile、RowHammer、metadata integrity | G3/G4 | ECC formal/exhaustive tests、RMW races、scrub/repair/fault matrix、snapshot tests |
| `OI-MEM-006` | performance_owner / verification_owner / dft_owner / memory-provider owner | Traffic acceptance、Verilator+C++ regression、per-instance memory classification、logic-die test integration、provider memory test/repair、assembly-stage multidie access与package evidence | G4/model release/product gate | Profile reports、memory inventory、algorithm/denominator、provider collateral、multidie access description、PPA/package reports |

## 6. Verification 与 acceptance matrix

### 6.1 必测功能

| Domain | Directed/random/formal target | Pass condition |
|---|---|---|
| Address | 枚举`2^23` aligned line地址与每line 128 byte lanes；encode/decode round trip；每field toggle/boundary | 无alias/hole；每gang恰`2^20` lines；每条line覆盖8个bank且每bank贡献16 bytes；8-gang/64-bank-slice均匀覆盖 |
| AXI | 五channel stability/dependency、W-before-AW/AW-before-W、one-active-W、early/late WLAST、R/B stall、1..16 internal beats、all-zero/partial WSTRB、same-ID/cross-ID/no-R-beat-interleave、all-read/all-write、illegal shape/error map | 无deadlock/drop/duplicate/early context free；no early B/short R；decode miss DECERR、known-target fault SLVERR |
| ECC | 每codeword全部single-bit、系统化double-bit、代表性>=3-bit | SECDED保证边界正确；non-guarantee不被误报 |
| Partial RMW | 每byte/slice mask、same-line multi-ID、refresh/scrub碰撞、old-data UE | Atomic commit、无lost update、UE零partial commit |
| Init/reset | zero-init、verified preload、invalid read、reset-with-outstanding、stale epoch | Data plane只在valid后开放；stale response不能进入新epoch |
| Refresh/scrub | Demand saturation、debt limit、forced/overdue、pause/resume、CE rewrite/UE | Deadline和progress满足；overdue确定fault |
| RAS/thermal | CE/UE、first-fault、counter saturation、temp_warn/crit | Requester-specific containment；snapshot coherent；faulted output invalid |
| Modeled memory diagnostics | 8个layer/group gangs、每gang 8个bank slices的address/data/background/walking/fault-injection regression | 仅证明 behavioral model 的 decode、ECC、RAS 与故障注入；不得标记为 product MBIST coverage |
| Implementation memory test | 逐实例区分 flop/CSR/small queue、synthesized memory、foundry/compiler macro、base-die/data-die memory；按 owner 选择 scan、MBIST、repair 或 provider pattern | 每实例有 owner、algorithm、denominator、access/observe path、reset/clock/power条件与 pass/fail artifact；未实现 repair 时 capability 为 false |

验证工具固定为 **Verilator + C++**，不使用cocotb。C++ reference model负责address mapping、ECC encode/decode、sparse storage、scoreboard与trace reconciliation；SystemVerilog assertions负责AXI channel stability/order、queue ownership、RMW lock、refresh deadline与reset epoch。Ramulator2/DRAMSys类工具只可作为command-level交叉验证参考，不能替代本项目cycle contract或AXI verification。

### 6.2 Performance profile

| Profile | 目的 | 必须报告 |
|---|---|---|
| `MEM-SEQ-RD` | clean sequential-read target | user GB/s、refresh loss、queue/R buffer、latency distribution；target `>=38.4 GB/s` |
| `MEM-SEQ-WR` | write commit与B tail | user GB/s、commit/turnaround、B latency |
| `MEM-MIXED` | direction switching与fairness | ratio、per-direction GB/s、turnaround、starvation |
| `MEM-RANDOM` | bank/row scheduler | hit/miss/conflict、occupancy、p50/p95/p99 |
| `MEM-PARTIAL-RMW` | ECC write amplification | useful GB/s、RMW read/write bytes、hazard stall/abort |
| `MEM-RAS-THERMAL` | maintenance/fault degradation | refresh/scrub/CE/UE/throttle service loss与containment |

## 7. Gate 与 claim boundary

| Gate | DRAM pass condition | Fail condition |
|---|---|---|
| `G0_ENTRY` | Markdown/JSON/SVG使用server-authoritative striped-bank mapping、24 shared slots、model-seed命名和一致claim | 旧`[12:10]/[19:13]`位图、`32/24/8`硬分区、把4096 scrub或repair seed当产品值、duplicate PA authority残留 |
| `G2_ARCH` | Geometry/address/AXI/ECC/init/refresh/RAS contracts和OI owner完整 | Bare TBD、slice-as-bank、interface缺check bits、初始化未定义 |
| `G3_MAS` | Concrete module/FSM/port/depth、measurement point、assertion/coverage seed一致 | R buffer/maintenance reserve/metadata protection仍ownerless或端口不完整 |
| `G4_READY_FOR_RTL` | Raw A/D truth table、AXI contract、ECC/RMW/init/reset behavior、Verilator+C++ plan可追踪 | Core drift、silent error、non-atomic write、stale response或旧VIP仍是authority |
| Product memory gate | Technology、PHY、clock/strobe/training、package、SI/PI/thermal/mechanical/KGD evidence | 用behavioral model宣称HBM/Wide I/O/DFI、retention、yield、bandwidth或signoff |

逻辑architecture可声明：1 GiB modeled capacity、corrected 64-bank mapping、1024-bit user interface contract、planned ECC/RAS behavior。当前不能声明：真实DRAM macro/PHY/TSV、HBM/Wide I/O/DFI compliance、silicon timing/bandwidth、retention、repair yield、RowHammer mitigation efficacy、thermal/package或production DFT signoff。

3D memory test 必须按 pre-bond、partial-stack、full-stack、post-package 与 board/system 阶段分别定义可达 die、access path、expected inventory、pass/fail 与隔离策略。Present die 可以选择自身 wrapper bypass；**缺失 die 不能执行自身 BYPASS**，partial-stack 可测性必须由 package/base-die 上实际存在的 through path 或独立 access path 保证。Serial path、FPP width/framing/bit order、provider command、TSV/open-short 与 repair 数量在 collateral 到达前均为 blocking unresolved，不得从 logical 1024-bit payload 或 8-slice model 推导。

## 8. 检索记录与来源评价

检索日期：2026-07-14。查询目标包括AXI burst/order/write-channel、HBM controller alignment/RMW/ECC/init/scrub/telemetry、controller-PHY boundary、3D test、cycle-accurate model和RowHammer risk。

| Source | 类型/版本 | 采用内容 | 限制 |
|---|---|---|---|
| [Arm AMBA AXI/ACE IHI 0022H](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf) | 官方规范，Issue H | A3.3/A3.4 channel/burst、A5 ID、A6 ordering/response；4 KiB rule | 不定义本项目DRAM scheduler或capacity |
| [AMD PG059 Width Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion) | 官方vendor interconnect文档 | 128-to-1024 pack/serialize、length和byte-range转换的交叉检查 | 不把AMD IP实现或256-beat规则当HIPI profile authority |
| [AMD PG276 AXI Considerations](https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations) | 官方vendor controller文档 | Alignment、ECC write RMW、read/write turnaround | AMD HBM实现示例，不复制topology/timing |
| [AMD PG276 Reliability Options](https://docs.amd.com/r/en-US/pg276-axi-hbm/Reliability-Options-Tab) | 官方vendor controller文档 | SECDED correction/detection、init/scrub、status | 不证明本项目ECC实现 |
| [Intel HBM2E Initialization](https://www.intel.com/content/www/us/en/docs/programmable/773264/23-2-1-3-0/initialization-control-register-and.html) | 官方vendor文档 | AXI fence、init progress/pass/fail | 不复制register offsets或vendor FSM |
| [DFI Group](https://ddr-phy.org/) | 官方industry group；2026-05发布DFI 6.0 | Controller-PHY边界；DFI 6.0首次加入HBM | 本项目未选DFI版本/PHY，不声明compliance |
| [IEEE 1838-2019](https://standards.ieee.org/standard/1838-2019.html) | IEEE active standard metadata | Die-centric 3D test-access architecture与 pre-bond/partial-stack/full-stack/post-package/board planning | 未取得完整规范条款、provider DFT description或实现证据，不作 compliance claim |
| [Ramulator 2.0](https://github.com/CMU-SAFARI/ramulator2) | 原始开源实现与论文 | Modular command/scheduler/refresh/plugin reference | 不是AXI target，也不替代project model |
| [RowHammer](https://arxiv.org/abs/1603.00747) | 原始研究综述/分析 | Disturbance risk与mitigation evidence要求 | 未选真实DRAM，不能冻结threshold/TRR |

未取得并未使用受限JEDEC全文来冻结任何bit-exact HBM command、timing、retention或compliance结论。公开vendor文档只用于机制审查，不作为项目实现完成证据。

## 9. 本轮删除的冗余或不成立配置

- 删除active annex中的未采用`MEM2G_8H`配置行。
- 删除memory profile内重复`system_pa_base=0`；全局address map唯一拥有system PA。
- 删除`32/24/8`混合context配置，拆成24 shared AXI slots与32-entry operation-queue seed。
- 将4096-cycle scrub改名为deterministic model seed，并从产品可靠性合同中删除；产品仍使用full-pass deadline/budget。
- 将2 spare rows/bank和1 spare TSV path/slice改名为modeled run seed，并从product geometry/capability中删除。
- 删除`trace_fault_test`命名，改为不具authority的`diagnostic_buffer`。
- 删除“refresh block因bank翻倍而翻倍”的无证据因果解释；V0值仅作为compatibility seed。
- 删除含糊的`HIPI_BULK_MAX_AXI_BEATS=16`命名；统一为`INTERNAL_AXI_MAX_BEATS=16`，并单列standard-side 8..128个16-byte beats与8:1转换关系。
- 删除“subordinate不能等待另一channel VALID才assert READY”的错误限制；改为manager VALID不依赖READY、W可早于AW、destination owner FSM保持association。
- 撤销“删除`[6:4]` bank identity”的错误结论；恢复server `parameters.scala`的1024-column x16-byte per-bank geometry，并明确full beat对8-bank gang条带化。
- 删除把64个logical bank的behavioral walking test称为product MBIST，以及从8-slice logical model推导FPP/TSV物理测试宽度的表述。

## 10. 残余不确定性

当前最高风险不是文档缺少参数，而是尚无实现证据：raw A/D opcode truth table、controller microarchitecture、R-return/maintenance sizing、ECC matrix与metadata protection、reset/data-valid语义、refresh/scrub deadline、traffic trace、memory technology/PHY/package均未关闭。任何agent在这些输入缺失时补出具体depth、clock、training、spare、retention或physical timing都必须使gate失败，而不是产生看似完整的RTL。
