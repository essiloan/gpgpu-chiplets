---
title: "GPGPU Chiplets — MAS Execution Plan"
type: microarchitecture-plan
status: complete
created: 2026-07-11
updated: 2026-07-11
revision: "mas-v4-g3-closure-2026-07-11-option-A-frozen"
parent_authority: "mas.md, arch_spec/SYS/system_architecture.md"
language: zh-CN
---

# GPGPU Chiplets — MAS Execution Plan

> 本 `plan.md` 描述 18 个 canonical module 的**实现顺序**、依赖关系、每 module 的 CBB 复用映射，
> 以及 `bb-rtl-coder` 如何消费每个 `mas/M##_<name>/tasks.md`。
> 与 `module_tree.md`（结构）+ `mas.md`（顶层 microarchitecture 论文）+ 每 module 6 文件一起构成 G3 MAS 闭环。
> **不再延后**：本 round 完成 18×6 = 90 个 per-module 文件（status: complete），不存在 TBD。

## 1. 18-module canonical build order

Build 顺序由依赖关系驱动（自底向上：leaf → fabric → top），但 RTL 实现顺序按 **CBB reuse density + dependency critical path** 排序，分 6 个 wave：

### Wave 1 — Clock/Reset 基础 + Top skeleton（必须先有 clock 域）
| Order | Module | Why first | CBB reuse |
|---|---|---|---|
| W1.1 | M02 `clock_reset_manager` | 4 个 functional roots 是所有其他 module 的时钟；必须先 freeze `gpgpu_pll_wrapper` 例化 + 4 reset sync + release sequencer | `cbb_reset_domain_controller` (clock_reset/) + `cbb_reset_sync` + `cbb_sync_2ff` |
| W1.2 | M01 `gpgpu_chiplet_top` (skeleton) | 顶层壳：例化 M02 + 占位 M03..M18 端口；后续 wave 回填连线 | none（project integration） |

### Wave 2 — Control/management plane（AXI-Lite 1M×2S 独立 fabric）
| Order | Module | Deps | CBB reuse |
|---|---|---|---|
| W2.1 | M05 `system_csr` | M02 | none（project CSR bank） |
| W2.2 | M04 `security_policy_agent` | M02, M05 | none（modeled policy） |
| W2.3 | M03 `local_system_controller` | M02, M05 | none（boot FSM + telemetry） |
| W2.4 | M07 `axil_ctrl_fabric_1m2s` | M02 | `cbb_axi_lite_register_slice` (interconnect/) × 2 slaves |
| W2.5 | M06 `ctrl_ingress_mux` | M07, M02 | none（quiescent-switch FSM） |

### Wave 3 — HIPI endpoint + control CDC（独立于 data fabric）
| Order | Module | Deps | CBB reuse |
|---|---|---|---|
| W3.1 | M13 `hipi_ctrl_cdc_bridge` | M02 | `cbb_req_ack_sync` (cdc/) — CDC-04, 1-OS AXI-Lite |
| W3.2 | M11 `hipi_endpoint` | M13, M02 | none（width conv + Packet/CN + PAIF + Flit/CRC9/ARQ (no ECC10/FEC); replay profile FROZEN 2026-07-11 per OI-HIPI-002 closure — 512 Flit entries, 250-cycle timeout, retry=3, seq=16, 4 TC queues × 8 entries; no longer blocked） |

### Wave 4 — Data fabric + GPGPU subsystem + CDC bridges
| Order | Module | Deps | CBB reuse |
|---|---|---|---|
| W4.1 | M08 `gpgpu_subsystem_wrapper` | M02 (clk_gpgpu), M07 | `cbb_credit_scoreboard` (gpgpu_chiplets_cbb.sv) 16-entry; + frozen `rtl/gpgpu/**` |
| W4.2 | M09 `gpgpu_mem_cdc_bridge` | M02, M08 | `cbb_async_fifo_gray` × 5 channels (AW/W/B/AR/R), per-channel Width/Depth（CDC-02 closed at depth 32; WIDTHS recomputed 2026-07-11: AW/AR 126, W 1178, B 35, R 1060） |
| W4.3 | M10 `axi_mem_fabric_2m1s` | M02, M09, M12 | `cbb_round_robin_arbiter` (gpgpu_chiplets_cbb.sv) + `cbb_fixed_priority_arbiter` (FP override) |
| W4.4 | M12 `hipi_mem_cdc_bridge` | M02, M11 | `cbb_async_fifo_gray` × 5 channels（CDC-03 **Option A FROZEN 2026-07-11**: AW/B/AR depth 16, W/R depth 128; WIDTHS {126/1178/35/126/1060}; no admission-credit shaper; Option B WITHDRAWN） |

### Wave 5 — DRAM stack
| Order | Module | Deps | CBB reuse |
|---|---|---|---|
| W5.1 | M14 `dram_stack_controller` | M02, M10 | `cbb_secded_codec` (memory/) 128-bit slice + `cbb_credit_scoreboard` 32-context + `cbb_round_robin_arbiter` |
| W5.2 | M15 `dram_stack_blackbox` | M14 | none（model-only；1 base + 4 data dies） |

### Wave 6 — DFT / debug / multidie test（独立 DFT network）
| Order | Module | Deps | CBB reuse |
|---|---|---|---|
| W6.1 | M16 `jtag_tap_debug_gateway` | M02 (TCK↔clk_sys CDC) | `cbb_async_fifo_gray` (CDC-06 mailbox, Width=32 Depth=4) + `cbb_sync_2ff` |
| W6.2 | M17 `dft_scan_mbist_controller` | M02, M14 (MBIST) | none（project-specific scan controller + OCC） |
| W6.3 | M18 `multidie_stack_test_wrapper` | M02, M14 | none（IEEE 1838-like DWR/SCM/FPP） |

### Wave 7 — Top integration close-out
| Order | Module | Deps |
|---|---|---|
| W7.1 | M01 `gpgpu_chiplet_top` (full) | All above; 回填 port wiring + data-plane firewall enable + reset sequencing top-level wiring |

## 2. Dependency graph (canonical)

```
M02 ──┬── M01 (top skeleton first, full close last)
      ├── M03 ─── M05
      ├── M04 ─── M05
      ├── M05
      ├── M06 ─── M07 ─── M02
      ├── M07
      ├── M08 ─── M07 (control), M02 (clk_gpgpu)
      ├── M09 ─── M02, M08
      ├── M10 ─── M09, M12, M02
      ├── M11 ─── M13, M02      (OI-HIPI-002 FROZEN 2026-07-11)
      ├── M12 ─── M11, M02      (Option A FROZEN 2026-07-11)
      ├── M13 ─── M02
      ├── M14 ─── M10, M02
      ├── M15 ─── M14
      ├── M16 ─── M02
      ├── M17 ─── M02, M14
      └── M18 ─── M02, M14
```

## 3. CBB reuse density per module (instantiation summary)

| Module | Reused CBBs (real paths) | Instance count |
|---|---|---|
| M01 | none | 0 |
| M02 | `cbb_reset_domain_controller` @ cbb/rtl/clock_reset/cbb_reset_domain_controller.sv; `cbb_reset_sync`, `cbb_sync_2ff` @ cbb/rtl/gpgpu_chiplets_cbb.sv | 1 + 4 + 4 |
| M03 | none | 0 |
| M04 | none | 0 |
| M05 | none | 0 |
| M06 | none | 0 |
| M07 | `cbb_axi_lite_register_slice` @ cbb/rtl/interconnect/cbb_axi_lite_register_slice.sv; `cbb_skid_buffer` (optional per-slave) | 2 + 2 |
| M08 | `cbb_credit_scoreboard` (16-entry, 16-bit raw source) @ cbb/rtl/gpgpu_chiplets_cbb.sv | 1 |
| M09 | `cbb_async_fifo_gray` @ cbb/rtl/gpgpu_chiplets_cbb.sv × 5 channels: AW(126/32), W(1178/32), B(35/32), AR(126/32), R(1060/32); SyncStages=2; WIDTHS recomputed 2026-07-11 from mas/interfaces/axi4_1024_project.yaml | 5 |
| M10 | `cbb_round_robin_arbiter` @ cbb/rtl/gpgpu_chiplets_cbb.sv; `cbb_fixed_priority_arbiter` (FP override); `cbb_stream_mux`/`cbb_stream_demux` @ cbb/rtl/interconnect/ | 1 + 1 + 2 |
| M11 | none（HIPI endpoint body is project-owned; PHY/package blackbox interior is OI-HIPI; replay profile FROZEN 2026-07-11 per OI-HIPI-002） | 0 |
| M12 | `cbb_async_fifo_gray` × 5 channels — **Option A FROZEN 2026-07-11**: AW(126/16), W(1178/128), B(35/16), AR(126/16), R(1060/128); SyncStages=2; NO admission-credit shaper; Option B WITHDRAWN | 5 |
| M13 | `cbb_req_ack_sync` @ cbb/rtl/cdc/cbb_req_ack_sync.sv (DataWidth=32+8+8+1 AXI-Lite packed, SyncStages=2) | 1 |
| M14 | `cbb_secded_codec` @ cbb/rtl/memory/cbb_secded_codec.sv (DataWidth=128); `cbb_credit_scoreboard` (32-context); `cbb_round_robin_arbiter`; `cbb_sram_1p` @ cbb/rtl/memory/cbb_sram_1p.sv (row-cache) | 8 + 1 + 1 + N |
| M15 | none (model-only blackbox) | 0 |
| M16 | `cbb_async_fifo_gray` (Width=32, Depth=4, CDC-06 mailbox) @ cbb/rtl/gpgpu_chiplets_cbb.sv; `cbb_sync_2ff` (TAP reset sync) | 1 + 1 |
| M17 | none (project-specific DFT controller) | 0 |
| M18 | none (project-specific IEEE 1838-like wrapper) | 0 |

## 4. How `bb-rtl-coder` consumes `mas/M##_<name>/tasks.md`

每个 module 的 `tasks.md` 是 `bb-rtl-coder` 的输入契约，结构固定：

1. **Port lists**（顶层 + 每个 helper sub-block）：完整 signal 表（name/direction/width/clock-domain/reset/depends-on），直接对应 `MAS.md` 的 port table。
2. **Param values**：module-level parameters + CBB instance parameters（real CBB signature: `Width`/`Depth`/`SyncStages` PascalCase）。
3. **CBB instances**：每个 reused CBB 引用真实文件路径（`designs/gpgpu_chiplets/cbb/rtl/...`），列出一行 signature 注记 + 该 instance 的具体 param 值。**禁止改写 CBB 内部**（CBB 是 read-only shared library）。
4. **FSM**：每个 FSM 的 state encoding + transition table + reset entry（对应 `FSM.md`）。
5. **What NOT to modify**：frozen-core（M08 的 `rtl/gpgpu/**`；M15 的 DRAM blackbox interior）、CBB 内部、PHY/package blackbox。
6. **Files to emit**：文件路径列表（写入 `designs/gpgpu_chiplets/rtl/<unit>/`，per `rtl_functional_subfolder_convention.md`）+ `file_list.f` entry。

`bb-rtl-coder` 读取 `tasks.md` 后：
- 例化指定的 CBB（不改 CBB）
- 实现 module body（FSM + datapath + port wiring）
- 输出到 `rtl/<unit>/*.sv` + 更新 `rtl/file_list.f`
- 不写 `mas/**`（`bba-guru-rtl` WRITE_SCOPE 禁止）
- frozen core (`rtl/gpgpu/**`, `rtl/dram/**`) read-only blackbox

## 5. M12 Option A FROZEN — closure policy (formerly BLOCKED-EscalateUser-M12)

M12（`hipi_mem_cdc_bridge`）的 CDC FIFO depth + width **FROZEN 2026-07-11**：
- idea 冻结 HIPI bulk OS ≤ 8 + INCR ≤ 16 beats → worst-case 128 beats 在 W/R 通道在途。
- 用户决策 **Option A**：per-channel depth {AW/B/AR=16, W/R=128}；NO admission-credit shaper；M11↔M12 standard AXI VALID/READY backpressure only。
- WIDTHS recomputed 2026-07-11 from mas/interfaces/axi4_1024_project.yaml: {AW/AR 126, W 1178, B 35, R 1060}.
- Option B（64 uniform + admission-credit shaper）WITHDRAWN.
- OI-HIPI-002（replay/credit/queue profile）FROZEN/CLOSED 2026-07-11 with a minimal fixed profile（Packet/Flit credit DISABLED; ARQ_TIMEOUT=500ns=250 cycles; retry=3; replay window=512 Flit entries; seq=16; 4 TC queues × 8 entries）。

`bb-rtl-coder` 对 M12 的处理：emit 具体 RTL with 5 cbb_async_fifo_gray instances（不 parameterize，不 `ifdef OPTION_B`）。

## 6. KPI alignment（执行 plan 必须满足）

| KPI | Value | Source |
|---|---|---|
| Target frequency | 500 MHz（CLKPLAN_F0_500；2.0 ns） | clock_domain_frequency_plan.yaml |
| Area budget | 72 mm² (implementation target)；80 mm² (hard envelope) | ppa_budget.yaml |
| Power budget | 18 W (implementation target)；20 W (hard envelope) | ppa_budget.yaml |
| Data fabric width | 1024 bit | wide_datapath_pipeline_budget.yaml |
| DRAM ideal peak | 64 GB/s（NOT closure evidence） | performance_model.md |
| DRAM sustained floor | 38.4 GB/s（must NOT pass via 64 GB/s peak） | kpi_qualification.yaml MEM-SUSTAINED |

PPA closure 不是 MAS 阶段 claim — closes at synthesis_entry under OI-PPA-001..003（named MMMC corner）。

## 7. Stop boundary

本 plan + 90 个 per-module 文件 + mas.md + mas.json + module_tree.md 一起构成 **G3 MAS 闭环**。
下一步：dedicated ruthless spec-review（`bb-spec-review`）→ 用户 G3 gate 确认 → 才进入 ready-for-rtl。
本 round **不 emit RTL，不 draft SDC，不 open handoff**。
