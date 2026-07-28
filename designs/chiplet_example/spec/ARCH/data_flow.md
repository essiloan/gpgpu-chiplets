---
title: Chiplet AI 推理加速系统 — 数据流规格 (data_flow)
design_name: chiplet
parent: ./arch_doc.md
status: draft-for-arch-gate
---

# Data Flow — Chiplet AI 推理加速系统

## 1. 端到端 read 路径（GPGPU L2 miss → DRAM → 返回 D）

```text
GPGPU.io_out_a_0_*
  │  opcode[2:0], size[6:0], source[16], addr[32], mask[128], data[1024], param[3]
  │  (典型 read: opcode=Get, data=0, mask=0; size=7 (128B line))
  ▼
memory_d2d_bridge.tl_a_d_slave
  │  1. allocate source_id_table entry (overflow -> backpressure, tl_a_ready=0)
  │     [F2a hash, F2b match — FEAS-02 fix: 32-entry linear probe 拆 2 cycle]
  │  2. addr_window_remap: addr_local[32] -> addr_global[48] (CSR window_base + offset)
  │  3. width_adapter: 1024b data -> 8 × 128b AXI beat (mask -> 8 × 16b w_strb)
  │  4. source/ID remap: source[16] -> axi_id[8] (table lookup)
  │  5. tl_size_to_axi_size() 组合翻译 (CON-03 fix)
  │  6. axi_master issue AR (len=7, size=4) + receive R (8 beats × 128b)
  ▼
hipi_endpoint_compute.protocol_layer
  │  AXI5 AR/R channel (len=7, size=4, 128b/beat) -> AXI Packet (P_Len=256b, CN=5b)
  │  -> PAIF (768b = 3 × 256b Packet)
  ▼
hipi_endpoint_compute.link_layer
  │  Packet -> Flit (16/32/48/60B payload), CRC-9 or ECC-10
  │  ARQ replay buffer hold until ACK
  ▼
hipi_endpoint_compute.logic_phy + elec_phy_model
  │  scramble, deskew, lane repair (72-lane 2.5D profile)
  │  -> hipi_tx_p/n[71:0]
  ▼
============================== D2D (2.5D interposer) ==============================
  ▼
hipi_endpoint_memory.logic_phy + elec_phy_model
  │  hipi_rx_p/n[71:0] -> deskew, descramble, reorder
  ▼
hipi_endpoint_memory.link_layer
  │  Flit -> Packet (CRC check, ARQ ack/nack)
  ▼
hipi_endpoint_memory.protocol_layer
  │  Packet -> AXI5 AR (len=7, size=4)
  ▼
memory_proxy_model (AXI4 slave) + M12a axi_burst_reshape
  │  1. addr_decode: addr_global[48] -> s_axi_ar_addr (裁剪到 VIP ADDR_WIDTH=28)
  │  2. M12a axi_burst_reshape: bridge 8×128b AR (len=7, size=4) -> VIP 单 beat AR (len=0, size=7)
  │     [CON-02/FEAS-01 fix: VIP aw_size/ar_size 功能上被忽略，但按 AXI 规范驱动 size=7]
  │  3. read reorder / latency insertion (cfg_read_latency 默认 50 cyc)
  ▼
DRAM_AXI_VIP (FROZEN)
  │  收到 ar_len=0, ar_size=7 的单 beat 读请求
  │  返回 1 × 1024b 单 beat, r_last=1
  ▲
M12a axi_burst_reshape 把 1×1024b 拆为 8×128b beat 流回 HIPI endpoint
  ▲
hipi_endpoint_memory.protocol_layer -> link_layer -> logic_phy -> D2D 返回
  ▲
hipi_endpoint_compute ... -> axi_master 接 R (8 beats × 128b)
  ▲
memory_d2d_bridge.outstanding_tracker
  │  收齐 8 beats -> 合并为 1024b data
  │  查 source_id_table 还原 source[16]
  │  释放表项（M03f release -> M03b release 顺序，CON-04 fix）
  ▼
GPGPU.io_out_d_0_*
   opcode[2:0], size[6:0], source[16], data[1023:0], param[2:0]
```

### 1.1 关键反压链

- DRAM VIP `r_ready` 拉低 → memory_proxy `s_axi_r_ready` 拉低 → HIPI link RX FIFO 满 → link 层 PAIF ready 拉低 → bridge `axi_r_ready` 拉低 → bridge outstanding_tracker 满 → `tl_a_ready` 拉低 → GPU `io_out_a_0_ready=0`。
- 死锁预防：HIPI link 层 ARQ ack 必须有独立 flit 通道（不与 data flit 共用 ready/valid 死锁）。

## 2. 端到端 write 路径

```text
GPGPU.io_out_a_0 (opcode=PutPartial, mask=byte_mask, data=1024b)
  ▼
memory_d2d_bridge
  │  1-5. 同 read 路径 (source table / window / width / id remap / size 翻译)
  │  6. axi_master issue AW (len=7, size=4) + 8 × 128b W beat, w_strb=16b/beat, w_last
  │  7. receive B response
  ▼
hipi_endpoint_compute / D2D / hipi_endpoint_memory
  ▼
memory_proxy_model + M12a axi_burst_reshape
  │  把 bridge 8×128b W beat 缓冲合并为 1×1024b 单 beat (aw_len=0, aw_size=7, w_last=1)
  │  [FEAS-01 fix: VIP 的 aw_size 功能上被忽略]
  ▼
DRAM_AXI_VIP 单 beat 写入 1024b，返回 b_resp=OKAY
  ▲
返回 D-like response (opcode=AccessAck) 给 GPGPU
```

## 3. CSR / MMIO 路径（control plane）

```text
host_csr_* (AXI4-Lite)
  ▼
control_plane_master.host_csr_slave
  │  decode addr -> route to one of:
  │    - bridge CSR (window/remap table/source-id table/timeout)
  │    - hipi_endpoint_compute CSR (link state/training/loopback)
  │    - memory_proxy_model CSR (latency/ECC/throttle/error counter)
  │    - debug_dfx_plane CSR (debug_lock/trace trigger/err injection)
  ▼
目标子系统 CSR (在 core_clk 域；如跨域经 2ff-sync / async FIFO)
```

## 4. Boot 控制流

见 `arch_doc.md` §6.1。架构层关键观测点：

- `boot_fsm_state[3:0]` 在 CSR 可读。
- `boot_fsm_state != RUN` 时 `memory_d2d_bridge.tl_a_ready == 0`（架构断言）。
- `hipi_endpoint_compute.LINK_STATE != READY` 时同样 gate data plane。

## 5. 中断/错误流

```text
local error source (bridge timeout / link fatal / mem ECC / security fault)
  ▼
control_plane_master.irq_aggregator (sticky + mask)
  ▼
chiplet_top.irq_* (output to host)
```

错误分类按附录 §5.16 表（BRIDGE_DECODE / BRIDGE_TIMEOUT / HIPI_CORRECTED / HIPI_FATAL / MEM_ECC_CORRECTED / MEM_ECC_FATAL / SECURITY_FAULT）。

## 6. Debug / DFx 流

- JTAG → debug_dfx_plane 扫描链。
- protocol loopback：`hipi_endpoint_compute` 内部把 TX 接到 RX（CSR-driven），data 不出 chiplet。
- remote loopback：`hipi_endpoint_memory` 在 RX 后直接回 TX，用于 D2D link bring-up。
- trace：bridge / memory_proxy / HIPI PL 各自挂观测点，trigger 由 debug_dfx_plane 控制。
