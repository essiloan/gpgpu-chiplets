---
title: Chiplet AI 推理加速系统 — 微架构规格 (MAS)
design_name: chiplet
top_module: chiplet_top
target_freq_mhz: 1000
target_pdk: asap7
parent_spec:
  - ../spec/ARCH/arch_doc.md
  - ../spec/ARCH/data_flow.md
  - ../spec/ARCH/workflow.md
  - ../spec/PRD/PRD.md
  - ../spec/idea/parsed_idea.json
frozen_rtl_blackbox:
  - designs/chiplet/rtl/gpgpu/top/GPU.sv
  - designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv
  - designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv
  - designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv
status: complete
created: 2026-07-07
---

# Chiplet AI 推理加速系统 — 微架构规格 (MAS)

> 本文是 `bba-architect` 流水线的最终产物，下游 `bba-guru-rtl` 直接消费本文件 +
> `mas.json` + `module_tree.md` + `fsm/*` + `datapath/*` + `verif_plan_seed.md` +
> `dft_plan_seed.md`。所有信号名、位宽、时钟域必须与本文 `§接口契约` 一致；
> conflicts 以 PRD §7 / arch_doc §12 为准。

## 0. 与 `mas.json` 的关系

本文件是人类可读的 canonical MAS；`mas.json` 是机器可读的 normalized view，
schema 为 `.claude/schemas/mas.schema.json`。两者冲突时以 `mas.json` 为准
（由 IC_ADAPTER step 在 handoff 前生成；freshness hash 写在 `outputs[]/inputs[]`）。

## 1. 顶层与组织

### 1.1 系统顶层

| Top module | 角色 |
|------------|------|
| `chiplet_top`        | compute chiplet 顶层（主顶层，本 MAS 的 `top_module`） |
| `memory_chiplet_top` | memory chiplet 顶层（与 compute 通过 D2D bumps 互联）|

两个顶层在 MAS 中并列定义；`mas.json.top_module = chiplet_top`。两个 chiplet
在物理上通过 2.5D interposer 上 HIPI bumps 互联（§8 IO ring）。

### 1.2 RTL 复用边界 — 强制约束

| 路径 | 状态 | RTL guru 处理方式 |
|------|------|-------------------|
| `designs/chiplet/rtl/gpgpu/top/GPU.sv` | FROZEN | **黑盒实例化**；不许改名、不许截位、不许重新生成 |
| `designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv` | FROZEN (GPU 子模块) | 由 GPU.sv 内部实例化，不直接挂接 |
| `designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv` | FROZEN (GPU 子模块) | 同上 |
| `designs/chiplet/rtl/gpgpu/L2cache/SourceA.sv` | FROZEN (GPU 子模块) | 同上 |
| `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv` | FROZEN | 在 `memory_proxy_model` 内黑盒实例化 |

> **DIRECTIVE TO `bba-guru-rtl`**：上述 frozen 文件出现在 `file_list.f`
> 中**仅作为黑盒**；不允许在 `rtl/` 下创建它们的同名副本或修改版本。
> `bb-check-cdc` / `bb-parse-ast` 必须能确认 frozen 模块端口未在 wrapper 外被改动。

### 1.3 模块清单（与 `module_tree.md` 一致，详见该文件）

13 个 L1 模块（M00..M13），其中：
- 2 个 frozen 黑盒（M02 GPU、M13 DRAM_AXI_VIP）
- 1 个 future 占位（M07 compute_tile_contract）
- 10 个 new IP（M01, M03, M04, M05, M06, M10, M11, M12，及其子模块）

## 2. 接口契约 — signal-level

> 端口名与 frozen RTL 严格对齐（`GPU.sv:82-131`、`DRAM_AXI_VIP.sv:34-81`）。
> 时序 / 反压规则见 `data_flow.md`。

### 2.1 `chiplet_top` 端口（system top）

| 方向 | 信号 | 宽度 | 时钟域 | reset | 说明 |
|------|------|------|--------|-------|------|
| in  | `host_clk`                  | 1   | host_clk      | — | off-chip host clock (Phase 1 behavioral ~500 MHz) |
| in  | `core_clk_p/n`              | 1+1 | —             | — | 1 GHz PLL ref (差分) |
| in  | `hipi_clk_p/n`              | 1+1 | —             | — | 2 GHz HIPI logic-PHY ref |
| in  | `por_n`                     | 1   | async         | — | power-on reset, async active-low |
| in  | `jtag_tck/tms/tdi/trst_n`   | 4   | jtag_tck (=hipi_sb_clk 复用) | hipi_sb_rst_n | JTAG debug plane entry |
| out | `jtag_tdo`                  | 1   | jtag_tck      | — | |
| in  | `io_host_req_*` (透传 GPU 端口集合) | 见 §2.2 | host_clk | host_rst_n | host_req 输入信号 bundle，逐位透传给 GPU |
| out | `io_host_rsp_*`             | 见 §2.2 | host_clk | host_rst_n | host_rsp 输出 |
| in/out | `hipi_tx_p/n[71:0]`, `hipi_rx_p/n[71:0]` | 72+72 | hipi_logic_clk | hipi_rst_n | D2D bumps (2.5D) |
| in/out | `hipi_sideband_*`        | —   | hipi_sb_clk   | hipi_sb_rst_n | sideband低速通道，training 前可用 |
| out | `irq_link_fatal`            | 1   | host_clk      | host_rst_n | sticky until CSR clear |
| out | `irq_link_degraded`         | 1   | host_clk      | host_rst_n | |
| out | `irq_bridge_error`          | 1   | host_clk      | host_rst_n | bridge TIMEOUT / DECODE |
| out | `irq_mem_ecc`               | 1   | host_clk      | host_rst_n | |
| out | `irq_security_fault`        | 1   | host_clk      | host_rst_n | **Fix 5b (CON-06 CLOSED)**: driven by `memory_d2d_bridge` when `tl_a_address` falls outside `WIN_BASE..WIN_BASE+WIN_LIMIT` and `tl_a_opcode ∈ {Get, PutFull, PutPartial, Arithmetic, Logical}`. Sets sticky `BRIDGE_ERROR_STATUS[SECURITY_FAULT]=1` (bit 4). NOT a reserved tie-off — always has a real driver |
| out | `io_status_link_state[2:0]` | 3   | host_clk      | host_rst_n | 0=DOWN,1=TRAINING,2=READY,3=DEGRADED,4=ERROR |

### 2.2 GPGPU compute tile（FROZEN — 严格按 `GPU.sv:82-131`）

> RTL guru 必须**逐端口实例化** `module GPU` —— 端口名、位宽、方向不允许任何改动。

| 类别 | 端口 | 方向 | 宽度 |
|------|------|------|------|
| clock/reset | `clock`                         | in  | 1 (= core_clk) |
|              | `reset`                         | in  | 1 (= core_rst_n 反相后) |
| host req     | `io_host_req_ready`             | out | 1 |
|              | `io_host_req_valid`             | in  | 1 |
|              | `io_host_req_bits_host_wg_id`           | in | 32 |
|              | `io_host_req_bits_host_num_wf`          | in | 4 |
|              | `io_host_req_bits_host_wf_size`         | in | 6 |
|              | `io_host_req_bits_host_start_pc`        | in | 32 |
|              | `io_host_req_bits_host_kernel_asid`     | in | 16 |
|              | `io_host_req_bits_host_kernel_size_3d_0/1/2` | in | 11 each |
|              | `io_host_req_bits_host_csr_knl`         | in | 32 |
|              | `io_host_req_bits_host_vgpr_size_total` | in | 11 |
|              | `io_host_req_bits_host_sgpr_size_total` | in | 12 |
|              | `io_host_req_bits_host_lds_size_total`  | in | 18 |
|              | `io_host_req_bits_host_vgpr_size_per_wf`| in | 11 |
|              | `io_host_req_bits_host_sgpr_size_per_wf`| in | 12 |
|              | `io_host_req_bits_host_pds_size_per_wf` | in | 18 |
|              | `io_host_req_bits_host_pds_baseaddr`    | in | 32 |
|              | `io_host_req_bits_host_gds_baseaddr`    | in | 32 |
|              | `io_host_req_bits_host_gds_size_total`  | in | 32 |
|              | `io_host_req_bits_host_asid`             | in | 16 |
| host rsp     | `io_host_rsp_ready`             | in  | 1 |
|              | `io_host_rsp_valid`             | out | 1 |
|              | `io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id` | out | 32 |
| A channel    | `io_out_a_0_ready`              | in  | 1 (bridge 驱动) |
|              | `io_out_a_0_valid`              | out | 1 |
|              | `io_out_a_0_bits_opcode`        | out | 3 |
|              | `io_out_a_0_bits_size`          | out | 7 |
|              | `io_out_a_0_bits_source`        | out | 16 |
|              | `io_out_a_0_bits_address`       | out | 32 |
|              | `io_out_a_0_bits_mask`          | out | 128 |
|              | `io_out_a_0_bits_data`          | out | 1024 |
|              | `io_out_a_0_bits_param`         | out | 3 |
|              | `io_out_a_0_bits_spike_info_pc`     | out | 32 (E-01: bridge 透传到 debug trace) |
|              | `io_out_a_0_bits_spike_info_vaddr`  | out | 32 (E-01) |
| D channel    | `io_out_d_0_ready`              | out | 1 (bridge 驱动) |
|              | `io_out_d_0_valid`              | in  | 1 |
|              | `io_out_d_0_bits_opcode`        | in  | 3 |
|              | `io_out_d_0_bits_size`          | in  | 7 |
|              | `io_out_d_0_bits_source`        | in  | 16 |
|              | `io_out_d_0_bits_data`          | in  | 1024 |
|              | `io_out_d_0_bits_param`         | in  | 3 |
| auxiliary    | `io_inst_cnt_0`, `io_inst_cnt_1`| out | 32 each |
|              | `io_cycle_cnt`                  | in  | 20 (E-02: 由 control_plane_master 计数器驱动) |
|              | `io_icache_invalidate`          | in  | 1  (E-03: 由 host CSR 触发) |

**架构约束（PRD FR-1.3）**：`io_out_a_0_*` 与 `io_out_d_0_*` **唯一**接到
`memory_d2d_bridge.tl_a_d_slave`，禁止 SM 旁路直连 HIPI。

### 2.3 `memory_d2d_bridge`（M03）

> **方向约定（CON-01 fix）**：本节所有 `tl_*` 端口方向**统一以 bridge 模块自身视角**标注
> （即 `"out" = bridge 输出 / 外部输入`，与 RTL `module memory_d2d_bridge` 的 `output`/`input`
> 关键字一致）。这同时匹配 `mas.json.modules[name=memory_d2d_bridge].interface.ports[]` 的
> `direction` 字段，且与 frozen `GPU.sv:109-126` 的 GPU 端口极性互补（bridge 输出对应 GPU
> 输入，bridge 输入对应 GPU 输出）：
> - bridge 输出：`tl_a_ready`（→ GPU `io_out_a_0_ready`，GPU.sv:109 `input`）
> - bridge 输入：`tl_a_valid/opcode/size/source/address/mask/data/param/spike_info_*`（← GPU `io_out_a_0_*` 输出）
> - bridge 输入：`tl_d_ready`（← GPU `io_out_d_0_ready`，GPU.sv:120 `output`，bridge 采样 GPU 的 ready）
> - bridge 输出：`tl_d_valid/opcode/size/source/data/param`（→ GPU `io_out_d_0_*`，GPU.sv:121-126 `input`）
>
> RTL guru 在生成 `memory_d2d_bridge.sv` 时必须按本约定声明 `input`/`output`；`bb-check-cdc` 与
> `bb-parse-ast` 在 RTL 完成后必须验证 bridge 与 GPU 端口极性严格互补。

| 方向 | 信号 | 宽度 | 时钟域 | 说明 |
|------|------|------|--------|------|
| in  | `core_clk`, `reset_n`           | 1+1 | core_clk | core domain |
| in  | `csr_*` (AXI4-Lite subset)      | —   | core_clk | from M01b csr_decoder_router |
| out | `irq_bridge_error`              | 1   | core_clk | |
| **TL-like slave (consumer of GPU.io_out_a_0 / producer of GPU.io_out_d_0)** |||||
| out | `tl_a_ready`                    | 1   | core_clk | drives GPU.io_out_a_0_ready |
| in  | `tl_a_valid`                    | 1   | core_clk | |
| in  | `tl_a_opcode[2:0]`, `tl_a_size[6:0]`, `tl_a_source[15:0]`, `tl_a_address[31:0]`, `tl_a_mask[127:0]`, `tl_a_data[1023:0]`, `tl_a_param[2:0]`, `tl_a_spike_info_pc[31:0]`, `tl_a_spike_info_vaddr[31:0]` | — | core_clk | per GPU.sv A channel |
| in  | `tl_d_ready`                    | 1   | core_clk | from GPU.io_out_d_0_ready |
| out | `tl_d_valid`, `tl_d_opcode[2:0]`, `tl_d_size[6:0]`, `tl_d_source[15:0]`, `tl_d_data[1023:0]`, `tl_d_param[2:0]` | — | core_clk | per GPU.sv D channel. **`tl_d_param` footnote (Iter3 Fix 1)**: frozen GPU SinkD.sv does NOT decode `tl_d_param[0]` as a transaction-error flag; bridge MAY emit `tl_d_param[0]=1` ONLY as poison/completion-only (release source_id slot) — see §5.7 bridge_error_policy |
| **AXI5 master (toward M04 hipi_endpoint_compute)** |||||
| out | `axi_aw_valid`, `axi_aw_addr[47:0]`, `axi_aw_id[7:0]`, `axi_aw_len[7:0]`, `axi_aw_size[2:0]`, `axi_aw_burst[1:0]` | — | core_clk | 48b global address |
| in  | `axi_aw_ready`                  | 1   | core_clk | |
| out | `axi_w_valid`, `axi_w_data[127:0]`, `axi_w_strb[15:0]`, `axi_w_last` | — | core_clk | 1024b 拆 8×128b beat (C-05) |
| in  | `axi_w_ready`                   | 1   | core_clk | |
| in  | `axi_b_valid`, `axi_b_resp[1:0]`, `axi_b_id[7:0]` | — | core_clk | |
| out | `axi_b_ready`                   | 1   | core_clk | |
| out | `axi_ar_valid`, `axi_ar_addr[47:0]`, `axi_ar_id[7:0]`, `axi_ar_len[7:0]`, `axi_ar_size[2:0]`, `axi_ar_burst[1:0]` | — | core_clk | |
| in  | `axi_ar_ready`                  | 1   | core_clk | |
| in  | `axi_r_valid`, `axi_r_data[127:0]`, `axi_r_resp[1:0]`, `axi_r_last`, `axi_r_id[7:0]` | — | core_clk | |
| out | `axi_r_ready`                   | 1   | core_clk | |

**关键算法（与 arch_doc §3.3 一致）**：
- 地址扩展 (C-03)：`addr_global[47:0] = window_base[47:0] + zero_extend(addr_local[31:0])`
- source/ID remap (C-04)：`source_id_table` 16b source → 8b AXI ID；满则 `tl_a_ready=0`
- 宽度拆分 (C-05)：1024b WDATA → 8×128b beat；mask 128b → 8×16b `w_strb`
- timeout：每表项独立 counter，超阈值 → `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1` (sticky)、`irq_bridge_error=1`、emit poison D beat (`tl_d_opcode=AccessAck, tl_d_param[0]=1`) 释放 source_id slot（详见 §5.7 bridge_error_policy；旧 R-05 已被取代）

### 2.4 `hipi_endpoint_compute`（M04，与 `hipi_endpoint_memory` M11 对称）

| 子层 | 上层接口 | 下层接口 | 时钟域 |
|------|----------|----------|--------|
| `hipi_protocol_layer` (M04a) | 接 bridge AXI5 master（128b data granule, P_Len=256b, CN=5b）| PAIF (`PAIF_WIDTH` parameter, default 768=3×256) | hipi_logic_clk |
| `hipi_link_layer` (M04b)      | PAIF | CPIF | hipi_logic_clk |
| `hipi_logic_phy` (M04c)       | CPIF | elec_phy ( bumps `hipi_tx/rx[71:0]` ) | hipi_logic_clk + hipi_sb_clk |
| `hipi_csr` (M04d)             | CSR (AXI4-Lite subset via M01b) | internal | hipi_sb_clk |

**LINK_STATE CSR（PRD FR-3.3）**：
```
LINK_STATE[2:0]: 0=DOWN, 1=TRAINING, 2=READY, 3=DEGRADED, 4=ERROR (5..7 reserved)
```
架构断言（FEAS-05 fix，详见 §5.8 link_down_and_timeout_policy）：`LINK_STATE != READY` 时，`memory_d2d_bridge.tl_a_ready` 必须 **≤ 4 core_clk 周期内** 变 0（原 16 周期不够 conservative，Iter3 改为 4）；source_id 分配必须在 1 cycle 内冻结。

### 2.5 `hipi_elec_phy_model`（M05，行为模型）

- bumps：`hipi_tx_p/n[71:0]`、`hipi_rx_p/n[71:0]`、`hipi_sideband_*`
- **不在 Phase 1 做电气 signoff**（PRD §1、arch_doc §1.2）
- 行为模型必须支持：lane reversal、lane repair、scramble/descramble、deskew、loopback

### 2.6 `memory_proxy_model`（M12，包 DRAM_AXI_VIP）

| 方向 | 信号 | 宽度 | 时钟域 | 说明 |
|------|------|------|--------|------|
| AXI4 slave（接 memory 端 HIPI endpoint 的 AXI5 master） | `s_axi_*` 5 通道 | data 1024b, strb 128b, id 8b, addr 48b（外层）/ 28b（VIP 内部）| mem_clk | 详见 §2.7 DRAM_AXI_VIP 端口 |
| 配置 CSR | `cfg_read_latency[15:0]`, `cfg_write_latency[15:0]`, `cfg_error_inject`, `cfg_thermal_throttle_pct[6:0]`, `cfg_ecc_enable` | — | mem_clk | 默认 read=50, write=20 |
| 中断/状态 | `irq_mem_ecc_corrected`, `irq_mem_ecc_fatal`, `status_mem_init_done` | — | mem_clk | |

**M12a `axi_burst_reshape` 子模块（替代旧 C-01 fixup，FEAS-01 fix）**：把 bridge 发出的
8×128b AXI5 burst（`len=7, size=4, data=128b`） reshape 为 VIP 原生支持的单 beat 1024b 事务
（`len=0, size=7, data=1024b`），8 个 128b beat 内部缓冲后用单 beat 写入 VIP；反之读路径
将 VIP 的单 beat 1024b 响应 reshape 回 8×128b beat 流回 bridge。

#### 2.6.1 AXI burst contract — bridge↔HIPI 与 proxy↔VIP（CON-02 fix）

| 段 | beat 数 × beat 宽度 | `axlen` | `axsize` | `axburst` | 备注 |
|----|---------------------|---------|----------|-----------|------|
| **bridge ↔ HIPI endpoint (compute, M04)** | 8 × 128 b | `len=7` | `size=4` (16B/beat) | INCR (`2'b01`) | 每个 cache line (1024b) 拆为 8 个 128b beat；与 `BEAT_PER_LINE=8` 一致 |
| **HIPI endpoint ↔ bumps ↔ HIPI endpoint (D2D)** | (PAIF 768b=3×256b=6×128b Flit；link 层重新打包，对上层不可见) | — | — | — | `P_LEN=256`, `CN_WIDTH=5`，详见 §2.4 |
| **memory_proxy ↔ DRAM_AXI_VIP (M12)** | **1 × 1024 b（单 beat）** | `len=0` | `size=7` (128B/beat) | INCR (`2'b01`) | 由 M12a `axi_burst_reshape` 把 8×128b 合并；VIP 的 `aw_size` 字段实际上**不被 VIP 使用**（仅写入 `wr_txn.size`，不参与地址增量、beat 计数或 strb），但仍按 AXI 规范驱动 `size=7` 以满足 protocol checker |

**M12a `axi_burst_reshape` 工作原理**：
- 写路径：proxy 持有 8 个 128b `w_data` beat + 8×16b `w_strb`，组合为 1024b `w_data` + 128b
  `w_strb`，以 `aw_len=0, aw_size=7, w_last=1` 单 beat 写入 VIP；VIP 行为验证见
  `verif_plan_seed.md L0-M12-006`。
- 读路径：proxy 以 `ar_len=0, ar_size=7` 向 VIP 请求单 beat；VIP 返回 `r_last=1` 的 1024b
  `r_data`；proxy 把它拆为 8×128b beat 流回 HIPI endpoint，`r_last` 在第 8 个 beat 拉高。
- `axlen`/`axsize` 翻译关系固定（不需要 CSR 开关）：bridge 侧 `len=7, size=4` ↔ proxy 侧 `len=0, size=7`。
- **删除 `cfg_axsize_fixup_en` 配置位与 R-03 规则**（FEAS-01 fix）；VIP 的 `aw_size`/`ar_size`
  功能上被忽略，但 M12a 仍驱动 `size=7` 以兼容 AXI protocol checker。

**L0-M12-006: burst_contract_match**（详见 verif_plan_seed.md）：bridge 端发 `len=7, size=4` 的
cache line 读/写，proxy 端必须向 VIP 呈现 `len=0, size=7`，且 `r_last`/`w_last` 在每边按
上述 contract 在 8 个 beat（bridge 侧）或 1 个 beat（VIP 侧）后正确拉高。

### 2.7 `DRAM_AXI_VIP`（M13，FROZEN — 严格按 `DRAM_AXI_VIP.sv:34-81`）

| 方向 | 端口 | 宽度 | 备注 |
|------|------|------|------|
| in  | `clk`, `rst_n`                  | 1+1 | mem_clk |
| in  | `aw_valid`, `aw_addr`, `aw_id`, `aw_len`, `aw_size`, `aw_burst` | 1 / ADDR_WIDTH(=28) / 8 / 8 / 3 / 2 | **M12a 始终驱动 `aw_len=0, aw_size=7`（FEAS-01 fix）；VIP 内部不使用 `aw_size`，但按 AXI 规范驱动以满足 protocol checker** |
| out | `aw_ready`                      | 1   | |
| in  | `w_valid`, `w_data`, `w_strb`, `w_last` | 1 / 1024 / 128 / 1 | 单 beat 1024b 写入 |
| out | `w_ready`                       | 1   | |
| out | `b_valid`, `b_resp`, `b_id`     | 1 / 2 / 8 | |
| in  | `b_ready`                       | 1   | |
| in  | `ar_valid`, `ar_addr`, `ar_id`, `ar_len`, `ar_size`, `ar_burst` | 1 / 28 / 8 / 8 / 3 / 2 | 同 aw，`ar_len=0, ar_size=7` |
| out | `ar_ready`                      | 1   | |
| out | `r_valid`, `r_data`, `r_resp`, `r_last`, `r_id` | 1 / 1024 / 2 / 1 / 8 | VIP `r_last` 在 `beat_count==ar_len` 时拉高；M12a 在单 beat 模式下即第一个 beat |
| in  | `r_ready`                       | 1   | |
| out | `mem_ready`, `mem_usage[31:0]`  | 1 / 32 | |

**VIP 默认参数**：DATA_WIDTH=1024, STRB_WIDTH=128, ID_WIDTH=8, MEM_SIZE_B=256 MB（C-02：
意图字段 250 GB 由 M12b addr_decode_48to28 在 VIP 之外处理）。

**VIP 行为事实**（FEAS-01 评审结论）：`DRAM_AXI_VIP.sv:280-360` 中 `wr_txn.size`/`rd_txn.size`
仅存储不消费；地址增量使用 `DATA_WIDTH/8 = 128`、beat 计数使用 `len+1`、strb 应用使用 `w_strb`。
因此 `aw_size`/`ar_size` 对 VIP 功能无影响；M12a 仍按 AXI 规范驱动 `size=7`。

### 2.8 `control_plane_master`（M01）

| 方向 | 信号 | 宽度 | 时钟域 |
|------|------|------|--------|
| in  | `host_csr_*` (AXI4-Lite subset) | — | host_clk |
| out | `gpugpu_reset_n`, `bridge_reset_n`, `hipi_reset_n`, `mem_proxy_reset_n` | 4 | 各对应域 |
| out | `cgpu_clk_en`, `bridge_clk_en`, `hipi_clk_en`, `mem_clk_en` | 4 | 各对应域 |
| in  | `i_link_fatal`, `i_link_degraded`, `i_bridge_error`, `i_mem_ecc`, `i_security_fault` | 5 | 来源域 |
| out | `irq_link_fatal`..`irq_security_fault` | 5 | host_clk |
| out | `io_cycle_cnt[19:0]` | 20 | core_clk (drives GPU.io_cycle_cnt, E-02) |
| out | `io_icache_invalidate` | 1 | core_clk (drives GPU.io_icache_invalidate, E-03) |
| out | `boot_fsm_state[3:0]` | 4 | host_clk (CSR visible) |

### 2.9 `debug_dfx_plane`（M06）

| 方向 | 信号 | 宽度 | 时钟域 |
|------|------|------|--------|
| in  | `jtag_tck/tms/tdi/trst_n` | 4 | jtag_tck |
| out | `jtag_tdo` | 1 | jtag_tck |
| in/out | per-subsystem scan chains | — | 各 |
| out | `trace_trigger_*`, in `trace_dout[127:0]`, `trace_valid` | — | hipi_sb_clk |
| out | `err_inj_crc`, `err_inj_ecc_single/double`, `err_inj_arq_drop`, `err_inj_mem_ecc` | 5 | 来源域 |
| in  | `debug_unlock_token` (CSR) | — | host_clk | 受 `debug_lock` CSR 保护 |

### 2.10 `compute_tile_contract`（M07，FUTURE 占位）

仅声明接口端口（不实现），便于 Phase 4 替换 GPGPU：

| 方向 | 信号 | 宽度 |
|------|------|------|
| in  | `clock`, `reset`               | 1+1 |
| in/out | `tl_a_*` / `tl_d_*`          | 同 §2.3 bridge 端 |
| in/out | `csr_*`                      | AXI4-Lite |
| out | `irq_compute_error`            | 1 |

`bba-guru-rtl` 仅写 module 端口声明与 `ifndef` 防呆；行为为 `initial $error("compute_tile_contract not implemented in Phase 1")`。

## 3. 时钟域与 reset 矩阵

### 3.1 clock_domains（与 arch_doc §6.2、parsed_idea.json 一致）

| name | freq_mhz | source | 用途 |
|------|----------|--------|------|
| `core_clk`      | 1000 | on-die PLL（host_clk 倍频，PRD D-01/decision Q1）| GPU、bridge、control plane fabric |
| `hipi_logic_clk`| 2000 | on-die PLL（PRD D-02） | HIPI PL/DL/logic PHY（PAIF/CPIIF pipeline） |
| `hipi_sb_clk`   | 100  | 独立分频 | sideband + training FSM + JTAG (=jtag_tck) |
| `mem_clk`       | 1000 | 独立分频（与 core_clk 同频不同相） | memory proxy / DRAM VIP |
| `csr_clk`       | 500  | host_clk 分频 | host CSR / AXI4-Lite fabric |
| `host_clk`      | 500  | off-chip (行为模型) | host MMIO + io_host_req/rsp |

> 在 `mas.json.clock_domains` 中，`csr_clk` 与 `host_clk` 频率相同但来源不同，
> 视作两个独立域，因此 CDC 仍需保护。

### 3.2 reset_domains

| name | 来源 | 域 |
|------|------|----|
| `core_rst_n`   | `control_plane_master` (release in S7) | GPU, bridge, M01 core_clk 部分 |
| `hipi_rst_n`   | `control_plane_master` (release after S4 training) | M04, M05, M11 |
| `hipi_sb_rst_n`| `control_plane_master` (release in S2) | M04c sideband, M06 |
| `mem_rst_n`    | `control_plane_master` (release in S5) | M12, M13 |
| `csr_rst_n`    | `control_plane_master` (release in S1) | M01 host_clk 部分 |
| `por_n`        | off-chip | async 全域 |

### 3.3 CDC 矩阵 — 必须由 CBB 保护（写入 `cdc_waivers[]`）

> **FEAS-04 fix**：原 `core_clk ↔ mem_clk` 单条 waiver（"HIPI link itself isolates CDC"）
> 错误——Phase-1 HIPI 是行为模型不是真正 CDC isolator。改为枚举**三处**显式跨域，每处都有
> 明确 CBB 实例。bridge 与 memory chiplet 之间数据流的真实 CDC 路径为：
> `core_clk(1 GHz) → hipi_logic_clk(2 GHz) → D2D bumps → hipi_logic_clk(2 GHz) → mem_clk(1 GHz)`，
> 三处 CDC 由本表逐条覆盖。

| from_clk | to_clk | 信号类 | CBB | justification |
|----------|--------|--------|-----|---------------|
| `core_clk` (1 GHz, compute) | `hipi_logic_clk` (2 GHz, compute) | bridge ↔ M04 AXI5 5 通道 + CSR 配置 | `sync-fifo` (async FIFO, ready/valid) | **FEAS-04 crossing #1**：compute 侧 bridge 与 hipi_protocol_layer 跨频异步 FIFO |
| `hipi_logic_clk` (compute) | `hipi_logic_clk` (memory) | D2D bumps (`hipi_tx/rx_p/n[71:0]`) | bumps 本身 | **FEAS-04 crossing #2**：D2D bumps 是 PHY 跨 chiplet，由 M05 elec_phy_model + PHY CDR 隔离，不在 RTL 内做 CDC |
| `hipi_logic_clk` (2 GHz, memory) | `mem_clk` (1 GHz, memory) | M11 AXI5 master ↔ M12 AXI slave | `sync-fifo` (async FIFO) | **FEAS-04 crossing #3**：memory chiplet 内 hipi_endpoint_memory → memory_proxy_model 异步 FIFO（M12 输入侧） |
| `core_clk` | `hipi_sb_clk`   | link_state、irq_link、debug trigger、boot_fsm_state | `2ff-sync` (单比特) + 握手 (多比特) | link_state 状态位、irq 单比特；`boot_fsm_state[3:0]` 经 4-entry handshake |
| `core_clk` | `csr_clk`       | host_csr ↔ bridge CSR | `sync-fifo` | 32b 地址+数据 |
| `host_clk` | `core_clk`      | io_host_req/rsp、host_csr、irq 聚合 | `sync-fifo` (data) + `2ff-sync` (1b valid/ready) | 详见 `wiki/cbb/fifo-buffer/sync-fifo.md` |
| `host_clk` | `hipi_sb_clk`   | `boot_fsm_state` CSR visibility | `2ff-sync` 经 4-entry handshake | CON-07 fix：原 false_path 改为显式 CDC |
| `hipi_logic_clk` | `hipi_sb_clk` | sideband ↔ data link 控制位 | `2ff-sync` | 多比特先经 handshake |

**bb-check-cdc 强制要求**：上述每一对必须能在 RTL AST 中找到对应 `sync-fifo` /
`2ff-sync` 实例；否则 `cdc_waivers[]` 标记违规。Phase-1 行为模型 PHY 不能作为 CDC 隔离凭据，
所有 compute↔memory 数据路径必须经上述三处显式 async FIFO。

## 4. 地址映射（与 arch_doc §5 一致）

| 区间 | 起（48b hex）| 止（48b hex）| 属性 |
|------|------------|------------|------|
| Global DRAM/HBM | `0x0000_0000_0000` | `0x0000_0000_3E80_0000`（250 GB 意图）| cacheable / streaming |
| Compute CSR window | `0x0000_FF00_0000_0000` | `0x0000_FF00_0000_3FFF` | non-cacheable |
| HIPI endpoint CSR | `0x0000_FF00_0000_4000` | `0x0000_FF00_0000_7FFF` | non-cacheable |
| Bridge CSR | `0x0000_FF00_0000_8000` | `0x0000_FF00_0000_BFFF` | non-cacheable |
| Memory proxy CSR | `0x0000_FF00_0000_C000` | `0x0000_FF00_0000_FFFF` | non-cacheable |
| Local window | `0x0000_FE00_0000_0000` | `0x0000_FE00_0000_3FFF` | tile-local |
| Debug trace window | `0x0000_FD00_0000_0000` | `0x0000_FD00_0000_FFFF` | non-cacheable — **owner: debug_dfx_plane (M06)** (Fix 5a，原 CON-05 已 CLOSED)；reachable via global `0xFD00_0000`；backed by 4 KB trace FIFO |

## 5. 参数表（key parameters，写入 `mas.json` 各模块 `interface.parameters`）

### 5.1 全局参数（chiplet_top / memory_chiplet_top）

| 参数 | 默认 | 说明 |
|------|------|------|
| `PAIF_WIDTH`            | 768  | **E-05: 参数化**，default 768=3×256b Packet=6×128b Flit；Phase 2 评估其他 profile |
| `P_LEN`                 | 256  | HIPI Packet length (GB/T 46280.2) |
| `CN_WIDTH`              | 5    | HIPI command field |
| `NUM_HIP_LANES`         | 72   | 2.5D bump profile |
| `ADDR_GLOBAL_WIDTH`     | 48   | global address width (C-02/C-03) |
| `HIPI_LINK_FREQ_MHZ`    | 2000 | HIPI logic-PHY |
| `CORE_FREQ_MHZ`         | 1000 | |

### 5.2 memory_d2d_bridge 参数

| 参数 | 默认 | 说明 |
|------|------|------|
| `SRC_ID_TABLE_DEPTH` | 32 | C-04 source/ID remap 表深；必须 `== OUTSTANDING_CAP`（CON-04 invariant） |
| `OUTSTANDING_CAP`    | 32 | CON-04 fix：bridge 内总 outstanding 容量上限；invariant `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`（详见 `bridge_outstanding_tracker_fsm.md`）|
| `SOURCE_WIDTH`       | 16 | GPGPU io_out_a_0_bits_source 宽 |
| `AXI_ID_WIDTH`       | 8  | VIP / AXI ID 宽 |
| `AXI_DATA_WIDTH`     | 128 | beat 粒度（HIPI PL） |
| `BEAT_PER_LINE`      | 8  | 1024/128 = 8 beat/line |
| `TIMEOUT_CYCLES`     | 4096 | bridge outstanding_tracker 阈值（counter 仅在 outstanding 项有效时累加，详见 FEAS-06 备注） |
| `WIN_BASE_LO`/`HI`   | CSR | window remap base/limit |
| `AXI_BRIDGE_BURST_LEN` | 7 | bridge 侧 AXI5 burst `len` 固定 7（8 beat）|
| `AXI_BRIDGE_BURST_SIZE`| 4 | bridge 侧 AXI5 `size` 固定 4（16B/beat）|
| `AXI_PROXY_BURST_LEN`  | 0 | proxy↔VIP 侧 `len=0`（单 beat 1024b）|
| `AXI_PROXY_BURST_SIZE` | 7 | proxy↔VIP 侧 `size=7`（128B/beat）|

**TL→AXI `size` 翻译方程（CON-03 fix）**：`tl_a_size[6:0]`（TileLink 语义 `log2(bytes)`，0..7）→
AXI5 `axi_ar_size[2:0]`/`axi_aw_size[2:0]`（同样语义但宽度 3 位）。bridge 内的组合映射：

```text
function [2:0] tl_size_to_axi_size(input [6:0] tl_size);
  case (tl_size)
    7'd0:   tl_size_to_axi_size = 3'd0;   // 1B; boundary: 32B IFetch
    7'd4:   tl_size_to_axi_size = 3'd4;   // 16B = bridge 侧 beat (default cache line beat)
    7'd7:   tl_size_to_axi_size = 3'd7;   // 128B = 整条 cache line（与 proxy↔VIP 一致）
    default: tl_size_to_axi_size = (tl_size > 7'd7) ? 3'd7 : tl_size[2:0];
  endcase
endfunction
```

边界情况：
- `tl_a_size = 0`（1B 字节访问）：`axi_size = 0`（1B/beat），M12a 走 8 beat × 128b = 1024b 时仅
  `w_strb`/mask 一字节有效。
- `tl_a_size = 7`（128B 整行）：`axi_size = 7`。
- `tl_a_size > 7`（理论上不会出现，TL 上限 7）：saturate 到 `3'd7` 并 `irq_bridge_error=1`。
- bridge 侧 `axi_*_len` 不随 `tl_a_size` 改变：始终是 `len=7` (8 beat × 128b)，因为 HIPI PL 的
  beat 粒度固定 128b；M12a 在 memory proxy 端再做 8×128b → 1×1024b 的 reshape。

### 5.3 memory_proxy_model 参数

| 参数 | 默认 | 说明 |
|------|------|------|
| `CFG_READ_LATENCY`     | 50 | 与 DRAM_AXI_VIP 默认一致 |
| `CFG_WRITE_LATENCY`    | 20 | |
| `CFG_THERMAL_THROTTLE_PCT` | 0 | 0..100；语义：每 100-cycle 窗口 gate `s_axi_r_ready`/`s_axi_aw_ready` 共 (pct) 个 cycle |
| `CFG_ECC_ENABLE`       | 1 | |
| `DRAM_VIP_MEM_SIZE_B`  | 268435456 | 256 MB（VIP 实际容量；意图 250 GB 由 addr window 处理，C-02）|

> **R-03 与 `CFG_AXSIZE_FIXUP_EN` 已删除**（FEAS-01 fix）：原 C-01 fixup 在 VIP 中无任何功能
> 影响，被 `M12a axi_burst_reshape` 替代（详见 §2.6.1）。

### 5.4 hipi_endpoint_* 参数（M04 / M11 共享）

| 参数 | 默认 | 说明 |
|------|------|------|
| `PAIF_WIDTH`  | 768 | |
| `P_LEN`       | 256 | |
| `CN_WIDTH`    | 5 | |
| `ARQ_WINDOW`  | 32 | |
| `ARQ_DEPTH`   | 32 | |
| `CRC_WIDTH`   | 9 | |
| `ECC_WIDTH`   | 10 | |
| `NUM_LANES`   | 72 | |
| `PAIF_PIPE_STAGES`  | 4 | **Fix 4 (R-06)**: parametric PAIF pipeline depth so synthesis can increase (4 → 6-8) without RTL rewrite |
| `HIPI_LINK_FREQ_MHZ`| 2000 | **Fix 4 (R-06)**: Phase 1 silicon target 2000；fallback 1000 with DDR double-rate sampling |
| `HIPI_LANE_COUNT`   | 72 | **Fix 4 (R-06)**: default 72；fallback 144 (wider interface, requires IO ring re-plan) |
| `CRC_PIPE_STAGES`   | 2 | **Fix 4 (R-06)**: parametric CRC-9 pipeline depth |
| `LINK_STATE_CSR_ADDR` | 0x4000 (compute) / 0x4000 (memory)（host 见 `0xFF00_0000_4000`，CON-08 备注：此为每 chiplet 本地 offset） | |

> **CON-08 备注（LOW，可延后）**：host 通过全局地址 `0xFF00_0000_4000` 访问 LINK_STATE CSR；
> compute / memory chiplet 各自本地 offset `0x4000` 由 chiplet 内部 decoder 解析，互不冲突。

### 5.5 Synth feasibility pre-check（FEAS-02 fix）

1 GHz `core_clk` 与 2 GHz `hipi_logic_clk` 在 ASAP7 typical corner（`libs/asap7/asap7sc7p5t_28`，
TT 0.7 V 25 °C，详见 `.claude/references/asap7_corners.md`）下的关键路径预算。下列数字为
Yosys+ABC 在 7-bit/16-bit 数据通路上可达 12-18 levels @ 1 GHz 的 LUT 估算（保守上界）：

| 子模块 | 数据宽度 | 估算延迟 | 1 GHz (1.0 ns) 可行性 | 决策 |
|--------|----------|----------|------------------------|------|
| `M03b source_id_table` 32-entry linear probe | 16b key × 32 CAM | ~1.4 ns | **超时序** | **拆 2 cycle**：F2a hash+slice, F2b final match（详见 `datapath/read_path.md`）|
| `M03d width_adapter_1024_128` 8×16B 拼接 | 1024b | ~0.6 ns | OK | 1 cycle (F4) |
| `M03c addr_window_remap` 32b + 48b 加法 | 48b | ~0.4 ns | OK | 1 cycle (F3) |
| `M12a axi_burst_reshape` 8×128b→1×1024b | 1024b | ~0.6 ns | OK | 1 cycle |
| `M03e axi_master` AR issue | 48b addr | ~0.5 ns | OK | 1 cycle (F4) |

**决策（FEAS-02）**：保留 `SRC_ID_TABLE_DEPTH=32`，但 source_id_table 查表拆为两级流水
（`F2a`/`F2b`），新增 L0 测试 `L0-M03-010: source_table_timing_breakup`（详见 verif_plan_seed.md）。
未选 hash-based O(1) 替代方案的原因：linear probe 在表项 < 8 时通常单 cycle 命中，2 cycle 路径
保留 worst-case 行为而无需引入 hash 函数不可逆风险；如综合阶段证明 2 cycle 仍不足，再切到
`SRC_ID_TABLE_DEPTH=16` 或 hash-based。

**FEAS-03（2 GHz HIPI logic-PHY）决策**：选 **option (c) defer to synthesis iteration**——保留
2 GHz 目标，新增 **R-06** 风险登记（详见 §16），fallback 计划为（Fix 4 已参数化，无需 RTL rewrite）：
若综合阶段 2 GHz 不闭时序，(a) 把 `PAIF_PIPE_STAGES`（默认 4）增加到 6-8（参数化，无 RTL 改动），
或 (b) 把 `HIPI_LINK_FREQ_MHZ` 从 2000 降到 1000 并 DDR 双沿采样维持带宽，或 (c) 把
`HIPI_LANE_COUNT` 从 72 加倍到 144（需要 IO ring 重新规划）。CRC pipeline 深度由
`CRC_PIPE_STAGES`（默认 2）同样参数化。Phase-1 `hipi_elec_phy_model` 与 `hipi_link_layer`
行为模型默认按 2 GHz 单 cycle 实现；timing signoff 由 synthesis guru 在 `bba-guru-synthesis`
阶段实测，`R-06` 进入 risk register。

### 5.6 Outstanding cap invariant（CON-04 fix）

bridge 内总 outstanding 容量满足：
```text
SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH (=32)
```
即 source_id_table 容量（M03b）必须等于 bridge 内 outstanding_tracker 容量（M03f），且不大于
HIPI link layer ARQ replay buffer 深度（M04b）。运行时不变式（详见
`bridge_outstanding_tracker_fsm.md` / `source_id_table_alloc_fsm.md`）：
- 任何 source_id_table ALLOC 必须先 reserve 一个 outstanding_tracker entry（顺序：M03b alloc → M03f reserve）。
- 任一 entry release 必须同时 release 两表（顺序：M03f release → M03b release）。
- 当 ARQ接近满（≥ ARQ_DEPTH-1）时，bridge 主动 `axi_*_ready=0` 一拍，避免 HIPI 端 backpressure 传导回 GPU。
- L0-M03-008 验证：把所有 32 个 entry 同时 outstanding，验证 `tl_a_ready=0` 在第 33 个请求时拉低、
  且 HIPI 链路 ARQ 不溢出。

### 5.7 bridge_error_policy（Iter3 Fix 1，取代 R-05）

> **背景（COV-05 ESCALATED to HIGH in Iter3）**：经查阅
> `designs/chiplet/rtl/gpgpu/L2cache/SinkD.sv`，frozen GPU 的 SinkD **不**把 `tl_d_param`
> 解码为 transaction-error flag。因此 bridge MUST NOT 依赖 `tl_d_param` 传递事务级错误。
> 本节取代所有先前文档（arch_doc §3.3、`bridge_outstanding_tracker_fsm.md` 旧版 R-05 表）
> 中的 R-05/"param[0] means error"/"D-like error response" 表述。

bridge 把所有错误类别聚合到 **sticky, host-visible** CSR `BRIDGE_ERROR_STATUS`，并置上对应
`irq_*`：

| Bit | 错误 ID | 触发条件 | IRQ | 行为 |
|-----|---------|----------|-----|------|
| 0 | `BRIDGE_DECODE`    | 地址 / window 越界；source_id table 满；hot-path `aw_size` mismatch | `irq_bridge_error`   | 阻塞新 `tl_a` |
| 1 | `BRIDGE_TIMEOUT`   | outstanding entry 超 `TIMEOUT_CYCLES` (§5.8) | `irq_bridge_error`   | 阻塞新 `tl_a` |
| 2 | `HIPI_LINK_ERROR`  | `LINK_STATE ∈ {ERROR}` 或 transaction 期间 `remote_presence=0` | `irq_link_fatal`     | 阻塞新 `tl_a` |
| 3 | `MEM_ECC_FATAL`    | proxy (M12) 报 `irq_mem_ecc_fatal`（双比特 ECC）| `irq_mem_ecc`        | 阻塞新 `tl_a` |
| 4 | `SECURITY_FAULT`   | **Fix 5b (CON-06 CLOSED)**: `tl_a_address` 落在 `WIN_BASE..WIN_BASE+WIN_LIMIT` 之外 且 `tl_a_opcode ∈ {Get, PutFull, PutPartial, Arithmetic, Logical}` | `irq_security_fault` | 阻塞新 `tl_a` |

- Sticky bits 通过 `BRIDGE_ERROR_STATUS` W1C 清除；清除要求底层条件已消失。
- **Fatal 行为**：任一 sticky bit 置位后，`tl_a_ready` 必须 **≤ 4 core_clk 周期** 内拉低，且
  保持低直到 **所有** sticky bit 被清除 **且** `LINK_STATE == READY`。新 `tl_a` 分配被阻塞。
- **D-response on error**：如果 bridge 必须释放某 outstanding `tl_a_source` slot，允许发
  D beat（`tl_d_opcode=AccessAck`、`tl_d_param[0]=1`）作为 **poison / completion-only** —
  文档化语义为 "release the source_id slot; do NOT signal success to the GPU"。host-visible
  `BRIDGE_ERROR_STATUS` 是权威错误记录。
- bridge MUST NOT 对任何触发 sticky error 的事务静默发 `tl_d_param=0`（AccessAck-success）。
- 上述 5 类错误均 `blocks_new_tl_a=true`，配合 §5.8 在 fatal 后的 quiesce 时序。

测试：`L0-M03-011`（frozen GPU 不解码 d_param）、`L0-M03-012`（fatal 后 4-cycle 反压 +
sticky bit + irq）、`L3-007`（no silent success）、`L4-008`（security fault 路径）。

CSR 字段细节详见 §5.7.1 CSR 表 与 mas.json `register_blocks[]`。

#### 5.7.1 CSR 表（hipi_csr / bridge_csr / proxy_csr / debug_dfx）

> 完整 machine-readable 视图见 `mas.json register_blocks[]`。本节是人类可读镜像；冲突以 mas.json 为准。

**block: hipi_csr** (owner: `hipi_endpoint_compute` / `hipi_endpoint_memory`，host 全局 `0xFF00_0000_4000`，本地 `0x4000`)：

| Offset | Name | Width | Access | Reset | Clock | Description |
|--------|------|-------|--------|-------|-------|-------------|
| 0x00 | LINK_STATE          | 3  | RO | 0 | hipi_sb_clk | 0=DOWN, 1=TRAINING, 2=READY, 3=DEGRADED, 4=ERROR |
| 0x04 | LINK_CTRL           | 4  | RW | 0 | hipi_sb_clk | bit0=train_req, bit1=link_reset, bit2=fallback_enable |
| 0x08 | TRAINING_STATUS     | 16 | RO | 0 | hipi_sb_clk | per-lane training status bitmap |
| 0x0C | LINK_ERROR_COUNTER  | 16 | RC | 0 | hipi_sb_clk | saturating counter of CRC-9 failures |

**block: bridge_csr** (owner: `memory_d2d_bridge`，host 全局 `0xFF00_0000_8000`，本地 `0x5000`)：

| Offset | Name | Width | Access | Reset | Clock | Description |
|--------|------|-------|--------|-------|-------|-------------|
| 0x00 | WIN_BASE            | 48 | RW  | 0xFD00_0000_0000 | csr_clk | base of local window |
| 0x08 | WIN_LIMIT           | 32 | RW  | 0x0001_0000      | csr_clk | window size in bytes |
| 0x10 | SRC_ID_TABLE_DEPTH  | 8  | RO  | 32               | csr_clk | must == parameter SRC_ID_TABLE_DEPTH |
| 0x14 | TIMEOUT_CYCLES      | 32 | RW  | 4096             | csr_clk | per-outstanding-entry timeout (formula §5.8) |
| 0x18 | BRIDGE_ERROR_STATUS | 5  | RW1C| 0                | csr_clk | sticky; bit values: 0=BRIDGE_DECODE, 1=BRIDGE_TIMEOUT, 2=HIPI_LINK_ERROR, 3=MEM_ECC_FATAL, 4=SECURITY_FAULT (Fix 5b) |
| 0x1C | IRQ_BRIDGE_ERROR    | 1  | RO  | 0                | csr_clk | aggregated irq_bridge_error enable/status mirror |

**block: proxy_csr** (owner: `memory_proxy_model`，host 全局 `0xFF00_0000_C000`，本地 `0x6000`)：

| Offset | Name | Width | Access | Reset | Clock | Side Effects |
|--------|------|-------|--------|-------|-------|--------------|
| 0x00 | CFG_READ_LATENCY        | 16 | RW | 50 | mem_clk | none |
| 0x04 | CFG_WRITE_LATENCY       | 16 | RW | 20 | mem_clk | none |
| 0x08 | CFG_ECC_ENABLE          | 1  | RW | 1  | mem_clk | toggles single-bit correction; double-bit raises irq_mem_ecc_fatal |
| 0x0C | CFG_THERMAL_THROTTLE_PCT| 7  | RW | 0  | mem_clk | **AMB-03 fix**: every 100-cycle window, gate `s_axi_r_ready` and `s_axi_aw_ready` for N cycles where N=cfg_thermal_throttle_pct |
| 0x10 | MEM_ECC_ERROR_COUNTER   | 16 | RC | 0  | mem_clk | RO saturating single+double ECC events; write-any-to-clear |

**block: debug_dfx** (owner: `debug_dfx_plane`，host 全局 `0xFD00_0000_0000`)：

| Offset | Name | Width | Access | Reset | Clock | Side Effects |
|--------|------|-------|--------|-------|-------|--------------|
| 0x00 | DEBUG_LOCK      | 32 | RW | 0 | hipi_sb_clk | write `0xDEADBEEF` to unlock; any other value blocks ERR_INJECT_* and TRACE_* writes (Fix 5a) |
| 0x04 | TRACE_CTRL      | 4  | RW | 0 | hipi_sb_clk | bit0=trace_enable, bit1=trigger_on_irq, bit2=trigger_on_link_error, bit3=circular_mode |
| 0x08 | TRACE_STATUS    | 16 | RO | 0 | hipi_sb_clk | bits[15:0]=entries_written in 4 KB trace FIFO |
| 0x0C | ERR_INJECT_CTRL | 8  | RW | 0 | hipi_sb_clk | bit0=err_inj_crc, bit1=err_inj_ecc_single, bit2=err_inj_ecc_double, bit3=err_inj_arq_drop, bit4=err_inj_mem_ecc; writing bit triggers one event |

### 5.8 link_down_and_timeout_policy（Iter3 Fix 6 / FEAS-05）

**Link-down transition (`LINK_STATE != READY`)**:

1. 在 `LINK_STATE` 跳出 READY 的 **1 core_clk 周期** 内，`memory_d2d_bridge` 必须停止接受新
   source_id 分配（M03b alloc 冻结）。
2. `tl_a_ready` 必须 **≤ 4 core_clk 周期** 内拉低（FEAS-05 fix：原 16-cycle 太宽松）。
3. **In-flight outstanding policy**（按错误类别）：
   - **BRIDGE_DECODE / SECURITY_FAULT**（确定性，不 retry）：drain 不可能；emit poison D beat
     释放 source_id slot，set sticky bit，fatal-halt 新分配。
   - **BRIDGE_TIMEOUT**：最多 `MAX_RETRY=2` 次重新发 AXI5 AR/AW；仍无响应则 fatal-halt +
     sticky bit + poison D。
   - **HIPI_LINK_ERROR**：drain in-flight AXI5 reads 至 proxy（如可能）；否则等待
     `LINK_STATE == READY` 且 watchdog `LINK_RECOVERY_TIMEOUT=1024 cycles` 内恢复；超 watchdog
     则 fatal-halt + sticky bit + poison D 每个 outstanding entry。
   - **MEM_ECC_FATAL**：no retry；poison D + sticky bit + fatal-halt。
4. **Timeout formula**：
   `TIMEOUT_CYCLES ≥ 2 × (HIPI_RTT_CYCLES + MEM_READ_LATENCY_CYCLES + ARQ_REPLAY_DEPTH × ARQ_RTT_CYCLES) × 1.25`
   - 默认值：`HIPI_RTT=8 cyc`，`MEM_READ_LATENCY=50 cyc`，`ARQ_REPLAY_DEPTH=2`，`ARQ_RTT=4 cyc`
     → `TIMEOUT_CYCLES ≥ 2 × (8 + 50 + 2×4) × 1.25 = 165`。
   - 当前 default `TIMEOUT_CYCLES=4096` 是 conservative（留 thermal throttle stall 余量）。
   - **DO NOT reduce below 256**。
5. **FEAS-05 fix**：mas.json `directive_to_rtl_guru[]` 第 6 条已从 16-cycle 改为 4-cycle。

测试：`L4-007`（link_down_quiesce ≤ 1/4 cycles）、`L4-008`（security fault on window violation）。

## 6. FSM 摘要（详见 `fsm/*.md`）

| FSM | 模块 | 状态集 | 关键不变式 |
|-----|------|--------|-----------|
| boot_fsm | M01a control_plane_master | S0..S8 (见 arch_doc §6.1) | S0..S6 期间 `tl_a_ready == 0` |
| hipi_link_fsm | M04b hipi_link_layer | DOWN / TRAINING / READY / DEGRADED / ERROR | data plane quiesced when != READY |
| bridge_outstanding_tracker_fsm | M03f | IDLE / TRACK / TIMEOUT / ERR_WAIT | timeout → set `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1`, `irq_bridge_error=1`, emit poison D beat with `tl_d_param[0]=1` to release source_id slot (per §5.7 bridge_error_policy; **NOT** GPU-decodable error — frozen GPU SinkD.sv does not consume tl_d_param as error flag). 旧 R-05 表已废弃 |
| source_id_table_alloc_fsm | M03b | IDLE / ALLOC / FULL_BACKPRESSURE | full → `tl_a_ready=0` |
| hipi_elec_phy_training_fsm | M05 | SEND_PATTERN / DESKEW / REPAIR / LOOPBACK / READY | sideband-driven |

## 7. Datapath 摘要（详见 `datapath/*.md`）

### 7.1 Read 路径（与 data_flow.md §1 一致）

```
GPU.io_out_a_0 → bridge.tl_a_d_slave →
  source_id_table (F2a hash, F2b match) → addr_window_remap → width_adapter → axi_master AR →
hipi_endpoint_compute (PL → DL → logic_phy → elec_phy) → bumps →
hipi_endpoint_memory (elec_phy → logic_phy → DL → PL) →
memory_proxy_model (addr_decode_48to28 → axi_burst_reshape [1×1024b ↔ 8×128b] → DRAM_AXI_VIP) →
返回 R：proxy 把 VIP 单 beat 1024b 拆 8 beat 128b → HIPI →
  bridge 端合 8 beat → 1024b → outstanding_tracker 还原 source →
GPU.io_out_d_0
```

> burst contract 见 §2.6.1：bridge↔HIPI 端 `len=7, size=4`（8 beat × 128b）；proxy↔VIP 端
> `len=0, size=7`（1 beat × 1024b）。M12a `axi_burst_reshape` 负责两侧转换。

### 7.2 Write 路径（FEAS-01 fix：M12a axi_burst_reshape，删除旧 C-01 fixup）

bridge 内同 read 路径算法；`M12a axi_burst_reshape` 把 bridge 8×128b AXI5 burst
（`len=7, size=4`）合并为 VIP 单 beat 1024b 事务（`len=0, size=7`），写入 DRAM_AXI_VIP；
B resp 反向回 bridge。VIP 的 `aw_size` 字段功能上被 VIP 忽略（详见 §2.7），M12a 仍按 AXI 规范
驱动 `size=7` 以满足 protocol checker。`cfg_axsize_fixup_en` 与 R-03 已删除（FEAS-01 fix）。

### 7.3 CSR / MMIO 路径（control plane）

```
host_csr_* (AXI4-Lite, csr_clk) → control_plane_master.csr_decoder_router →
  bridge CSR / hipi CSR / proxy CSR / debug CSR
跨域经 sync-fifo / 2ff-sync
```

### 7.4 Boot 流（与 arch_doc §6.1 一致）

S0 POR → S1 CLK_STABLE → S2 DBG_SB_AVAILABLE → S3 HIPI_CFG_NEG → S4 HIPI_TRAINING
→ S5 MEM_PROXY_INIT → S6 BRIDGE_CFG → S7 DATA_PLANE_EN → S8 RUN

### 7.5 中断聚合

per-source `irq_*` → `control_plane_master.irq_aggregator` (sticky + mask) → `chiplet_top.irq_*` 输出。

## 8. IO ring / 封装（写入 `mas.json.io_ring[]`）

| side | pads |
|------|------|
| N | `host_clk`, `por_n`, `jtag_*`, `io_host_req_*`, `io_host_rsp_*`, `host_csr_*`, `irq_*` |
| S | `hipi_tx_p/n[71:0]`, `hipi_rx_p/n[71:0]`, `hipi_sideband_*`, `hipi_clk_p/n` |
| E | `core_clk_p/n`, PLL 电源/模拟 ref、test pads |
| W | 电源/地、`io_inst_cnt_*` 观测、`io_status_link_state`、spare GPIO |

精确 pad list 由 PD 阶段细化（不在 MAS 强制）。

## 9. path_exceptions（SDC anchors，写入 `mas.json.path_exceptions[]`）

> RTL guru **不**起草 SDC（policy SDC_OWNERSHIP）；下列 anchor 由 synthesis guru 落实。

| type | from | to | cycles / note |
|------|------|----|---------------|
| multicycle | `control_plane_master.boot_fsm_state` → 任何 CDC 2ff-sync 入口 | hipi_sb_clk / core_clk 的 2ff-sync 输入寄存器 | reset release 后 1 cycle；**实际 CDC 由 `cdc_waivers[]` 覆盖（CON-07 fix）** |
| false_path | `csr_clk` → `core_clk` 经 sync-fifo 内部 | — | 已由 async FIFO 隔离 |
| false_path | `jtag_tck` → 任意功能 clock | — | JTAG 测试 clock，独立 |
| multicycle | hipi training pattern (M05 SEND_PATTERN) | M04c deskew | 2 cycle (slow training) |
| false_path | `io_host_req_bits_*` 经 sync-fifo 入 GPU | — | async FIFO |

> **CON-07 fix**：原 `io_cycle_cnt[19:0]` false_path 已删除——它在 `core_clk` 内自由运行，
> 不应通过 SDC 掩盖时序问题（如不达标应修 RTL）。`boot_fsm_state` 的跨域 transfer 由
> `cdc_waivers[]` 中三处显式 2ff-sync 覆盖（host_clk → hipi_sb_clk、host_clk → core_clk）。

## 10. verif_plan_seed（详见 `verif_plan_seed.md`）

L0 单元级 → L4 系统级（附录 §9.5）。关键检查点（含本次 iter1 新增）：

- bridge：source/ID table alloc 满反压、addr window 越界 → BRIDGE_DECODE error、
  timeout、outstanding tracker 容量边界
  - **L0-M03-007** axi_size 翻译（CON-03 fix，详见 §5.2 边界）
  - **L0-M03-008** outstanding cap invariant（CON-04 fix，详见 §5.6）
  - **L0-M03-010** source_table_timing_breakup（FEAS-02 fix，F2a/F2b 拆级）
- HIPI：protocol loopback、remote loopback、CRC-9 / ECC-10 错误注入、ARQ drop
- memory_proxy：
  - **L0-M12-006** burst_contract_match（CON-02 fix）
  - ECC、thermal throttle、reorder
- 集成：boot FSM S0..S8 顺序、data plane gating 在 LINK_STATE != READY 时 ≤ **4** cyc 反压（FEAS-05 fix，详见 §5.8）
- 端到端：
  - 128B aligned read stream ≥ 128 GB/s（L3-001）
  - **L3-006** bridge_utilization_mixed（AMB-01 fix，详见 §14 与 verif_plan_seed.md）
- **L4-005** post-synth STA across PVT corners（COV-01 fix，详见 verif_plan_seed.md §7）

## 11. dft_plan_seed（详见 `dft_plan_seed.md`）

- JTAG TAP（M06a）+ 内部扫描链挂 M01..M05、M11..M12 关键寄存器
- **M02 GPU 内部不扫描**（COV-02 fix）：frozen GPU 黑盒无 scan port；功能正确性由 L0-M13-*
  scoreboard + 微基准 + 形式等价保证
- BIST：HIPI link self-test (loopback)、memory proxy ECC 单/双比特注入
- debug_lock CSR 量产安全模式默认锁定
- scan_en / scan_in / scan_out 端口（详见 dft_plan_seed.md）

## 12. 工程约束与已知冲突（carry forward）

| ID | 描述 | MAS 处理 |
|----|------|---------|
| C-01 | DRAM_AXI_VIP `aw_size` 字段被 VIP 忽略，原 7↔5 fixup 是 phantom（FEAS-01 fix） | **M12a `axi_burst_reshape`**：把 bridge 8×128b AXI5 burst (`len=7, size=4`) reshape 为 VIP 原生 1×1024b 单 beat (`len=0, size=7`)；`cfg_axsize_fixup_en` 与 R-03 已删除 |
| C-02 | VIP 256 MB vs 意图 250 GB | M12b addr_decode_48to28；MAS `ADDR_GLOBAL_WIDTH=48` |
| C-03 | GPGPU 32b addr vs 48b global | M03c addr_window_remap |
| C-04 | source 16b vs AXI ID 8b | M03b source_id_table depth 32（与 `OUTSTANDING_CAP` 同值，CON-04 invariant） |
| C-05 | HIPI 128b vs RTL 1024b beat | M03d width_adapter_1024_128；M12a axi_burst_reshape |
| C-06 | NPU 占位 | M07 compute_tile_contract，仅端口声明 |
| C-07 | TL 7b `size` ↔ AXI 3b `size` 翻译（CON-03 fix） | bridge 内组合 `tl_size_to_axi_size()` 函数，边界见 §5.2 |
| C-08 | bridge outstanding 容量 invariant（CON-04 fix） | `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`，详见 §5.6 |
| E-01 | spike_info_pc/vaddr 语义未定 | bridge 透传到 debug trace；MAS datapath 显式标注 |
| E-02 | io_cycle_cnt 由谁驱动 | M01 control_plane_master 提供计数器 |
| E-03 | io_icache_invalidate 触发 | M01 host CSR 触发位 |
| E-04 | asid vs kernel_asid 语义未定 | 两者进 bridge CSR tag，Phase 1 不区分 |
| E-05 | PAIF=768b 是 profile 非唯一值 | **MAS 全局参数化 `PAIF_WIDTH`，default 768** |
| E-06 | burst contract（CON-02 fix） | bridge↔HIPI `len=7, size=4`；proxy↔VIP `len=0, size=7`；详见 §2.6.1 |
| E-07 | CDC 三处跨域（FEAS-04 fix） | 见 §3.3 三处 crossing |

## 13. RTL guru 衔接（DIRECTIVE — 必读）

1. **frozen RTL 路径黑盒**：`designs/chiplet/rtl/gpgpu/**`、`designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv`
   仅在 `file_list.f` 中列出，禁止改名、截位、重新生成。
2. **新 RTL 写入路径**：`designs/chiplet/rtl/<module_name>/<module_name>.sv`（按 `module_tree.md` 编号）。
3. **CDC 强制 CBB**：所有 `cdc_waivers[]` 跨域必须实例化 `wiki/cbb/fifo-buffer/sync-fifo.md` 或 `2ff-sync`；
   `bb-check-cdc` 失败则 RTL guru 必须修正。
4. **bridge 端口必须与 GPU.sv 严格对齐**（§2.2、§2.3），方向约定见 §2.3 顶部声明（CON-01 fix）。
5. **memory_proxy_model 必须包 DRAM_AXI_VIP**（M12 实例化 M13），不许改写 VIP。
6. **PAIF_WIDTH 参数化**：所有 HIPI 端模块顶层暴露 `parameter PAIF_WIDTH = 768`，不许硬编码 768。
7. **数据平面 gating 断言（FEAS-05 fix，§5.8）**：M03 必须含
   `assert tl_a_ready == 0 within 4 cycles when LINK_STATE != READY`（原 16 cycles 不够 conservative）。
8. **bridge_error_mapper（取代 R-05，§5.7）**：M03g 必须实现 §5.7 bridge_error_policy；
   `BRIDGE_ERROR_STATUS` 是 host-visible source of truth。允许 D beat 携带 `tl_d_param[0]=1`
   **仅** 作为 poison / completion-only（释放 source_id slot），且必须同时 set sticky bit。
   bridge 不允许对触发 sticky error 的事务静默发 `tl_d_param=0` AccessAck-success。
9. **M12a axi_burst_reshape**（FEAS-01/CON-02 fix）：必须实现 bridge 侧 `len=7, size=4` ↔ proxy 侧
   `len=0, size=7` 双向 reshape；不要实现任何 `aw_size` 7↔5 fixup。
10. **TL→AXI size 翻译**（CON-03 fix）：bridge 内 `tl_size_to_axi_size()` 组合函数（§5.2）。
11. **outstanding cap invariant**（CON-04 fix）：`SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`。
12. **source_id_table 拆级**（FEAS-02 fix）：M03b 必须按 F2a/F2b 两级 pipeline 实现。

## 14. KPI 追溯（PRD §2 → MAS）

| PRD KPI | MAS 落点 | 验证手段 |
|---------|---------|----------|
| Core ≥ 1000 MHz | §3.1 core_clk + §5.5 synth feasibility | OpenSTA post-synth WNS ≥ 0 across PVT corners (L4-005, COV-01) |
| HIPI logic-PHY ≥ 2000 MHz | §3.1 hipi_logic_clk + §16 R-06 risk register | HIPI behavioral timing；R-06 fallback |
| Local mem BW ≥ 128 GB/s | §7.1 read datapath + §5.2 BEAT_PER_LINE | microbench aligned 128B (L3-001) |
| Bridge utilization ≥ 60% | §5.2 + AMB-01 定义（见下方） | **L3-006 bridge_utilization_mixed** |
| Area ≤ 20 mm² | §1.3 模块清单（GPGPU+bridge+HIPI PL/DL/sideband/CSR） | Yosys synth area |
| Power ≤ 30 W | 同上 typical corner | Yosys synth power |
| D2D BER ≤ 1e-15 | §2.4 HIPI CRC-9/ECC-10/ARQ | error-injection regression；AMB-02 备注：实际 BER 由 CRC 多项式距离解析推导，Phase 2 硬件在环测 |
| DRAM read/write 100% | §2.6 + §2.7 | memory scoreboard L0-L3 |

### 14.1 Bridge utilization KPI 精确定义（AMB-01 fix）

```
Bridge utilization = (sustained GPU.io_out_a_0_valid==1 cycles where tl_a_ready==1)
                     / total cycles in measurement window
```

- 测量窗口：10,000 `core_clk` cycles，**排除** boot/idle 阶段（boot_fsm_state != S8 RUN 的窗口）。
- 测量起点：`boot_fsm_state == S8` 持续 ≥ 1000 cycle 之后开始计窗。
- 微基准（L3-006 bridge_utilization_mixed）traffic generator：
  - 50% IFetch：`tl_a_size=5`（32B），地址在 `[0x0, 0x1000_0000)` 内随机顺序读。
  - 50% data load/store：`tl_a_size=7`（128B），地址在 `[0x1000_0000, 0x2000_0000)` 内随机；
    其中 70% load (Get), 30% store (PutPartialData)。
  - 随机 `tl_a_source[15:0]`，覆盖整个 16-bit source ID 空间。
  - 背压：HIPI endpoint / VIP 不主动引入背压（`cfg_thermal_throttle_pct=0`，VIP latency=default）。
- PASS 准则：≥ 60% utilization 持续 3 个独立随机 seed。

## 15. 新发现冲突 / 开放问题（MAS 阶段）

无新增 HIGH+ 冲突。新增 MAS 阶段细化事项：

| ID | 描述 | 默认处理 |
|----|------|---------|
| Q-MAS-01 | `csr_clk` (500 MHz) 与 `host_clk` (500 MHz) 频率相同但来源不同 — 是否合并？ | 保持两个域，CDC 仍由 sync-fifo 保护（更稳健） |
| Q-MAS-02 | sync-fifo CBB 是否已在 `wiki/cbb/fifo-buffer/sync-fifo.md` 中有 ready/valid 模板？ | RTL guru 阶段确认；不存在则按该 CBB 的 fallback 模板 |
| Q-MAS-03 | `compute_tile_contract` 占位接口是否需要单独 FSM？ | 否，仅端口声明 + `$error` |
| Q-MAS-04 | 是否需要 scan 覆盖 GPU 内部？(COV-02 fix) | Phase 1 不覆盖；如需 scan 则需解冻 GPU RTL，建议留到 Phase 2 评估 |
| **R-05** | （Iter3 superseded）原 R-05 "param[0] means error" 表述与 frozen GPU SinkD.sv 实际行为不符 | **由 §5.7 bridge_error_policy 取代**；COV-05 在 Iter3 升级为 HIGH 后通过新增 `L0-M03-011` 测试关闭 |

## 16. Risk register（FEAS-03 fix 引入；R-06 fallback 已参数化 — Fix 4）

| ID | 描述 | 概率 | 影响 | 缓解 / fallback |
|----|------|------|------|-----------------|
| **R-06** | 2 GHz HIPI logic-PHY 在 ASAP7 typical corner 不可闭时序（FEAS-03） | 中 | 高（降带宽或重做 PAIF pipeline） | **Fix 4 已参数化，触发 fallback 无需 RTL rewrite**：(a) 增加 `PAIF_PIPE_STAGES` (默认 4) 到 6-8（参数化）；(b) 把 `HIPI_LINK_FREQ_MHZ` 从 2000 降到 1000 并 DDR 双沿采样；(c) 加倍 `HIPI_LANE_COUNT` 从 72 到 144（需 IO ring re-plan）。`CRC_PIPE_STAGES` 同样参数化。Phase-1 行为模型按 2 GHz 单 cycle 实现，timing signoff 由 synthesis guru 实测决定 fallback 是否触发 |
| R-01..R-04 | （沿用 PRD/arch_doc 既有登记） | — | — | 见 arch_doc §11 |
| ~~R-05~~ | ~~error D-like opcode 映射~~（Iter3 superseded by §5.7）| — | — | 见 §5.7 bridge_error_policy |
