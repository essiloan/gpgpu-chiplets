---
title: "GPGPU Chiplets — Data Flow"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-11
revision: "data-flow-v1"
parent_authority: "arch_doc.md"
current_gate: G2_ARCH
next_gate: G3_MAS
target_pdk: asap7
flow: cadence
scope: chip
language: zh-CN
---

# GPGPU Chiplets — Data Flow

> 本文件与 `arch_doc.md` + `workflow.md` 同属 bba-architect IO contract 三件套。
> 描述四类数据路径（host command / model provisioning / GPGPU compute / result readback）+ control plane + RAS/test path，并显式标注每段的 clock domain、CDC bridge、outstanding/ID、latency budget。

## 1. Data plane overview (Mermaid)

```mermaid
flowchart LR
    subgraph EXT[External Host CPU / runtime / driver / reference model]
        H[Host SW]
    end

    subgraph HIPIDOM[clk_hipi domain]
        EP[hipi_endpoint<br/>AXI-only 128b unit / 256b Packet / CN / PAIF / Flit / CRC9 / ARQ]
        HB[hipi_bulk_adapter<br/>AXI4 master, IDs 0x10..0x17, OS<=8]
        HC[hipi_ctrl_adapter<br/>AXI4-Lite master]
    end

    subgraph SYSDOM[clk_sys domain]
        IM[ctrl_ingress_mux<br/>1 active owner, quiescent switch]
        CF[axil_ctrl_fabric_1m2s<br/>32-bit, 1M x 2S]
        CSR[system_csr]  // M05 canonical; mas-round alias: system_csr_debug_status
        LSC[local_system_controller]
        SEC[security_policy_agent]
        GA[gpgpu_cmd_csr_adapter]
    end

    subgraph GPUDOM[clk_gpgpu domain]
        GWR[gpgpu_subsystem_wrapper]
        GADP[gpgpu_tl_to_axi_mem_adapter<br/>+ source_id_remap_scoreboard 16-entry]
        GPU[frozen GPU<br/>2 SM / 1 cluster / 8 warps/SM / 32 threads/warp]
    end

    subgraph MEMDOM[clk_mem domain]
        FAB[axi_mem_fabric_2m1s<br/>1024-bit, 2M x 1S, RR + bounded FP]
        DSC[dram_stack_controller<br/>32-context scheduler]
        DBB[dram_stack_blackbox<br/>1 base + 4 data dies, 1 GiB]
    end

    H -->|HIPI 2.5D<br/>4TX+4RX 8 Gbit/s/IO| EP
    EP -->|bulk AW/W/B/AR/R 1024-bit| HB
    EP -->|AXI-Lite + sideband| HC

    HB -->|hipi_mem_cdc_bridge<br/>channel-complete async| FAB
    HC -->|hipi_ctrl_cdc_bridge<br/>1-outstanding async| IM
    IM --> CF
    CF --> GA
    CF --> CSR
    GA -->|io_host_req| GPU
    GPU -->|io_host_rsp| GA

    GPU -->|io_out_a_0 / io_out_d_0<br/>1024-bit TL-like A/D| GADP
    GADP -->|gpgpu_mem_cdc_bridge<br/>dual-clock FIFO| FAB
    FAB --> DSC
    DSC -->|project-defined 1024-bit wide-TSV<br/>cmd/tag/status + wdata + rdata + ecc| DBB
    DBB --> DSC
    DSC --> FAB

    LSC -.->|clk_sys -| SEC
    LSC -.->|clk_sys -| CSR
    SEC -.->|firewall policy| FAB
    SEC -.->|firewall policy| HB
```

## 2. Path 1: Host command (launch) — `TC_CTRL`

```text
host SW
  → HIPI 2.5D link (clk_hipi)
  → hipi_endpoint (AXI-only profile decode, CN mapping)
  → hipi_ctrl_adapter (AXI4-Lite master, clk_hipi)
  → hipi_ctrl_cdc_bridge (1-outstanding async req/resp, clk_hipi → clk_sys)
  → ctrl_ingress_mux (exactly-one active owner; LOCKED = safe-status allowlist only)
  → axil_ctrl_fabric_1m2s (clk_sys)
  → gpgpu_cmd_csr_adapter slave (clk_sys)
  → [CDC inside wrapper] gpgpu_cmd_csr_adapter packs descriptor → GPU.io_host_req (clk_gpgpu)
  → GPU accepts → unique launch_sequence latched
  → completion/fault record via GPU.io_host_rsp → gpgpu_cmd_csr_adapter → system_csr (clk_sys)
```

**Invariants**：shadow descriptor + atomic doorbell commit + active snapshot (SYS-048/053)；duplicate transport sequence / doorbell 永不产生二次 side effect；torn descriptor / busy write / stale completion 全 fail-closed。

## 3. Path 2: Model provisioning — `TC_WR`

```text
host SW pinned/non-cacheable buffer
  → HIPI 2.5D link (clk_hipi)
  → hipi_endpoint bulk path
  → hipi_bulk_adapter (AXI4 master, IDs 0x10..0x17, OS<=8, INCR ≤16 beats ≤2 KiB)
  → hipi_mem_cdc_bridge (channel-complete AXI async, clk_hipi → clk_mem)
  → axi_mem_fabric_2m1s (1024-bit, clk_mem; AW locks write_owner through WLAST)
  → static address firewall check (security_policy_agent, default-deny)
  → dram_stack_controller (AXI slave, clk_mem)
  → dram_stack_blackbox (1 GiB)
  → explicit fence (HOST_OWNED → DEVICE_OWNED transition)
```

**Invariants**：DEVICE_OWNED buffer 拒绝 HIPI bulk R/W；HIPI bulk 禁止跨 4 KiB / DRAM aperture / ownership buffer boundary；DENERR sink 完整消费 W beats。

## 4. Path 3: GPGPU compute → DRAM — primary token datapath

```text
GPU (clk_gpgpu)
  → io_out_a_0 / io_out_d_0 (1024-bit TL-like A/D, source[15:0], mask[127:0], poison)
  → gpgpu_tl_to_axi_mem_adapter
      - preserves 128-byte beat, ARLEN/AWLEN=0, WLAST=1
      - source_id_remap_scoreboard (16-entry, full 16-bit raw source preserved)
      - downstream AXI ID allocated from 0x00..0x0F, no reuse before terminal response
  → AXI4 master into gpgpu_mem_cdc_bridge
  → gpgpu_mem_cdc_bridge (dual-clock protocol FIFO, clk_gpgpu → clk_mem)
  → axi_mem_fabric_2m1s (clk_mem; per-request RR with bounded forward progress vs HIPI)
  → dram_stack_controller (open-row tracker, layer/bank-group/bank decode, refresh, ECC, thermal)
  → dram_stack_blackbox (4 data die layer interleave, 64 banks)
  → response: rdata[1023:0] + ecc_status → dram_stack_controller → fabric → CDC → adapter → GPU.io_out_d_0
```

**Invariants (SYS-028/046/051/055/061/062)**：
- 128-byte beat 单 beat per accepted raw request；不支持 WRAP/FIXED/narrow
- source 截断/alias/ID reuse-before-terminal-response 全禁止
- 每个 1024-bit boundary 必须有显式 register-slice/skid/queue/dual-clock-FIFO + latency budget
- 无 input-to-output combinational path
- DRAM 500 MHz cycle contract: row hit/miss/write/turnaround/refresh-int/refresh-block/scrub = 24/48/20/4/3900/32/4096
- burst ≤16 beats / 2 KiB；不得跨 4 KiB / aperture / ownership boundary

## 5. Path 4: Result readback — `TC_RD`

```text
dram_stack_blackbox → dram_stack_controller → axi_mem_fabric_2m1s
  → hipi_bulk_adapter (AR/R only, via hipi_mem_cdc_bridge)
  → hipi_endpoint → HIPI link → host
```

**Invariants**：只在 buffer ownership = `RESULT_READY` 时允许；faulted result 只暴露诊断 + 允许只读 region；completion/fault 必须与 launch_sequence 匹配。

## 6. Path 5: RAS / sideband / TC_RAS

`TC_RAS` 不走 bulk data fabric；使用 sideband events + privileged CSR read（`clk_hipi_sb` 250 MHz SDR + `clk_sys` CSR）。first-fault sticky；独立 queue，不被 TC_WR/TC_RD 饱和。`TC_RAS` 经 `hipi_ctrl_cdc_bridge` 进入 control plane，不经过 mem fabric。

## 7. CDC boundary latency budget (SYS-055)

每个 1024-bit AXI channel boundary 必须在 `SYS/wide_datapath_pipeline_budget.yaml` 登记：boundary name / allowed structure / depth / added src cycles / added dst cycles / reset behavior / verification owner。

| Boundary | Primitive | Required budget impact |
|---|---|---|
| Raw GPGPU → memory adapter | project-owned input skid/register (不得改 raw core port) | request acceptance, source scoreboard alloc latency, clk_gpgpu timing |
| Adapter (clk_gpgpu) → data fabric (clk_mem) | dual-clock protocol FIFO + AXI register slice | pointer CDC, VALID/READY stability, backpressure, depth, added cycles both sides |
| Data fabric arbitration | registered grant/owner (no combinational READY loop) | AW/W owner lock, AR/AW fairness, mux depth |
| HIPI bulk (clk_hipi) → data fabric (clk_mem) | channel-complete AXI CDC bridge | AW/W owner context, BID/RID routing, burst atomicity, queue depth |
| Data fabric → dram_stack_controller | output skid/register + response register | R/B routing, timeout, service latency |
| dram_stack_controller → logical wide-TSV blackbox | project-owned cmd/data/status pipeline | layer/bank decode, inter-die timing, clocking, PHY/package budget |

**Prohibited (SYS-055)**：input-to-output combinational path / unbudgeted zero-stage 1024-bit assumption / unsynchronized multi-bit CDC / independent AXI channel crossing without AW/W and BID/RID context / frozen-core modification for timing.

## 8. Outstanding & ID namespace summary

| Initiator | Downstream AXI ID pool | Outstanding limit | Ordering domain |
|---|---|---|---|
| GPGPU memory adapter | `0x00..0x0F` | 16 | per-allocated-ID ordered; no cross-ID reorder |
| HIPI bulk adapter | `0x10..0x17` | 8 | per HIPI transaction sequence; ordered per sequence |
| AXI-Lite control (HIPI/JTAG mux) | n/a (AXI-Lite no ID) | 1 (single active owner) | per-owner quiescent |
| Unused | `0x18..0xFF` | — | illegal in baseline |

**Total data fabric OS budget** = 24. Arbiter 必须提供 bounded forward progress（age-counter override），具体 cycle bound 由 `traffic_matrix.yaml` + DRAM behavioral timing evidence 冻结（OI-PERF-001..006）。

## 9. Firewall / access matrix (static; SYS-009)

| Initiator | DRAM aperture | GPGPU cmd CSR | System CSR/debug | Reserved/unknown |
|---|---|---|---|---|
| GPGPU memory adapter | R/W within `gpgpu_mem_window` | deny | deny | deterministic DECERR/error/poison + first-fault |
| HIPI bulk adapter | R/W in lifecycle-allowed host aperture | deny | deny | AXI DECERR + first-fault |
| HIPI control / authorized JTAG mux | deny | R/W by lifecycle policy | R/W by lifecycle/debug policy | AXI-Lite DECERR + audit |
| Local system controller | direct local-control signals; 非 AXI master | direct ownership | direct ownership | n/a |

所有 region non-overlapping；address/ID decode 由 `ID/address_map.yaml` 单源生成 RTL/header/RAL/doc。

---

**data_flow.md 随 `arch_doc.md` 一同冻结 G2_ARCH。下游 MAS 必须把上述 9 节映射到 `mas/datapath/*` 与每个 module 的 datapath.md。**
