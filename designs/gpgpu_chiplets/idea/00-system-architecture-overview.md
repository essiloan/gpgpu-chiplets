---
title: "全系统架构视图与评估结论"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-overview
parent_authority: "gpgpu-chiplets.md"
read_order: 1
claude_code_load_id: CC-LOAD-01
claude_code_load_class: required-normative-overview
claude_code_previous: gpgpu-chiplets.md
claude_code_next: 01-product-scope-and-compute-architecture.md
---

# 全系统架构视图与评估结论

> **Claude Code load marker | CC-LOAD-01 | REQUIRED-NORMATIVE-OVERVIEW。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-ENTRY-ARCH](gpgpu-chiplets.md) · next: [CC-LOAD-02 | 产品范围与计算架构](01-product-scope-and-compute-architecture.md)。读取动作：全文装载三张系统视图、评估结论与证据边界；不得只解析 SVG 或图注。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## 全系统架构图与视图职责

本节把 `assets/` 下三张 SVG 作为同一 architecture authority 的互补 visual projection。Markdown 直接嵌入可渲染资产；规范节点、接口、状态和数值同时以正文表格与合同表达，因此不再把数百行重复 XML 复制到 Markdown。SVG 源文件是唯一图形源码，文档是规范语义源。

### 详细系统分解图

![Detailed full-system decomposition](assets/chiplet-clean-sheet-detailed-full-system-architecture.svg)

**职责**：呈现 `gpgpu_chiplet_top` 内的 frozen GPGPU wrapper、HIPI endpoint、dual AXI fabrics、DRAM boundary、management/security/RAS/DFx 与 host/software contract。图中必须清楚表达：HIPI endpoint 位于 logic die 内；GPGPU 与 HIPI bulk 是 data fabric 的两个独立 master；control fabric 不经过 DRAM path。

### 目标边界与 closure-gate 图

![Full-system target architecture](assets/chiplet-full-system-target-architecture.svg)

**职责**：收敛唯一 topology、clock/reset、PPA envelope、ID/outstanding budget、baseline capability boundary、wide-TSV memory boundary 和不得越过的 evidence gate；不展开 frozen core 内部微架构。

### 生命周期、验证与签核路线图

![Lifecycle and signoff roadmap](assets/chiplet-lifecycle-and-signoff-roadmap.svg)

**职责**：呈现 POR 到 data-plane enable、profile/ID/fabric gate、fatal recovery、frozen RTL entry state、verification depth 和 architecture-to-evidence promotion path。图中的 signoff 是阶段门名称，不是已完成声明。

### 图文一致性与权威顺序

| 视图 | 必须回答的问题 | 禁止从图中推断的内容 |
|---|---|---|
| 详细系统分解图 | 顶层 subsystem、initiator/target、data/control path、ID namespace 和 contract artifact 是什么？ | 不得把 block 或 hook 推断为已实现、已验证，或据此修改 frozen core。 |
| 目标边界图 | 唯一 topology、baseline envelope、PPA/ID budget 和 claim boundary 是什么？ | 不得把 wide-TSV abstraction、policy model 或 1 GiB 目标推断为真实 PHY、RoT、HBM/Wide I/O 或 package signoff。 |
| 生命周期路线图 | 何时允许 data plane、故障如何 fail closed、证据如何晋级？ | 不得把 roadmap stage 推断为当前 PRD/arch_spec/MAS/RTL 已完成。 |

一致性规则：

1. 正文 architecture facts、normative `SYS` requirements 和 phase gate 是规范真值；`parsed_idea.json` 与 SVG 是 machine-readable/visual projections，不得覆盖正文。
2. 每个独立 die、subsystem、interface、clock/reset、ID range、outstanding limit、capacity/frequency/PPA 数值和 capability claim 必须能在正文、JSON 与受影响 SVG 中找到同义项。
3. 图中不得出现 HIPI endpoint 位于 logic-die 外、GPGPU 串经 HIPI 访问 DRAM、混合 1024-bit `2M x 3S` crossbar、full IOMMU/PASID、multi-queue/MSI-X、真实 RoT/crypto、HBM/Wide I/O compliance 或已完成 signoff。
4. 修改 topology、state、interface、budget 或 claim boundary 时，必须在同一次变更中同步主文档、受影响领域文档、`parsed_idea.json` 和受影响 SVG，并执行 XML、schema、Markdown asset-link、render 和 stale-term scan。

## 架构评估结论先行

按当前项目目标、HIPI-only 约束、SoC 工程常识、DFx/security 最小闭环需求，以及服务器端 `rtl/gpgpu` / `rtl/dram` 复用边界，当前推荐架构的专业判断如下：

| 维度 | 当前判断 | 执行约束 | 复杂度控制原则 |
|---|---|---|---|
| 系统形态 | 合理。应保持单 AI 推理加速芯粒，不扩展成泛化多芯粒平台。 | P0 stories15M functional golden、P1 SmolLM2-360M architecture target、2 SM GPGPU、1 GiB 3D DRAM、ASAP7/no-tapeout 目标共同指向单请求推理闭环。 | 删除第二 compute、NPU、训练/多请求 serving、独立 SRAM/cache chiplet、独立 memory/I/O hub chiplet。 |
| 计算核 | 合理。冻结复用服务器 `rtl/gpgpu`，在外侧做 wrapper/adapter。 | 当前 `filelist.f` 为 285 个唯一 SV source/module；顶层 `GPU` 不是标准 AXI-native top，raw D 无 error/poison，raw reset 为 active-high synchronous。 | 不改 SM/CTA/L1/L2/pipeline/FPU/TensorCore/core port 语义；wrapper 必须完成协议、故障和 reset 适配。 |
| Memory | 合理，但旧的双256 MiB VIP与随后误写的“单bank内8 lanes”映射均必须被server parameter contract取代。 | ASAP7不含DRAM macro；`rtl/dram`可整体重构为4 x 256 MiB data die + 1 base/interface die、8个layer/group gangs、64 banks；每个128-byte beat跨所选gang的8个bank条带化，每bank贡献128 bits。 | Logic-die controller可综合；stack storage/TSV/package为黑箱。只冻结logical capacity/geometry/address、AXI/ECC/init/refresh/RAS合同；technology、PHY、product repair quantity与silicon timing保持blocker。 |
| D2D | 合理。HIPI-only 是正确且必须坚持的边界，但标准事实与项目 profile 必须分开。 | 采用 GB/T 46280.2 AXI profile、`.3` data-link、`.5` 2.5D PHY；project converter 在128-bit standard-side unit与1024-bit internal beat之间按8:1 pack/serialize，内部上限按1..16 beats计量。 | 四类 `TC_*` 只表示项目调度分类；不得冒充标准 VC/CN，不启用 HAI/custom baseline path，不把 HIPI 用于 logic die 到 stacked DRAM，也不得把两侧beat计数混为同一参数。 |
| 软件模型 | 合理。Baseline scope 采用 software-managed non-coherent accelerator memory。 | 单 GPGPU、外部 host、显式模型加载和 no-tapeout 目标不需要 coherency。 | 不做 full IOMMU/PASID/shared virtual memory/coherent atomics。 |
| 验证与物理实现 | 方向正确，clock-source与频率自由度应收敛。 | 当前 profile以四个 500 MHz top-level primary input形成同频异步 root，25 MHz `ref_clk`仅作 ancillary monitor/reference；frozen GPU是 single-clock且无 internal RTL gate。HIPI/DRAM PHY clocks保持 profile-derived blocker。 | protocol-aware CDC/RDC + MTBF/reconvergence/waiver；characterized ICG leaf gating；只闭合 500 MHz plan与 target-not-demonstrated test-clock scenarios。 |
| 全系统闭环 | 主拓扑、三类状态、E2E scenarios、claim/evidence、package/power/multiclock CDC/RDC/MMMC、模型/量化/region/KPI、完整 DFT/JTAG、软件运行时、参数/RTL provenance 与 traceability 已在 idea 规范文档集定义。 | 下游必须生成对应的 73 个 architecture artifact；HIPI profile blocker 和 stale downstream projection 未关闭前状态为 architecture-entry-reviewed-with-system-evidence-blockers。 | 新增 HIPI PAIF/CPIF、CRC/ARQ、lifecycle、management/debug、software/aux-port 与生成可追溯性合同，不扩展 compute、coherency 或替代 D2D 协议。 |

总体结论：当前架构具备 PRD/arch_spec/MAS 入口条件，但仍有明确 evidence blockers。本轮已把旧 DRAM VIP 与错误位图升级为可执行的 3D stack logical contract，并把 AXI transaction table、memory-op queue、ECC/RMW、valid initialization、refresh debt、scrub deadline、controller-local first-fault 和 physical blockers分开建模；AXI 子集进一步冻结五通道依赖、one-active-W-burst、ID/order、属性、width conversion、error completion、CDC/reset 与 AXI4-Lite ingress 规则；地址与系统控制进一步冻结`ADDRMAP_V1`、full-width decode、GPU raw-address/LDS分流、五页CSR owner、SystemRDL access/side-effect语义和fixed-function controller FSM，同时保持JTAG entry与完整DFT data path分离。后续重点是**削减重复配置、冻结唯一 authority、明确 wrapper/controller/blackbox 边界、限制 baseline 功能面、建立 evidence-driven promotion gate**。在 adapter/controller RTL、formal/Verilator evidence、package、security、DFT、power、memory technology 与性能证据缺失时，不得把“架构已规划”提升为“实现或 signoff 已完成”。

## 全系统覆盖审核与残余证据边界

当前入口已经从泛化 chiplet 构想收敛为单 logic die AI inference accelerator。审核重点不再是继续堆叠模块，而是确认每个功能域都有唯一 owner、独立接口合同、明确 baseline implementation status 和可复现 evidence gate；以下内容用于解释保留理由和仍需由下游 artifact/报告关闭的边界。

### 应保留的方向

- **Compute 与 memory 职责解耦**：虽然当前实现收敛为单 logic die + 上方 3D DRAM stack，GPGPU、AXI fabric、DRAM controller、HIPI endpoint、CSR/debug 仍必须有清晰的职责边界。
- **D2D 标准化分层**：D2D 不能只是 bundle of wires，必须有 protocol adapter、link reliability、PHY training、sideband、debug/DFx。
- **四平面思想**：data、control/management、security/RAS、debug/DFx 分开建模；bulk data 与 control 进一步落到独立 AXI fabrics。
- **完整 testability 分层**：package TAP/boundary scan、project SYSDBG、segmented instrument access、embedded-core/hierarchical scan、per-instance memory test、supplier-owned multidie access、TSV/package/HIPI physical test必须各有owner和独立claim；LOCKED无system-bus debug owner，HIPI loopback/repair只由selected physical profile启用，JTAG不是DFT同义词。
- **Memory controller / blackbox stack 角色**：3D DRAM 不应被 GPGPU wrapper 直接当作普通 AXI SRAM；logic-die controller 承担 scheduling/refresh/RAS/QoS，项目自有 stack blackbox 承担 layer/bank/storage/TSV/test behavior，二者必须有清晰接口和独立综合边界。

### 已闭合的架构缺口与下游责任

| 原缺口 | Idea 规范层闭合方式 | 下游仍须产生的证据 |
|---|---|---|
| 架构中心过于 RTL bridge 化 | 中心抽象收敛为 `gpgpu_subsystem_wrapper`、独立 AXI4 data fabric、AXI4-Lite control fabric、`dram_stack_controller`/blackbox 和 HIPI endpoint；adapter 只是边界 IP。Data fabric只接受项目allowlist子集，采用one-active-W-burst、24个跨读写共享ID slot、same-ID order、cross-ID burst-level reorder和no-R-beat-interleave。 | MAS interface inventory、ID remap/channel-dependency/forward-progress assertions、Verilator+C++回归和 post-synthesis PPA。 |
| 缺少 local management hierarchy | 定义 logic die 内 local system controller + debug/security policy block，并明确它不是 RoT。 | Default-deny-from-POR boot/reset tests、auth-result/lifecycle assertions 和 capability evidence。 |
| 地址映射与system control只停留在概念名 | 冻结`ADDRMAP_V1`：DRAM@`0x0000_0000`、五个CSR页@`0x4000_0000..0x4000_4FFF`、其余64-bit PA default-deny；32-bit GPU raw address只接受30-bit DPA，LDS `[0x7000_0000,0x7002_0000)` 保持core-local；system controller收敛为无firmware的fixed-function FSM。 | 64/65-bit no-wrap range proof、full-decode/alias negative tests、SystemRDL compile+generated-view diff、CSR access/side-effect/atomic-snapshot/CDC/reset和state-transition assertions。 |
| Coherency 策略不够前置 | 冻结 baseline non-coherent memory、static aperture、显式 buffer ownership/fence；不预留隐含 page-table/coherent attach。 | ABI ownership tests、cache-maintenance litmus、concurrent host-write negative test。 |
| Memory system 还不够真实 | 解除旧VIP参数冻结；采用4-high data stack + base/interface die、8-gang/64-bank striped mapping和1024-bit user payload，并规范AXI、ECC check sideband、partial-write RMW、valid initialization、refresh debt、scrub/RAS/test behavior。 | Exhaustive aligned-line + byte-lane bijection、AXI/ECC/RMW/init/refresh/fault tests、controller queue/return-buffer proof和trace-derived workload profile；physical claims仍需真实technology/PHY/package collateral。 |
| D2D 分层和流控语义混淆 | 选择 HIPI AXI 128-bit unit / 256-bit Packet / CN mapping / PAIF backpressure / CRC9+ARQ / 2.5D NRZ，并把 final-clause evidence 与 implementation blockers 分离；四类项目调度改名 `TC_*`。Width conversion明确以16-byte standard-side beat与128-byte internal beat分别计量，baseline只接受128-byte对齐、8..128 source beats并映射为1..16 internal beats。 | Clause/table provenance、Packet/CN/width-conversion byte-lane/strobe/LAST/RESP assertions、PAIF反压测试、CRC9/pointer-window ARQ (no ECC10/FEC)/retrain tests 与 profile schema。 |
| DFT 和 package test 太靠后且含无证据固定值 | 明确published-baseline-style TAP、eligible BSR、SYSDBG/SAFE_STATUS/instrument network、evidence-sized scan/OCC/ATPG、per-instance MBIST、supplier-owned IEEE 1838 target和assembly topology；删除6/8/16/16:1/99%/90%/16-bit-FPP/PRBS10/lane-repair等旧值。 | TAP/DFT RTL reachability、Modus insertion/DFT DRC、per-model denominator/pattern/power、真实BSDL/CTL/ICL/PDL/provider collateral、TSV/HIPI profile和ATE evidence；当前server无Modus，只能architecture-readiness。 |
| Security lifecycle 仅是功能补充 | Baseline 固定 TEST/DEV/LOCKED、debug gate、static firewall、manifest/hash/auth-result model；真实 RoT/crypto deferred。 | Lifecycle/auth-result assertions、negative access regression；产品 claim 需要真实 credential/crypto evidence。 |
| Identity/profile/ABI compatibility 隐式 | generated identity/capability CSR + build manifest 在 data-plane enable 前 fail closed。 | Generated CSR/SystemRDL consistency、mismatch matrix 和 elaborated build-ID evidence。 |
| 端到端 operational scenario 覆盖不足 | 扩展为profile mismatch、provision/fence、launch、compute、completion/readback、memory UE、HIPI retrain、clock/reset loss、debug lifecycle、DFT entry/exit和thermal containment；每项给出pre/postcondition、timeout、ownership、rollback与evidence。 | 场景矩阵、matching launch sequence、source-specific fault containment、recovery与negative capability evidence。 |
| 参数/生成产物权威关系含糊 | `parameters.scala`作为可审计的profile/core regeneration authority；只允许经编译、profile validation、分层生成、逐文件hash、Verilator lint/C++ compile后原子覆盖integration RTL。Idea与global address map仍拥有各自系统合同，参数中的system PA仅为mirror。 | Source/parameter/generator/tool provenance、285-module manifest、port/hierarchy diff、warning ledger、target-tree equality与rollback evidence。 |
| 软件运行时与auxiliary raw ports未闭合 | 增加converter/image builder/kernel schedule/reference/performance harness合同；明确provision/readback fence、host-only digest边界、`io_cycle_cnt` trace drive、quiescent `io_icache_invalidate`和single-capture `io_host_rsp` mailbox。 | Runtime artifact schema、ordering litmus、aux-port assertions、completion CDC/reset tests和end-to-end golden comparison。 |
| Clock/power/package 只有原则 | 增加 primary-input source model、root/control/bulk leaf gating、ref-domain monitor限制、crossing/MTBF/reset-epoch matrix、MMMC corner/QRC policy、power-state与package-stack budget。 | CDC/RDC/reconvergence/waiver、CTS/STA/ICG、clock-loss/reset tests与 named package/thermal/SI/PI inputs；缺证据时禁止 signoff/AON claim。 |
| Performance/PPA 与 requirement evidence 不可追踪 | 固定 TTFT/ITL/TPS boundary、hierarchical PPA status 和 SYS-to-artifact/implementation/test/report traceability。 | Reproducible workload traces、hierarchical Genus/Innovus/power reports 和 orphan/stale-evidence audit。 |
| Ventus 参数事实源混淆 | 以当前 285-module SystemVerilog tree 的端口、层级、实例、位宽和 reset 为集成事实；以 Chisel/Scala 为可再生成来源。 | `filelist.f`/`GPU.sv` digest、elaborated hierarchy/port manifest、Scala-to-SV equivalence；不一致时阻断 G0/G4。 |
| 冻结 core 无错误返回能力 | requester-aware containment：AXI/HIPI 可返回标准 error；GPGPU fault 由 wrapper first-fault、launch gate、context drain、epoch quarantine 与 core reset 处理。 | raw opcode/address/mask/D-response truth-table test、AXI error injection、reset-with-outstanding、无 fabricated-success-D assertion。 |

### 单 GPGPU 优化决策

本架构把“可扩展多 compute 平台”收敛为“单 AI 推理加速芯粒”。删除项不是简单删图，而是删除会扩大验证空间但当前不服务 P0/P1 冻结 workload、Ventus 复用目标和 ASAP7 物理闭环的架构自由度。

| 动作 | 模块 / 概念 | 原因 |
|---|---|---|
| 删除 | `Compute Chiplet 0/N` / replicated compute chiplet 命名和拓扑 | 当前实现只有单 logic die 内的一个 GPGPU subsystem；把它再命名为 compute chiplet 会制造不存在的 die boundary，第二 compute subsystem 还会引入 peer routing、ID、QoS、reset、RAS 和验证矩阵膨胀。 |
| 删除 | NPU tile option / replaceable compute tile contract | 用户约束要求核心计算模块仅保留 GPGPU；NPU option 会误导 harness 生成不需要的 compute abstraction。 |
| 删除 | compute-to-compute direct path / peer mesh / collective path | 单 GPGPU 不需要 peer compute 互联；删除后数据面只保留 Ventus 到本地 DRAM controller、CSR/debug 和外部 HIPI host ingress。 |
| 删除 | independent SRAM/cache chiplet | 本文已冻结 1 GiB 3D stacked DRAM 作为权重、KV cache 和激活 backing store；baseline 不增加独立 cache/SRAM 芯粒。 |
| 收敛 | management/security island | 不作为独立芯粒，收敛到 logic die 内 local system controller / debug-security policy block。 |
| 保留 | 3D DRAM stack、DRAM controller、dual AXI fabrics、HIPI endpoint、DFx/test、RAS/security | 这些不是额外 compute 模块，而是单 GPGPU 推理芯粒所需的存储、外部接入、管理、调试、测试和可靠性基础设施。 |

优化后系统边界更清晰：Ventus GPGPU 是唯一 requester-side high-throughput compute source；1024-bit AXI4 data fabric 只承载 GPGPU/HIPI bulk 到 DRAM，32-bit AXI4-Lite control fabric 只承载 command/CSR/debug；global address map将两者放在互不重叠的system PA aperture并做完整64-bit decode，而非依赖fabric物理分离来容忍alias；DRAM controller 负责 AXI slave 到项目自定义 wide-TSV DRAM native interface 的转换；HIPI endpoint 位于同一 logic die 内并作为唯一对外 D2D 通道。该 memory interface 不宣称兼容 JEDEC HBM 或 Wide I/O。

### 推荐的总体架构结论

推荐架构不是“compute chiplet 直接连 memory chiplet”的泛化平台，而是本文约束下的单芯粒推理加速模块：

```text
External Host CPU / runtime / spike model
  -> HIPI D2D link only
  -> AI inference accelerator chiplet
       logic die
          - HIPI endpoint
              protocol layer: AXI-only baseline, 128-bit units, 256-bit Packet, CN=1..5
              data link layer: Packet/Flit, CRC9 + standard pointer/window ARQ; ECC/FEC disabled
              logic PHY: GB/T 46280.5 2.5D lane distribution, repair, scrambling, training
              electrical PHY: behavioral model for no-tapeout project
          - AXI4 data fabric (1024-bit, 64-bit address, 8-bit downstream ID)
              master 0: GPGPU memory adapter; 16-entry source-to-ID scoreboard
              master 1: HIPI bulk master; 8-entry transaction-to-ID scoreboard
              slave 0: dram_stack_controller AXI slave
           - AXI4-Lite control fabric (32-bit, no transaction ID)
               master 0: lifecycle-authorized HIPI control / JTAG ingress mux
               slave 0: GPGPU command/CSR adapter, page 0x4000_1000
               slave 1: system CSR/debug/status, pages 0x4000_0000/2000/3000/4000
               full 64-bit decode; 0x4000_5000..2^64 default deny
           - GPGPU subsystem wrapper
               frozen rtl/gpgpu GPU RTL, 2 SM, no compute RTL regeneration
               host_req/rsp bridge + TL-like 1024-bit A/D memory-to-AXI4 adapter
               raw A32 accepts only [0,1 GiB); LDS [0x70000000,0x70020000) stays core-local
          - DRAM controller
              AXI scheduling, refresh debt, ECC/RMW/init/scrub, thermal and RAS policy
              project-defined wide-TSV command/data/status boundary
           - DFT/JTAG complex
               package TAP + eligible BSR; optional TAP-local SAFE_STATUS
               SYSDBG (TEST/auth DEV only) + one segmented INSTRUMENT_ACCESS gateway
               evidence-sized scan/ATPG + per-domain OCC + per-instance MBIST
               supplier-owned IEEE 1838 target + open-width serial/FPP + TSV/HIPI profile test
           - Local system controller
               fixed-function clk_sys FSM/sequencer; no CPU/firmware
               reset/link/compat/memory/GPGPU gates + fault/recovery/snapshot control
          - clock/reset/power/debug/CSR
       3D DRAM stack above logic die
         - base/interface die, no user capacity
         - four 256 MiB DRAM data dies, total 1 GiB
         - 8 layer/group gangs x 8 banks, 128-bit contribution/bank
```

本项目 D2D transport 必须固定为 HIPI，并按 `GB/T 46280.1-2025` 至 `GB/T 46280.5-2025` 系列分层落实。Baseline 只启用 AXI profile，不启用 HAI、UDI 或 product-defined custom data plane；128-bit AXI unit、256-bit Packet 与 CN=1..5 是带正式条款证据 blocker 的项目选择。Data-link 选择 CRC9 + 标准指针/窗口 ARQ，关闭 ECC10/FEC、Packet/Flit credit、U1/U2 与 baseline loopback capability；禁止在标准 Packet/Flit payload 中插入 project transport sequence。PAIF/Flit/CPIF 宽度、Lane/IO/rate、sideband/PHY clock 与 package 由 `G2_ARCH/G4_READY_FOR_RTL` 证据关闭。`TC_CTRL/TC_WR/TC_RD/TC_RAS` 是 endpoint 内部 scheduler 分类，不是标准 CN、VC 或 Lane。禁止把 UCIe、BoW、AIB、CHI C2C 或 CXL 写成 D2D 候选、fallback 或 future option，也禁止把 HIPI 用于 logic die 与 stacked DRAM 之间的 TSV memory path。
