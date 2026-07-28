---
title: "M16 jtag_tap_debug_gateway — tasks.md"
module_id: M16
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
---

# M16 jtag_tap_debug_gateway — tasks.md

## 1. Ports (see MAS.md §1)
- **New (G3 Round A 2026-07-12)**: `current_epoch_i[15:0]`, `illegal_ir_o`, `epoch_handoff_fatal_o` (C-06).
## 2. Params: TCK rate 25 nom / 50 max MHz; AXI-Lite DataWidth=32; JtagEpochHandoffDrainTimeoutCycles=32
## 3. CBB instances
```systemverilog
// CDC-06 mailbox: TCK -> clk_sys
cbb_async_fifo_gray #(.Width(32), .Depth(4), .SyncStages(2))
  u_cdc_tck_to_sys (.clk_w_i(tck_i), .rst_w_ni(trst_n_async), .clk_r_i(clk_sys_i), .rst_r_ni(rst_sys_ni), /* ... */);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_async_fifo_gray #(Width, Depth, SyncStages)
// TAP reset sync (status path only)
cbb_sync_2ff #(.Width(1), .Stages(2), .ResetValue(1'b0)) u_tap_reset_sync (...);
// C-06: current_epoch_i is same-domain as M02 clk_sys; register only (no extra sync needed at M16 boundary).
```
## 4. FSM (see FSM.md — TAP 16-state + AXI-Lite gateway 6-state incl. DRAIN_ABORT + FATAL + illegal-IR force-BYPASS + TRST arcs)
## 5. RTL: TAP controller + IR + DR decode + DEBUG_ACCESS AXI-Lite gateway + CDC-06 mailbox + illegal-IR decoder + TRST async-filter + reset_epoch_handoff FSM (C-06).
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.
## 7. Files to emit: `rtl/debug/jtag_tap_debug_gateway.sv`; update `rtl/file_list.f`.

## 8. C3G H-01.A deltas (do NOT revert prior content; do NOT alter the C3F drain-counter)
- New first-fault producer leg bundle to M05 via **LEG_CTRL** (clk_sys same-domain):
  `m16_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}`,
  hold-until-ack. Instantiation:
```systemverilog
  // C3G H-01.A: first-fault producer leg (LEG_CTRL, clk_sys same-domain)
  .m16_first_fault_valid_o,
  .m16_first_fault_code_o(m16_first_fault_code_o[7:0]),      // 0x45 DEBUG_ILLEGAL_IR / 0x35 EPOCH_HANDOFF_STALE
  .m16_first_fault_reqid_o(m16_first_fault_reqid_o[7:0]),    // 0xF9 debug_jtag / 0xF5 epoch_handoff
  .m16_first_fault_addr_o(m16_first_fault_addr_o[63:0]),
  .m16_first_fault_syndrome_o(m16_first_fault_syndrome_o[31:0]),  // 0x45:{ir_value} / 0x35:{side,old,new,stuck,leg_id}
  .m16_first_fault_event_epoch_o(m16_first_fault_event_epoch_o[15:0]),  // C3H F-03: stamped from current_epoch_i at capture
  .m16_first_fault_ack_i                                          // C3H F-05: LEG_CTRL hold-until-ack (current_epoch_i already connected)
```
- Codes owned: `0x45` DEBUG_ILLEGAL_IR (from `illegal_ir_o`, reqid `0xF9`), `0x35`
  EPOCH_HANDOFF_STALE (from `epoch_handoff_fatal_o`, reqid `0xF5`; multi-producer
  M09/M12/M13/M16, disambiguated by syndrome `leg_id`).
- `illegal_ir_o` / `epoch_handoff_fatal_o` remain as local control flags; the
  first-fault *record fields* now flow through the bundle.
- ⚠️ The C3F-closed `drain_abort_count_q[5:0]` / `>= 6'd32` / `< 6'd32` logic is
  UNCHANGED — this leg only adds bundle sourcing, it does NOT touch the counter.
- New assertion `assert_m16_first_fault_payload_hold_until_ack` (verification.md §1).
