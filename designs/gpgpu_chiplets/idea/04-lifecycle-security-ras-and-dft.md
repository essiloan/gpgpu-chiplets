---
title: "启动、生命周期、安全、RAS 与 DFT"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 5
claude_code_load_id: CC-LOAD-05
claude_code_load_class: required-normative-detail
claude_code_previous: 03-memory-and-dram-architecture.md
claude_code_next: 05-clock-reset-power-and-physical-closure.md
---

# 启动、生命周期、安全、RAS 与 DFT

> **Claude Code load marker | CC-LOAD-05 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-04 | Memory/DRAM](03-memory-and-dram-architecture.md) · next: [CC-LOAD-06 | Clock/Reset/Physical](05-clock-reset-power-and-physical-closure.md)。读取动作：全文装载 boot/lifecycle/security/RAS/test responsibility；严格区分 architecture target、implemented、verified 与 standards compliance。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## Boot, lifecycle and security

### Boot ownership

本项目按单 logic die 和 baseline policy-model 边界收敛为一个本地 system controller：

- Logic die 内拥有 local system controller 和 debug/security policy block；baseline 没有 hardware root of trust，故不得称为 trusted block。
- Local controller 是`clk_sys` fixed-function hardware FSM/sequencer，无取指、program memory或firmware image；负责 reset sequencing、HIPI link-local sideband/profile bring-up、U0 management-service enable、software compatibility latch、DRAM controller init、Ventus release、fixed firewall gate、CSR event aggregation和recovery sequencing。
- 外部 host 经 HIPI 加载模型权重、配置运行队列、发送 Ventus host_req、读取结果。
- GPGPU 未释放前，`LINK_STATE`/training/fault 必须能经已选 P5 sideband profile 或 JTAG 观察；`BOOT_STATUS`、`RESET_CAUSE`、`DRAM_INIT_STATUS` 等软件 CSR 仅在 U0 allowlisted in-band management path 建立后经 HIPI 读取。不得假定任意 CSR 天然可通过 sideband 访问。

### Boot state machine

```text
RAW_POR
  -> local_power_good
  -> firewall_default_deny_active
  -> all_required_source_clocks_stable
  -> local_system_reset_released
  -> local_policy_model_start
  -> lifecycle_decode
  -> local_controller_ready
  -> debug_security_policy_ready
  -> ADDRMAP_V1_full_decode_and_default_deny_verified
  -> sideband_alive
  -> HIPI_link_profile_match
  -> D2D_data_training
  -> U0_allowlisted_management_service
  -> HIPI_identity_ABI_build_match
  -> DRAM_controller_init
  -> DRAM_data_ECC_valid_initialization_or_verified_preload
  -> Ventus_wrapper_and_core_release
  -> external_host_ready
  -> launch_doorbell_or_host_req_enabled
  -> operational
  -> degraded / recovery(fatal_latched)
```

该序列是transition condition，不是第二套software-visible boot-state编码。Software-visible activity state仍只有`RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY`；HIPI link state和security lifecycle分别编码。Unrecoverable条件以`RECOVERY.fatal_latched=1`保持data plane关闭并等待higher-level reset，不新增`S_ERR/FAIL_STOP`等会与activity state竞争的枚举。

### Lifecycle states

| State | Debug | DFT | Policy/model | Address firewall / data plane | 用途 |
|---|---|---|---|---|---|
| `TEST` | enabled | enabled | test policy model | restricted static test windows | testbench/DFT planning state。 |
| `DEV` | gated by modeled auth result | limited DFT | development policy model | default-deny then fixed apertures | lab development state。 |
| `LOCKED` | locked by default；safe status only | disabled except safe monitors | locked policy model | default-deny then explicitly allowed fixed apertures | Baseline mission-mode behavioral state。 |

Baseline 只编码 `TEST / DEV / LOCKED`。`RAW / PROD / RMA / SCRAP` 等产品生命周期状态不实现、不编码，也不进入 capability CSR；它们只能留在 out-of-scope productization contract。Baseline 使用 strap/fuse input model、sticky lifecycle state、auth-result injection、alert escalation 和 reset/controller 联动来验证 policy，不得把这些输入模型描述为 hardware-backed OTP/eFuse、credential verifier 或产品级 lifecycle implementation。只有真实 OTP/eFuse、RoT/credential logic 及其验证证据存在后，相关 capability/claim 才能从 modeled 升级为 implemented。

### Security rules

- 所有 GPGPU/DRAM address aperture reset 后默认关闭；只有 compatibility gate 和 modeled privileged-host policy 通过后才能打开固定窗口。
- `ADDRMAP_V1` base/limit/page owner是build-time常量，software不得重定位；full 64-bit decode必须先于32-bit subdecode，高位、prefix、page或页内offset不匹配不得alias。
- D2D management channel 上的 security/lifecycle message 不允许被 `TC_WR/TC_RD` bulk queues 阻塞。
- Debug unlock 必须与 lifecycle state、auth-result、audit log 和 rate limit model 绑定；data erase/RMA credential flow 属于产品化 deferred contract。
- Host model/image provisioning必须携带manifest version、build/profile identity、hash和auth-result status；controller只比较generated immutable policy/build constants与modeled auth result，不装载policy code。Baseline verification允许注入auth result，但不实现或宣称signature verification。
- Security alert 必须能关闭 data plane、记录 first-fault 并请求 interrupt/local reset；只有真实 secret storage 和 package reset owner 存在时才允许声明 secret wipe 或 full-package reset。
- Performance counters 和 trace buffer 也要做权限控制，避免泄露跨租户或安全域信息。

### System controller execution and command model

System controller只消费硬件事件并驱动固定sequencer outputs：

| Class | Inputs | Outputs / restrictions |
|---|---|---|
| Boot qualification | POR、四root clock-qualified、lifecycle decode、debug-policy ready | 保持firewall default-deny；按顺序释放`rst_sys_n`后启动HIPI management；不生成或切换functional root。 |
| Link/compatibility | sideband profile result、training/U0、identity/ABI/regmap/build compare | mismatch sticky；command/bulk gate关闭；只开放阶段允许的identity/status。 |
| Memory | DRAM init/valid/BIST result、refresh/RAS/thermal mailbox | 生成一次init/recovery request、等待matching sequence/status；不作为AXI data master，不走隐藏memory backdoor。 |
| Compute | wrapper ready、doorbell accept、completion/fault、drain/epoch status | release/launch gate、scoped-reset request、completion/fault mailbox ack；不能修改frozen core内部状态。 |
| Recovery | first-fault、watchdog、security alert、host recovery ACK | 阻断新工作 -> drain/quarantine -> scoped reset/reinit -> compatibility复核；若任一步失败，保持RECOVERY/fatal并请求higher-level reset。 |

Software-visible action不提供generic raw reset/clock/firewall write。Baseline只允许doorbell、completion ACK、authorized first-fault/RAS ACK、performance snapshot、icache invalidate和一个versioned recovery request；每项都带owner/state/sequence precondition。Doorbell由GPGPU command slave独占；system action由system CSR slave独占。可能切断AXI-Lite返回路径的HIPI retrain、GPGPU reset或DRAM reinitialize采用两阶段执行：accepted write先产生稳定B response，terminal B handshake后才允许sequencer进入pending action；reset期间保存action sequence/epoch，禁止duplicate execution。

First-fault clear只有在source condition已撤销、相关AXI/raw context已drain、epoch与launch sequence匹配、owner和modeled policy授权后才成功。`LOCKED`禁止JTAG写和debug unlock，但不能无条件禁止已兼容HIPI owner执行受限恢复，否则mission-mode fault将无法闭环。Clear/ACK拒绝返回`SLVERR`且不修改sticky state；read不会清除fault、completion、reset cause或audit。

### Threat model 与 fixed-function control resilience closure

安全章节必须把资产、信任边界、攻击动作和恢复责任对应起来，不能只列功能名。Baseline 使用 `protect -> detect -> recover` 结构，但不因此宣称已经实现真实 cryptographic secure boot、attestation 或 encrypted session。

| Asset / invariant | Trust boundary | 主要威胁 | Baseline control | Product-level deferred control |
|---|---|---|---|---|
| GPGPU launch integrity | external host/HIPI -> command adapter | descriptor tamper、replay、field overflow | versioned descriptor、range check、launch sequence、default-deny | authenticated session / anti-replay window |
| DRAM region integrity | HIPI/AXI/firewall -> `dram_stack_controller`/blackbox | unauthorized write、decode alias、partial load、layer/bank alias | static aperture、address bijection、reserved-hole fault、load checksum/status | memory integrity/encryption policy if required |
| Control and lifecycle | management/debug CSR | privilege escalation、debug backdoor、illegal transition | lifecycle-gated writes、sticky audit、one-way lock model | hardware RoT、OTP/eFuse/token verification |
| Generated policy/build manifest | build system与HIPI compatibility input -> comparator/controller | stale revision、unauthorized profile、corrupted manifest、mismatched build | elaborated immutable policy constants、version/build digest、modeled auth-result input、fail closed；controller不装载或执行firmware image | signed release manifest、independent authenticated loader或hardware RoT（若未来产品需求成立） |
| Generated RTL provenance | server source -> elaborated/generated projection | unversioned core drift、parameter override、manual generated-SV edit、unverified builder | source/tool/module/filelist digests、forbidden-manual-edit diff、profile/build ID CSR | signed release manifest / supply-chain attestation |
| Verification backdoor | testbench -> DRAM/GPGPU model | backdoor escaping into synthesizable/product ABI | synthesis boundary scan、test-only compile guard、negative host-access test | lifecycle-bound manufacturing test path |

```text
PROTECT: elaborated immutable policy + versioned model/build manifest + write authorization
DETECT:  manifest/profile/build/hash/auth-result mismatch + watchdog + first-fault log
RECOVER: keep data plane closed -> reject/reload external model image if authorized -> repeat compatibility checks -> explicit host acknowledgement
```

Baseline 只要求可验证的 immutable policy comparator/stub 和 fixed-function 状态机：允许 testbench 注入 `auth_ok/auth_fail`、version/profile/build/hash mismatch 和 recovery result，但不得生成 firmware loader/program memory，也不得把 stub 描述成真实 secure boot。真实 cryptographic engine、key ladder、attestation certificate、encrypted HIPI session 和 A/B NVM implementation 仍为产品化阶段事项。任何 security claim 都必须同时记录 implementation status 和 verification evidence。

## RAS and fault containment

### Error taxonomy

| 类别 | 示例 | 响应 |
|---|---|---|
| Correctable data error | implemented SRAM/DRAM-model correction event、D2D CRC retry success。 | counter + optional interrupt threshold；未实现 ECC 时只允许 fault-injection capability status。 |
| Uncorrectable data error | DRAM-model fatal、D2D retry exhausted、packet decode illegal。 | 对已接受且well-formed的AXI/HIPI requester，保持完整read beat count或在expected WLAST后返回单一`SLVERR`；冻结GPGPU requester使用wrapper first-fault、launch gate、drain/quarantine/core reset；page retirement仅在实现后启用。 |
| Request/service error | decoded target不支持shape、target disabled、firewall/lifecycle deny、init/ECC/DRAM failure。 | Known target返回`SLVERR`；address decode miss才返回`DECERR`；内部first-fault保留细分cause，external RESP不冒充诊断编码。 |
| Manager protocol error | illegal ID/reuse、VALID payload变化、early/missing/late WLAST、unexpected response/epoch。 | isolate bridge、冻结新allocation、capture first-fault并fail-stop/reset。不得在expected WLAST前合成B、截短R burst或把malformed transaction伪装成正常error completion。 |
| Security error | unauthorized aperture access、debug unlock failure、lifecycle illegal transition。 | alert escalation、audit、data-plane lockout 和 scoped reset；secret wipe 仅在真实 secret storage 存在后定义。 |
| Thermal/power error | hotspot、VR droop、PDN noise、external emergency condition。 | throttle、停止新allocation、protocol-quiescent leaf clock gate、workload drain/fail-stop与bounded-latency **containment request/event**；baseline没有PMIC/power-controller或独立power-cut path，不能称on-die emergency shutdown。只有选定HIPI sideband profile明确定义且latency evidence闭合时才允许附加状态映射。`clk_sys/ref_clk` total loss下不能假定软件CSR、JTAG gateway或高带宽data lane仍可用。 |
| Availability error | lane fail、training timeout、controller hang、watchdog。 | retrain、profile-supported degrade、reset domain、fail-stop；baseline不提供software-writable lane-repair map，physical repair能力保持blocker。 |

AXI没有协议层timeout。System watchdog属于项目RAS policy：只有当accepted transaction仍能满足五通道依赖、write的全部expected W已接收且read可返回`ARLEN+1` beats时，才可用`SLVERR`完成；否则必须隔离受影响接口、保留live ID/epoch上下文并进入coordinated reset。`BVALID`不能等待`BREADY`，`RVALID`不能等待`RREADY`；assert后payload在stall期间保持稳定。Baseline不生成`EXOKAY`。

### Fault containment boundaries

每个 boundary 都应定义 `detect -> report -> contain -> recover`：

- Frozen compute boundary：raw core 无 kill/halt/single-step/error-injection port；wrapper 只能阻断新 launch/request、使 active launch invalid，并请求 scoped reset。
- GPGPU subsystem boundary：在 project-owned adapter/fabric 排空或有界终止 context、epoch quarantine迟到响应后同步 reset core，保留local system controller；本版不声明DRAM retention，memory-controller reset会使transaction/allocation与data-valid authority失效，恢复前必须重新初始化或验证preload。
- D2D link boundary：retrain/degrade without corrupting memory state。
- Memory boundary：data/check sideband、ECC decode、partial-write RMW、valid initialization、scrub、refresh debt与可选repair-profile capability contract；只对已实现能力生成状态与恢复动作。
- Logic-die fabric/controller boundary：进入 global safe mode，阻断新请求并产生 host-visible fatal event。
- Security boundary：alert escalation、debug lock和modeled policy lockout；没有真实secret storage时不生成key-wipe或RMA capability。

Memory first-fault 的权威记录位于 `clk_mem` controller-local protected state，至少保存valid、epoch、severity、operation、requester/ID、DPA、syndrome/class与timestamp；随后通过有握手的snapshot/mailbox同步到`clk_sys`管理状态。32 MiB `diagnostic_buffer`只保存可丢弃trace、BIST scratch或导出副本，不能作为first-fault唯一authority。由于`clk_sys`不是AON，本项目不承诺total-clock-loss后的retention/readout。

### Required counters and logs

最低 counter/log：

- Per requester read/write bytes。
- Per project traffic-class queue occupancy、PAIF backpressure cycles；baseline Packet/Flit credit disabled，因此不生成 credit underflow/overflow counter，未来启用时随新 profile 增加。
- D2D CRC error、ARQ request/negotiation/replay/retrain、replay buffer high-water mark；baseline 不实现 ECC10/FEC，因此不得暴露 ECC correction capability/counter，除非新 profile 同时提供实现与验证证据。
- Selected-profile lane/link status、implemented error count与training fail reason；不得暴露runtime lane-repair mask，physical repair/degrade只有在P5/PHY/package profile实现后才生成只读capability/status。
- Memory row hit/miss、bank conflict、queue/return-buffer high-water、read/write/maintenance service、refresh debt/forced/overdue与QoS throttle。
- ECC corrected/uncorrected、invalid-read、RMW count/stall/UE abort、scrub progress/pass/deadline与first-fault snapshot status；不得暴露不存在的generic poison capability。
- Static address-firewall deny、reserved-hole access、window-boundary violation count。
- Thermal throttle cycles、containment request/ack/result events；actual power removal只在外部platform collateral存在后统计。
- Debug unlock attempts、lifecycle transitions、manifest/version/hash/auth-result status。

## DFT, debug and post-silicon readiness

### Evidence status and hierarchy

当前 `rtl/gpgpu` 与 `rtl/dram` 没有 TAP、scan、OCC、MBIST、IJTAG 或 IEEE 1838 implementation，Chiplet_Server 也没有可执行 `modus`。因此本节是 reviewed architecture contract，不是 inserted DFT。Harness `architecture-readiness` 只允许 `manufacturing_test_claim=prohibited` 与 `netlist_transform=none`；`production-test` 在 `MODUS_NOT_ON_PATH` 时必须 fail closed。完整实证、标准状态、旧下游缺陷和关闭计划见 [15-dft-jtag-test-architecture-audit-and-closure-plan.md](15-dft-jtag-test-architecture-audit-and-closure-plan.md)。

| Responsibility | Selected architecture | Claim boundary |
|---|---|---|
| Package/board | IEEE 1149.1-2013 published-baseline-style TAP、eligible digital I/O boundary cells、BSDL与board patterns。 | 2013 publication当前inactive-reserved且P1149.1修订中；无RTL/BSDL/pattern时不称compliant。 |
| Project system debug | Lifecycle-gated `SYSDBG_ACCESS` -> TCK/`clk_sys` request-response bridge -> allowlisted AXI4-Lite。 | 不是RISC-V DTM/DMI/Debug Module；无halt/resume/single-step/arbitrary system-bus access。 |
| Embedded instruments | 一个 `INSTRUMENT_ACCESS` gateway进入segmented project instrument network。 | 无合法ICL/PDL/retarget evidence时不称IEEE 1687 compliant。 |
| Logic manufacturing test | Dedicated compressed scan、per-domain OCC、ATPG、evidence-driven test points与power-aware pattern。 | Channel/chain/partition/compression/coverage全部由insertion evidence决定。 |
| Memory test | Per-instance memory inventory、local MBIST/diagnosis、optional modeled repair。 | Flop/CSR不泛化为MBIST；无compiler/fuse/spare时无product repair claim。 |
| Multi-die/package | Memory-supplier per-die access collateral、assembly-stage topology、serial/FPP、TSV test。 | Base/data dies为blackbox；无supplier/package evidence时只architecture/model claim。 |
| HIPI physical/link test | Selected P5/PHY profile定义的training、PRBS/loopback/electrical/lane test。 | Baseline不冻结PRBS10、remote loopback、lane repair或IEEE 1149.6 capability。 |

### Package TAP and instruction policy

逻辑 TAP interface为 `TCK/TMS/TDI/TDO` 与 physical-profile-selected optional `TRST_n`。`TDO` 必须有pad-level output enable，只在selected Shift-IR/Shift-DR状态驱动。`TMS` reset sequence始终有效；`TRST_n`若存在只异步复位TAP。不能在同一份inventory中同时把它写成optional和frozen fifth pad，pin count在package profile选择前保持unresolved。

| Instruction class | Baseline | Lifecycle / behavior |
|---|---|---|
| TAP-local safe | `BYPASS`, `IDCODE` | All lifecycle；unknown/unimplemented opcode选择safe BYPASS behavior。 |
| Boundary | `SAMPLE/PRELOAD`, `EXTEST` | TEST-only；只作用于BSDL列出的eligible static digital I/O。 |
| Optional boundary | `CLAMP`, `HIGHZ` | 只有pad safe value、cell与pattern evidence存在后生成，不作为baseline capability。 |
| Safe status | optional `SAFE_STATUS` | 最小non-sensitive RO snapshot；有valid/epoch/stale；单向mailbox，不产生AXI request。 |
| System debug | `SYSDBG_ACCESS` | TEST或explicit-authorized DEV；LOCKED denied。 |
| DFT instruments | `INSTRUMENT_ACCESS` | TEST-only；segment/instrument-specific policy。 |

`IR_WIDTH`、opcode map、IDCODE/manufacturer value、reset-selected instruction与BSDL attributes是 `OI-DFT-001` blocker，必须由licensed IEEE text、private-instruction count与package identity共同生成。原 `DBG_ACCESS` 名称废止，避免虚假RISC-V debug claim；原四个 `DFT_CTRL/MBIST_ACCESS/STACK_TEST_ACCESS/HIPI_TEST_ACCESS` 收敛为一个 instrument gateway，减少重复 opcode、CDC和policy。

| Access | TEST | DEV no auth | DEV authorized | LOCKED |
|---|---:|---:|---:|---:|
| TAP FSM/BYPASS/IDCODE | allow | allow | allow | allow |
| Boundary operations | allow | deny | deny | deny |
| SAFE_STATUS | if implemented | if implemented | if implemented | fixed minimal RO if implemented |
| SYSDBG read/write | policy allow | deny | fixed allowlist + state guards | deny |
| Instrument/destructive test | policy allow after quiesce | deny | deny | deny |

LOCKED 不授予 JTAG `ctrl_ingress_mux` ownership。Denied instruction必须无functional mutation、无hidden TDR、无bus request。不能以隐藏pin/opcode替代access control；lifecycle/auth只是modeled input，不构成product secure-debug claim。

### Debug CDC and reset semantics

`SYSDBG_ACCESS` 使用 TCK request TDR -> asynchronous request FIFO -> `clk_sys` policy/full-64-bit decode -> asynchronous response FIFO -> TCK response TDR，最多一个 accepted operation。Payload必须保存operation、64-bit PA、32-bit data、WSTRB、sequence、TAP epoch和policy class；在`clk_sys`重新执行lifecycle、auth、`ADDRMAP_V1`、register access与side-effect检查。与HIPI owner只在AW/W half transaction、R/B、pending side effect及response queue全部为空时切换。

- TAP reset只清instruction/shift/update staging和未提交TAP request；不释放GPGPU、不复位DRAM/HIPI、不清first-fault。
- 已被`clk_sys` accepted的transaction按system protocol完成或由system reset/epoch隔离；TAP reset不得凭空生成abort/fatal、提前response或回滚side effect。
- `clk_sys` reset改变gateway epoch并阻止新request；TAP通过busy/aborted/stale status收敛，不永久等待。
- JTAG timeout只能是debugger/reporting timeout，不能充当AXI protocol timeout。
- `clk_sys/ref_clk` total loss时仅TAP-local implemented register可保证TCK progress；SAFE_STATUS无independent retained producer时必须标stale/invalid。

### Instrument access network

`INSTRUMENT_ACCESS` 下的每个instrument记录 `id/version/owner/clock/reset/lifecycle/destructive/width/reset/access-path/procedure/status/evidence`。Segment reset-default-closed，network configuration update与instrument action分离，unknown ID/segment safe no-op。只有生成合法ICL/PDL、完成network DRC、procedure retarget和ECO digest diff后才可升级为IEEE 1687 claim；`ICL/PDL-like`不是collateral。Instrument不得映射为普通用户CSR或绕过address/security policy。

### Logic-die scan、ATPG、clock/reset and power

删除固定6 partitions、8 external channels、16 chains/partition、16:1 compression和99%/90% coverage。它们没有post-synthesis cell inventory、ATE、pin、test-time、power、floorplan、route或Modus evidence，继续保留会让agent把false precision投影到RTL和package。

Final partition/channel/chain/compression由同一 sizing report根据 clock/reset/power domain、physical region、hierarchical wrapper、memory/analog/PHY blackbox、shift/capture power、tester channel/memory/frequency与test-time生成。Report至少给出scan-cell eligibility、non-scan reason、chain min/mean/max、external channels、compression/X mask、cycles/pattern/tester time、power和route/hold impact。

- Test mode使用safe one-hot/encoded arbiter，至少分开 `MISSION/JTAG_BOUNDARY/SCAN_SHIFT/SCAN_CAPTURE/MEMORY_TEST/STACK_INTERCONNECT_TEST/HIPI_PHY_LINK_TEST`；illegal combination fail closed。
- `test_mode`在POR/test lifecycle window采样锁存，不得作为async combinational mux select或software-writable bit。
- 每个500 MHz root有独立OCC/control；at-speed capture使用对应functional source。四root默认异步，跨域path不作为同步transition-ATPG path。
- Chain优先同clock/reset/power domain；跨域需characterized lockup与edge/hold evidence。Project-owned ICG使用characterized test bypass；POR safety不得被bypass。
- `SCANPLAN_S0.shift<=50 MHz`只是planning ceiling；真实max由inserted chain、pad、shift power、route、ATE与STA限制。
- Fault model至少分别报告stuck-at与transition，禁止无denominator的聚合百分比。Threshold只有在首个真实ATPG baseline、quality/yield和cost owner存在后冻结。
- X-bounding/masking必须报告被mask faults；test point insertion由coverage收益与timing/area/power/LEC evidence批准。
- Scan shift/capture分别关闭power/IR/thermal；没有named ATPG toggle limits与Voltus/physical evidence时不称power-safe。
- LBIST baseline为deferred/not-selected；没有in-field safety需求、PRPG/MISR/X/power/aliasing evidence时不生成capability。

Frozen GPGPU是soft generated RTL：保持SV hash且禁止手改，但必须先在synthesized netlist评估flat/hierarchical scan replacement、wrapper与memory mapping。若选择IEEE 1500 profile，需真实wrapper/CTL/retarget evidence。只有工具/IP限制且accepted waiver存在的instance才从denominator排除；“frozen”本身不是exclusion reason。

### Memory BIST、repair and destructive-state policy

| Object class | Test policy |
|---|---|
| Flop bank/small queue/ordinary CSR | Logic scan/ATPG；不因为名称含FIFO/register就MBIST。 |
| Inferred SRAM/register file | 按synthesis mapping分类为macro MBIST或logic scan。 |
| Compiled memory macro | Compiler model、per-instance MBIST、diagnosis与optional repair collateral。 |
| Frozen GPGPU arrays | 不改源RTL；按netlist mapping选择scan/MBIST/wrapper/waiver。 |
| DRAM behavioral storage | 64-bank model BIST/fault injection；不进入logic ATPG或product memory claim。 |
| Base/data-die memory | Supplier-owned production test/repair collateral；当前缺失。 |

Memory inventory必须记录instance、class、depth/width/ports、clock/reset、ECC、compiler/model、test method、destructive、repair、status/evidence。March C-、checkerboard、walking与address uniqueness是candidate，不是对所有memory通用的冻结algorithm；multi-port register file需独立port-conflict fault model。

Destructive MBIST隔离functional port，输出instance/algorithm/sequence、pass/fail、first-fail address/data/syndrome、multiple/overflow和valid。完成或中止后相关cache/register file/queue/DRAM content与ownership一律invalid，必须重新初始化，不能直接继续mission workload。

BIRA/BISR只有真实spare architecture、delivery storage、apply timing、exhaustion与post-repair test存在时才是capability。Run-manifest非零repair seed只验证behavioral flow；default repair-disabled，不增加physical capacity/yield claim。Repair map不得成为software/JTAG writable runtime setting。

### Multi-die, TSV and package test

Physical stack仍是logic die、base/interface die和四个data dies，但test access topology必须由memory supplier/package collateral定义，不能从物理层次直接推导固定serial chain。Current base/data dies是blackbox，故per-die wrapper、serial access和FPP只是required supplier interface，不是logic-die已实现功能。

- Present且reachable die的wrapper bypass可以缩短path；missing/unbonded die没有逻辑可执行自身bypass。Partial assembly需interposer/base/other present die提供明确through route与可达test port。
- 每个assembly stage生成topology ID、present bitmap、reachable graph、wrapper/instrument inventory与pattern digest。
- FPP width/direction/lane/clock/framing由test-time、microbump、routing、power、tester和supplier evidence决定；当前不冻结16-bit或自定义prefix/framing。
- Pre-stack、partial-stack、full-stack pre-package、post-package与board-level分别记录access、coverage、retarget/result；KGD只在真实die test/yield evidence后声明。
- TSV test覆盖payload、mask、check、command/control/status/clock/reset，不以“8 x 128-bit walking”代替全部nets；open/short/coupling/lane-map/loopback和physical-speed claim分开。
- 无physical spare/remap时不提供one-spare-per-slice、lane repair或runtime repair capability。

IEEE 1838-2019是die-centric active standard；只有每个相关die、serial/FPP access、descriptions/procedures、stack integration和patterns完整时才能称compliant。Package 1149.1 BSR只覆盖BSDL eligible static digital I/O；power/ground/analog及HIPI high-speed differential/AC lane明确excluded，后者需selected IEEE 1149.6或PHY-native test profile。

### HIPI test hooks

Baseline只保留digital verification hook：training state、CRC9/pointer-window ARQ injection与endpoint self-check。PRBS polynomial/order/seed、near/far loopback、lane/electrical status、repair/degrade均由selected P5/PHY/package profile定义；旧PRBS10、remote loopback和lane repair projection废止。Protocol/remote loopback默认disabled/unadvertised，只有不会重复AXI side effect、不会绕过PAIF、满足TEST-only quiesce/epoch/retrain时才可建立新profile。

### Test entry, exit and functional isolation

Destructive test arm必须同时满足TEST lifecycle/test strap、launch/host/data plane disabled、AXI/raw/CDC/side-effect drained、DRAM refresh/test ownership明确、functional outputs clamped、test clock/reset qualified及profile/topology/build sequence匹配。Guard failure保持原mode并置deny/fault。

退出顺序固定为：停止engine -> immutable result snapshot -> clear scan/test/segment override -> assert affected functional reset -> invalidate affected state/data/ownership -> restore clock/reset mux -> rerun DRAM valid init/HIPI training -> increment epoch -> rerun compatibility -> 通过正常`INITIALIZING`进入`OPERATIONAL`。禁止TEST直接跳到OPERATIONAL或保留debug owner/test enable。

### Bring-up access matrix

| 故障场景 | JTAG/IJTAG | Sideband management | Host MMIO | Data plane | 需要的早期可见寄存器 |
|---|---|---|---|---|---|
| GPGPU subsystem 不工作 | TAP-local可用；SYSDBG仅TEST/auth DEV且`clk_sys`活着 | 可用 | 可能可用 | 不可依赖 | `BOOT_STATUS`, `RESET_CAUSE`, `CHIPLET_ID` |
| D2D data lane training fail | 可用 | 仅已选 link-local status/event | 不可用，因为 AXI Packet path 未建立 | 不可用 | `LINK_STATE`, `LANE_STATUS`, `TRAIN_FAIL_CODE` |
| Memory init fail | 可用 | link-local status/event 可用 | U0 allowlisted management aperture 可用 | bulk 不可用 | `MEM_INIT_STATUS`, `ECC_STATUS`, `TEMP_STATUS` |
| System bus hang | 可用 | 可用 | 可能 hang | 可能 hang | `WATCHDOG_STATUS`, `FABRIC_PROGRESS_LOG` |
| Security lockout | `BYPASS/IDCODE`；可选最小SAFE_STATUS | security-only | limited | policy dependent | policy-approved `LC_STATE`, `DEBUG_POLICY`, `ALERT_CAUSE` snapshot |

### Debug observability

至少实现：

- Cross-trigger与trace windows是optional post-silicon profile，不是baseline implemented capability；只有storage、trigger、clock/reset、security/readout和PPA evidence存在后才生成capability。
- Performance monitor：per requester、per project traffic class、per DRAM layer/bank/slice。
- Error injection：HIPI CRC/TYPE error 与标准 ARQ pointer/window replay、modeled memory ECC/error response、system progress-watchdog expiry、address-firewall fault、thermal throttle、link retrain；不得把 AXI 描述为带protocol timeout，也不得把 memory ECC 与 disabled HIPI ECC10/FEC 混为同一 capability。
- Non-intrusive status：link state、boot state、adapter/FIFO occupancy、temperature 和 voltage guardband。

Bootability 和 debug visibility 是架构功能。至少两条故障相关性低的路径是目标，但只有TAP-local register独立于functional data lane；SYSDBG需要`clk_sys`，IJTAG claim需要ICL/PDL/network evidence。第二条可为selected profile定义的link-local sideband status，或U0后allowlisted host MMIO。不能把依赖同一失败data-lane/PAIF的host MMIO误算为training-fail场景独立路径。

### DFT hierarchy 与 compliance claim 边界

完整架构需要把 embedded-core test、logic-die DFT、3D inter-die test 和 package/board access 分开。不能用“支持 JTAG/3D test-like”笼统替代所有 testability 责任。

| 层级 | 本项目对象 | 所需 contract | 当前 claim |
|---|---|---|---|
| Embedded core | frozen GPGPU、HIPI buffers、project memories | netlist eligibility、optional IEEE 1500 wrapper/CTL、clock/reset/test-enable、memory mapping、per-instance waiver | architecture target；frozen source不自动排除internal scan |
| Logic die | evidence-sized scan/compression、per-domain OCC、MBIST、test mode/clock/reset | post-synth inventory、DFT DRC、ATPG denominator/coverage、power/STA/physical reports | planning until Modus insertion/pattern evidence exists |
| Instrument network | scan/OCC/MBIST/stack/HIPI implemented instruments | inventory、segment/default、access policy、procedure、optional ICL/PDL/retarget | project network；no IEEE 1687 claim yet |
| 3D stack/inter-die | logic/base/4 data-die supplier wrappers、serial/FPP、TSV nets | per-stage topology/reachability、present-die bypass、supplier collateral、continuity/short/coupling/BIST | IEEE 1838 architecture target；no compliance/KGD claim |
| Package/board | package TAP、eligible boundary cells、dedicated scan interface | instruction/access、real BSDL、safe-value/pin mapping、package connectivity patterns | no IEEE 1149.1/1149.6 claim until implementation/collateral/pattern evidence |

`dfx_test_access.md`、`jtag_tap_and_debug_access.md`、`dft_scan_atpg_mbist_plan.yaml`、`multidie_test_access_and_tsv_bist.md` 与 `test_access_port_inventory.yaml` 必须共同给出 mode entry/exit、TAP instruction/lifecycle/reset、SAFE_STATUS/SYSDBG/instrument network、clock/reset/OCC、evidence-driven scan sizing、memory inventory/repair、assembly topology、HIPI/TSV/profile boundary、security、power/ATE和expected collateral。若claim IEEE 1149.1/1500/1687/1838，必须提供实际BSDL/CTL/ICL/PDL/provider描述而非`*-like`文本，并有insertion、pattern、retarget、verification evidence；端口、状态机、SVG或architecture-readiness PASS均不构成production DFT支持。
