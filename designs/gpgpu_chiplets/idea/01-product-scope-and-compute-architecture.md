---
title: "产品范围、Logic Die 与 GPGPU 架构"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 2
claude_code_load_id: CC-LOAD-02
claude_code_load_class: required-normative-detail
claude_code_previous: 00-system-architecture-overview.md
claude_code_next: 02-hipi-interconnect-and-host-contract.md
---

# 产品范围、Logic Die 与 GPGPU 架构

> **Claude Code load marker | CC-LOAD-02 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-01 | 全系统视图](00-system-architecture-overview.md) · next: [CC-LOAD-03 | HIPI/互连/Host](02-hipi-interconnect-and-host-contract.md)。读取动作：全文装载 product scope、single-logic-die topology、Ventus reuse、wrapper 与 fabric ownership；不得把字段宽度或结构实例数推断为性能能力。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## 目标系统定位

### Product intent

目标系统是一个面向开放权重 dense decoder Transformer 的 AI 推理加速芯粒。执行阶段固定为 batch-1、device-local、forward-only autoregressive inference；P0 stories15M 负责 functional bring-up，P1 SmolLM2-360M-Instruct 是唯一 architecture target，而不是泛化数据中心 GPU、训练平台或多请求 serving 系统。

| 项 | 目标 / 决策 |
|---|---|
| Workload | P0 stories15M FP32 functional golden；P1 SmolLM2-360M-Instruct W8-storage/FP32-execute architecture target。 |
| Execution mode | batch=1、active sequence=1、device-local、forward-only autoregressive inference、greedy argmax。 |
| P0 performance | warm TTFT `<=200 ms`；decode `>=100 token/s`；128-token prompt / 128-token output。 |
| P1 performance | warm TTFT `<=5000 ms`；decode `>=10 token/s`；median/p95 ITL `<=100/150 ms`；256-token prompt / 256-token output。 |
| Clock architecture | 四个 independent-by-default 可综合功能域 `clk_sys/clk_gpgpu/clk_mem/clk_hipi` 均冻结为 `500 MHz / 2.0 ns`，唯一 plan 为 `CLKPLAN_F0_500`。HIPI sideband mode/frequency 与 TX/RX forwarded/recovered clock 必须由已关闭的 P5 Lane/rate/gearbox profile 推导，当前为 `TBD-blocking` 且只在 PHY/package blackbox 中建模。1/2 GHz 普通数字逻辑档位均为 `evaluated-not-selected`；禁止 runtime DVFS/live switching。 |
| Area planning envelope | project planning ceiling `<= 80 mm²`；实现规划目标 `<= 72 mm²`，目标预留至少 10% budget margin；不是 feasibility/closure 事实。 |
| Power planning envelope | project planning ceiling `<= 20 W`；实现规划目标 `<= 18 W`，目标预留至少 10% budget margin；不是 feasibility/closure 事实。 |
| Numerical policy | P0 全 FP32；P1 仅 matrix/tied-embedding weights 使用 group-64 symmetric signed W8 storage，FP32 scale/dequant/activation/KV/accumulation；无 native INT8 execution claim；Wikitext perplexity 相对增幅 `<=1.00%`。 |
| Compute core | 服务器端Ventus Chisel source与`parameters.scala`是regeneration authority，`rtl/gpgpu`是由其审核生成的integration projection；当前profile v3仍冻结顶层`GPU`、2 SM和285-module结构。冲突必须通过architecture/profile revision、Scala编译、全量分层再生成与equivalence/manifest门禁解决，禁止手改生成SV。 |
| Memory capacity | `MEM1G_4H` 1 GiB；416 MiB weights、96 MiB KV、192 MiB workspace、16 MiB token I/O、16 MiB runtime、32 MiB diagnostic buffer、256 MiB reserved/guard。 |
| Host model | 芯粒内部不含 host CPU；外部 host CPU / spike model 通过 HIPI D2D 接入。 |
| Backend target | 不流片，交付到综合、布局布线、DRC/LVS、GDSII、timing/area/power report。 |

产品级目标相应调整为：

- 通过复用 Ventus GPGPU 降低 compute RTL 风险，把项目创新集中在 HIPI endpoint、分离的 AXI4 data/AXI4-Lite control fabrics、DRAM controller、顶层集成和物理实现闭环。
- 通过 3D stacked DRAM / project-defined wide-TSV memory path 同时容纳 384,618,240-byte P1 W8 image、83,886,080-byte FP32 KV、workspace 与系统缓冲，但不宣称 JEDEC HBM/Wide I/O 合规。
- 把 `80 mm² / 20 W` 作为 architecture planning hard envelope，把 `72 mm² / 18 W` 作为保留至少 10% margin 的 implementation target；在综合/P&R/power report 产生前不得宣称 PPA closure。
- 通过 HIPI-only D2D transport 与明确的 AXI4 protocol adapter，使外部 host 能加载权重、发送 host_req、读取结果和调试状态。
- 通过可验证的软件/控制-policy 接口，让 driver、runtime、controller model 与 verification 共用同一份 address map、register map 和 traffic contract。
- 通过 lifecycle/security/DFx/test/RAS 的前置规划，减少后端物理验证和 bring-up 仿真阶段的系统性风险。

### 冻结开放模型、量化与执行 profile

| Profile | 冻结值 | 角色 |
|---|---|---|
| `P0_FUNCTIONAL_GOLDEN` | `karpathy/tinyllamas/stories15M.bin@0bd21da7698eaf29a0d7de3992de8a46ef624add`；15,191,712 trainable parameters；60,816,028-byte checkpoint；FP32；context=256 | 算子、内存路径与逐 token correctness gate |
| `P1_ARCHITECTURE_TARGET` | `HuggingFaceTB/SmolLM2-360M-Instruct@a10cc1512eabd3dde888204e902eca88bddb4951`；361,821,120 parameters；32 layers；hidden=960；intermediate=2560；15 Q heads/5 KV heads；head-dim=64；vocab=49,152；project context=1024 | 唯一代表性 architecture/performance target |
| P1 storage | 361,758,720 matrix/tied-embedding weights 使用 signed W8；5,652,480 FP32 scales；62,400 non-matmul FP32 parameters；packed image=384,618,240 bytes | 容量合同；不表示 native INT8 arithmetic |
| P1 runtime | FP32 activation/KV/accumulation；KV=83,886,080 bytes；tile-wise W8->FP32 dequant；禁止完整 FP32 model mirror | 当前 FP32-oriented Ventus core 的执行边界 |
| Evaluation | `Salesforce/wikitext@b08601e04326c79dfdd32d625aee71d232d685c3`，`wikitext-2-raw-v1/validation`，262,144 tokens，1024-token blocks | P1 W8 perplexity 相对增幅 `<=1.00%` |

P1 的 361,821,120 parameters 严格拆为 361,758,720 matrix/tied-embedding weights 与 62,400 normalization parameters。Group size=64、zero-point=0、range=`[-127,127]`、round-to-nearest-even、all-zero-group scale=`1.0f`，INT8 payload 与 FP32 scale plane 分离存放。完整 FP32 image 为 1,447,284,480 bytes，超过 1 GiB aperture，因而 device DRAM 中只能驻留 W8 image，kernel 仅对当前 tile 反量化。

### Non-goals

- 本文不让当前临时 RTL 状态支配目标架构；但 `rtl/gpgpu` 与 `rtl/dram` 已作为复用边界和 VIP 证据记录，后续 wrapper/adapter 必须与这些事实一致。
- 本文不规划独立 compute chiplet、NPU compute tile、第二个 compute subsystem、compute-to-compute direct path、peer mesh 或独立 SRAM/cache chiplet；核心计算模块只保留单 logic die 内的 frozen GPGPU subsystem。
- 本文不在芯粒内集成 host CPU，不规划片上 OS/runtime；host software、OpenCL/Ventus driver、模型加载和 spike 仿真模型均在外部 host 侧。
- 本文不规划 PCIe/UCIe/CXL host attach；外部 host 的唯一 chiplet data/control path 是 HIPI。
- 本文不实现 pretraining、continued pretraining、SFT、LoRA/QLoRA、backward、optimizer、dynamic batching、PagedAttention、多请求 serving 或 preemptive scheduling。
- 本文不把某个行为 DRAM VIP 当成真实 memory subsystem。
- 本文明确不做 D2D 协议选型：D2D 唯一允许协议为 HIPI/GB/T 46280.1-.5-2025 series。UCIe、BoW、AIB、CHI C2C、CXL 不得作为跨芯粒 D2D 协议、fallback、compatibility target 或 future option。
- 本文不执行产品级 RoT/crypto、OTP/eFuse、A/B firmware、RMA credential、量产测试或 field update；这些只能作为带 implementation/evidence status 的边界合同，不得进入当前 baseline/physical-closure RTL task。

### Architecture and evidence cadence

| Milestone | 架构目标 | 不应做的事 |
|---|---|---|
| `M0_FUNCTIONAL_BASELINE` | 单 logic die：frozen GPGPU RTL + wrapper + dual AXI fabrics + HIPI AXI/2.5D endpoint + MEM1G_4H blackbox + 四个 500 MHz 功能时钟/复位域 + reviewed JTAG/DFT architecture intent；在唯一 `CLKPLAN_F0_500` 上闭合 P0 stories15M FP32。 | 不把architecture-readiness写成完整DFT；不加入 NPU、第二 compute、非 HIPI D2D、coherency、训练或多请求 serving；不沿用旧双 VIP 作为目标 stack；不生成 1/2 GHz 可选 build。 |
| `M1_RTL_VERIFICATION` | 完成 P1 SmolLM2-360M W8 image/KV/runtime、HIPI Packet/CN/PAIF/Flit、AXI owner/ID、四域 CDC/RDC、DRAM layer/bank-group/bank/refresh/ECC-valid-init/partial-write-RMW，以及TAP/SYSDBG/instrument/mode-controller/stack-test behavioral RTL与端到端回归。 | 不以端口占位替代模型 converter、kernel、协议、CDC、DFT 或 coverage evidence；不允许 debug/test 绕过 lifecycle；scan insertion/ATPG仍属于独立production-test gate。 |
| `M2_ASAP7_PHYSICAL_CLOSURE` | 保持单 GPGPU logic die，以唯一 `CLKPLAN_F0_500` 对 controller/fabrics/HIPI digital/DFT shells 做 multiclock synthesis/P&R/STA/power；分别报告四个同频异步功能 root，另行约束已选 sideband/test clocks，并把按 line-rate 推导的 forwarded/recovered clock 留在 PHY blackbox。DRAM storage/TSV/package保持 blackbox boundary。 | 不把 1/2 GHz characterization 误作 baseline closure；不把 PHY forwarded/recovered clock送入 ASAP7普通标准单元 CTS；不把 blackbox memory 面积/时序计为 ASAP7 标准单元结果；不忽略 clock groups、CDC/RDC、CTS、OCV、floorplan、test clock、DRC/LVS/GDSII。 |
| `M3_NO_TAPEOUT_EVIDENCE_RELEASE` | 固化 ABI、policy/lifecycle、DFT collateral status、performance/traffic、package assumptions，并完成报告与 requirement evidence closure。 | 不把 no-tapeout reports 宣称为 silicon、package、security、DRAM technology 或 production-test signoff。 |
| `M4_PRODUCTIZATION_OUT_OF_SCOPE` | 仅记录真实 RoT/OTP、RMA、量产测试、field update、memory compiler/PHY、package/reliability 所需输入。 | 当前 harness 不生成对应产品 RTL/firmware；除非新立项并重新批准 PDK/IP/license 与 verification scope。 |

## Logic die partitioning

### 推荐 partition

| Partition | 物理 / 工艺定位 | 主要内容 | 架构理由 |
|---|---|---|---|
| Logic die | ASAP7 predictive 7nm research PDK target | Ventus GPGPU、AXI4 data fabric、AXI4-Lite control fabric、HIPI endpoint、DRAM controller、CSR/debug、clock/reset/power control。 | 本项目后端物理验证对象；结果只代表该 predictive PDK 与项目 flow 的研究性估算，不构成 foundry-qualified PDK、可制造性或产品 PPA 结论。Babel 主要生成和集成计算核之外的 glue / subsystem RTL。 |
| Compute block | logic die 内复用 IP | `rtl/gpgpu` 冻结复用：实际顶层为 `GPU`，外包 `gpgpu_subsystem_wrapper`，对系统暴露 command/CSR adapter 与 AXI4 memory adapter。 | 核心计算模块唯一保留 GPGPU；不重新设计 SM、CTA scheduler、L1/L2 cache、pipeline、FPU/TensorCore。 |
| Internal interconnect | logic die 内新设计 / 可集成开源 IP | `axi_mem_fabric_2m1s`：1024-bit AXI4，GPGPU/HIPI bulk 两个 master 到 DRAM；`axil_ctrl_fabric_1m2s`：32-bit AXI4-Lite，HIPI或TEST/authorized-DEV SYSDBG ingress到GPGPU command CSR与system CSR。 | 分离bulk data与control/status；LOCKED JTAG从不成为bus owner，SAFE_STATUS不走AXI；memory saturation不阻塞管理恢复。 |
| D2D endpoint | logic die 内新设计 | HIPI protocol layer、data link layer、logic PHY；electrical PHY 行为模型。 | 对外唯一数据/控制/debug 通道；必须遵循 GB/T 46280.1-.5-2025 series，并显式选择 2D 或 2.5D physical profile。 |
| DRAM subsystem | logic die controller + 上方 3D DRAM stack blackbox | AXI slave controller + project-defined wide-TSV interface + 1 base/interface die + 4 x 256 MiB data die；8 x 128-bit slices、64 bank、1 GiB。`rtl/dram` 可按该合同整体重构。 | 权重、KV cache、中间激活全部本地化；ASAP7 只实现 controller/digital shell，不实现 DRAM array/TSV PHY，也不宣称 JEDEC HBM/Wide I/O 合规。 |
| Management / security subsystem | logic die 内部子系统 | lifecycle、modeled debug policy、alert/telemetry、TAP-local safe status、SYSDBG gateway、reset reason、boot status。 | 不作为独立芯粒；不是RoT/RISC-V DM；服务仿真bring-up、后端验证、DFT/debug与安全边界。 |

Baseline canonical hierarchy 和顶层命名同时冻结如下：

```text
gpgpu_chiplet_top
  clock_reset_manager            # reset/status/gating policy; four 500 MHz roots are top-level inputs, not generated here
  gpgpu_subsystem_wrapper
    GPU                         # frozen inner top
  gpgpu_mem_cdc_bridge
  hipi_endpoint
  hipi_mem_cdc_bridge
  hipi_ctrl_cdc_bridge
  axi_mem_fabric_2m1s
  ctrl_ingress_mux
  axil_ctrl_fabric_1m2s
  dram_stack_controller         # synthesizable logic-die controller
  dram_stack_blackbox           # modifiable 4-data-die + base/interface behavioral model
  system_csr
  local_system_controller
  security_policy_agent        # policy/auth-result model, not a RoT
  jtag_tap_sysdbg_gateway
  dft_mode_scan_instrument_controller
  multidie_test_access_gateway     # supplier die wrappers remain external collateral
```

- 当前 integration profile把 `clk_sys`、`clk_gpgpu`、`clk_mem`、`clk_hipi` 四个 500 MHz/2.0 ns clock作为顶层 primary input；25 MHz `ref_clk` 仅是 ancillary reference/monitor input，普通 RTL不得实现 x20 倍频。四者因独立 source/CTS/reset/gating ownership默认无相位关系，必须按 asynchronous clock groups约束并保留 protocol CDC；共同 reference或 future PLL设想不能改变本 revision关系，只有新 architecture revision与完整 macro/phase/latency/skew/jitter evidence才可重开。
- 顶层异步复位输入仍只有 active-low `por_n`；project-owned `rst_sys_n/rst_gpgpu_n/rst_mem_n/rst_hipi_n` 均 asynchronous assert / local synchronous release。冻结 `GPU.reset` 是 active-high synchronous，wrapper 必须同步适配；release/enable 固定为 source clocks stable -> system management -> HIPI link-local profile/training -> U0 management/software compatibility -> memory/controller -> GPGPU -> command/bulk。局部 reset 按 requester capability drain/cancel/fail-stop，不得声称 raw GPGPU 接收 poison。
- 本版没有可编程 clock-plan selector、strap 或 CSR。任何偏离四域 500 MHz 的改动都必须建立新 architecture/profile ID，执行 full reset/reprovisioning 语义复核，并重新生成 SDC/MMMC、CDC/RDC、PPA、thermal 与 KPI evidence；禁止无 glitchless clock-control IP 的 runtime mux、动态分频或 DVFS。
- 外部接口组只允许 HIPI、package TAP、evidence-sized dedicated scan interface、project-defined DRAM wide-TSV model boundary，以及必要的power/reset observation。`TRST_n` presence、scan channel/pin count、FPP/topology和PHY test pins由physical/test profile关闭；HIPI选择P5 2.5D NRZ behavioral target，PAIF/Flit/CPIF、Lane/IO/rate、sideband/PHY clock、bump和真实TSV collateral仍由ledger gate管理，不得由agent补值。
- `GPU` 必须始终是 `gpgpu_subsystem_wrapper` 内部 frozen instance，不能提升为系统 top，也不能重命名后重新生成核心层级。

### 为什么必须收敛为单 GPGPU logic-die topology

全互连 mesh、多 compute chiplet、NPU option、独立 SRAM/cache chiplet 和独立 memory/I/O hub chiplet 在 block diagram 上看起来更通用，但对当前 ASAP7 学生项目没有收益，反而会扩大地址一致性、ordering、QoS、死锁、link reset、物理 floorplan 和 debug 定位复杂度。当前架构应采用单 GPGPU logic-die topology：

- logic die 内只实例化一个 GPGPU subsystem；raw `GPU` RTL 通过 wrapper 的 AXI4 memory master 访问 data fabric/DRAM，通过 AXI4-Lite command slave 接收 host launch，不再建立虚假的 compute-chiplet 层级。
- 外部 host 通过 logic die 内 HIPI endpoint 分流为 bulk AXI4 master 与 control AXI4-Lite master，不能绕过 HIPI 访问内部 fabrics。
- Memory/I/O hub 不再是独立 chiplet，而是 logic die 内的 dual AXI fabrics + DRAM controller + CSR/debug + management/security subsystem。
- 不定义 compute-to-compute direct path、peer transfer 或 multi-compute collective path。
- 不定义 NPU tile contract 或可替换 compute tile；GPGPU 是唯一 compute ISA/microarchitecture target。

### GPGPU subsystem 规范

GPGPU subsystem 应定义为“冻结 GPGPU IP + 系统 wrapper”，而不是独立 compute chiplet，也不是让 Babel harness 重新生成 compute core。服务器端当前 `rtl/gpgpu/filelist.f` 有 285 个唯一、均存在的 SystemVerilog source entry，恰对应 285 个 source-level module，顶层文件为 `rtl/gpgpu/top/GPU.sv`。其 digest 为 `filelist.f=6413c498...50e7`、`GPU.sv=553a79a8...1322`；功能分区为 top/scheduler/pipeline/cache/memory/compute/support=`7/28/57/42/13/57/81`。顶层 `GPU` 暴露工作组 command、raw A/D memory、两个绑零 instruction-count output、一个 20-bit trace cycle-count input 和 icache-invalidate input，因此系统层必须以实际 SV 端口而不是 Scala 设想作为 reused hard boundary。

GPGPU subsystem 至少应定义：

| 子项 | 必须定义 |
|---|---|
| Tile model | GPGPU SIMT only；warp/wave/workgroup/task 粒度。 |
| Local memory | L1 I/D、shared memory/scratchpad、L2/SLC slice、cache line size、banking、ECC/parity。 |
| Requester interface | request/source ID、固定 baseline context tag、QoS class、security attribute、ordering domain；ASID/PASID 保留为零且不得启用翻译语义。 |
| Memory semantics | software-managed non-coherent；host/device buffer ownership、cache maintenance、fence rule。 |
| Performance counters | issue rate、stall reason、cache miss、NoC congestion、D2D bytes、memory latency histogram。 |
| Debug/RAS | wrapper launch gate、watchdog、first-fault、trace trigger、external drain/reset；当前 raw core 无 halt/kill/single-step/error-injection 端口，也无 poison response bit。 |

### GPGPU RTL reuse and wrapper contract

| RTL 复用事实 | 架构含义 |
|---|---|
| GPGPU 是由Ventus Chisel source elaboration得到的拆分SystemVerilog完整IP tree。 | 服务器端Chisel source与`parameters.scala`是regeneration authority，`rtl/gpgpu`是必须与生成manifest绑定的integration projection。冲突先在idea与Scala中共同裁决，再经编译、全量生成、port/hierarchy/behavior diff、Verilator门禁和原子替换收敛；不得手改生成模块。 |
| 当前 285-file SV 只有一个逻辑 functional clock。Source scan得到 164 个 `posedge clock`、16 个 `posedge R0_clk`、38 个 `posedge W0_clk`；51/51 个 R0/W0 instance port都接本地 `clock`，没有 negedge/async-reset event control或 hand-coded clock gate。 | R0/W0是 memory primitive port alias，不是额外 domain/root。`clk_gpgpu`是唯一 core clock；任何 ICG/coarse leaf gate必须位于 frozen `GPU` 外并完成 quiesce/wake/reset、generated-clock、LEC、STA与DFT验证。 |
| 顶层模块为 `GPU`，不是可直接接系统 AXI 的标准 AXI wrapper。 | 须新增 `gpgpu_subsystem_wrapper`：系统侧暴露 AXI4/CSR，内部实例化 `GPU` 并完成 host_req/rsp 与 memory protocol adapter。 |
| `GPU` host command 为 decoupled `io_host_req_valid/ready`，字段包含 workgroup id、wavefront 数量/大小、start_pc、kernel_asid/asid、kernel_size_3d、VGPR/SGPR/LDS/PDS/GDS 尺寸和 base address。 | Host/HIPI 不能直接写一组散乱信号；必须通过单一 versioned launch descriptor、doorbell、completion/first-fault record 和 field packer 生成合法 `io_host_req`。当前SV source-use scan证明`kernel_asid/asid/gds_size_total`无消费路径，`gds_baseaddr`在CTA queue后未传播到CU；baseline wrapper将四项常量驱动为零且不生成可写CSR，不赋予地址翻译或GDS能力。 |
| `GPU` memory request/response 是 project-local TL-like A/D 风格：A 为 opcode/size/source/address/mask/data/param，D 只有 opcode/size/source/data/param；data=`1024` bit、mask=`128` bit、source=`16` bit、address=`32` bit。当前 A param 恒零，D size/param 未被 core 消费，D ready 恒 1且没有 denied/corrupt/error/poison。 | 新 AXI4 adapter 必须经 directed RTL test 冻结 opcode/address/mask/D-response truth table；1024-bit single-beat AXI 使用 `ARSIZE/AWSIZE=7`，不得透传 raw 7-bit size。AXI error 对 core 采用 fail-stop/reset containment，不能伪造 success D。 |
| `GPU` 内部包含 2 个 SM wrapper、CTA interface、cluster/L2 arbiters、L1/L2 cache/shared-memory 结构和 pipeline execution units。 | 2-SM 目标与当前 RTL 树一致；系统架构可以利用这些能力做性能建模，但不能把内部模块拆开当作 harness 新生成模块。 |

核心参数冻结规则：

| 类别 | 不允许修改 | 允许在顶层 RTL 适当修改 |
|---|---|---|
| GPGPU core | 当前profile v3禁止静默改变`GPU` raw port语义、2个SM、CTA scheduler、warp/pipeline、L1/L2/shared memory、FPU/TensorCore、1024-bit A/D beat及source/address字段宽度。任何确需改变的core parameter都必须先建立新architecture/profile revision并完成软件、性能、verification、DFT、PPA影响评审。 | `gpgpu_subsystem_wrapper`、command/CSR field packer、AXI4-Lite shell、A/D-to-AXI adapter、source/ID scoreboard、synchronous-reset adapter、instance外ICG、status/perf/debug，以及经批准的`parameters.scala` profile metadata/validation和确定性全量regeneration。 |
| Generated SystemVerilog | 禁止手工修改生成模块、丢失 elaboration warning、改变 top `GPU` 或绕过 profile validation。 | 从权威 Chisel source + `parameters.scala` 全量再生成；一模块一文件；按功能分区存储；维护 manifest、filelist 和生成日志。 |
| DRAM blackbox / model | `rtl/dram`的旧`DRAM_AXI_VIP`、双bank wrapper、配置metadata和testbench仅是迁移起点。 | 允许重构为`dram_stack_controller` + `dram_stack_blackbox` + test model：1 GiB、4 data layers、8 layer/group gangs、64 banks、每beat跨8-bank gang条带化、1024-bit user payload、ECC check sideband、valid-init、refresh/scrub/thermal/DFT hooks；repair仅按显式run profile建模，storage array与physical behavior必须从ASAP7 synthesis排除。 |

因此，所谓“适当修改顶层 RTL 级架构”对 GPGPU 仍只包含 wrapper、adapter、顶层连接、CSR/SYSDBG、reset/clock、安全/DFx 外壳和verification harness；不得手改GPGPU微架构、cache/pipeline/FPU/TensorCore。该source freeze不禁止DFT工具在immutable synthesized child netlist评估/插入scan或hierarchical wrapper，但必须保留parent digest并通过LEC/test evidence。对DRAM则授予完整blackbox architecture修改权，允许替换旧VIP、重构容量/层/银行/时序/RAS/DFT行为，但不得越过1 GiB、4-data-die + base/interface-die、3D Stack + TSV和model-only claim boundary。

推荐 wrapper 分层如下：

```text
gpgpu_subsystem_wrapper
  - gpgpu_cmd_csr_adapter
      AXI4-Lite/CSR doorbell -> GPU.io_host_req
      GPU.io_host_rsp -> completion/first-fault record
  - gpgpu_tl_to_axi_mem_adapter
      GPU.io_out_a_0 / io_out_d_0 <-> AXI4 master
      1024-bit data path, 128-byte strobe, source/ID scoreboard
  - gpgpu_status_perf_adapter
      wrapper-owned 64-bit cycle/transaction counters, first-fault, icache invalidate
      raw io_inst_cnt_0/1 are tied zero; drive io_cycle_cnt from epoch-local wrapper cycle[19:0]
      pulse io_icache_invalidate only after kernel-text fence and full quiescence
      capture each io_host_rsp once into a sequence-correlated completion mailbox
      launch gate + external drain/reset; no fabricated core halt/single-step hooks
  - frozen GPU instance
      instance name/path bound to generated filelist and provenance; no manual generated-SV edit
```

#### Auxiliary raw-port 与 completion mailbox contract

| Raw port | Current RTL evidence | Wrapper contract |
|---|---|---|
| `io_cycle_cnt[19:0]` | 仅在non-synthesis trace `$fwrite`路径作为输入使用，不是performance counter output。 | 每个launch/reset epoch由wrapper-owned 64-bit cycle counter清零并递增；其低20位驱动raw input，KPI与host report始终读取完整64-bit wrapper counter，20-bit wrap只影响debug trace字段。 |
| `io_icache_invalidate` | 单bit同步输入，没有独立ack/status output。 | Kernel-text写入的全部B response与provision fence完成、无active launch、raw/AXI/CDC context全空后，wrapper在`clk_gpgpu`产生恰一周期pulse；随后以wrapper state记录完成，下一doorbell只能在该pulse之后接受。运行中写kernel text或pulse invalidate均返回policy fault。 |
| `io_host_rsp_valid/ready` | Decoupled response只返回32-bit WG ID，不携带status/error。 | `ready`只在completion capture slot可用时置1；每次handshake恰好捕获一次WG ID，与active `launch_sequence`和expected WG ID核对后跨域写入completion mailbox。Mismatch/stale/duplicate response进入first-fault；reset epoch变化不得把旧response发布给host。 |
| `io_inst_cnt_0/1` | 当前`GPU.sv`绑零。 | 不生成instruction-count capability或KPI；需要指令统计时使用wrapper/trace可证明来源并建立新实现证据。 |

#### Baseline source/ID 与 transaction invariant

`source[15:0]`不能直接截断成8-bit AXI ID。当前RTL中top request的`source[15]`应恒为0，`source[14]`区分两个SM，`source[13:0]`来自local source；L2 read/fill路径还会把MSHR index限制到0..31，而writeback等opcode路径的完整可达集合仍须directed truth-table关闭。Wrapper仍必须保存并原样返回每个**实际accepted**的16-bit source；16-entry remap限制并发数，不限制tag值域。

| 项目 | Baseline 强制合同 |
|---|---|
| AXI memory-side shape | `DATA_WIDTH=1024`、`ADDR_WIDTH=64`、`ID_WIDTH=8`；GPGPU raw `address[31:0]` 是byte address而非32-bit DPA，只允许`address[31:30]==0`，并以zero-extension映射到`DRAM_SYS_BASE=0`。不存在runtime `gpgpu_mem_window_base`。 |
| Outstanding budget | `MAX_GPGPU_OUTSTANDING=16`，属于 wrapper architecture parameter，不修改 `GPU` core；scoreboard 满时必须通过 ready/backpressure 停止接受新 raw request。 |
| ID namespace | GPGPU data transactions只使用downstream AXI ID`0x00..0x0F`；每个allocated ID保存完整16-bit accepted source、read/write type、size、opcode和error context。Current-profile assertion要求request `source[15]==0`，并按opcode验证read/fill与writeback source域；不得据此截短response source。 |
| Transfer policy | 候选 baseline 为每个 accepted line request 生成一个 128-byte AXI beat，`ARLEN/AWLEN=0`、`ARSIZE/AWSIZE=7`，write mask 映射 `WSTRB`；但 raw opcode/address/size/mask truth table 必须先由 directed RTL regression 证明并在 G4 前冻结。 |
| Ordering | 同一 allocated AXI ID 在read/write两类中合计最多一个live transaction；ID在最终`RVALID/RLAST`或`BVALID` handshake前不得复用。Same-ID严格有序；不同ID允许按完整burst完成重排，但baseline不做R beat interleave。依赖操作必须等待前序terminal response或显式fence。 |
| Error containment | unsupported raw request 在 AXI issue 前 fail-stop；AXI `SLVERR/DECERR` 记录 sticky first-fault、使 launch invalid、阻断新 launch/raw acceptance并请求 scoped recovery。raw D 无错误位，禁止生成看似成功的 poison D。 |
| Reset/recovery | wrapper 先停止 launch/request acceptance，在 project-owned adapter/fabric 排空或有界终止 downstream context，以 epoch quarantine 迟到响应，再同步 assert core reset；无法有界排空时升级为 system fail-stop。恢复策略在 formal/MAS 闭合前为 `TBD-blocking`。 |

burst aggregation、outstanding 增长和 wider ID pool 都是 evidence-gated optimization；只有 adapter occupancy/DRAM utilization trace 证明 16-entry single-beat 方案不能满足性能目标时才允许重新立项。

#### Frozen RTL 地址与host-control use contract

当前SV实例对地址和descriptor字段的使用方式必须优先于旧RDL/ABI投影：

| RTL事实 | Baseline architecture consequence |
|---|---|
| `SourceA.sv`以`{tag[18:0],set[5:0],offset[6:0]}`形成完整32-bit byte address | 外部raw A可能表达4 GiB，但本系统DRAM DPA只有30 bit；wrapper在AXI allocation前拒绝`address[31:30]!=0`，禁止截断、取模或base-add wrap。 |
| `AddrCalculate.sv`用`address>0x6FFF_FFFF && address<0x7002_0000`选择shared path；`CSRFile.sv`形成`0x7000_0000 + 17-bit lds_base` | LDS窗口严格为`[0x7000_0000,0x7002_0000)`、128 KiB/SM并在core内终止；它不得进入L2/raw A/system PA。若泄漏，因超出1 GiB而fail-stop。 |
| `PDS_BASEADDR`沿CTA scheduler到CSR/LSU传播 | 它是32-bit DPA字段；doorbell前验证base、`pds_size_per_wf*num_wf`的扩展位乘加、alignment和当前device-owned aperture。 |
| `KERNEL_ASID`与`ASID`只出现在top port，`GDS_SIZE_TOTAL`未连接，`GDS_BASEADDR`存入queue但未出现在CU dispatch bundle | 这四个端口保留于frozen instance manifest但不属于software-configurable ABI；wrapper硬连零，capability为false。非零输入在descriptor validation层返回`SLVERR`且不产生doorbell side effect。 |
| Frozen profile为8 warp slots/SM、32 threads/warp | `NUM_WF`只接受1..8，`WF_SIZE`固定32；11-bit grid dimension在本profile只接受1..1024。字段位宽不是合法值上限。 |

所有`base+size`、`base+stride*count`和burst末地址用比目标地址宽一位的中间量计算。Descriptor validation必须先完成version/sequence、fixed-zero、resource、alignment、region和ownership检查，再接受doorbell并原子生成active snapshot；字段写入本身不改变core或firewall状态。

### Memory/I/O subsystem 规范

Memory/I/O subsystem 是 clean-sheet 架构的中枢，不应只是“memory proxy”。它位于同一 logic die 内，至少包括：

- HIPI host ingress：外部 host 的 host_req、权重加载、结果读取、debug 访问全部经 HIPI endpoint 进入。
- Launch / completion CSR block：单 versioned descriptor、doorbell、completion/first-fault record、polling-first status 和 Ventus host_req/host_rsp bridge。
- Global address decoder：`ADDRMAP_V1`的完整64-bit byte address；DRAM `[0,0x4000_0000)`、五个4 KiB control pages `[0x4000_0000,0x4000_5000)`、其余`[0x4000_5000,2^64)` reserved/default-deny；禁止先截断再decode。
- Address firewall：以`ADDRMAP_V1`固定DRAM/CSR aperture为静态外层边界，并以doorbell接受时锁存的当前launch buffer ownership/suballocation为DRAM内层边界；不存在可编程GPGPU memory-window base/limit。两层均执行full-width、no-wrap、whole-transfer检查并记录first-fault。
- AXI4 data fabric：GPGPU memory adapter 与 HIPI bulk adapter 两个 1024-bit master，只能访问 `dram_stack_controller` slave。
- AXI4-Lite control fabric：HIPI或TEST/authorized-DEV SYSDBG ingress mux是唯一32-bit master，只能访问GPGPU command CSR与system CSR两个slave；LOCKED JTAG无owner，SAFE_STATUS为单向TAP-local snapshot。
- DRAM controller：AXI slave到project-defined wide-TSV DRAM native command/data/status interface，含latency/bandwidth model、ECC/scrub/fault-injection hooks；不广告不存在的generic poison，不宣称JEDEC HBM/Wide I/O合规。
- System controller：`clk_sys` fixed-function hardware FSM/sequencer，负责clock/reset qualification、link/profile/compat gate、DRAM init、GPGPU release、telemetry snapshot、debug lock和recovery policy；无instruction fetch/program memory，不是通用AXI master或firmware CPU。

#### Dual-fabric connectivity 与 forward-progress contract

| Fabric | Width / topology | Initiators | Targets | Baseline policy |
|---|---|---|---|---|
| `axi_mem_fabric_2m1s` | AXI4, data 1024 bit, byte address 64 bit, downstream ID 8 bit | GPGPU memory adapter；HIPI bulk adapter | `dram_stack_controller` | per-channel opportunity-based round-robin；GPGPU ID `0x00..0x0F`，HIPI ID `0x10..0x17`；其余 ID illegal；one active W burst。 |
| `axil_ctrl_fabric_1m2s` | AXI4-Lite, data 32 bit, byte address 64 bit, no ID | HIPI control or TEST/authorized-DEV SYSDBG through `ctrl_ingress_mux` | GPGPU command CSR；system CSR/status | no data-plane dependency；LOCKED JTAG no owner；one global accepted operation，AW/W half transaction计为active；no posted write；decode miss=`DECERR`，known-target policy/shape fault=`SLVERR`。 |

HIPI bulk adapter 的 hard outstanding budget 为 `8`，总 downstream data-fabric budget 因此为 `24`，并按numeric ID在read/write两类中共享，而不是24 read加24 write。Arbiter 采用opportunity-based progress：当requester持续有效、目标可接收且对应资源可分配时，two-requester round-robin必须在至多两个eligible grant opportunities内服务它；下游stall、当前W owner未完成或reset/isolation期间不计eligible opportunity，因此不能据此捏造wall-clock timeout。Control fabric 与 data fabric 物理分离，因此 DRAM backpressure 或 GPGPU saturation 不能阻塞 identity、first-fault、reset-cause、link-state 和 recovery control。

#### AXI4 data-plane attribute 与合法shape

| 对象 | Baseline contract |
|---|---|
| Internal transfer | `AxBURST=INCR`、`AxSIZE=7`、`AxLEN=0..15`、128-byte aligned；不得跨4 KiB、DRAM aperture、region或ownership-buffer boundary。 |
| Memory attribute | `AxCACHE=4'b0010`，即Normal Non-cacheable Non-bufferable；允许同一事务内8:1 width conversion所需的transfer修改，但项目明确禁止跨独立事务write merge、prefetch和intermediate early response。 |
| Protection | GPGPU internal data=`AxPROT=3'b001`；HIPI host bulk=`3'b010`。这些值只作project policy label，firewall仍以ingress owner、lifecycle和address ownership为authority，不构成TrustZone或产品安全声明。 |
| Optional attributes | `AxLOCK=0`、`AxQOS=0`、`AxREGION=0`；`AxUSER`不存在/width 0；不支持exclusive、locked、AXI5 atomic/barrier/CMO。 |
| Unsupported shape | `FIXED/WRAP`、narrow、unaligned、oversized burst或非法attribute在accepted transaction合法完成后返回`SLVERR`；地址无法decode才返回`DECERR`。 |
| Write strobes | 1024-bit data对应128-bit`WSTRB`。全1为full-line；全0是合法no-op但仍须完成burst并返回B；部分mask进入DRAM slice-level atomic RMW。HIPI bulk baseline只接受full-line全1 strobe。 |

#### AXI4 channel ownership、burst 与 response-routing contract

`axi_mem_fabric_2m1s` 不能只按“地址请求 round-robin”描述。AXI4 的 AW、W、B、AR、R 是独立 channel，且 W channel 没有 WID；若不显式保存 write owner，两个 master 的地址与数据可能错误配对。Baseline 必须采用以下合同：

| 项目 | 强制行为 | 验证与失败策略 |
|---|---|---|
| Channel dependency | Manager不得等待`AWREADY/WREADY`才assert`AWVALID/WVALID`，并须在stall时保持payload稳定。W可以早于、同周期或晚于AW出现；fabric/subordinate可以等待VALID再assert READY，且可在尚无owner时保持`WREADY=0`，但不能要求AW与W同周期。 | Arm channel-dependency assertions；W-before-AW、AW-before-W、simultaneous与独立stall覆盖。 |
| AW admission / W ownership | Baseline全局同时只允许一个active W burst。只有write-data owner空闲、ID slot/deny-sink/response资源可用时才接受AW；handshake记录owner、ID、expected=`AWLEN+1`、address、attribute和epoch。中央W ingress只接受该owner的beats，禁止不同master交织。 | one-active-W property；AW allocation atomicity；无owner时不接受中央W；双master skew/backpressure。 |
| Owner 与 ID release | `write_owner`只在expected final W beat且`WLAST`正确的handshake后释放，随后可接受下一AW；transaction ID slot继续保留到对应B handshake，因此可以存在多个“W已结束、等待B”的write。 | owner/slot分离assertion；B stall下继续接受后续合法write；ID不得提前复用。 |
| GPGPU write | GPGPU adapter 固定 `AWLEN=0`、单个 128-byte beat、`WLAST=1`。 | size/alignment/mask assertion；禁止缺失或额外 W beat。 |
| HIPI width conversion | Standard side为16-byte beat、`AxSIZE=4`、8..128 beats且beat count为8的倍数；write按地址顺序pack八拍及`WSTRB`为一个128-byte internal beat，read反向serialize；internal为`AxSIZE=7`、1..16 beats，最多2 KiB。两侧`LAST/RESP/ID/byte order`必须保持，final HIPI clause evidence未关闭前不得把source-side范围称为标准固有限值。 | 8:1 byte-lane/strobe mapping、8/16/120/128 source-beat boundaries、RRESP replication、single-B mapping与final-clause negative tests。 |
| B routing | 由`BID`和disjoint ID pool返回原master；B只能在AW已接受、全部expected W已接受且logical commit或确定failure后产生，`BVALID`不得等待`BREADY`。只在terminal B handshake后释放ID slot。 | BID pool、dependency/stability、exactly-one-B；unexpected/stale BID触发fatal并阻断新请求。 |
| R routing | AR handshake分配context；`RVALID`不得等待`RREADY`，stall时payload稳定。必须返回恰好`ARLEN+1` beats并在最后一拍assert`RLAST`，即使发生error也不得截短。Baseline跨ID可按burst完成重排，但一旦开始一个R burst即连续服务到RLAST，不做beat-level interleave。 | RID/RLAST/beat-count scoreboard；error-burst complete；cross-master leakage fatal。 |
| Decode/policy/error sink | Address decode miss返回`DECERR`；已decode但firewall/lifecycle拒绝、unsupported shape、disabled target或DRAM/ECC fault返回`SLVERR`。Denied/invalid write必须完整接收expected W beats再给一次B；read error仍返回完整beat count。内部first-fault保留具体cause，外部RESP不承担细分诊断。 | deny-write/read stress；DECERR/SLVERR map；无orphan W、无short R、exactly-one B。 |
| Malformed manager | Early/missing/late `WLAST`、VALID payload变化、ID非法/复用属于manager protocol violation；不得通过提前B或截短R“修复”。记录first-fault，隔离接口并fail-stop/reset；是否还能合法完成取决于已接受channel state。 | malformed-WLAST、VALID-stability、ID-reuse fault injection；no synthetic completion。 |
| Read/write fairness | AR与AW独立仲裁；W owner stall只阻塞后续write，不得无理由阻塞独立AR资源。AXI没有protocol timeout；system watchdog只能在仍能满足全部channel obligations时生成合法`SLVERR`，否则执行isolate/fail-stop/coordinated reset。 | dual-master saturation、W-stall-with-read-progress、opportunity fairness、watchdog/no-early-response properties。 |
| Timing isolation | Master/slave interface 不允许 input-to-output combinational path；必要时在 project-owned adapter/fabric/DRAM-wrapper 边界加入 skid/register slice。 | combinational-loop lint；stall-payload stability assertion；pipeline latency 纳入 timeout/performance budget。 |

Response routing 只能依赖当前 transaction context 与 disjoint ID namespace，不能通过“最后获胜 master”或 decode priority 推断。Fabric 的内部 ID 扩展若被采用，扩展位必须在 DRAM boundary 前后对称保存和剥离，并写入 `source_id_remap_contract.md`。Baseline允许DRAM scheduler在无address/RMW hazard时跨不同ID重排完整burst的完成顺序，但不引入deep reorder buffer、R beat interleave或跨独立write事务合并。

#### Control ingress ownership 与原子控制事务

`ctrl_ingress_mux` 在任一时刻只能有一个 active owner：

- HIPI control 是正常运行 owner；`SYSDBG_ACCESS`只有在`TEST`或满足`DEV` auth-result policy时才能请求 AXI4-Lite control-ingress ownership。它通过 JTAG/TCK transport 发起请求，但不“拥有JTAG”，也不改变 TAP ownership。
- Ownership 只能在 AXI4-Lite 无 outstanding read/write、AW/W 均无半事务且 response 已消费的 quiescent point 切换。Baseline全局最多一个accepted control operation，不允许read与write同时outstanding。
- `LOCKED`状态下JTAG不请求/获得ingress ownership；仅TAP-local `BYPASS/IDCODE`与可选最小RO `SAFE_STATUS`可用，后者由单向snapshot mailbox提供，不能借ingress mux绕过HIPI policy或static firewall。
- AXI4-Lite AW 与 W 可独立到达；ingress 必须在同一 owner/epoch context 内锁存并配对。Unknown address返回`DECERR`；已decode但unaligned、unauthorized、read-only write或unsupported `WSTRB`返回`SLVERR`。Doorbell/side-effect register只接受`WSTRB=4'b1111`，其余CSR合法byte-enable由generated SystemRDL定义。
- Decode使用完整64-bit PA：仅`0x4000_0000..0x4000_4FFF`可进入subdecode；page 1 (`0x4000_1000`)只选择GPGPU command slave，pages 0/2/3/4只选择system CSR slave。高32位非零、prefix/page不匹配或页内unmapped offset均不得alias；无寄存器地址返回`DECERR`且不选择另一slave。
- `address_map.yaml`拥有global page base/size/owner，`system_registers.rdl`只拥有页内relative register layout/access/reset/side effect；RTL、C header、RAL和Markdown register report必须由联合elaboration生成并逐地址diff。禁止在RTL case statement、driver header或本文另存第二份field offset。
- Ownership request、grant、deny cause 和 forced recovery 必须可观测；切换过程中禁止 silent drop、duplicate write 或跨 owner response。

这些规则必须同时进入 `dual_axi_fabric_contract.md`、`host_runtime_abi.md` 和 assertions，不能只留在 debug 文档。
