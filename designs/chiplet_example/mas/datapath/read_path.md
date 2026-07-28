---
module: M03 (read path)
type: datapath
status: complete
parent: M03
module_type: interconnect
generated: 2026-07-07
---

# Datapath — Read Path (M03 → M04 → bumps → M11 → M12 → M13)

Source: arch_doc.md §3.3, data_flow.md §1.

> **CON-02 fix**：bridge↔HIPI 端使用 `len=7, size=4`（8 beats × 128b）；proxy↔VIP 端使用
> `len=0, size=7`（单 beat 1024b）。M12a `axi_burst_reshape` 在 proxy 内做 8×128b ↔ 1×1024b 转换。
>
> **CON-03 fix**：bridge 内增加组合 `tl_size_to_axi_size()`（详见 mas.md §5.2）。
>
> **FEAS-02 fix**：source_id_table 查表拆为 F2a/F2b 两级 pipeline。

## 模块框图（端到端 read）

```mermaid
graph TB
    GPU["GPU.io_out_a_0<br/>opcode 3b, size 7b, source 16b<br/>addr 32b, mask 128b, data 1024b, param 3b"]
    BR_tla["M03a tl_a_d_slave"]
    SRC["M03b source_id_table<br/>source 16b -> axi_id 8b<br/>2-stage F2a/F2b"]
    AWN["M03c addr_window_remap<br/>addr 32b -> addr_global 48b"]
    SZX["M03 tl_size_to_axi_size<br/>tl_a_size 7b -> axi_ar_size 3b<br/>(CON-03 fix, combinational)"]
    WAD["M03d width_adapter<br/>1024b -> 8x128b beat (write only)<br/>read: addr only"]
    AXI["M03e axi_master<br/>AR channel (len=7, size=4)"]
    HIP["M04 hipi_endpoint_compute<br/>AR len=7 size=4"]
    BUMP["D2D bumps 72-lane"]
    HIM["M11 hipi_endpoint_memory<br/>AR len=7 size=4"]
    PRX["M12 memory_proxy_model"]
    DEC["M12b addr_decode_48to28<br/>48b global -> 28b VIP"]
    BSR["M12a axi_burst_reshape<br/>AR len=7 size=4 <-> len=0 size=7<br/>R 1x1024b <-> 8x128b"]
    VIP["M13 DRAM_AXI_VIP<br/>AR len=0 size=7<br/>R 1x1024b single beat r_last=1"]

    GPU -->|A channel| BR_tla
    BR_tla --> SRC
    SRC --> AWN
    AWN --> SZX
    SZX --> WAD
    WAD --> AXI
    AXI -->|AR| HIP
    HIP --> BUMP
    BUMP --> HIM
    HIM -->|AR| PRX
    PRX --> DEC
    DEC --> BSR
    BSR --> VIP

    VIP -.->|R 1x1024b single beat| BSR
    BSR -.->|R 8x128b beat| HIM
    HIM -.-> BUMP
    BUMP -.-> HIP
    HIP -.->|R| AXI
    AXI -.->|merge 8 beats -> 1024b| WAD
    WAD -.-> AWN
    AWN -.-> SRC
    SRC -.->|restore source[16]<br/>release table entry| BR_tla
    BR_tla -.->|D channel| GPU
```

## 流水线结构（read）

| 级别 | 操作 | 延迟（core_clk）|
|------|------|-----------------|
| F1 | tl_a_d_slave latch A channel | 1 |
| F2a | source_id_table stage 1: hash + slice 16-entry（FEAS-02 fix）| 1 |
| F2b | source_id_table stage 2: linear probe final match（FEAS-02 fix）| 1 |
| F3 | addr_window_remap + tl_size_to_axi_size()（CON-03 fix，组合）| 1 |
| F4 | axi_master AR issue (len=7, size=4) | 1 |
| F5..F12 | 8×R beats over HIPI (2 GHz, 8 beats × 128b) | ~8 hipi_logic_clk + N (HIPI link latency) |
| F13 | merge 8 beats → 1024b | 1 |
| F14 | source_id_table release + D drive | 1 |

理论 minimum read latency: ~13 core_clk + HIPI link round-trip
（HIPI link round-trip 由 training 后实测决定，Phase 1 行为模型估 ~20 hipi_logic_clk）。
拆 F2a/F2b 后较原方案 +1 cycle；如综合阶段证明 F2a/F2b 可合并再合并回去。

## AXI burst contract（CON-02 fix）

| 段 | beat 数 × 宽度 | `axlen` | `axsize` | 备注 |
|----|----------------|---------|----------|------|
| bridge ↔ HIPI endpoint (compute, M04) | 8 × 128 b | `len=7` | `size=4` | 8 beats = 1 cache line (1024b) |
| HIPI endpoint ↔ bumps ↔ HIPI endpoint (D2D) | (PAIF 768b 打包，对上层不可见) | — | — | link 层重组 |
| memory_proxy ↔ DRAM_AXI_VIP (M12) | 1 × 1024 b | `len=0` | `size=7` | M12a `axi_burst_reshape` 在 proxy 内做 8×128b ↔ 1×1024b |

M12a 在 VIP 端发出的 `ar_len=0, ar_size=7`；VIP 按 AXI4 规范在 `beat_count == ar_len` 时
拉高 `r_last`，即第一个 beat 即 last。M12a 收到 1024b 后拆为 8 个 128b beat 流回 HIPI endpoint。

## TL→AXI size 翻译（CON-03 fix）

bridge 内组合逻辑（详见 mas.md §5.2）：

```text
axi_ar_size[2:0] = case (tl_a_size[6:0])
  7'd0   : 3'd0;   // 1B
  7'd4   : 3'd4;   // 16B = bridge 侧 beat (default)
  7'd7   : 3'd7;   // 128B = 整行
  default: (tl_a_size > 7'd7) ? 3'd7 : tl_a_size[2:0];
endcase
```

边界：`tl_a_size=0 → axi_size=0`；`tl_a_size=7 → axi_size=7`；`tl_a_size > 7` (理论不出现) →
saturate 7 + `irq_bridge_error=1`。注意：bridge 侧 `axi_ar_len` 不随 `tl_a_size` 改变（始终 `len=7`），
因为 HIPI PL 的 beat 粒度固定 128b；`tl_a_size` 仅影响 `w_strb`/mask 的有效字节位置。

## 关键路径分析（FEAS-02 fix）

| 子模块 | 估算延迟 @ASAP7 typical | 1 GHz (1.0 ns) 可行 | 决策 |
|--------|-------------------------|---------------------|------|
| M03b source_id_table 32-entry linear probe (16b key) | ~1.4 ns | **超时序** | 拆 F2a/F2b（FEAS-02 fix）|
| M03c addr_window_remap 32b + 48b 加法 | ~0.4 ns | OK | 1 cycle (F3) |
| M03 tl_size_to_axi_size 组合 | ~0.2 ns | OK | 与 F3 合并 |
| M03d width_adapter 1024b→8×128b | ~0.6 ns | OK | 1 cycle (F4) |
| M04 PAIF serialize @2 GHz | ~0.5 ns | **R-06 risk** | 详见 mas.md §16 |

## 反压链（与 data_flow.md §1.1 一致）

```
DRAM VIP r_ready=0
  -> M12a s_axi_r_ready=0 (after 1x1024b -> 8x128b reshape buffer fills)
  -> M11 link layer RX FIFO 满 -> PAIF ready=0
  -> bridge axi_r_ready=0
  -> M03f outstanding_tracker 满
  -> M03b source_id_table 满
  -> bridge tl_a_ready=0
  -> GPU.io_out_a_0_ready=0
```

死锁预防：HIPI link layer ARQ ack 必须用独立 flit（不与 data flit 共 ready/valid 死锁）。
