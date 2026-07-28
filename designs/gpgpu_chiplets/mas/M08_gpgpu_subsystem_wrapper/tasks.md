---
title: "M08 gpgpu_subsystem_wrapper — tasks.md"
module_id: M08
status: complete
revision: "mas-v3-g3-critical-round-a"
---

# M08 gpgpu_subsystem_wrapper — tasks.md

## 1. Ports (see MAS.md §1a wrapper boundary + §1b the 46 exact GPU ports)

The wrapper instantiates the frozen `GPU` blackbox and wires ALL 46 named ports by
exact name from `rtl/gpgpu/top/GPU.sv` lines 83-128. There are NO `gpu_raw_*` wildcards.
For the full 46-port manifest, see:
- `mas/interfaces/gpu_raw_ports.yaml` (signal-level authoritative).
- `mas/interfaces/gpu_host_req_descriptor.yaml` (19 descriptor field map + host_rsp + tl/d + counters + misc_in).

## 2. Params
- `GPGPU_OS_BUDGET` = 16 (SYS-046)
- `RAW_SOURCE_WIDTH` = 16
- `WATCHDOG_CYCLES` = 1_000_000 (frozen 2026-07-11; 2 ms @ 500 MHz)
- `ARMED_TIMEOUT` = 64
- `DONE_HOLD_CYCLES` = 1024

## 3. CBB instances
```systemverilog
// cbb_credit_scoreboard — 16-entry source ID scoreboard
cbb_credit_scoreboard #(
  .MaxOutstanding(16),
  .IdWidth(4)   // 4-bit AXI ID covers 0x00..0x0F for GPGPU
) u_src_scoreboard (...);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_credit_scoreboard
//   #(MaxOutstanding, IdWidth) — alloc/free + can_alloc + outstanding + idle + err
// C-09 share: scoreboard entry carries a 16-bit epoch sideband stamped on alloc,
//   compared on free (B/R) — see datapath.md §6.

// cbb_skid_buffer — WPB-01 skid at GPU.io_out_a/d_0
cbb_skid_buffer #(.Width(1024+16+16+1)) u_skid_gpu_io_out (...);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_skid_buffer #(Width)
```

## 4. FSM (see FSM.md — 4 FSMs: duplicate-doorbell, launch-watchdog, scoreboard alloc, tl_to_axi)

## 5. RTL structure
```systemverilog
gpgpu_subsystem_wrapper u_m08 (
  .clk_i(clk_gpgpu), .rst_ni(rst_gpgpu_n),
  .current_epoch_i(current_epoch_i[15:0]),                             // C3H F-03: clk_gpgpu current_epoch source
  .s_axil_*_i/_o /* to M07 slave 0 */,
  .m_axi_*_o/_i   /* to M09 */,
  .perf_counters_o, .watchdog_timeout_o,
  .completion_pending_o, .first_fault_valid_o, .ras_alert_pending_o,   // to M05 (B.4)
  // C3F H-01 / C3H F-01/F-03/F-05: first-fault producer leg (LEG_GPGPU, clk_gpgpu→clk_sys)
  .first_fault_code_o, .first_fault_reqid_o, .first_fault_addr_o, .first_fault_syndrome_o,
  .first_fault_event_epoch_o(first_fault_event_epoch_o[15:0]),         // F-03: stamped from current_epoch_i
  .first_fault_ack_i,                                                  // F-05: hold-until-ack from M05 LEG_GPGPU
  .epoch_o, .epoch_fault_o,                                            // to M10/M05 (C-09)
  // --- 46 GPU blackbox ports (exact names, NO gpu_raw_* wildcards) ---
  .clock(clock), .reset(reset),                                       // 2
  .io_host_req_ready, .io_host_req_valid,                             // 2
  .io_host_req_bits_host_wg_id, .io_host_req_bits_host_num_wf,        // 19
  .io_host_req_bits_host_wf_size, .io_host_req_bits_host_start_pc,
  .io_host_req_bits_host_kernel_asid,
  .io_host_req_bits_host_kernel_size_3d_0,
  .io_host_req_bits_host_kernel_size_3d_1,
  .io_host_req_bits_host_kernel_size_3d_2,
  .io_host_req_bits_host_csr_knl,
  .io_host_req_bits_host_vgpr_size_total, .io_host_req_bits_host_sgpr_size_total,
  .io_host_req_bits_host_lds_size_total,
  .io_host_req_bits_host_vgpr_size_per_wf, .io_host_req_bits_host_sgpr_size_per_wf,
  .io_host_req_bits_host_pds_size_per_wf,
  .io_host_req_bits_host_pds_baseaddr, .io_host_req_bits_host_gds_baseaddr,
  .io_host_req_bits_host_gds_size_total, .io_host_req_bits_host_asid,
  .io_host_rsp_ready, .io_host_rsp_valid,                             // 3
  .io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  .io_out_a_0_ready, .io_out_a_0_valid,                               // 9 (TL-UL A)
  .io_out_a_0_bits_opcode, .io_out_a_0_bits_size,
  .io_out_a_0_bits_source, .io_out_a_0_bits_address,
  .io_out_a_0_bits_mask, .io_out_a_0_bits_data, .io_out_a_0_bits_param,
  .io_out_d_0_ready, .io_out_d_0_valid,                               // 7 (TL-UL D)
  .io_out_d_0_bits_opcode, .io_out_d_0_bits_size,
  .io_out_d_0_bits_source, .io_out_d_0_bits_data, .io_out_d_0_bits_param,
  .io_inst_cnt_0, .io_inst_cnt_1,                                     // 2 (OUTPUTS)
  .io_cycle_cnt, .io_icache_invalidate                                // 2 (INPUTS to GPU)
  // Total: 2+2+19+3+9+7+2+2 = 46 (matches GPU.sv lines 83-128)
);

// internal sub-blocks:
//   gpgpu_cmd_csr_adapter      — doorbell FSM + descriptor snapshot (MAS §2/§5)
//   gpgpu_tl_to_axi_mem_adapter — single-beat AXI4 (SYS-230) + epoch stamp
//   source_id_remap_scoreboard — wraps cbb_credit_scoreboard (16-entry)
//   gpgpu_status_perf_adapter  — inst_cnt surfacing + cycle_cnt + icache_inv + watchdog FSM
//   GPU (rtl/gpgpu/**)         — blackbox, NOT modified
```

### `gpgpu_cmd_csr_adapter` contract (C-15 PRIMARY — bb-rtl-coder emits this with NO guessing)
1. Reads the 19 CSR fields per the descriptor map in `gpu_host_req_descriptor.yaml`.
2. On `doorbell_commit_pulse` (M08-INTERNAL 1-cycle write-decode of `DOORBELL.commit` on M08's launch_shadow slave port; RB-01 Round C3A — M08 is the sole owner; M05 is not in the doorbell path; the C2 M05→M08 `doorbell_commit_req_i` is WITHDRAWN) AND
   `descriptor_complete` AND `OPERATIONAL` AND `NOT any_active_launch` AND novel sequence →
   snapshot all 19 fields atomically into a frozen launch-shadow register.
3. Drives `io_host_req_valid=1` and the 19 `io_host_req_bits_*` pins from the snapshot.
4. Holds them stable until `io_host_req_ready=1`; rejects shadow writes with SLVERR while waiting.
5. Collects `io_host_rsp_valid` + `wf_done_wg_id`; correlates and surfaces to M05 COMPLETION_*.
6. Duplicate doorbells (LAUNCHED/DONE state) return NOP/cached result with NO second side effect.

## 6. What NOT to modify
- **rtl/gpgpu/** (frozen 287 modules) — READ-ONLY BLACKBOX.
- **rtl/dram/** — frozen.
- CBBs — read-only.

## 7. Files to emit
- `rtl/gpgpu_wrapper/gpgpu_subsystem_wrapper.sv`
- `rtl/gpgpu_wrapper/gpgpu_cmd_csr_adapter.sv`
- `rtl/gpgpu_wrapper/gpgpu_tl_to_axi_mem_adapter.sv`
- `rtl/gpgpu_wrapper/gpgpu_status_perf_adapter.sv`
- `rtl/gpgpu_wrapper/source_id_remap_scoreboard.sv` (wraps cbb_credit_scoreboard)
- update `rtl/file_list.f`
