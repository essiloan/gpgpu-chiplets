---
title: "HIPI、片上互连与 Host 合同"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 3
claude_code_load_id: CC-LOAD-03
claude_code_load_class: required-normative-detail
claude_code_previous: 01-product-scope-and-compute-architecture.md
claude_code_next: 03-memory-and-dram-architecture.md
---

# HIPI、片上互连与 Host 合同

> **Claude Code load marker | CC-LOAD-03 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-02 | 产品与计算](01-product-scope-and-compute-architecture.md) · next: [CC-LOAD-04 | Memory/DRAM](03-memory-and-dram-architecture.md)。读取动作：全文装载 HIPI 分层、dual-fabric、Host ABI、ownership 和 OP-01..12；遇到正式 HIPI 条款 blocker 时保持 unresolved，不得以课程示例补值。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## D2D package fabric

### 标准分层与适用边界

D2D 必须分四层写规格：

| 层 | 负责什么 | 不负责什么 |
|---|---|---|
| Transaction semantics | GB/T 46280.2 协议层承载 AXI、HAI 或 product-defined custom 协议；本项目 baseline 只启用 AXI profile。 | 不直接规定 Flit、Lane 或电气；不允许换成 UCIe/BoW/CHI/CXL D2D。 |
| Protocol adapter | 把 AXI AW/AR/WDATA/RDATA/WRSP 映射为 256-bit Packet，以 CN=1/2/3/4/5 区分业务数据；完成内部 1024-bit 与标准侧 128-bit data unit 的拆分/合并。 | 不把项目 `TC_*` 当作标准 CN/VC，不改变上层 non-coherent memory 语义。 |
| Data link | GB/T 46280.3 定义 PAIF、Flit、CRC9/ECC10、可选 ARQ、U0/U1/U2、低功耗和带宽模式；project replay buffer 与 queue sizing 必须单独冻结。 | PAIF `ready=1` 表示反压；project credit 是实现 profile，不得写成标准独立接口。 |
| PHY/package | GB/T 46280.5 2.5D PHY 定义 Logic/Electrical PHY、CPIF、Lane、repair、PRBS10、sideband、training 与物理 envelope。 | GB/T 46280.4 2D 不在本项目 elaborated profile；精确 SI/PI/bump 实现仍需 package evidence。 |

HIPI 只用于 external host/peer die 到 logic die 的 package D2D path。Logic die 到上方 stacked DRAM 的接口是 project-defined wide-TSV memory path，不属于 HIPI；不得把 HAI、HIPI Lane、CN 或 Flit 复用成 DRAM stack protocol。任何外部 D2D 工程关注点都应映射回 HIPI 实现，而不是引入其他 D2D 协议。

### Project traffic classes 与标准 CN 映射

| Project TC | 用途 | 标准侧承载 | Ordering / progress |
|---|---|---|---|
| `TC_CTRL` | identity/profile、manifest/policy status、descriptor、doorbell、completion、CSR 和 authorized debug control。 | AXI profile；按操作使用 CN=1/3/5 或 CN=2/4。 | strictly ordered per control sequence；独立小队列，最高调度优先级。 |
| `TC_WR` | host model/weight/input load to lifecycle-allowed DRAM aperture。 | AXI AW/WDATA/WRSP，CN=1/3/5。 | AXI ID/channel ordering；AW/WDATA association fixed；link ARQ 对 PAIF 透明。 |
| `TC_RD` | result readback、status snapshot 和 authorized trace readout。 | AXI AR/RDATA，CN=2/4。 | AXI ID/channel ordering；RRESP/error preserved to the external AXI requester；link ARQ 对 PAIF 透明。 |
| `TC_RAS` | first-fault、link degrade、thermal/watchdog、reset/recovery 和 security alert。 | Link-local fault/event 走 sideband；software-visible detail 在 U0 management service 建立后走受权 CSR read，不默认启用 custom Packet。 | 独立 event queue，不能被 `TC_WR/TC_RD` 饱和阻塞。 |

`TC_CTRL/TC_RAS` 必须拥有独立 queue/reserved progress，不能被 `TC_WR/TC_RD` 耗尽。四个 `TC_*` 是 endpoint 内部分类，不改变 CN 编码，也不证明存在四个标准 VC。Baseline 明确关闭 Packet/Flit credit；若未来启用，必须建立新的 implementation-profile revision，并与 PAIF 反压、ARQ buffer、reset/retrain 和 deadlock proof 联合验证。GPGPU-to-DRAM read/write 不经过 HIPI；package TAP、SYSDBG和test clocks是独立受lifecycle控制的入口，HIPI只承载授权后的software-visible control/readout。LOCKED JTAG无AXI owner，optional SAFE_STATUS不经过HIPI或control fabric。

### HIPI-only protocol profile

本项目采用的是 `GB/T 46280.1-2025` 至 `GB/T 46280.5-2025` 芯粒互联接口规范系列，而不是一个不分层的“GB/T 46280”单文档。架构映射固定为：

| 标准部分 | 本项目使用方式 | 当前状态 |
|---|---|---|
| `GB/T 46280.1-2025` 总则 | 术语、分层和总体兼容边界 | 标准编号、名称与现行状态由国家标准平台确认；具体条款仍需授权文本。 |
| `GB/T 46280.2-2025` 协议层 | Baseline 选择 128-bit AXI data unit、256-bit Packet、CN=1..5；HAI、UDI 与 custom path disabled。 | `selected-with-clause-evidence-blocker`；最终条款/表号、字段和宽度必须在 `G2_ARCH` 归档。 |
| `GB/T 46280.3-2025` 数据链路层 | PAIF、5-bit Header + 16/32/48/60-byte Payload + 11-bit Tail Flit、CRC9/ECC10、ARQ、U0/U1/U2。 | CRC9 + ARQ selected，ECC10/FEC disabled，U0-only；Flit payload、PAIF 宽度与最终条款证据仍 `TBD-blocking@G2_ARCH`。 |
| `GB/T 46280.4-2025` 2D PHY | 本项目不采用。 | `not-selected`；不得出现在 elaborated capability。 |
| `GB/T 46280.5-2025` 2.5D PHY | 本项目选择 2.5D physical part 与 NRZ behavioral target。 | project selection；CPIF、Lane/IO/rate、repair、sideband mode/frequency、training 参数和 package collateral 仍按 gate 关闭，不宣称 physical compliance。 |

必须区分“**标准事实**”“**项目已选 profile**”与“**实现参数**”：

- 标准状态事实：`GB/T 46280.1-.5-2025` 均已发布且现行；正式编号/名称/日期可以作为 authority。当前本地可核验的 P3 征求意见稿只能为 bit-level 设计提供 provisional corroboration，不能替代现行正式文本或合规判定。
- Provisional clause extraction：P2 的 128-bit AXI unit、256-bit Packet 和 CN mapping，以及 P3 的 Flit 字段、PAIF `ready=1` 反压、CRC9 `0x119`（`x^9+x^5+x^4+x+1`）与建议全 1 seed、ARQ 参数/指针窗口语义，必须在 `hipi_standard_profile_matrix.yaml` 中记录来源版本、条款/表号、抽取人和复核状态。正式文本不一致时以正式文本为准并触发 architecture revision。
- 已选 profile：HIPI-only、AXI-only、P5 2.5D NRZ、CRC9 + 标准 ARQ、ECC10/FEC disabled、U0-only；Packet/Flit credit、UDI、HAI/custom、U1/U2 和 baseline protocol/remote loopback 均 disabled/unadvertised。CRC/ARQ 是互斥于 ECC/FEC 的本项目 reliability 选择，不允许出现“CRC9 + ECC10 同时 baseline”或逻辑 PHY自行增删校验位。
- 项目内部 policy：`TC_CTRL/TC_WR/TC_RD/TC_RAS`、bulk/control 分流、sideband-before-data、compatibility fail-closed、GPGPU-to-DRAM non-path、management/RAS 独立进展。这些不是标准新增 CN/VC。
- 待冻结实现参数：PAIF width/Packet slots、selected Flit payload、CPIF parallelization/serialization、Lane/macro/data-IO/repair-IO/line-rate、sideband serial/parallel mode 与 clock、forwarded/recovered clock、macro/bump/clock/power-ground mapping、ARQ replay-buffer depth、`ARQ_TX_NUM/ARQ_DET_NUM`、timeout、queue depth 和 physical SI/PI。课程中的 768-bit PAIF、48-byte Payload、4 TX + 4 RX、32+1 IO/Lane、8 Gbit/s/IO、250 MHz sideband、4 GHz DDR 与 128 GB/s 均是未被产品需求或正式条款闭合的候选示例，不是 architecture authority。
- P3 征求意见稿给出的 `ARQ_TIMEOUT<=500 ns` 与 `ARQ_MAX_NUM<=3` 仅作为 provisional upper-bound extraction；`ARQ_MAX_NUM` 表示单个 ARQ 进程的最大连续协商次数，不等同于“每个 Flit 最多重传三次”。本地/远端 `ARQ_TX_NUM`、`ARQ_DET_NUM`、timeout 与 buffer 配置必须一致并由正式条款复核。
- `G2_ARCH` 必须生成 `d2d_transport_profile.md`、`hipi_standard_profile_matrix.yaml`、`hipi_paif_cpif_data_type_and_width_contract.yaml`、`hipi_crc_arq_replay_profile.yaml`、`hipi_link_lifecycle_training_contract.md`、`hipi_management_debug_trace_contract.md` 和 `open_item_ledger.yaml`；凡影响 RTL port、buffer depth、timeout 或 verification 的实现参数在 `G4_READY_FOR_RTL` 前仍未冻结，则禁止进入对应 RTL。

Baseline functional profile 采用：

- Host-to-chiplet data/control plane：HIPI protocol layer 只承载外部 host AXI profile。Endpoint 在 standard side 16-byte beat 与 internal side 128-byte beat之间执行8:1转换：host write按递增byte address pack八拍，host read把一个internal beat serialize为八拍；不是笼统的“1024拆成128”。转换必须保持每byte位置、`WSTRB`、`WLAST/RLAST`、ID、RESP和事务边界。每 token 主数据通路留在 logic die 内部 data fabric + DRAM controller + 3D DRAM。
- Management/security/debug：link-local sideband 用于 data-lane training 前的 presence、profile、training、fault 与 recovery 事件；software-visible CSR/MMIO 使用标准 AXI Packet path，只能在 U0 management service 建立后开放。完整data plane未ready时可依赖的JTAG范围仅是TAP-local BYPASS/IDCODE与implemented SAFE_STATUS；SYSDBG还依赖`clk_sys`与TEST/authorized DEV。第二路径必须由selected sideband profile明确定义，不能假定所有CSR经sideband访问。
- Host-to-device：外部 host CPU 只能通过 HIPI endpoint 进入芯粒；不规划 PCIe/UCIe/CXL 或其他 host attach。
- Reliability：标准链路 ARQ 使用 Flit pointer 和 replay buffer，在 CRC/TYPE 错误后从请求指针重放缓冲区中的全部待重传数据，接收端 discard/replay 状态必须保证同一数据只向 PAIF 交付一次。链路层不得占用标准 Packet/Flit payload 插入 project transaction sequence。AXI write/CSR/doorbell 的系统级 side-effect safety 由 AXI ordering/acceptance、ABI `launch_sequence`、atomic doorbell 和 software retry policy负责，与 link-local ARQ sequence space 分离。
- PAIF flow control：`TXready/rxready=1` 表示下游反压；任何 AXI `ready` 适配必须显式反相/状态化，禁止按普通 valid-ready 语义直连。

### HIPI AXI width-conversion boundary

下表是**项目选择的converter contract**，不是对尚未归档的GB/T正式条款进行替代性解释。只要P2现行正式文本对beat、burst、attribute或Packet映射的规定与此不一致，就必须阻断`G2_ARCH/G4_READY_FOR_RTL`并建立architecture revision。

| 项 | Standard side / HIPI AXI profile | Internal side / data fabric |
|---|---|---|
| Data width | 128 bit = 16 bytes | 1024 bit = 128 bytes |
| Ratio | 8 ordered source beats per internal beat | 1 internal beat per 8 source beats |
| Legal baseline address | 128-byte aligned，即使standard beat本身只有16 bytes | 128-byte aligned |
| Size/length | selected `AxSIZE=4`；8..128 beats，beat count必须为8的倍数，`AxLEN=7,15,...,127` | `AxSIZE=7`；1..16 beats，`AxLEN=0..15` |
| Burst/boundary | INCR only；总字节数128..2048；不得跨4 KiB、DRAM aperture或ownership-buffer boundary | INCR only；同一byte range与boundary |
| Attributes | `AxCACHE=0010`、`AxLOCK=0`、`AxQOS=0`、`AxREGION=0`、无USER；host bulk `AxPROT=010` | 同义投影；firewall不把AxPROT当唯一授权依据 |

Write conversion按低地址到高地址将八个`WDATA[127:0]`和`WSTRB[15:0]`分别放入一个internal `WDATA[1023:0]`和`WSTRB[127:0]`的对应byte lanes。Baseline host bulk只允许每个source beat `WSTRB=16'hFFFF`；其他strobe组合在完整吸收source W burst后返回一次`SLVERR`，不向DRAM发出partial transaction。每八个source beats必须恰好形成一个internal beat；source `WLAST`只允许出现在整个source burst最后一拍，internal `WLAST`只允许出现在转换后最后一拍。

Read conversion必须先取得一个internal R beat，再按递增地址顺序发送八个source R beats；internal `RRESP`复制到对应八个source beats，source `RLAST`只在整个source transaction最后一拍assert。Error不得截短burst。Write侧一个source transaction只映射一个internal transaction，并在internal B返回后产生一个source B；不得在packing、CDC admission或AW acceptance时提前报告success。Address decode miss映射`DECERR`；known-target policy/shape/DRAM fault映射`SLVERR`；baseline不产生`EXOKAY`。

这项profile通过“拒绝大于2 KiB或非整line的source transaction”消除了一个source burst拆成多个internal bursts后的B aggregation、partial-line lane merge和跨segment error precedence。Future segmentation、partial host write或unaligned support只有在trace证明必要、正式条款允许且新profile补齐response aggregation/RMW/verification后才能启用。

未来若需要 coherent / shared-memory 语义，只能这样做：

- 在 HIPI/GB/T 46280.1-.5-2025 series 允许的 AXI、HAI 或明确产品自定义协议路径内定义事务语义、ordering、snoop/ownership/fence、fault 和 verification contract。
- 不允许把 CHI C2C、CXL、UCIe Streaming、BoW 或 AIB 作为跨芯粒 D2D 协议替代 HIPI。

Coherent / shared-memory 语义会显著改变 OS/runtime/IOMMU/security/RAS 设计，不能作为“顺手加一个协议”的小改动。它不构成本项目 baseline 或 physical-closure 目标，也不得通过引入其他 D2D 协议实现。

### Endpoint lifecycle 与 link power state

Endpoint controller 冻结为九个 project state；它们是本项目控制抽象，不应误称为 GB/T 46280 的完整标准状态集合。Link-local profile check 与 in-band software compatibility check 必须分开：

```text
RESET
  -> SIDEBAND_ALIVE
  -> LINK_PROFILE_CHECK
  -> TRAINING
  -> U0_MGMT_SERVICE
  -> SW_COMPAT_CHECK
  -> READY
  -> RETRAIN -> LINK_PROFILE_CHECK or U0_MGMT_SERVICE
  -> FATAL
```

| Link state | 必须完成的 action | Data plane |
|---|---|---|
| `RESET` | 清除 transient link state，保持安全默认 | off |
| `SIDEBAND_ALIVE` | latch local strap、detect remote presence、只开放已选 sideband profile 定义的 link-local status/event | off |
| `LINK_PROFILE_CHECK` | 通过 sideband 核对 physical/data-link profile、role、rate/width/mode compatibility；不在此阶段假定 software CSR 可达 | off |
| `TRAINING` | PHY/model init、lane training、deskew、repair/degrade decision | off |
| `U0_MGMT_SERVICE` | PAIF/Packet path 进入 U0，只开放受限 in-band management aperture | command/bulk off；management allowlist only |
| `SW_COMPAT_CHECK` | 读取 identity、architecture/profile、ABI/register-map、capability 与 build ID，执行 fail-closed match | command/bulk off；management allowlist only |
| `READY` | management ready 后才开放 command/bulk traffic | allowed by system activity/security policy |
| `RETRAIN` | block new data、按 requester capability drain/fail outstanding、保留 management/status | off or drain-only |
| `FATAL` | latch cause、block data、request scoped recovery | off |

关键规则：

- `sideband_alive` 不能依赖 data lane training 成功。
- `link_local_management_ready` 先于 data-lane training；`inband_management_ready` 先于 command/bulk enable，二者不可混写为一个 `management_channel_ready`。
- link degrade 必须可由 local controller 和 external host management path 读到，包括 lane mask、BER/error counters、retry counters、training fail reason。
- fatal link reset 前必须定义drain、requester-specific containment、interrupt、watchdog与rollback。AXI本身没有protocol timeout；只有在accepted well-formed transaction仍可满足全部channel obligation时才允许以完整`SLVERR`结束，write不得在expected WLAST前给B，read不得截短。否则必须隔离/fail-stop并执行coordinated reset；冻结GPGPU仍采用wrapper fail-stop/reset，且不得假设任何requester都有poison位。
- 标准 data-link power state `U0/U1/U2` 与上述 endpoint state 正交；`READY` 只在 `U0` 时允许正常 data traffic。Baseline capability 固定为 U0-only，U1/U2 不实现、不宣称；后续启用 U1/U2 时必须补齐 LPW、PAIF backpressure、CPIF EventClk 保活、进入/退出时延和退出后 retrain 验证。

### HIPI clock-loss、elastic buffer 与 CDC contract

`clk_hipi=500 MHz` 只驱动可综合 digital protocol/link logic，不代表 sideband、TX forwarded或 RX recovered clock。后者由选定 P5 modulation、line rate、edge convention、Lane/macro与 CPIF gearbox推导，在 `OI-HIPI-004` 关闭前均为 `TBD-blocking`。任何 shared reference设想都不能删除本版 `clk_hipi` 与 PHY boundary之间的 CDC。

- RX recovered/forwarded clock可能在 `RESET/SIDEBAND_ALIVE/RETRAIN/FATAL` 或 loss-of-lock期间完全停止；bulk isolation、fault latch、reset assertion与 retrain request必须由 `clk_sys`、`clk_hipi` control leaf或 selected sideband path闭环，不能等待停止的 RX clock。
- CPIF/gearbox/elastic FIFO必须定义 source/destination reset、pointer convergence、epoch flush、overflow/underflow、lane deskew与 requalification；双方未确认同一 epoch前禁止交付 Packet/Flit。
- Source/destination ppm tolerance、wander、SSC、CDR lock/de-lock、Lane-to-Lane skew、deskew window、elastic FIFO depth、missing-clock detection与 fault latency保持 blocker。未关闭前不得把 250 MHz/4 GHz等课程示例写入 RTL、SDC或 capacity claim。
- `root_alive`、`rx_clock_locked`、`lane_aligned`、`link_trained`与 `bulk_enabled`是不同状态；software-visible snapshot必须 coherent，sticky loss event不得因 destination clock停止而丢失。
- Recovered-clock reset release必须依赖本地可运行 control clock；若 recovered clock恢复，先完成 clock qualification、FIFO reset/convergence、deskew/training，再开放 U0 data path。

### Chiplet identity、profile compatibility 与 interface availability

即使本项目只有一个 accelerator logic die，host 也不能依赖隐式参数或“能训练成功就算兼容”。Baseline 不引入动态多芯粒发现协议：先在 sideband 完成 link-local profile compatibility，再在 U0 的受限 AXI management aperture 完成静态身份读取、软件版本匹配、能力确认和 fail-closed 使能。后者未通过前，doorbell 与 bulk DRAM aperture 必须保持关闭。

| 对象 | 最小字段 | 权威 owner | 不匹配处理 |
|---|---|---|---|
| Chiplet identity | `VENDOR_ID`, `DEVICE_ID`, `INSTANCE_ID=0`, `REVISION_ID` | `chiplet_identity_and_compatibility.yaml` -> generated CSR | 保持 data plane disabled，记录 mismatch cause。 |
| Architecture/profile | `ARCH_VERSION`, `HIPI_PROFILE_ID`, `PACKAGE_PROFILE`, `PAIF_PROFILE`, `FLIT_PROFILE`, `CPIF_PROFILE`, `LANE_RATE_PROFILE`, `SIDEBAND_PROFILE` | HIPI profile spec；link-local subset 先于 training，完整字段经 U0 management CSR 复核 | 禁止降级到非 HIPI profile；只允许明确声明的 backwards-compatible revision。 |
| Software ABI | `ABI_MAJOR`, `ABI_MINOR`, `DESCRIPTOR_VERSION`, `REGMAP_VERSION` | host ABI + SystemRDL | major mismatch fail；minor mismatch 只能按显式 capability bit 使用。 |
| Build provenance | `BUILD_ID`, frozen GPGPU file-list digest、DRAM blackbox architecture/model revision | reproducible build manifest | 与验证基线不一致时禁止宣称已验证配置。 |
| Capability/status | single GPGPU、non-coherent、polling/IRQ support、modeled memory capacity、debug policy、link state | generated capability/status CSR | capability bit 必须反映实际 elaborated RTL，不得把 deferred feature 标为支持。 |

必须区分三类状态，不能混用一个 `state` 字段：

- **Security lifecycle state**：`TEST / DEV / LOCKED` 等长期授权状态，决定 debug/DFT/control policy；baseline fixed-function controller不装载或执行firmware。
- **System activity state**：`RESET / EARLY_MGMT / INITIALIZING / OPERATIONAL / DEGRADED / RECOVERY`，决定哪些接口可用。
- **HIPI link state**：training、ready、retrain、fatal 等链路状态，只描述 D2D endpoint。

| Activity state | Management/status | Security/lifecycle | Host command/MMIO | Bulk memory | Debug/DFT |
|---|---|---|---|---|---|
| `RESET` | reset-cause pins；TAP-local implemented register only | hardware defaults | off | off | BYPASS/IDCODE；optional SAFE_STATUS按valid/stale |
| `EARLY_MGMT` | training前仅 link-local status；U0 service 后可读 allowlisted identity/version/build | minimal handshake | command/doorbell off | off | lifecycle-limited |
| `INITIALIZING` | allowlisted management CSR 与 init controls | available | configuration only；software compatibility 未通过时 command off | off | lifecycle-limited |
| `OPERATIONAL` | available | available | available | available | lifecycle-gated |
| `DEGRADED` | must remain available where possible | available | restricted | drain/throttle/block by fault policy | lifecycle-gated diagnostics |
| `RECOVERY` | recovery command + first-fault log | available | new work blocked | AXI requester drain/error；GPGPU wrapper fail-stop/reset | controlled diagnostics |

Baseline 只实现固定 topology 和单一 HIPI AXI/2.5D profile，不实现 plug-and-play composition、动态协议选择或多 profile negotiation。剩余 implementation parameters 在 `G2_ARCH/G4_READY_FOR_RTL` 按影响范围关闭；link-local compatibility 完成前 PAIF 不得开放，software compatibility 完成前只有 allowlisted management Packet 可以进入 control fabric，command 与 bulk Packet 必须阻断。

### External host model

本文已经冻结 host 边界：芯粒内部不含 host CPU；host CPU、OS/runtime、OpenCL/Ventus driver、模型加载和 reference model 都在外部。若验证环境使用 Spike，它只能作为外部 RISC-V software/reference component，不是芯粒 topology、HIPI endpoint 或 GPGPU architectural model 的必需组成。外部 host 的唯一 data/control/debug path 是 HIPI D2D。

`software_runtime_contract.yaml`必须把以下对象列为G1/G2可追踪交付物，而不是默认“软件会处理”：checkpoint-to-image converter、`model_image_manifest.schema.json`验证器、kernel binary builder、operator/kernel schedule、HIPI host transport/driver、descriptor/doorbell runtime、CPU numerical reference、result comparator与KPI harness。每个对象记录source revision、compiler/toolchain、input/output format、endianness/alignment、error propagation、reproducible command和evidence path；任一缺失都使P0/P1 end-to-end状态保持`TBD-blocking`。

| 路径 | 说明 |
|---|---|
| Host command path | external host -> HIPI endpoint control adapter -> AXI4-Lite control fabric -> GPGPU command/CSR adapter -> `GPU.io_host_req/io_host_rsp`。 |
| Weight/model load path | external host -> HIPI bulk adapter -> AXI4 data fabric -> DRAM controller -> 3D DRAM stack。 |
| Result readback path | 3D DRAM -> AXI4 data fabric -> HIPI bulk adapter -> external host；CSR/status 则经独立 control fabric。 |
| Debug path | TAP-local safe status、TEST/authorized-DEV SYSDBG和HIPI CSR path分离；SYSDBG不是RISC-V DM，LOCKED无bus owner；trace dump只有optional profile实现后才存在。 |

不规划 PCIe-class、CXL、UCIe 或片上 host fabric。若后续需要把该芯粒接入板级系统，也应在板级 wrapper 中完成，不改变本芯粒内部架构。

Host使用同一64-bit system PA namespace，但bulk与control在endpoint处分流且不能互换：bulk只允许DRAM `[0x0000_0000_0000_0000,0x0000_0000_4000_0000)`；control只允许五个4 KiB页 `[0x0000_0000_4000_0000,0x0000_0000_4000_5000)`。Control page 0/2/3/4路由到`system_csr`，page 1路由到`gpgpu_command_csr_adapter`；其余地址是decode hole。分流前必须保留并验证全部64位，不能将高位丢弃后再匹配低32位。

### Baseline minimal host command ABI

Baseline minimum command ABI 必须与“单 active launch、polling-first、无 full IOMMU”约束一致：

- 一个固定版本的 launch descriptor shadow register window，包含 kernel/workgroup、buffer DPA、size、flags 和 launch sequence。
- 一个 doorbell/commit；仅当 descriptor 完整、上一 launch 已完成或被明确 recovery 清除时才接受，并在同一 acceptance event 原子快照到 active descriptor。
- 一个 completion record 和一个 first-fault record；状态携带 launch sequence，防止 stale completion 被误认。
- model/weight load 与 result readback 由 HIPI endpoint 对固定 DRAM aperture 发起显式 AXI read/write，不增加独立 autonomous DMA engine。
- load-complete、launch、completion和readback之间使用显式ownership/fence规则；可选IRQ固定为`clk_sys`源、reset-default-low、level-high pending-source OR，按completion ACK、fault clear或RAS-specific ACK解除；polling是baseline authority，不允许pulse-only语义或独立IRQ clear位。
- requester/context 固定，context tag 为零或单一静态值；不实现 queue ring、multi-context、preemption、MSI/MSI-X、ASID/PASID 或 page fault replay。
- Frozen `GPU`的19个host_req port不等于19个可配置CSR：`kernel_asid`、`asid`、`gds_baseaddr`和`gds_size_total`由wrapper常量驱动为零；ABI只暴露当前有真实消费路径的15项以及wrapper-owned DPA/size/sequence metadata。`NUM_WF=1..8`、`WF_SIZE=32`、grid dimension各`1..1024`；所有DPA必须小于`0x4000_0000`并通过region/ownership检查。

最小 ABI record 必须由 `minimal_host_command_abi.md` 和 `system_registers.rdl` 共同冻结，语义如下；具体 bit offset 只能由 SystemRDL 生成，禁止在 RTL 手写第二份定义：

```yaml
launch_descriptor:
  storage: host_writes_shadow_registers
  descriptor_version: required
  launch_sequence: required_monotonic_u32
  start_pc_and_workgroup_fields: exact_mapping_to_frozen_GPU_host_req
  start_pc_policy: 4_byte_aligned_and_within_current_launch_kernel_text_suballocation
  model_kv_activation_result_dpa: within_static_apertures
  byte_sizes_and_resource_limits: range_checked
  fixed_core_ports: {kernel_asid: 0, asid: 0, gds_baseaddr: 0, gds_size_total: 0}
  num_wf: 1_to_8
  wf_size: 32
  grid_dimension_each: 1_to_1024
  address_arithmetic: extended_width_no_wrap
  context_tag: 0
  flags: baseline_allowlist_only
doorbell:
  accept_when: descriptor_complete_and_system_operational_and_no_active_launch
  reject_when: busy_or_profile_mismatch_or_firewall_closed
  commit: atomically_snapshot_shadow_to_active_descriptor
  post_accept_descriptor_write: reject_or_defer_without_mutating_active_descriptor
completion_record:
  fields: [valid, launch_sequence, completion_code, result_bytes, wrapper_cycle_count, wrapper_memory_transaction_count]
  visibility: atomic_snapshot_after_explicit_completion_fence
first_fault_record:
  fields: [valid, launch_sequence, fault_code, requester_id, system_pa_64, syndrome, reset_epoch, reset_cause]
  policy: first_fault_sticky_until_authorized_clear
```

Buffer ownership固定为`HOST_OWNED -> DEVICE_OWNED -> RESULT_READY -> HOST_OWNED`。Provision必须按“全部bulk write terminal B responses -> provision fence/commit -> byte count/model revision/profile/region/memory-ECC validity检查 -> optional quiescent icache invalidate -> doorbell”排序；任一部分失败都不得静默launch。进入`DEVICE_OWNED`后，该buffer的HIPI bulk read/write均被拒绝。正常completion只有在`io_host_rsp` handshake被single-entry capture slot恰好锁存一次、WG ID与active launch sequence匹配且相关context全部drain后才进入`RESULT_READY`。Host必须在completion/fault之后执行readback fence再取回ownership。Baseline没有on-chip cryptographic hash engine；integrity只表示manifest、byte-count和memory-validity合同，optional digest由host生成/验证并需要完整readback或受信image-build provenance支持。

Doorbell acceptance 是 descriptor 的唯一 commit point。Shadow descriptor 写、doorbell、active descriptor、`GPU.io_host_req` 和 completion record 必须以同一 `launch_sequence` 关联；禁止 torn descriptor、busy 时改写 active fields、重复 doorbell 产生第二次 side effect，或 reset/recovery 后旧 completion 被新 launch 消费。

若后续 trace 证明 polling、单 launch 或 host-driven transfer 无法达到目标，必须通过新的 architecture decision 和 evidence gate 才能提升 queue、IRQ 或 autonomous transfer-engine 复杂度。

### Register and address single source

Register/address description 必须按职责拆分后联合生成，不得形成两个absolute-address owner：`address_map.yaml`拥有global aperture/page base、size、target owner、initiator policy和holes；`system_registers.rdl`拥有4 KiB页内relative register offset、field width/access/reset/side effect。联合elaboration用于生成RTL、documentation、software headers、verification RAL views和machine-readable combined map。本文建议从第一版开始建立：

```text
designs/gpgpu_chiplets/arch_spec/REG/system_registers.rdl
designs/gpgpu_chiplets/arch_spec/ID/address_map.yaml
designs/gpgpu_chiplets/arch_spec/ID/interrupt_map.yaml
designs/gpgpu_chiplets/arch_spec/ID/chiplet_id_map.yaml
designs/gpgpu_chiplets/arch_spec/ID/error_code.yaml
designs/gpgpu_chiplets/rtl/generated/csr/
designs/gpgpu_chiplets/verif/ral/
designs/gpgpu_chiplets/reports/registers.md
```

页级layout固定为：`0x4000_0000` identity/capability、`0x4000_1000` launch/doorbell、`0x4000_2000` completion/first-fault、`0x4000_3000` system control/status、`0x4000_4000` RAS/performance snapshot。每页4 KiB；page 1的AXI-Lite response与doorbell side effect只能由GPGPU command slave拥有，其他implemented页只能由system slave拥有，禁止一个write在两个block间拆分accept/side-effect/BRESP。

Register profile固定如下：

| 项 | Baseline rule |
|---|---|
| Width/endian/alignment | 32-bit little-endian word；4-byte aligned；64-bit值使用原子snapshot后的LO/HI或稳定pair，不允许torn read。 |
| Access | RO/RW/WO、W1C/W1S/write-pulse必须由SystemRDL显式表达；first-fault、completion、reset cause和audit不得clear-on-read。 |
| Strobe | ordinary RW可按RDL定义byte-enable；doorbell、completion ACK、fault clear、action和snapshot trigger只接受`WSTRB=1111`。 |
| Reserved | implemented register的reserved bits为read-as-zero/write-ignore；unmapped offset/page为`DECERR`；known register的非法access/value/state为`SLVERR`且无mutation。 |
| Reset | 所有trigger/reset value为0；firewall/launch/bulk默认关闭；clock/lifecycle/base/limit不是software-writable；无AON证据时不声明POR后retention。 |
| Counter/event | wrapper/system counter固定为64-bit saturating counter并通过coherent snapshot读取；全1后保持饱和并设置overflow sticky，只广告implemented/modeled source。Raw `io_inst_cnt_0/1`绑零、generic poison、runtime lane repair和AXI protocol timeout均不生成capability/counter。 |
| Lock/authorization | critical config使用one-way write-enable或状态门；LOCKED下JTAG只有TAP-local BYPASS/IDCODE及可选最小RO SAFE_STATUS，无AXI-Lite ingress ownership；normal HIPI recovery按compatibility、owner、sequence、quiescence和modeled policy判断，不被一刀切禁用。 |

Side-effect register在AW/W完成同owner/epoch配对、full-decode、strobe、authorization、state和value检查后至多触发一次。Doorbell acceptance可立即形成唯一active snapshot；会破坏返回路径的reset/retrain/reinitialize action必须先返回B并在terminal B handshake后进入pending execution。IRQ是completion/fault/RAS pending source的单一level OR，polling仍为authority；source-specific ACK/clear解除pending，不再维护独立、可能失步的IRQ-clear位。

禁止手工维护多份不同版本的 register map / C header / RAL / Markdown 表格。Memory map、debug script、firmware header、RTL decode 不一致是 bring-up 高风险来源。当前旧`arch_spec/ID/address_map.yaml`和`REG/system_registers.rdl`仅可作为stale migration input；其中768-bit PAIF、可写ASID/GDS、绑零instruction counter、generic poison、可写lane repair以及`FABRIC_TIMEOUT`等字段必须在从idea重新生成时删除或按actual capability修正。

### End-to-end operational scenarios

全系统入口必须明确 host 如何让 P0/P1 推理从上电走到结果可见。否则 PRD/arch_spec/MAS 可能分别生成正确模块，却缺少跨模块顺序、ownership transfer 和错误闭环。以下场景是 baseline 的最小系统行为，不新增硬件 scheduler 或 coherent memory：

| 场景 | 必经路径与关键动作 | 成功判据 | 失败闭环 |
|---|---|---|---|
| `OP-01` Cold boot and compatibility check | POR -> local controller -> link-local sideband/profile check -> data-lane training/U0 -> allowlisted in-band identity/profile/ABI/build read -> DRAM data/ECC valid init或verified preload + modeled repair-profile/BIST -> GPGPU wrapper release | activity state到`OPERATIONAL`；link profile与host读取的软件ABI、stack topology、capability/build manifest一致；memory validity成立 | link mismatch阻止U0；software mismatch、invalid memory或init/BIST timeout时command/bulk保持关闭，并经可用的sideband/JTAG/in-band management path暴露first-fault status |
| `OP-02` Model provisioning | host pinned/non-cacheable buffer -> HIPI bulk write -> AXI4 data fabric -> DRAM region；等待每个B terminal response后执行provision fence/commit | 指定region的byte count、model/profile/revision、memory/ECC validity一致；optional host digest有trusted image-build或full-readback provenance | decode/firewall/link/error或manifest mismatch进入fault path；无on-chip crypto claim；禁止部分成功后静默launch |
| `OP-03` Kernel-text update and invalidate | kernel-text suballocation writes全部terminal -> provision fence -> wrapper确认无active launch且core/adapter quiescent -> 向`io_icache_invalidate`发恰好一个同步pulse | invalidate pulse不早于fence、不与launch acceptance重叠，之后才恢复launch eligibility | busy、未drain或fence失败时不发pulse并拒绝launch；不得用持续电平或异步pulse替代 |
| `OP-04` Kernel launch | host填写shadow descriptor -> doorbell atomic commit -> active snapshot validation/packing -> ownership转为`DEVICE_OWNED` -> `GPU.io_host_req` | request被接受且产生唯一launch sequence；active fields在launch生命周期内不可变 | illegal field、busy、duplicate sequence或ownership错误返回确定error code，不允许torn/半提交 |
| `OP-05` Prefill execution | GPGPU raw adapter -> source remap -> AXI4 data fabric -> `dram_stack_controller` -> 8-bank-gang stack model；完成prompt全部operator与KV创建 | accepted source完整恢复，memory region/size/mask合法，wrapper cycle/progress counters前进 | AXI error或watchdog使launch失效，阻断新请求、drain/quarantine并记录first-fault；不得向raw D伪造成功 |
| `OP-06` Autoregressive decode and KV update | 逐token读取weight/KV、更新KV、执行greedy argmax并写output，context不超过1024 | token sequence与CPU reference一致；KV和output不越region；progress deadline满足 | wrong token、bounds、timeout或memory fault进入`OP-10`，失败run不得从KPI样本删除 |
| `OP-07` Completion capture | `GPU.io_host_rsp`仅给completed WG ID；single-entry slot在handshake时恰好捕获一次，并关联expected WG ID + active launch sequence；相关context随后drain | matching completion形成唯一record，重复/迟到response不改变state | unexpected/stale WG ID或sequence mismatch记录fault并拒绝转入`RESULT_READY`；slot满时必须反压 |
| `OP-08` Result visibility and readback | matching completion/fault capture -> related-context drain -> completion/readback fence -> ownership转回host -> HIPI bulk read | host在`HOST_OWNED`后看到matching sequence、completion code与完整结果 | fence、ownership或read fault时不交付成功状态；禁止先读后fence |
| `OP-09` Correctable ECC and scrub | bank contribution CE被纠正并计数；background scrub按priority、pause/resume和progress合同推进，4096仅为idle issue model seed | corrected data符合reference；first-fault/telemetry coherent；refresh不被starve | correction threshold或scrub deadline违反时进入degraded/containment，不得把model seed宣传为product cadence |
| `OP-10` Fatal memory/protocol/timeout/thermal containment | 捕获first-fault -> 关闭新launch/bulk -> 完成已接受AXI beat/burst或epoch quarantine -> GPGPU fail-stop/reset；thermal critical发bounded external containment request/event | faulted data不成为有效inference output；terminal state、cause、epoch和external ack/result可追踪 | 无法drain、clock loss或containment超时升级为system fail-stop；baseline不宣称on-die power cut |
| `OP-11` Recovery and relaunch | versioned authorized cancel/reset -> drain/quarantine -> synchronous core reset -> epoch advance -> memory/link/profile guards重检 -> explicit relaunch | 无orphan response、无旧completion泄漏、reset cause保留且新sequence独立 | drain/reset/reinit timeout保持`RECOVERY`或升级system fail-stop；无implicit retry |
| `OP-12` Authorized TEST entry and exit | lifecycle authorization -> functional quiesce -> test clocks/instruments -> destructive-state invalidation -> reset/reinit -> identity/profile/ABI compatibility recheck | test epoch、access path、结果和exit guards可追踪，functional data plane仅在全部正常guard通过后恢复 | unauthorized access、unsafe output、stale test state或reinit失败保持隔离，不得直接回到launch-ready |

`system_operational_scenarios.md` 必须为每个场景给出precondition、ordered sequence、cross-domain owner、observable events、timeout owner、fault injection、rollback、postcondition、requirement/test ID与evidence path。Baseline一次只允许一个active launch；任何并行queue、多launch context或preemption都仍属于deferred feature。
