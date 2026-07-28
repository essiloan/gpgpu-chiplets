---
title: "GPGPU Chiplets — Top-Level Datapath"
type: microarchitecture-datapath
status: complete
created: 2026-07-11
updated: 2026-07-11
revision: "mas-v4-g3-closure-2026-07-11-depth-width-recompute"
parent_authority: "../../arch_spec/data_flow.md, ../../arch_spec/SYS/wide_datapath_pipeline_budget.yaml, ../../arch_spec/SYS/clock_reset_crossing_matrix.yaml"
language: zh-CN
---

# GPGPU Chiplets — Top-Level Datapath

> 本文件与 `arch_spec/data_flow.md` §1-9 对齐；MAS 层补充 module-to-module pipeline stage、关键路径分析与 CDC bridge depth+width binding（G3 closure 2026-07-11: M09 depth=32, M12 Option A FROZEN depth {AW/B/AR=16, W/R=128}, WIDTHS recomputed from mas/interfaces/axi4_1024_project.yaml to {AW/AR=126, W=1178, B=35, R=1060} (25b sideband)）。
> 每 1024-bit boundary 的 budget 在 `arch_spec/SYS/wide_datapath_pipeline_budget.yaml`。

## 1. Datapath block diagram (Mermaid)

```mermaid
flowchart LR
    subgraph EXT[External Host]
        H[Host SW]
    end
    subgraph HIPIDOM[clk_hipi]
        EP[hipi_endpoint<br/>M11: AXI-only profile<br/>Packet/CN PAIF/Flit/CRC9/ARQ (no ECC10/FEC)]
        HB[hipi_bulk_adapter<br/>IDs 0x10..0x17 OS<=8]
        HC[hipi_ctrl_adapter<br/>AXI4-Lite master]
    end
    subgraph SYSDOM[clk_sys]
        IM[ctrl_ingress_mux<br/>M06]
        CF[axil_ctrl_fabric_1m2s<br/>M07: cbb_axi_lite_register_slice]
        CSR[system_csr<br/>M05]
        GA[gpgpu_cmd_csr_adapter<br/>M08 sub]
        LSC[local_system_controller + security_policy_agent<br/>M03+M04]
    end
    subgraph GPUDOM[clk_gpgpu]
        GWR[gpgpu_subsystem_wrapper<br/>M08]
        GADP[gpgpu_tl_to_axi_mem_adapter<br/>+ source_id_remap_scoreboard 16-entry<br/>cbb_credit_scoreboard]
        GPU[frozen GPU<br/>rtl/gpgpu/** 287 modules]
    end
    subgraph MEMDOM[clk_mem]
        FAB[axi_mem_fabric_2m1s<br/>M10: RR arbiter cbb_round_robin_arbiter]
        DSC[dram_stack_controller<br/>M14: 32-ctx scheduler + cbb_secded_codec]
        DBB[dram_stack_blackbox<br/>M15 model-only]
    end
    H -->|HIPI 2.5D 264-bit 8Gbit/s/IO| EP
    EP --> HB
    EP --> HC
    HB -->|hipi_mem_cdc_bridge M12<br/>Option A FROZEN: AW/B/AR depth 16, W/R depth 128<br/>WIDTHS {126/1178/35/126/1060}| FAB
    HC -->|hipi_ctrl_cdc_bridge M13<br/>full-duplex req 120b + rsp 51b, 1-OS async| IM
    IM --> CF
    CF --> GA
    CF --> CSR
    CF --> LSC
    GA -->|io_host_req| GPU
    GPU -->|io_host_rsp| GA
    GPU -->|io_out_a_0/d_0<br/>1024-bit TL-like| GADP
    GADP -->|gpgpu_mem_cdc_bridge M09<br/>cbb_async_fifo_gray depth 32<br/>WIDTHS {126/1178/35/126/1060}| FAB
    FAB --> DSC
    DSC -->|wide-TSV 2342-bit logical bundle (separate unidirectional + tagged write-completion)| DBB
    DBB --> DSC
```

## 2. Compute datapath pipeline (primary token path)

| Stage | Module | Clock | Operation | Latency |
|---|---|---|---|---|
| S1 | `GPU` (frozen, raw) | clk_gpgpu | issue io_out_a_0 / io_out_d_0 | core-internal (blackbox, SYS-021/031) |
| S2 (WPB-01) | `gpgpu_tl_to_axi_mem_adapter` + `source_id_remap_scoreboard` (`cbb_credit_scoreboard` 16-entry, 16-bit raw source) | clk_gpgpu | 1024-bit TL-like A/D → AXI4 master; allocate AXI ID 0x00..0x0F; preserve source[15:0]; single-beat policy ARLEN=AWLEN=0, WLAST=1 (gpgpu_transfer_policy) | +1-2 cycle (skid/register, project-owned at WPB-01; frozen core port must not be modified) |
| S3 (WPB-02) | `gpgpu_mem_cdc_bridge` (`cbb_async_fifo_gray`, **depth=32**, WIDTHS {AW/AR=126, W=1178, B=35, R=1060}, SyncStages=2; CDC-02) | clk_gpgpu → clk_mem | pointer CDC; preserve source/tag/ordering/backpressure | +2-3 cycle (Gray sync both sides) |
| S4 (WPB-03) | `axi_mem_fabric_2m1s` arbiter (`cbb_round_robin_arbiter` with bounded FP override) | clk_mem | per-request RR + AW owner lock through WLAST; no combinational READY loop | +1-2 cycle |
| S5 (WPB-05) | `dram_stack_controller` decode + scheduler + ECC (`cbb_secded_codec` 128-bit slice) | clk_mem | layer/bank-group/bank decode; open-row tracker; refresh/ECC/scrub; 32-context (24R/8W) | row-hit +24 / row-miss +48 cycle (500 MHz; SYS-062) |
| S6 (WPB-06) | `dram_stack_blackbox` | clk_mem | 4-layer interleave + 8 slice lockstep | modeled (model-only; OI-MEM-001..006) |
| S7 | response reverse path | clk_mem → clk_gpgpu | dram_stack_controller → fabric → CDC → adapter → GPU.io_out_d_0 | symmetric |

**Critical path**：S3 dual-clock FIFO 1024-bit mux + S4 1024-bit mux + S5 controller decode @ 500 MHz 是高风险；`wide_datapath_pipeline_budget.yaml` 登记 6 WPB boundary + register-slice/skid budget。无 input-to-output combinational path（lint 强制，SYS-055）。

### 2.1 CDC-02 depth+width proof (G3 closure 2026-07-11: depth=32, WIDTHS recomputed)

`clock_reset_crossing_matrix.yaml CDC-02 per_channel_proof` 给出 AW/W/B/AR/R 五通道独立 depth 证明。GPGPU 路径是 **single-beat**（`gpgpu_transfer_policy: ARLEN=AWLEN=0, WLAST=1`），所以 honest token-count = outstanding×beats = 16×1 = 16；+ Gray-sync 2 = 18 → ceil pow2 = **32**。Prior stall-window depth=64 withdrawn 2026-07-11。WIDTHS recomputed from mas/interfaces/axi4_1024_project.yaml: {AW/AR=109, W=1161, B=18, R=1043} (prior {96/1153/8/96/1033} SUPERSEDED)。

**RTL binding**：`gpgpu_mem_cdc_bridge` 例化 5 个 per-channel `cbb_async_fifo_gray` instances，PascalCase params：AW(126/32), W(1178/32), B(35/32), AR(126/32), R(1060/32), all SyncStages=2。

## 3. Host bulk datapath pipeline (TC_WR/TC_RD)

| Stage | Module | Clock | Operation |
|---|---|---|---|
| H1 | HIPI external 4 TX + 4 RX lanes @ 8 Gbit/s/IO | PHY 4 GHz DDR blackbox | NRZ source-synchronous |
| H2 | `hipi_endpoint` electrical PHY behavioral | clk_hipi + PHY | CPIF gearbox (4 GHz → 500 MHz digital) |
| H3 | `hipi_endpoint` width converter | clk_hipi | 1024-bit internal ↔ 128-bit standard-side unit; 256-bit Packet; CN=1..5 |
| H4 | PAIF/Flit + CRC9 (poly 0x119) + ARQ | clk_hipi | PAIF 768-bit; Flit payload 48-byte; ARQ profile FROZEN 2026-07-11 (OI-HIPI-002 closed): timeout=500ns=250 cycles, retry=3, replay window=512 Flit entries, seq=16-bit, 4 TC queues × 8 entries, Packet/Flit credit DISABLED |
| H5 | `hipi_bulk_adapter` AXI4 master | clk_hipi | IDs 0x10..0x17; OS≤8; INCR ≤16 beats ≤2 KiB |
| H6 (WPB-04) | `hipi_mem_cdc_bridge` channel-complete AXI async (`cbb_async_fifo_gray` × 5 channels, **Option A FROZEN: AW/B/AR depth 16, W/R depth 128**, WIDTHS {126/1178/35/126/1060}, SyncStages=2; CDC-03) | clk_hipi → clk_mem | preserve AW owner through WLAST; BID/RID; burst boundary; duplicate suppression |
| H7 | merge into S4 fabric → S5 controller → S6 stack | clk_mem | (same as compute path) |

### 3.1 CDC-03 depth+width proof (G3 closure 2026-07-11: Option A FROZEN)

`clock_reset_crossing_matrix.yaml CDC-03 per_channel_proof_option_A_frozen` 给出 AW/W/B/AR/R 五通道独立 depth 证明。HIPI bulk ≤16-beat INCR，OS≤8 → worst-case 8×16=128 beats 在 W/R 通道在途。**Option A FROZEN 2026-07-11**: W/R depth=128 (128+2 Gray → pow2), AW/B/AR depth=16 (8+2 → pow2); NO admission-credit shaper; M11↔M12 standard AXI VALID/READY backpressure only. Option B (depth 64 + credit shaper) WITHDRAWN. WIDTHS recomputed from mas/interfaces/axi4_1024_project.yaml: {AW/AR=126, W=1178, B=35, R=1060} (25b sideband).

**RTL binding**：`hipi_mem_cdc_bridge` 例化 5 个 per-channel `cbb_async_fifo_gray` instances，PascalCase params：AW(126/16), W(1178/128), B(35/16), AR(126/16), R(1060/128), all SyncStages=2。实现 channel-complete 的 AW-owner-through-WLAST / BID-RID-routing / burst-boundary / duplicate-suppression 不变量。

## 4. Control datapath pipeline (TC_CTRL)

| Stage | Module | Clock | Operation |
|---|---|---|---|
| C1 | HIPI external sideband + control adapter | clk_hipi + clk_hipi_sb (250 MHz SDR) | AXI4-Lite master |
| C2 (CDC-04) | `hipi_ctrl_cdc_bridge` (full-duplex `cbb_req_ack_sync` ×2: request 120b clk_hipi→clk_sys + response 51b clk_sys→clk_hipi, 1-outstanding async) | clk_hipi ↔ clk_sys | preserve lifecycle policy + quiescent ingress + response correlation (1:1) + read-data return (RDATA[31:0]) + WSTRB conservation + sticky event no-loss (Round C3E: H-A/M-A closed) |
| C3 | `ctrl_ingress_mux` (M06) | clk_sys | single active owner; quiescent switch (see `fsm/top_level_coordination_fsm.md §5`) |
| C4 | `axil_ctrl_fabric_1m2s` (M07, `cbb_axi_lite_register_slice` per slave) | clk_sys | 32-bit; 1M × 2S; data-plane-independent availability (SYS-022) |
| C5 | `gpgpu_cmd_csr_adapter` slave → pack descriptor → `GPU.io_host_req` | clk_sys → clk_gpgpu | shadow descriptor + atomic doorbell commit + active snapshot + launch_sequence |

## 5. Outstanding / ID budget (MAS-level)

见 `arch_spec/data_flow.md §8` + `arch_spec/ID/requester_id_map.yaml`。摘要：
- GPGPU `0x00..0x0F` ≤16 outstanding；raw source[15:0] 全保存在 16-entry scoreboard
- HIPI bulk `0x10..0x17` ≤8 outstanding；per-HIPI-transaction-sequence
- Total data-fabric OS ≤24
- AXI-Lite control 1 outstanding（no ID）
- per-ID ordered；no cross-ID reorder；no ID reuse before terminal response
- unused IDs 0x18..0xFF illegal → decoder fault + first-fault record

## 6. RAS / debug datapath

`TC_RAS` 不经 mem fabric：sideband events + privileged CSR read via `hipi_ctrl_cdc_bridge` (CDC-04 sticky event) 或 `dram_stack_controller → clk_sys` 的 first-fault counter snapshot (CDC-05)。`jtag_tap_debug_gateway`（M16）经 TCK → clk_sys CDC (CDC-06, `cbb_async_fifo_gray` WIDTH=32 DEPTH=4) 进入 control fabric；LOCKED 仅 safe-status allowlist。DFT scan/MBIST/stack-test 经 dedicated port；与 functional datapath 互斥（test-mode truth table，OCC 隔离）。

## 7. Forbidden structures (SYS-055, lint-enforced)

- input_to_output_combinational_path
- unbudgeted_zero_stage_1024bit_path_assumption
- unsynchronized_multi_bit_clock_domain_crossing
- independent_AXI_channel_crossing_without_AW_W_and_BID_RID_context_preservation
- frozen_core_modification_for_timing_closure

---

**本 datapath 文件与 `arch_spec/data_flow.md` 双向对齐。G3 closure 2026-07-11: M09 depth=32, M12 Option A FROZEN {AW/B/AR depth 16, W/R depth 128}, WIDTHS {126/1178/35/126/1060} 对 M09/M12 是 RTL 强制约束（`bb-rtl-coder` 必须例化 per-channel CDC FIFO with these exact params，narrower 参数化违反 CDC-02/03 stability contract）。**
