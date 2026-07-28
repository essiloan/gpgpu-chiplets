---
title: "时钟、复位、功耗与物理闭合"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 6
claude_code_load_id: CC-LOAD-06
claude_code_load_class: required-normative-detail
claude_code_previous: 04-lifecycle-security-ras-and-dft.md
claude_code_next: 06-performance-ppa-and-workload-closure.md
---

# 时钟、复位、功耗与物理闭合

> **Claude Code load marker | CC-LOAD-06 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-05 | Lifecycle/Security/RAS/DFT](04-lifecycle-security-ras-and-dft.md) · next: [CC-LOAD-07 | Performance/PPA](06-performance-ppa-and-workload-closure.md)。读取动作：全文装载四个 500 MHz primary roots、reset/CDC/RDC、single-supply 和 physical evidence gate；不得虚构 PLL、AON、DVFS、power-off 或 retention capability。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## Power, clock, reset and thermal

### 多时钟域架构结论

全系统采用四个各自内部 synchronous、彼此 asynchronous-by-default 的功能时钟域，而不是继续把所有模块压入一个 `clk_sys`。分域用于隔离 operational management、冻结 GPGPU、1024-bit memory data plane 与 HIPI Packet/Flit/link digital logic 的 timing、clock-gating、reset 和 fault-containment 责任；它不代表 DVFS，也不建立真实 always-on power domain。**本 architecture revision 已完成 nominal frequency 选择：四个可综合功能域全部固定为 500 MHz/2.0 ns，`CLKPLAN_F0_500` 是唯一 authoritative plan。**频率选择不是 timing closure；相同 nominal frequency、共同 reference 或未来共享 PLL 的设想均不能删除本版协议 CDC。

当前 RTL/synthesis integration baseline 明确采用四个 500 MHz top-level primary clock input：`clk_sys/clk_gpgpu/clk_mem/clk_hipi`。25 MHz `ref_clk` 是独立 ancillary reference/clock-health-model input，不通过普通可综合逻辑产生四个 500 MHz root。产品 PLL/clock conditioner、package pin、lock/loss-of-lock、jitter 和 bypass/test contract 均为 `TBD-blocking`；若未来用 macro output 取代 primary inputs或缩小 asynchronous relationship，必须建立新的 architecture/profile revision。

| Domain / reset | 归属模块 | 冻结频率 / 周期 | 选择理由 | 实现边界 |
|---|---|---:|---|---|
| `clk_sys` / `rst_sys_n` | local system controller、security/lifecycle/RAS、system CSR、AXI4-Lite control fabric、clock/reset status | **500 MHz / 2.0 ns** | 与现有 profile、计数器/KPI 换算一致；在 supported operational/degraded states 中服务其他域 bring-up、recovery 与 safe status。 | 独立 primary input/root/CTS；不是 AON power domain，不接受软件调频。 |
| `clk_gpgpu` / `rst_gpgpu_n` | `gpgpu_subsystem_wrapper` 与冻结 `GPU` core | **500 MHz / 2.0 ns** | 当前 285-file SV 实例是单逻辑 clock：164 个 `posedge clock`、16 个 `posedge R0_clk`、38 个 `posedge W0_clk`；51/51 个 R0/W0 port 全部接本地 `clock`，R0/W0 不是额外 domain。 | `rst_gpgpu_n` 必须适配 raw core active-high synchronous `reset`；当前 core 无内部 RTL clock gate，只允许 frozen instance 外的 coarse leaf gating。 |
| `clk_mem` / `rst_mem_n` | GPGPU/HIPI memory-side CDC termination、1024-bit AXI4 data fabric、`dram_stack_controller`、logical TSV digital shell | **500 MHz / 2.0 ns** | 1024 bit x 500 MHz / 8 = 64 GB/s 逻辑峰值；38.4 GB/s 是 60% synthetic verification target，尚未证明。 | 500 MHz 只冻结 logic controller/behavioral model cycle contract；真实 DRAM/base-die/TSV clock/strobe/deskew 是独立 package-PHY blocker。 |
| `clk_hipi` / `rst_hipi_n` | HIPI AXI width converter、Packet/CN、PAIF、Flit/CRC9/ARQ 与 link digital logic | **500 MHz / 2.0 ns** | 作为可综合数字 endpoint 的唯一功能频率，与其他功能域同属 `CLKPLAN_F0_500`；PAIF/Flit/CPIF 由 P0/P1 traffic 与实现证据推导。 | CPIF gearbox/elastic buffer隔离 500 MHz digital 与可能停止的 PHY recovered/forwarded clock；宽度、rate、ppm/SSC/wander、deskew、FIFO depth保持 blocker。 |

功能域以外的 clock interface 必须单独建模，禁止把 PHY、sideband 或 test clock 混入四个功能 root：

| Clock / interface | 冻结值 | 作用域 | 约束与声明边界 |
|---|---:|---|---|
| `ref_clk` | **25 MHz / 40 ns** | ancillary package/reference input 到 future clock-source blackbox与 `clock_health_monitor_ref` model | 不是 fifth functional data domain，也不在 RTL 中以 x20 逻辑产生 500 MHz。其 tolerance、monitor window、loss detection 和 AON supervisor仍为 blocker。 |
| `clk_hipi_sb` 或并行 sideband clock | **`TBD-blocking: OI-HIPI-004`** | HIPI link-local presence/profile/training/low-power/retrain management | serial/parallel mode、clock、packet/gap timing 必须由现行 P5 条款与选定 implementation profile确定；250 MHz 只可作为非权威候选仿真点。 |
| `hipi_tx_fwd_clk[*]` | **`TBD-blocking: OI-HIPI-004`** | selected line-rate TX source-synchronous electrical PHY | 由 modulation、line rate 与 edge convention 推导；仅在 PHY/package behavioral blackbox 与 SI/PI timing contract 中出现，不得送入普通 ASAP7 standard-cell CTS。 |
| `hipi_rx_fwd_clk[*]` | **`TBD-blocking: OI-HIPI-004`** | selected line-rate RX source-synchronous/recovered PHY | 每个 RX Lane/macro 作为外部/恢复时钟边界；通过 CPIF gearbox/elastic buffer 进入 `clk_hipi`，必须单独 CDC、training、deskew 与 lane-alignment。 |
| JTAG `TCK` | **`JTAG_TCK_S0`: 25 MHz nominal，50 MHz planning ceiling；target-not-demonstrated** | package TAP、eligible boundary scan、SYSDBG/instrument access | 异步于全部功能域；真实max由TCK/TMS/TDI pad、TDO+OE timing、min-pulse、TAP path与STA决定。TCK-to-`clk_sys`只允许one-outstanding request/response bridge；LOCKED无gateway owner。该数值不是IEEE 1149.1固有频率或器件能力。 |
| `scan_clk` | **`SCANPLAN_S0`: 50 MHz planning ceiling for shift；target-not-demonstrated** | evidence-sized dedicated compressed-scan shift | Channel width未冻结；真实max由inserted chain/lockup、pad、shift power、route、test time、ATE与DFT DRC决定。At-speed launch/capture由per-domain OCC使用对应500 MHz functional source，不能用async scan clock冒充capture。 |

### 500 MHz、1 GHz 与 2 GHz 的选择裁决

| 评估档位 | sys/GPGPU/memory/HIPI | 架构裁决 | 核心理由 |
|---|---|---|---|
| `CLKPLAN_F0_500` | `500/500/500/500 MHz` | **`authoritative` / selected** | 与 parameters、DRAM cycle model、KPI provenance 一致；compute/memory 一阶预算覆盖冻结 workload，HIPI 所需 PAIF/CPIF/PHY width/rate 则在该 500 MHz 数字功能点上另行关闭；2.0 ns 是当前可进入完整 ASAP7 multiclock closure 的唯一合同。 |
| `CLKPLAN_F1_1000` | `500/1000/1000/1000 MHz` | **`evaluated-not-selected`** | 可提高 compute/memory 与所选 PAIF 宽度对应的数字峰值，但当前 workload 不要求这些峰值；缺少 frozen 2-SM full-top post-route WNS/TNS、CTS、power/thermal 和 KPI bottleneck evidence，且会使 parameters/DRAM timing/verification profile 分叉。 |
| `CLKPLAN_F2_2000` | `500/2000/2000/2000 MHz` | **`evaluated-not-selected` / rejected for this revision** | 0.5 ns 普通数字逻辑周期会把 frozen GPGPU、1024-bit fabric、HIPI control/replay、CTS、hold、IR/thermal 同时推入高风险区；没有冻结 workload 需求或实现证据支持该复杂度。任何 PHY forwarded/recovered clock都不能作为 2 GHz functional RTL 的依据。 |

1/2 GHz 不作为 build strap、capability、软件选项、默认 MMMC view 或 regression target。未来只有在 500 MHz 端到端实测证明 compute utilization 而非 kernel/compiler/memory/CDC 是主瓶颈，并且新 revision 提供完整 post-route timing、PPA、thermal、CDC/RDC、DRAM timing 和 P0/P1 KPI evidence 时，才能重新立项；不得通过手改 generated GPGPU RTL、放宽约束或减少验证范围实现晋级。

### Clock-source、SDC 与 claim contract

- `gpgpu_chiplet_top` 在当前 integration profile中直接接收四个 500 MHz primary clock input；`clock_reset_manager` 只负责 reset/status/gating policy，不产生 500 MHz root，也不含 plan selector。只读 capability/build manifest 必须报告 `CLKPLAN_F0_500`，任何其他 ID 均 fail closed。
- SDC 对 `clk_sys/clk_gpgpu/clk_mem/clk_hipi` 分别执行 `create_clock -period 2.0`，对 `ref_clk` 执行 `create_clock -period 40.0`，并以 `set_clock_groups -asynchronous` 隔离所有未建立确定关系的 group。共享 package/reference input、相同 frequency 或整数 ratio 都不能删除 CDC。
- 由 characterized ICG 产生的 leaf clock 是 parent root 的 synchronous generated clock，必须由 tool inference 或 reviewed `create_generated_clock` 表达；不得在同一节点同时创建 unrelated primary clock。未来 PLL/mux output 只有在 macro model、phase/ratio/latency/jitter 证据闭合后才能进入 generated-clock profile。
- `clk_hipi_sb`、PHY TX/RX forwarded/recovered clocks、JTAG `TCK`、`scan_clk` 和 OCC test modes 分别建立 clock/test scenario；functional、sideband、PHY、scan 不得共用一个虚构 root。未知 clock 不得用 courseware 候选值规避 unconstrained-path gate。
- 当前频率冻结是 architecture target，不是 timing closure 声明。只有 Genus/Innovus/Tempus 的约束覆盖、pre-CTS ideal 与 post-CTS/post-route propagated-clock setup/hold、CDC/RDC、clock-gating/recovery/removal/min-pulse、power/thermal 和 no-unconstrained-path evidence 齐全后，才可把相应实现标为 verified。
- Server ASAP7 r28 NLDM 中存在 `clock_gating_integrated_cell` 候选，例如带 `ENA/SE/GCLK` 的 `ICGx1_ASAP7_75t_L`；这只允许 implementation选择 library ICG，不证明已插入或已闭合。当前 inventory 未提供可声明产品能力的 PLL/VCO、glitchless clock mux、deskew 或 SERDES/CDR macro；普通 RTL 门级逻辑不得替代这些能力。

`open_item_ledger.yaml` 必须登记并细分 `OI-CLK-001..006` 与 clock-audit blockers：25 MHz reference/package pin、四 primary root 的 current integration model 与 future PLL blackbox、phase/latency/jitter/skew/CTS、ICG/functional-test mux/OCC、clock-health monitor/AON observability、HIPI TX/RX recovered/forwarded clock与deskew、DRAM/TSV physical clock以及 clock/power/thermal signoff。HIPI width/lane/rate/sideband/clock blockers仍属于 `OI-HIPI-001..006`，不能由 clock owner反向假设。会改变 top-level port、macro、CDC depth、SDC 或 verification 的项目必须在 `G4_READY_FOR_RTL` 前关闭；产品 physical collateral缺失时保持 blocker，agent 不得自行补值。

编号固定为：`OI-CLK-001` source/reference/future macro，`002` monitor/AON/reset-cause observability，`003` ICG leaf gating/wake/test bypass，`004` CDC/RDC/MTBF/reset-epoch/waiver，`005` SDC/MMMC/CTS/JTAG-scan-OCC，`006` HIPI与DRAM/package physical clock boundary。不得另建同义 clock open-item ID。

### Clock gating、clock-health 与 wake contract

Baseline 保持四个 top-level root input运行，只允许 root 后的 branch/leaf gating；不得使用 `clock & enable`、组合 mux 或由异步 CSR bit直接驱动 ICG。每个 gated leaf 必须具备：source-domain stable enable、request/acknowledge、quiescence proof、test force-on、generated-clock/CTS modeling、clock-gating STA check、LEC、scan/OCC 与 wake/reset test。Root alive、control leaf running 和 bulk leaf enabled必须作为三个不同状态观测。

| Root | 必须运行的最小 control leaf | 可 gate 的 leaf | Gate-entry 不变量 | Wake/reset 不变量 |
|---|---|---|---|---|
| `clk_sys` | reset/clock status、lifecycle、first-fault 与 safe-status path | noncritical telemetry/extension leaf | target leaf无 transaction | root/control leaf在 supported state不 gate；不得宣称 AON power。 |
| `clk_gpgpu` | frozen instance 外的 clock-control/reset adapter小岛，或具有等价可靠性的 `clk_sys` control path | `GPU` 与 raw-side bulk functional branch | no launch；raw/adapter/CDC FIFO/scoreboard/late-response context全部 quiescent | 先开 leaf、保持 synchronous `GPU.reset` asserted、建立新 epoch，再 release与接收 launch。 |
| `clk_mem` | refresh/ECC/init/scrub/thermal、fault/status与gate controller；optional repair仅在run profile启用 | 1024-bit fabric/controller data leaf | no outstanding；不处于refresh/init/fault transition | refresh deadline/requester wake先开data leaf；reset release不依赖stopped leaf。 |
| `clk_hipi` | 当前 link state要求的 sideband/training/replay/timer/fault path | bulk AXI/Packet/Flit datapath | no AXI/Packet/ARQ context；profile允许 | recovered clock丢失时仍能 isolation/reset/retrain；bulk在requalification前保持关闭。 |

`clock_health_monitor_ref` 可在 ancillary `ref_clk` domain 内对四个 root进行 edge/toggle-window qualification，再通过 coherent snapshot handshake送入 `clk_sys`。Reference tolerance、measurement window、missing-pulse threshold、frequency/duty/jitter envelope、startup/debounce、detection latency、test-mode行为及状态 retention/readout均为 `TBD-blocking`；`clk_sys` 不能在停止后自证失效，`ref_clk` 也不能自证自身丢失。没有 independent AON oscillator/supervisor与retained fault storage时，只能声明 modeled monitor，不能声明 fail-operational/AON clock-loss诊断。

### 功能 CDC 边界与 bridge 合同

| Source -> destination | Payload / direction | Required crossing | 必须保持的语义 |
|---|---|---|---|
| `clk_sys` <-> `clk_gpgpu` | launch descriptor/doorbell、completion、fault、counter snapshot | bounded async command/response FIFO 或 req/ack mailbox | atomic doorbell、one active launch、launch sequence、exactly-once side effect；多 bit bus 不得逐 bit synchronizer。 |
| `clk_gpgpu` <-> `clk_mem` | frozen 1024-bit A/D request/response、source[15:0]、mask；raw D 无 error/poison 且 ready 恒 1 | depth-budgeted dual-clock request/response FIFO + project-owned AXI adapter outside frozen core | full source/tag、ordering与request backpressure；AXI error 转 wrapper fail-stop/reset，不得伪造 raw success D。 |
| `clk_hipi` <-> `clk_mem` | HIPI bulk AXI4 AW/W/B/AR/R | protocol-complete AXI asynchronous bridge；五个channel可各用独立async FIFO，但每channel order、payload stability、ID、beat count、epoch与destination-side AW/W owner FSM必须完整 | W可跨域后早于AW出现且不能被判错；AW owner through expected WLAST、BID/RID routing、burst/4 KiB boundary、duplicate suppression；不能假定固定AW/W相对延迟。 |
| `clk_hipi` <-> `clk_sys` | HIPI in-band control AXI4-Lite、同步后的 link-local sideband event、link/status snapshot | 单 outstanding async request/response bridge；event pulse stretcher/handshake；coherent snapshot | lifecycle/access policy、sideband/in-band availability boundary、quiescent HIPI/JTAG ingress handover、read response correlation、sticky event no-loss。 |
| `clk_mem` -> `clk_sys` | DRAM init/refresh/RAS/thermal/first-fault status | synchronized level、sticky event handshake 或 request-captured snapshot | status bundle coherency、first-fault retention、64-bit saturating counter与overflow sticky。 |
| external PHY/recovered clock、JTAG `TCK`、`scan_clk`、OCC、POR -> functional domains | serial/link/test/reset | dedicated PHY CDC、async FIFO、test-clock mux/lockup/OCC、reset synchronizer | 与 functional CDC 分开签核；architecture model 不构成 PHY、scan insertion 或 at-speed coverage claim。 |

所有 async FIFO 必须定义 depth、full/empty margin、registered Gray pointer、per-bit synchronizer、one-bit-transition assertion、Gray-bus skew/max-delay、双方 reset convergence、epoch flush 和 metastability assumption；只有双方确认同一 generation、pointer/status收敛后才能重新接流量。所有 handshake必须定义 source stability、destination acknowledgement、system-watchdog policy与 requester-specific retry/error/fail-stop。AXI没有protocol timeout：任何watchdog动作都不能在expected WLAST前产生B或截短R，无法合法完成时只能isolate/fail-stop/coordinated reset。跨域counter默认使用request-captured snapshot，不允许直接采样multi-bit free-running bus；pulse/event使用toggle、stretch+ack或mailbox，不得把短pulse当quasi-static level。

Single-bit synchronizer 的两级是结构下限，不是可靠性结论。每条 chain 必须记录 destination frequency、source toggle/event rate、settling time、library cell/PVT、placement、inter-stage delay/slack 与 system FIT/MTBF allocation；当前 ASAP7 collateral没有本项目校准的 metastability `tau/T0`，因此不得发布定量 product MTBF。第一阶段不得扇出普通逻辑，chain必须防止 retime/duplication并检查 reconvergence/glitch。`set_clock_groups -asynchronous` 只切断普通 STA关系，不能替代 CDC/RDC、Gray-bus physical constraint或 protocol assertion。

CDC/RDC collateral应按 Accellera CDC Standard 1.0 的 clock group、associated source/destination clock/reset和 design/tool revision语义组织，供 hierarchical integration复用。每个 waiver必须包含 violation ID、structural evidence、functional/formal assumption、owner、clock/reset profile、创建与失效 revision及 revalidation trigger；wildcard、无 expiry、仅凭 waveform或以“同频”为理由的 waiver均不允许。

### Reset、fixed-frequency contract 与恢复规则

- Canonical naming：`por_n` 是唯一 external asynchronous top-level POR input；project-owned `rst_sys_n/rst_gpgpu_n/rst_mem_n/rst_hipi_n` 是 internal reset trees，均 asynchronous assert / local-clock synchronous release。Release synchronizer至少两级，最终深度由 500 MHz destination、toggle/arrival assumptions、library metastability data与reliability budget选择，不能把固定两级写成 MTBF closure。Reset-source aggregation必须 glitch-free，POR/assertion优先。
- 冻结 `GPU.reset` 是 active-high synchronous input，必须由 wrapper在 `clk_gpgpu` 有效时产生。若 core leaf已停止，先由 wrapper/fabric isolation阻断接口，再打开 clock并保持 `GPU.reset=1` 足够周期，最后同步释放；不得宣称停钟时 raw core register已立即清零。
- POR 后先保持 firewall default-deny，并要求所有进入当前 release stage 的 source/blackbox clock稳定；随后按 `clk_sys/rst_sys_n` -> selected HIPI sideband与`clk_hipi/rst_hipi_n` -> link profile/training/U0 management -> software compatibility -> `clk_mem/rst_mem_n`/DRAM init -> `clk_gpgpu`/wrapper reset release与同步 core reset deassert -> command/bulk enable推进。PHY forwarded/recovered clock仅在相应 lane training/active 状态要求 alive。
- 任一功能 root未 qualified、频率监测不匹配 500 MHz、sideband/PHY clock在所需状态下未 ready、reset未释放或 CDC bridge未完成 epoch initialization时，data-plane firewall必须保持 deny。`clk_sys`活着时management status保持可读；optional TAP-local SAFE_STATUS必须带valid/epoch/stale。Total `clk_sys`/`ref_clk` loss下没有independent producer/AON retention evidence时不能保证fresh status/reset-cause，只能保证已实现的TAP-local shift behavior。
- 局部reset前必须阻止新allocation并执行drain。System watchdog不是AXI protocol timeout：对accepted、well-formed HIPI/AXI context，只有在所有required W beats已接收且能产生一个B，或能返回完整`ARLEN+1` R beats时，才可用`SLVERR`结束；禁止early B和short R。无法满足这些obligation时必须isolate/fail-stop并执行coordinated reset。冻结GPGPU context只能由wrapper fail-stop、downstream drain/quarantine和同步core reset处理；reset后的late response视为stale/fatal，不能进入新epoch。
- `rst_mem_n` assertion 必须隔离 GPGPU/HIPI memory masters；`rst_gpgpu_n` 不得清除 DRAM/host-owned data；`rst_hipi_n` 不得隐式复位 GPGPU/DRAM；`rst_sys_n` assertion 触发全数据面 fail-closed。每个 domain 使用单调 `reset_epoch` 或等价 generation tag 检测跨 reset stale completion。
- Physical profile若选择`TRST_n`，它只复位TAP，不替代functional reset。DFT controller/scan reset由POR与selected test architecture内部生成；在pin/profile关闭前不冻结独立`test_reset_n` pad。OCC必须按`clk_gpgpu/clk_mem/clk_hipi/clk_sys`分区生成launch/capture contract，不能把async `scan_clk`直接当functional capture clock。
- 对实际采用 asynchronous-reset cell 的 project reset synchronizer，STA必须检查 recovery/removal、min pulse width与 assertion/release timing；reset consistency monitor应验证 parent/cause与leaf assertion在允许 synchronization latency内配对。Clock gate关闭期间禁止 release依赖该 stopped leaf的 reset或 wake FSM。
- 本版不存在 frequency-plan transition。任何频率变化都是新 architecture/profile revision，并要求全系统 reset/reprovision、约束与 KPI provenance 重建；Security/lifecycle state 与 clock/reset policy 不得由普通 host data-plane write 控制。

### Thermal and power planning

logic die 上方 modeled 3D DRAM stack 的 thermal risk 不是后端问题，而是 architecture input：

- GPGPU hot spots 与上方 3D DRAM stack 需要 floorplan adjacency review。
- Memory bandwidth target must include thermal throttle model。
- Power delivery must include package-level PDN, decap, simultaneous switching noise, D2D IO activity。
- Fast throttle与thermal containment必须是architecture-level、bounded-latency hardware request/event；不得默认等同于HIPI sideband。Baseline没有PMIC、power switch或独立power-cut控制，只能停止新allocation、throttle、drain/fail-stop并向external platform请求处置，不能宣称on-die emergency shutdown。只有选定P5 profile明确支持、独立于高带宽data-lane progress且latency/fail-safe evidence闭合时，才允许附加映射状态或request/ack。
- Thermal sensors / modeled observation points should cover GPGPU hot spots、local fabric/controller、3D DRAM adjacency 和 HIPI lane macro area。
- Power/thermal report 必须标注 `CLKPLAN_F0_500`、四个 500 MHz primary input/root、25 MHz monitor reference、root/control/bulk leaf activity、实际选定的 sideband/PHY blackbox clock profile、voltage、clock-tree model和blackbox boundary；HIPI profile未关闭时相关功耗保持 unknown/TBD，不得套用250 MHz/4 GHz候选值，也禁止把500 MHz功耗线性外推后宣称1/2 GHz普通数字逻辑可用。

Advanced packaging 的高密度互连和 stacked-memory integration 会把 power、thermal、reliability、test、mechanical stress 和 signal integrity 一并推到系统规划阶段。

### 3D package co-design closure contract

本项目即使 no-tapeout，也不能只画“logic die 上方有 DRAM”的示意图而不建立可追踪 package contract。die stack、package/substrate、bump/TSV planning、inter-die timing、power/thermal analysis 和 physical verification 必须共享同一组命名、坐标和 evidence status。

`package_stack_budget.yaml` 至少包含：

```yaml
package_stack:
  topology: "bottom ASAP7 logic die + one base/interface die + four 256 MiB DRAM data dies"
  vertical_die_count_total: 6
  memory_stack_die_count_excluding_logic: 5
  data_die_count: 4
  base_interface_die_count: 1
  user_capacity_mib: 1024
  open_item_ledger_ref: "open_item_ledger.yaml#OI-PKG-001..OI-PKG-010"
  owner_role: package_architect
  close_by_gate: product_physical_profile_gate
  stack_order_bottom_to_top: [logic_die, base_interface_die, dram_data_die0, dram_data_die1, dram_data_die2, dram_data_die3]
  orientation_and_die_rotation: "TBD-blocking: OI-PKG-001"
  die_outline_um: "TBD-blocking: OI-PKG-002"
  die_to_die_coordinate_origin: "TBD-blocking: OI-PKG-003"
  tsv_and_bump_map:
    logical_data_payload_bits: 1024
    logical_byte_mask_bits: 128
    logical_ecc_bits: 72
    physical_data_and_repair_map: "TBD-blocking: OI-PKG-004"
    clock: "TBD-blocking: OI-PKG-004"
    sideband: "TBD-blocking: OI-PKG-004"
    test_debug: "package TAP/SYSDBG/instrument access + supplier serial/FPP + TSV/HIPI profile test; TRST/scan/FPP widths and physical map TBD-blocking: OI-DFT-001/003/005, OI-PKG-004"
    power_ground: "TBD-blocking: OI-PKG-004"
    spare_repair: "TBD-blocking: OI-PKG-004"
  keepout_and_macro_regions: "TBD-blocking: OI-PKG-005"
  package_parasitic_model_status: absent
  inter_die_timing_budget_ps: "TBD-blocking: OI-PKG-006"
  signal_integrity_budget: "TBD-blocking: OI-PKG-007"
  power_delivery_budget: "TBD-blocking: OI-PKG-008"
  thermal_boundary_conditions: "TBD-blocking: OI-PKG-009"
  mechanical_reliability_assumptions: "TBD-blocking: OI-PKG-010"
  analysis_evidence:
    inter_die_sta: not_run
    power_integrity: not_run
    thermal: not_run
    physical_verification: not_run
```

TBD 不代表可以忽略：每个 TBD 必须有 owner、close-by gate、输入文件和 fail criterion。Baseline 与 physical-closure work 在没有真实 package technology、parasitic、thermal boundary condition 或 memory PHY collateral 时，只能声称完成模型级 boundary planning，不得声称 3D package、TSV、SI/PI、thermal 或 inter-die timing signoff。die、package 与 RTL 端口必须共享一个 coordinate/net naming source，禁止在 SVG、top-level port、bump map 和 package database 中分别手工维护。

### Power intent、CDC/RDC 与 MMMC closure

四个功能域使 CDC/RDC 成为 baseline signoff 对象。普通 RTL simulation、单一 STA scenario 或“频率是整数倍”均不能证明 crossing 正确；F0 中四个域同为 500 MHz 也不能隐含相位一致。`clock_domain_frequency_plan.yaml`、`clock_generation_and_test_clock_contract.md`、`clock_reset_crossing_matrix.yaml`、`multiclock_mmmc_scenarios.yaml` 与 `power_state_table.yaml` 必须从同一 clock/reset source 生成。

Machine-readable contract 至少包含：

```yaml
clock_reset_crossings:
  - source_domain: clk_gpgpu
    destination_domain: clk_mem
    signal_class: protocol_payload_1024b_with_tag
    crossing_primitive: dual_clock_protocol_fifo
    preserves: [source_id, ordering, request_backpressure, wrapper_fault_state, reset_epoch]
    reset_relation: asynchronous_assert_synchronous_release
    verification: [cdc_static, rdc_static, protocol_assertion, reset_drain_test]

clock_plans:
  CLKPLAN_F0_500: {clk_sys_mhz: 500, clk_gpgpu_mhz: 500, clk_mem_mhz: 500, clk_hipi_mhz: 500, status: authoritative, selection_state: selected, selectable_at_runtime: false}

ancillary_clocks:
  ref_clk: {freq_mhz: 25, period_ns: 40.0, status: modeled_ancillary_reference_and_monitor_input, functional_domain: false}
  clk_hipi_sideband: {freq_mhz: "TBD-blocking: OI-HIPI-004", mode: "TBD-blocking: serial_or_parallel", status: profile_derived}
  hipi_tx_rx_forwarded: {freq_mhz: "TBD-blocking: OI-HIPI-004", mode: "derived_from_modulation_and_edge_convention", io_rate_gbps: "TBD-blocking: OI-HIPI-004", status: modeled_phy_blackbox_after_profile_closure}
  jtag_tck: {profile_id: JTAG_TCK_S0, nominal_mhz: 25, planning_ceiling_mhz: 50, status: target_not_demonstrated_not_device_capability}
  scan_shift_clk: {profile_id: SCANPLAN_S0, planning_ceiling_mhz: 50, status: target_not_demonstrated_post_insertion_sized}

clock_source_model:
  integration_baseline: four_top_level_primary_functional_clock_inputs
  synthesizable_ref_to_500mhz_generation: false
  future_pll_clock_macro_status: "TBD-blocking: OI-CLK-001..006"
  relationship_change_requires_new_architecture_revision: true

clock_gating:
  root_inputs_remain_running: true
  allowed_structure: characterized_icg_generated_leaf_clock
  manual_clock_and_enable: prohibited
  required_evidence: [quiesce_ack, generated_clock, clock_gating_sta, cts, lec, test_force_on, reset_wake_test]

clock_health_monitor:
  measurement_domain: ref_clk
  status: modeled_with_blocking_parameters
  blockers: [reference_tolerance, measurement_window, missing_pulse_threshold, detection_latency, clk_sys_loss_readout, ref_clk_self_loss_detection]

evaluated_not_selected:
  CLKPLAN_F1_1000: {clk_sys_mhz: 500, clk_gpgpu_mhz: 1000, clk_mem_mhz: 1000, clk_hipi_mhz: 1000, status: evaluated_not_selected}
  CLKPLAN_F2_2000: {clk_sys_mhz: 500, clk_gpgpu_mhz: 2000, clk_mem_mhz: 2000, clk_hipi_mhz: 2000, status: evaluated_not_selected}

mmmc_scenarios:
  selected_plan_id: CLKPLAN_F0_500
  required_modes: [functional_setup, functional_hold, reset_bringup_recovery, clock_gated_idle, sideband, phy_blackbox_boundary, tap_local, sysdbg_access, instrument_access, scan_shift, occ_capture, memory_test, multidie_test, hipi_phy_test]
  clock_relationship_default: asynchronous
  timing_corners: [ss_0p72v_100c, tt_0p77v_25c, ff_0p88v_m40c]
  rc_policy: typ03_qrc_reused_across_timing_corners_no_corner_specific_rc_claim
  required_evidence: [sdc_lint, cdc, rdc, mtbf_inputs, exception_diff, no_unconstrained_paths, pre_cts_sta, post_cts_propagated_sta, post_route_sta, clock_gating_and_min_pulse, area, power, thermal, kpi]

power_states:
  - state: ON
    clock_domains: [clk_sys, clk_gpgpu, clk_mem, clk_hipi]
    clock_gates: [all_open]
    interfaces: [management, command, bulk, debug_if_authorized]
  - state: IDLE_CLOCK_GATED
    clock_domains: [clk_sys, clk_gpgpu, clk_mem, clk_hipi]
    root_clock_inputs: [all_running]
    clock_gates: [gpgpu_bulk_leaf_closed, hipi_bulk_leaf_closed, mem_data_leaf_closed, required_control_leaves_open]
    interfaces: [management_status, wake_event]
    entry: no_outstanding_or_explicit_drain
    exit: synchronized_wake_then_leaf_clock_enable_then_reset_epoch_profile_recheck
```

唯一 `CLKPLAN_F0_500` 必须建立完整 SDC/MMMC mode/corner matrix，而不是只创建一个 2.0 ns clock。当前 canonical timing corners是 setup候选 `ss_0p72v_100c`、typical `tt_0p77v_25c`与 hold候选 `ff_0p88v_m40c`；三者均复用 `qrcTechFile_typ03_scaled4xV06`，因此报告必须写明“typ03 QRC reused”，不得宣称 corner-specific RC variation。约束必须覆盖 four primary roots、`ref_clk`、ICG generated leaves、clock uncertainty decomposition、transition、async clock groups、reviewed false-path/multicycle exceptions、sideband/PHY/test clocks、I/O delays、CDC cells、OCC launch/capture、mode/case analysis和 disabled arcs。每个 exception必须可追踪、计数、hash/diff并有 owner；wildcard exception、unconstrained endpoint、multiple-clock ambiguity或用 async group掩盖 Gray-bus/reset/gating check均阻断 closure。1/2 GHz只保留历史评估状态，不进入 baseline SDC/MMMC、capability或回归矩阵。

Baseline只有一个logic supply/power domain，不实现power shutoff、retention、isolation domain、level shifter或runtime voltage/frequency transition；因此不得生成虚假UPF domain/power state table语义、动态电压表或DVFS capability。`ON`与`IDLE_CLOCK_GATED`只是同一supply下的clock activity state。若后续增加独立电源域、PMIC/power switch或runtime switching，必须新建architecture revision，并同时增加UPF authority、isolation/retention/level-shifter、power-state simulation、power-aware equivalence、RDC和transition safety gate。所有CDC/RDC/STA waiver必须包含structural evidence、functional assumption、owner、fixed clock profile与corner。

### 1024-bit data path 与 DRAM 时间归一化合同

所选 `1024 bit × 500 MHz` 对应 `64 GB/s` 理想单向 payload peak，但这只是接口宽度乘名义频率，不是 sustained bandwidth 或可布线性证明。500 MHz 的 1024-bit path 仍是高风险物理路径；不得因 GPGPU raw port 与 DRAM VIP 宽度相同就假定可以零级流水贯穿 wrapper、CDC、fabric 和 DRAM boundary。MAS 必须建立 `wide_datapath_pipeline_budget.yaml`，至少记录：

| Boundary | 允许结构 | 必须预算的影响 |
|---|---|---|
| Raw GPGPU -> memory adapter | project-owned input skid/register；不得修改 raw core port | request acceptance、source scoreboard allocation latency、`clk_gpgpu` timing |
| Memory adapter / `clk_gpgpu` -> data fabric / `clk_mem` | protocol-aware dual-clock FIFO + AXI-compliant register slice | pointer CDC、VALID/READY stability、backpressure、depth、added source/destination cycles |
| Data fabric arbitration | registered grant/owner state；禁止 combinational READY loop | AW/W owner lock、AR/AW fairness、critical mux depth |
| HIPI bulk / `clk_hipi` -> data fabric / `clk_mem` | per-channel async FIFO组成的protocol-complete AXI CDC bridge | channel order/payload stability、AW/W任意skew、destination owner FSM、BID/RID、burst/epoch、queue depth |
| Data fabric -> `dram_stack_controller` | output skid/register + response register | R/B routing、timeout、read/write service latency、selected `clk_mem` plan |
| `dram_stack_controller` -> logical wide-TSV blackbox | project-owned command/data/status pipeline，physical implementation model-only | layer/bank decode、inter-die timing、clocking、PHY/package budget |

DRAM blackbox只引用`03-memory-and-dram-architecture.md`定义的`DRAM_MODEL_V0_COMPAT`：row-hit/row-miss/write-commit/read-write-turnaround/refresh-interval/refresh-block为`24/48/20/4/3900/32`个`clk_mem`周期，并按该文档的accept/issue/complete measurement point计数。本物理章节不再维护重复的ns换算或固定scrub周期；真实technology、PHY clock/strobe、training、retention和silicon timing未选择前，这些值只属于deterministic smoke regression。Scrub由full-pass deadline、带宽/功耗预算和refresh优先级约束，不以`clk_mem`固定周期冒充产品可靠性要求。

在 `G3_MAS` 前必须为所选 500 MHz plan 给出各 channel 的最大 pipeline stage、async FIFO depth、queue depth、bypass policy、reset behavior、source/destination cycle latency和绝对时间 accounting；在 `G4_READY_FOR_RTL` 前必须证明没有 input-to-output combinational path，也没有跨域多 bit 裸连。Genus/Innovus run 应分别报告 1024-bit data mux、CDC FIFO、ID/owner control、ready fanout、congestion、CTS 与 toggle power。project-owned boundary 可按 500 MHz closure evidence 增加 register slice/FIFO depth，但必须同步 performance/timeout/DRAM-cycle/verification contract；禁止修改 frozen core、降低 evidence gate或用名义频率掩盖 CPI/利用率问题。
