---
title: "优化边界与复杂度控制"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-guidance
parent_authority: "gpgpu-chiplets.md"
read_order: 9
claude_code_load_id: CC-LOAD-09
claude_code_load_class: required-informative-guidance
claude_code_previous: 07-requirements-artifacts-gates-and-risks.md
claude_code_next: 09-hipi-architecture-audit-and-closure-plan.md
---

# 优化边界与复杂度控制

> **Claude Code load marker | CC-LOAD-09 | REQUIRED-INFORMATIVE-GUIDANCE。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-08 | Requirements/Gates/Risks](07-requirements-artifacts-gates-and-risks.md) · next: [CC-LOAD-10 | HIPI Audit](09-hipi-architecture-audit-and-closure-plan.md)。读取动作：全文装载采用/推迟/删除规则和 change gate；本文只能约束优化选择，不得覆盖 CC-ENTRY-ARCH 或 normative contracts。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## Optimization and complexity-reduction backlog

本节把当前架构中仍可能存在的优化空间全部显式列出，尤其关注**降低复杂度、减少生成 RTL 面积、降低验证矩阵、避免 harness 误扩展**。优化原则是：优先用 contract、wrapper、adapter、静态配置和 phase gate 解决问题；除非已有 trace、timing 或 verification 证据证明必要，否则不新增协议、计算单元、coherency、复杂 runtime 或产品级 PHY。

### 优化分级规则

| 等级 | 采用条件 | 当前处理 |
|---|---|---|
| A: 立即采用 | 不改 GPGPU core；DRAM 修改保持 stack contract；减少状态机或验证空间；能直接提高 RTL 集成确定性。 | 写入 `complexity_budget_and_phase_gates.md`，作为 PRD/arch_spec/MAS gate。 |
| B: 条件采用 | 需要性能 trace、timing report、assertion failure 或容量测试证明。 | 保留接口 hook 或 counter，不立即实现完整硬件。 |
| C: 明确推迟 / 删除 | 引入多 compute、coherency、完整 IOMMU、真实 PHY、复杂 firmware、协议替代或 GPGPU 核心参数修改。 | Baseline 禁止；除非重新立项，否则不得进入 MAS/RTL。 |

判定一个优化是否允许，应同时满足：

- 不修改 `rtl/gpgpu` 核心参数、接口语义与微架构；DRAM blackbox 可改，但必须保持冻结 stack geometry、capacity、TSV boundary 与 claim status。
- 不引入非 HIPI D2D，也不新增 PCIe/CXL/UCIe host attach。
- 不增加第二 compute/NPU/cache/SRAM chiplet。
- 能用小规模 directed test、assertion 或 static review 验证。
- 对 P0/P1 冻结推理 profile、唯一 500 MHz functional baseline、ancillary clock contract 或 no-tapeout physical closure 有直接收益。

### 全局复杂度削减空间

| 优化点 | 建议 | 复杂度影响 | Phase |
|---|---|---|---|
| Single-source architecture contracts | 把 `SYS/ID/REG`、wrapper contract、address map、interrupt/error map、traffic matrix 作为唯一事实源。 | 降低文档/RTL/verification 不一致风险。 | A |
| Fixed feature envelope | Baseline固定为单GPGPU、HIPI AXI/2.5D、non-coherent、4-layer DRAM blackbox、reviewed DFT/JTAG architecture intent、无host CPU；production DFT仍需独立engine/insertion/pattern gate。 | 防止harness生成泛化平台或把architecture-readiness误作manufacturing readiness。 | A |
| Complexity budget | 为每个 block 记录允许的 FSM 数、queue 数、outstanding transaction 上限、CSR 数量级和测试上限。 | 避免“为了完整性”无限扩展。 | A |
| Evidence-driven promotion | 任何 B 级功能必须由 trace、timing fail、coverage gap 或 benchmark bottleneck 触发。 | 推迟无证据功能。 | A |
| Wrapper-first integration | 所有 server RTL 适配都在 wrapper/adapter 完成，不 fork core。 | 降低 merge、调试和参数漂移风险。 | A |
| Phase gates | ARCH -> MAS -> RTL前检查banned-feature list、source/parameter/generated manifests、unversioned override、path/schema与tool hashes。 | 降低harness误生成或stale projection风险，同时保留versioned source修复路径。 | A |
| Fixed compatibility contract | identity/profile/ABI/build/capability 由生成 CSR 与 build manifest 共源，mismatch fail closed。 | 防止“训练成功但系统不兼容”。 | A |
| State separation | security lifecycle、system activity、HIPI link state 分开建模并生成 interface availability table。 | 避免 boot/link/security 状态机互相越权。 | A |
| Claim/evidence ledger | 对 security、DFT、package、power、performance 的每项 claim 记录实现状态和证据。 | 防止 placeholder 被描述成已支持。 | A |

### GPGPU subsystem 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| Raw `GPU` top 不是 AXI-native | 直接接 data/control fabrics 会导致协议语义错误。 | 固化 `gpgpu_subsystem_wrapper`，内部只做 command/CSR adapter 与 TL-like-to-AXI adapter。 | 修改 `GPU` raw port、重生 `GPGPU_axi_top`、重写 Chisel core。 |
| 32-bit GPU raw address vs 30-bit DPA vs 64-bit system PA | 截断高 2 bit、运行时 base 或跨 buffer line 会造成 alias/越权。 | 冻结 `ADDRMAP_V1`：仅接受 `GPU_addr[31:30]==0`，完成 raw shape、128-byte alignment、整 line ownership 检查后，以 `{34'b0,GPU_addr[29:0]}` 映射到 base-zero DRAM PA；LDS `[0x7000_0000,0x7002_0000)` 只在 core local path 终止。 | Runtime window base、1-4 个可编程 aperture、完整 IOMMU、PASID page table、shared virtual memory。 |
| host_req 字段多 | host/HIPI 直接散写信号易错。 | 固定一个 minimal command descriptor，由 CSR adapter pack 到 `GPU.io_host_req`。 | 多 command queue、多优先级、抢占、复杂 hardware scheduler。 |
| Completion/fault | 没有统一 ABI 会影响 debug。 | 单 completion register + first-fault register；fault code 固定枚举。 | ring/event queue、MSI/MSI-X、异步多队列 ABI。 |
| Memory request adapter | source/ID、mask、burst、error 映射容易出错。 | 保持 1024-bit / 128-byte beat；固定 INCR burst；source->AXI ID scoreboard；per-ID ordered。 | 宽度转换、reorder buffer、跨 ID aggressive reordering、atomics。 |
| Performance counters | raw `io_inst_cnt_0/1` 绑零且 `io_cycle_cnt` 为输入，错误使用会制造假证据。 | wrapper-owned 64-bit saturating launch/cycle/memory req/rsp/stall/error counters + overflow sticky + coherent snapshot；只把 cycle low 20 bit驱动 raw trace input。 | 把绑零端口当有效 counter，或每 pipeline stage 增加大量 counter。 |
| Debug hooks | raw core 没有 halt/kill/single-step/error-injection port。 | wrapper 层提供 launch gate、watchdog、first-fault、icache invalidate、external context drain与同步 core reset。 | 宣称不存在的 core halt/single-step，或修改 core trace pipe。 |

推荐的最小 command descriptor 只包含 15 个 software-configurable 字段；另外 4 个现有 core ports 由 wrapper 固定为零，不生成 writable CSR：

```text
gpgpu_launch_desc:
  wg_id
  num_wf
  wf_size
  start_pc
  kernel_size_3d_0/1/2
  csr_knl
  vgpr_size_total
  sgpr_size_total
  lds_size_total
  vgpr_size_per_wf
  sgpr_size_per_wf
  pds_size_per_wf
  pds_baseaddr

fixed_core_ports:
  kernel_asid: 0
  asid: 0
  gds_baseaddr: 0
  gds_size_total: 0
```

Baseline 应只支持：

- `SUBMIT_ONE_KERNEL`
- `POLL_COMPLETION`
- `READ_FAULT`
- `REQUEST_VERSIONED_RECOVERY`（由fixed sequencer执行drain/quarantine/scoped reset；不存在raw reset bit）
- `ICACHE_INVALIDATE`（仅在launch idle且sequence/state检查通过时接受）

### Memory / DRAM 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| Old VIP topology | 双 256 MiB bank 不表达 3D stack/layer/TSV。 | 允许替换为 4 x 256 MiB data-die blackbox + base/interface die；geometry 由 schema 驱动。 | 继续把旧 VIP 默认参数当 architecture authority。 |
| Layer/bank mapping | 只检查aligned `AxADDR[6:0]=0`会忽略beat覆盖的其余127个byte，错误删除真实bank striping。 | 固定DPA`[3:0]/[6:4]/[8:7]/[9]/[19:10]/[29:20]`为byte-in-bank-slice/bank/layer/group/column/row；证明每line跨一个8-bank gang、每bank为`1024x1024x16 B`且总容量1 GiB。 | runtime-remappable interleave、动态hash、把8-bank gang误写成单bank内8 lanes。 |
| DRAM timing/refresh | 无真实technology timing，单一delay或固定scrub周期掩盖maintenance deadline。 | 仅保留named V0 smoke profile；显式row state、refresh debt/deadline/forced/overdue和scrub full-pass budget。 | 宣称tRCD/tCL/retention/PHY signoff，或用4096-cycle scrub作为产品要求。 |
| ECC/RAS | 单一poison概念、无check transport和无原子RMW都会产生silent corruption。 | 每128-bit slice 9-bit SECDED metadata；logical wcheck/rcheck sideband、valid-init、line-locked partial RMW、controller-local first-fault；HIPI/AXI返回标准error，GPGPU走wrapper fail-stop/reset。 | 把raw D当作有poison位；冻结spare数量；把modeled repair宣称为fuse-backed yield repair。 |
| Weight preload | host 逐字节加载慢且测试复杂。 | 用 testbench backdoor preload；host path 只做 smoke test。 | 把 backdoor task 暴露成产品 ABI。 |
| Result dump | 需要可验证但不应复杂。 | 支持 host HIPI readback + testbench dump 两条路径。 | 复杂 DMA copy engine。 |
| TSV/physical boundary | Logical model 容易被误报为 physical implementation。 | Synthesis exclusion + model status + package evidence gate；controller 与 stack blackbox 分层。 | 把 blackbox 命名成 HBM/real TSV PHY。 |

推荐 baseline memory topology：

```text
dram_stack_controller                  # ASAP7 synthesizable
  AXI4 1024-bit slave, 24 shared txn slots, <=16-beat INCR
  32-entry memory-op queue sizing seed; return/maintenance reserve TBD at G3
  layer/bank/row/column decode + open-row age bound
  refresh debt + 8-slice ECC/RMW/init/scrub + thermal/RAS
  model BIST + optional modeled repair flow + instrument/status interface requirements
dram_base_interface_blackbox           # no user capacity
  1024-bit user + 72-bit check logical transport; 8 banks x 128-bit striped contributions
dram_data_die_blackbox[0:3]            # 256 MiB each
  2 groups x 8 banks/layer; each bank 1024 rows x 128 x 128-byte columns
```

Regression 可以使用 sparse associative storage，避免真实分配 1 GiB host memory；但 address range、layer/bank decode、capacity boundary 和 alias checks 必须始终按完整 1 GiB geometry 运行，不允许用缩容实例冒充容量 closure。

### Dual AXI fabrics / interconnect 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| Fabric 泛化 | 通用 NoC/混合宽度 crossbar 会扩大 mux、timing 与验证。 | 固定 1024-bit `2M x 1S` data fabric + 32-bit `1M x 2S` control fabric。 | 1024-bit 2M x 3S 混合 crossbar、Mesh NoC、可插拔多 compute fabric。 |
| QoS/forward progress | 复杂 QoS 不必要，但 bulk contention 不能饿死 requester。 | Data fabric 采用 per-request round-robin；control fabric 物理独立，无需和 bulk 仲裁。 | 动态 QoS、credit shaping、traffic-class scheduler。 |
| AW/W ownership | AXI4 W channel无WID，地址与数据可能跨master错配；W还可先于AW出现。 | 全局one-active-W-burst；AW handshake记录owner/expected beats，中央W只接收owner数据到expected WLAST；W-before-AW用per-master slice保存或`WREADY=0`反压；decode miss/known deny sink完整消费W后分别返回一次DECERR/SLVERR。 | 多个active AW、以last grant推断owner、跨master W interleave、把W-before-AW报错、只拒绝AW或early B。 |
| Response routing | BID/RID 错路由会造成跨 requester 数据泄漏或 stale completion。 | 只按 valid transaction context 和 disjoint ID pool 路由；unexpected/stale response fail-stop。 | 以 decode priority 或 last-winner 路由。 |
| Ordering | AXI ordering错误难debug，且“完全不做跨ID reorder”与bank scheduler并行目标冲突。 | same-ID ordered；different-ID允许burst-level completion reorder；一旦开始R burst即到RLAST，不做beat interleave；read/write依赖等待terminal response/fence；ID只在terminal response后复用。 | deep reorder buffer、R beat interleave、speculative read combine、假定different-ID或read-vs-write隐含有序。 |
| Decode | 多 region 容易错。 | 固定 3-5 个 region：DRAM、GPGPU CSR、system CSR、debug、reserved fault。 | 动态重映射、复杂 MMU。 |
| Outstanding / ID | source16 与 downstream ID8 不可直接截断。 | GPGPU 16-entry (`0x00..0x0F`) + HIPI 8-entry (`0x10..0x17`) remap；总预算 24。 | ID alias、截断 source、ID 提前复用或大窗口 OOO outstanding。 |

### HIPI endpoint 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| 标准/profile 混淆 | “HIPI-only 已定”可能被误读为所有width/lane/rate已由标准或课程冻结，并把source/internal两侧16-beat混成同一单位。 | 固定AXI-only、P5 2.5D NRZ、CRC9+标准ARQ、no ECC10/FEC、U0-only；AXI 128-bit unit、256-bit Packet、CN=1..5与PAIF polarity保持正式条款证据blocker；project converter明确16-byte source beat与128-byte internal beat的8:1关系，8..128 source beats映射1..16 internal beats；PAIF/Flit/CPIF/Lane/rate/sideband单列implementation TBD。 | 把`TC_*`写成标准VC/CN，把PAIF ready当普通ready，把两侧burst count混写，或把课程示例变成capability。 |
| Traffic class 数量 | 调度分类过多导致队列复杂。 | 最小 4 类 `TC_CTRL/TC_WR/TC_RD/TC_RAS`；标准 wire encoding 仍由 AXI CN 决定。 | 每种 transaction 发明独立 CN/VC。 |
| ARQ/FEC/ECC | Replay buffer、discard mode、pointer 与 PAIF single-delivery 容易失配。 | 使用 CRC9 + 标准 pointer/window ARQ；CRC polynomial/seed、Request/ACK/Done、buffer depth、timeout和协商参数由正式条款与 RTT/bandwidth证据冻结。 | 把 ARQ 简化成 per-Flit 单包重传、在 payload 插入 custom sequence，或同时启用未经验证的多 reliability mode。 |
| Training/PHY | 真 PHY 不符合 no-tapeout 目标。 | logic PHY training FSM + electrical behavioral model。 | 模拟电气 PHY、眼图、SI/PI 闭环。 |
| Host traffic | per-token 主数据走 HIPI 会瓶颈。 | HIPI 只承担模型加载、host_req、result readback、debug。 | 每 token 权重流式 host fetch。 |
| Replay side effect | link replay 若越过 PAIF 两次会重复写 DRAM/CSR；software retry 又可能重复 doorbell。 | Link ARQ 在 PAIF 以下 single-delivery；software retry 使用 ABI `launch_sequence` + atomic doorbell/completion correlation；分别建立 scoreboard。 | 用一个 project transport sequence 混合 link ARQ 与 application retry，或修改标准 Flit payload。 |

推荐 baseline project scheduling profile：

```text
TC_CTRL: host command, CSR, doorbell, completion -> AXI CN 1/2/3/4/5 by channel
TC_WR: model/weight load, host-to-DRAM writes -> AXI CN 1/3/5
TC_RD: result readback, debug dump -> AXI CN 2/4
TC_RAS: sideband event + privileged CSR status; no default custom Packet
```

### Host runtime / software ABI 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| Runtime ABI 过大 | 会拖累 RTL 和 verification。 | 固定 shadow descriptor + atomic doorbell commit；一次只提交一个 kernel/workgroup batch。 | queue ring、多进程、多 context、复杂 runtime scheduler。 |
| Descriptor torn update | AW/W 独立到达或 busy 时写 CSR 会改变 active launch。 | Shadow/active 双层语义；doorbell 是唯一 commit point；busy write reject/defer。 | 直接用 host 可写字段驱动 `GPU.io_host_req`。 |
| Ownership visibility | DEVICE_OWNED 期间 host read/write 会看到或制造非一致数据。 | 对 owned buffer 同时阻断 HIPI bulk read/write；fault 后使 launch invalid，drain/quarantine并复位 core，诊断区域只读。 | 只禁止写而允许任意 readback，或把 faulted output 标为有效。 |
| Interrupt | IRQ 增加异步路径。 | Baseline 允许 polling；IRQ 仅作为 optional status pulse。 | MSI/MSI-X、复杂 interrupt controller。 |
| Memory management | 完整 virtual memory 过重。 | host 预分配 contiguous device-local buffers；显式 load weights/KV/activation regions。 | Demand paging、page fault replay、unified memory。 |
| Cache maintenance | 复杂一致性不需要。 | host buffer 使用 non-cacheable/pinned 或显式 clean/invalidate，由 software contract 管。 | hardware snoop/coherency。 |
| Quantization | 硬件新增 INT8 path 不允许改 core。 | 在 software/kernel 层选择已有 GPGPU 支持的 data type；硬件只暴露性能/正确性观测。 | 修改 FPU/TensorCore/MAC 微架构。 |

### Boot / security / lifecycle 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| Secure boot | 完整 crypto/RoT 复杂。 | Baseline 使用 policy stub + version/status register；接口保留 authentication result。 | 实现完整公钥 crypto engine。 |
| Lifecycle | 状态过多会增加验证。 | 三态足够：`TEST`, `DEV`, `LOCKED`。 | 产品级复杂 RMA/field-return lifecycle。 |
| Debug auth | 安全性与可调试性冲突。 | `DEBUG_LOCK`, `DEBUG_UNLOCK_TOKEN_VALID`, `LIFECYCLE_STATE` 三类 CSR。 | 复杂 certificate chain。 |
| Reset sequencing | 多domain与双阶段compatibility复杂。 | 固定顺序：local controller -> link-local sideband/profile -> data training/U0 management -> in-band ABI/build check -> DRAM data/ECC valid init或verified preload + optional repair-profile/BIST -> GPGPU wrapper release。 | 动态reset tree、把software CSR塞进sideband、静默零填充未初始化read或跳过compatibility gate。 |
| Alert | 全 alert fabric 过重。 | 聚合成少数 sticky fault bits + first-fault log。 | 多级 alert escalation fabric。 |

### Clock / reset / physical flow 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| 多 functional clock domain | protocol CDC、reset epoch、MMMC 与验证成本高。 | 当前以四个 top-level primary input提供 `clk_sys/clk_gpgpu/clk_mem/clk_hipi=500 MHz`，只使用 `CLKPLAN_F0_500` 和少量标准 bridge；`ref_clk` ancillary、sideband/PHY/test clock单独分层。 | `ref_clk x20`普通逻辑、runtime DVFS、live root switching、1/2 GHz baseline build、任意混频组合、无 macro 的 clock mux。 |
| Clock gating | 自动/细粒度 gating 难收敛，frozen GPU当前没有 internal RTL gate。 | 四 root保持运行；只在 frozen instance外或 project-owned leaf使用 characterized ICG，必须 quiesce/ack、test force-on、generated-clock/CTS/STA/LEC与 wake/reset evidence。 | `clock & enable`、异步 CSR直驱 gate、修改 core内部 gating、outstanding未清即停钟。 |
| Reset | outstanding transaction reset 难处理，且 raw GPGPU 无错误响应。 | reset 前先 gate launch/request并 drain project-owned context；timeout升级 fail-stop，epoch quarantine后同步 core reset；assertion检查无悬挂。 | 任意 partial reset或伪造 success D。 |
| ASAP7 physical | 1024-bit data mux、ready fanout 与大规模 IP 可能难 P&R。 | 在 project-owned boundary 预算 skid/register slice；先综合 wrapper/dual fabrics/HIPI/DRAM-controller blackbox shell/DFT，再逐步纳入 GPGPU hierarchy。 | 零级流水假设或一次性全芯粒 closure。 |
| TSV/package | 真实 TSV 物理不在 no-tapeout 范围。 | 用 top-level port bundle + placement note 表示 TSV boundary。 | 真实 3D package implementation。 |
| CDC/RDC | 同频异相、宽 payload、AW/W owner、局部 reset、metastability/reconvergence与 stale response易产生隐蔽错误。 | 维护 selected-profile crossing matrix，固定 primitive/depth/Gray skew/reset epoch，记录 toggle-rate/MTBF inputs，执行 structural+functional CDC/RDC、protocol/reset assertion和 owner/expiry waiver audit。 | 逐 bit同步多 bit bus、pulse当level、五个 AXI channel无上下文独立跨越、以 async SDC或普通 RTL仿真签核。 |
| Power intent | Baseline 只有 clock-gated idle，没有真实 power shutoff。 | capability 如实标记；维护最小 power-state table。 | 无 isolation/retention implementation 时生成虚假 UPF 或宣称支持。 |

### Verification 优化空间

| 子项 | 当前风险 | 低复杂度优化 | 不建议做 |
|---|---|---|---|
| UVM 体系过重 | 会消耗大量时间。 | Baseline 用 directed tests + protocol assertions + scoreboard。 | 完整 UVM environment。 |
| Test matrix | 组合爆炸。 | 先覆盖 8 类 smoke：reset、host command、GPGPU mem read/write、DRAM bank select、HIPI CSR、error injection、backpressure、capacity limit。 | exhaustive random across all features。 |
| Adapter correctness | raw size/param不是可直接假定的标准 TileLink/AXI字段，D无error且ready恒1。 | 先用 directed RTL test冻结 opcode/address/size/mask/D truth table，再断言 source/ID、`ARSIZE/AWSIZE=7`、AW/W、R/B、fail-stop/reset。 | 直接复制旧64-bit Ventus AXI adapter、透传 raw size或只靠 waveform。 |
| Core profile control | harness可能无版本地改core，或保留与source冲突的旧SV。 | server source authority、profile decision、逐source/module/tool hash、forbidden manual-SV-edit scan、全量再生成与Verilator/C++ gates。 | 人工口头约束、禁止所有受控source修复或只检查filelist名称。 |
| Performance | 无 trace 时无法判断优化方向。 | 三个 microbench：memory streaming、host load、kernel launch latency。 | 先实现 prefetch/cache/QoS 后再测。 |
| End-to-end closure | 模块 smoke test 不能证明完整推理流程。 | `OP-01..OP-12`覆盖boot、provision、invalidate、launch、prefill/decode、completion/readback、CE/scrub、fatal containment、recovery和TEST entry/exit，并建立requirement/test/evidence trace。 | 只通过单模块test或旧六场景即宣称系统完成。 |
| Metric reproducibility | TTFT/TPS 容易因边界和 warm state 漂移。 | 固定 workload/build metadata，报告 TTFT/ITL/TPS distribution 和 budget decomposition。 | 只报告单次平均值或挑选最佳样本。 |

### 明确删除 / 推迟的复杂功能

| 功能 | 当前处理 | 重新考虑条件 |
|---|---|---|
| 第二 GPGPU / Compute Chiplet N | 删除。 | 只有 P1 目标经软件、kernel、memory 与 utilization 证据证明单 GPGPU 不可满足，并建立新 architecture profile 后才可重新讨论。 |
| NPU / Tensor accelerator chiplet | 删除。 | 新 workload 明确 GPGPU 不适配，且用户重新立项。 |
| Independent SRAM/cache chiplet | 删除。 | trace 证明 3D DRAM bandwidth/latency 是唯一瓶颈，且 wrapper/prefetch 不足。 |
| Coherent shared memory | 推迟。 | 软件必须共享内存且 non-coherent ABI 无法满足。 |
| Full IOMMU / PASID / page table | 推迟。 | 需要多进程、多 context 或 page fault replay。 |
| PCIe / CXL / UCIe / BoW / AIB | 禁止。 | 与用户 HIPI-only 约束冲突，不能作为本项目 option。 |
| Real DRAM array / TSV PHY / package implementation | 推迟。 | Logic-die controller 与 blackbox model 通过后，且存在明确的 memory technology/compiler/PHY/package contract。 |
| Full HIPI electrical PHY | 推迟。 | 项目从 no-tapeout 转向真实 PHY/pad/package。 |
| DVFS / complex PMU | 推迟；本版只有固定 500 MHz functional profile，不存在静态多 plan selector。 | 只有端到端瓶颈证据和新 architecture/profile revision 才可重新评估 1/2 GHz；runtime DVFS 仍需真实 PLL/glitchless/power intent。 |
| Full secure boot crypto | 推迟。 | 进入产品安全实现阶段。 |
| UVM full environment | 推迟。 | Directed tests/assertions 无法覆盖关键风险。 |

### 推荐立即落地的最小优化包

当前最值得落地的优化不是新增大模块，而是一组“小合同 + 小 wrapper + 可检查 gate”：

```text
address_map_and_system_control_contract.md
  - ADDRMAP_V1: DRAM [0, 1 GiB), five 4 KiB control pages, upper default-deny hole
  - GPU A32 raw byte address -> checked DPA30 -> zero-extended PA64
  - fixed page owner, full-width decode, 65-bit no-wrap range checks
  - six-state fixed-function system-controller FSM and versioned action/clear protocol

minimal_host_command_abi.md
  - shadow descriptor + atomic doorbell commit + active snapshot
  - one completion/fault path
  - polling-first, IRQ optional
  - DEVICE_OWNED blocks host bulk read/write
  - HOST_OWNED -> DEVICE_OWNED -> RESULT_READY ownership

source_id_remap_contract.md
  - preserve 16-bit raw source through 16-entry scoreboard
  - GPGPU AXI IDs 0x00..0x0F; no truncation/alias/reuse

dual_axi_fabric_contract.md
  - 1024-bit AXI4 data fabric 2M x 1S
  - 32-bit AXI4-Lite control fabric 1M x 2S
  - HIPI IDs 0x10..0x17 and bounded round-robin progress

axi_channel_ownership_and_burst_contract.md
  - AW handshake allocates one write owner and expected-beat context; owner releases only on expected WLAST handshake, while the numeric ID slot remains live through B handshake
  - BID/RID response routing and stale/unexpected response fail-stop
  - deny sink drains the complete W burst and emits exactly one DECERR for decode miss or SLVERR for decoded policy/shape/target fault

wide_datapath_pipeline_budget.yaml
  - register-slice/skid/queue budget for every 1024-bit channel boundary
  - no input-to-output combinational path
  - latency/reset/timeout/PPA reconciliation

top_level_interface_inventory.yaml
  - protocol/width/clock/reset/direction/owner for every top-level interface
  - implementation/evidence status and explicit HIPI/TSV TBD ownership

dram_blackbox_architecture.yaml
  - one base/interface die + four 256 MiB data dies
  - 8 x 128-bit slices / 64 banks / 1 GiB
  - full modification authority with model-only claim boundary

dram_stack_geometry_and_address_map.yaml
  - deterministic byte-lane/layer/bank-group/bank/column/row mapping
  - 1024-bit TSV payload and 16-beat burst limit
  - address bijection and full-capacity checks

dram_timing_refresh_ras_model.yaml
  - V0 row hit/miss/write/turnaround cycle profile; refresh debt/deadline
  - shared transaction/op queues, SECDED/RMW/init/scrub/optional-repair/thermal policy
  - model timing is not product timing

jtag_tap_and_debug_access.md
  - selected published-baseline TAP/instruction/TDO-OE/reset contract
  - SAFE_STATUS vs SYSDBG, lifecycle/no-LOCKED-owner, TCK CDC and no-RISC-V-DM boundary

dft_scan_atpg_mbist_plan.yaml
  - safe mode arbiter, evidence-sized compressed scan, per-domain OCC, power and per-fault-model denominator
  - per-instance memory classification/MBIST; modeled repair only when explicit run profile enables it

multidie_test_access_and_tsv_bist.md
  - supplier-owned IEEE 1838 target, per-stage reachable topology and open-width serial/FPP
  - present/missing-die semantics, pre/partial/post-stack and separated TSV/HIPI physical profiles

complexity_budget_and_phase_gates.md
  - banned feature list
  - source/parameter/generated/tool hash closure and unversioned-override scan
  - max outstanding / queue / CSR budget
  - promotion criteria for deferred features

chiplet_identity_and_compatibility.yaml
  - fixed identity/profile/ABI/build/capability fields
  - mismatch fail-closed policy

system_operational_scenarios.md
  - OP-01..OP-12 full operational scenario suite
  - timeout, rollback and postcondition

clock_domain_frequency_plan.yaml
  - four top-level 500 MHz primary functional clock inputs, internal reset owners and sole selected plan
  - 25 MHz ancillary reference/monitor input; JTAG_TCK_S0/SCANPLAN_S0 maturity; HIPI/DRAM physical clocks resolved or blocking

clock_generation_and_test_clock_contract.md
  - current primary-input baseline, future PLL/mux blackbox, root/control/bulk leaf ownership, ICG and CTS
  - ref-domain monitor/self-loss limitation; JTAG/scan/OCC/recovered-clock relationships and no runtime switching

clock_reset_crossing_matrix.yaml
  - crossing primitive and reset relation for every asynchronous path
  - payload/depth/Gray skew/reset epoch/toggle-rate/MTBF input/reconvergence plus CDC/RDC check and owner/expiry waiver

multiclock_mmmc_scenarios.yaml
  - selected 500 MHz primary-root/generated-leaf, ref monitor, reset/gated, resolved HIPI/DRAM PHY blackbox, JTAG/scan/OCC scenarios
  - ss_0p72v_100c / tt_0p77v_25c / ff_0p88v_m40c and explicit typ03 QRC reuse
  - SDC/corner/setup/hold/area/power/thermal/KPI evidence bundle

package_stack_budget.yaml
  - stack/coordinate/bump/TSV/keepout/timing/SI/PI/thermal status
  - explicit model-only versus signoff evidence

workload_performance_budget.yaml
  - reproducible TTFT/ITL/TPS definitions and workload metadata
  - trace-derived compute/memory/control bottleneck budget

kpi_qualification.yaml
  - PERF-FUNCTIONAL / PROVISION-ONLY / WARM-INFERENCE / DECODE / COLD-E2E profiles
  - every target marked target-not-demonstrated until evidence exists
  - numerical metric and absolute/relative loss definition

open_item_ledger.yaml
  - owner_role / close_by_gate / required_input / fail_criterion
  - implementation/evidence status and evidence_path
  - no bare TBD or empty YAML values

requirement_traceability.yaml
  - SYS requirement -> artifact -> implementation -> verification -> evidence
  - orphan/stale-evidence checks
```

这些优化的共同点是：它们不改变核心 RTL 参数，不扩展成泛化平台，却能显著提高后续 PRD/arch_spec/MAS/RTL、verification 和 physical flow 的确定性，并阻止无证据的 security/DFT/package/performance claim。

### 架构文档行文与逻辑优化规则

为保证模块化 idea 文档集持续作为 Babel harness 的可执行上游输入，而不是再次退化为单一长篇说明，后续维护应遵守以下写作和逻辑规则。

| 文档问题 | 优化规则 | 目的 |
|---|---|---|
| 结论分散 | 每个大章节先给结论，再给依据、边界和验证方式。 | 让 Claude/Babel 优先抓到 architecture authority，而不是被背景信息牵引。 |
| 事实与推断混杂 | 所有 frozen RTL 事实、项目约束、架构推断必须分开表述。 | 防止把 VIP 默认值、旧 handoff 状态或非规范背景写成目标系统要求。 |
| 术语漂移 | 固定使用 `GPGPU subsystem wrapper`、`AXI4 data fabric 2M x 1S`、`AXI4-Lite control fabric 1M x 2S`、`DRAM stack blackbox`、`project-defined wide-TSV DRAM contract`、`HIPI AXI/2.5D profile`、`project TC_*`。 | 避免混合 `2M x 3S crossbar`、`GPGPU_axi_top`、旧双 VIP、标准 CN/VC 与 project TC，或虚假 HBM/Wide I/O compliance。 |
| 需求重复 | 关键结论只在正文解释一次，在 `SYS` requirements 中规范化，在 spec split 中落到 artifact。 | 降低后续修改时多处不一致。 |
| 过度背景化 | 非项目协议、平台和安全体系只可转化为必要检查项，不得写成项目 future option。 | 保持 HIPI-only 和最小架构边界。 |
| 功能扩展失控 | 新功能必须同时给出触发证据、复杂度影响、phase、verification method 和 rollback/delete 条件。 | 防止“看起来专业”的功能堆叠。 |
| RTL 与架构混淆 | 架构文档只规定 wrapper/adapter/contract，不内联大段 RTL 行为；核心 RTL 细节只作为冻结边界。 | 降低文档维护成本，避免误改 core。 |
| 验证目标含糊 | 每个 architecture requirement 必须有可执行检查方式：static review、assertion、directed test、scoreboard、microbench 或 report check。 | 让后续 verification plan 能自动追溯。 |
| 状态概念混用 | security lifecycle、system activity、HIPI link state 分开命名、编码和验证。 | 防止 link ready 被误当作 system/security ready。 |
| 能力声明过强 | 每个 security、DFT、power、package、performance claim 同时写 implementation status 与 evidence status。 | 防止 stub、端口、模型或 TBD 被解释为已实现/已签核。 |
| 端到端行为缺失 | 模块合同之外必须维护 cold boot 到 recovery 的 operational scenarios。 | 防止局部模块正确但系统无法完成可观测任务。 |
| SVG 源码打断主论证 | 主文档和 overview 只嵌入三张 SVG 资产、职责和权威规则；规范语义写入正文合同，SVG 源码只保留在 `assets/`。 | 保持图片可见、文本可解析且图形源码唯一，避免数百行重复 XML 淹没架构论证。 |

推荐的行文顺序固定为：

```text
1. Objective / scope / non-goals
2. Project constraints and reusable RTL boundaries
3. Compact rendered architecture views and authority rules
4. Architecture thesis and phase strategy
5. Operational scenarios, activity states and compatibility contract
6. Partition, interface, wrapper/adapter and dual-fabric contracts
7. Memory, host ABI, boot/security, RAS/DFx, power/package/physical flow
8. Performance/PPA budget, requirements and machine-readable traceability
9. Optimization backlog, handoff checks and final summary
10. SVG assets as visual projections, without duplicated XML in Markdown
```

规范性措辞建议：

- 使用 **shall** / “必须” 表示强制 architecture contract。
- 使用 **should** / “建议” 表示 baseline 默认策略。
- 使用 **may** / “允许” 表示受条件约束的可选路径。
- 使用 **shall not** / “禁止” 表示不得进入 PRD/arch_spec/MAS/RTL 的内容。
- 对“推迟”功能必须写明重新考虑条件，不能只写“future work”。

后续任何新增架构内容都应通过以下四问：

1. 是否服务 P0/P1 冻结推理 profile、固定 500 MHz functional baseline、ancillary clock contract、HIPI-only 或 no-tapeout physical closure？
2. 是否会修改 GPGPU core、破坏 DRAM stack contract 或引入被禁止协议/模块？
3. 是否能用小规模 test/assertion/static review 验证？
4. 是否已有 trace、timing、area、power 或 verification 证据证明它必要？

四问中任一项不通过，则该内容应进入删除/推迟列表，而不是进入 baseline architecture。
