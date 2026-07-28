---
title: "GPGPU Chiplets 时钟域架构审核、纠错与关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-14
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 12
claude_code_load_id: CC-LOAD-12
claude_code_load_class: required-informative-audit
claude_code_previous: 10-full-system-architecture-audit-and-closure-plan.md
claude_code_next: 12-dram-architecture-audit-and-closure-plan.md
confidence: high-for-local-rtl-and-pdk-facts-medium-for-unimplemented-clock-contracts
source_accessed: 2026-07-14
topic_tags:
  - area/digital-ic-design
  - area/rtl
  - area/verification
  - area/physical-design
  - concept/clock-domain-crossing
  - concept/reset-domain-crossing
  - concept/clock-tree-synthesis
  - status/design-relevant
source_links:
  - "https://accellera.org/images/downloads/standards/cdc/CDC_Standard_v1.0.pdf"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform/jaspergold-clock-domain-crossing-app.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://opentitan.org/book/hw/top_earlgrey/ip_autogen/rstmgr/doc/theory_of_operation.html"
  - "https://opentitan.org/book/hw/top_darjeeling/ip_autogen/clkmgr/doc/theory_of_operation.html"
  - "https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/cts/README.html"
---

# GPGPU Chiplets 时钟域架构审核、纠错与关闭计划

> **Claude Code load marker | CC-LOAD-12 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-11 | Full-System Audit](10-full-system-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-13 | DRAM Audit](12-dram-architecture-audit-and-closure-plan.md)。读取动作：将本文与 [CC-LOAD-06 | Clock/Reset normative contract](05-clock-reset-power-and-physical-closure.md)成对装载；未关闭的 clock source、CDC/RDC、gating、MMMC/CTS 输入必须保持 blocker。

## 0. 审核结论

本文记录 2026-07-14 对 `designs/gpgpu_chiplets/idea` 时钟、复位、CDC/RDC、clock gating、test clock、MMMC/CTS 以及 HIPI/DRAM 外部时钟边界的专项审核。本文解释证据、纠错依据和关闭方法，不覆盖 `gpgpu-chiplets.md`、`00..07` 与 `SYS-001..SYS-081` 的规范权威。

审核后的系统结论如下：

1. **四个 500 MHz 功能域继续保留，但 clock-source baseline 必须改正。** 当前 RTL/synthesis integration profile 由 `gpgpu_chiplet_top` 接收 `clk_sys`、`clk_gpgpu`、`clk_mem`、`clk_hipi` 四个 500 MHz primary clock input；25 MHz `ref_clk` 是 ancillary reference/monitor input，不在 synthesizable RTL 中通过普通逻辑倍频产生四个 500 MHz clock。
2. **同频不等于同步。** 本 revision 将四个 primary clock group 永久视为 asynchronous-by-default，并保留全部协议 CDC。未来即使四路 clock 来自同一 PLL/reference，也只有新的 architecture revision、可复现 macro model、phase/ratio/latency/skew contract 和 STA/CDC evidence 才能改变关系。
3. **冻结 GPGPU 是单逻辑时钟域。** 当前 285-file SystemVerilog tree 的顶层只有 `clock`；`R0_clk/W0_clk` 是 memory primitive port alias，全部接本地 `clock`，不是独立或 generated clock。当前 generated SV 未发现手写 clock gate；系统只能在 frozen core 外做经 quiescence 证明的 coarse leaf gating，不能宣称 core-internal clock gating。
4. **`clk_sys` 不是产品级 always-on power domain。** 它是 supported operational/degraded state 中必须保持服务的 management domain。Baseline 没有独立 AON 电源、retention、watchdog oscillator 或 guaranteed reset-cause storage；全时钟或 `ref_clk` 丢失时的自诊断与证据保留仍是 blocking gap。
5. **JTAG/scan 数值是规划目标与上限，不是器件能力或实现事实。** `JTAG_TCK_S0={25 MHz nominal, 50 MHz planning ceiling}` 与 `SCANPLAN_S0={50 MHz planning ceiling for shift}` 保留为 `target-not-demonstrated`；没有 TAP/SDC/STA、可用 DFT engine、OCC/ATPG 与 test-clock simulation 证据时不得写成 authoritative implementation profile。
6. **CDC/RDC 不能由 async clock group 或普通仿真关闭。** Crossing 必须同时具备结构、协议、reset convergence、metastability/MTBF、reconvergence、waiver 和 selected-profile evidence。`set_clock_groups -asynchronous` 只表达 STA 关系，不验证数据传输，也不能替代 Gray-bus skew、FIFO pointer、handshake stability 或 reset-epoch 检查。
7. **500 MHz 是 architecture target，不是 CTS/MMMC closure。** 当前 server PDK 有可用于实现 clock gating 的 ASAP7 ICG cells，但没有已识别的 PLL/VCO/product clock source。SS/TT/FF Liberty 可用，三个 timing corner 当前都复用 typ03 QRC；因此不能声称 corner-specific RC signoff。

## 1. 审核范围与方法

### 1.1 本地工程证据

| Evidence | 检查内容 | 证据等级 |
|---|---|---|
| `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/filelist.f` | 285 个唯一 SV entry、one-module-per-file 集成边界 | primary local implementation evidence |
| `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/top/GPU.sv` | top clock/reset ports、raw A/D ports、constant ties | primary local implementation evidence |
| `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/**/*.sv` | event control、memory clock alias、reset style、clock-gating lexical scan | primary local implementation evidence；lexical scan 不等于 netlist/STA proof |
| `/home/s8/PDK/asap7/asap7sc7p5t_28/LIB/NLDM/*.lib` | ICG、recovery/removal、min-pulse timing arc 与 corner inventory | primary local PDK evidence；ASAP7 是 predictive research PDK |
| `/home/s8/Babel/.claude/references/asap7_cadence_{assets,corners}.md` | harness 的 PDK 路径、corner 名称与 typ03 QRC reuse policy | reviewed local harness policy |
| `designs/gpgpu_chiplets/idea/*.md`、`parsed_idea.json`、SVG | clock/reset/CDC/test/physical projection 一致性 | project architecture source |

本轮使用 deterministic text scan、port/hierarchy review、Liberty attribute probe 与跨文档 semantic diff。未执行 synthesis、CDC/RDC tool、STA、CTS、DFT insertion、ATPG 或 silicon characterization，因此本文不把结构审查升级为 signoff。

### 1.2 外部权威依据

| Source | 本项目采用的规则 | 使用边界 |
|---|---|---|
| [Accellera CDC Standard 1.0, March 2026](https://accellera.org/images/downloads/standards/cdc/CDC_Standard_v1.0.pdf) | §4.3 关联 port 的 source/destination clock/reset；§4.4 默认异步、同组才同步；Clause 5 描述 RDC collateral；Annex A.4 给出 reset clock-domain/polarity failure modes。 | 用于 collateral schema 与 integration signoff 组织；不替代实现工具检查。 |
| [Cadence Jasper Clock Domain Crossing App](https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-verification-platform/jaspergold-clock-domain-crossing-app.html) | CDC/RDC signoff 需要 clock/reset intent、structural、functional、reconvergence、metastability-aware 和 waiver validation。 | 产品页面说明能力；具体 command/waiver policy 仍须以服务器安装版本手册和 run log 为准。 |
| [Cadence Tempus Timing Signoff Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html) | MMMC/STA 与 Innovus/Quantus integration 是时序证据链的一部分。 | 不据此声称本项目已闭合。 |
| [OpenTitan Reset Manager theory of operation](https://opentitan.org/book/hw/top_earlgrey/ip_autogen/rstmgr/doc/theory_of_operation.html) | reset tree 应按目的 clock 同步；leaf/parent reset consistency、同步延迟和 timeout 需要显式检查；reset cause 需有独立存储边界。 | 作为公开工程参考，不把 OpenTitan 的具体安全编码照搬为本项目要求。 |
| [OpenTitan Clock Manager theory of operation](https://opentitan.org/book/hw/top_darjeeling/ip_autogen/clkmgr/doc/theory_of_operation.html) | 负责 clock/reset release 的 control island 不能依赖被自己关闭的 gated branch；clock enable/disable 应有 request/acknowledge 和状态。 | 只采用控制不变量，不复制其产品 clock tree。 |
| [OpenTitan hardware comportability clock/reset rules](https://opentitan.org/book/doc/contributing/hw/comportability/index.html) | Block 应明确 primary clock/reset；其公开规则采用 asynchronous active-low assertion 与 destination-clock synchronized deassertion。 | 支持 reset style 参考；本项目 frozen GPU 的 synchronous active-high reset仍由实际 SV优先。 |
| [OpenROAD Clock Tree Synthesis documentation](https://openroad.readthedocs.io/en/latest/main/src/cts/README.html) | CTS 需要明确 roots、buffer/library、wire RC、sink/macro clustering、obstruction 与 post-CTS evidence。 | 用于独立交叉检查；实际项目仍使用 Cadence flow。 |
| [Intel Timing Analyzer metastability analysis](https://www.intel.com/content/www/us/en/docs/programmable/683068/18-1/metastability-analysis.html) | synchronizer chain 的可靠性应按 MTBF 分析，而非只写固定两级；MTBF 与 clock/data rate、settling time 和器件参数有关。 | FPGA 文档仅支持一般方法；不能把 Intel 数值用于 ASAP7。 |

### 1.3 Retrieval log

```yaml
retrieval_log:
  task: "审核 GPGPU chiplet idea 的 clock/reset/CDC/RDC/gating/MMMC/test-clock 架构"
  date: "2026-07-14"
  queries:
    - "Cadence official CDC RDC Jasper reconvergence waiver"
    - "Cadence official Tempus MMMC timing signoff"
    - "Accellera CDC Standard 1.0 clock_group associated reset"
    - "OpenTitan clock manager reset manager clock gating reset synchronization"
    - "OpenROAD CTS official roots clock gate propagated clock"
    - "Intel official metastability MTBF synchronizer"
  sources_checked:
    - title: "Accellera CDC Standard 1.0"
      type: standard
      status: used
      reason: "current vendor-neutral CDC/RDC integration collateral authority"
    - title: "Cadence Jasper CDC and Tempus official documentation"
      type: vendor-manual
      status: used
      reason: "matches the project verification/signoff tool family"
    - title: "OpenTitan clock/reset manager specifications"
      type: repository-documentation
      status: used
      reason: "primary open-source implementation guidance for gate/reset control invariants"
    - title: "OpenROAD CTS documentation"
      type: repository-documentation
      status: background
      reason: "independent primary CTS methodology cross-check"
    - title: "Intel metastability analysis documentation"
      type: vendor-manual
      status: background
      reason: "supports MTBF-input methodology only; device values are not transferred to ASAP7"
  gaps:
    - "HIPI P5 line-rate/sideband/recovered-clock implementation parameters unavailable"
    - "no selected PLL/CDR/DRAM-PHY/AON supervisor collateral"
    - "no project-calibrated ASAP7 metastability tau/T0"
    - "no Jasper CDC, Tempus, CTS, Modus or post-route report executed in this audit"
```

## 2. 冻结 GPGPU RTL 的时钟与复位事实

### 2.1 可复现 scan 结果

| Item | Result | Architecture implication |
|---|---:|---|
| `always @(posedge clock)` | 164 | 主体顺序逻辑使用本地 `clock`。 |
| `always @(posedge R0_clk)` | 16 | memory primitive read-port alias。 |
| `always @(posedge W0_clk)` | 38 | memory primitive write-port alias。 |
| total positive-edge blocks | 218 | 仅为 source lexical count，不等于 post-elaboration flop count。 |
| `.R0_clk(clock)` / `.W0_clk(clock)` | 51 / 51 | R0/W0 全部接各模块同一 `clock`；不形成额外 domain。 |
| negative-edge event controls | 0 | 当前 generated tree 未见 negedge sequential block。 |
| asynchronous-reset event controls | 0 | raw core reset 不能描述为 asynchronous register reset。 |
| files containing `if (reset)` | 122 | active-high reset 广泛存在，但需要 clock edge 才更新。 |
| candidate hand-coded clock-gating expressions | 0 | 不存在可声明的 core-internal RTL gate；综合自动 gating 也尚未执行。 |

顶层 `GPU` 只暴露 `clock` 和 active-high `reset`。因此系统集成合同是：

- `clk_gpgpu` 直接驱动 wrapper 的 ungated control leaf 与 frozen `GPU` 的 gated/ungated functional leaf；任何新增 ICG 位于 frozen instance 外。
- `rst_gpgpu_n` 是 project-owned active-low reset tree；wrapper 在 `clk_gpgpu` 有效时生成 active-high synchronous `GPU.reset`。
- 如果 core branch 已停止，系统先立即隔离 launch/raw interfaces，再重新打开 clock，并保持 `GPU.reset=1` 足够周期，最后同步释放。不得声称停钟时 raw core register 已被异步清零。
- R0/W0 不进入 top-level clock inventory，不创建额外 asynchronous clock group，不单独宣称 CTS root。

### 2.2 结构证据的限制

Source scan 不能证明 synthesis 是否复制 clock、CTS latency/skew、clock reconvergence、ICG insertion、scan replacement、OCC pulse quality 或 post-route min pulse width。上述结论只能在 elaborated/synthesized netlist、SDC、CTS report 和 STA report 中验证。

## 3. 冻结 clock-source model

### 3.1 当前 integration baseline

```text
package / testbench / integration environment
  |- clk_sys    500 MHz primary input -> management root
  |- clk_gpgpu  500 MHz primary input -> GPGPU root
  |- clk_mem    500 MHz primary input -> memory root
  |- clk_hipi   500 MHz primary input -> HIPI digital root
  |- ref_clk     25 MHz ancillary input -> clock-health reference/model island
  `- por_n                         -> asynchronous assertion source
```

本 revision 的 SDC 对四个功能输入分别 `create_clock -period 2.0`，并将四组声明为 asynchronous。`ref_clk` 单独 `create_clock -period 40.0`，仅约束 reference/monitor logic。RTL 不实现 `25 MHz x 20` 倍频器，不用 counter/edge logic 代替 PLL，也不把 `ref_clk` 与四个功能 root 声明为确定相位关系。

### 3.2 产品 clock macro 是 blocker

未来若集成 PLL/clock conditioner/mux：

1. 必须建立 macro model、input reference、output frequency/phase、lock/loss-of-lock、startup、jitter、duty cycle、SSC、bypass/test mode 与 power/reset contract。
2. PLL/mux output 用 generated clock 或工具认可的 macro clock model表达；同一节点不得同时被当作 unrelated primary clock 和 generated clock。
3. 任何同步关系收缩都是新 architecture revision；本 revision 的 protocol CDC 不因“共享 reference”而删除。
4. clock macro、package pin 与 test bypass 未关闭前，四 primary input profile 仍是唯一可综合/可仿真的 integration baseline。

## 4. Clock gating 与 wakeup 架构

### 4.1 Root 与 leaf 的边界

Baseline 不关闭四个 top-level root input，也不在普通 RTL 中做 `clock & enable`。允许在 root 后使用 characterized ICG 形成 synchronous generated leaf clock；每个 gate 必须有 local request/ack、test force-on、STA clock-gating check、CTS propagation、LEC 和 scan/OCC contract。

Server ASAP7 r28 NLDM probe 在 12 个 library file 中发现 `clock_gating_integrated_cell`；样例 `ICGx1_ASAP7_75t_L` 是 `latch_posedge_precontrol`，具有 `ENA`、`SE` 与 `GCLK`。这证明 library 存在候选 ICG，不证明已选择 cell、已插入 gate 或满足 500 MHz。具体 VT/drive、fanout、placement、test-enable polarity 与 timing arc 必须由 synthesis/physical reports 决定。

### 4.2 Domain-specific policy

| Root | 必须保持运行的 control leaf | 可 gate 的 leaf | Entry condition | Wake/reset rule |
|---|---|---|---|---|
| `clk_sys` | reset/clock-status、lifecycle、first-fault、minimum safe-status path | noncritical telemetry、inactive datapath/control extensions | no active transaction in gated leaf | root/control leaf 不 gate；不存在 AON power claim。 |
| `clk_gpgpu` | wrapper clock-control/reset adapter 的最小 ungated island，或由 `clk_sys` 控制且有可靠 ack 的等价结构 | frozen GPU + raw-side bulk logic 的 coarse functional branch | no launch；raw request/response、adapter、CDC FIFO、scoreboard、late-response quarantine 全部 quiescent | wake 后先开 clock、assert synchronous `GPU.reset`、恢复 FIFO epoch，再允许 launch。 |
| `clk_mem` | refresh/ECC/scrub/thermal/repair、fault/status 与 gate controller | 1024-bit fabric datapath、idle controller datapath | no outstanding；不在 refresh/repair/fault transition | refresh deadline 或 requester wake 先打开 data leaf；reset release 不可依赖 stopped leaf。 |
| `clk_hipi` | 当前 link state 所需的 training/replay/timer/sideband/clock-control path | bulk Packet/Flit/AXI datapath | no packet/ARQ/AXI context；link profile允许 | recovered clock disappearance 不能阻断 reset/isolation；retrain 前保持 bulk gate closed。 |

Gate enable 必须在其 source clock 语义下稳定。异步 management request 先经过 handshake，不得直接驱动 ICG enable。Gate status 要区分 `root_alive`、`control_leaf_running` 和 `bulk_leaf_enabled`；软件看到的 `clock_gated` 不得被误报为 clock failure。

## 5. Clock health、reset 与 fault containment

### 5.1 Monitor architecture

`ref_clk` domain 可实现 ancillary `clock_health_monitor_ref`：在 reference window 内采样四个 functional root 的 synchronized edge/toggle counter，并把 qualified status 通过 snapshot handshake 送到 `clk_sys`。该 island 不属于四个 functional data domain，但它本身是 CDC/RDC signoff 对象。

以下值保持 `TBD-blocking: OI-CLK-002`，不得自行补数字：

- reference tolerance 与 source accuracy；
- startup qualification window、measurement window 和 missing-pulse threshold；
- acceptable frequency/duty/jitter envelope 与 detection latency；
- root_alive 到 traffic enable 的 debounce/hysteresis；
- monitor counter overflow、reset、clock switching 与 test-mode behavior；
- status 在 `clk_sys` 丢失时的 retention/readout path。

`clk_sys` 不能在完全停止后自证失效；`ref_clk` 也不能在自身停止后自证失效。产品级诊断需要独立 AON oscillator/supervisor、retained fault storage 或 external PMIC/package evidence。Baseline 缺少这些对象，因此只允许声明 modeled clock-health qualification，不能声明 fail-operational/AON clock monitor。

### 5.2 Reset contract

- `por_n` 是唯一 external asynchronous POR input。Reset-cause aggregation 必须 glitch-free，POR/assertion 优先于 release。
- `rst_sys_n/rst_gpgpu_n/rst_mem_n/rst_hipi_n` 是 internal project reset trees，asynchronous assert、local synchronous release。Synchronizer 至少两级，但最终深度由 destination rate、library metastability data 和 system reliability target 决定。
- Release 只能发生在 destination root/control leaf stable、monitor qualified、test mode known、reset synchronizer得到足够 edge 后。Clock stopped 时不得等待该 leaf 内 FSM 自行解除 reset。
- 异步 reset cell 的 recovery/removal、min pulse width 和 assertion/release timing 必须按实际 Liberty/STA 检查；不能只在 CDC tool 中标记 safe。
- 每个 reset domain 有 generation/epoch。跨域 FIFO/mailbox 在双方确认同一 epoch、pointer/status convergence 且 stale response 被 quarantine 前不得重新接流量。
- `rst_sys_n` 丢失时 first-fault/reset-cause 的 guaranteed preservation 尚无 AON storage 支撑，保留 blocking open item，不写成已实现 RAS capability。

## 6. CDC/RDC implementation and signoff contract

### 6.1 Primitive selection

| Payload class | Allowed primitive | Prohibited shortcut |
|---|---|---|
| quasi-static single-bit level | destination-domain 2+ stage synchronizer；source combinational glitch 必须先消除 | 把 pulse 或 coherent bus 当 level 同步 |
| pulse/event | toggle synchronizer、pulse-stretch + acknowledge 或 req/ack mailbox | 只靠两级寄存器假定 pulse 不丢 |
| coherent status/counter | request-captured snapshot + acknowledge | 逐 bit synchronizer 或直接采样 free-running bus |
| command/response | bounded async FIFO 或 mailbox，含 sequence/epoch | 无 backpressure/timeout 的裸握手 |
| 1024-bit raw/AXI payload | protocol-aware dual-clock FIFO/bridge；AXI五channel可分别使用async FIFO，但必须保持各channel order/stability、ID、beat count、epoch并由destination owner FSM关联AW/W | 每bit同步；假定AW/W固定相对延迟；丢失owner/ID/order或用CDC skew误报W-before-AW |
| Gray pointer | registered Gray code + per-bit synchronizer + one-bit-transition assertion + bus skew/max-delay constraint | 只因编码为 Gray 就取消 physical constraint |
| asynchronous reset crossing | per-destination reset synchronizer、isolation、epoch convergence、RDC checks | 一个 reset net直接扇出所有 domain |

### 6.2 MTBF 与 physical implementation

“至少两级”只是结构下限，不是可靠性结论。每条 synchronizer chain 要记录 destination frequency、source toggle/event rate、available settling time、library cell、PVT、placement constraint 与 system FIT/MTBF allocation。当前 ASAP7 collateral 未建立经本项目校准的 metastability `tau/T0`，因此可做结构/时序优化，但不得发布定量 product MTBF。

Synchronizer chain 还必须：

- 使用明确 cell/RTL attribute 与 no-retime/no-duplication policy；
- 第一阶段不扇出到普通逻辑，后级 reconvergence 经工具检查；
- 物理上相邻放置并报告 inter-stage delay/slack；
- 对 handshake stability、no-drop/no-duplicate、eventual acknowledge、FIFO full/empty 和 reset convergence 写 assertion；
- 把 source/destination clock/reset、tool version、design revision 和 waiver metadata带入 hierarchical CDC collateral。

### 6.3 Waiver policy

每个 waiver 必须含 violation ID、source/destination、primitive、structural evidence、functional assumption、formal/assertion evidence、owner、creation/expiry revision、clock profile、reset profile 和 revalidation trigger。Wildcard waiver、仅凭 waveform、无 expiry 的 inherited waiver 或以同频为理由的 waiver 一律失败。

## 7. SDC、MMMC、CTS 与 test clock

### 7.1 Constraint model

- Current integration profile：四个 2.0 ns primary functional clocks + 一个 40 ns ancillary reference clock。
- ICG output 是 parent root 的 synchronous generated leaf，由 tool inference 或 reviewed `create_generated_clock` 建模；不得新建 unrelated primary clock。
- HIPI sideband/TX/RX recovered/forwarded clock、TCK、scan shift 与 OCC 分别建 mode；未知值保持 unresolved clock blocker。
- Pre-CTS 使用 ideal clock + reviewed source/network uncertainty；post-CTS/post-route 使用 propagated clocks 与 extracted parasitic。报告必须禁止把 pre-CTS ideal latency 当 signoff。
- Clock uncertainty 分解 source/reference jitter、macro/PHY jitter、duty distortion、residual CTS skew、OCV/model margin；没有证据时为 TBD，不用任意总数掩盖来源。
- `set_clock_groups -asynchronous` 后仍需保留 synchronizer datapath、Gray-bus skew/max-delay、reset recovery/removal、clock-gating check、min pulse width 与 I/O constraint evidence。

### 7.2 Server MMMC reality

| Corner | Role | Liberty | RC status |
|---|---|---|---|
| `ss_0p72v_100c` | setup worst candidate | ASAP7 r28 SS NLDM | typ03 scaled QRC reused |
| `tt_0p77v_25c` | typical/sanity/power baseline | ASAP7 r28 TT NLDM | typ03 scaled QRC reused |
| `ff_0p88v_m40c` | hold best candidate | ASAP7 r28 FF NLDM | typ03 scaled QRC reused |

这三个是当前 harness canonical timing corner；因为没有独立 SS/TT/FF QRC，不得声称 RC variation 已覆盖。ASAP7 predictive PDK 的报告只能作为 research/no-tapeout closure evidence。

### 7.3 Test-clock maturity

| Profile | Planned value | Current status | Promotion evidence |
|---|---:|---|---|
| `JTAG_TCK_S0` | 25 MHz nominal / 50 MHz planning ceiling | target-not-demonstrated | TAP implementation、TCK SDC/I/O、TDO output-enable、CDC gateway、STA/min-pulse、lifecycle/reset tests |
| `SCANPLAN_S0.shift_clock` | <=50 MHz planning ceiling | target-not-demonstrated | evidence-sized scan channels/chains、post-insertion lockup、shift power、routing、test-time、DFT DRC/ATPG report |
| OCC capture | corresponding 500 MHz functional source | architecture-only | OCC implementation、pulse count/width、mode exclusivity、clock-gating bypass、at-speed STA/test simulation |

Functional、reset/bring-up、clock-gated idle、TAP-local、`SYSDBG_ACCESS`、`INSTRUMENT_ACCESS`、scan shift、OCC capture、memory test、multidie test 与 HIPI sideband/PHY test mode 必须有 case analysis 和 mutually exclusive truth table。`LOCKED` 下 TAP 不得取得 `clk_sys` 总线 ownership；TAP reset 只复位 TAP-local state 和尚未提交的 CDC staging，不得中止已经由 `clk_sys` 接受的 transaction。任何 unconstrained endpoint、multiple-clock ambiguity、disabled-arc/false-path wildcard、unreviewed exception 或 clock-gating/min-pulse violation都阻断 closure。

## 8. HIPI 与 DRAM clock boundary

### 8.1 HIPI

`clk_hipi=500 MHz` 只属于 digital protocol/link logic。TX forwarded 与 RX recovered clock 由选定 P5 line-rate/modulation/edge convention/gearbox 推导，在 `OI-HIPI-004` 关闭前未知。RX clock 可能在 link-down、fault 或 retrain 期间停止，因此：

- reset assertion、bulk isolation、first-fault 和 retrain request 不得依赖 RX recovered clock继续跳变；
- CPIF/elastic FIFO 必须定义 reset、loss-of-lock、overflow/underflow、lane deskew 和 epoch flush；
- source/destination ppm、wander、SSC、CDR lock/de-lock、lane-to-lane skew、FIFO depth 和 detection latency保持 blocker；
- 不把课程示例的 250 MHz sideband、4 GHz DDR 或 lane rate写入 SDC/RTL。

### 8.2 DRAM/TSV

当前 `clk_mem=500 MHz` 驱动 logic-die controller 与 deterministic behavioral stack model，并把 timing 同时记录为 cycle/time。真实 3D DRAM data die、base die、TSV source-synchronous clock/strobe、training/deskew 和 inter-die timing属于 memory/package PHY blocker。Behavioral model 跟随 `clk_mem` 不证明 physical stack clock 等于 `clk_mem`，也不证明 500 MHz TSV/DRAM closure。

## 9. 问题关闭矩阵

| ID | Severity | Owner | Required evidence | Fail criterion |
|---|---|---|---|---|
| `OI-CLK-001` | blocking | clock_reset_owner | four-primary-input SDC、25 MHz reference/package input、future macro boundary/port inventory | ref_clk 被普通逻辑倍频或 primary/generated clock双重定义 |
| `OI-CLK-002` | blocking | clock_reset/RAS owner | monitor window/tolerance/fault latency、self-loss limitation、reset-cause retention/readout、loss tests | circular self-monitor或无 AON evidence仍承诺 clock-loss observability |
| `OI-CLK-003` | blocking before gating enable | low_power/PD/DFT owner | ICG selection、quiesce/wake FSM、generated clocks、LEC/STA/test force-on/OCC | raw `clock & enable`、stopped leaf release reset或 outstanding data丢失 |
| `OI-CLK-004` | blocking | CDC/RDC verification owner | chain/FIFO inventory、toggle rates、placement/slack、MTBF inputs、reset epoch、formal evidence、versioned waiver DB | fixed two-stage count被写成定量 MTBF，或 wildcard/no-owner/no-expiry waiver |
| `OI-CLK-005` | blocking | physical-design/DFT owner | SS/TT/FF mode/corner/view、typ03 caveat、CTS/exception/no-unconstrained、TAP/scan/OCC SDC/STA/ATPG | corner-specific RC或 implemented test-frequency claim无报告 |
| `OI-CLK-006` | blocking/product-physical | D2D/memory/package owner | OI-HIPI-004 clock profile、elastic/deskew/loss tests、base/data-die/TSV clocking和SI/PI | recovered clock消失时无法隔离/reset，或 behavioral clk_mem被当作 physical DRAM signoff |

## 10. Acceptance checklist

### Architecture/MAS

- exactly four top-level functional primary clock inputs and four internal functional reset trees；
- `ref_clk` 明确是 ancillary reference/monitor input，不是 fifth functional data domain；
- frozen GPU single-clock evidence、R0/W0 alias 和 synchronous reset adapter可追踪；
- root/control/bulk leaf ownership、gating entry/exit、clock-loss behavior均有状态机；
- every crossing含 clock/reset、payload、primitive、depth、epoch、MTBF input、assertion与waiver owner；
- HIPI recovered/forwarded 和 physical DRAM clock保持 profile-derived blocker。

### RTL/verification

- no combinational/manual clock gate；ICG wrapper only；test force-on verified；
- no multi-bit bitwise synchronizer、no pulse loss、no FIFO false-full/empty、no stale epoch response；
- reset assertion/deassertion覆盖clock running/stopped、FIFO nonempty、AXI W-before-AW/AW-only/W-active/B-stall/R-stall、partial write、HIPI retrain与GPGPU active launch；watchdog不得early-B或short-R；
- CDC/RDC static + functional assertion + metastability/reconvergence analysis + waiver audit全部运行；
- JTAG/scan/OCC mode exclusivity、TDO output-enable、TCK/scan CDC、TAP reset during uncommitted/accepted transaction 与 test-exit reset/reinitialization 有独立 test。

### Physical/signoff

- primary/generated/virtual clock ownership唯一，pre/post-CTS status不混淆；
- SS/TT/FF timing view 和 typ03 QRC reuse 明示；
- no unconstrained path/endpoints，exception count/hash/review可追踪；
- clock-gating、recovery/removal、min-pulse、transition、capacitance、skew/latency和hold均报告；
- CTS、power、IR/thermal、1024-bit congestion与 clock tree power 在 `CLKPLAN_F0_500` 下闭合后，才允许提升 maturity。

## 11. Caveats / unknowns

- 未获得 HIPI P5 完整实施参数，因此 sideband/PHY clocks、ppm/SSC/deskew/elastic depth仍未知。
- 未选择真实 PLL、clock conditioner、SERDES/CDR、DRAM PHY、package clocking 或 AON supervisor。
- ASAP7 Liberty 可支持结构/STA研究，但当前没有本项目可用的 calibrated metastability parameter 与 product clock macro。
- 本轮没有运行 Cadence Jasper CDC、Genus/Innovus/Tempus 或 post-route flow；服务器当前 `PATH` 未发现 Cadence Modus，因此 production-test flow 必须 fail closed 为 `DFT_ENGINE_UNAVAILABLE/MODUS_NOT_ON_PATH`，所有 insertion/ATPG/coverage/signoff 状态保持未证明。
