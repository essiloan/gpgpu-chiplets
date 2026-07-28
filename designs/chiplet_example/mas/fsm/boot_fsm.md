---
module: M01a
type: FSM
status: complete
parent: M01
module_type: control
generated: 2026-07-07
---

# FSM — boot_fsm (M01a control_plane_master)

Source: arch_doc.md §6.1, mas.md §6.

## 状态列表

| 状态 | 编码 | 描述 | reset/clock gating 输出 |
|------|------|------|-------------------------|
| S0 POR_ASSERT       | 3'b000 | 复位全部；时钟全 gate；data plane 禁用 | all resets active; all clk_en=0 |
| S1 CLK_STABLE       | 3'b001 | 释放 core_clk/hipi_clk PLL hold；check locked | release PLL hold; cgpu_clk_en=1 (PLL only) |
| S2 DBG_SB_AVAILABLE | 3'b010 | 释放 debug + sideband 复位 | dbg_rst_n=1; hipi_sb_rst_n=1 |
| S3 HIPI_CFG_NEG     | 3'b011 | sideband 协商 P_Len/CRC/ECC/ARQ/lane profile | hipi_rst_n=1 (logic domain still gated) |
| S4 HIPI_TRAINING    | 3'b100 | training/deskew/repair/loopback self-test | hipi_clk_en=1 |
| S5 MEM_PROXY_INIT   | 3'b101 | 释放 mem_proxy reset；cfg latency/ECC/throttle；init done | mem_rst_n=1; mem_clk_en=1 |
| S6 BRIDGE_CFG       | 3'b110 | 配置 bridge window/remap table/source-ID table | bridge_rst_n=1 (still tl_a_ready=0) |
| S7 DATA_PLANE_EN    | 3'b111 | 释放 bridge reset + GPU reset；data plane 可发请求 | core_rst_n=1 (GPU); bridge tl_a_ready can release |
| S8 RUN              | 3'b000 (overlap encoding OK, state[3] distinguishes) | 正常运行 | all rst released; all clk_en=1 |

实际编码使用 `boot_fsm_state[3:0]`（4 位，留 1 位区分 S7/S8）。

## 转移表

| 当前 | 条件 | 目标 | 输出变化 |
|------|------|------|----------|
| S0 | por_n=1 AND pll_ref_stable | S1 | PLL hold release |
| S1 | core_pll_locked AND hipi_pll_locked | S2 | dbg_rst_n=1, hipi_sb_rst_n=1 |
| S2 | sideband_remote_presence=1 | S3 | cfg_req_* sent via sideband |
| S3 | cfg_ack received AND params valid | S4 | hipi_clk_en=1, hipi_rst_n=1 |
| S3 | cfg_timeout (256 cyc) | S3 (retry, max 3) | error counter++ |
| S4 | LINK_STATE=READY OR =DEGRADED | S5 | mem_proxy init start |
| S4 | LINK_STATE=ERROR AND retry<3 | S3 | retrain |
| S4 | LINK_STATE=ERROR AND retry>=3 | S_ERR (latched) | irq_link_fatal=1 |
| S5 | status_mem_init_done=1 | S6 | bridge cfg start |
| S6 | bridge_cfg_done=1 (window/remap table programmed) | S7 | bridge_rst_n=1, core_rst_n=1 |
| S7 | 1 cycle after entering | S8 | tl_a_ready can release |

## 关键架构断言

- `assert_data_plane_gated_until_ready`: in S0..S6, `memory_d2d_bridge.tl_a_ready == 0`
- `assert_link_state_visible`: `boot_fsm_state >= S4` implies `LINK_STATE CSR readable`
- `assert_no_outstanding_during_gate`: in S0..S6, no outstanding AXI transaction at M03.e axi_master

## Mermaid 状态图

```mermaid
stateDiagram-v2
    [*] --> S0
    S0 --> S1: por_n & pll_ref_stable
    S1 --> S2: core_pll_locked & hipi_pll_locked
    S2 --> S3: sideband_remote_presence
    S3 --> S4: cfg_ack & valid
    S3 --> S3: cfg_timeout (retry<3)
    S4 --> S5: LINK_STATE=READY|DEGRADED
    S4 --> S3: LINK_STATE=ERROR & retry<3
    S4 --> S_ERR: LINK_STATE=ERROR & retry>=3
    S5 --> S6: mem_init_done
    S6 --> S7: bridge_cfg_done
    S7 --> S8: 1 cyc
    S8 --> [*]: reset
```
