---
title: "GPGPU Chiplets 地址映射与系统控制架构审核、纠错及证据关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-15
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 15
claude_code_load_id: CC-LOAD-15
claude_code_load_class: required-informative-audit
claude_code_previous: 13-axi-architecture-audit-and-closure-plan.md
claude_code_next: 15-dft-jtag-test-architecture-audit-and-closure-plan.md
confidence: high-for-current-rtl-and-standard-rules-medium-for-unimplemented-control-rtl
topic_tags:
  - area/computer-architecture
  - area/digital-ic-design
  - area/rtl
  - concept/address-map
  - concept/csr
  - concept/system-controller
  - concept/fault-containment
  - status/design-relevant
source_links:
  - "https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "https://documentation-service.arm.com/static/68b03beb01ae952d9559f9eb"
  - "https://www.accellera.org/images/downloads/standards/systemrdl/SystemRDL_2.0_Jan2018.pdf"
  - "https://opentitan.org/book/util/reggen/index.html"
  - "https://opentitan.org/book/doc/contributing/hw/racl/index.html"
  - "https://docs.riscv.org/reference/isa/v20191213/_attachments/riscv-unprivileged.pdf"
---

# GPGPU Chiplets 地址映射与系统控制架构审核、纠错及证据关闭计划

> **Claude Code load marker | CC-LOAD-15 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-14 | AXI Audit](13-axi-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-16 | DFT/JTAG Audit](15-dft-jtag-test-architecture-audit-and-closure-plan.md)。读取动作：联合装载 [CC-LOAD-03](02-hipi-interconnect-and-host-contract.md)、[CC-LOAD-04](03-memory-and-dram-architecture.md)和[CC-LOAD-05](04-lifecycle-security-ras-and-dft.md)；global PA、local LDS、CSR 与 fixed-function control authority 不得混层。

> 本文记录地址映射、CSR、host control、system controller与恢复控制专项审核的证据、纠错和关闭条件。规范真值仍由`gpgpu-chiplets.md`、`00..07`、`SYS-001..SYS-081`和联合生成的machine-readable artifacts承载；本文不表示相关RTL、formal、software或post-silicon控制路径已经实现。

## 0. 审核结论

现有规划的总体方向正确：64-bit system PA、1 GiB DPA、独立data/control fabric、static firewall、atomic doorbell、local system controller和SystemRDL single-source都应保留。但在专项审核前，以下关键合同仍不充分或互相矛盾：

1. Frozen `GPU`输出32-bit raw byte address，而DRAM DPA只有30 bit；旧表述把两者都称为“32-bit DPA”，且使用未定义的`gpgpu_mem_window_base + GPU_addr`，没有高位、carry和末地址检查。
2. Ventus RTL把`[0x7000_0000,0x7002_0000)`作为core-local LDS；旧文档只记录base，未冻结end-exclusive、routing或错误外泄策略。
3. Idea只要求未来生成`address_map.yaml`，没有冻结global PA和五页control owner；旧downstream projection虽有候选数值，但整体已stale，且其top-of-space、低位decode和双authority表达不可直接继承。
4. System controller被列为责任集合，但没有执行模型、输入/输出、state transition、software action、side-effect时序、clear/lock、CDC或recovery atomicity。
5. 旧RDL/ABI migration input把无消费路径的ASID/GDS、绑零instruction count、generic poison、runtime lane repair和所谓`FABRIC_TIMEOUT`暴露成配置/能力，与当前SV和AXI contract冲突。
6. 64-bit first-fault/counter读取、32-bit AXI4-Lite byte lane、reserved bits、unmapped offsets、W1C/write-pulse、disruptive action和IRQ source clear没有统一语义。

本轮规范层决定：

- 冻结`ADDRMAP_V1`，保留历史候选的DRAM@0和五个连续4 KiB控制页，不引入4 GiB以上的新布局。
- 删除runtime `gpgpu_mem_window_base`；GPGPU raw address必须先通过A32-to-DPA30检查，再zero-extend到PA64。
- 冻结LDS half-open local window，任何泄漏到raw A都fail-stop。
- 保留五页control layout，但修正page owner、full-width decode、页内authority和register semantics。
- System controller收敛为无firmware、无hidden memory master的fixed-function hardware FSM/sequencer。
- 删除所有没有当前RTL消费路径或实现证据的可写配置/capability；未来只能经新revision和evidence gate恢复。

## 1. 范围、方法与证据边界

### 1.1 审核范围

- 64-bit system PA、30-bit DRAM DPA、32-bit GPGPU raw address和host-side address的类型边界；
- DRAM regions、control pages、reserved holes、full decode、range arithmetic与error precedence；
- Ventus LDS/PDS/GDS/ASID/start-PC的RTL use path；
- HIPI bulk/control与JTAG ingress的address visibility和owner handover；
- launch descriptor、doorbell、completion、first-fault、IRQ、counter/snapshot与recovery action；
- local system controller的FSM、policy、clock/reset/link/memory/GPGPU sequencing；
- SystemRDL/address-map authority split、generated views和verification closure。

不在本轮新增：IOMMU/PASID/SVM、coherency、multi-context、runtime DVFS、management CPU、autonomous DMA、product RoT、真实OTP/eFuse、JEDEC memory controller或alternate D2D protocol。

### 1.2 证据优先级

1. `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu`当前reviewed SystemVerilog实例；
2. 当前idea primary/normative文档与`SYS` requirement；
3. Arm AXI和Accellera SystemRDL正式规范；
4. OpenTitan官方register/RACL工程文档、RISC-V官方ISA文档等实现参考；
5. 旧`arch_spec/ID/address_map.yaml`、`REG/system_registers.rdl`和MAS仅作为stale migration input，不是当前authority。

规范事实、项目选择和推断必须分开：Arm定义AXI byte address、burst/response；SystemRDL定义register描述语言；`ADDRMAP_V1`数值、page owner和controller action是本项目选择；“GDS无功能”来自当前SV use-path scan，未来RTL变化可触发重审。

## 2. 当前RTL直接证据

### 2.1 External raw address

`rtl/gpgpu/top/GPU.sv:109-124`显示raw A/D边界：A address为32 bit、data为1024 bit、mask为128 bit、source为16 bit；D没有denied/corrupt/error/poison。`cache/l2/SourceA.sv:92-108`将`tag[18:0]`、`set[5:0]`、`offset[6:0]`直接拼接为完整32-bit byte address。

```text
GPU raw address width = 32
DRAM DPA width        = 30
accepted external set = [0x0000_0000, 0x4000_0000)
```

因此不能截断`GPU_addr[31:30]`，也不能把4 GiB raw representable range等同于1 GiB device aperture。

### 2.2 LDS local window

`pipeline/CSRFile.sv:304-309`把17-bit allocator LDS base与`14'h1C00`拼接，形成`0x7000_0000`起始的local base。`pipeline/AddrCalculate.sv:1509-1511`仅在address严格大于`0x6FFF_FFFF`且严格小于`0x7002_0000`时选择shared path。因此canonical half-open range为：

```text
LDS_LOCAL = [0x7000_0000, 0x7002_0000) = 128 KiB
```

该range由LSU在external DCache/L2 path前分流。它不是system PA、DPA、MMIO或DRAM region；`0x7002_0000`本身已不属于LDS。

### 2.3 Host-request field use

`GPU.sv:87-105`有19个host_req payload ports。全树source-use scan得到：

| Port class | Current use evidence | Baseline action |
|---|---|---|
| WG ID、NUM_WF、WF_SIZE、START_PC、grid 3D、KERNEL_CSR、VGPR/SGPR/LDS totals与per-WF、PDS size/base | 从top传播到CTA/resource/warp/CSR/LSU | software-visible descriptor字段，按frozen profile严格range-check。 |
| `KERNEL_ASID` | 只有top port declaration | wrapper constant zero；无writable CSR/capability。 |
| `ASID` | 只有top port declaration | wrapper constant zero；无writable CSR/capability。 |
| `GDS_SIZE_TOTAL` | 只有top port declaration | wrapper constant zero；无writable CSR/capability。 |
| `GDS_BASEADDR` | 进入`wg_buffer`和`cu_interface`queue input，但`cu_interface`CU output bundle没有GDS字段 | current functional path incomplete；wrapper constant zero；不得广告GDS。 |
| `PDS_BASEADDR` | 经CTA scheduler、warp dispatch进入`CSRFile.pds_baseaddr`并送LSU | 真实external DPA输入；必须验证base/size/count/alignment/ownership。 |

旧downstream“19/19 writable CSR bijection”把port existence误当成software programmability。本轮改为“19/19 port coverage + 15 configurable / 4 constant-zero use classification”。

### 2.4 Profile bounds are not field-width bounds

Field width只说明encoding capacity，不说明本profile合法值：

| Field | Width | `ADDRMAP_V1`/frozen-profile legality |
|---|---:|---|
| `NUM_WF` | 4 | `1..8`，来自8 warp slots/SM；不是旧投影的`1..12`。 |
| `WF_SIZE` | 6 | exactly `32`，来自32-thread frozen warp。 |
| grid X/Y/Z | 11 each | `1..1024`，来自`NUM_WG_DIM=1024`；不是`1..2047`。 |
| `START_PC` | 32 | 4-byte aligned，位于本launch授权的kernel-text DPA suballocation。 |
| `PDS_BASEADDR` | 32 | `<0x4000_0000`且其全范围位于activation/workspace的device-owned allocation。 |
| ASID/GDS ports | 16/32 | exactly zero。 |

## 3. `ADDRMAP_V1` global address contract

### 3.1 Canonical map

所有地址是64-bit byte address，所有范围为`[base,end)`：

| Range | Size | Fabric/target | Owner and policy |
|---|---:|---|---|
| `[0x0000_0000_0000_0000,0x0000_0000_4000_0000)` | 1 GiB | AXI4 data -> DRAM controller | `DRAM_SYS_BASE=0`; region + ownership + lifecycle gate。 |
| `[0x0000_0000_4000_0000,0x0000_0000_4000_1000)` | 4 KiB | AXI4-Lite -> system CSR | identity/capability page。 |
| `[0x0000_0000_4000_1000,0x0000_0000_4000_2000)` | 4 KiB | AXI4-Lite -> GPGPU command CSR | launch shadow/doorbell page。 |
| `[0x0000_0000_4000_2000,0x0000_0000_4000_3000)` | 4 KiB | AXI4-Lite -> system CSR | completion/first-fault/ownership page。 |
| `[0x0000_0000_4000_3000,0x0000_0000_4000_4000)` | 4 KiB | AXI4-Lite -> system CSR | system control/status page。 |
| `[0x0000_0000_4000_4000,0x0000_0000_4000_5000)` | 4 KiB | AXI4-Lite -> system CSR | RAS/audit/performance snapshot page。 |
| `[0x0000_0000_4000_5000,2^64)` | remainder | no target | default-deny decode hole。 |

`2^64`是数学end-exclusive，不能错误写成`0xFFFF_FFFF_FFFF_FFFF`；后者会漏掉最后一个byte。Machine schema应使用`top_of_address_space: true`或等价非回绕表示。

### 3.2 Authority split

| Artifact | Sole authority | Must not own |
|---|---|---|
| `ID/address_map.yaml` | PA width、global apertures、page base/size、target owner、initiator permission、hole、profile ID | register bitfield/access/reset。 |
| `REG/system_registers.rdl` | page-relative register offset、field width/access/reset、hardware update、side effect | DRAM base、absolute page placement、global holes。 |
| generated combined manifest | linked absolute register addresses、RTL decode constants、C/Rust header、RAL、Markdown report | hand-edited source facts。 |
| idea Markdown/requirements | architecture decision、contract和gate | generated field offset副本。 |

Build必须比较RDL elaboration与address-map page bindings；重复absolute authority、overlap、orphan register、unbound page或manual RTL decode都使G2/G4失败。

### 3.3 Full decode

Control fabric只在完整条件成立时subdecode：

```text
pa[63:32] == 0
pa[31:16] == 16'h4000
pa[15:12] in {0,1,2,3,4}
pa[11:0]  resolved by selected target's generated register decode
```

这只是当前map的等价表达，RTL应使用generated base/size comparators。禁止只取`pa[15:12]`、先截成32 bit或仅比较低offset；以下地址必须互不alias：

```text
0x0000_0000_4000_1000  -> launch page
0x0000_0000_4001_1000  -> DECERR
0x0000_0000_DEAD_1000  -> DECERR
0x0000_0001_4000_1000  -> DECERR
0xFFFF_FFFF_4000_1000  -> DECERR
```

### 3.4 Overflow-safe range arithmetic

AXI transaction container 与 descriptor buffer 一律采用扩展位算术：

```text
beat_bytes  = 1 << AxSIZE
burst_bytes = (AxLEN + 1) * beat_bytes
end_excl_65 = {1'b0, AxADDR} + burst_bytes

accept iff end_excl_65[64] == 0
       and AxADDR >= base
       and end_excl_65 <= {1'b0, end_exclusive}
       and {1'b0, AxADDR[11:0]} + burst_bytes <= 4096
       and start/last resolve to one aperture, one DRAM region and one ownership buffer
```

上式用于普通、非 top-of-address-space aperture；`[base,2^64)` 必须由 65-bit sentinel 或显式 `top_of_address_space` 分支表示。Descriptor 使用同样原则检查 `base+size` 与 `base+stride*count`。禁止依赖 64-bit 回绕后的比较、先减后 underflow、通过 masking 偷做 alignment，或把越界值饱和到 aperture end。

### 3.5 Endian and byte lanes

AXI 地址指向 transaction 的首 byte；本项目 system register EEI 固定为 32-bit little-endian。Word register 地址必须 4-byte aligned，`WDATA[7:0]` 对应最低 byte address，`WSTRB[0]` 控制该 byte。普通 RW field 只有在 SystemRDL 生成的 byte-enable 语义允许时才可部分更新；write-pulse、W1C、action、doorbell 与 snapshot 请求必须 full strobe。RISC-V ISA 允许 EEI 选择 endianness；little-endian 是本项目 platform contract，不是所有 RISC-V 实现的固有属性。

## 4. Initiator-specific address routing

### 4.1 GPGPU external memory

接收顺序冻结如下：

1. 按 raw request truth table 校验 opcode、size 与 mask 组合。
2. 对候选 128-byte line request 要求 `GPU_addr[31:30]==2'b00` 且 `GPU_addr[6:0]==7'b0`。
3. 使用 33-bit 中间值计算 `raw_end_excl={1'b0,GPU_addr}+128`，要求其不大于 `0x4000_0000`。
4. 解析 DPA region 与当前 launch buffer，要求整条 line 位于同一 `DEVICE_OWNED` buffer，且操作类型满足该 buffer 的 read/write policy。
5. 分配 source-to-AXI-ID context，并令 `AxADDR={34'b0,GPU_addr[29:0]}`。
6. AXI issue 前任一检查失败时，wrapper 锁存 first-fault 并 fail-stop；不得向 raw D 伪造成功 completion。

由于 `DRAM_SYS_BASE=0`，DPA 与 system PA 仅在数值上 identity，类型和权限仍不同。未来若选择非零 base，必须发布新 address-map profile，并执行 65-bit checked addition；不得把该能力作为隐藏的 runtime parameter 保留。

### 4.2 Local LDS

`[0x7000_0000,0x7002_0000)` 必须在 shared-memory path 内终止。必要性质如下：

- local hit 不得断言 external raw A；
- 两个边界的紧邻下方、边界本身与紧邻上方必须确定性路由；
- 每个 SM 的 allocator 不得生成超过 128 KiB local aperture 的 `base+size`；
- wrapper raw A 一旦观察到 LDS local-range 值，即视为 fatal integration fault；
- global system map 不设置 LDS target，因此 host/HIPI 不存在 LDS alias。

### 4.3 PDS, kernel text and other device buffers

`PDS_BASEADDR` 是 external DPA；`PDS_SIZE_PER_WF * NUM_WF` 必须以扩展位算术验证，并完整落入 activation/workspace 的授权 suballocation。`START_PC` 必须 4-byte aligned，且落入 runtime-metadata region 内当前 launch 的 kernel-text suballocation。Host 必须在 launch 前完成 provisioning、完整性检查与 fence，launch policy 将该 suballocation 标记为 device-read-only。由于 raw GPGPU request 没有 instruction/data protection attribute，execute/read 区分只能由 descriptor、image manifest 与 launch-time range validation 保证，不得宣称存在 per-request execute permission。

Weight 在 provisioning 后为 device-read-only；KV/workspace 为 device read/write；token I/O 服从 ownership；runtime metadata 与 kernel text 为 device-read-only；reserved guard 一律 deny。每个 buffer 的精确 suballocation 由 launch/image manifest 生成，且不得超出固定 region map。

### 4.4 HIPI bulk

HIPI bulk 在 width conversion 全程携带已经校验的 64-bit system PA。它只能 decode DRAM aperture，永远不能到达 control pages。每笔 transaction 必须完整位于单一 `HOST_OWNED` 或允许读取的 `RESULT_READY` buffer；对 `DEVICE_OWNED` buffer 的 host read/write 均在履行完整 AXI response obligations 后返回 `SLVERR`。DRAM aperture 外的地址返回 `DECERR`。Baseline 不存在 autonomous fallback DMA 或隐式 host-address translation。

### 4.5 HIPI control、SYSDBG 与 TAP-local status

HIPI control 与 `SYSDBG_ACCESS` 共享单一 AXI4-Lite ingress owner/epoch，只能到达五个 control pages。`SYSDBG_ACCESS` 仅在 TEST 或显式授权 DEV 中存在，只允许访问 generated allowlist；它不是 RISC-V JTAG DTM/DMI/Debug Module，不提供 halt/resume、single-step 或任意 system-memory access。JTAG 不得选择 data fabric；HIPI control 也不得借 control address 访问 DRAM。Owner 仅可在完全 quiescent 时切换，quiescence 必须覆盖 AW-only、W-only、尚未消费的 B/R response 与所有内部 side-effect pending 状态。

`LOCKED` 不向 JTAG 授予 AXI4-Lite owner。TAP-local `BYPASS/IDCODE` 以及可选最小只读 `SAFE_STATUS` 保持在 TCK 域；`SAFE_STATUS` 只能消费经单向 coherent snapshot 导出的 `valid/epoch/stale` 与极小状态字段，不产生 AXI request，也不具备 clear、ACK、recovery 或配置 side effect。

## 5. Control-page architecture

### 5.1 Page owner and content

| Page | AXI-Lite response owner | Mandatory content | Forbidden content |
|---|---|---|---|
| `0x4000_0000` identity | `system_csr` | vendor/device/revision、architecture/profile、ABI/regmap/descriptor version、build digest、actual capability | writable profile values、unimplemented feature bits。 |
| `0x4000_1000` launch | `gpgpu_command_csr_adapter` | 15 configurable core fields、wrapper DPA/size metadata、sequence、doorbell、icache action status | writable ASID/GDS、system reset/link/DRAM control。 |
| `0x4000_2000` completion/fault | `system_csr` | completion sequence/code、ownership、first-fault snapshot、source-specific ACK/clear | doorbell decode、clear-on-read、raw instruction count。 |
| `0x4000_3000` system | `system_csr` | activity/lifecycle/link/boot/reset/memory/clock-health status、recovery request/status、IRQ mask/status | runtime clock frequency/root mux、writable lifecycle、raw reset bit、address base/limit。 |
| `0x4000_4000` RAS/perf | `system_csr` | implemented counters、audit、snapshot request/sequence/status | poison/lane-repair/timeout counters without implementation evidence。 |

Page 1 slave 必须端到端拥有 AW/W acceptance、doorbell decision、side effect 与 BRESP。Completion/fault page 由 `system_csr` 唯一拥有；GPGPU、memory 与 HIPI 事件通过 mailbox/snapshot 汇聚，禁止两个 AXI slaves 对同一地址共同响应。

### 5.2 Interface availability

| Activity state | Page 0 | Page 1 | Page 2 | Page 3 | Page 4 | DRAM bulk |
|---|---|---|---|---|---|---|
| RESET | AXI path off | off | off | pins/TAP-local status only；无SYSDBG bus | off | off |
| EARLY_MGMT before U0 | link-local subset only | off | off | link-local subset；SYSDBG仅TEST/authorized DEV | off | off |
| EARLY_MGMT after U0 | allowlisted RO | off | fault RO subset | safe RO subset | restricted RO | off |
| INITIALIZING | RO | config writes only if explicitly allowed; doorbell off | RO/authorized ACK | init/recovery control allowlist | RO snapshot | off |
| OPERATIONAL | RO | RW by policy; doorbell enabled | RO + ACK/clear | status + safe actions | snapshot/implemented ACK | ownership-gated |
| DEGRADED | RO | restricted or off | available | recovery/status | available | throttle/drain/deny by cause |
| RECOVERY | RO | doorbell off | available | recovery/status only | available | new bulk off; drain/error only |

Security lifecycle 只能进一步收紧该表。`LOCKED` JTAG 无bus access；可选 `SAFE_STATUS` 是 TAP-local snapshot而不是表中control-page read。通过 compatibility 检查且拥有 control ingress 的 HIPI 仍可执行受限 ACK/recovery sequence，避免 mission-mode recovery deadlock。TEST 与 authorized DEV 的 `SYSDBG_ACCESS` 也不得绕过 address decode、register policy 或 transaction correctness。

## 6. Register semantics

### 6.1 Access classes

| Class | Use | Required semantics |
|---|---|---|
| RO | identity、live status、snapshot data | Software write 返回 `SLVERR`，且不得改变状态。 |
| RW | IRQ mask、noncritical configuration | 只接受已定义的 byte strobe；reset-safe；需要时由单向 write-enable 锁定。 |
| WO write-pulse | doorbell、snapshot、recovery request、icache invalidate | write-one、full-strobe、exactly-once；read 结果按生成契约固定为零或 access error。 |
| W1C/ACK | sticky fault/completion/RAS source | full-strobe；仅写入 1 的 bit 生效；受 authorization/state/sequence 约束；read 无副作用。 |
| hardware sticky | first fault、reset cause、alert | first event wins，直到授权 clear；后续事件计数或设置 overflow sticky。 |
| snapshot | 64-bit counter/address/multi-domain status | 单一 sequence 捕获 coherent set；LO/HI 在下一次 snapshot/ack 前保持稳定。 |

已实现 register 内的 reserved bits 采用 read-as-zero/write-ignore，以支持兼容扩展。未实现的 register offset 不等同于 reserved field，必须返回 `DECERR`。访问已知 register 时，若 write、enum、state、authorization、alignment 或 strobe 非法，则返回 `SLVERR` 且不得产生任何 side effect。

### 6.2 Counter policy

所有 wrapper/system performance 与 RAS counters 冻结为 64-bit saturating counter。计数值为全 1 时再发生事件，数值保持全 1，并在 snapshot status 中设置 overflow sticky。Counter 不得 clear-on-read；授权 clear/reset 必须由显式 control 定义，且不得顺带清除 first-fault。该规则消除了 wrap/saturation 歧义，并支持长时间 polling。

不得生成以下字段：

- `io_inst_cnt_0/1` counter fields，因为当前 RTL outputs 固定为零；
- generic poison generated/consumed counters，因为当前 raw/DRAM contract 没有实现 poison transport；
- writable lane repair mask，因为 physical repair profile 仍是 blocker；
- AXI protocol timeout counter，因为 AXI 本身没有 protocol timeout；项目活性策略必须使用 `FABRIC_PROGRESS_WATCHDOG` cause/cycles 命名。

### 6.3 Atomic 64-bit and multi-register records

在 32-bit bus 上，64-bit first-fault PA、cycle/byte counters 与 timestamp 使用显式 snapshot：

1. Host 以 full strobe 写入 `SNAPSHOT_REQUEST(sequence)`。
2. Hardware 在同一 logical event 捕获全部选定字段，并发布 `SNAPSHOT_VALID/SEQUENCE`。
3. LO/HI read 在下一次 accepted snapshot 或 authorized release 前保持稳定。
4. CDC source data 保持稳定直到 destination ack；destination 不得对 payload bits 分别同步。

First-fault record 自身为 sticky，并作为自己的 snapshot；所有 payload fields 稳定后才允许发布 valid。只有 clear transaction 已接受且所有前置条件通过后，才可撤销 valid。

### 6.4 IRQ

Baseline IRQ 是一个可选的 level output：

```text
irq = irq_mask && (completion_pending || first_fault_valid || ras_alert_pending)
```

`IRQ_STATUS` 是 live derived view，不是独立 sticky source。Completion ACK、first-fault clear 与 source-specific RAS ACK 分别清除对应 source；不得设置会让 status 与 cause 失步的 generic IRQ clear。Polling 始终是规范性访问方式。

## 7. Local system controller contract

### 7.1 Execution model

System controller 是位于 `clk_sys` 的 synthesizable fixed-function FSM/sequencer：

- 不包含 instruction fetch、program RAM/ROM、stack 或 firmware update path；
- 不包含 AXI data master、DMA 或 hidden DRAM backdoor；
- 通过 direct local interface 连接 reset manager、HIPI control/status、compatibility comparator、DRAM init/RAS、GPGPU wrapper、security policy 与 CSR aggregator；
- 所有 cross-domain payload 使用带 sequence/epoch 的 handshaken mailbox/snapshot；
- 输出是经过 policy 约束的 gate/request，不是 software 直接写入的 raw clock/reset。

### 7.2 Inputs and outputs

| Input class | Examples | Validation |
|---|---|---|
| reset/clock | POR cause、root/leaf qualified、clock-loss model | 记录 source domain 与 retention claim。 |
| lifecycle/policy | TEST/DEV/LOCKED、modeled auth result、SYSDBG authorization、SAFE_STATUS export policy | 不宣称 product RoT；LOCKED无JTAG bus owner。 |
| HIPI | sideband alive、profile match、training/U0、fatal/retrain | link state 与 activity state 分离。 |
| software compatibility | identity/ABI/regmap/build compare result + sequence | fail closed；mismatch sticky。 |
| memory | init/valid/BIST、refresh overdue、ECC/thermal fault | 从 `clk_mem` 送入 mailbox；first-fault source 保持在本地保护状态。 |
| GPGPU | wrapper ready、host_req accept、WG done、drain/epoch/fault | 从 `clk_gpgpu` 送入 mailbox；raw core 保持 frozen。 |

Outputs 包括 domain release/reset request、launch/bulk/firewall gate、DRAM init/reinit request、GPGPU scoped-recovery request、HIPI retrain request、snapshot request、IRQ/alert 与 status。任何 output 都不得直接选择 clock frequency 或 global address base。

### 7.3 Activity-state transition table

| From | Event/guard | To | Required side effects |
|---|---|---|---|
| RESET | `clk_sys` qualified，default-deny active，lifecycle decoded | EARLY_MGMT | 只暴露 link-local status和可选TAP-local SAFE_STATUS；不开放SYSDBG bus。 |
| EARLY_MGMT | HIPI profile/training/U0 ready，identity page available | INITIALIZING | 锁存 software-compat sequence；launch/bulk 保持关闭。 |
| INITIALIZING | compatibility pass，DRAM data/check valid，wrapper/core release complete，且无 fatal | OPERATIONAL | 原子启用固定 apertures 与 doorbell。 |
| OPERATIONAL | recoverable throttle/degrade cause | DEGRADED | 限制 launch/bulk，并保留 management。 |
| DEGRADED | cause cleared，且全部 re-entry guards 通过 | OPERATIONAL | 恢复 policy gates；不得隐式重试 launch。 |
| any non-RESET | fatal/security/protocol/memory/watchdog cause | RECOVERY | 锁存 first-fault，阻止新工作，启动 drain/quarantine。 |
| RECOVERY | authorized matching request，且 drain/epoch/reinit/profile guards 通过 | INITIALIZING | 执行 scoped reset/reinit，然后重新检查 compatibility/memory gates。 |
| RECOVERY | drain/action failure | RECOVERY | `fatal_latched=1`，data off，higher-level reset request。 |

Boot diagram stage 只是 milestone，不是附加 state bits。`S_ERR`、`FAIL_STOP` 与 `BOOT_READY` 必须作为该 six-state model 下的 cause/status/substate 表达，不得形成相互竞争的 software-visible enum。

### 7.4 Software action protocol

每个 action record 包含 `action_code`、`request_sequence`、必要时的 scope/data-loss acknowledgment，以及 status `{accepted,busy,done,failed,last_sequence,cause}`。Baseline allowlist 为：

- performance snapshot；
- launch idle 时执行 wrapper icache invalidate；
- completion/fault/RAS ACK；
- 调用 fixed recovery sequencer 的 versioned recovery request。

不存在 generic write-any-reset、clock gate、frequency、firewall base/limit、lifecycle 或 repair-map action。

会中断 control path 的 action，例如 HIPI retrain、GPGPU reset 或 DRAM reinitialize，必须采用 two-phase 语义：

```text
AW/W accepted + checks pass
  -> action_pending(sequence)
  -> BVALID/BREADY terminal handshake
  -> execute request
  -> busy/done/fail status with same sequence
```

若 BREADY 始终未到达，action 保持 pending，且不得中断 control path。重复 sequence 不得执行两次。Doorbell 不是 disruptive system action；其 exact-once launch commit 服从 command-slave contract。

### 7.5 First-fault and recovery clear

First-fault minimum payload 包括 valid、severity/class、source domain、requester/ID/raw source、operation/channel、64-bit PA、有效时的 DPA、launch sequence、owner/epoch、AXI response/internal cause、syndrome、activity/lifecycle/link state、timestamp 与 reset cause。第一个事件获胜；后续事件增加 per-class counter，并可设置 overflow sticky。

Clear requires all：

- source condition 已不再 active；
- affected context 已 drain 或 quarantine；
- request sequence、launch sequence 与 epoch 匹配；
- HIPI owner 与 lifecycle policy 完成授权；若请求来自SYSDBG，则必须处于TEST/authorized DEV且owner/epoch匹配；
- 对使 compute state 失效的 fault，不存在 active launch。

`LOCKED` JTAG 不能执行该 clear，也没有AXI-Lite read/write ownership；通过 compatibility 检查的 HIPI recovery 在所有 guards 满足后仍可 clear，否则 mission-mode recovery 会产生设计性 deadlock。TAP-local `SAFE_STATUS` 仅观察clear结果，不参与clear事务。

## 8. Security and fault model

### 8.1 Fixed map and default deny

Address base/limit 与 page owner 是 build constants，不是 CSR fields。Default deny 从 POR 起生效，且 software 不可关闭。Compatibility 仅打开固定 enable bits，永远不改写 ranges。该设计减少 TOCTOU 与 partial-programming 风险，但不据此宣称 product security。

### 8.2 Error classification

| Condition | Response/containment |
|---|---|
| well-formed address 没有 target page/aperture | `DECERR`，记录 first-fault/audit；write 先吸收协议要求的 W。 |
| target 存在，但 access/value/state/strobe/policy 非法 | `SLVERR`，不得发生 mutation/side effect。 |
| GPGPU raw high-bit/LDS leak/range failure 发生在 AXI issue 前 | wrapper first-fault；不发出 AXI；launch invalid/fail-stop。 |
| AXI manager protocol violation | isolate/fail-stop；normalRESP not guaranteed。 |
| cross-domain stale sequence/epoch | fatal quarantine；不得发布 stale completion/fault/action done。 |

若一笔 request 同时超出 aperture 且不符合 project shape，full target decode 首先确定无 target；只要该 request 仍可按协议完成，就返回 `DECERR`。在已知 target 内，shape/policy/value error 返回 `SLVERR`。Malformed channel behavior 仍属于 protocol fault。

### 8.3 No false capability

Capability/readable state 必须由 elaborated implementation manifest 生成。Absent feature 应读为零或根本不生成对应 field；不得把它表现成 software 可能误判为“配置已接受”的 writable zero。尤其不得广告 ASID/GDS、raw instruction counter、poison、lane repair、DVFS、runtime address relocation、AON retention 或 AXI timeout capability。

## 9. CDC, reset and retention

| Crossing | Payload | Primitive/contract |
|---|---|---|
| `clk_hipi -> clk_sys` | control request/response、link/profile/fault | AXI-Lite protocol CDC + status/event mailbox；保留 owner/sequence/epoch。 |
| `clk_gpgpu -> clk_sys` | completion、wrapper fault、drain/epoch、counter snapshot | bounded async mailbox/snapshot；payload 保持稳定直到 ack。 |
| `clk_mem -> clk_sys` | init/valid、first-fault、ECC/refresh/thermal、counter snapshot | first-fault authority 保留在 `clk_mem` protected state；向 `clk_sys` 提供 coherent snapshot。 |
| JTAG TCK -> `clk_sys` | TEST/authorized DEV的`SYSDBG_ACCESS` command/response | one-outstanding async bridge；CDC 后再次检查 lifecycle/allowlist/epoch；TAP reset不得中止已接受事务。 |
| `clk_sys` -> JTAG TCK | optional `SAFE_STATUS` | 单向 coherent snapshot，携带valid/epoch/stale；不得形成反向bus request或side effect。 |

禁止对 multi-bit status 做逐 bit synchronization。Reset 顺序必须先阻止新 allocation，再 drain/quarantine contexts，最后 reset destination state。Mailbox valid 不得脱离匹配 payload 进入新 epoch。所有 trigger 的 reset value 为零；firewall、launch 与 bulk gates 在 reset 时关闭。

`clk_sys` 不是 AON。只有在相关 clock、power 与 snapshot storage 仍可工作时，才保证 CSR/first-fault 可见；POR 可以清除它们。没有 independent supervisor/storage 证据时，不宣称 retention 或 last-gasp write。

## 10. Verification closure

### 10.1 Generated-artifact checks

- 使用真实 compiler parse/elaborate SystemRDL；brace count 或 Markdown table 不构成验证。
- 验证 address-map schema、half-open ranges、`2^64` sentinel、non-overlap、page owner 与全部 holes。
- 将 RDL relative offsets 绑定到五个 pages；由一次 generation 同时产生 RTL/header/RAL/report。
- 对全部 views 的 absolute address、access/reset、field width 与 capability 做 semantic diff。
- 扫描 RTL 与 software 中手写的 duplicate constant、旧 `gpgpu_mem_window_base`、stale fields 与 page-only decode。

### 10.2 Address/formal matrix

| Test class | Required cases |
|---|---|
| DRAM boundaries | `0`、last legal line `0x3FFF_FF80`、last byte `0x3FFF_FFFF`、`0x4000_0000`、跨 region/aperture/4 KiB 的 burst。 |
| GPU raw A | high bits`00/01/10/11`、`0x3FFF_FF80`、`0x4000_0000`、LDS lower/base/last/end、`0xFFFF_FFFF`。 |
| Control pages | 每页 first/last aligned word、`0x4000_4FFC`、`0x4000_5000`、unmapped offsets、全部 high/prefix aliases。 |
| Arithmetic | zero size、maximum legal size、carry to bit 64、underflow、unaligned、multiply overflow、end 恰好等于 aperture end。 |
| Ownership | same address underHOST_OWNED/DEVICE_OWNED/RESULT_READY、launch transition、fault transition、concurrent host/device attempts。 |

Formal properties 必须证明：target select one-hot；holes 上无 target；无 high-bit alias；GPGPU accepted 蕴含 A32 high bits 为零且整条 line 位于授权 buffer；LDS local 蕴含 raw A 不断言；accepted transaction 的 end-exclusive 永不回绕。

### 10.3 CSR/access matrix

- 覆盖每种 RO/RW/WO/W1C/write-pulse/reserved/unmapped behavior、全部 WSTRB patterns，以及 aligned/unaligned accesses。
- AW-before-W、W-before-AW、same-cycle、B/R stall、owner switch attempt withhalf transaction。
- 在 HIPI ARQ replay 与 software duplicate sequence 下验证 doorbell、ACK、snapshot 与 action exactly-once。
- 在 counter update 与 CDC event 并发时验证 64-bit LO/HI snapshot，禁止 torn value。
- first-fault first-wins、later count、clear denial/success、LOCKED SYSDBG零bus request、SAFE_STATUS stale/epoch、LOCKED HIPI authorized recovery。
- IRQ source set/ACK/clear/mask andpolling equivalence。
- 在每个 control phase 注入 reset，验证 stale epoch/quarantine，以及 rejected response 后无 side effect。

### 10.4 System-controller matrix

- 覆盖全部 legal/illegal activity-state edges，且不存在 orphan/competing state encoding。
- 覆盖 compatibility mismatch、DRAM init failure、GPGPU release failure、recoverable degrade、fatal recovery、drain watchdog 与 higher-level reset request。
- Disruptive action 不得在 B handshake 前执行；duplicate sequence 不得执行两次。
- Register manifest 中不得出现 writable clock/root/frequency/lifecycle/base/limit/raw-reset/repair controls。
- Hierarchy 中不得出现 hidden AXI memory master 或 firmware/program-memory block。

Verification tools 保持为 Verilator+C++、SystemVerilog assertions 与 formal apps；按项目 policy 禁止使用 cocotb。

## 11. Downstream artifacts and gates

67-item artifact set 通过以 `address_map_and_system_control_contract.md` 替换冗余的 `minimal_address_firewall_contract.md` 保持总数不变。Ownership 如下：

| Artifact | Required content | Gate |
|---|---|---|
| `ID/address_map.yaml` | ADDRMAP_V1、page owners、holes、initiator policy、2^64 sentinel | G2 |
| `REG/system_registers.rdl` | relative offsets、access/reset/side effect、snapshot/lock | G2 |
| `SYS/address_map_and_system_control_contract.md` | decode/range、controller FSM/actions、page availability、CDC/recovery | G2 |
| `SYS/gpgpu_tl_to_axi_adapter_contract.md` | A32-to-DPA30、LDS leak、raw truth table | G2/G4 |
| `SYS/minimal_host_command_abi.md` | 15 configurable/4 fixed ports、DPA math、doorbell/ack | G2 |
| MAS | concrete decode/FSM/mailbox/register shell/assertions | G3 |
| RTL handoff | RDL compile、map diff、directed raw test、formal/Verilator evidence | G4 |

现有 downstream address-map/RDL/MAS 已 stale，不得通过零散 patch 恢复为 authority。必须从完整的当前 idea source set 重新生成，再与历史 intent 做 semantic diff。

## 12. 本轮删除或收敛的信息

- 删除“32-bit GPU DPA”误称，改为A32 raw byte address + DPA30。
- 删除 runtime `gpgpu_mem_window_base` 和 one-or-few-window 自由度；baseline 只有 DRAM base-zero identity profile。
- 删除只写 LDS base、不写 end/routing 的含糊表达；冻结 `[0x7000_0000,0x7002_0000)` local-only。
- 删除 high-bit truncation、低 page selector、回绕 `base+size` 和 `0xFFFF...` end-exclusive 表达。
- 删除 ASID/GDS writable ABI/capability；四个 unused/incomplete core ports 固定为零。
- 删除 raw `io_inst_cnt_0/1`、generic poison、writable lane repair 和 AXI protocol-timeout register/counter。
- 将`FABRIC_TIMEOUT_LOG`改为`FABRIC_PROGRESS_LOG/WATCHDOG`，明确是project progress policy。
- 删除 software-writable clock/frequency/root、lifecycle、address base/limit、raw reset 和 repair map。
- 删除 host-loadable controller firmware/policy-image 表述；改为 elaborated immutable policy/build manifest 与 modeled authorization input，并将计划产物收敛为 `fixed_function_control_resilience_contract.md`。
- 删除多套 boot/activity/fail-stop 枚举；收敛为 six-state activity model + fault/status bits。
- 删除 address-map 与 RDL 重复的 absolute ownership；采用 global-page/relative-register split。
- 将重复的 `minimal_address_firewall_contract.md` 责任合并到 `address_map_and_system_control_contract.md` 和既有 memory-ownership contract，artifact count 保持 67。

## 13. Open items

| Open item | Owner | Close-by | Required evidence | Fail criterion |
|---|---|---|---|---|
| `OI-ADDR-001` | interconnect_owner | G2/G3 | ADDRMAP_V1 schema、combined generation、symbolic full-decode/no-wrap proof | 任意 overlap/high-bit/page/last-byte alias 或 duplicate authority |
| `OI-GPU-ADDR-001` | gpgpu_wrapper_owner | G4 | raw opcode/address/size/mask directed RTL、LDS isolation、PDS/start-PC range tests | high bits truncated、LDS reaches raw A、invalid raw request issues AXI |
| `OI-CSR-001` | host_abi_owner | G2/G3 | SystemRDL compile/elaboration、access/reset/strobe/lock/snapshot generated views | handwritten offsets、torn snapshot、rejected write mutates state |
| `OI-SYSCTRL-001` | control_security_owner | G3 | six-state FSM、I/O inventory、action/clear/IRQ formal 与 Verilator regression | hidden CPU/master、disruptive action before B、mission recovery deadlock |
| `OI-SYSCTRL-002` | clock_reset_owner | G3/G4 | completion/fault/status mailbox depth、sequence/epoch/reset proof | lost/duplicate event 或 stale state 穿越 reset |
| `OI-ABI-ADDR-001` | software/workload_owner | G2 | kernel-text/PDS/buffer suballocation manifest 与 extended-width arithmetic | START_PC/PDS 超出授权 region 或发生 overflow |

这些 ID 是 audit indices。Downstream `open_item_ledger.yaml` 必须将其映射到唯一 canonical owner/close-by/evidence record，不得创建平行且未关联的 authority。

## 14. Retrieval log and source evaluation

Retrieval date：2026-07-15。

| Source | Type/authority | Used for | Limit |
|---|---|---|---|
| Current `rtl/gpgpu` SV | project primary implementation evidence | port widths、address construction、LDS/PDS/GDS/ASID use path | 不能证明尚未实现的 wrapper/system controller。 |
| Arm IHI 0022H / current Issue L | official primary standard | byte address、burst container、4 KiB、response/decode andcompletion | project subset/page map islocal choice。 |
| Accellera SystemRDL 2.0 | official primary standard | single-source register model、access/side-effect properties | generator/tool behavior 仍需本地验证。 |
| OpenTitan reggen/RACL | official open-source project engineering reference | regwen/shadow/access-policy/generated-view patterns | not a standard andusesTileLink，not copied asprotocol authority。 |
| RISC-V Unprivileged ISA | official primary ISA | EEI-defined endian 与 byte-address invariant | 不定义本 accelerator PA map。 |
| Old address-map/RDL/MAS | stale internal artifact | 保留 five-page intent 并识别历史 failure modes | full-system revision 后明确为 non-authoritative。 |

Queries/topics：

- Arm AXI first-byte address、burst length/end、4 KiB、DECERR/default subordinate、error completion；
- Accellera SystemRDL single-source、software access、W1C/W1S/write-pulse；
- OpenTitan generated register views、regwen、shadow register、role-based register access；
- RISC-V byte address 与 endianness；
- local SV exact symbols：`io_out_a_0_bits_address`、`SourceA`、`lds_base_dispatch`、`is_shared`、`pds_baseaddr`、`gds_base`、`kernel_asid`、`host_asid`。

## 15. Remaining uncertainty

- Raw opcode/size/mask allowlist 仍需 directed RTL closure；address rules 不关闭 operation semantics。
- 精确 RDL register offsets/encodings 是 G2 generated outputs，不在本 audit 中手写。
- Kernel-text/PDS suballocation size 取决于实际 runtime image，必须在 ABI/image manifest 中关闭。
- System controller、CSR shell、mailboxes 与 decode RTL 尚未实现；所有 implementation/verification claims 保持 open。
- Total clock/power loss retention、physical repair、product authentication 与 secure recovery 仍在 baseline evidence 之外。

这些项目关闭前，正确状态是 `architecture-selected / implementation-and-evidence-open`，而不是 implemented、verified 或 signoff-complete。
