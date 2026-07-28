---
title: Chiplet AI 推理加速系统 — 架构规格 (ARCH)
design_name: chiplet
target_freq_mhz: 1000
target_pdk: asap7
created: 2026-07-07
status: draft-for-arch-gate
prd_source: ../PRD/PRD.md
appendix_source: ../PRD/initial-overall-architecture.md
frozen_rtl:
  - designs/chiplet/rtl/gpgpu/top/GPU.sv
  - designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv
  - designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv
  - designs/chiplet/rtl/gpgpu/L2cache/SourceA.sv
  - designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv
normative_references:
  - GB/T 46280.1-2025 (HIPI 总则)
  - GB/T 46280.2-2025 (协议层)
  - GB/T 46280.3-2025 (数据链路层)
  - GB/T 46280.4-2025 (2D PHY)
  - GB/T 46280.5-2025 (2.5D PHY)
kpi_targets:
  - core_freq_mhz: 1000
  - hipi_logic_phy_freq_mhz: 2000
  - local_mem_peak_bw_gbs: 128
  - area_budget_mm2: 20
  - power_budget_w: 30
  - d2d_ber_max: 1e-15
---

# Chiplet AI 推理加速系统 — 架构规格 (ARCH)

> 本文件是 Babel 流水线要求的 **架构层规格**（按 `bb-arch` 输出契约组织）。它是 PRD (`../PRD/PRD.md`) 与下游 MAS (`../../mas/`) 之间的契约层，由 PRD §3 (FR)、§4 (NFR)、§5 (接口) 与 §6 (frozen RTL) 直接派生。详细技术论证保留在 PRD 的引用性附录 [`../PRD/initial-overall-architecture.md`](../PRD/initial-overall-architecture.md)，本 ARCH 不重复其内容；冲突以 PRD + 附录为准。

## 1. 范围与冻结决策

### 1.1 In-scope（Phase 0+1+2，见 PRD §8）

- **Compute chiplet**：复用 frozen GPGPU RTL，黑盒集成。
- **D2D fabric**：`memory_d2d_bridge`（新 IP）+ HIPI 三层栈（PL/DL/Logic PHY，新 IP）。
- **Memory chiplet / proxy**：`memory_proxy_model`（新 IP）包 frozen `DRAM_AXI_VIP`，提供协议合规包装与可配置 latency/ECC/error injection。
- **三平面分离**：data / control-management / debug-DFx 在 ARCH 显式拆分。
- **封装 profile**：2.5D（GB/T 46280.5），2D 作为备选。

### 1.2 Out-of-scope（Phase 3+，仅占位）

- HBM/DRAM 原生接口 timing、PHY 电气 signoff（HIPI 终结在 memory proxy 逻辑侧，见 PRD FR-4、附录 §3.4）。
- NPU compute tile（保留 `compute_tile_contract` 接口占位，PRD C-06）。
- 商业级软件栈、安全启动链、ECO/补丁机制。

### 1.3 Frozen 决策（PRD 已锁定，本 ARCH 直接继承）

| ID | 决策 | 出处 |
|----|------|------|
| D-01 | Area ≤ 20 mm²、Power ≤ 30 W 为预算而非 stretch | PRD §2 KPI |
| D-02 | HIPI logic-PHY 频率 ≥ 2 GHz | PRD §2 KPI |
| D-03 | 双文档策略：PRD.md canonical，initial-overall-architecture.md appendix | PRD gate |
| D-04 | bb-prd filesystem fallback | PRD gate |
| D-05 | Frozen RTL 冲突 C-01..C-06 由 wrappers 解决，不修改 frozen RTL | PRD §7、附录 §9.4 |

## 2. Subsystems / 顶层块图

### 2.1 顶层子系统

系统由 8 个子系统组成（顶层 `chiplet_top`，见 §3.1）。frozen IP 标记 [FROZEN]，新 IP 标记 [NEW]。

```text
                          ┌─────────────────────────────────────────────────┐
                          │           host / control plane (off-chip)        │
                          └────────┬───────────────────────────┬────────────┘
                                   │ host_req/rsp              │ CSR/MMIO
                                   ▼                           ▼
    ┌──────────────────────────────────────────────────────────────────────┐
    │                       chiplet_top  [SYSTEM TOP]                       │
    │                                                                       │
    │  ┌──────────────────────────┐    ┌──────────────────────────────┐    │
    │  │  GPGPU compute tile      │    │  control_plane_master  [NEW] │    │
    │  │  (module GPU)   [FROZEN] │    │  - boot FSM                  │    │
    │  │  - 2x SM_wrapper         │    │  - CSR聚集/host_frontend      │    │
    │  │  - L2 Scheduler (32 MSHR)│    │  - reset/clock gating         │    │
    │  │  - io_out_a_0/io_out_d_0 │    └──────────────┬───────────────┘    │
    │  └────────────┬─────────────┘                   │                    │
    │               │ TL-like A/D (1024b/128b mask)   │                    │
    │               ▼                                  │                    │
    │  ┌──────────────────────────────────────────────────────────────┐   │
    │  │            memory_d2d_bridge            [NEW IP]              │   │
    │  │  - tl_a_d_slave (matches GPU.sv ports)                        │   │
    │  │  - source/id_remap_table (>=32 entry, C-04)                   │   │
    │  │  - addr_window_remap 32b->48b global (C-03)                   │   │
    │  │  - width_adapter 1024b <-> 8x 128b beat (C-05)                │   │
    │  │  - axi5_master (AW/W/B/AR/R)                                  │   │
    │  │  - outstanding_tracker / timeout / error_mapper               │   │
    │  │  - perf_counter + CSR                                         │   │
    │  └────────────┬────────────────────────────────────┬────────────┘   │
    │               │ AXI5 (128b data granule)            │ CSR            │
    │               ▼                                     │                │
    │  ┌────────────────────────────────┐                │                │
    │  │   hipi_endpoint_compute [NEW]  │◄───────────────┘                │
    │  │  - hipi_protocol_layer         │                                 │
    │  │  - hipi_data_link (CRC/ARQ)    │                                 │
    │  │  - hipi_logic_phy              │                                 │
    │  │  - sideband / training FSM     │                                 │
    │  └────────────┬───────────────────┘                                 │
    │               │ CPIF / PAIF (3x256b=768b PAIF profile)              │
    │               ▼                                                      │
    │  ┌────────────────────────────────┐    ┌────────────────────────┐   │
    │  │  hipi_elec_phy_model [NEW]     │    │  debug_dfx_plane [NEW] │   │
    │  │  (2.5D behavioral; not signed  │    │  - loopback / trace    │   │
    │  │  off electrically in Phase 1)  │    │  - error injection     │   │
    │  └────────────┬───────────────────┘    │  - perf counter route  │   │
    │               │                        └────────────────────────┘   │
    └───────────────┼──────────────────────────────────────────────────────┘
                    │ D2D bumps (2.5D interposer)
                    ▼
    ┌───────────────────────────────────────────────────────────────────┐
    │                memory_chiplet_top  [NEW top]                       │
    │                                                                   │
    │  ┌────────────────────────────────┐                                │
    │  │  hipi_endpoint_memory  [NEW]   │                                │
    │  │  (镜像 compute 端 PL/DL/PHY)    │                                │
    │  └────────────┬───────────────────┘                                │
    │               │ AXI5 (128b granule)                                │
    │               ▼                                                    │
    │  ┌──────────────────────────────────────────────────────────┐    │
    │  │  memory_proxy_model              [NEW IP]                  │    │
    │  │  - axi5_slave + addr_decode (48b global)                   │    │
    │  │  - M12a axi_burst_reshape (FEAS-01 fix: 8x128b AXI5 <-> 1x1024b single beat)│    │
    │  │  - read reorder / write combine                             │    │
    │  │  - latency/bw/ECC/thermal-throttle config                   │    │
    │  │  - qos_throttle                                             │    │
    │  └────────────┬─────────────────────────────────────────────┘    │
    │               │ AXI4 (1024b data, 128b strb, 8b id)               │
    │               ▼                                                    │
    │  ┌────────────────────────────────┐                                │
    │  │  DRAM_AXI_VIP        [FROZEN]  │  (容量 256MB / 意图 250GB 分开) │
    │  └────────────────────────────────┘                                │
    └───────────────────────────────────────────────────────────────────┘
```

### 2.2 子系统职责

| 子系统 | 状态 | 角色 | 关键契约 |
|--------|------|------|----------|
| `GPU` (compute tile) | FROZEN | SIMT 计算 + L1/L2 cache hierarchy + 单外部 memory port | §3.2 |
| `memory_d2d_bridge` | NEW | TL-like ↔ AXI5、source/ID remap、1024↔128b 拆合、outstanding/timeout/error 管理 | §3.3 |
| `hipi_endpoint_compute` | NEW | compute 侧 HIPI 三层栈（PL/DL/Logic PHY） | §3.4 |
| `hipi_endpoint_memory` | NEW | memory 侧 HIPI 三层栈，镜像 compute 端 | §3.4 |
| `hipi_elec_phy_model` | NEW | 2.5D 行为模型 PHY（非电气 signoff） | §3.4 |
| `memory_proxy_model` | NEW | 包 `DRAM_AXI_VIP`，提供 size 修复、ECC、throttle、QoS | §3.5 |
| `control_plane_master` | NEW | boot FSM、CSR 聚集、reset/clock gating、host frontend | §3.6 |
| `debug_dfx_plane` | NEW | loopback / trace / error injection / perf counter | §3.7 |

## 3. 接口契约（信号名与 frozen RTL 端口严格对齐）

### 3.1 `chiplet_top`（SYSTEM TOP）

| 方向 | 信号 | 宽度 | 说明 |
|------|------|------|------|
| in  | `host_clk` | 1 | host 时钟（PCIe-like 或 SoC fabric，本阶段行为模型） |
| in  | `core_clk_p/core_clk_n` | 1+1 | 1 GHz core 时钟差分输入（PLL 输入） |
| in  | `hipi_clk_p/hipi_clk_n` | 1+1 | 2 GHz HIPI logic-PHY 时钟 |
| in  | `por_n` | 1 | Power-on reset（异步低有效） |
| in  | `jtag_tck/tms/tdi/trst_n` | 4 | JTAG debug（debug plane 入口） |
| out | `jtag_tdo` | 1 | |
| in  | `io_host_req_*` (透传 frozen GPU 端口集合) | — | 见 §3.2 |
| out | `io_host_rsp_*` | — | |
| in/out | `hipi_tx_p/n[71:0]`, `hipi_rx_p/n[71:0]` | 72+72 | HIPI 2.5D bump lane（72-lane profile；PAIF=768b=3×256b Packet=6×128b Flit） |
| in/out | `hipi_sideband_*` | — | sideband低速通道，training 前可用 |
| out | `irq_link_fatal/irq_link_degraded/irq_bridge_error/irq_mem_ecc` | 4 | 中断上报 |
| out | `io_status_link_state[2:0]` | 3 | DOWN/TRAIN/READY/DEGRADED/ERROR |

### 3.2 GPGPU compute tile 接口（FROZEN — 严格按 `GPU.sv:82-131`）

顶层 `GPU` 端口必须**原样实例化**，不重命名、不截位。关键事实：

| 类别 | 端口（按 `GPU.sv` 顺序） | 宽度 |
|------|--------------------------|------|
| clock/reset | `clock`, `reset` | 1+1 |
| host req (in) | `io_host_req_valid`, `io_host_req_bits_host_wg_id[31:0]`, `_host_num_wf[3:0]`, `_host_wf_size[5:0]`, `_host_start_pc[31:0]`, `_host_kernel_asid[15:0]`, `_host_kernel_size_3d_{0,1,2}[10:0]`, `_host_csr_knl[31:0]`, `_host_vgpr_size_total[10:0]`, `_host_sgpr_size_total[11:0]`, `_host_lds_size_total[17:0]`, `_host_vgpr_size_per_wf[10:0]`, `_host_sgpr_size_per_wf[11:0]`, `_host_pds_size_per_wf[17:0]`, `_host_pds_baseaddr[31:0]`, `_host_gds_baseaddr[31:0]`, `_host_gds_size_total[31:0]`, `_host_asid[15:0]` | 见附录 §2.1 |
| host req (out) | `io_host_req_ready` | 1 |
| host rsp (in)  | `io_host_rsp_ready` | 1 |
| host rsp (out) | `io_host_rsp_valid`, `io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id[31:0]` | 1+32 |
| A channel (out) | `io_out_a_0_valid`, `_bits_opcode[2:0]`, `_bits_size[6:0]`, `_bits_source[15:0]`, `_bits_address[31:0]`, `_bits_mask[127:0]`, `_bits_data[1023:0]`, `_bits_param[2:0]`, `_bits_spike_info_pc[31:0]`, `_bits_spike_info_vaddr[31:0]` | per `GPU.sv:110-119` |
| A channel (in) | `io_out_a_0_ready` | 1 |
| D channel (in)  | `io_out_d_0_valid`, `_bits_opcode[2:0]`, `_bits_size[6:0]`, `_bits_source[15:0]`, `_bits_data[1023:0]`, `_bits_param[2:0]` | per `GPU.sv:121-126` |
| D channel (out) | `io_out_d_0_ready` | 1 |
| 额外 in | `io_cycle_cnt[19:0]`, `io_icache_invalidate` | per `GPU.sv:129-130` |
| 额外 out | `io_inst_cnt_0[31:0]`, `io_inst_cnt_1[31:0]` | per `GPU.sv:127-128` |

**架构约束**：`io_out_a_0_*` 与 `io_out_d_0_*` 必须**唯一**接到 `memory_d2d_bridge.tl_a_d_slave`；不允许 SM 旁路直连 HIPI（PRD FR-1.3、附录 §5.2）。

### 3.3 `memory_d2d_bridge` 接口（NEW）

> **方向约定（CON-01 fix）**：本节所有 `tl_*` 端口方向以 **bridge 模块自身视角**为准
> （`out` = bridge 输出，对应 RTL `output` 关键字）。这与 frozen `GPU.sv:109-126` 的 GPU
> 端口极性严格互补：bridge 输出 → GPU 输入；bridge 输入 ← GPU 输出。

| 方向 | 信号 | 宽度 | 对应端 |
|------|------|------|--------|
| in  | `core_clk`, `reset_n` | 1+1 | core domain |
| in  | `csr_*` (AXI4-Lite subset) | — | control plane |
| out | `irq_bridge_error` | 1 | interrupt aggregator |
| **TL-like slave (consumer of GPU A channel)** ||||
| out | `tl_a_ready` | 1 | → GPU.io_out_a_0_ready（GPU.sv:109 `input`）|
| in  | `tl_a_valid`, `tl_a_opcode[2:0]`, `tl_a_size[6:0]`, `tl_a_source[15:0]`, `tl_a_address[31:0]`, `tl_a_mask[127:0]`, `tl_a_data[1023:0]`, `tl_a_param[2:0]`, `tl_a_spike_info_pc[31:0]`, `tl_a_spike_info_vaddr[31:0]` | per GPU port | ← GPU.io_out_a_0_* 输出 |
| in  | `tl_d_ready` | 1 | ← GPU.io_out_d_0_ready（GPU.sv:120 `output`，bridge 采样 GPU 的 ready）|
| out | `tl_d_valid`, `tl_d_opcode[2:0]`, `tl_d_size[6:0]`, `tl_d_source[15:0]`, `tl_d_data[1023:0]`, `tl_d_param[2:0]` | per GPU port | → GPU.io_out_d_0_*（GPU.sv:121-126 `input`）|
| **AXI5 master (toward HIPI endpoint)** ||||
| out | `axi_aw_valid/id[7:0]/addr[47:0]/len[7:0]/size[2:0]/burst[1:0]` | — | 接 `hipi_endpoint_compute.axi_aw_*` |
| in  | `axi_aw_ready` | 1 | |
| out | `axi_w_valid/data[127:0]/strb[15:0]/last` | — | 1024b 拆 8×128b beat（C-05） |
| in  | `axi_w_ready` | 1 | |
| in  | `axi_b_valid/resp[1:0]/id[7:0]` | — | |
| out | `axi_b_ready` | 1 | |
| out | `axi_ar_valid/id[7:0]/addr[47:0]/len[7:0]/size[2:0]/burst[1:0]` | — | |
| in  | `axi_ar_ready` | 1 | |
| in  | `axi_r_valid/data[127:0]/resp[1:0]/last/id[7:0]` | — | |
| out | `axi_r_ready` | 1 | |

**内部子模块**（详见 MAS datapath）：`tl_a_d_slave`、`source_id_table (≥32 entry, 2-stage F2a/F2b per FEAS-02 fix)`、`addr_window_remap`、`width_adapter_1024_128`、`axi_master`、`outstanding_tracker`、`bridge_error_mapper`、`perf_counter_block`、`csr_block`、`tl_size_to_axi_size` 组合函数（CON-03 fix）。

**关键算法**：
- 地址扩展（C-03）：`addr_global[47:0] = window_base[47:0] + zero_extend(addr_local[31:0])`，window_base/limit 由 CSR 配置。
- source/ID remap（C-04）：`source_id_table` 由 16b source 查表得 8b AXI ID；表满则 `tl_a_ready` 拉低反压。invariant `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`（CON-04 fix，详见 MAS §5.6）。
- 宽度拆分（C-05）：1024b WDATA → 8 个 128b beat，对应 mask 也按 16b/beat 拆为 8×16b `w_strb`。
- TL→AXI size 翻译（C-07/CON-03 fix）：`axi_*_size[2:0] = tl_size_to_axi_size(tl_a_size[6:0])`，边界见 MAS §5.2。
- timeout：每表项独立 counter，超阈值 → set `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1` sticky + `irq_bridge_error=1` + emit poison D beat (`tl_d_opcode=AccessAck, tl_d_param[0]=1`) per §5.7 bridge_error_policy。



### 3.4 HIPI endpoint 接口（NEW，compute 与 memory 端对称）

参考 GB/T 46280.2/3/5 与 `wiki/protocols/HIPI_protocol_summary.md`。

| 子层 | 内部信号（架构级） | 上层接面 | 下层接面 |
|------|--------------------|----------|----------|
| `hipi_protocol_layer` | AXI 5 通道（128b data granule, P_Len=256b, CN=5b）、PAIF（768b=3×256b Packet）| 接 bridge AXI master | PAIF → link layer |
| `hipi_link_layer` | Flit/CRC-9/ECC-10/ARQ replay、U0/U1/U2、lane binding | PAIF | CPIF |
| `hipi_logic_phy` | sideband FSM、training、deskew、lane repair、scramble、loopback | CPIF | electrical PHY |
| `hipi_elec_phy_model` | 2.5D 行为模型（不 signoff）| CPIF | bumps `hipi_tx/rx_*[71:0]` |

**CSR 可见 link state**（PRD FR-3.3、附录 §5.7）：

```text
LINK_STATE[2:0]: 0=DOWN, 1=TRAINING, 2=READY, 3=DEGRADED, 4=ERROR (5..7 reserved)
```

由 sideband 驱动，由 CSR 可读；data plane 在 state != READY 时必须静止（架构断言 `assert_data_plane_quiesced_when_link_not_ready`）。

### 3.5 `memory_proxy_model` 接口（NEW）

包 frozen `DRAM_AXI_VIP`，外层做协议合规与可配置。

| 方向 | 信号 | 宽度 | 说明 |
|------|------|------|------|
| AXI4 slave（接 memory 端 HIPI endpoint 的 AXI5 master） | `s_axi_*` 5 通道，data 1024b, strb 128b, id 8b, addr 32b（VIP 实际）| per `DRAM_AXI_VIP.sv:40-76` | 内部先做 48b→VIP 32b 地址窗口裁剪（C-02）|
| 配置 CSR | `cfg_read_latency[15:0]`, `cfg_write_latency[15:0]`, `cfg_error_inject`, `cfg_thermal_throttle_pct[6:0]`, `cfg_ecc_enable` | — | 默认 read=50, write=20（与 VIP 默认一致）|
| 中断/状态 | `irq_mem_ecc_corrected`, `irq_mem_ecc_fatal`, `status_mem_init_done` | — | |

**M12a `axi_burst_reshape`（FEAS-01 fix，替代旧 C-01 fixup）**：bridge 与 HIPI endpoint 之间使用
8×128b AXI5 burst（`len=7, size=4`，每 cache line 8 个 128b beat）；M12a 在 memory_proxy 内部把
这 8 个 128b beat 缓冲合并为 VIP 原生支持的单 beat 1024b 事务（`len=0, size=7`），反之亦然。
**原 `cfg_axsize_fixup_en` 配置位与 R-03 规则已删除**——经查 `DRAM_AXI_VIP.sv:280-360`，
VIP 把 `aw_size`/`ar_size` 仅存入 `wr_txn.size`/`rd_txn.size` 但从不消费：地址增量使用
`DATA_WIDTH/8=128`，beat 计数使用 `len+1`，strb 应用使用 `w_strb`。M12a 仍按 AXI 规范驱动
`size=7` 以满足 protocol checker，但 VIP 功能上对 `axsize` 不敏感。

**AXI burst contract（CON-02 fix，详见 MAS §2.6.1）**：
- bridge ↔ HIPI endpoint：`len=7, size=4, data=128b`（8 beats × 128b = 1024b cache line）
- proxy ↔ VIP：`len=0, size=7, data=1024b`（单 beat）
- M12a 翻译关系固定，无需 CSR 开关。

### 3.6 `control_plane_master` 接口（NEW）

| 方向 | 信号 | 宽度 | 说明 |
|------|------|------|------|
| host MMIO slave | `host_csr_*`（AXI4-Lite subset） | — | 接 `chiplet_top` host interface |
| 复位输出 | `gpugpu_reset_n`, `bridge_reset_n`, `hipi_reset_n`, `mem_proxy_reset_n` | 4 | boot FSM 按序释放 |
| 时钟门控 | `cgpu_clk_en`, `bridge_clk_en`, `hipi_clk_en`, `mem_clk_en` | 4 | 见 §6 复位/时钟序列 |
| 中断聚合输入 | `i_link_fatal`, `i_link_degraded`, `i_bridge_error`, `i_mem_ecc`, `i_security_fault` | 5 | |
| 中断输出 | `irq_link_fatal` … `irq_security_fault` | 5 | chiplet_top 输出 |

### 3.7 `debug_dfx_plane` 接口（NEW）

- JTAG 入口（`jtag_*`），扫描链挂载：HIPI link state、bridge source table snapshot、memory proxy perf counter。
- loopback 控制：`hipi_protocol_loopback_req`, `hipi_remote_loopback_req`（CSR-driven）。
- trace buffer：`trace_trigger_*`, `trace_dout[127:0]`, `trace_valid`。
- error injection：`err_inj_crc`, `err_inj_ecc_single/double`, `err_inj_arq_drop`, `err_inj_mem_ecc`。
- 受 `debug_lock` CSR 保护，量产安全模式默认锁定。

## 4. 三平面架构（PRD FR-5）

### 4.1 Data plane

- 路径：`GPU.io_out_a_0` → `memory_d2d_bridge.tl_a_d_slave` → AXI5 master → `hipi_endpoint_compute` → D2D → `hipi_endpoint_memory` → `memory_proxy_model` → `DRAM_AXI_VIP`，反向 D channel。
- **data plane gating 规则**（PRD FR-5.2、附录 §5.7；**FEAS-05 fix Iter3**：详见 MAS §5.8 link_down_and_timeout_policy）：`hipi_endpoint_compute.LINK_STATE != READY` 时，`memory_d2d_bridge` 必须在 **≤4 core_clk 周期内** 把 `tl_a_ready` 拉低（原 16-cycle 太宽松），source_id 分配在 ≤ 1 cycle 内冻结；in-flight outstanding 按 §5.8 per-category disposition 处理（不允许静默丢失）。

### 4.2 Control / management plane

- 路径：`host_csr_*` → `control_plane_master` → 各子系统 CSR（AXI4-Lite fabric）。
- Boot FSM 控制复位/时钟序列（§6）。
- 配置内容：HIPI profile 参数、bridge window/remap table、memory proxy latency/ECC/throttle、debug lock。

### 4.3 Debug / DFx plane

- 路径：JTAG → `debug_dfx_plane` → 各子系统观测点。
- 默认锁定；非量产模式由 `debug_unlock_token` CSR 解锁（占位，Phase 2 完整规格）。

### 4.4 三平面边界规则（附录 §5.7 表）

| 边界 | 规则 |
|------|------|
| control → data | data plane 使能必须等 HIPI training + memory proxy init + address window 配置完成 |
| debug → data | trace 只观测；error injection/loopback 由 CSR 显式使能 |
| debug → control | debug 可读 link/training/error；量产安全模式锁定或降权 |
| control → debug | firmware/driver 配置 capture trigger / 清错误计数 / 触发 retrain |

## 5. 地址映射（48-bit global，PRD C-02/C-03、附录 §5.6）

| 区间 | 起始（48b hex） | 终止（48b hex） | 用途 | 属性 |
|------|-----------------|-----------------|------|------|
| Global DRAM/HBM | `0x0000_0000_0000` | `0x0000_3FFF_FFFF_FFFF`（暂留，250 GB 意图 = `0x0000_0000_0000..0x0000_0000_3E80_0000`）| 主存 | cacheable 或 streaming |
| Compute CSR window | `0x0000_FF00_0000_0000` | `0x0000_FF00_0000_3FFF` | GPGPU host frontend / perf counter | non-cacheable, strongly ordered |
| HIPI endpoint CSR | `0x0000_FF00_0000_4000` | `0x0000_FF00_0000_7FFF` | link state、training、loopback | non-cacheable |
| Bridge CSR | `0x0000_FF00_0000_8000` | `0x0000_FF00_0000_BFFF` | window/remap table、source/ID table、timeout | non-cacheable |
| Memory proxy CSR | `0x0000_FF00_0000_C000` | `0x0000_FF00_0000_FFFF` | ECC/throttle/latency/error counter | non-cacheable |
| Local window | `0x0000_FE00_0000_0000` | `0x0000_FE00_0000_3FFF` | tile-local scratchpad（如未来扩展）| tile-local |
| Debug trace window | `0x0000_FD00_0000_0000` | `0x0000_FD00_0000_FFFF` | trace buffer dump — **owner: debug_dfx_plane (M06)** (Iter3 Fix 5a，CON-05 CLOSED)；4 KB trace FIFO backed | non-cacheable |

**Window remap**：bridge 内 `addr_window_remap` 由 CSR 配置 `window_base[47:0]` / `window_limit[47:0]`，对 GPGPU 32b `addr[31:0]` 做 base+offset。窗口未命中 → `BRIDGE_DECODE` error（附录 §5.16）。

**ASID 处理**：`io_host_req_bits_host_asid[15:0]` / `_host_kernel_asid[15:0]` 进入 bridge CSR visible tag，作为 security check 输入（PRD REQ-SEC-001）。Phase 1 不实现完整 IOMMU，但 CSR 通路必须留出。

## 6. 复位、时钟、电源序列（PRD FR-5.2、附录 §5.14）

### 6.1 复位序列（boot FSM）

```text
S0 POR_ASSERT:
  all resets active; all clocks gated; data plane disabled.
S1 CLK_STABLE:
  release core_clk / hipi_clk PLL hold; check locked.
S2 DBG_SB_AVAILABLE:
  release debug_dfx_plane reset; sideband controller reset.
  -> HIPI sideband 可用，远端 presence 检测。
S3 HIPI_CFG_NEG:
  通过 sideband 协商 P_Len、CRC/ECC、ARQ、lane profile。
S4 HIPI_TRAINING:
  执行 training/deskew/repair/loopback self-test。
  -> LINK_STATE = READY（成功）或 DEGRADED（部分 lane 不可用）或 ERROR（失败回 S3）。
S5 MEM_PROXY_INIT:
  释放 memory_proxy_model reset；配置 latency/ECC/throttle；memory init done。
S6 BRIDGE_CFG:
  配置 bridge window/remap table/source-ID table depth。
S7 DATA_PLANE_EN:
  释放 bridge reset + GPU reset；data plane 可发请求。
S8 RUN.
```

架构断言 `assert_data_plane_gated_until_ready`：S0..S6 期间 `memory_d2d_bridge.tl_a_ready == 0`。

### 6.2 时钟域

| 域 | 频率 | 来源 | 用途 |
|----|------|------|------|
| `core_clk` | 1000 MHz | on-die PLL（host_clk 倍频） | GPU、bridge、control plane fabric |
| `hipi_logic_clk` | 2000 MHz | on-die PLL（PRD D-02） | HIPI PL/DL/logic PHY（PAIF/CPIF pipeline） |
| `hipi_sb_clk` | 100 MHz（典型） | 独立分频 | sideband + training FSM + JTAG |
| `host_clk` | 行为模型（Phase 1 ~500 MHz 估） | off-chip | host MMIO + host_req/rsp |

### 6.3 CDC 域

下列 CDC 必须在 MAS `cdc_waivers` 中显式列出并由 2ff-sync CBB（`wiki/cbb/fifo-buffer/sync-fifo.md` 或 `2ff-sync`）保护。
**FEAS-04 fix**：原"core_clk ↔ mem_clk 由 HIPI link 本身隔离"的单条 waiver 错误（Phase-1 HIPI 是行为
模型而非真正 CDC isolator）。compute 与 memory 之间数据流的真实 CDC 路径为三处显式跨域：

| 跨域 | 信号类 | 处理 |
|------|--------|------|
| core_clk (1 GHz) ↔ hipi_logic_clk (2 GHz), compute side | bridge ↔ M04 AXI5 5 通道、CSR 配置 | 异步 FIFO（ready/valid），按 `wiki/cbb/fifo-buffer/sync-fifo.md` |
| hipi_logic_clk (compute) ↔ hipi_logic_clk (memory) | D2D bumps (72-lane) | PHY 跨 chiplet，由 M05 elec_phy_model + PHY CDR 隔离，不在 RTL 内做 CDC |
| hipi_logic_clk (2 GHz) ↔ mem_clk (1 GHz), memory side | M11 AXI5 master ↔ M12 AXI slave | 异步 FIFO 在 M12 输入侧 |
| core_clk ↔ hipi_sb_clk | link_state、irq_link、debug trigger、boot_fsm_state[3:0] | 2ff-sync 单比特 + 多比特握手 |
| host_clk ↔ core_clk | host_req/rsp、host_csr、irq 聚合 | 异步 FIFO + 2ff-sync |
| host_clk ↔ hipi_sb_clk | boot_fsm_state CSR visibility（CON-07 fix，原 false_path）| 4-entry handshake + 2ff-sync |
| hipi_logic_clk ↔ hipi_sb_clk | sideband ↔ data link 控制位 | 2ff-sync |


## 7. 电源与时钟树（NFR-1、附录 §5.12）

- `core_clk` 全 chiplet 分布；门控由 `control_plane_master.cgpu_clk_en/bridge_clk_en` 控制。
- `hipi_logic_clk` 仅在 HIPI endpoint 区域；门控 `hipi_clk_en`，在 link 长时间 DOWN 时可关。
- Phase 1 不引入多电压域或 power gating（保留电源开关点占位）。
- 低功耗状态 U1/U2 由 HIPI link layer 控制（附录 §5.12 表）；进入退出由 sideband 触发，期间 `core_clk` 可降频但 `hipi_sb_clk` 必须保活。

## 8. IO ring / 封装（PRD FR-3、附录 §5.4）

### 8.1 2.5D profile

- bumps 集中在 chiplet 南边（面向 interposer 上的 memory chiplet），形成 main D2D macro。
- sideband bumps 单独成组，可位于四角；Phase 1 行为模型不约束精确 bumpmap。

### 8.2 IO ring 草图（MAS `io_ring` 字段基础）

| side | pads（信号集合） |
|------|------------------|
| N | `host_clk`, `por_n`, `jtag_*`, `io_host_req_*`, `io_host_rsp_*`, `host_csr_*`, `irq_*` |
| S | `hipi_tx_p/n[71:0]`, `hipi_rx_p/n[71:0]`, `hipi_sideband_*`, `hipi_clk_p/n` |
| E | `core_clk_p/n`, PLL 电源/模拟 ref、test pads（带出厂） |
| W | 电源/地、`io_inst_cnt_*` 观测、`io_status_link_state`、spare GPIO |

精确 pad list 由 MAS `pad_list` 字段与 PD 阶段细化。

## 9. IP 列表（frozen vs new）

| IP / 模块 | 类别 | 路径 / 来源 | RTL 是否新写 |
|-----------|------|-------------|---------------|
| `GPU` (compute tile) | FROZEN | `designs/chiplet/rtl/gpgpu/top/GPU.sv` | 否（黑盒集成） |
| `SM_wrapper` | FROZEN（GPU 子模块） | `designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv` | 否 |
| `Scheduler` (L2) | FROZEN（GPU 子模块） | `designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv` | 否 |
| `DRAM_AXI_VIP` | FROZEN | `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv` | 否（包在 memory_proxy_model 内） |
| `memory_d2d_bridge` | NEW | 新写（MAS 阶段细化） | 是 |
| `hipi_endpoint_compute` | NEW | 新写（参考 `wiki/protocols/HIPI_protocol_summary.md` + GB/T 46280.2/3） | 是 |
| `hipi_endpoint_memory` | NEW | 镜像 compute 端 | 是 |
| `hipi_elec_phy_model` | NEW（行为模型） | 新写（不 signoff） | 是 |
| `memory_proxy_model` | NEW | 新写（包 DRAM_AXI_VIP） | 是 |
| `control_plane_master` | NEW | 新写 | 是 |
| `debug_dfx_plane` | NEW | 新写 | 是 |
| `chiplet_top` | NEW（system top） | 新写 | 是 |
| `memory_chiplet_top` | NEW（system top） | 新写 | 是 |
| CBB `sync-fifo` / `2ff-sync` | reuse | `wiki/cbb/fifo-buffer/sync-fifo.md` | 否 |
| CBB `clock-gate` | reuse | `wiki/cbb/clock-reset/clock-gate.md`（如已存在） | 否 |

## 10. KPI 可追溯性（PRD §2 → ARCH）

| PRD KPI | ARCH 落点 | 验证手段（在 MAS verif_plan_seed 中扩展） |
|---------|-----------|------------------------------------------|
| Core ≥ 1000 MHz | §6.2 `core_clk` | OpenSTA post-synth WNS ≥ 0 |
| HIPI logic-PHY ≥ 2000 MHz | §6.2 `hipi_logic_clk` | HIPI behavioral model timing |
| Local mem BW ≥ 128 GB/s | §3.3 bridge width_adapter（8×128b/beat） | microbench `aligned 128B read stream` |
| Bridge utilization ≥ 60% peak | §3.3 outstanding_tracker / source_id_table | microbench `mixed IFetch + data stream` |
| Area ≤ 20 mm² | §9 IP list（GPGPU + bridge + HIPI PL/DL/sideband/CSR；不含 PHY 模拟）| Yosys synth area report |
| Power ≤ 30 W | §9 IP list（typical corner） | Yosys synth power report |
| D2D BER ≤ 1e-15 | §3.4 HIPI CRC/ARQ | HIPI error-injection regression |
| DRAM read/write 100% | §3.5 memory_proxy_model + DRAM_AXI_VIP | memory scoreboard L0–L3 |

## 11. ARCH 验收 checklist

- [x] 子系统清单覆盖 PRD §3 FR-1..FR-6（§2）
- [x] block diagram 标注 frozen / new（§2.1）
- [x] 接口信号名与 frozen RTL 端口严格对齐（§3.2 = `GPU.sv:82-131`；§3.5 = `DRAM_AXI_VIP.sv:40-81`）
- [x] clock/reset 域定义（§6.2、§6.3）
- [x] address map 48-bit（§5）
- [x] 电源/时钟树（§7）
- [x] IO ring 草图（§8）
- [x] IP list 标注 frozen vs new（§9）
- [x] KPI 追溯到 PRD §2（§10）
- [x] 三平面分离（§4，PRD FR-5）
- [x] boot/复位序列含 data plane gating 断言（§6.1，PRD FR-5.2、附录 §5.14）
- [x] C-01..C-06 处理方案在 bridge / proxy 处可见（§3.3、§3.5、§5、§9）

## 12. 与 PRD 的一致性 / 新发现的冲突

PRD §7 已记录 C-01..C-06。本 ARCH 阶段在 frozen RTL 与 PRD 意图之间未发现新的 HIGH+ 冲突。下列属于 ARCH 阶段首次明确的**工程约束**（非冲突，但需 MAS 阶段关注）：

| ID | 描述 | 影响 |
|----|------|------|
| E-01 | `io_out_a_0_bits_spike_info_pc/vaddr` 与 `io_inst_cnt_{0,1}` 在 bridge 中没有明确语义；按 frozen RTL 行为原样接出（不消费、不修改）。 | bridge 透传这些位到 debug trace；MAS datapath 必须显式标注 |
| E-02 | `io_cycle_cnt[19:0]` 是 GPGPU 输入；chiplet_top 必须由 `core_clk` 计数器驱动。 | control_plane_master 提供该计数器 |
| E-03 | `io_icache_invalidate` 是 GPGPU 输入；由 control_plane_master 在 host CSR 触发 flush 时驱动。 | MAS control reg 必须含此触发位 |
| E-04 | `io_host_req_bits_host_asid[15:0]` 与 `_host_kernel_asid[15:0]` 同时存在；ARCH 仅记录两者进入 bridge 作为 security tag，Phase 1 不区分语义。 | MAS 阶段或后续阶段需澄清两者语义差异 |
| E-05 | HIPI `PAIF=768b` profile 是附录 §3.3 的"实现 profile"，非 GB/T 46280 唯一标准值。 | MAS 必须把 PAIF width 列为参数；Phase 2 评估其他 profile |

无新增 HIGH+ 阻塞冲突；PRD C-01..C-06 处理方案在本 ARCH 中已闭环。

## 13. 开放问题（MAS 之前需用户确认，若任何 → 不阻塞 ARCH gate）

| Q | 描述 | 默认假设（如未答） |
|---|------|--------------------|
| Q1 | 是否接受 `hipi_logic_clk` 由 on-die PLL 生成 2 GHz（vs. 外供）？ | on-die PLL |
| Q2 | 是否接受 48-bit global address（vs. 64-bit）？ | 48-bit（覆盖 250 GB 意图且与附录 §5.6 一致） |
| Q3 | `compute_tile_contract`（NPU 占位）是否在 Phase 1 MAS 中显式留接口？ | 是，仅留接口空壳 |
| Q4 | 是否同意 host CSR 通过独立 AXI4-Lite fabric（与 data plane AXI5 物理隔离）？ | 是 |

如以上默认假设可接受，可在 ARCH gate 直接确认；MAS 阶段将按此假设派生。
