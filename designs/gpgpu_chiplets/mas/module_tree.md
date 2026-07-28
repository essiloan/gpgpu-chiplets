---
title: "GPGPU Chiplets — Module Tree (18 canonical M01..M18 + helpers + CBB reuse)"
type: microarchitecture-tree
status: complete
created: 2026-07-11
updated: 2026-07-11
revision: "mas-v3-g3-completion-round"
parent_authority: "arch_spec/SYS/system_architecture.md §3 canonical hierarchy"
language: zh-CN
---

# GPGPU Chiplets — Module Tree (strict)

> 本树是 MAS 层的**严格**层级：18 个 canonical RTL module（M01..M18，1:1 对应 `mas.json::modules[]`）
> 区别于 **internal helper sub-blocks**（canonical module 内部实现单元，不是独立 module）
> 与 **reused CBB components**（来自 `designs/gpgpu_chiplets/cbb/`，read-only shared library）。
> 禁止 omission、禁止折叠两个 canonical module 为一个节点、禁止 spurious canonical module。

## 1. Canonical vs helper vs CBB — definition

| Category | Count | Writes by `bb-rtl-coder`? | In `mas.json::modules[]`? | Has its own `mas/M##_<name>/`? |
|---|---|---|---|---|
| **Canonical module (M01..M18)** | 18 | YES (new SV under `rtl/<unit>/`) | YES (1:1) | YES (×6 files) |
| **Internal helper sub-block** | many | YES (as part of parent canonical) | NO | NO (covered by parent MAS) |
| **Reused CBB component** | 17 distinct modules | NO (read-only, instantiated only) | NO (listed in `modules[].cbb`) | NO (defined in `designs/gpgpu_chiplets/cbb/`) |

## 2. Canonical module tree (M01..M18)

```
M01 gpgpu_chiplet_top                   [clk_sys root; top integration]
│  helpers:
│  - top_clock_reset_wiring             (M02 instantiation + 4-root fanout)
│  - top_data_plane_firewall_enable     (CSR-gated data-plane enable)
│  - top_reset_sequencer_handoff        (M03↔M02 release sequencer handshake)
│  - m01_first_fault_aggregator         (C3H F-01/F-02/F-03: the first-fault aggregator HOME — RELOCATED here from M05. clk_sys combinational priority-select over 7 per-leg 168b hold-until-ack sub-mailboxes → ONE 152-bit payload driven into M05's single mailbox. M01 already instantiates every module, so it has REAL input ports for every producer bundle; zero dangling.)
│    · sub-aggregators: per-source-domain N→1 priority-merge (one per leg's source domain) BEFORE the CDC crossing
│    · inputs: real producer ports for all 14 producers (M02,M04,M06,M07,M08,M09,M10,M11,M12,M13,M14,M16,M17,M18) — {valid,code,reqid,addr,syndrome,event_epoch} + per-leg ack-back (see M01 MAS §8 port table)
│    · named CDC fan-in CBB instances (in the leg's source domain, hold-until-ack → clk_sys; NO multi-bit free-running 2FF), each cbb_req_ack_sync #(DataWidth=168, SyncStages=2):
│        u_ff_cdc_gpgpu (clk_gpgpu→clk_sys, LEG_GPGPU),
│        u_ff_cdc_mem   (CDC-05 clk_mem→clk_sys, LEG_MEM),
│        u_ff_cdc_hipi  (clk_hipi→clk_sys, LEG_HIPI = M11 + M12 hipi-side — DEDICATED first-fault CDC, F-07: NOT the M13 120/51 ctrl mailbox; C3I F-02: M13 first-fault left this leg),
│        u_ff_cdc_dft   (scan/functional→clk_sys, LEG_DFT),
│        u_ff_sync_clk  (M02 ref→clk_sys 2ff-on-recovery, LEG_CLK; fatal also clockless-OR to irq at M01 pad);
│        LEG_SEC (M04) + LEG_CTRL (M06/M07/M16/M13) are clk_sys same-domain (no CDC instance) — C3I F-02: M13 first-fault is clk_sys-native, joined LEG_CTRL
│    · clk_sys combinational priority-select: category security>uncorrectable>protocol>availability>thermal>correctable;
│      leg tie-break LEG_SEC>LEG_MEM>LEG_GPGPU>LEG_HIPI>LEG_CTRL>LEG_CLK>LEG_DFT; first-observed-wins-sticky;
│      C3I F-05 intra-leg member order (3rd tier, after category then cross-leg leg-tiebreak): LEG_MEM M14>M10>M09_mem>M12_mem; LEG_GPGPU M08>M09_gpgpu; LEG_HIPI M11>M12_hipi; LEG_CTRL M06>M07>M16>M13; LEG_DFT M17>M18; single-member legs LEG_SEC(M04)/LEG_CLK(M02) trivially ordered. Selected-source-only-ack (only the winning member acked; losers hold-until-ack/bounded-drop).
│      set-dominates-clear (RB-08); bounded-ack (FIRST_FAULT_ACK_MAX_CYCLES=4, drop-ack when record full)
│    · event_epoch check + 168→152 strip: compares each leg event_epoch[15:0] vs live clk_sys current_epoch; mismatch → bounded-ack + DROP (no new-epoch pollution). The 168→152 strip (drop event_epoch[167:152]) happens ONLY after the epoch check passes; payload[151:0] is the 152-bit CSR record. C3I F-01: M11 event_epoch = SYSTEM current_epoch_hipi_i (NOT link_epoch_q).
│    · F-05 dual-domain split: M09 → LEG_GPGPU(gpgpu-side)+LEG_MEM(mem-side) [M09 NOT in LEG_HIPI]; M12 → LEG_HIPI(hipi-side)+LEG_MEM(mem-side). C3I F-02: M13 first-fault → LEG_CTRL (clk_sys same-domain), no longer LEG_HIPI.
│    · reset_cause fill owner = M02 (via m02_reset_cause_o); launch_sequence fill owner = M08 (via m08_launch_sequence_snapshot_o, clk_sys-stable, 0 when no launch — C3I F-10); event_epoch stamped per-producer
│    · output: drives M05's single post-arbitration mailbox (first_fault_evt_req_i / first_fault_evt_ack_o / first_fault_evt_payload_i[151:0])
│    · clock/reset: clk_sys / rst_sys_n. Machine contract: mas/interfaces/first_fault_event.yaml
│  reused CBBs:
│  - cbb_req_ack_sync (×5 leg CDC fan-in) @ cbb/rtl/cdc/cbb_req_ack_sync.sv (DataWidth=168, SyncStages=2 each): u_ff_cdc_gpgpu, u_ff_cdc_mem, u_ff_cdc_hipi, u_ff_cdc_dft, u_ff_sync_clk
│
M02 clock_reset_manager                 [clk_sys; produces 4 internal 500 MHz roots]
│  helpers:
│  - gpgpu_pll_wrapper_inst             (clock-source blackbox macro — see clock_generation_and_test_clock_contract.md §2a)
│  - reset_sync_sys / _gpgpu / _mem / _hipi  (4 × per-domain reset sync)
│  - release_sequencer                  (sys→hipi→mem→gpgpu fixed order per SYS-073)
│  - clock_alive_monitor                (per-root toggle monitor → alive_o)
│  reused CBBs:
│  - cbb_reset_domain_controller        @ cbb/rtl/clock_reset/cbb_reset_domain_controller.sv (NumDomains=4)
│  - cbb_reset_sync                     @ cbb/rtl/gpgpu_chiplets_cbb.sv (Stages=2) × 4
│  - cbb_sync_2ff                       @ cbb/rtl/gpgpu_chiplets_cbb.sv × 4 (alive monitor)
│
M03 local_system_controller             [clk_sys; boot FSM + telemetry + reset cause]
│  helpers:
│  - boot_fsm                           (RAW_POR → POWER_GOOD → CLOCK_GOOD → RESET_RELEASED → POLICY_START → LC_DECODE → CTRL_READY → OPERATIONAL)
│  - reset_cause_capture                (POR / sw / fault, first-fault retention)
│  - telemetry_counter_bank             (cycle_cnt / event counters / health)
│  reused CBBs: none
│
M04 security_policy_agent               [clk_sys; modeled policy/auth-result; NOT a RoT]
│  helpers:
│  - lifecycle_strap_decoder            (TEST / DEV / LOCKED from strap + CSR)
│  - auth_result_injector               (modeled auth-result injection per OI-SEC-001)
│  - aperture_firewall_policy           (static aperture check interface to M10/M14)
│  reused CBBs: none
│
M05 system_csr                          [clk_sys; AXI4-Lite slave; status/identity/capability/fault]
│  (canonical name `system_csr`; legacy alias `system_csr_debug_status` unified per system_architecture.md §5)
│  helpers:
│  - identity_capability_csr            (chiplet_id, silicon_rev, profile_id, capability bitmap)
│  - status_csr                         (clock_alive, hipi_link_state, dram_init_done, fw_health)
│  - fault_first_record_csr             (the sticky FIRST_FAULT_* record: VALID + 152-bit payload; W1C authorized-clear C-14; sole HW writer is the capture FSM below)
│    · C3H F-01/F-02/F-03: the first-fault AGGREGATOR was RELOCATED to M01 (m01_first_fault_aggregator). M05 no longer contains the aggregator or the 14 raw producer inputs — it keeps ONLY the single post-arbitration mailbox (first_fault_evt_req_i / first_fault_evt_ack_o / first_fault_evt_payload_i[151:0]) driven BY the M01 aggregator, and remains the CSR sticky-record owner (first-wins-sticky, no overwrite until authorized clear).
│    · clock/reset: clk_sys / rst_sys_n. Machine contract: mas/interfaces/first_fault_event.yaml
│  reused CBBs: none
│
M06 ctrl_ingress_mux                    [clk_sys; AXI-Lite 1M×2S quiescent-switch]
│  helpers:
│  - ingress_owner_fsm                  (single active owner: HIPI or JTAG; quiescent switch per SYS-022)
│  - outstanding_check                  (AXI-Lite no outstanding read/write at switch point)
│  reused CBBs: none
│
M07 axil_ctrl_fabric_1m2s               [clk_sys; 32-bit AXI4-Lite 1M × 2S]
│  helpers:
│  - decode_slave0                      (gpgpu_cmd_csr_adapter aperture)
│  - decode_slave1                      (system_csr aperture)
│  - response_route                     (B/R route by slave-id)
│  reused CBBs:
│  - cbb_axi_lite_register_slice        @ cbb/rtl/interconnect/cbb_axi_lite_register_slice.sv × 2 (per slave)
│  - cbb_skid_buffer                    @ cbb/rtl/gpgpu_chiplets_cbb.sv (optional, per-slave decoupling)
│
M08 gpgpu_subsystem_wrapper             [clk_gpgpu; AXI4 master + AXI-Lite slave + raw GPU ports]
│  helpers:
│  - gpgpu_cmd_csr_adapter              (AXI4-Lite ↔ GPU.io_host_req/rsp)
│  - gpgpu_tl_to_axi_mem_adapter        (GPU.io_out_a/d_0 ↔ AXI4 1024-bit, source[15:0]→ID 0x00..0x0F)
│  - source_id_remap_scoreboard         (16-entry, 16-bit raw source preservation per SYS-046)
│  - gpgpu_status_perf_adapter          (inst_cnt, cycle_cnt, icache_inv, watchdog)
│  - GPU (FROZEN, 287 modules)          @ rtl/gpgpu/**  ← READ-ONLY BLACKBOX, never modify
│  reused CBBs:
│  - cbb_credit_scoreboard              @ cbb/rtl/gpgpu_chiplets_cbb.sv (MaxOutstanding=16, IdWidth=4)
│
M09 gpgpu_mem_cdc_bridge                [clk_gpgpu ↔ clk_mem; dual-clock protocol FIFO]
│  helpers:
│  - per_channel_cdc_wrapper            (5 independent cbb_async_fifo_gray instances, one per AXI channel)
│  - reset_epoch_bump_logic             (drain + reset_epoch handover on reset)
│  reused CBBs:
│  - cbb_async_fifo_gray × 5            @ cbb/rtl/gpgpu_chiplets_cbb.sv
│      AW: Width=126, Depth=32, SyncStages=2
│      W:  Width=1178, Depth=32, SyncStages=2
│      B:  Width=35, Depth=32, SyncStages=2
│      AR: Width=126, Depth=32, SyncStages=2
│      R:  Width=1060, Depth=32, SyncStages=2
│  (CDC-02 closed at depth=32; WIDTHS recomputed 2026-07-11 from mas/interfaces/axi4_1024_project.yaml)
│
M10 axi_mem_fabric_2m1s                 [clk_mem; AXI4 2M × 1S, 1024-bit, RR + bounded FP]
│  helpers:
│  - master0_pipe                       (gpgpu_memory_adapter ingress, ID 0x00..0x0F, ≤16 OS)
│  - master1_pipe                       (hipi_bulk_adapter ingress, ID 0x10..0x17, ≤8 OS)
│  - write_owner_lock                   (AW grant locks write owner through WLAST per SYS-051)
│  - b_r_response_route                 (BID/RID scoreboard-based response routing)
│  - denied_write_sink                  (full W burst absorb + single DECERR per SYS-051)
│  reused CBBs:
│  - cbb_round_robin_arbiter            @ cbb/rtl/gpgpu_chiplets_cbb.sv (NumReq=2)
│  - cbb_fixed_priority_arbiter         @ cbb/rtl/gpgpu_chiplets_cbb.sv (bounded FP override)
│  - cbb_stream_mux / cbb_stream_demux  @ cbb/rtl/interconnect/ (per-master ingress/egress)
│
M11 hipi_endpoint                       [clk_hipi; HIPI 2.5D external + internal AXI4-bulk + AXI-Lite master]
│  helpers:
│  - width_converter_1024_to_128        (1024-bit internal ↔ 8× 128-bit standard-side per SYS-021/022)
│  - packet_cn_engine                   (Packet/CN framing, 256-bit Packet, CN=1..5)
│  - paif_logic                         (PAIF ready/backpressure — project credit if enabled, OI-HIPI-002)
│  - flit_engine                        (48-byte Flit, CRC9 poly=0x119)
│  - arq_engine                         (bounded ARQ; replay profile FROZEN 2026-07-11 per OI-HIPI-002 closure: 512 Flit entries, 250-cycle timeout, retry=3, seq=16-bit, 4 TC queues × 8 entries)
│  - ctrl_adapter_to_axilite            (control-sideband → AXI-Lite master into M13)
│  reused CBBs: none (HIPI endpoint body is project-owned; PHY/package blackbox interior is OI-HIPI)
│
M12 hipi_mem_cdc_bridge                 [clk_hipi ↔ clk_mem; channel-complete AXI async]
│  Option A FROZEN 2026-07-11  (CDC-03 closed; see mas/plan.md §5 + clock_reset_crossing_matrix.yaml CDC-03)
│  helpers:
│  - per_channel_cdc_wrapper            (5 independent cbb_async_fifo_gray instances)
│  - reset_epoch_bump_logic             (drain + reset_epoch handover)
│  reused CBBs (Option A FROZEN 2026-07-11; honest token-count):
│  - cbb_async_fifo_gray × 5            @ cbb/rtl/gpgpu_chiplets_cbb.sv
│      AW: Width=126, Depth=16, SyncStages=2
│      W:  Width=1178, Depth=128, SyncStages=2
│      B:  Width=35, Depth=16, SyncStages=2
│      AR: Width=126, Depth=16, SyncStages=2
│      R:  Width=1060, Depth=128, SyncStages=2
│  (NO admission_credit_shaper — Option B WITHDRAWN 2026-07-11; standard AXI VALID/READY backpressure only)
│
M13 hipi_ctrl_cdc_bridge                [clk_hipi ↔ clk_sys; full-duplex 1-outstanding AXI-Lite async]
│  helpers:
│  - aw_w_join_issue_fsm                 (latch AW/W separately, issue write when both present; issue read on AR; strict single-outstanding; drive M11 B/R from response mailbox)
│  - sticky_event_handshake             (event no-loss per CDC-04)
│  reused CBBs (Round C3E — TWO cbb_req_ack_sync instances):
│  - cbb_req_ack_sync (request mailbox) @ cbb/rtl/cdc/cbb_req_ack_sync.sv (DataWidth=120, SyncStages=2), clk_hipi→clk_sys
│      packed: {epoch[15:0], is_write[0], addr[63:0], prot[2:0], wdata[31:0], wstrb[3:0]} = 16+1+64+3+32+4 = 120
│  - cbb_req_ack_sync (response mailbox) @ cbb/rtl/cdc/cbb_req_ack_sync.sv (DataWidth=51, SyncStages=2), clk_sys→clk_hipi
│      packed: {epoch[15:0], is_read[0], resp[1:0], rdata[31:0]} = 16+1+2+32 = 51 (read-data return + response-correlation; H-A/M-A closed)
│      (tombstone: withdrawn single 73/107-bit half-duplex word + 8-bit/1-bit-ack return — see mas/interfaces/axi4_lite_32.yaml _withdrawn_*)
│
M14 dram_stack_controller               [clk_mem; AXI4 slave 1024-bit + wide-TSV native]
│  helpers:
│  - sch_32ctx                          (32-context scheduler: 24R/8W, RR + bounded FP)
│  - open_row_cache                     (per-bank open-row cache + hit/miss FSM)
│  - refresh_scrub_engine               (per-layer refresh block + scrub cadence)
│  - ecc_engine                         (SECDED 128-bit slice per write/read)
│  - repair_policy                      (post-repair row/column remap)
│  - thermal_throttle                   (throttle threshold + QoS downshift)
│  - dram_init_fsm                      (BISR reload on mem_init + repair-decision apply)
│  reused CBBs:
│  - cbb_secded_codec                   @ cbb/rtl/memory/cbb_secded_codec.sv (DataWidth=128) × 8 slices (1024-bit data / 128)
│  - cbb_credit_scoreboard              @ cbb/rtl/gpgpu_chiplets_cbb.sv (MaxOutstanding=32)
│  - cbb_round_robin_arbiter            @ cbb/rtl/gpgpu_chiplets_cbb.sv (RR + bounded FP override)
│  - cbb_sram_1p                        @ cbb/rtl/memory/cbb_sram_1p.sv (row-cache backing)
│
M15 dram_stack_blackbox                 [model-only; 1 base/interface + 4 data dies]
│  helpers:
│  - base_interface_die_model           (TSV↔JEDEC-like behavioral, project-defined)
│  - data_die_0..3_model                (4 × 256 MiB behavioral storage)
│  - tsv_bundle_model                   (2342-bit logical wide-TSV; separate unidirectional + tagged write-completion, NO time-mux)
│  reused CBBs: none (model-only; NOT synthesized; behavioral)
│
M16 jtag_tap_debug_gateway              [TCK + clk_sys; JTAG 1149.1-style + AXI-Lite gateway]
│  helpers:
│  - tap_controller_fsm                 (TLR/RTI/SelectDR/CaptureDR/ShiftDR/Exit1DR/PauseDR/Exit2DR/UpdateDR + IR equivalents)
│  - instruction_register               (IR with mandatory EXTEST/SAMPLE/PRELOAD/BYPASS + private DEBUG_ACCESS)
│  - axilite_gateway                    (1-OS AXI-Lite into ctrl_ingress_mux when authorized)
│  - lifecycle_gate                     (TEST/DEV only; LOCKED fail-closed per M04)
│  reused CBBs:
│  - cbb_async_fifo_gray                @ cbb/rtl/gpgpu_chiplets_cbb.sv (Width=32, Depth=4, CDC-06 mailbox)
│  - cbb_sync_2ff                       @ cbb/rtl/gpgpu_chiplets_cbb.sv (TAP reset sync)
│
M17 dft_scan_mbist_controller           [scan_clk + functional; dedicated scan + MBIST + OCC]
│  helpers:
│  - scan_controller                    (8-bit compressed scan in/out, 6 partitions)
│  - occ_per_clock_domain               (OCC for each functional clock root)
│  - mbist_engine                       (March-C March algorithm for SRAM/DRAM-model BIST)
│  - test_mode_decoder                  (test_mode + scan_enable + occ_capture decode)
│  reused CBBs: none (project-specific DFT controller; DFT insertion adds test logic post-RTL)
│
M18 multidie_stack_test_wrapper         [scan_clk + functional; IEEE 1838-like DWR/SCM/FPP]
│  helpers:
│  - dwr_controller                     (Die Wrapper Register, IEEE 1838-like)
│  - scm_chain                          (Serial Control Mode chain across 6 dies)
│  - fpp_16bit                          (16-bit project Fine-Pitch Pin test access)
│  - six_die_chain_order                (logic die + base/interface + data dies 0..3, fixed order)
│  reused CBBs: none (project-specific; wrapper is project-defined)
```

## 3. Verification of 18-canonical invariant

- **M01..M18 count = 18**，1:1 与 `mas.json::modules[]` 对应。
- **No folding**：每个 M## 是独立 `mas/M##_<name>/` 目录 + 独立 module。
- **No omission**：18 个全部列出，无 spurious canonical（helpers 和 CBB 显式区分）。
- **frozen core（M08 GPU，M15 DRAM blackbox）** 明确标注 READ-ONLY BLACKBOX。
- **CBB reuse**：所有 reused CBB 引用真实文件路径（`designs/gpgpu_chiplets/cbb/rtl/...`）+ 真实 signature。
- **CBB 不可改写**：CBB 是 read-only shared library；`bb-rtl-coder` 只例化，不修改内部。

## 4. Reused CBB inventory (17 distinct modules across 8 files)

| CBB module | File | Used by |
|---|---|---|
| `cbb_async_fifo_gray` | cbb/rtl/gpgpu_chiplets_cbb.sv | M09 (×5, depth 32), M12 (×5, Option A FROZEN: AW/B/AR depth 16, W/R depth 128), M16 (×1) |
| `cbb_req_ack_sync` | cbb/rtl/cdc/cbb_req_ack_sync.sv | M01 (×5 first-fault leg CDC fan-in, DataWidth=168 SyncStages=2: u_ff_cdc_gpgpu/u_ff_cdc_mem/u_ff_cdc_hipi/u_ff_cdc_dft/u_ff_sync_clk — C3H F-01/F-14), M13 (×2 ctrl mailbox: req DataWidth=120, rsp DataWidth=51) |
| `cbb_sync_2ff` | cbb/rtl/gpgpu_chiplets_cbb.sv | M02 (×4 alive), M16 (TAP reset sync) |
| `cbb_reset_sync` | cbb/rtl/gpgpu_chiplets_cbb.sv | M02 (×4 per-domain) |
| `cbb_pulse_toggle_sync` | cbb/rtl/gpgpu_chiplets_cbb.sv | M05→M03 sticky event (optional) |
| `cbb_sync_fifo` | cbb/rtl/gpgpu_chiplets_cbb.sv | M07 (optional), M14 (optional) |
| `cbb_skid_buffer` | cbb/rtl/gpgpu_chiplets_cbb.sv | M07 (per-slave decoupling), WPB-01 skid at GPU.io_out |
| `cbb_stream_register` | cbb/rtl/gpgpu_chiplets_cbb.sv | M07, M10 (output register) |
| `cbb_round_robin_arbiter` | cbb/rtl/gpgpu_chiplets_cbb.sv | M10 (fabric), M14 (32-context scheduler) |
| `cbb_fixed_priority_arbiter` | cbb/rtl/gpgpu_chiplets_cbb.sv | M10 (bounded FP override), M14 (QoS override) |
| `cbb_credit_scoreboard` | cbb/rtl/gpgpu_chiplets_cbb.sv | M08 (16-entry source ID), M14 (32-context) |
| `cbb_axi_lite_register_slice` | cbb/rtl/interconnect/cbb_axi_lite_register_slice.sv | M07 (×2 slaves) |
| `cbb_stream_mux` | cbb/rtl/interconnect/cbb_stream_mux.sv | M06 (ingress fabric), M10 (master ingress) |
| `cbb_stream_demux` | cbb/rtl/interconnect/cbb_stream_demux.sv | M10 (response demux) |
| `cbb_secded_codec` | cbb/rtl/memory/cbb_secded_codec.sv | M14 (×8 slices, 128-bit each) |
| `cbb_parity_codec` | cbb/rtl/memory/cbb_parity_codec.sv | M15 (ECC status), optional M11 |
| `cbb_sram_1p` | cbb/rtl/memory/cbb_sram_1p.sv | M14 (row-cache backing), optional M09/M12 FIFO MemImpl |
| `cbb_reset_domain_controller` | cbb/rtl/clock_reset/cbb_reset_domain_controller.sv | M02 (sequencer) |

## 5. Project-owned MISS blocks (no CBB match; built from scratch by bb-rtl-coder)

M01 top integration, M03 boot/telemetry controller, M04 security policy agent, M05 system_csr CSR bank, M06 ingress mux FSM, M11 HIPI endpoint (project logic; PHY/package blackbox interior is OI-HIPI), M14 dram_stack_controller top (uses CBB ECC + scoreboard but the controller body is project-owned), M15 DRAM blackbox (model-only), M17 DFT scan/MBIST controller, M18 IEEE 1838-like wrapper. 这些标 `reuse: none`，由 `bb-rtl-coder` 从 module contract 从头实现。
