---
module: M03 (write path)
type: datapath
status: complete
parent: M03
module_type: interconnect
generated: 2026-07-07
---

# Datapath — Write Path (含 M12a axi_burst_reshape — FEAS-01/CON-02 fix)

Source: arch_doc.md §3.3, §3.5, data_flow.md §2, mas.md §7.2.

> **FEAS-01 fix**：原 C-01 `aw_size 7↔5` fixup 是 phantom（VIP 不消费 `aw_size`），已删除。
> 替代方案为 M12a `axi_burst_reshape`：bridge 8×128b AXI5 burst (`len=7, size=4`) ↔
> VIP 1×1024b 单 beat (`len=0, size=7`)。
>
> **CON-02 fix**：burst contract 详见下方表格。
>
> **CON-03 fix**：bridge 内 `tl_size_to_axi_size()` 组合函数（与 read_path 共享）。

## 模块框图（端到端 write）

```mermaid
graph TB
    GPU["GPU.io_out_a_0<br/>opcode=PutPartial, mask 128b, data 1024b"]
    BR["M03 memory_d2d_bridge<br/>source table + window remap + tl_size_to_axi_size"]
    WAD["M03d width_adapter<br/>1024b/128b mask -> 8x128b beat<br/>+ 8x16b w_strb"]
    AXI["M03e axi_master<br/>AW+W+B channels (len=7, size=4)"]
    HIP["M04 hipi_endpoint_compute<br/>AW len=7 size=4"]
    HIM["M11 hipi_endpoint_memory<br/>AW len=7 size=4"]
    BSR["M12a axi_burst_reshape<br/>AW len=7 size=4 -> len=0 size=7<br/>8x128b W -> 1x1024b W"]
    PRX["M12 memory_proxy_model"]
    VIP["M13 DRAM_AXI_VIP<br/>AW len=0 size=7"]

    GPU -->|A channel opcode=PutPartial| BR
    BR --> WAD
    WAD -->|AW+8xW| AXI
    AXI --> HIP
    HIP -->|D2D bumps| HIM
    HIM -->|AW+W| BSR
    BSR --> PRX
    PRX --> VIP
    VIP -.->|B resp| PRX
    PRX -.->|B| BSR
    BSR -.->|B| HIM
    HIM -.-> HIP
    HIP -.->|B| AXI
    AXI -.-> BR
    BR -.->|D channel opcode=AccessAck| GPU
```

## AXI burst contract（CON-02 fix）

| 段 | beat 数 × 宽度 | `awlen` | `awsize` | 备注 |
|----|----------------|---------|----------|------|
| bridge ↔ HIPI endpoint (compute, M04) | 8 × 128 b | `len=7` | `size=4` | 8 beats = 1 cache line (1024b) |
| memory_proxy ↔ DRAM_AXI_VIP (M12) | 1 × 1024 b | `len=0` | `size=7` | M12a 缓冲 8 beat 后单 beat 写入 VIP；VIP 的 `aw_size` 功能上被忽略 |

## 流水线结构（write）

| 级别 | 操作 | 延迟（core_clk）|
|------|------|-----------------|
| F1 | tl_a_d_slave latch A (opcode=PutPartial) | 1 |
| F2a | source_id_table stage 1: hash + slice（FEAS-02 fix）| 1 |
| F2b | source_id_table stage 2: linear probe match（FEAS-02 fix）| 1 |
| F3 | addr_window_remap + tl_size_to_axi_size()（CON-03 fix）| 1 |
| F4 | width_adapter: 1024b → 8×128b beat；mask 128b → 8×16b w_strb | 1 |
| F5 | axi_master issue AW (len=7, size=4) | 1 |
| F6..F13 | 8×W beats over HIPI | ~8 hipi_logic_clk + N |
| F14 | M12a axi_burst_reshape 缓冲合 1×1024b，VIP write_latency (default 20 cyc) + B resp | 20+ mem_clk |
| F15 | B 逆向回 bridge；release source table | 1 |
| F16 | D channel opcode=AccessAck drive | 1 |

理论 minimum write latency: ~17 core_clk + HIPI link round-trip + VIP 20 cyc。

## M12a `axi_burst_reshape` 算法（FEAS-01 fix，替代旧 C-01 fixup）

```text
// M12a axi_burst_reshape (write direction)
// bridge side: 8 beats x 128b with aw_len=7, aw_size=4
// VIP side:    1 beat x 1024b with aw_len=0, aw_size=7

input  s_axi_aw_valid_external;
input  [47:0] s_axi_aw_addr_external;
input  [7:0]  s_axi_aw_id_external;
input  [7:0]  s_axi_aw_len_external;    // always 8'b00000111 (len=7)
input  [2:0]  s_axi_aw_size_external;   // always 3'b100 (size=4)
input  [1:0]  s_axi_aw_burst_external;  // INCR

input  s_axi_w_valid_external;
input  [127:0] s_axi_w_data_external;
input  [15:0]  s_axi_w_strb_external;
input          s_axi_w_last_external;

output reg        vip_aw_valid;
output reg [27:0] vip_aw_addr;          // addr_decode_48to28 output
output reg [7:0]  vip_aw_id;
output reg [7:0]  vip_aw_len;           // always 8'b0 (len=0)
output reg [2:0]  vip_aw_size;          // always 3'b111 (size=7)
output reg [1:0]  vip_aw_burst;         // INCR

output reg         vip_w_valid;
output reg [1023:0] vip_w_data;          // 8 beats x 128b concatenated
output reg [127:0]  vip_w_strb;          // 8 beats x 16b concatenated
output reg          vip_w_last;          // always 1 on the single beat

// Internal 8-deep shift buffer for W beats; when w_last_external=1 (8th beat),
// assert vip_w_valid=1, vip_w_last=1, drive the concatenated 1024b to VIP.
// VIP functionally ignores aw_size; we still drive size=7 for AXI spec / protocol checker.

// Rationale (FEAS-01 fix):
//   DRAM_AXI_VIP.sv stores aw_size into wr_txn.size but never consumes it;
//   address increment uses DATA_WIDTH/8=128, beat count uses aw_len+1, strb uses w_strb.
//   Therefore the previous "aw_size 7<->5 fixup" was a no-op functionally.
```

> **R-03 与 `cfg_axsize_fixup_en` 已删除**（FEAS-01 fix）。

## TL→AXI size 翻译（CON-03 fix）

与 read_path.md 一致（详见 mas.md §5.2 `tl_size_to_axi_size()`）。bridge 侧 `axi_aw_len`
固定为 7（8 beat），不随 `tl_a_size` 改变；`tl_a_size` 仅影响 `w_strb` 的有效字节。

## 关键路径分析

- write critical path: width_adapter 1024b→8×128b beat 拆分；
  在 1 GHz core_clk 下时序安全（纯组合 + 1 级 register）
- w_strb 计算与 w_data 同步；mask 128b 对齐每 16b（128b/8）
- M12a 8-deep 128b shift buffer 满后单 cycle 输出 1024b：~0.6 ns @ 1 GHz mem_clk，OK

## 反压链

```
DRAM VIP w_ready=0
  -> M12a reshape buffer 不能提交 -> s_axi_w_ready=0
  -> M11 link layer TX FIFO 满 -> PAIF ready=0
  -> bridge axi_w_ready=0
  -> M03d width_adapter stall
  -> M03e axi_master stalls W issue
  -> 但 AW 仍可继续 outstanding（受 outstanding_tracker 容量限制）
  -> outstanding_tracker 满 -> tl_a_ready=0 -> GPU.io_out_a_0_ready=0
```
