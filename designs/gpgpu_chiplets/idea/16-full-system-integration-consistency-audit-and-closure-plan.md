---
title: "GPGPU Chiplets 全系统参数、生成 RTL 与集成合同一致性审核及关闭计划"
type: architecture-audit
status: reviewed
created: 2026-07-15
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
confidence: high
authority: informative-audit
parent_authority: "gpgpu-chiplets.md"
read_order: 17
claude_code_load_id: CC-LOAD-17
claude_code_load_class: required-informative-audit
claude_code_previous: 15-dft-jtag-test-architecture-audit-and-closure-plan.md
claude_code_next: llm-workload-dram-ventus-fixed-profile.md
scope: "server-authoritative parameters.scala, Chisel-to-SystemVerilog generation, generated RTL projection, DRAM mapping, raw GPGPU integration, software/runtime, power/thermal and release evidence"
topic_tags:
  - area/computer-architecture
  - area/rtl
  - area/verification
  - concept/configuration-management
  - concept/design-provenance
  - concept/dram-address-mapping
  - concept/axi-ordering
  - status/design-relevant
primary_sources:
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/GPGPU_top.scala"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/ventus/src/top/PartitionedGPGPU_gen.scala"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/scripts/generate_partitioned_rtl.sh"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/scripts/partition_generated_sv.py"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/scripts/verify_partitioned_rtl.py"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/rtl/manifests/source_manifest.json"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/rtl/manifests/generation_manifest.json"
  - "Chiplet_Server:/home/s8/Babel/ventus-gpgpu/rtl/manifests/verification_manifest.json"
  - "https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "https://registry.khronos.org/OpenCL/specs/unified/html/OpenCL_API.html"
  - "https://slsa.dev/spec/v1.2/provenance"
  - "https://standards.ieee.org/ieee/1801/11890/"
---

# GPGPU Chiplets 全系统参数、生成 RTL 与集成合同一致性审核及关闭计划

> **Claude Code load marker | CC-LOAD-17 | REQUIRED-INFORMATIVE-AUDIT。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-16 | DFT/JTAG Audit](15-dft-jtag-test-architecture-audit-and-closure-plan.md) · next: [CC-LOAD-18 | Parameter Annex](llm-workload-dram-ventus-fixed-profile.md)。读取动作：核对 idea、server parameters.scala、source/generation/verification manifests 与两棵 RTL；生成成功不关闭功能、性能、PPA、DFT 或 silicon evidence。

## 0. 审核定位与裁决边界

本文记录 2026-07-15 对 `designs/gpgpu_chiplets/idea`、服务器 Ventus source authority、生成工具链和当前 SystemVerilog projection 的联合审核。本文解释发现、纠错理由、证据和关闭顺序，不覆盖 `gpgpu-chiplets.md`、`00..07`、`SYS-001..SYS-081` 或参数 annex 的规范权威，也不把编译、lint 或 C++ model build 等同于功能、性能、PPA、DFT 或 silicon signoff。

本轮采用以下裁决原则：

1. 服务器 `/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala` 与实际参与 elaboration 的 Chisel dependency closure 是 source authority。
2. 只有通过受控生成和完整门禁的 `/home/s8/Babel/ventus-gpgpu/rtl` 才是 candidate integration projection。
3. `/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu` 是设计树内发布副本，必须与 candidate projection 逐字节一致；不得手工维护第二份 generated RTL。
4. `idea` 负责系统合同和 claim boundary；不能凭文档值覆盖源码，也不能因源码存在某常数就自动提升为产品能力。
5. 冲突必须联合修正 source、idea、parameter manifest 和 generated projection，不能选择性保留较方便的一方。

## 1. 审核对象与证据等级

| 等级 | 证据 | 本轮用途 | 不能证明的内容 |
|---|---|---|---|
| S0 | server Chisel/Scala source、生成脚本、当前SV、filelist、逐模块manifest | 实际参数、端口、层级、生成输入与结构事实 | post-route timing、性能、产品memory/PHY能力 |
| S1 | Verilator full-filelist lint/elaboration与C++ model compile log | 全树语法、结构展开和可编译simulation backend | workload正确性、协议formal closure、PPA |
| S2 | Arm AXI IHI 0022H、Khronos OpenCL、IEEE 1801、SLSA provenance | 接口、capability、power-intent和provenance方法约束 | 本项目实现已合规或已验证 |
| S3 | 主入口、领域规范、requirements与parameter annex | 项目选择、禁止项、gate和artifact合同 | 实现存在或KPI达成 |
| S4 | wiki、community材料与历史audit | 检索导航、风险模式与交叉检查 | 设计关键事实的唯一依据 |

准确身份不得只写Git commit。当前工作树包含有意修改和生成脚本，因此发布证据至少包括：Git HEAD、source-scope porcelain status、tracked diff SHA-256、每个resolved source input SHA-256、source aggregate SHA-256、参数manifest SHA-256、每个SV SHA-256、工具版本和完整命令日志。该要求与 SLSA provenance 对可识别input、builder和output的思路一致，但不宣称本项目已达到任何SLSA build level。

## 2. 关键发现与已执行裁决

| Finding | 严重度 | 冲突或缺口 | 统一裁决 | 关闭证据 |
|---|---:|---|---|---|
| INT-AUD-001 | critical | 旧文档把reviewed SV写成最高integration authority，并把Scala限制为不得改变；这会在合法修复后固化stale projection。 | Source authority固定为server Chisel/`parameters.scala`；generated SV是经门禁产生的versioned projection。只禁止手改SV和绕过联合评审，不禁止受控source修复。 | `SYS-076`、source/generation/verification manifests、source-target tree equality。 |
| INT-AUD-002 | critical | 先前DRAM audit只观察aligned base的`[6:0]=0`，把`[6:4]`从bank identity删除，和server参数及full-beat语义冲突。 | 对每个DPA byte，`[6:4]`是bank-within-group和16-byte beat chunk；一个128-byte beat遍历0..7并跨selected layer/group gang的8 banks。 | `SYS-030/061`、`2^23` line bijection、每line 128 byte-lane proof。 |
| INT-AUD-003 | high | “24 read + 24 write”可能被误读为48笔并发；历史还出现32/24/8硬分区。 | 只有24个shared transaction contexts；max-read=24与max-write=24是方向上限，`read_active + write_active <= 24`。 | context occupancy assertions、mixed R/W pressure、same-ID/cross-ID tests。 |
| INT-AUD-004 | high | Timing、scrub和repair常数没有统一claim boundary。 | 带`ModelSeed`/`Modeled`的24/48/20/4/3900/32/4096、2 spare rows/bank和1 spare TSV path/slice均只约束deterministic model；产品deadline、repair inventory、fuse/NVM和yield仍阻断。 | parameter naming、manifest字段、negative capability scan。 |
| INT-AUD-005 | high | 16-entry remap table曾被误写成只需保留低位或全部65536 source均可达。 | Scoreboard保存完整accepted 16-bit source；当前profile断言bit15=0。SM-originated source使用bit14区分SM，L2 fill/read使用观察到的MSHR-index subset，write path可保留更宽原source。Remap深度限制并发，不缩窄value domain。 | opcode-specific source truth table、collision/backpressure/stale-response tests。 |
| INT-AUD-006 | high | `cycle_cnt`、`icache_invalidate`、`host_rsp`和绑零instruction counters缺少系统合同。 | Wrapper拥有64-bit epoch-local cycle counter并向core提供低20位；invalidate只在kernel-text fence后、quiescent且无active launch时发一个pulse；host response使用single-entry exactly-once capture并关联WG/launch sequence；绑零counter不广告capability。 | `SYS-079`及auxiliary-port artifact、wrap/reset/duplicate/late response tests。 |
| INT-AUD-007 | critical | Hardware规划缺少可交付的软件运行时和完整provision/readback ordering；“integrity”可能误导为片上hash。 | 必交model converter、versioned image builder/manifest、Ventus/OpenCL kernels与schedule、driver/runtime、CPU reference和performance harness。Baseline无on-chip cryptographic hash engine。 | `SYS-077/078`、software runtime与fence artifacts、ordering litmus。 |
| INT-AUD-008 | high | Clock-gated idle、thermal critical和IRQ容易被投影为多power domain、on-die shutdown或pulse IRQ。 | Baseline只有一个logic supply；无power-off/retention/isolation/level shifter/PMIC。Thermal critical产生bounded containment request/event；IRQ是`clk_sys` level-high、reset-low pending OR并由source-specific clear去使能。 | `SYS-080`、UPF/capability negative scan、containment与IRQ tests。 |
| INT-AUD-009 | high | 原6个operational scenarios不足以覆盖provision、invalidate、prefill/decode、readback、RAS、test与recovery。 | 扩展为12个可验证场景并要求scenario ID、precondition、owner、observable、timeout、terminal state和trace links。 | `SYS-081`与`system_operational_scenarios.md`。 |
| INT-AUD-010 | medium/open | Chisel elaboration仍报告26条dynamic-index width warning。 | 完整保留warning log和开放ledger；在逐条source-level fix或批准waiver前不得称warning-free。 | warning inventory、owner、影响分析、修复/waiver与regression。 |

## 3. 统一参数与生成架构

### 3.1 Authority chain

```text
idea contracts + SYS requirements
            |
            v
server parameters.scala + Chisel sources
            |
            v
Scala compile -> Chisel/CIRCT split-Verilog
            |
            v
partition + one-module/file + source/hash manifests
            |
            v
Verilator full-filelist lint/elaboration + C++ model compile
            |
            v
candidate /home/s8/Babel/ventus-gpgpu/rtl
            |
            v
atomic byte-identical publication to designs/gpgpu_chiplets/rtl/gpgpu
```

Git index状态不是生成器的隐式输入。生成器不得stage、unstage、commit或重置用户修改；source manifest只读记录生成scope。发布脚本必须使用同一filesystem内rename完成candidate安装，并在任一步失败时保留原tree。

### 3.2 参数分类

| 类别 | 示例 | 变更规则 | Claim |
|---|---|---|---|
| Architecture profile | 2 SM、8 warps/SM、32 threads/warp、1 GiB、4 data dies、2 groups/die、8 banks/group、W8/FP32 workload | 新profile/decision、联合idea与source修改、全门禁 | 可作为当前architecture contract |
| Interface contract | raw source=16、data=1024、mask=128、internal AXI max burst=16 beats、24 contexts | 任何变化必须更新wrapper/verification/software projection | 只在生成port和验证一致后声明 |
| Model seed | DRAM latency、refresh block、4096 scrub issue、queue depth32 | 可为deterministic regression调整，但必须version并重跑受影响证据 | 不得称physical/product timing |
| Modeled repair seed | 2 rows/bank、1 TSV path/slice | 只用于remap/exhaustion/retest path覆盖 | 不得称product spare、fuse、yield或field repair |
| Mirror | `ADDRMAP_V1`、system PA base 0 | 必须与global `address_map.yaml`比较；不拥有地址 | 不能成为第二authority |
| Open blocker | return buffer、maintenance reserve、physical PHY/clock/package、scrub full-pass deadline | owner、gate、输入和关闭测试必须存在 | 未关闭前fail closed |

### 3.3 DRAM映射证明

```text
dpa[3:0]   = byte in one 16-byte/128-bit bank contribution
dpa[6:4]   = bank within group and 16-byte chunk within a full beat
dpa[8:7]   = data-die layer
dpa[9]     = bank group within layer
dpa[19:10] = column
dpa[29:20] = row
```

Aligned line identity使用`{row[29:20], column[19:10], group[9], layer[8:7]}`，共23 bits，对应`2^23`条128-byte lines。每条line覆盖8个bank contributions，每个contribution 16 bytes：

```text
per bank = 1024 rows x 1024 columns x 16 bytes = 16 MiB
stack    = 4 layers x 2 groups x 8 banks x 16 MiB = 1 GiB
```

证明必须分两层：aligned-line encode/decode bijection证明无line alias/holes；对每条代表性line枚举128 byte offsets，证明`[6:4]`恰遍历8 banks且`[3:0]`恰遍历bank内16 bytes。仅检查aligned AxADDR不充分。

### 3.4 Source ID和ordering

Arm AXI允许不同ID事务在规则约束下独立推进；项目仍采用更窄的显式profile：same numeric ID across read/write只有一个live downstream context，same-ID ordered，different-ID允许burst-level completion reorder，R beat interleave关闭，全局只有一个active W burst owner。

`source_id_remap_contract.md`必须至少给出：

- 每个raw A opcode的合法source生成域与证据位置；
- source bit15必须为0的current-profile assertion；
- SM0/SM1 local source构造和bit14区分；
- L2 MSHR source subset与write-buffer preserved-source路径；
- 16-entry remap的allocation/free、ABA epoch、late D、duplicate D、unknown D和reset quarantine；
- accepted source全16位无损恢复，禁止只保存低位；
- ID exhaustion只施加backpressure，不覆写live entry。

### 3.5 Auxiliary ports与completion

| Port/事实 | Baseline合同 | 禁止解释 |
|---|---|---|
| `io_cycle_cnt[19:0]` input | wrapper protected 64-bit epoch-local counter的低20位；wrap允许但epoch/reset可追踪 | GPU自带性能counter output |
| `io_inst_cnt_0/1` | 当前generated top绑零；capability=false | KPI或retired instruction证据 |
| `io_icache_invalidate` | kernel-text write terminal responses与fence完成后，在quiescent/no-active-launch状态发恰好一个同步pulse | 任意时刻电平控制或与launch同拍 |
| `io_host_rsp_valid/ready` | one-entry capture；只接受与active WG/sequence匹配的一次response；slot满时反压 | response永不丢、WG ID单独足以防ABA |
| raw D ready | 当前core恒ready；wrapper仍需验证返回合法、epoch和source，fault通过wrapper fail-stop路径处理 | core能接收AXI error/poison |

### 3.6 软件与model image合同

Khronos OpenCL API把platform/device/context/program/kernel/queue/event等对象及capability查询作为软件可见合同；本项目不必实现完整OpenCL产品栈，但必须明确所支持subset及错误行为。G0/G1必须产生：

1. deterministic model converter与CPU numerical reference；
2. versioned image builder、`model_image_manifest.schema.json`、exact model/profile/revision/region/byte-count metadata；
3. Ventus/OpenCL kernel set和operator/execution schedule；
4. host driver/runtime、capability query、buffer ownership和launch ABI；
5. provision/readback ordering litmus和performance harness；
6. compiler/kernel/model/runtime build provenance及reproduction command。

Provision顺序是全部bulk-write terminal B -> provision fence/commit -> byte count/model/profile/revision/region/memory-ECC validity -> optional quiescent icache invalidate -> doorbell。Readback顺序是matching completion/fault capture -> related-context drain -> readback fence -> ownership return -> host read。Optional digest由host生成和验证；没有完整readback或trusted image-build provenance时，不得把digest当作device-side verification。

### 3.7 Power、thermal与IRQ

IEEE 1801用于表达power intent，但本baseline只有一个logic supply和两种activity state：`ON`与`IDLE_CLOCK_GATED`。任何UPF projection必须做negative capability检查，不能生成不存在的power switch、retention、isolation、level shifter或voltage transition。

`temp_warn`允许throttle；`temp_crit`停止新allocation并触发drain或fail-stop、first-fault capture和bounded external containment request/event。没有PMIC/power-cut接口，因此不能写“紧急断电”或“on-die shutdown”。Optional IRQ必须是pending-state OR形成的level-high信号；软件ACK/clear只能清对应source，其他pending source仍保持IRQ。

## 4. 12个必须落地的operational scenarios

| ID | 场景 | 核心可观察量 | Terminal state |
|---|---|---|---|
| OP-01 | cold boot/init/compatibility | reset epoch、clock qualify、memory data/ECC valid、profile/ABI/regmap match | IDLE or RECOVERY |
| OP-02 | model provisioning | every B、byte count、region、validity、fence sequence | HOST_OWNED provisioned |
| OP-03 | kernel-text update/invalidate | write fence、quiescence、single invalidate pulse | launch-eligible |
| OP-04 | descriptor snapshot/launch | shadow-to-active atomicity、sequence、ownership | RUNNING |
| OP-05 | prefill | raw source/ID/AXI/DRAM progress、bounds | RUNNING/RESULT_READY/RECOVERY |
| OP-06 | decode/KV update | context cap、KV bounds、watchdog、token sequence | RESULT_READY/RECOVERY |
| OP-07 | completion capture | exactly-once slot、WG+sequence、context drain | RESULT_READY |
| OP-08 | readback | fence、ownership return、host visibility | HOST_OWNED |
| OP-09 | CE/scrub | correction telemetry、scrub priority/progress | continued service or DEGRADED |
| OP-10 | UE/protocol/timeout/thermal | first-fault、launch closure、drain/quarantine、containment request | RECOVERY |
| OP-11 | cancel/reset/relaunch | stale response reject、epoch advance、reinit | IDLE or RUNNING |
| OP-12 | TEST lifecycle entry/exit | authorization、quiesce、test clocks、destructive invalidation、compatibility rerun | TEST then IDLE |

每个scenario必须在`system_operational_scenarios.md`中给出precondition、stimulus、cross-domain ownership、timeout、fault injection、expected events、CSR/IRQ/trace observables和requirements/tests links；表格标题不是验证计划。

## 5. 生成与发布门禁

| Gate | 必须通过 | 失败处理 |
|---|---|---|
| SRC-0 | source路径、Git HEAD/status/diff和explicit input hashes可读取 | 不生成 |
| SRC-1 | `./mill -i 'ventus[6.4.0].compile'` | 保留原RTL |
| GEN-0 | Chisel/CIRCT split-Verilog成功，expected module count=285 | 删除stage，保留原RTL |
| GEN-1 | one module/file、unique/nonempty modules、functional partition、filelist exact-set | 删除stage |
| GEN-2 | parameter profile与generation profile完全相等 | 删除stage |
| VER-0 | 每个SV byte count/SHA-256与module manifest匹配 | 禁止发布 |
| VER-1 | Verilator full-filelist lint/elaboration通过 | 禁止发布 |
| VER-2 | Verilator `--cc`并编译`VGPU` C++ model通过 | 禁止发布 |
| REL-0 | generation/source/verification manifests及logs hash闭合 | 禁止发布 |
| REL-1 | candidate原子安装到Ventus `rtl` | 失败恢复previous tree |
| REL-2 | design `rtl/gpgpu`原子替换并与Ventus tree逐字节一致 | 失败恢复design previous tree |
| REL-3 | Babel idea JSON schema/frontmatter/link/SVG、requirement/artifact count与staged Git hash检查通过 | 保持G0 blocked |

Icarus 13.0 对当前generated packed-array variable-index语法存在tool compatibility error，不是signoff工具。项目明确不使用cocotb；功能回归采用Verilator + C++、SystemVerilog assertions、formal/static checks和已批准的Cadence paths。

## 6. Change control

允许的变更：

- 修正source bug、参数命名/validation、生成可追溯性和不改变当前core behavior的generator入口；
- 在新profile/decision下受控修改GPGPU参数或microarchitecture，并同步software/verification/PPA合同；
- 在不改变software-visible DPA aperture的前提下优化DRAM controller实现，但mapping变化仍需新profile；
- 修复26条warning并用source-level diff、generated hash变化和regression证明无非预期行为。

禁止的变更：

- 手改任一generated `.sv`；
- 只复制部分模块、丢失分层filelist或跳过manifest；
- 用Git commit代替dirty-source content identity；
- 让环境变量静默改变同一profile elaboration；
- 把model seed、compile success或behavioral blackbox提升为product timing、repair、PHY、performance或silicon claim；
- 为使文档“看起来一致”而删除未关闭warning、blocker、tool limitation或历史纠错记录。

## 7. Requirement与artifact影响

本轮新增或强化：

- `SYS-076`：parameter/source/generated projection provenance与原子发布；
- `SYS-077`：software/runtime deliverables；
- `SYS-078`：provision/readback fence与无片上cryptographic hash边界；
- `SYS-079`：auxiliary ports和completion exactly-once合同；
- `SYS-080`：single-supply、thermal containment与level IRQ；
- `SYS-081`：完整operational scenarios。

对应新增6项architecture artifacts，使required set从67增至73：

1. `gpgpu_parameter_and_generation_provenance.json`
2. `model_image_manifest.schema.json`
3. `software_runtime_contract.yaml`
4. `gpgpu_auxiliary_port_and_completion_contract.md`
5. `provision_and_readback_fence_contract.md`
6. `power_supply_and_thermal_containment_contract.yaml`

## 8. 当前验证事实与开放项

| 检查 | 状态 | 边界 |
|---|---|---|
| Scala source compile | PASS | 只证明当前source可编译 |
| Partitioned generated RTL | PASS | 285 unique/nonempty modules，one module/file，保持top/scheduler/pipeline/cache/memory/compute/support层级 |
| Full-filelist Verilator lint/elaboration | PASS | Verilator 5.050；不是functional correctness signoff |
| Verilator C++ model generation/compile | PASS | backend可编译；未执行workload vectors |
| Cocotb | NOT USED | project policy |
| Chisel elaboration warnings | OPEN | 26条dynamic-index width warnings待逐条修复或waiver |
| Scala-to-generated structural identity | PASS for current generation | exact hashes由manifests拥有；未来变更需重跑 |
| Software/runtime | OPEN/BLOCKING | converter、kernel、driver、reference、manifest和ordering evidence未交付 |
| Product memory/package/repair | OPEN/BLOCKING | model-only，不存在silicon capability claim |
| PPA/performance/DFT | OPEN/BLOCKING at applicable gates | compile/lint不提供该证据 |

## 9. 权威资料与检索记录

| 来源 | 类型 | 使用范围 |
|---|---|---|
| [Arm AMBA AXI and ACE Protocol Specification IHI 0022H](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf) | 官方规范 | AXI ID、channel、ordering、burst与response约束；项目subset仍由本地合同收窄 |
| [Khronos OpenCL API Specification](https://registry.khronos.org/OpenCL/specs/unified/html/OpenCL_API.html) | 官方规范 | runtime object/capability/error model；不表示完整OpenCL conformance |
| [IEEE 1801 standard page](https://standards.ieee.org/ieee/1801/11890/) | 标准机构 | power-intent边界与UPF术语；baseline negative capability处理 |
| [SLSA Provenance v1.2](https://slsa.dev/spec/v1.2/provenance) | 开放供应链规范 | source/builder/output identity方法；不宣称达到SLSA level |
| [Ventus GPGPU official repository](https://github.com/THU-DSP-LAB/ventus-gpgpu) | 官方项目源码 | GPGPU architecture/source context；服务器checkout和manifest决定当前实例 |
| [Ventus LLVM project](https://github.com/THU-DSP-LAB/llvm-project) | 官方项目源码 | compiler/runtime交付路线；当前未证明kernel coverage |
| [SmolLM2-360M-Instruct model card](https://huggingface.co/HuggingFaceTB/SmolLM2-360M-Instruct) | 官方模型资料 | P1 model identity和使用边界 |
| [NIST SP 800-193](https://csrc.nist.gov/pubs/sp/800/193/final) | 官方机构指南 | platform firmware resilience原则参考；不构成产品RoT claim |
| [Accellera SystemRDL](https://www.accellera.org/downloads/standards/systemrdl) | 标准组织 | CSR single-source generation与语义方法 |

检索与审核范围是2026-07-15可访问的官方规范页面、服务器源码和本项目文档。HIPI标准详细裁决仍由`09-hipi-architecture-audit-and-closure-plan.md`及正式标准副本负责；本文没有从课程示例推导PAIF/Flit/lane/rate等产品参数。

## 10. 关闭判据

本专项仅在以下条件全部满足后关闭：

- profile v3在主入口、annex、JSON、SVG、parameter manifest和generation manifest完全一致；
- Ventus candidate与design发布tree逐字节一致，285-module/filelist/partition/hash检查通过；
- staged Babel diff hash保持不变，未触碰无关Git index；
- source manifest不含误解析的Scala source location；
- 26条warning全部有逐条owner、影响分析和修复/waiver状态；
- 73项artifact在下游完成重新生成与semantic diff；
- source ID、aux ports、provision/readback、single-supply/thermal/IRQ和12个operational scenarios均有可执行verification links；
- 软件runtime、memory physical、PPA、DFT和performance缺口继续按各自gate fail closed，不被本轮生成成功掩盖。
