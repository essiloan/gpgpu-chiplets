---
title: "存储层级与 3D DRAM 架构"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 4
claude_code_load_id: CC-LOAD-04
claude_code_load_class: required-normative-detail
claude_code_previous: 02-hipi-interconnect-and-host-contract.md
claude_code_next: 04-lifecycle-security-ras-and-dft.md
confidence: medium-high
source_links:
  - "https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "https://developer.arm.com/documentation/dui0534/b/DUI0534B_amba_4_axi4_protocol_assertions_ug.pdf"
  - "https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion"
  - "https://docs.amd.com/r/en-US/pg059-axi-interconnect/Clock-Conversion"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/Core-Overview"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/HBM-Address-Map-and-Protocol-Considerations"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations"
  - "https://docs.amd.com/r/en-US/pg276-axi-hbm/Reliability-Options-Tab"
  - "https://ddr-phy.org/"
  - "https://standards.ieee.org/standard/1838-2019.html"
  - "https://github.com/CMU-SAFARI/ramulator2"
---

# 存储层级与 3D DRAM 架构

> **Claude Code load marker | CC-LOAD-04 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-03 | HIPI/互连/Host](02-hipi-interconnect-and-host-contract.md) · next: [CC-LOAD-05 | Lifecycle/Security/RAS/DFT](04-lifecycle-security-ras-and-dft.md)。读取动作：全文装载 MEM1G_4H、DPA mapping、24 shared contexts、ECC/RMW/init/refresh/scrub 边界；legacy VIP 和 model seed 均不得提升为产品事实。

> 本文是 `gpgpu_chiplets` idea 文档集中 DRAM 与 device-memory 子系统的规范细化。主入口冻结产品范围、容量与 claim boundary；本文冻结可生成的 logical geometry、地址、AXI、ECC/RAS、初始化、验证和物理交接合同。真实 memory technology、PHY、TSV、package、retention 与 silicon timing 仍是 blocker。

## 1. 结论与证据边界

### 1.1 冻结结论

| 项 | 当前架构结论 | 成熟度 |
|---|---|---|
| Device memory | software-managed、non-coherent、1 GiB local aperture | authoritative |
| Stack | 1 base/interface die + 4 x 256 MiB data dies | modeled geometry |
| Logical array | 4 layers x 2 bank groups/layer；每组含8个bank，共64 banks；每个aligned 128-byte beat选择一个layer/group gang并跨8个bank条带化 | authoritative model contract |
| Bank datapath | gang内每个bank贡献一个128-bit/16-byte slice，8-bank并行合成1024-bit/128-byte user beat | authoritative model contract |
| Logic clock | `clk_mem=500 MHz` 只驱动 controller、AXI fabric termination 与 deterministic model | authoritative integration contract |
| Physical memory | technology、data rate、clock/strobe、training、deskew、bump/TSV、SI/PI/thermal 未选 | `TBD-blocking: OI-MEM-004/OI-PKG-*` |
| Compliance | 不声明 JEDEC HBM/Wide I/O 或 DFI compliance | authoritative non-claim |

### 1.2 当前 RTL 证据

远端 `rtl/dram` 当前只有 `DRAM_AXI_VIP.sv`、配置 JSON 与 testbench。审计时的直接证据为：1024-bit AXI data、8-bit ID、单 read context、单 write context、256 MiB sparse associative storage、1 GHz/50-cycle read/20-cycle write defaults、FIXED/INCR/WRAP 行为和 testbench-only backdoor tasks。它没有 1 GiB/64-bank geometry、refresh、ECC sidecar、scrub、repair、thermal、training 或 product PHY；`force_error` 还尝试写 parameter，不能作为合法 runtime control。

因此旧 VIP 是迁移输入，不是目标 controller。允许整体替换 `rtl/dram`，但禁止把文档完整度、行为模型或 blackbox 端口解释为物理 DRAM 已实现。

### 1.3 权威源分层

- AXI channel、burst、ID ordering 与 4 KiB boundary 服从 Arm `IHI 0022H`；项目只收窄能力，不重定义 AXI。
- AMD/Intel HBM controller 文档仅用于校准 bank/address、ECC RMW、initialization、temperature、monitoring 等工程问题，不用于把本项目标记为 HBM。
- DFI 资料只证明 controller/PHY 需要明确接口、初始化和 training 合同；当前 logical TSV model 不是 DFI。
- Ramulator 2.0/DRAMSys 类模型只作为 command-level model architecture 的参考；不把其某个 DRAM standard timing复制成项目 technology claim。
- 真实 memory vendor datasheet、JEDEC standard、PHY/package collateral 缺失时，所有 physical timing 和 reliability 结论保持 open。

## 2. Memory hierarchy 与一致性模型

| 层级 | 位置 | 责任 | 禁止推断 |
|---|---|---|---|
| Register/local buffer | frozen GPGPU | 算子临时值 | 不推断可容纳模型权重 |
| L1/shared/scratchpad | frozen GPGPU | tile-local reuse | 不新增 system coherency |
| L2 | frozen GPGPU | miss aggregation、writeback、coalescing | 不宣称完整 end-to-end ECC |
| GPGPU memory adapter | logic die | raw A/D to AXI、source/ID scoreboard、error fail-stop | 不修改 frozen core |
| AXI4 data fabric | `clk_mem` termination | 2 master x 1 slave、owner/ID/order/backpressure | 不承载 CSR |
| DRAM controller | logic die | AXI admission、transaction/order、address decode、scheduler、ECC/RMW、refresh/RAS | 不等同于旧 VIP |
| Logical TSV boundary | model boundary | command/tag/data/check/status | 不等同于 physical pins |
| Base + data dies | blackbox | sparse storage、row state、fault/refresh/test behavior | 不进入 ASAP7 array area/timing |

Baseline 是 **software-managed non-coherent accelerator memory**：host 通过 HIPI provisioning/readback aperture 显式传输；driver/runtime 管理 host cache maintenance、ownership 和 fence；不实现 snoop、directory、shared page table、PASID/SVM 或 host/GPGPU coherent atomics。

## 3. 地址、ownership 与 region contract

### 3.1 地址层级

必须区分三类地址：

1. Host buffer address：只存在于 host driver/runtime，不直接进入 device translation。
2. 64-bit system PA：由 `address_map.yaml` 统一生成global aperture/page，覆盖 DRAM、MMIO、CSR/debug 与 reserved holes；范围统一使用半开区间。
3. 30-bit device physical address `DPA`：只表示 1 GiB DRAM aperture 内 offset。

`ADDRMAP_V1`由全局address-map owner冻结`DRAM_SYS_BASE=0x0000_0000_0000_0000`；该值不属于`MEM1G_4H` geometry参数。`parameters.scala`中的`DramAddressMapProfileIdMirror`与`DramSystemPaBaseMirror`仅是生成/一致性检查镜像，既不能独立配置，也不能覆盖`address_map.yaml`。转换规则为：

```text
accept iff system_pa >= DRAM_SYS_BASE
        and system_pa - DRAM_SYS_BASE < 0x4000_0000
dpa = system_pa - DRAM_SYS_BASE
```

由于base为零，host/HIPI data path的合法DRAM system PA与zero-extended DPA数值相同，但类型/权限仍不同。32-bit `GPU_addr` 是frozen raw byte address，不是32-bit DPA；wrapper先要求`GPU_addr[31:30]==0`，再以`system_pa={34'b0,GPU_addr[29:0]}`进入data fabric。不存在`gpgpu_mem_window_base`加法、运行时重定位或截断。Baseline 不解释`kernel_asid/asid`，也不建立IOVA/page-table translation。

Ventus在LSU内将`[0x7000_0000,0x7002_0000)`识别为128 KiB local LDS窗口，并在进入L2/raw A前分流；它不是DPA或system PA。全局map故意让该数值落在default-deny hole中，任何错误外泄都必须在GPGPU adapter触发first-fault，不能alias到DRAM或CSR。

### 3.2 Static access 与 ownership

| Initiator | 允许访问 | 拒绝与恢复 |
|---|---|---|
| GPGPU adapter | `DEVICE_OWNED` 的固定 DPA window | wrapper first-fault、阻断新请求、drain/epoch quarantine、同步 core reset；不伪造 raw D success |
| HIPI bulk | lifecycle/policy 允许且当前 `HOST_OWNED` 或 `RESULT_READY` 的 buffer | AXI `DECERR/SLVERR` + management first-fault |
| HIPI/`SYSDBG_ACCESS` control | 仅 GPGPU/system CSR；SYSDBG只在TEST/authorized DEV且访问allowlist；LOCKED无JTAG bus owner；TAP-local SAFE_STATUS不发AXI request；均不访问DRAM data fabric | decode miss=`DECERR`；known-target policy/shape fault=`SLVERR` + audit |
| System controller | direct control/status与固定sequencer request；不是通用 AXI memory master，也不通过隐藏backdoor读写DRAM | fail closed；只有显式DRAM init/BIST model interface可改变memory validity |

`HOST_OWNED -> DEVICE_OWNED -> RESULT_READY` 转换必须由 descriptor/doorbell/completion fence 原子关联。Host 不得在 device-owned 时写 weight/KV/workspace；GPGPU 不得在 provisioning fence 前启动。Write completion 只有在 data、ECC sidecar 与必要 RMW 已到 logical final destination 后才可成为 load fence 的输入。

### 3.3 Device region map

Region 只使用 DPA offset；所有边界按 128-byte beat 对齐并由单一 `address_map.yaml` 生成：

| Region | DPA offset | 容量 | End exclusive | 责任 |
|---|---:|---:|---:|---|
| Weight image | `0x0000_0000` | 416 MiB | `0x1A00_0000` | P1 W8 image + manifest/alignment margin |
| FP32 KV | `0x1A00_0000` | 96 MiB | `0x2000_0000` | 80 MiB allocation + guard |
| Activation/workspace | `0x2000_0000` | 192 MiB | `0x2C00_0000` | tiles、attention、logits、spill |
| Token I/O | `0x2C00_0000` | 16 MiB | `0x2D00_0000` | prompt/output/sampling buffers |
| Runtime metadata / kernel text | `0x2D00_0000` | 16 MiB | `0x2E00_0000` | descriptors、tables、revision manifests与当前launch的kernel-text suballocation；`START_PC`必须4-byte aligned并落入该授权范围 |
| Diagnostic buffer | `0x2E00_0000` | 32 MiB | `0x3000_0000` | trace payload、BIST scratch、model dumps；不是 first-fault authority |
| Reserved/guard | `0x3000_0000` | 256 MiB | `0x4000_0000` | default deny；不得静默成为第二 model slot |

在`ADDRMAP_V1`下，上表每个DPA边界的system PA数值相同；这只是base=0的profile结果，不允许driver把host virtual/buffer address当作DPA。每次burst必须完整位于一个DRAM region和一个ownership buffer；即使首地址合法，末地址跨到下一region/guard也必须拒绝。

First-fault、reset cause、ECC/refresh/thermal summary 与 repair digest 必须存放在 controller-local protected state 和 `clk_sys` management CSR/snapshot 中，不得只写入可能已故障、未初始化或被 reset 隔离的 DRAM diagnostic region。当前系统没有真实 AON/retention 域，因此 total clock/power loss 后不声明可读。

### 3.4 无回绕range与burst检查

地址检查不得使用会在64 bit回绕的`addr+size<=base+limit`。统一使用至少65-bit中间量：

```text
beat_bytes  = 1 << AxSIZE
burst_bytes = (AxLEN + 1) * beat_bytes
end_excl_65 = {1'b0, AxADDR} + burst_bytes

accept iff end_excl_65[64] == 0
       and AxADDR >= aperture_base
       and end_excl_65 <= {1'b0, aperture_end_exclusive}
       and AxADDR[11:0] + burst_bytes <= 4096
       and first/last byte resolve to the same DRAM region and ownership buffer
```

Internal profile进一步要求`AxSIZE=7`、`AxLEN=0..15`和`AxADDR[6:0]=0`。GPGPU raw request在64-bit AXI allocation前先完成32-to-30-bit high-bit、opcode/size/mask和line containment检查；HIPI bulk保留完整64-bit source PA到decode后再计算DPA。任何carry、underflow、misalignment、4 KiB/aperture/region/buffer跨界都不允许通过masking或rounding修复。

## 4. 修正后的 MEM1G_4H geometry

### 4.1 Geometry

| 参数 | 值 | 语义 |
|---|---:|---|
| `STACK_COUNT` | 1 | 不做 multi-stack striping |
| `BASE_INTERFACE_DIE_COUNT` | 1 | 0 user bytes，logical fanout/status/test abstraction |
| `DATA_DIE_COUNT` | 4 | `layer0..3`，每层 256 MiB |
| `BANK_GROUPS_PER_DIE` | 2 | project scheduling group，不宣称 JEDEC bank-group encoding |
| `BANKS_PER_GROUP` | 8 | 一个full beat并行访问的bank-slice数量 |
| `BANKS_PER_DIE` | 16 | 2 x 8 |
| `TOTAL_BANKS` | 64 | 4 x 16 |
| `ROWS_PER_BANK` | 1024 | model row count |
| `COLUMNS_PER_ROW` | 1024 | 每bank的column数量；同一gang的8个bank使用相同column |
| `USER_BYTES_PER_COLUMN` | 16 | 每bank每column贡献16 bytes |
| `USER_CAPACITY_PER_BANK` | 16 MiB | 1024 x 1024 x 16 bytes |
| `USER_CAPACITY` | 1 GiB | 64 x 16 MiB |
| `BEAT_BANK_COUNT` | 8 | 被选中layer/group gang中的8个bank并行贡献数据 |
| `BANK_SLICE_DATA_BITS` | 128 | 每bank贡献16 user bytes |
| `USER_PAYLOAD_BITS` | 1024 | 128 user bytes/cycle logical maximum |
| `BYTE_MASK_BITS` | 128 | AXI `WSTRB` |
| `ECC_CHECK_BITS` | 72 | 8 x 9-bit SECDED sidecar；不计入 user capacity |

关键修正是：**`dpa[6:4]`既是128-byte beat内16-byte chunk索引，也是该chunk实际落入的bank-within-group；不能只观察aligned beat首地址而把它删除。** 一个full-beat覆盖`base+0..127`全部byte address，因此`[6:4]`在该次传输内遍历0..7；controller选择`{layer, bank_group, row, column}` gang，并把8个128-bit bank slices并行拼成1024-bit data。Aligned `AxADDR[6:0]=0`只说明beat边界，不代表整个beat只访问bank 0。

### 4.2 Canonical DPA mapping

```yaml
dram_address_mapping:
  dpa_bits: 30
  byte_in_beat: "dpa[6:0]"
  byte_in_bank_slice: "dpa[3:0]"
  bank_within_group: "dpa[6:4]; also selects the 16-byte chunk within one 128-byte beat"
  data_die_layer: "dpa[8:7]"
  bank_group: "dpa[9]"
  column: "dpa[19:10]"
  row: "dpa[29:20]"
  bank_identity: "{data_die_layer, bank_group, bank_within_group}"
  aligned_line_tuple: "{row, column, bank_group, data_die_layer}; one line spans all eight bank_within_group values"
```

容量证明：

```text
4 layers x 2 groups/layer x 8 banks/group
x 1024 rows/bank x 1024 columns/row x 16 bytes/column
= 1,073,741,824 bytes = 1 GiB
```

Sequential 128-byte lines先跨4个data layers，再跨2个bank groups，之后递增column；每条line同时覆盖所选gang的8个bank，因此连续8条line覆盖8个gang、共64个bank slices。Baseline 不启用 XOR/hash mapping；未来只有 workload trace 证明stride aliasing时才允许新profile，并必须保持software-visible DPA region不变或显式version bump。

## 5. AXI4 slave 与 transaction contract

Arm `IHI 0022H` 将read/write address、write data、write response和read data定义为五个独立channels，要求VALID及payload保持到handshake、manager不得等待READY才assert VALID、write response晚于AW与最后W acceptance、burst不跨4 KiB且error不终止剩余beats。项目profile进一步收窄为：

| 字段 | Baseline |
|---|---|
| Data/address/ID | 1024/64/8 bit |
| Legal IDs | GPGPU `0x00..0x0F`；HIPI `0x10..0x17` |
| Unique-in-flight | 每个downstream ID在read/write两类中合计最多一个live transaction，terminal response前不得复用；24 shared slots按ID索引 |
| Transfer size | `ARSIZE/AWSIZE=7`，128 bytes |
| Burst | INCR only，1..16 internal beats；FIXED/WRAP rejected |
| Alignment | start address 128-byte aligned |
| Boundary | 不跨 4 KiB、DRAM aperture、region/ownership buffer |
| Memory attribute | `AxCACHE=0010` Normal Non-cacheable Non-bufferable；project禁止跨transaction write merge/prefetch/early response，只允许HIPI同一transaction内部8:1 pack/serialize |
| Protection/optional | GPGPU `AxPROT=001`，HIPI bulk `010`；`AxLOCK=0`、`AxQOS=0`、`AxREGION=0`、USER absent；AxPROT不是firewall authority |
| Atomics/exclusives | baseline不支持 AXI exclusive/locked/atomic；GPGPU raw opcode truth table在 G4 前关闭 |
| Ordering | same-ID ordered；different-ID burst completion可重排；read/write不同channel无隐含ordering；baseline禁止R beat interleave |
| Write response | 每burst恰好一个B；必须等待AW与expected final W acceptance以及ECC/RMW logical commit/failure；`BVALID`不等待`BREADY` |
| Read response | 恰好`ARLEN+1` beats；error也不得截短；`RLAST`只在最后beat；`RVALID`不等待`RREADY`且stall时稳定 |
| Error code | decode miss=`DECERR`；已decode但policy/shape/disabled-target/DRAM/ECC/init fault=`SLVERR`；`EXOKAY`不生成；内部cause另存 |

### 5.1 五通道依赖与 write ingress

AXI允许W在AW之前、同周期或之后到达。Manager必须独立驱动`AWVALID/WVALID`并保持payload直到handshake；subordinate可以等待VALID才驱动READY。因此旧的“AW和W必须独立接受、不能等待另一channel VALID才assert READY”已删除。项目采用以下低复杂度、协议合法的write ingress：

1. Fabric全局同时只维护一个active W burst；AW只有在write owner空闲、ID/transaction slot、deny sink和response资源可用时才handshake。
2. AW handshake原子记录`owner/ID/address/AWLEN/AWSIZE/AWBURST/attributes/epoch`和expected beat count。中央W ingress在无owner时保持`WREADY=0`；per-master register slice可以缓存W-before-AW，但必须保留端口身份，不能跨master合并。
3. 中央W只允许owner前进。Expected final beat必须与`WLAST`同一handshake；early、missing或late WLAST是manager protocol violation，进入first-fault/isolation/fail-stop，不得通过提前B或静默丢beat修复。
4. W owner在expected WLAST handshake后释放，因此下一AW可进入；该write的ID slot继续保留到B handshake。这允许多个data-complete writes等待B，同时避免AXI4无WID时的data interleave。
5. Address decode miss和known-target deny都使用protocol-compliant sink完整吸收expected W beats，再分别返回一次`DECERR`或`SLVERR`。B response必须在commit/failure确定后assert并在BREADY stall时稳定。
6. AR与AW使用独立arbiter/resource check。当前W owner停顿可以阻止后续write，但不得无理由阻断可独立服务的read。AXI没有protocol timeout；watchdog只能在仍可完整履行channel obligation时返回`SLVERR`，否则走isolate/fail-stop/coordinated reset。

### 5.2 Context 与 queue 去重

此前 `32/24/8 total/read/write contexts` 同时被解释为 requester ID budget、AXI transaction table 和 DRAM scheduler queue，且 8-entry write partition 无法容纳合法的 all-write 24-ID workload。修正后分为：

| 资源 | Baseline | 原因 |
|---|---:|---|
| `AXI_TXN_SLOTS` | 24 shared dynamic slots | 严格来自 16 GPGPU + 8 HIPI unique IDs，不做 read/write硬分区 |
| `MEM_OP_QUEUE_DEPTH` | 32 implementation seed | burst beat、RMW、scrub等 memory ops；G3 由 occupancy trace确认，不是额外 AXI outstanding |
| AW/W ingress | one active W owner + per-channel registered/skid capacity | AW/W可任意skew；W-before-AW可被per-master slice保存或由`WREADY=0`反压；中央入口不接受无owner W |
| Read-return buffer | `TBD-blocking: OI-MEM-002` | 由 native return backpressure、最大 burst 和 AXI R stall推导 |
| Maintenance reserve | `TBD-blocking: OI-MEM-002` | refresh不得因 demand queue满而饿死；deadline语义由`OI-MEM-004`拥有 |

Controller可以跨不同IDs重排到空闲banks，但必须：同ID response有序；同一或overlapping address的hazard有序；写数据按AW acceptance顺序绑定到expected WLAST；读burst内部beat顺序与RLAST正确；一旦开始一个R burst即服务到RLAST，不与另一RID做beat-level interleave；reset epoch后任何stale response均fatal/quarantined。AXI不提供different-ID或read-vs-write的隐含依赖顺序，software/adapter必须等待terminal response或使用明确fence。

### 5.3 Partial write、all-zero strobe 与 ECC atomicity

`WSTRB`可以使一个128-bit slice全写、全保留或部分byte更新。全部128个strobe为0是AXI合法no-op：仍须接收全部W beats、执行地址/policy检查并返回一次B，但不得读取旧line、触发RMW或修改data/check/valid。对于非全0且任一slice不是全写的情况，SECDED覆盖完整128-bit slice，因此必须执行原子read-modify-write：读取旧data/check、先处理旧UE、合并bytes、重新编码、提交data/check。RMW期间对同一128-byte line加hazard lock；旧data发生UE时写失败且不做部分commit。AMD PG276同样指出ECC与undersized/unaligned write会引入RMW，这里只采用该通用约束，不继承其HBM transaction width。HIPI bulk baseline只发全1 strobe；GPGPU mask可触发partial RMW，具体allowlist由raw truth table关闭。

## 6. Controller 与 logical TSV interface

```text
axi_mem_fabric_2m1s
  -> axi_ingress_and_firewall
       AR/AW/W independent capture, legality, owner, ID, epoch
  -> axi_transaction_table[24]
       same-ID ordering, address hazards, response assembly
  -> memory_op_queue[32 seed]
       burst expansion, demand, ECC RMW, scrub, BIST
  -> bank_scheduler
       8 layer/group gangs x 8 bank slices, row-hit preference, age override, write drain,
       refresh debt and maintenance admission
  -> ecc_encode_decode_and_rmw
  -> wide_tsv_native_if_model
  -> base_interface_blackbox
  -> data_die_blackbox[4]
```

### 6.1 Scheduler invariants

- 每个物理bank维护一个open-row tracker；full-line profile下同一gang的8个bank必须以相同row/column原子调度，任何lane-selective maintenance也不得破坏gang数据拼接与ECC归属。Row-hit preference必须受age limit限制。
- Read/write direction batching可减少 turnaround，但 write drain不得无限阻塞 reads，read priority也不得让 writes或 B response饿死。
- GPGPU/HIPI requester均有 bounded progress；具体 cycle bound由 `traffic_matrix.yaml`、queue depth与 timing profile共同生成，idea阶段不发明固定 timeout。
- Refresh deadline高于普通 demand；demand queue满不能阻止 refresh bookkeeping和 forced-refresh进入。
- Scrub、BIST、repair retest为低优先级 maintenance，除非纠正失败或安全策略升级为 fatal。
- 每个 arbitration decision记录 requester、age、bank、row-hit、refresh/thermal阻塞原因，支持 trace重放。

### 6.2 Logical TSV channels

| Channel | 必需 payload | 说明 |
|---|---|---|
| command | op、layer/group/row/column、bank-lane enable、tag、epoch、integrity | full beat默认启用gang内8个bank；exact tag/integrity width在 `OI-MEM-002` 关闭 |
| write | `wdata[1023:0]`、`wmask[127:0]`、`wcheck[71:0]` | check bits随 data sidecar存储 |
| read | `rdata[1023:0]`、`rcheck[71:0]`、tag | controller执行 decode/correction |
| response/status | accepted/done/error、refresh/init/training/fault abstraction | status不能替代 check bits |

旧接口只有 `rdata + ecc_status`、却又声称 logic-die controller执行 ECC，无法表示 check-bit存取，现已修正。Physical implementation可以在未来把 ECC功能重分配到 base die/PHY，但必须建立新 profile并证明 end-to-end等价；当前 1024 bit只表示 user payload，不表示实际 signal TSV count。

## 7. ECC、scrub、repair 与 data validity

### 7.1 SECDED contract

每个 128-bit slice 使用 8 个 Hamming位置 parity加 1 个 overall parity，共 9 check bits；8 slices总计72 bits。该模型要求：

- 单 bit data/check error被纠正并记录 CE；双 bit error被检测为 UE。
- SECDED不保证所有三 bit及以上错误可检测，文档和 capability bit不得写成任意多 bit protection。
- CE返回 corrected data，并可排队 rewrite；UE data不得成为 valid inference output。
- HIPI/AXI requester收到 `SLVERR`；冻结 GPGPU raw D无 error bit，使用 wrapper fail-stop/reset containment。
- Address/command/tag/queue storage需要独立 parity/ECC或duplication；data SECDED不等于 end-to-end fabric/TSV integrity。
- Syndrome、DPA、layer/group/bank/row/slice、requester、transaction ID、epoch和operation必须进入 first-fault snapshot。

### 7.2 Initialization 与 validity

ECC enabled memory不能把未写入的 check bits当作有效。Behavioral model必须为每个 allocated line维护 valid state：

- reset后 data plane保持关闭，直到 controller init、model geometry check、repair manifest policy和ECC engine self-test完成。
- 正常 AXI provisioning write同时创建 data/check/valid；testbench preload必须走同一 encoder/helper并记录 manifest，不能只改 `mem_storage`。
- 未初始化 read产生 `UNINITIALIZED_READ` fault；不静默返回全零。若测试选择 zero-initialized profile，必须显式生成 zero data + valid ECC并记录初始化成本。
- `rst_mem_n`或fatal recovery会清空 transaction/order/epoch和allocation-validity authority；即使 blackbox bytes仍存在，software也必须重新 init/provision，除非未来 retention profile有证据。

### 7.3 Scrub 与 repair

`parameters.scala`导出的`DramScrubIssueIntervalIdleCyclesModelSeed=4096`只用于deterministic smoke regression，不是architecture reliability requirement。对1 GiB aperture，固定“每4096个idle cycles发一个line”的覆盖时间取决于持续idle比例，不能表达产品目标。Scrub profile仍必须给出coverage range、full-pass deadline、最大带宽/功耗占比、pause/resume、CE rewrite、UE policy、QoS、temperature mode和可观测进度；值由`OI-MEM-005`关闭。Regression使用该seed时必须写入run manifest，不得投影为产品值。

同理，`2 spare rows/bank` 和 `1 spare TSV path/slice` 不再是 product geometry冻结值。Behavioral fault model可以带显式 run-profile seed来验证 BIRA/BISR、remap、repair-exhausted和post-repair retest；真实数量、fuse/NVM格式、manufacturing yield与lane repair需要 memory/package collateral。

## 8. Timing、refresh、power 与 thermal

### 8.1 Deterministic compatibility timing

下列值仅保留为 `DRAM_MODEL_V0_COMPAT` smoke/regression seed，测量点必须明确；它们不属于 `MEM1G_4H` physical geometry，也不得用于 JEDEC timing或retention claim：

| Parameter | Seed cycles @ `clk_mem` | Measurement point |
|---|---:|---|
| `READ_ROW_HIT_LATENCY` | 24 | scheduler issue -> first read beat available |
| `READ_ROW_MISS_LATENCY` | 48 | scheduler issue -> first read beat available |
| `WRITE_FULL_COMMIT_LATENCY` | 20 | final W beat accepted -> data/check committed；不含 partial RMW |
| `DIRECTION_TURNAROUND` | 4 | last data beat in old direction -> first in new direction |
| `REFRESH_DEADLINE_PER_LAYER` | 3900 | maximum model cycles between required layer refresh grants |
| `REFRESH_BLOCK` | 32 | selected layer unavailable after refresh grant |
| `SCRUB_ISSUE_INTERVAL_IDLE` | 4096 | deterministic regression issue seed only；不定义full-pass可靠性目标 |

不再保存重复的 ns常数；工具使用选定 clock period从 cycle字段派生并在报告中显示。`REFRESH_BLOCK=32` 也不再以“bank数翻倍所以翻倍”为理由，因为 refresh latency不能从 bank count线性推导。未来 command-level model必须把 ACT/PRE/RD/WR/REF constraints、command bus conflict和power states放入独立 timing profile；可参考 Ramulator 2.0/DRAMSys，但参数必须来自选定 technology。

### 8.2 Refresh debt 与状态

- 每 layer维护 deadline、debt、in-progress、forced和overdue状态；四 layer错峰只是 model policy。
- 在 deadline前允许有限 pull-in/postpone；最大debt未由 memory technology关闭前保持 `OI-MEM-004` blocker。
- 任何 overdue都记录 fatal model fault；不能靠丢弃 refresh恢复性能数字。
- Refresh控制 leaf、fault capture和必要counter不参与 bulk clock gating；`clk_mem` root保持运行。
- Baseline行为模型只支持 `RESET -> INIT -> READY -> QUIESCED/DEGRADED -> FAILED`；不广告 self-refresh、power-down、retention或power-off data preservation。

### 8.3 Thermal 与 physical blocker

`temp_warn/temp_crit` 是抽象输入，不是实现过的 sensor或校准温度。Warn使issue rate按有界policy throttle；critical停止新allocation/request。已接受且well-formed的AXI transaction只有在仍可返回完整read beat count或在expected WLAST后产生单一B时才可用`SLVERR`结束，否则执行isolate/fail-stop/coordinated reset；GPGPU执行wrapper fail-stop。阈值、采样率、hysteresis、debounce、sensor失效、独立emergency path和stack thermal model均由package/memory owner关闭。

真实 profile至少需要：memory standard/vendor/device revision、controller-PHY interface、data rate与frequency ratio、forwarded clock/DQS/strobe、reset/power sequencing、initialization/training/calibration、lane/TSV repair、DBI/parity/CRC、refresh/temperature modes、bump map、RLC/parasitic、SI/PI、PDN、thermal/mechanical、KGD与assembly/test collateral。DFI 6.0在2026年加入HBM support，但当前项目没有选定DFI profile，因此只列为候选接口标准。

## 9. RAS、fault containment 与 observability

| Fault class | Detection/model | Requester result | Durable-enough evidence |
|---|---|---|---|
| Address/attribute violation | ingress legality/firewall | `DECERR/SLVERR`；GPGPU fail-stop | `clk_sys` first-fault snapshot |
| AXI/order/protocol violation | channel/ID/epoch assertions | fatal quarantine | protocol trace + first-fault |
| CE | SECDED decode | corrected data + counter + optional rewrite | saturating counter、syndrome/location |
| UE | SECDED decode/RMW old-data check | AXI `SLVERR` or GPGPU fail-stop | first-fault + affected line invalid |
| Refresh overdue | deadline/debt checker | memory degraded/fatal | per-layer debt/last-refresh |
| Uninitialized read | validity bitmap | error/fail-stop | DPA/owner/epoch |
| Queue timeout/starvation | age/progress monitor | controlled fault | queue age/high-water/arbitration reason |
| Thermal warn/critical | abstract input | throttle / stop-drain-fail | sampled status while clocks remain alive |
| Training/init/repair fail | future PHY/model state | data plane remains closed | init state/fail code/manifest digest |

Counter set至少包含 per-requester bytes/transactions/stall、read/write/turnaround、row hit/miss、bank/group occupancy、queue high-water/age-limit、refresh blocked/debt/forced/overdue、RMW、scrub progress、CE/UE、thermal throttle和fault class。Snapshot必须原子或 versioned；counter本身不能存放在受测 DRAM。

## 10. Performance contract

`1024 bit x 500 MHz / 8 = 64 GB/s` 仅在每个 `clk_mem` cycle完成一个128-byte **user payload** beat时成立；它不是physical DDR pin rate、双向合计、ECC-inclusive rate或achieved bandwidth。`38.4 GB/s`保留为`MEM-SEQ-RD`的60% target-not-demonstrated gate，适用条件固定为：128-byte aligned、INCR、full-line、无fault injection、无thermal throttle、初始化完成、覆盖8个layer/group gangs及其64个bank slices，并报告refresh开销。

必须同时报告以下场景，不能只用单一顺序流替代：

| Profile | Traffic | Required report |
|---|---|---|
| `MEM-SEQ-RD` | long aligned reads，bank-interleaved | payload GB/s、row-hit、refresh loss、p50/p95 latency |
| `MEM-SEQ-WR` | full-line writes | payload GB/s、B latency、write-drain、turnaround |
| `MEM-MIXED` | workload-derived read/write mix | requester fairness、direction switches、tail latency |
| `MEM-RANDOM` | row-miss/bank-conflict stress | progress bound、row policy、queue age |
| `MEM-PARTIAL-RMW` | byte/slice masks | useful-byte GB/s、RMW amplification、hazard stalls |
| `MEM-RAS` | refresh/scrub/CE/UE injection | service loss、containment、recovery |
| `MEM-THERMAL` | warn/critical throttle | bounded response与降级带宽 |

AMD HBM资料表明address mapping、page-hit rate、direction turnaround和ECC RMW会显著改变效率；本项目据此要求分项计数，但不复制AMD HBM的具体channel/pseudo-channel或32-byte transaction配置。

## 11. Verification、DFT 与 implementation boundary

### 11.1 Verilator + C++ verification

本项目不用 cocotb。DRAM controller/model verification使用 Verilator + C++、SystemVerilog assertions/cover、静态检查和必要formal app：

1. 对全部`2^23`个128-byte aligned lines执行DPA -> `{row,column,group,layer}` -> DPA bijection；再枚举每line的128个byte offsets，证明`dpa[6:4]`恰好覆盖gang内8个bank且每bank获得连续16-byte contribution，同时验证region boundaries。
2. AXI五channel VALID/payload稳定性与dependency、W-before-AW/AW-before-W/simultaneous、one-active-W、expected WLAST、all-zero/partial WSTRB、B-after-AW-and-final-W、R完整error burst、4 KiB/aperture/ownership boundary、same-ID order、cross-ID burst reorder/no-R-beat-interleave和reset epoch。
3. Full/partial write、每个slice mask组合、RMW race、UE-on-old-data与无partial commit。
4. 每个SECDED codeword的全部single-bit位置、代表性/系统化double-bit、>=3-bit non-guarantee与syndrome/fault路径。
5. Row hit/miss、8-gang contention/parallelism、64-bank-slice lane coverage、age override、read/write drain、refresh debt/forced/overdue。
6. Scrub pause/resume、CE rewrite、UE、BIST/repair manifest、repair exhausted和retest。
7. Uninitialized read、preload生成ECC、reset-with-outstanding、stale response、thermal warn/critical。
8. P0/P1 workload trace replay和第10节全部性能profile，固定seed/build/profile manifest。

Model storage应保持 sparse，避免为1 GiB regression强制分配完整 host memory；每个 sparse line同时保存 data、check、valid和fault metadata。Backdoor API只在 testbench namespace可见，调用必须计数并写run manifest。

### 11.2 DFT

必须分离三类证据：

1. `dram_stack_controller`与digital shell属于logic-die scan/ATPG；queue/array先按post-synthesis mapping分类，flop logic不泛化为MBIST。
2. `dram_stack_blackbox`只执行model-level destructive BIST/fault regression：逐layer/group/bank、address uniqueness、candidate March/checkerboard/walking、mask/row、ECC/RMW/init/refresh/scrub、repair-disabled与显式modeled-repair run。Algorithm按model fault class选择，不由“March C-equivalent”一个名称替代；完成/中止后data validity和ownership必须重新初始化。
3. Base/data-die array、physical TSV/package与supplier repair属于product collateral blocker；behavioral bitmap/loopback不证明manufacturing defect coverage、spare capacity、KGD或yield。

IEEE 1838-2019定义die-centric access，但当前base/data dies是blackbox。Per-die wrapper、serial/FPP access、assembly-stage topology和patterns由memory supplier/package owner提供；FPP width、framing和serial order不冻结。Present reachable die可bypass，missing die不能执行自身bypass。Wide-TSV test必须分别覆盖1024-bit payload、128-bit mask、72-bit check、command/control/status/clock/reset，并把behavioral open/short/coupling/lane-map abstraction与physical claim分开。详细合同见 [15-dft-jtag-test-architecture-audit-and-closure-plan.md](15-dft-jtag-test-architecture-audit-and-closure-plan.md)。

### 11.3 Synthesis 与 physical boundary

ASAP7 synthesis/P&R只包含 logic-die controller、queues、ECC/RAS/DFT digital shells和logical boundary registers。Storage arrays、base/data dies、physical PHY、TSV/package/thermal models全部blackbox并从面积、时序和功耗总计中单列 excluded/unknown；不能按零面积、零延迟或已闭合处理。1024+72-bit path必须有pipeline、congestion、toggle power和CDC/CTS evidence。

## 12. Required generated artifacts

| Artifact | 唯一责任 |
|---|---|
| `dram_blackbox_architecture.yaml` | profile/version/claim、module split、state machine |
| `dram_stack_geometry_and_address_map.yaml` | corrected bit fields、capacity proof、regions |
| `dram_stack_controller_contract.md` | AXI admission/order/queue/scheduler/RMW |
| `dram_stack_tsv_contract.md` | logical command/data/check/status与physical blockers |
| `dram_timing_refresh_ras_model.yaml` | timing profile、refresh debt、ECC/scrub/fault/thermal |
| `address_map.yaml` | `DRAM_SYS_BASE`、DPA window、MMIO/reserved；唯一system PA authority |
| `workload_performance_budget.yaml` | 第10节traffic definitions、KPI、counter和trace provenance |
| `requirement_traceability.yaml` | DRAM requirement -> implementation -> test/assertion/coverage/evidence |

`03-memory-and-dram-architecture.md` 是领域规范真值；`parsed_idea.json` 是machine projection；`llm-workload-dram-ventus-fixed-profile.md` 只拥有model sizing、region需求与Ventus参数。不得在三处各自维护相互独立的DRAM配置。

## 13. 检索与来源记录

检索日期：2026-07-14。主要检索目标为 AXI legality/ordering、stack/bank组织、address mapping、ECC/RMW/init/scrub、controller/PHY边界、3D test和cycle-accurate model结构。

| Source | 类型/用途 | 采用边界 |
|---|---|---|
| [Arm AMBA AXI/ACE IHI 0022H](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf) | 官方规范；AXI channel、4 KiB、ID/order | normative AXI依据 |
| [Arm AMBA 4 AXI4 Protocol Assertions User Guide, DUI 0534B](https://developer.arm.com/documentation/dui0534/b/DUI0534B_amba_4_axi4_protocol_assertions_ug.pdf) | 官方verification guide；channel stability/dependency、burst/ID assertion taxonomy | assertion规划参考；不替代本项目formal/test evidence |
| [AMD PG059 Width Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Width-Conversion) | 官方vendor文档；32..1024-bit conversion、pack/serialize、length变换公式 | 支持8:1 converter检查；不复制AMD IP实现或上限作为HIPI标准事实 |
| [AMD PG059 Clock Conversion](https://docs.amd.com/r/en-US/pg059-axi-interconnect/Clock-Conversion) | 官方vendor文档；async mode按channel FIFO、latency和system clock constraints | CDC结构交叉检查；不证明本项目bridge已实现 |
| [AMD PG276 Core Overview](https://docs.amd.com/r/en-US/pg276-axi-hbm/Core-Overview) | 官方vendor文档；stack/channel分层示例 | 背景，不复制为本项目HBM topology |
| [AMD PG276 Address Map](https://docs.amd.com/r/en-US/pg276-axi-hbm/HBM-Address-Map-and-Protocol-Considerations) | 官方vendor文档；bank/group/row与traffic效率 | 支持独立bank bits和trace验证 |
| [AMD PG276 AXI Considerations](https://docs.amd.com/r/en-US/pg276-axi-hbm/AXI-Considerations) | 官方vendor文档；alignment、RMW、turnaround | 支持ECC partial-write与profile化性能 |
| [AMD PG276 Reliability Options](https://docs.amd.com/r/en-US/pg276-axi-hbm/Reliability-Options-Tab) | 官方vendor文档；ECC init/correction/scrub、parity | 支持sidecar/init/RAS要求 |
| [Intel Agilex HBM2E initialization](https://www.intel.com/content/www/us/en/docs/programmable/773264/23-2-1-3-0/initialization-control-register-and.html) | 官方vendor文档；init fence/pass/fail | 支持data-plane init gating |
| [DFI Group](https://ddr-phy.org/) | 官方industry group；controller/PHY接口与training | future候选；当前不合规声明 |
| [IEEE 1838-2019](https://standards.ieee.org/standard/1838-2019.html) | 官方标准元数据；3D stack test access | 只支持like-planning和claim boundary |
| [Ramulator 2.0](https://github.com/CMU-SAFARI/ramulator2) | 原始开源实现/论文；模块化DRAM model | command-level validation参考 |
| [Cadence Integrity 3D-IC](https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html) | 官方EDA资料；inter-die timing/power/thermal/physical verification | 支持package evidence gate |

未取得并未使用任何受限JEDEC全文来冻结bit-exact HBM command/timing；本项目继续保持 project-defined model 与 no-compliance claim。
