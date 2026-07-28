---
title: Chiplet AI 推理加速系统 — 产品需求文档 (PRD)
design_name: chiplet
target_freq_mhz: 1000
target_pdk: asap7
created: 2026-07-07
status: frozen-for-arch
primary_source_of_truth: designs/chiplet/spec/PRD/initial-overall-architecture.md
aliases:
  - chiplet PRD
  - GPGPU + HIPI Chiplet PRD
---

# Chiplet AI 推理加速系统 — 产品需求文档 (PRD)

> **权威来源说明**：本文档是 Babel 流水线要求的**产品需求层 PRD**（按 `bb-prd` 输出契约组织），用于驱动后续 ARCH、MAS 阶段。详细技术论证、证据链、检索记录、风险表与未决问题保留在 [`initial-overall-architecture.md`](./initial-overall-architecture.md)（89 KB），并作为本 PRD 的引用性附录。本 PRD 不重复其内容；冲突以 `initial-overall-architecture.md` 为准。

## 1. 产品定位

面向 AI 推理 / 高吞吐计算的 Chiplet 加速系统。系统由 **GPGPU 计算芯粒** 和 **Memory Proxy + 堆叠 DRAM 芯粒（或 I/O 芯粒代理）** 组成，**Chiplet 间逻辑互联必须采用 HIPI/GB/T 46280 协议族**，采用 2.5D 封装 profile。

非目标（明确排除）：
- NPU/矩阵加速器路线 **不在本阶段范围**（仅在 `initial-overall-architecture.md` §6、§10 Phase 4 作为未来候选讨论）。
- HBM/DRAM 阵列原生接口 **不归 HIPI**（PRD §3.4）：HIPI 终结在 memory proxy/controller 逻辑侧。
- Phase-1 不做完整 PHY/电气 signoff、不做商业级软件栈交付。

## 2. 验收 KPI（可量化、可验证）

| KPI | 目标 | 验证方法 |
|-----|------|---------|
| Core clock frequency | ≥ 1000 MHz（ASAP7 typical corner, post-synth WNS ≥ 0） | OpenSTA STA |
| HIPI logic-PHY frequency | ≥ 2000 MHz | HIPI behavioral model timing analysis |
| Local memory-line peak BW | ≥ 128 GB/s（1024 bit @ 1 GHz） | Microbenchmark `aligned 128B read stream` |
| 端到端 bridge utilization | ≥ 60% peak（待性能模型细化） | Microbenchmark `mixed IFetch + data stream` |
| Area budget | ≤ 20 mm²（GPGPU + bridge + HIPI PL/DL/sideband/CSR；不含 PHY 模拟） | Synth area report |
| Power budget | ≤ 30 W（typical corner） | Synth power report |
| D2D link-level error rate | ≤ 1e-15（HIPI CRC/ARQ corrected） | HIPI behavioral error-injection regression |
| DRAM read/write correctness | 100% byte-level read-after-write，含 partial write | Memory scoreboard L0–L3 验证 |

## 3. 功能需求（FR）

> 完整论证见 `initial-overall-architecture.md` §5、§8。

### FR-1 Compute 子系统
- FR-1.1 复用既有 `designs/chiplet/rtl/gpgpu/top/GPU.sv`（顶层模块 `GPU`）作为 compute tile，2 × SM + L2 scheduler + 单外部 memory port（TileLink-like A/D channel：32 bit addr / 1024 bit data / 128 bit mask / 16 bit source）。
- FR-1.2 Compute tile 内部 cache 层次（ICache / DCache / SharedMemory / L2）以现 RTL 行为为准，本阶段不引入跨 chiplet cache coherence。
- FR-1.3 Compute tile 不允许旁路 bridge 直接接 HIPI；所有跨芯粒请求必须经 memory_d2d_bridge。

### FR-2 Memory / D2D Bridge
- FR-2.1 新增 `memory_d2d_bridge`（独立 IP）：TL-like A/D ↔ AXI4 5 通道（AW/W/B/AR/R）协议转换、source/ID remap 表、1024→128 bit beat 拆分、partial-write WSTRB 保持、outstanding tracker、timeout/error mapper、CSR + perf counter。
- FR-2.2 16 bit GPGPU source 与 8 bit VIP AXI ID 必须经 remap 表（可配置深度，默认 ≥ 32 entry），不允许字段截断。
- FR-2.3 32 bit GPGPU local address 必须经 window-remap 扩展为 ≥ 48 bit global address（与 250 GB 容量意图对齐）。

### FR-3 HIPI D2D Stack
- FR-3.1 实现 HIPI 三层栈：协议层（AXI adapter, P_Len=256 bit, CN=5 bit）、数据链路层（Flit/CRC-9/ECC-10/ARQ/低功耗 U0/U1/U2）、PHY（2.5D profile：logic 子层 + electrical 子层模型，sideband, training FSM, lane repair, scrambling, loopback）。
- FR-3.2 PAIF width ≥ 768 bit（3 × 256 bit Packet），CPIF 接口必须实现 ready/valid 反压。
- FR-3.3 HIPI link 状态机：`DOWN / TRAINING / READY / DEGRADED / ERROR` 必须由 CSR 可读，由 sideband 可驱动。

### FR-4 Memory Proxy
- FR-4.1 在 memory-side chiplet 实现 `memory_proxy_model`，包装 `DRAM_AXI_VIP`，提供 latency/bandwidth/ECC/error-injection/thermal-throttle 可配置参数。
- FR-4.2 Memory proxy 负责 AXI/HAI 解码、地址译码、read reorder、write response、ECC/RAS 错误码上报。

### FR-5 三平面分离
- FR-5.1 data plane、control/management plane、debug/DFx plane 必须在 ARCH/MAS 中显式分离。
- FR-5.2 Boot 序列必须保证 HIPI training / memory proxy init / address window 配置完成前 data plane 不发起外部 memory transaction（架构断言 + reset FSM 测试）。

### FR-6 Boot / 配置 / 可观测性
- FR-6.1 CSR map 至少覆盖：HIPI link state、training state、bridge source/ID table 状态、memory proxy 状态、错误计数器、debug lock、loopback 控制。
- FR-6.2 至少支持 protocol loopback + remote loopback + training state capture + error counter + trace trigger。

## 4. 非功能需求（NFR）

- NFR-1 时序：1000 MHz core / 2000 MHz HIPI logic-PHY，ASAP7 typical corner，post-synth WNS ≥ 0。
- NFR-2 工艺：ASAP7 7nm（`libs/asap7/asap7sc7p5t_27/28`，typical corner 见 `.claude/references/asap7_corners.md`）。
- NFR-3 EDA 工具版本：见 `.claude/references/tool_versions.md`（Yosys 0.35 / OpenSTA 2.5.0 / Magic 8.3.641 / Verilator 5.012 / KLayout 0.30.8）。
- NFR-4 可综合性：除 `DRAM_AXI_VIP`（行为模型）和 HIPI electrical-PHY 模型（行为模型）外，所有新 RTL 必须可综合（Yosys 0.35）。
- NFR-5 验证回归：L0 单元级 → L4 系统级，每层独立 checker，不得仅靠系统级回归（见 `initial-overall-architecture.md` §9.5）。

## 5. 接口与协议约束

- **D2D 协议**：HIPI/GB/T 46280.1~.5-2025（强制，不再考虑 UCIe/BoW/AIB）。
- **片内协议**：TileLink-like A/D（GPGPU 外部口，本阶段不与 TileLink 1.8 spec 合规对齐），AXI4（bridge 之后、memory proxy 之后）。
- **外部存储协议**：HBM/DRAM 阵列原生接口不在本阶段规格范围；`DRAM_AXI_VIP` 行为模型作为 memory proxy 内部子模块。
- **Host 接口**：`io_host_req_*` / `io_host_rsp_*` 字段集合以 `GPU.sv:85-108` 为准；CSR MMIO 路径在 ARCH 阶段细化。

## 6. 输入约束（frozen RTL — 不可修改）

| 路径 | 角色 | 顶层模块 | 关键接口事实 |
|------|------|---------|-------------|
| `designs/chiplet/rtl/gpgpu/top/GPU.sv` | GPGPU compute tile（frozen） | `GPU` | clock + reset；`io_host_req_*` / `io_host_rsp_*` kernel/workgroup descriptor；`io_out_a_0_*`（A channel: opcode 3b, size 7b, source 16b, addr 32b, mask 128b, data 1024b, param 3b）；`io_out_d_0_*`（D channel: opcode 3b, size 7b, source 16b, data 1024b, param 3b）；`io_inst_cnt_0/1`；`io_cycle_cnt[20]`；`io_icache_invalidate`。 |
| `designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv` | 单 SM 子系统（frozen） | `SM_wrapper` | 32 × 32b data lane + 32 × 4b mask lane = 1024b data / 128b mask；含 InstructionCache / DataCache / SharedMemory / L1Cache2L2Arbiter。 |
| `designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv` | L2 scheduler（frozen） | `Scheduler` | A/D 风格接口，1024b data / 128b mask；展开信号显示 32 MSHR；7b offset → 128B line。 |
| `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv` | Memory-side AXI VIP（frozen 行为模型） | `DRAM_AXI_VIP` | DATA_WIDTH=1024, STRB_WIDTH=128, ID_WIDTH=8, MEM_SIZE_B=256 MB（默认；250 GB 仅 user_specified 意图字段），READ_LATENCY=50, WRITE_LATENCY=20, BURST_MAX=256。 |

**下游 RTL guru 必须将上述模块作为黑盒集成**，不得重新生成。

## 7. 已知冲突 / 待用户确认事项（surface，不掩盖）

> 这些不是 architectural 阻塞，但必须显式记录在 MAS 的 risk register，并在 verif_plan_seed 中分配测试覆盖。

| ID | 冲突 | 来源证据 | 本阶段处理 |
|----|------|---------|-----------|
| C-01 | `DRAM_AXI_VIP` 中 `aw_size=5` 注释为 "1024 bits"，按 AXI `AxSIZE=log2(bytes)` 应为 7（128 Byte）。 | `tb_DRAM_AXI_VIP.sv:146,195` | 不修改 frozen RTL；在 memory_proxy_model 外层做协议合规包装，并在 verif_plan 中加入 AXI checker 测试。 |
| C-02 | `DRAM_AXI_VIP` 默认 `MEM_SIZE_B=268435456`（256 MB）与 `user_specified_gb=250`（250 GB）冲突。 | `DRAM_AXI_VIP_config.json:11,23` | 架构层定义 48-bit global address；VIP 容量与系统容量分开配置。RTL 层不修改。 |
| C-03 | GPGPU 外部口地址宽度仅 32 bit（4 GB 上限），与 250 GB 容量意图冲突。 | `GPU.sv:114` | bridge 实现 window-remap（32b local ↔ 48b global），由 CSR 配置 base/limit。 |
| C-04 | GPGPU source 16 bit 与 VIP AXI ID 8 bit 不等宽。 | `GPU.sv:113` / `DRAM_AXI_VIP.sv:17` | bridge 内 source/ID remap 表（≥32 entry）。 |
| C-05 | HIPI AXI 数据粒度 128 bit 与 RTL 1024 bit beat 不一致。 | HIPI P2 / `GPU.sv:116` | bridge 内 width adapter 拆/合（1 ↔ 8 beat）。 |
| C-06 | PRD `§6`/`§10 Phase 4` 提到 NPU 路线（仅候选）。 | PRD §6 | **本阶段不实现 NPU**；MAS 中仅保留 `compute_tile_contract` 接口占位以备未来替换。 |

## 8. 范围与阶段

本 PRD 对应 `initial-overall-architecture.md` §10 的 **Phase 0 + Phase 1 + Phase 2 起步**：
- Phase 0（接口冻结）：本文档 + ARCH + MAS。
- Phase 1（功能打通）：GPGPU → bridge → HIPI behavioral → memory_proxy_model → DRAM VIP，端到端读写正确。
- Phase 2（HIPI link 模型）：Flit / CRC / ARQ / low-power / sideband / training 进入回归。

Phase 3（memory proxy timing abstraction）、Phase 4（NPU 评估）**不在本 PRD 范围**，作为未来工作占位。

## 9. 验收门

PRD 验收：本文档 + `initial-overall-architecture.md` 一致，无矛盾。下游 ARCH 必须能从本 PRD 的 FR/NFR 直接派生 arch_doc / data_flow / workflow。下游 MAS 必须能从 ARCH 派生 modules / clock_domains / io_ring / cdc_waivers / path_exceptions。

---

## 附录 A：交叉引用表（PRD → initial-overall-architecture.md）

| PRD 章节 | 对应附录章节 |
|---------|-------------|
| §1 产品定位 | §0、§1.1、§1.2 |
| §2 验收 KPI | §5.9 性能预算与带宽模型 |
| §3 功能需求 | §5.1–§5.16、§8、§8.1 |
| §4 NFR | §5.9、§9 |
| §5 接口与协议约束 | §1.2、§3、§5.12 |
| §6 frozen RTL | §2.1、§2.2、§2.3、§2.4 |
| §7 已知冲突 | §9.4、§11 |
| §8 范围与阶段 | §10 |
