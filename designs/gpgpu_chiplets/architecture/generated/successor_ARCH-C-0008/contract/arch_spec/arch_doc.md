---
title: "GPGPU Chiplets — Architecture Document (arch_doc)"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v1-aligned-to-prd-2026-07-11"
parent_authority: "../../PRD.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "designs/gpgpu_chiplets/idea/00-system-architecture-overview.md"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md"
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md"
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md"
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md"
  - "designs/gpgpu_chiplets/idea/05-clock-reset-power-and-physical-closure.md"
  - "designs/gpgpu_chiplets/idea/06-performance-ppa-and-workload-closure.md"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md"
  - "designs/gpgpu_chiplets/idea/08-optimization-and-change-control.md"
  - "designs/gpgpu_chiplets/idea/parsed_idea.json"
current_gate: G2_ARCH
next_gate: G3_MAS
target_pdk: asap7
flow: cadence
scope: chip
language: zh-CN
---

# GPGPU Chiplets — Architecture Document

> 本 `arch_doc.md` 由 `bb-arch` 从冻结 PRD + idea 规范文档集（00..08 + parsed_idea.json）派生。
> 规范优先级与 PRD §1 一致：SYS-001..SYS-075 + G0..G4 gates > 主文档冻结决策 > 领域子文档 > 参数冻结报告 > parsed_idea.json > SVG > informative。
> 本文件与 PRD 互为约束：不得恢复 mixed 2M×3S、非 HIPI D2D、独立 compute/NPU/SRAM chiplet、未授权 GPGPU core edit、1/2 GHz baseline build、coherency、runtime DVFS、strap selector 或 placeholder-as-compliance claim。

## 1. Architecture thesis (one-paragraph summary)

`gpgpu_chiplets` 是 **external-hosted、single-logic-die、HIPI-attached AI-inference chiplet**：单 ASAP7 logic die 内冻结复用一个 Ventus 2-SM GPGPU（raw top = `GPU`），外包 `gpgpu_subsystem_wrapper`；外部 host 唯一通过 GB/T 46280.1-.5-2025 HIPI AXI-only profile（2.5D physical part）接入；logic die 上方 3D DRAM stack（1 base/interface die + 4 × 256 MiB data dies = 1 GiB `MEM1G_4H`）经 project-defined 1024-bit wide-TSV 提供权重/KV/workspace 的 device-local 存储；逻辑 die 内部用 1024-bit AXI4 `2M×1S` data fabric + 独立 32-bit AXI4-Lite `1M×2S` control fabric；四个独立异步默认的 500 MHz 功能域（`clk_sys/clk_gpgpu/clk_mem/clk_hipi`）以 `CLKPLAN_F0_500` 为唯一 authoritative plan，250 MHz SDR sideband、4 GHz DDR PHY blackbox、25 MHz JTAG、50 MHz scan 为独立辅助时钟；交付边界 = no-tapeout，到 synthesis/P&R/DRC-LVS/GDSII/timing-area-power report 为止。

### 1.1 Topology freeze

| 项 | 冻结值 | 来源 |
|---|---|---|
| Logic die count | 1（ASAP7 7nm） | SYS-020 / REQ-COMPUTE-001 |
| Compute subsystem | 1 frozen GPGPU subsystem = `gpgpu_subsystem_wrapper` 内的 `GPU`（287 modules, 2 SM, 1 cluster, 8 warps/SM, 32 threads/warp） | SYS-021 / REQ-COMPUTE-002 |
| DRAM stack | 1 stack = 1 base/interface + 4 × 256 MiB data dies = 1 GiB `MEM1G_4H`，64 banks，1024-bit wide-TSV | SYS-024 / REQ-MEM-001 |
| D2D | HIPI-only（GB/T 46280.1-.5-2025 series；AXI-only profile；2.5D physical part） | SYS-023 / REQ-IO-002 |
| On-die host CPU | 无（host 经 HIPI 接入） | SYS-023 / PRD §6 |

**禁止拓扑**（D-level 决策、SYS-020、banned_baseline_scope）：第二 compute/NPU/Tensor tile、独立 SRAM/cache chiplet、independent memory/IO hub chiplet、compute-to-compute peer path、PCIe/UCIe/CXL/BoW/AIB/CHI-C2C host attach。

### 1.2 Canonical hierarchy (MAS target)

```text
gpgpu_chiplet_top                       (clk_sys 域 root)
├── clock_reset_manager                 (clk_sys, 4 root generators, no plan selector)
├── local_system_controller             (clk_sys, boot sequencer, telemetry)
├── security_policy_agent               (clk_sys, modeled policy/auth-result; NOT a RoT)
├── system_csr                          (clk_sys, status / identity / capability / fault)
├── ctrl_ingress_mux                    (clk_sys, single HIPI-or-JTAG owner, quiescent switch)
├── axil_ctrl_fabric_1m2s               (clk_sys, 32-bit AXI4-Lite, 1M × 2S)
│   ├── slave 0: gpgpu_cmd_csr_adapter
│   └── slave 1: system_csr  [MAS-round alias: system_csr_debug_status]
├── gpgpu_subsystem_wrapper             (clk_gpgpu)
│   ├── gpgpu_cmd_csr_adapter           (AXI4-Lite ↔ GPU.io_host_req/rsp)
│   ├── gpgpu_tl_to_axi_mem_adapter     (GPU.io_out_a/d_0 ↔ AXI4, 1024-bit)
│   ├── gpgpu_status_perf_adapter       (inst_cnt / cycle_cnt / icache_inv / watchdog)
│   ├── source_id_remap_scoreboard      (16-entry, 16-bit raw source preservation)
│   └── GPU                             (frozen, 287 modules, rtl/gpgpu/**)
├── gpgpu_mem_cdc_bridge                (clk_gpgpu ↔ clk_mem, dual-clock protocol FIFO)
├── hipi_endpoint                       (clk_hipi, AXI-only profile + 2.5D logic PHY)
├── hipi_mem_cdc_bridge                 (clk_hipi ↔ clk_mem, channel-complete AXI async)
├── hipi_ctrl_cdc_bridge                (clk_hipi ↔ clk_sys, 1-outstanding AXI-Lite async)
├── axi_mem_fabric_2m1s                 (clk_mem, 1024-bit AXI4, 2M × 1S, RR + bounded FP)
│   ├── master 0: gpgpu_memory_adapter  (IDs 0x00..0x0F, ≤16 outstanding)
│   └── master 1: hipi_bulk_adapter     (IDs 0x10..0x17, ≤8  outstanding)
├── dram_stack_controller               (clk_mem, ASAP7 synthesizable, 32-context scheduler)
├── dram_stack_blackbox                 (model-only, 1 base/interface + 4 data dies)
├── jtag_tap_debug_gateway              (TCK ↔ clk_sys CDC, lifecycle-gated)
├── dft_scan_mbist_controller           (dedicated scan port + OCC + MBIST)
└── multidie_stack_test_wrapper         (IEEE 1838-like, 6-die chain, 16-bit FPP)
```

## 2. Module inventory & REQ_ID allocation

> REQ_ID 命名空间：PRD 的 REQ-SYS-### 映射到 SYS-001..SYS-075；本节把 SYS 进一步分解到模块级 `REQ-M##-F##`。完整 75 条 SYS 追溯在 `SYS/requirement_traceability.yaml`（SYS-044 强制 75/75 覆盖、无 orphan）。
> **Module count = 18 canonical**（与 `mas/mas.json::modules[]` 一一对应；无 M##a/M##b 子编号）。两条 HIPI CDC bridge（`hipi_mem_cdc_bridge` + `hipi_ctrl_cdc_bridge`）与 `ctrl_ingress_mux` / `axil_ctrl_fabric_1m2s` 都是独立 top-level entry，因为它们有独立时钟/接口且 RTL 独立例化。

| Module ID | 模块 | 类型 | owning REQ (代表性) | 关键 SYS |
|---|---|---|---|---|
| M01 | `gpgpu_chiplet_top` | top | REQ-M01-F01..F08 | SYS-001, 020, 022, 041, 071, 073 |
| M02 | `clock_reset_manager` | clock/reset | REQ-M02-F01..F06 | SYS-071, 072, 073, 074, 075 |
| M03 | `local_system_controller` | management | REQ-M03-F01..F04 | SYS-001, 037, 038 |
| M04 | `security_policy_agent` | security | REQ-M04-F01..F05 | SYS-002, 009, 013, 037, 039 |
| M05 | `system_csr` | csr | REQ-M05-F01..F03 | SYS-036, 037, 049 |
| M06 | `ctrl_ingress_mux` | interconnect | REQ-M06-F01..F02 | SYS-022, 052 |
| M07 | `axil_ctrl_fabric_1m2s` | interconnect | REQ-M07-F01..F02 | SYS-022, 052 |
| M08 | `gpgpu_subsystem_wrapper`（含 `gpgpu_cmd_csr_adapter`, `gpgpu_tl_to_axi_mem_adapter`, `source_id_remap_scoreboard`, `gpgpu_status_perf_adapter`, frozen `GPU`） | compute | REQ-M08-F01..F08 | SYS-021, 027, 028, 046, 070 |
| M09 | `gpgpu_mem_cdc_bridge` | cdc | REQ-M09-F01..F03 | SYS-041, 055 |
| M10 | `axi_mem_fabric_2m1s` | interconnect | REQ-M10-F01..F05 | SYS-022, 047, 051, 055 |
| M11 | `hipi_endpoint`（含 width converter + Packet/CN + PAIF/Flit/CRC9/ARQ (no ECC10/FEC) + 2.5D logic PHY behavioral） | io/d2d | REQ-M11-F01..F08 | SYS-023, 034, 054, 064, 065 |
| M12 | `hipi_mem_cdc_bridge` | cdc | REQ-M12-F01..F02 | SYS-041, 055 |
| M13 | `hipi_ctrl_cdc_bridge` | cdc | REQ-M13-F01 | SYS-041, 055 |
| M14 | `dram_stack_controller` | storage | REQ-M14-F01..F06 | SYS-024, 029, 030, 061, 062, 063 |
| M15 | `dram_stack_blackbox`（base/interface + 4 data dies） | storage/blackbox | REQ-M15-F01..F04 | SYS-024, 030, 063 |
| M16 | `jtag_tap_debug_gateway` | debug | REQ-M16-F01..F04 | SYS-013, 043, 057 |
| M17 | `dft_scan_mbist_controller` | dft | REQ-M17-F01..F05 | SYS-043, 058, 059 |
| M18 | `multidie_stack_test_wrapper` | dft/die-stack | REQ-M18-F01..F03 | SYS-014, 043, 060 |

> 这 18 个 module ID 是 MAS 的 target（与 `mas/mas.json::modules[]` 18 entries 1:1；§3 进一步细化接口）；每个在 `mas/M##_*/` 下产出 5 文件（MAS/FSM/datapath/verification/DFT）。

## 3. Top-level interface inventory (authoritative; SYS-049)

> 完整 schema 化版本在 `SYS/top_level_interface_inventory.yaml`。每个接口标注 protocol/width/direction/clock/reset/owner/implementation_status/evidence_status/tbd_owner。

| Interface bundle | Protocol / width | Direction | Clock / Reset | Owner | impl status | evidence gap |
|---|---|---|---|---|---|---|
| `por_n` | async active-low | in | n/a (async POR) | clock_reset | authoritative | none |
| `ref_clk` | 25 MHz reference | in | n/a | clock_reset | modeled-reference-input | OI-CLK-001 |
| `clk_sys` / `rst_sys_n` | 500 MHz / 2.0 ns functional root | **internal** (generated by M02 clock_reset_manager from ref_clk) | self | clock_reset | authoritative | OI-CLK-001..006 (PLL source blackbox instantiation inside M02) |
| `clk_gpgpu` / `rst_gpgpu_n` | 500 MHz | **internal** (M02) | self | clock_reset / gpgpu | authoritative | OI-CLK-001..006 |
| `clk_mem` / `rst_mem_n` | 500 MHz | **internal** (M02) | self | clock_reset / memory | authoritative | OI-CLK-001..006 |
| `clk_hipi` / `rst_hipi_n` | 500 MHz | **internal** (M02) | self | clock_reset / d2d | authoritative | OI-CLK-001..006 |
| `clk_hipi_sb` | 250 MHz SDR sideband | in/out | clk_hipi_sb | d2d | authoritative | none |
| `hipi_tx/rx_forwarded_clk[*]` | 4 GHz DDR PHY | in/out | per-lane recovered | d2d/package | modeled-PHY-package-blackbox | OI-HIPI-001..003 + OI-PKG-001..010 |
| HIPI 2.5D external bundle | 4 TX + 4 RX lanes × (32 data + 1 repair) IO, NRZ 8 Gbit/s/IO | inout | clk_hipi + PHY | d2d | authoritative-profile / package-blackbox | OI-HIPI-001..003, OI-PKG-001..010 |
| JTAG `TCK/TMS/TDI/TDO/TRST_n` (5 pins, frozen; TRST_n async active-low input scoped to TAP only) | IEEE 1149.1-style | in(TCK/TMS/TDI/TRST_n)/out(TDO) | TCK (25 nom / 50 max MHz) | dft_debug | authoritative-style (no compliance claim) | OI-DFT-001..004 (BSDL/pattern) |
| DFT dedicated (21 pins: test_mode/scan_clk/scan_enable/scan_in[7:0]/scan_out[7:0]/occ_capture/mbist_start/test_reset_n) | dedicated_compressed_scan | in(out scan_out[7:0])/out | scan_clk ≤50 MHz | dft | architecture-only | OI-DFT-001..004 |
| DRAM wide-TSV bundle (logical; 2342 wires: controller->blackbox 1228 (cmd16+cmd_tag8+addr48+cmd_valid+wdata1024+wmask128+wvalid+rready+wr_rsp_ready) + blackbox->controller 1114 (cmd_ready+wready+rdata1024+rdata_tag8+rvalid+rresp2+rpoison+ecc_status16+bist_repair_status8+thermal40+wr_rsp_valid+wr_rsp_tag8+wr_rsp_code2+wr_rsp_poison); separate unidirectional + tagged write-completion, manifest mas/interfaces/wide_tsv.yaml) | project_defined_wide_tsv_dram_native | out/in (blackbox boundary) | clk_mem (digital side) | memory | model-only | OI-MEM-001..006, OI-PKG-001..010 |
| IRQ (frozen top-level output, single pin, level-sensitive active-high, clk_sys, CSR-maskable; polling remains baseline) | single_level_pulse | out | clk_sys | management | authoritative | none |

**Rule (SYS-049)**：每个 top-level interface 必须在 `SYS/top_level_interface_inventory.yaml` 有完整 entry；wildcard port、未命名 lane、或未 owner 的 TBD 值不得进入 MAS/RTL。

## 4. Dual-fabric contract (SYS-022, REQ-IO-001)

| Fabric | Width / shape | Masters | Slaves | Arbitration | Outstanding | ID namespace | Key invariants |
|---|---|---|---|---|---|---|---|
| `axi_mem_fabric_2m1s` | AXI4 1024-bit data, 64-bit addr, 8-bit downstream ID, 2M × 1S | GPGPU memory adapter (`0x00..0x0F`, ≤16 OS); HIPI bulk adapter (`0x10..0x17`, ≤8 OS) | `dram_stack_controller` | per-request round-robin, bounded forward progress | total ≤24 | disjoint pools, no reuse before terminal R-last/B | AW locks write_owner through WLAST; no cross-master W interleave; BID/RID via live context; DECERR consumes orphan W; no input-to-output combinational path |
| `axil_ctrl_fabric_1m2s` | AXI4-Lite 32-bit data, 64-bit addr, no ID, 1M × 2S | lifecycle-authorized HIPI-or-JTAG via `ctrl_ingress_mux` | `gpgpu_cmd_csr_adapter`; `system_csr` (MAS-round alias: system_csr_debug_status) | n/a (single master); ingress ownership handover at quiescent point | 1 | n/a | data-plane-independent availability; DRAM saturation must not block control; LOCKED = safe-status allowlist only; exactly-one active owner; deterministic DECERR on unknown address |

完整契约见 `SYS/dual_axi_fabric_contract.md` + `SYS/axi_channel_ownership_and_burst_contract.md`。

## 5. HIPI D2D profile (selected; SYS-023/034/054/064/065)

| 层 | 标准 | 项目 selection | 状态 |
|---|---|---|---|
| 总则 | GB/T 46280.1-2025 | reference | authoritative |
| 协议层 | GB/T 46280.2-2025 | AXI-only profile; 128-bit standard-side unit; 256-bit Packet; CN=0/1/2/3/4/5 = padding/AW/AR/WDATA/RDATA/WRSP; HAI/custom disabled | authoritative (project selection) |
| 数据链路层 | GB/T 46280.3-2025 | 768-bit PAIF; 48-byte Flit payload; CRC9 (poly 0x119); bounded ARQ; ARQ timeout ≤500 ns; ≤3 negotiations | authoritative; replay buffer depth `TBD-blocking@G4_READY_FOR_RTL` |
| 2D PHY | GB/T 46280.4-2025 | **not selected** | not-selected |
| 2.5D PHY | GB/T 46280.5-2025 | NRZ source-synchronous; 4 TX + 4 RX lanes; 32 data + 1 repair IO/lane; 8 Gbit/s/IO; serial sideband 250 MHz SDR; forwarded/recovered clock 4 GHz DDR (blackbox) | authoritative (project selection); CPIF/package `TBD-blocking` |

**Project traffic classes**（不重定义标准 CN/VC）：`TC_CTRL`（identity/profile/descriptor/doorbell/completion/CSR/debug）、`TC_WR`（host model/weight load → DRAM aperture）、`TC_RD`（result readback / trace dump）、`TC_RAS`（sideband events + privileged CSR status）。`TC_CTRL/TC_RAS` 必须独立 queue/reserved progress，不被 `TC_WR/TC_RD` 饱和阻塞（SYS-003/012）。

**Non-path**：GPGPU↔DRAM 永远不经过 HIPI；stacked-memory TSV 不属于 HIPI。

完整矩阵见 `SYS/d2d_transport_profile.md` + `SYS/hipi_standard_profile_matrix.yaml`。

## 6. Memory subsystem (SYS-024/029/030/061/062/068)

### 6.1 Geometry & address map (frozen, MEM1G_4H)

| 参数 | 值 |
|---|---:|
| Stack count | 1 |
| Data dies | 4 × 256 MiB |
| Base/interface die | 1（无 user capacity） |
| Total user capacity | 1024 MiB (1 GiB) |
| Slices | 8 × 128-bit lockstep |
| Bank groups / data die | 2 |
| Banks / data die | 16 |
| Total banks | 64 |
| Capacity / bank | 16 MiB |
| Logical TSV payload | 1024 bit (+128 mask +72 ECC) |
| AXI beat | 128 byte |

DPA = `dpa[29:0]`：`byte=dpa[3:0] / slice=dpa[6:4] / layer=dpa[8:7] / bank_group=dpa[9] / column=dpa[19:10] / row=dpa[29:20]`。1 GiB bijection 强制可证（SYS-061）。

### 6.2 MEM1G_4H aperture (1 GiB, `0x0..0x3FFF_FFFF`)

| Region | DPA offset | Size | End exclusive |
|---|---:|---:|---:|
| Weight image | 0x0000_0000 | 416 MiB | 0x1A00_0000 |
| FP32 KV | 0x1A00_0000 | 96 MiB | 0x2000_0000 |
| Activation/workspace | 0x2000_0000 | 192 MiB | 0x2C00_0000 |
| Token I/O | 0x2C00_0000 | 16 MiB | 0x2D00_0000 |
| Runtime metadata | 0x2D00_0000 | 16 MiB | 0x2E00_0000 |
| Trace/fault/test | 0x2E00_0000 | 32 MiB | 0x3000_0000 |
| Reserved/guard | 0x3000_0000 | 256 MiB | 0x4000_0000 |

完整 mapping & timing 在 `SYS/dram_stack_geometry_and_address_map.yaml` + `SYS/dram_timing_refresh_ras_model.yaml`。

### 6.3 DRAM behavioral timing (500 MHz, model-only; SYS-062)

| Item | Cycles | Modeled ns |
|---|---:|---:|
| row hit | 24 | 48 |
| row miss | 48 | 96 |
| write commit | 20 | 40 |
| R/W turnaround | 4 | 8 |
| refresh interval/layer | 3900 | 7800 |
| refresh block | 32 | 64 |
| idle scrub interval | 4096 | 8192 |

Contexts: 32 total / 24 read / 8 write; max burst 16 beats (2 KiB, 不得跨 4 KiB / aperture / ownership boundary)。

## 7. Clock / reset / CDC (SYS-041/055/071..075)

### 7.1 Four functional domains (CLKPLAN_F0_500, sole authoritative)

| Domain | Reset | Owner | Freq / period | Notes |
|---|---|---|---|---|
| `clk_sys` | `rst_sys_n` | management/control/security/RAS/CSR/AXI-Lite fabric | 500 MHz / 2.0 ns | always-available management domain |
| `clk_gpgpu` | `rst_gpgpu_n` | `gpgpu_subsystem_wrapper` + frozen `GPU` | 500 MHz / 2.0 ns | frozen-core rearchitecture forbidden |
| `clk_mem` | `rst_mem_n` | 1024-bit AXI4 data fabric + memory-side CDC + `dram_stack_controller` | 500 MHz / 2.0 ns | DRAM timing in 500 MHz cycle contract |
| `clk_hipi` | `rst_hipi_n` | HIPI width conv + Packet/CN + PAIF/Flit/ARQ + link digital | 500 MHz / 2.0 ns | 768-bit × 500 MHz / 8 = 48 GB/s ideal PAIF digital |

同频不等于同步：四个 root 独立 source/CTS/reset/gating → 按异步 clock groups 处理。无 strap/CSR/runtime DVFS/live mux；任何频率变化需新建 architecture/profile revision + full reset/reprovisioning + regenerated SDC/MMMC/KPI。

### 7.2 Ancillary clocks (separate from functional roots)

| Clock | Freq | Mode | Status |
|---|---:|---|---|
| `ref_clk` | 25 MHz | reference input | modeled-reference-input |
| `clk_hipi_sb` | 250 MHz / 4.0 ns | SDR | authoritative |
| `hipi_tx_rx_forwarded_recovered` | 4 GHz / 250 ps | DDR | modeled-PHY-package-blackbox (8 Gbit/s/IO) |
| `jtag_tck` | 25 nom / 50 max MHz | — | authoritative-project-profile |
| `scan_shift_clk` | ≤50 MHz | shift | authoritative-project-profile |

### 7.3 CDC matrix (functional; full version in `SYS/clock_reset_crossing_matrix.yaml`)

| Source → Dest | Payload | Primitive | Preserves |
|---|---|---|---|
| `clk_sys` ↔ `clk_gpgpu` | launch descriptor / doorbell / completion / fault / counter snapshot | bounded async cmd/resp FIFO or req/ack mailbox | atomic doorbell; exactly-once side effect; coherent multi-bit snapshot |
| `clk_gpgpu` ↔ `clk_mem` | 1024-bit A/D req/resp + source[15:0] + mask + poison | depth-budgeted dual-clock protocol FIFO outside frozen core | full source/tag; ordering; backpressure; terminal response; reset epoch |
| `clk_hipi` ↔ `clk_mem` | AXI4 bulk AW/W/B/AR/R | channel-complete AXI async bridge | AW owner through WLAST; BID/RID; burst boundary; duplicate suppression |
| `clk_hipi` ↔ `clk_sys` | AXI4-Lite control + sideband event + link/status snapshot | single-outstanding async req/resp bridge + event handshake | lifecycle policy; quiescent ingress handover; response correlation; sticky event no-loss |
| `clk_mem` → `clk_sys` | DRAM init / RAS / thermal / first-fault / counters | synchronized level / sticky event handshake / request-captured snapshot | status coherency; first-fault retention; counter rollover rule |
| external PHY / TCK / scan_clk / POR → functional | serial / link / test / reset | dedicated PHY CDC / async FIFO / test-clock mux+lockup+OCC / reset synchronizer | signed off separately from functional CDC |

**Rule (SYS-041/055)**：每条 crossing 必须登记 payload class / primitive / depth / stability / reset relation / reset epoch / fixed profile / verification owner。所有 1024-bit AXI channel boundary 必须显式 register-slice/skid/queue/dual-clock-FIFO + latency budget；无 input-to-output combinational path（lint 强制）。

### 7.4 Reset sequence (SYS-073)

`por_n` async assert 所有 functional reset；local-clock 同步释放（≥2 stages）；顺序固定：`ref_clk 25 MHz valid → clk_sys alive + rst_sys_n release → profile/sideband identity lock → clk_hipi_sb 250 MHz alive → clk_hipi 500 MHz alive + rst_hipi_n release → sideband training → clk_mem 500 MHz alive + rst_mem_n release → DRAM repair/BIST/init → clk_gpgpu 500 MHz alive + rst_gpgpu_n release → data-plane enable`。`trst_n/test_reset_n` 仅作用于 TAP/DFT network，不替代功能 reset。每个 domain 使用单调 `reset_epoch` 检测跨 reset stale completion（late response = stale/fatal）。

## 8. Power / PPA envelope (SYS-045/050)

| Budget | Hard envelope | Implementation target | Margin |
|---|---:|---:|---:|
| Area | 80 mm² | ≤72 mm² | ≥10% |
| Power | 20 W | ≤18 W | ≥10% |

Hierarchical PPA budget（`SYS/ppa_budget.yaml`）：先测/估 frozen GPGPU，再把 residual implementation target 分配给 wrapper/fabrics/HIPI/controller/DFx。每 block status = `measured/estimated/modeled/unknown`，缺 evidence = `unknown`（不得记为零或 closed）。Reconciliation target：sum of all blocks ≤72 mm² / ≤18 W 在一个 named corner + activity context 下。

**Baseline 不实现 power-off / retention / isolation domain / runtime DVFS**（SYS-074）；只允许 wrapper-level enable 或 idle gate hook。Power states：`ON`（all open）/ `IDLE_CLOCK_GATED`（gpgpu_closed/hipi_data_closed/mem_data_closed/sys_management_open）。capability CSR 必须如实标记，禁止虚假 UPF/power-domain/RMA capability。

OI-PPA-001..003 = corner/voltage/activity-source `TBD-blocking`，未关闭前不得宣称 PPA closure。

## 9. Security / lifecycle / RAS (SYS-002/009/013/037/039)

### 9.1 State models (three distinct; SYS-037)

- **Security lifecycle**：`TEST / DEV / LOCKED`（不实现 RAW/PROD/RMA/SCRAP — 产品化 deferred）
- **System activity**：`RESET / EARLY_MGMT / INITIALIZING / OPERATIONAL / DEGRADED / RECOVERY`
- **HIPI link**：`RESET / SIDEBAND_ALIVE / PROFILE_CHECK / TRAINING / READY / RETRAIN / FATAL`
- （GB/T 46280 U0/U1/U2 link power 与上述正交；baseline 仅 U0，U1/U2 不实现不广告）

完整 interface-availability 矩阵在 `SYS/system_activity_interface_matrix.yaml`。

### 9.2 Threat model (modeled, not crypto)

Baseline policy stub + auth-result injection；**不**宣称 RoT / key storage / crypto / attestation / secure boot signature verification。资产/invariant 对应到 protect → detect → recover（详见 `SYS/security_threat_model.md`）。Security alert → first-fault + scoped reset；secret wipe 仅在真实 secret storage 存在后定义。

### 9.3 Buffer ownership (SYS-048/053)

`HOST_OWNED → DEVICE_OWNED → RESULT_READY → HOST_OWNED`。Doorbell acceptance = 唯一 commit point。DEVICE_OWNED buffer 拒绝 HIPI bulk R/W（fail closed）。Replay/duplicate transport sequence 或 doorbell 永不产生二次 DRAM/CSR/launch side effect（exactly-once scoreboard）。

## 10. DFT architecture (SYS-014/043/057..060)

| Entry | 接口 | 角色 | 状态 |
|---|---|---|---|
| Package JTAG (IEEE 1149.1-style) | TCK/TMS/TDI/TDO (+TRST_n) | TAP controller + boundary scan + lifecycle-gated debug gateway + instrument network | architecture-style (无 compliance claim 直到 BSDL/pattern) |
| Dedicated scan port (8-bit compressed) | test_mode/scan_clk/scan_enable/scan_in[7:0]/scan_out[7:0]/occ_capture/mbist_start/test_reset_n | 6 partitions × 16 internal chains, 16:1 nominal compression, OCC at-speed capture | architecture-target (无 insertion/coverage report) |
| Embedded instrument network | JTAG data register access → scan ctrl / MBIST / stack BIST / HIPI PRBS / TSV test / fault snapshot | segment enable + access permission table | architecture-target |
| IEEE 1838-like multidie wrapper | per-die DWR + bypass + SCM + 16-bit project FPP; chain order: package TAP → logic_die → base/interface → data0..3 → TDO | pre/partial/full/post-package/board-level test | architecture-like (无 compliance claim) |

**JTAG instructions**（最小集）：`BYPASS / IDCODE / SAMPLE_PRELOAD / EXTEST / HIGHZ / DBG_ACCESS / DFT_CTRL / MBIST_ACCESS / STACK_TEST_ACCESS / HIPI_TEST_ACCESS`。`BYPASS/IDCODE` 全 lifecycle safe；destructive 在 TEST only；`DBG_ACCESS` 在 DEV 需 explicit auth-result，在 LOCKED 仅 safe-status allowlist。

**Coverage targets**：stuck-at ≥99%、transition ≥90%（denominator 显式列出 blackbox / X / exclusion）。MBIST March-C / checkerboard / walking / address uniqueness；DRAM stack 64-bank layer-aware BIST；SECDED 每 128-bit slice；spare rows = 2/bank；spare TSV path = 1/slice。

完整 plan 在 `SYS/dft_scan_atpg_mbist_plan.yaml` + `SYS/multidie_test_access_and_tsv_bist.md` + `SYS/test_access_port_inventory.yaml`。

## 11. Performance / KPI envelope (SYS-026/042/066..069)

所有 KPI status = `target-not-demonstrated` 直到 metric profile + reproducible evidence 完成。`SYS/kpi_qualification.yaml` 冻结 6 profile：`P0-FUNCTIONAL`、`P0-WARM-PERF`、`P1-CORRECTNESS`、`P1-WARM-PERF`、`COLD-PROVISION`、`MEM-SUSTAINED`。统计：5 warmup + 30 measured；report min/median/p95/max；不得只选平均值。

| Profile | 关键边界 | target |
|---|---|---|
| P0-WARM-PERF | stories15M FP32, 128-token prompt / 128-token output | warm TTFT ≤200 ms; decode ≥100 token/s |
| P1-WARM-PERF | SmolLM2-360M W8/FP32, 256/256, context cap=1024 | warm TTFT ≤5000 ms; decode ≥10 token/s; median ITL ≤100 ms; p95 ITL ≤150 ms |
| COLD-PROVISION | 含 HIPI load + size/rev check + fence + launch + first output | P0 ≤100 ms; P1 ≤1000 ms |
| MEM-SUSTAINED | 1 GiB/64-bank synthetic | ≥38.4 GB/s sustained（不得按 64 GB/s peak 判 pass）|

## 12. Architecture artifact inventory (63 required; parsed_idea.json §required_architecture_artifacts)

完整 63 个 artifact 列表（SYS=56 / ID=5 / REG=1 + 1 SYS model+region+operator triad）在 `parsed_idea.json::required_architecture_artifacts` 与 `SYS/requirement_traceability.yaml`。本 arch_spec 目录本次产出覆盖：

- 三件套（`arch_doc.md` / `data_flow.md` / `workflow.md`，本 agent IO contract 强制）
- `SYS/` 关键契约（system_architecture / logic_die_partitioning / ventus_reuse_contract / gpgpu_subsystem_wrapper_contract / gpgpu_tl_to_axi_adapter_contract / source_id_remap_contract / dual_axi_fabric_contract / axi_channel_ownership_and_burst_contract / wide_datapath_pipeline_budget / top_level_interface_inventory / traffic_matrix / d2d_transport_profile / hipi_standard_profile_matrix / memory_subsystem_contract / dram_blackbox_model / dram_blackbox_architecture / dram_stack_geometry_and_address_map / dram_timing_refresh_ras_model / dram_stack_controller_contract / dram_stack_tsv_contract / memory_ownership_and_firewall_contract / minimal_address_firewall_contract / host_runtime_abi / minimal_host_command_abi / boot_lifecycle_security / security_threat_model / firmware_resilience_contract / ras_fault_containment / dfx_test_access / jtag_tap_and_debug_access / dft_scan_atpg_mbist_plan / multidie_test_access_and_tsv_bist / test_access_port_inventory / package_phy_thermal_contract / package_stack_budget / clock_domain_frequency_plan / clock_generation_and_test_clock_contract / clock_reset_crossing_matrix / multiclock_mmmc_scenarios / power_state_table / physical_flow_contract / ppa_budget / performance_model / workload_performance_budget / kpi_qualification / complexity_budget_and_phase_gates / open_item_ledger / requirement_traceability / system_operational_scenarios / system_activity_interface_matrix / chiplet_identity_and_compatibility / workload_target_open_llm_profiles / model_quantization_and_image_contract / model_memory_region_map / llm_operator_and_execution_schedule / llm_acceptance_matrix / minimal_address_firewall_contract / minimal_host_command_abi / dram_stack_controller_contract）
- `ID/`（address_map / interrupt_map / requester_id_map / chiplet_id_map / error_code）
- `REG/system_registers.rdl`

> **G2_ARCH artifact completeness (arch-v2-g2-strict-rebuild)**: 全部 63 个 required_architecture_artifacts 已物化并位于 `arch_spec/SYS|ID|REG/` 下。每个 artifact 含可执行合同、权威 idea 源引用、status、owner、verification method 与交叉引用；无 title-only 文件，无 stub/planned-for-MAS-expansion/按需展开/其余-stub 旁路措辞。所有 63 个 artifact 在 `SYS/requirement_traceability.yaml` 登记 owning_artifact 路径（路径必须存在）。M05 canonical 名称在 arch_spec 内统一为 `system_csr`（mas-side 别名 `system_csr_debug_status` 的 sync 见本 arch_doc §2 注 + 最终报告 MAS-round follow-up 块）。

## 13. Open item ledger (OI-*) summary

完整 ledger 在 `SYS/open_item_ledger.yaml`，摘要：

| ID range | Owner | Close-by gate | Status |
|---|---|---|---|
| OI-HIPI-001..003 | d2d_architect | G2/G4 (CPIF/replay/credit); product physical (SI/PI/bump) | TBD-blocking |
| OI-CLK-001..006 | clock_reset_owner + pd + dft + d2d + pkg | G2/G3 domain/bridge/reset/MMMC; G4 RTL-affecting; product physical macros | TBD-blocking |
| OI-MEM-001..006 | memory_architect | G2/G3 bandwidth/geometry/RAS/test; product memory tech | TBD-blocking |
| OI-PKG-001..010 | package_architect | product_physical_profile_gate | TBD-blocking |
| OI-PERF-001..006 | performance_owner | G2 + verif release | TBD-blocking |
| OI-PPA-001..003 | physical_design_owner | synthesis_entry | TBD-blocking |
| OI-KPI-001..002 | perf + ml_validation | G2 | TBD-blocking |
| OI-SEC-001 | security_owner | product_security_gate | TBD-nonblocking |
| OI-DFT-001..004 | dft_owner | dft_insertion_gate | TBD-nonblocking |

**Rule (SYS-056)**：bare TBD / 空 YAML value / 无 owner / 无 close-by gate / 无 fail criterion = gate failure。

## 14. Cross-artifact consistency gate (SYS-071/044/049)

本 arch_spec 必须与 PRD / parsed_idea.json / SVG 在以下维度同义：
- topology：单 logic die + 1 GPGPU + 1 GiB MEM1G_4H stack + HIPI-only
- clock：四域 500 MHz + 250 MHz sb + 4 GHz PHY blackbox + 25/50 MHz JTAG + 50 MHz scan
- ID/outstanding：GPGPU `0x00..0x0F` ≤16 / HIPI `0x10..0x17` ≤8
- fabric shape：1024-bit 2M×1S + 32-bit 1M×2S
- HIPI profile：AXI-only / 128-bit unit / 256-bit Packet / 768-bit PAIF / 48-byte Flit / CRC9+ARQ (no ECC10/FEC) / 2.5D NRZ / 4+4 lanes / 32+1 IO/lane / 8 Gbit/s/IO
- SYS-001..075 全覆盖、75/75 无 orphan（SYS-044）
- 所有 capability bit 受 implementation/evidence status 约束（capability_advertisement_rule）

---

**本 arch_doc 冻结 `G2_ARCH` 边界。下游 `bb-mas` 必须以本 arch_spec 为约束，生成 `mas/{mas.md, mas.json, fsm/*, datapath/*, verif_plan_seed.md, dft_plan_seed.md}`，不得恢复 banned scope、篡改 GPGPU core、违反 DRAM stack contract 或 HIPI-only profile。**
