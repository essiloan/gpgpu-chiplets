---
title: "DFT/JTAG 测试架构专项审核与关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-15
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 16
claude_code_load_id: CC-LOAD-16
claude_code_load_class: required-informative-audit
claude_code_previous: 14-address-map-and-system-control-audit-and-closure-plan.md
claude_code_next: 16-full-system-integration-consistency-audit-and-closure-plan.md
---

# DFT/JTAG 测试架构专项审核与关闭计划

> **Claude Code load marker | CC-LOAD-16 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-15 | Address/System-Control Audit](14-address-map-and-system-control-audit-and-closure-plan.md) · next: [CC-LOAD-17 | Parameter/RTL Consistency Audit](16-full-system-integration-consistency-audit-and-closure-plan.md)。读取动作：与 [CC-LOAD-05 | Lifecycle/DFT normative contract](04-lifecycle-security-ras-and-dft.md)联合读取；target、tool plan、implemented instrument、coverage 与 compliance 不得合并表述。

> 本文记录 2026-07-15 对 `designs/gpgpu_chiplets/idea` 中 DFT、JTAG、embedded-core test、scan/OCC/ATPG、memory test、instrument access、3D stack test、package boundary scan、安全生命周期和 test sign-off 的专项审核。规范结论已同步回主文档、领域规范、SYS requirements、JSON 与 SVG；本文保留证据、纠错理由、下游失效项和关闭方法。本文不能替代 IEEE 标准原文、DFT insertion report、ATPG report、BSDL/ICL/PDL/CTL collateral 或 ATE/silicon 结果。

## 1. 审核结论

本轮冻结以下结论：

1. 当前 `rtl/gpgpu` 与 `rtl/dram` 没有 TAP、boundary-scan、scan、OCC、MBIST、IJTAG 或 IEEE 1838 implementation；所有 production-test capability 仍为 **not implemented**。
2. 当前 Chiplet_Server 没有可执行 `modus`。Harness 的 `architecture-readiness` profile 只能做 intent/reachability audit，必须输出 `manufacturing_test_claim=prohibited`、`netlist_transform=none`；`production-test` 必须以 `DFT_ENGINE_UNAVAILABLE/MODUS_NOT_ON_PATH` fail closed。
3. 保留 `JTAG_TCK_S0={25 MHz nominal, 50 MHz planning ceiling}` 与 `SCANPLAN_S0.shift<=50 MHz`，但它们只是 selected planning profiles，不是器件能力、IEEE 要求或已闭合时序；真实 max 由 pad、TDO、min-pulse、test power、chain、ATE 与 post-route evidence 限定。
4. 删除没有 netlist/tester/package evidence 的 active configuration：固定 6 scan partitions、8 external channels、16 chains/partition、16:1 compression、stuck-at 99%、transition 90%、16-bit FPP、26 个 test pins、每 slice 一条 spare path、PRBS10、lane repair 和固定 stack serial chain。
5. 冻结 GPGPU **source RTL** 不等于永久排除 GPGPU internal scan。优先评估 hierarchical/netlist-level DFT，在不改动生成 SV 的前提下插入 scan/wrapper；只有工具无法处理、IP collateral/licensing 不允许或正式 waiver 被接受的对象才进入 exclusion denominator。
6. Package TAP、system debug、instrument access、logic scan、memory test、3D stack test 与 HIPI PHY/link test 是六个不同责任域。它们可以共享 TCK 或 policy，但不得共享模糊 claim。
7. `LOCKED` 不授予 JTAG AXI4-Lite ingress ownership。TAP-local `BYPASS/IDCODE` 保持可用；可选 `SAFE_STATUS` 只能读取最小、非敏感、带 valid/epoch/stale 标记的单向 snapshot，不能通过 AXI gateway 变成隐式 backdoor。
8. 原 `DBG_ACCESS` 改称 `SYSDBG_ACCESS`，明确它是 project system-control debug，不是 RISC-V JTAG DTM/DMI/Debug Module，不支持 hart halt/resume/single-step、abstract command或 hart register access；它只访问项目 allowlisted system CSR/control。
9. 原 `DFT_CTRL/MBIST_ACCESS/STACK_TEST_ACCESS/HIPI_TEST_ACCESS` 四个私有 instruction 收敛为一个 `INSTRUMENT_ACCESS` gateway。具体 instrument、segment、procedure 与权限由生成的 inventory/access description 管理，减少 opcode、CDC 与 policy 重复。
10. IEEE 1838 bypass 只能缩短**已存在且可达 die wrapper**的路径；物理缺失 die 不能执行自身 bypass。Partial-stack access 必须由 assembly-stage 可达端口、through path 与 topology collateral 证明。
11. IEEE 1149.1 boundary scan 只覆盖 BSDL 中列出的 eligible static digital package I/O。HIPI high-speed differential/AC-coupled lane 不自动属于 EXTEST coverage；需选定 IEEE 1149.6 profile 或 PHY-native loopback/PRBS/electrical test，当前均为 blocker。
12. 非综合 DRAM storage arrays、base/data-die physical behavior、TSV/package 与 HIPI analog PHY 不能进入 logic ATPG denominator；只能通过 supplier collateral、behavioral fault model、interface wrapper test 或独立 physical test 关闭。

## 2. 证据边界

### 2.1 项目实证

| Evidence | Observed fact | Architecture consequence |
|---|---|---|
| `rtl/gpgpu/top/GPU.sv:82-128` | 顶层只有一个 `clock`、active-high synchronous `reset`、host 与 raw A/D memory ports；无 test/debug port。 | GPGPU DFT 尚未实现；wrapper/netlist insertion 不得被描述为现有 core feature。 |
| `rtl/gpgpu` 全树 signal scan | 没有 `TCK/TMS/TDI/TDO/TRST`、`test_mode`、`scan_enable`、`scan_clk`、MBIST、OCC 或 TAP use path。 | `jtag_reachability=false`、`scan_reachability=false`，直到 project top 与 inserted netlist 产生证据。 |
| `rtl/dram/DRAM_AXI_VIP.sv` | 当前是旧 AXI behavioral VIP，没有 memory compiler、repair fuse/NVM、per-die wrapper 或 physical TSV implementation。 | 只能做 model-level BIST/fault injection；不能声称 production DRAM test/repair。 |
| `.claude/skills/bb-audit-dft-readiness` | Research profile 明确只 audit；production profile 在 Modus 缺失时 fail closed。 | Architecture maturity 和 manufacturing maturity 必须分栏，不可把 audit PASS 提升为 DFT PASS。 |
| `command -v modus` | 无输出。 | `engine_status=MODUS_NOT_ON_PATH`；scan-chain、coverage、DFT DRC 与 pattern 数值必须保持 unknown。 |
| 旧 `arch_spec`/MAS | 固定 8-bit scan、16-bit FPP、PRBS10、lane repair、自定义 FPP framing、32-cycle JTAG drain timeout 等。 | 全部属于 stale/non-authoritative downstream projection，必须从本 revision 重新生成。 |

### 2.2 外部权威资料

| Source | Status / scope used here | Use boundary |
|---|---|---|
| [IEEE 1149.1-2013](https://standards.ieee.org/ieee/1149.1/4484/) 与 [P1149.1](https://standards.ieee.org/ieee/1149.1/10977/) | 2013 publication 当前为 inactive-reserved；P1149.1 是 active revision PAR。 | 项目以 2013 text 作为当前 published baseline，但 compliance revision 必须在获得正式文本后锁定；不能把 active PAR 当发布标准。 |
| [IEEE 1500-2022](https://standards.ieee.org/ieee/1500/7704/) | Active embedded-core test standard；定义硬件架构并利用 CTL。 | 用于评估 GPGPU hierarchical core wrapper/pattern reuse；未生成 wrapper/CTL 前不宣称 compliance。 |
| [IEEE 1687-2014 / P1687](https://standards.ieee.org/ieee/1687/10896/) | 2014 publication 是现行可参考 baseline，revision PAR active；scope 是 embedded instrument access、network description 与 procedures。 | 当前只称 project instrument network；ICL/PDL retargeting 和 conformance 未完成前不称 IJTAG compliant。 |
| [IEEE 1838-2019](https://standards.ieee.org/standard/1838-2019.html) | Active die-centric 3D stack test-access standard；覆盖 pre-stack、partial/full post-stack、pre/post-package 与 board-level。 | 用于 per-die access architecture；memory supplier/package collateral 缺失时保持 architecture-only。P1838a 仍是 proposed amendment。 |
| [P1149.6 / 1149.6-2015](https://standards.ieee.org/ieee/1149.6/11790/) | 2015 publication 正在被 active PAR 修订；scope 是 differential/AC-coupled advanced digital network boundary scan。 | HIPI lane 是否采用 1149.6 必须由 physical profile 决定，当前不能由普通 1149.1 BSR 代替。 |
| [RISC-V Debug Specification v1.0, JTAG DTM](https://docs.riscv.org/reference/debug/v1.0/dtm.html) | JTAG DTM 是可选 transport，并有明确 advertisement、IR/register 与 DMI/DM requirements。 | 当前 Ventus integration 无 DM/DTM/run-control evidence，因此明确禁止 RISC-V Debug compliance claim。 |
| [Cadence Modus DFT](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/test-automation/modus-test.html) | Vendor officially lists scan、compression、OCC、JTAG、IEEE 1500/1687、MBIST/LBIST 与 low-power ATPG capability。 | 证明工具产品能力，不证明本服务器安装、license、project insertion 或 coverage。 |
| [Cadence Modus datasheet](https://login.cadence.com/content/dam/cadence-www/global/en_US/documents/tools/digital-design-signoff/modus-test-solution-ds.pdf) | Lists 2.5D/3D wrapper、serial/parallel access、1149.1/1149.6、1500、1687 and test-mode SDC support。 | 用于规划 artifact/check，不采用 marketing performance number 作为 project KPI。 |
| [Siemens hierarchical DFT](https://blogs.sw.siemens.com/tessent/2019/09/24/employing-a-hierarchical-methodology-for-soc-testing/) 与 [3D DFT](https://blogs.sw.siemens.com/tessent/2022/08/22/efficient-and-effective-dft-for-3d-stacked-die/) | Vendor engineering references for wrapper isolation、pattern retargeting、IJTAG orchestration and 3D hierarchy。 | 作为 cross-vendor methodology reference，不构成本项目 Tessent tool selection。 |
| [NIST IR 8517](https://csrc.nist.gov/pubs/ir/8517/final) 与 [MITRE CWE-1191](https://cwe.mitre.org/data/definitions/1191.html) | Debug/test access-control failure is an explicit hardware security weakness. | 支持 reset-default-deny、lifecycle authorization、negative/fuzz testing 与 no-security-by-obscurity policy。 |
| [OpenTitan RV_DM](https://opentitan.org/book/hw/ip/rv_dm/) | Public company/community implementation demonstrates explicit JTAG, lifecycle enable, reset and verification boundaries. | 仅作 implementation example；本 baseline 没有 OpenTitan RoT、OTP、RISC-V DM 或其安全 claim。 |

所有外部网页检索日期为 `2026-07-15`。IEEE 详细 opcode、state timing、BSDL/ICL/PDL/CTL normative syntax 必须以项目依法取得的标准正文为准，不能由网页摘要或本文重建。

## 3. 主要问题与处理

| Finding ID | Severity | Previous planning problem | Corrective action |
|---|---|---|---|
| `DFT-AUD-001` | critical | 把 JTAG pins、TAP architecture 与 production DFT readiness 混合。 | 建立 `architecture / RTL / inserted-netlist / pattern / ATE-silicon` 五级 maturity；每项 claim 独立。 |
| `DFT-AUD-002` | critical | LOCKED JTAG 仍可经 AXI-Lite gateway 读取 safe CSR，扩大总线 attack surface。 | LOCKED 不授予 ingress owner；可选 safe status 改为单向、最小化 TAP-local snapshot。 |
| `DFT-AUD-003` | high | `DBG_ACCESS` 名称可能被解释为 RISC-V hart debug。 | 改为 `SYSDBG_ACCESS`；明确 no DTM/DMI/DM/halt/resume/single-step/abstract-command/hart-register access。 |
| `DFT-AUD-004` | high | 四个私有 DFT instruction 重复实现 opcode、policy 和 CDC。 | 收敛为一个 `INSTRUMENT_ACCESS` gateway；instrument network 内部做 segment/procedure authorization。 |
| `DFT-AUD-005` | critical | 固定 scan partition/channel/chain/compression/coverage 数值没有 netlist、ATE、power 或 route evidence。 | 删除 active values；由 deterministic sizing inputs 生成并在 Modus report 中冻结。 |
| `DFT-AUD-006` | high | Frozen GPGPU 被直接当 blackbox，internal faults 预先从 denominator 排除。 | 先做 soft-core hierarchical/netlist insertion feasibility；只有 accepted waiver 才排除。 |
| `DFT-AUD-007` | high | 普通 CSR、所有 FIFO/queue 被泛化为 MBIST target。 | Memory inventory 按 macro/inferred array/flop bank 分类；flop logic 进入 scan，真实 memory 才进入 MBIST。 |
| `DFT-AUD-008` | critical | DRAM behavioral BIST 被写得接近 product DRAM manufacturing test。 | 分离 model regression、logic-die controller test、supplier memory-die test；物理 claim 必须由 supplier/package evidence。 |
| `DFT-AUD-009` | critical | 固定 16-bit FPP、自定义 framing 与固定串行 chain 被当 IEEE 1838-like baseline。 | 删除 width/protocol/order；要求 provider/topology/FPP sizing collateral。 |
| `DFT-AUD-010` | critical | “missing die 可 bypass”在物理上不成立。 | Bypass 只适用于 present reachable wrapper；partial assembly 需要独立 access topology。 |
| `DFT-AUD-011` | high | HIPI PRBS10、remote loopback、lane repair 被无证据列入 baseline test capability。 | 只保留 profile-defined hooks；具体 polynomial/loopback/repair 全部由 HIPI/PHY profile capability gate。 |
| `DFT-AUD-012` | high | TAP reset 被允许直接触发 system transaction abort/fatal。 | TAP reset只复位 TAP/未提交 shift state；已被 `clk_sys` 接受的 request 必须按 system protocol完成或由 system reset/epoch处理。 |
| `DFT-AUD-013` | high | 1149.1 BSR 被暗示覆盖所有 package/board nets。 | 只覆盖 BSDL eligible digital cells；power/ground/analog/high-speed差分/AC nets 明确 excluded or separately tested。 |
| `DFT-AUD-014` | high | Test mode entry、functional quiescence、memory destruction与 re-entry 没有完整 contract。 | 新增 one-hot mode arbiter、entry guards、reset/clock truth table、post-test zeroize/reinit 与 audit。 |
| `DFT-AUD-015` | medium | LBIST、repair 与 test-point insertion 没有明确 selected/deferred status。 | Baseline defer LBIST、logic repair 与 product memory repair；test points evidence-driven and approval-gated。 |
| `DFT-AUD-016` | critical | 旧 arch_spec/MAS 将 target-not-demonstrated 配置标为 authoritative/complete。 | 全量标记 stale/non-authoritative；禁止 patch-forward，须从本 revision regenerate/diff。 |

## 4. 目标分层与成熟度

### 4.1 Test responsibility layers

| Layer | Owner | Required function | Current maturity |
|---|---|---|---|
| Package/board | package + dft owner | TAP、eligible I/O BSR、BSDL、board interconnect patterns。 | architecture-selected / RTL absent |
| System debug | control-security owner | Authorized project status/control through `SYSDBG_ACCESS`。 | architecture-selected / RTL absent |
| Embedded instruments | dft owner + instrument owners | One gateway、segmented network、inventory、procedures、status。 | architecture-selected / ICL/PDL absent |
| Logic-die manufacturing test | dft + synthesis + physical owners | scan replacement/stitching、compression、OCC、ATPG、test points、power-aware patterns。 | planning / Modus unavailable |
| Embedded memories | memory/compiler owners | per-instance MBIST、diagnosis、optional repair delivery。 | inventory absent / model hooks only |
| Multi-die stack | memory supplier + package + dft owners | per-die wrapper/access、pre/partial/post-stack test、interconnect test。 | architecture-only / supplier collateral absent |
| HIPI physical/link | d2d + PHY + package owners | profile-defined PRBS/loopback/training/electrical/lane diagnosis。 | profile blockers open |

### 4.2 Claim state machine

每个 capability 分别使用以下 maturity，不允许以整颗芯片的单一 `DFT=PASS` 覆盖：

```text
planned
  -> architecture-reviewed
  -> rtl-reachable
  -> inserted-and-drc-clean
  -> pattern-generated-and-qualified
  -> tester-correlated
  -> silicon-demonstrated
```

- `architecture-readiness` 最多到 `architecture-reviewed`，且不变更 logic netlist。
- `rtl-reachable` 需要真实 project top ports、mode controller、TAP/instrument RTL 与 elaboration evidence。
- `inserted-and-drc-clean` 需要 immutable child netlist、parent logic-candidate ID、DFT tool/version/license、insertion/chain/clock/reset/DRC report。
- `pattern-generated-and-qualified` 按 fault model 分别需要 pattern、coverage denominator、untestable/aborted/possibly-detected 分类、simulation 与 power evidence。
- `tester-correlated` 和 `silicon-demonstrated` 不在当前 no-tapeout baseline claim 内。

## 5. Package JTAG/TAP contract

### 5.1 Logical interface

Project top 的逻辑 TAP interface 为：

| Signal | Direction | Requirement |
|---|---|---|
| `TCK` | input | Externally supplied、asynchronous to all functional roots；只 clock TAP/test access logic。 |
| `TMS` | input | TAP state control；必须支持不依赖 `TRST_n` 的 standard reset sequence。 |
| `TDI` | input | Serial input；pad/CDC timing 由 JTAG SDC。 |
| `TDO` | output | Serial output；只有 selected shift state 驱动，其他状态由 pad-level `tdo_oe` high-Z。 |
| `TRST_n` | optional input | 若 package profile 选择，async assertion 只作用于 TAP；presence、pull 与 pad owner 进入 interface inventory。没有该 pin 时 TMS reset path 必须证明。 |

`TRST_n` 不再被同时写成“optional”与“frozen fifth pad”。Physical profile 必须二选一并生成 pin-count；在该 profile 冻结前 aggregate test pin count 保持 unresolved。

### 5.2 Reset and progress

- `por_n` 使 TAP 进入 safe reset state；functional domain reset不应改变 TAP state，除非 selected reset contract 明确要求。
- TAP reset只清除 instruction/shift/update staging、未提交 command 和 TAP-local error；不释放/复位 GPGPU、DRAM、HIPI，不清 first-fault，不切换 lifecycle。
- 已在 `clk_sys` 侧 accepted 的 debug command 不因 TAP reset而被伪造取消。System gateway完成协议义务并按 request epoch处理；返回可因 TAP epoch失配而丢弃，但 side effect 和 audit 不得回滚或重复。
- `clk_sys` reset使 gateway epoch变化、阻止新 request；TAP看到 `busy/aborted/stale`，不能等待一个不存在的 response 永久 hang。
- TCK 停止时 functional logic不能等待 TAP progress；TAP 不得成为 reset release、clock enable、refresh、thermal shutdown或 mission recovery 的必要条件。

### 5.3 Instruction classes

| Instruction class | Selected baseline | Authorization / effect |
|---|---|---|
| Standard-safe | `BYPASS`, `IDCODE` | TAP-local；all lifecycle。Unknown/unimplemented opcode必须选择 BYPASS或标准定义的 safe behavior。 |
| Standard boundary | `SAMPLE/PRELOAD`, `EXTEST` | TEST-only；只作用于 BSDL-declared eligible cells。 |
| Optional boundary | `CLAMP`, `HIGHZ` | 仅在 pad inventory、安全输出值和 BSDL/pattern 证明后生成；不是 baseline capability。 |
| Project status | optional `SAFE_STATUS` | All lifecycle RO；单向 snapshot，无 AXI write/read master。Absent implementation则 opcode映射 safe BYPASS。 |
| Project debug | `SYSDBG_ACCESS` | TEST或 explicit-authorized DEV；one outstanding system command；LOCKED denied。 |
| Project instruments | `INSTRUMENT_ACCESS` | TEST-only；segment/instrument-specific permission；不等于 IEEE 1687 compliance。 |

`IR_WIDTH`、完整 opcode、IDCODE value/manufacturer identity、reset-selected instruction 和 BSDL instruction attributes 由 `jtag_tap_and_debug_access.md` 的 machine-readable instruction table 生成。它们在 private instruction 数和 licensed IEEE clause review完成前保持 blocking，不允许 agent自行分配。

### 5.4 Lifecycle matrix

| Access | TEST | DEV no auth | DEV authorized | LOCKED |
|---|---:|---:|---:|---:|
| TAP FSM / BYPASS / IDCODE | allow | allow | allow | allow |
| SAMPLE/PRELOAD / EXTEST | allow | deny | deny | deny |
| SAFE_STATUS | allow if implemented | allow if implemented | allow if implemented | fixed minimal RO if implemented |
| SYSDBG read | allow | deny | fixed allowlist | deny |
| SYSDBG write/action | allow by action policy | deny | fixed allowlist + state guards | deny |
| INSTRUMENT_ACCESS non-destructive | allow | deny | deny unless new profile | deny |
| Scan/MBIST/stack/HIPI destructive test | allow after quiesce | deny | deny | deny |

Denied instruction/access必须无 functional mutation、无 selected hidden TDR、无 bus request，并产生可验证的 TAP-local deny indication；audit event 只在有可用 functional clock/storage 时写入，不得因此扩大 LOCKED access。

### 5.5 System debug gateway

`SYSDBG_ACCESS` 使用 TCK request TDR -> async request FIFO -> `clk_sys` policy/decode -> async response FIFO -> TCK response TDR：

- FIFO payload包含 opcode、64-bit PA、32-bit data、WSTRB、read/write、request sequence、TAP epoch和policy class；CRC/parity按实现 threat model决定。
- 在 `clk_sys` 再次检查 lifecycle/auth、full 64-bit `ADDRMAP_V1` decode、register access、state guard和 side-effect semantics；TCK-side check不是 authority。
- 全局最多一个 accepted AXI4-Lite operation；与 HIPI ingress 的 ownership只在 AW/W half transaction、R/B、side-effect pending与 response queue全部空时切换。
- LOCKED永不成为 ingress owner。`SAFE_STATUS` 若存在，从 source domain经单向 mailbox送到 TAP-local snapshot，不复用 gateway。
- JTAG timeout只可作为 debugger/reporting timeout，不能生成 AXI protocol response、提前 B、截短 R 或擅自 reset target。

### 5.6 No RISC-V debug claim

当前 frozen `GPU.sv` 没有 Debug Module Interface、hart debug request、halted/resume acknowledgement、program buffer、abstract command或 system bus access module。故：

- 不实现/广告 RISC-V JTAG DTM、DMI、DM、OpenOCD/GDB run control；
- 不使用 RISC-V DTM opcode/register map，除非新 revision 增加完整 DM collateral；
- `SYSDBG_ACCESS` 只访问项目 allowlisted system CSR/control，不可读写任意 GPGPU register/memory；
- 名称、capability CSR、BSDL、debugger script 与文档必须避免 `RISC-V debug compliant`。

## 6. Instrument access network

### 6.1 Architecture

一个 `INSTRUMENT_ACCESS` TDR 进入 project segmented instrument network。首版 inventory 至少枚举：

- scan/compression controller status；
- per-domain OCC status；
- memory-test controller/instance status；
- DRAM model BIST status；
- multidie/TSV test model status；
- profile-implemented HIPI link/PHY test status；
- DFT fault/audit snapshot。

每项记录 `instrument_id/version/owner/clock/reset/lifecycle/destructive/data_width/reset_value/access_path/procedure/status/evidence`。Segment 默认 closed；reset不得打开 destructive path。Network update与 instrument action分离，避免单次 shift 的中间值触发测试。

### 6.2 IEEE 1687 boundary

- 没有 ICL connectivity、PDL procedures、retargeting log、network DRC与 tool interoperability evidence时，只称 `project instrument network`。
- 若选择 IEEE 1687 profile，必须生成合法 ICL/PDL，而不是 `ICL/PDL-like` 文本；每次 design ECO 后重新 retarget并比较 path length/procedure digest。
- Variable-length segment network需要 stale-length/error recovery test；unknown instrument/segment选择 safe no-op。
- Instrument network不得直接映射为普通 host/user CSR，也不得绕过 lifecycle/address firewall。

## 7. Logic scan、OCC 与 ATPG

### 7.1 DFT mode controller

Mode 必须 one-hot 或安全编码，至少区分：

```text
MISSION
JTAG_BOUNDARY
SCAN_SHIFT
SCAN_CAPTURE
MEMORY_TEST
STACK_INTERCONNECT_TEST
HIPI_PHY_LINK_TEST
```

- `test_mode` 是 POR/test-lifecycle 采样并锁存的 policy input，不得作为异步组合 mux select或软件 writable CSR。
- 进入任何 destructive mode前必须阻止新 HIPI/AXI/GPGPU request，drain 已接受事务，gate launch，确认 DRAM ownership/refresh策略，并设置 test epoch。
- Illegal multi-mode request fail closed：保持 functional output clamp、停止新的 capture/action、sticky test fault；不能以任意优先级继续多个 test engine。
- Exit destructive mode后使所有 test enables归零，invalidates functional state/memory content，执行必要的 cold reinitialization，再允许 compatibility与 data-plane gate重新开启。

### 7.2 Partition and scan sizing

不再冻结数字。Partition由以下输入机械生成：

1. clock/reset domain和 reset controllability；
2. power domain/isolation/retention intent；
3. physical floorplan/congestion region；
4. hierarchical pattern reuse/core wrapper边界；
5. memory/analog/PHY/blackbox边界；
6. shift/capture power预算与 simultaneous partition schedule；
7. tester channel、memory、frequency与 total test-time budget。

`external_channels`、`internal_chains`、`max_chain_length`、`compression_ratio`、`partition_count` 必须来自同一个 sizing report。Report 至少给出：

```text
scan_cells
eligible_flops / non_scan_flops / reasons
chains_by_partition
chain_length_min/mean/max/imbalance
external_channel_count
decompressor/compactor/X-mask architecture
shift_cycles + capture_cycles + pattern_count
ATE memory/time estimate
shift/capture toggle and power estimate
route/congestion/hold impact
```

### 7.3 Clock/reset rules

- 每个独立 500 MHz functional root有独立 OCC/control。At-speed launch/capture使用对应 qualified functional source，不使用 async `scan_clk` 冒充 functional capture clock。
- 四个 root默认 asynchronous；跨异步域 path不是 synchronous transition-ATPG target。CDC cells、handshake与 reset epoch用 structural/functional CDC/RDC verification关闭。
- Scan chain优先在同一 shift clock/reset/power domain内；必须跨域时使用 characterized lockup element并提供 launch/capture edge与hold analysis。
- Project-owned ICG使用 characterized test enable/bypass；raw `clock & enable`、unmodeled clock mux或 test enable crossing均禁止。
- Asynchronous reset在 shift/capture mode必须可控且不破坏 scan state；POR safety path不得被 bypass。Functional reset semantics在 mission mode保持不变。
- OCC pulse count、polarity、min-high/min-low、bypass、reset、mode exclusivity、clock-gating checks、generated-clock 与 CTS propagation都进入 SDC/MMMC和 test simulation。

### 7.4 Frozen GPGPU strategy

按以下顺序评估，不得预先把 285-module hierarchy作为 blackbox：

1. 保存 generated SV hashes，禁止手工修改源 RTL；
2. 以 synthesized netlist 做 scan-replace eligibility、clock/reset、latch、RAM、X-source和 tri-state inventory；
3. 评估 flat insertion 与 hierarchical wrapper/pattern reuse；如选 IEEE 1500 profile，生成 wrapper、WIR/WBR/WBY、CTL及 retarget evidence；
4. 对 generated memories分类为 macro、inferred array或 flop implementation；分别进入 MBIST、scan或 waiver；
5. 对不可测试对象给出逐 instance reason、fault count、coverage impact、owner、expiry和 alternative test；
6. DFT child netlist必须保留 parent logic candidate digest并通过 LEC/test-mode equivalence strategy，不能回写 frozen RTL。

### 7.5 Fault models and coverage

Baseline 至少分别报告 stuck-at 与 transition；bridging、cell-aware、path-delay、IDDQ、small-delay 与 at-speed memory model只在 library/tool/product-quality profile支持时增加。

禁止一个不带 denominator 的聚合百分比。每个 fault model报告：

- total collapsed/uncollapsed faults；
- detected、possibly detected、untestable、ATPG untestable、aborted、not detected；
- test coverage与 fault coverage的工具定义；
- blackbox、memory、analog、PHY、clock/reset、X-source、constraint和 waiver贡献；
- pattern count、test cycles、tester time、compression、power limit与 seed/tool version；
- top-level retarget和 top-off ATPG后的 reconciled coverage。

Coverage acceptance threshold 在首个真实 insertion/ATPG baseline、quality/yield目标和 cost owner存在后写入 `dft_scan_atpg_mbist_plan.yaml`；此前状态为 `TBD-blocking`，不是零，也不是默认 99%/90%。

### 7.6 Test points、X 与 power

- Test point insertion只在 coverage analysis证明收益后批准，记录 functional path、timing/area/power、physical location与 LEC impact；不能为了数字覆盖率无界增加 control/observe points。
- X-bounding/X-masking用于不可控 memory/analog/PHY boundary，但必须报告被 mask fault，不可把真实错误隐藏为 coverage。
- Scan shift与 capture分别设 toggle/power/IR-drop budget；ATPG使用 named limits，Voltus/physical evidence缺失时不得声称 power-safe。
- Pattern schedule避免同时激活不相关高功耗 partition；thermal/voltage monitor的 test behavior和 false-trigger handling要明确。
- LBIST baseline为 `deferred/not selected`：没有 in-field safety requirement、MISR/PRPG/X-bounding、aliasing、power和 area evidence时不生成 LBIST capability。

## 8. Memory test and repair

### 8.1 Instance inventory

每个 memory-like object 必须先分类：

| Class | Test treatment |
|---|---|
| Standard-cell flop bank / small queue | Logic scan/ATPG；不因为模块名含 FIFO/register而自动 MBIST。 |
| Inferred SRAM/register file | 先确认 synthesis mapping；映射为 macro则 MBIST，否则 scan/waiver。 |
| Compiled SRAM macro | Compiler test model、MBIST interface、algorithm、timing与 optional repair collateral。 |
| Frozen GPGPU generated arrays | 不改源 RTL；按 netlist mapping决定 scan/MBIST/wrapper。 |
| DRAM behavioral storage | Model-level destructive BIST/fault injection，不进入 logic ATPG或 product memory-test claim。 |
| Base/data-die physical memory | Memory supplier-owned test/repair collateral；本项目当前缺失。 |

Inventory字段至少为 `instance/hierarchy/class/depth/width/ports/clock/reset/ECC/compiler/model/test_method/destructive/retention/repair/status/evidence`。

### 8.2 Algorithm and execution

- March C-、checkerboard、walking、address uniqueness只能作为 candidate algorithm；最终按 memory fault model、port architecture、compiler与 retention/coupling要求逐 instance选择。
- Multi-port register file必须覆盖同址/异址读写冲突和 port-specific fault；不能直接复用单端口 March 名称。
- MBIST执行期间 functional port被 deterministic isolation；completion包含 instance ID、algorithm ID、pass/fail、first-fail address/data/syndrome、multiple-fail/overflow、sequence与 status validity。
- Destructive MBIST完成或中止后相关 cache/register file/queue/DRAM region一律 invalid，必须重新初始化；不能恢复 mission ownership并继续使用旧内容。
- MBIST control通过 `INSTRUMENT_ACCESS` 或 authorized internal sequencer，不暴露 raw unrestricted host backdoor。

### 8.3 Repair claim

- BIRA/BISR只有在 instance有真实 spare architecture、repair algorithm、delivery storage、load/apply时序、exhaustion和 post-repair test时才成为 capability。
- 当前可用 run-manifest seed只验证 behavioral `detect -> allocate -> remap -> exhaust -> retest`，不得增加 product spare capacity或 yield claim。
- 没有 fuse/NVM/OTP/repair-register retention时只输出 modeled repair manifest/digest；default profile repair-disabled。
- Repair map不得作为 software/JTAG writable runtime configuration；JTAG最多读取 policy-approved status/digest。

## 9. 3D stack and TSV test

### 9.1 Ownership

| Object | Owner | Required collateral |
|---|---|---|
| Logic die | project DFT owner | package TAP bridge、logic-die wrapper/access、instrument integration、patterns。 |
| Base/interface die | memory supplier/model owner | die wrapper/access、TSV endpoint test、memory/PHY test interface。 |
| Four data dies | memory supplier/model owner | per-die wrapper/access、array BIST/repair、vertical interconnect cells。 |
| Stack/package | package + DFT integrator | topology、accessible test ports at each assembly stage、FPP/serial connectivity、pin/bump map、patterns与 tester plan。 |

当前 base/data-die是 blackbox，故只能冻结 required interface和 behavioral model，不得写成 wrapper“已提供”。

### 9.2 Topology rules

- Physical stack order仍为 logic die、base/interface die、四个 256 MiB data dies；test access topology不得由该物理顺序简单推导。
- 每个 assembly stage生成 topology ID、present-die bitmap、reachable-port graph、wrapper/instrument inventory和 pattern compatibility digest。
- Present die的 wrapper bypass可缩短 path；missing/unbonded die没有逻辑可执行 bypass。若 partial stack需跨越未装配位置，package/interposer/base die必须有明确 through/bypass route。
- Serial path与 FPP可以并存；FPP width、direction、lane grouping、clock、framing和 ownership由 test-time、microbump、route、power及 supplier collateral共同确定。当前无宽度或 custom framing。
- Pre-stack die test、partial-stack、full-stack pre-package、post-package、board-level是不同 test insertion point；每点记录可达性、coverage、pattern retarget与结果，不把 KGD model当真实 KGD yield evidence。

### 9.3 Interconnect test

- Wide-TSV logical interface按 command/control、1024-bit payload、128-bit byte mask、72-bit check、status/clock/reset分别建立 continuity/open/short/coupling/fault model；不能只用“8 x 128-bit walking”代替所有 nets。
- Test pattern必须区分 static continuity、neighbor coupling、lane permutation、clock/reset/control、loopback和 functional-speed margin；behavioral abstraction不等于 physical defect coverage。
- Lane/TSV repair只有 physical spare与 remap collateral存在时启用；当前 baseline无 one-spare-per-slice 或 runtime lane repair。
- IEEE 1838 compliance需要每个相关 die实现、serial/FPP access、test description/procedure、stack integration和 pattern evidence；“1838-like SVG/port”不构成 compliance。

## 10. HIPI/package external link test

HIPI DFT capability必须从 selected P5 physical profile导出，而不是沿用课程示例或旧 MAS：

- Baseline architecture保留 training state、CRC9/pointer-window ARQ fault injection和 digital endpoint self-check的验证 hook；它们不是自动的 production test instrument。
- PRBS polynomial/order、seed/inversion、lane mapping、near/far-end loopback、electrical idle、receiver detect、error counter、repair/degrade能力均为 profile-derived blocker。
- Protocol/remote loopback默认 disabled/unadvertised；只有不会重复 AXI side effect、不会绕过 PAIF policy且有 lifecycle/test-mode isolation时才可建立新 DFT profile。
- HIPI differential/AC package connectivity若采用 IEEE 1149.6，必须有对应 cell、BSDL extension、pattern与 selected published revision；否则使用 PHY-native test并明确不属于 1149.1 boundary-scan coverage。
- External loopback不能连接 active host/DRAM transaction；进入前 quiesce，退出后 retrain、epoch change与 compatibility recheck。

## 11. Functional safety on test entry and exit

### 11.1 Entry guards

Destructive test只在以下条件同时成立时 arm：

1. Modeled lifecycle=`TEST` 且 test strap已在 POR window锁存；
2. HIPI command/bulk disabled，GPGPU launch gated；
3. AXI AW/W/B/AR/R、raw GPGPU context、CDC FIFO、side effect和 response queue已 drain；
4. DRAM policy明确 refresh继续、进入 self-refresh或 test controller接管；
5. functional outputs已 clamp到 package-safe value；
6. test clock/reset source qualified；
7. test request sequence与 topology/profile/build digest匹配。

Guard failure产生 deny/fault，不进入半 test mode。

### 11.2 Exit sequence

```text
stop launch/capture
  -> complete or abort engine under engine-specific protocol
  -> collect immutable result snapshot
  -> clear scan_enable/test overrides/segment enables
  -> assert affected functional resets
  -> invalidate caches/queues/memory ownership/data validity as required
  -> restore functional clock/reset muxes
  -> rerun DRAM init/ECC-valid init and HIPI training when affected
  -> increment reset/test epoch
  -> rerun identity/profile/ABI compatibility
  -> allow normal INITIALIZING -> OPERATIONAL sequence
```

Test exit不得直接跳到 `OPERATIONAL`，也不得保留 debug owner、scan data、repair seed或 destructive instrument enable。

## 12. Security and audit

- Test/debug policy在 TAP、instrument gateway、system ingress、target CSR、memory access五处 fail closed；任何单点 allow不能扩大最终权限。
- Unimplemented instruction、invalid segment、bad opcode、partial update、stale epoch、auth loss、lifecycle transition与 reset race全部走 safe no-op/deny。
- TEST/DEV/LOCKED transition时 private access立即收紧；accepted system transaction按 protocol完成或 system reset/epoch隔离，不因权限撤销伪造 response。
- Scan capture可能泄露 internal state。进入 TEST前清除/隔离 project-modeled sensitive state；LOCKED/DEV不得提供 arbitrary scan shift。
- 不以隐藏 pin、未公开 opcode或 proprietary sequence代替 access control；参照 CWE-1191执行 pre-silicon negative/fuzz test。
- Audit至少记录 source、instruction/instrument、request sequence、lifecycle/auth result、allow/deny、action/result、test epoch、overflow；无 AON/retention时明确掉电丢失。
- Baseline没有真实 OTP/eFuse、credential verifier或 secure debug authentication；`auth_result`仍是 modeled input，不升级产品安全 claim。

## 13. Physical implementation and sign-off

### 13.1 Required views

MMMC 至少分开：mission、JTAG shift、boundary EXTEST、scan shift、每域 OCC capture、memory test、stack test和 HIPI PHY/link test。每个 view定义：

- active clocks/generated clocks/uncertainty/min pulse；
- case analysis、test mux/ICG/OCC mode；
- async clock groups与 lockup relations；
- reset recovery/removal与 test reset behavior；
- input/output delay、TDO timing/output enable；
- false/multicycle exception provenance；
- scan shift/capture power activity。

### 13.2 Physical checks

- Post-placement scan reorder、chain balance、lockup/hold、compression route与 test-control fanout；
- OCC/clock mux/ICG CTS propagation、min pulse、duty、skew与 mode transition；
- Scan enable/test mode/reset high-fanout buffering和 glitch safety；
- Test-mode IR drop、EM、thermal与 simultaneous partition schedule；
- Boundary cells/pads/pulls/clamps、TDO tri-state和 board contention；
- DFT ECO后 functional/test LEC、pattern retarget、coverage/power/timing diff；
- ATE format、tester channel/memory/frequency/voltage timing与 package pin mapping reconciliation。

## 14. Verification closure matrix

| Area | Required checks |
|---|---|
| TAP protocol | All TAP states/transitions；reset by TMS and optional TRST；IR/DR capture-shift-update；unknown opcode safe；BYPASS/IDCODE；TDO OE。 |
| Lifecycle/security | Full TEST/DEV/auth/LOCKED matrix；mid-command auth loss/reset；no LOCKED bus owner；no private-op mutation；fuzz invalid sequences。 |
| Debug CDC | Request/response FIFO order；one outstanding；full 64-bit decode；AW/W skew；owner handover；TAP/system reset epochs；no duplicate side effect。 |
| Instrument network | Segment default closed；atomic update；invalid ID；procedure order；variable-length recovery；retarget digest；destructive mode guard。 |
| Scan structure | DFT DRC；scan-cell eligibility；chain connectivity/order；lockup；clock/reset controllability；ICG bypass；X sources；compression/X mask。 |
| ATPG | Stuck-at/transition separate reports；denominator accounting；top-off/retarget；aborted/untestable reasons；pattern simulation。 |
| OCC | Per-domain pulse sequence；min pulse；async-domain exclusion；test clock mux；gated clock；reset during launch/capture。 |
| Power | Shift/capture toggle limits；IR/thermal simulation；partition concurrency；illegal mode stop。 |
| MBIST | Per-instance algorithm；port conflict；first/multiple fail；abort；destructive invalidation；repair disabled/enabled/exhaustion/retest。 |
| Stack/TSV | Per-stage reachability；present-die bypass；missing-die negative test；serial/FPP route；open/short/coupling/lane map；supplier model boundary。 |
| Boundary/package | BSDL pin/cell/instruction consistency；safe values；contention；eligible/excluded net list；1149.6/PHY path separation。 |
| Re-entry | Quiesce、test action、result snapshot、reset/reinit/retrain/epoch/compatibility；no direct TEST -> OPERATIONAL jump。 |
| Claims | Ports vs RTL vs inserted netlist vs patterns vs reports vs silicon status；no fabricated Modus/coverage/compliance。 |

Verification 使用 project-approved Verilator + C++、formal/static、Cadence Xcelium/Jasper/Genus/Innovus/Tempus/Voltus paths；不引入 cocotb。Production DFT 需要 Modus 或经 architecture change批准的等价工具和版本化 flow。

## 15. Required architecture artifacts

现有五个 required artifact 名称保持不变，避免无必要扩张 67-item source set，但内容职责重新冻结：

| Artifact | Required content |
|---|---|
| `dfx_test_access.md` | Layer/owner/claim maturity、mode entry/exit、security、tool/profile boundary、artifact dependency graph。 |
| `jtag_tap_and_debug_access.md` | TAP interface/reset/TDO OE、instruction table、IDCODE/open opcode fields、lifecycle matrix、SAFE_STATUS、SYSDBG CDC/epoch/no-RISC-V claim。 |
| `dft_scan_atpg_mbist_plan.yaml` | Mode matrix、memory inventory、partition/sizing inputs、clock/reset/OCC、fault-model coverage schema、power/ATE budget、LBIST/repair status。不得预填无证据数值。 |
| `multidie_test_access_and_tsv_bist.md` | Per-die owner/collateral、assembly-stage topology graph、present/missing die semantics、serial/FPP open sizing、TSV/HIPI test boundary、supplier blockers。 |
| `test_access_port_inventory.yaml` | Logical vs physical ports、optional/present state、width/status/owner/clock/reset/pad/BSDL mapping、pin-count generation；不得把 unresolved width写成 concrete。 |

若选择标准 profile，还必须由上述 artifact生成或登记：BSDL、IEEE 1687 ICL/PDL、IEEE 1500 CTL/wrapper collateral、IEEE 1838/provider descriptions、STIL/ATE patterns、test SDC/MMMC、insertion/chain/DRC/coverage/power reports和 immutable post-DFT netlist manifest。它们是 evidence outputs，不通过在 idea artifact list中写一个文件名获得 maturity。

## 16. Downstream stale items that must be deleted or regenerated

当前 `PRD.md`、`arch_spec` 与 MAS整体已是 stale/non-authoritative；DFT regeneration 必须明确删除以下旧投影：

| Stale item | Reason |
|---|---|
| `external_channels: 8`、`scan_in/out[7:0]`、`signal_count: 21`、`total_test_debug_pins: 26` | 无 tester/pad/netlist sizing。 |
| Six named scan partitions、16 chains/partition、16:1 compression | 把功能模块列表误当 physical/test partition evidence。 |
| Stuck-at 99%、transition 90% | 无 denominator、ATPG baseline或 quality/cost rationale。 |
| 16-bit FPP、fixed prefix/framing、fixed chain order | 非 IEEE 1838-derived，且 supplier/topology未关闭。 |
| “Any missing die reachable via bypass” | 物理错误；missing die不能执行 wrapper bypass。 |
| One spare path per TSV slice、runtime lane repair | 无 physical spare/remap/package collateral。 |
| HIPI PRBS10、protocol/remote loopback、lane repair | 未由 selected HIPI/PHY profile证明，remote loopback baseline disabled。 |
| TAP reset -> 32-cycle drain/abort/fatal | 混淆 TAP reset与 accepted system transaction completion。 |
| `memory poison` cross-trigger/counter | 当前 memory contract没有 generic poison capability。 |
| Frozen GPGPU internals blanket exclusion | Soft generated RTL仍可在 netlist/hierarchical DFT中评估。 |
| `authoritative_architecture_style` / MAS modules complete | Port presence、module prose与 architecture audit不等于 insertion/pattern evidence。 |
| Internal PLL/root generation assumptions | 当前 functional roots是四个 top-level 500 MHz primary inputs；DFT不得恢复旧 clock model。 |

Regeneration 使用 semantic diff检查 instruction、lifecycle、mode、port width、clock/reset、coverage schema、FPP/topology、repair、HIPI hook与 evidence status；禁止只改 qualifier后保留旧 concrete values。

## 17. Blocking open items

| Open item | Owner | Close-by | Required input | Fail criterion |
|---|---|---|---|---|
| `OI-DFT-001` TAP/standard profile | dft_debug_owner | G2/G3 | Licensed IEEE revision、IR/IDCODE/opcode、TRST selection、pad/BSDL inventory | Version/opcode/pad/reset unresolved或 claim超 evidence。 |
| `OI-DFT-002` system debug security | control_security_owner | G3/G4 | SYSDBG/SAFE_STATUS RTL、CDC/epoch、lifecycle/access matrix、negative/formal tests | LOCKED bus owner、arbitrary memory access、reset duplicate/drop或 RISC-V false claim。 |
| `OI-DFT-003` instrument/scan/OCC/ATPG sizing | dft+synthesis+physical owners | G3/production-test gate | Instrument topology/procedure、Modus availability/license、post-synth inventory、ATE/pin/time/power/floorplan inputs、insertion reports | Invented segment/chain/compression/coverage；uncontrolled clock/reset/X/power。 |
| `OI-DFT-004` memory test/repair | memory+dft owners | G3/product gate | Per-instance inventory/compiler model/algorithm/repair delivery and retest | Generic MBIST claim、destructive data reused、fuse/spare/yield fabricated。 |
| `OI-DFT-005` multidie access | memory supplier+package+dft owners | product package gate | Per-die wrapper/access collateral、assembly topology、serial/FPP sizing、TSV patterns | Missing-die bypass assumption、fixed FPP无 evidence、supplier blackbox counted closed。 |
| `OI-DFT-006` HIPI/1149.6 test | d2d+PHY+package owners | P5/product gate | Selected PHY profile、loopback/PRBS/lane/electrical capability、1149.6 decision | Courseware-derived pattern、remote loopback/backdoor、1149.1 overclaim。 |
| `OI-DFT-007` test power/ATE | dft+power+test owners | production-test gate | Shift/capture activity、Voltus/IR、tester limits、pattern time/memory/cost | No named limits/report or test mode violates power/timing。 |
| `OI-DFT-008` production engine | environment/tool owner | production-test gate | Modus executable、license smoke、version/tool manifest、reproducible scripts | `MODUS_NOT_ON_PATH`/license unverified；must fail closed。 |

## 18. Gate criteria

### G2 architecture

- Five DFT artifacts schema-valid and mutually consistent；
- logical/physical/test port uncertainty explicit；
- TAP instruction/lifecycle/reset/no-RISC-V boundary frozen；
- test-mode entry/exit and destructive-memory policy frozen；
- memory/per-die/HIPI supplier blockers ownered；
- no fixed scan/FPP/coverage/pin value without evidence。

### G3 MAS

- Project top exposes only selected logical test interfaces；
- TAP、SYSDBG CDC、instrument network、mode controller、OCC/clock/reset/test-enable ports are concrete；
- frozen GPU strategy、memory inventory、blackbox/X handling and per-domain test clocks are traceable；
- generated SDC/MMMC、verification properties、fault injection and physical budget complete；
- stale M16/M17/M18 assumptions removed rather than patched forward。

### G4 ready for RTL

G4只允许实现 architecture test-access RTL；不等于 production DFT。必须证明：

- no source RTL drift in frozen GPGPU；
- no LOCKED/debug backdoor；
- no reset/clock/AXI semantics regression；
- no fabricated chain/coverage/compliance；
- harness research report仍为 `manufacturing_test_claim=prohibited`。

### Production-test gate

- Modus available/licensed/versioned；
- immutable post-DFT child netlist和 parent digest；
- DFT DRC、chain/compression、OCC、test-mode STA、LEC；
- per-model ATPG denominator/coverage/pattern simulation；
- MBIST/repair and multidie collateral；
- shift/capture power、physical route/hold、ATE mapping；
- all claims remain below silicon-demonstrated because current project is no-tapeout。

## 19. Final claim boundary

本 revision 可以声明：

- DFT/JTAG architecture经过专项审核；
- 标准、工具、项目选择与实现证据已分层；
- 关键 test/debug security、reset/CDC、scan/OCC、memory、stack/package责任已定义；
- 无依据的固定规模和错误下游假设已从 architecture authority删除。

本 revision 不能声明：

- IEEE 1149.1/1149.6/1500/1687/1838 compliance；
- TAP/scan/OCC/MBIST/stack wrapper RTL implemented；
- Modus insertion、ATPG、coverage、test power或 ATE readiness；
- RISC-V Debug、product secure debug、physical DRAM repair、KGD、package or silicon test success。
