---
title: "M13 hipi_ctrl_cdc_bridge — tasks.md"
module_id: M13
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc"
---

# M13 hipi_ctrl_cdc_bridge — tasks.md

## 1. Ports (see MAS.md §1)
- **Round C3E**: full 5-channel AXI-Lite slave (`s_axil_*`, clk_hipi, incl. B/R return + WSTRB) and full 5-channel master (`m_axil_*`, clk_sys). `current_epoch_hipi_i[15:0]`, `current_epoch_sys_i[15:0]`, `epoch_handoff_fatal_o` (C-05). **REMOVED (L-B)**: legacy 2-bit `reset_epoch_o` port.
## 2. Params: RequestDataWidth=120, ResponseDataWidth=51, SyncStages=2, EpochHandoffDrainTimeoutCycles=32
## 3. CBB instances (TWO cbb_req_ack_sync — request + response)
```systemverilog
// --- REQUEST mailbox: clk_hipi -> clk_sys, 120-bit ---
// payload {epoch[15:0], is_write[0], addr[63:0], prot[2:0], wdata[31:0], wstrb[3:0]} = 16+1+64+3+32+4 = 120
cbb_req_ack_sync #(
  .DataWidth(120), .SyncStages(2)
) u_cdc_axil_request (
  .clk_src_i(clk_hipi_i), .rst_src_ni(rst_hipi_ni),
  .req_src_i(req_pack_valid), .data_src_i(req_pack_120),
  .ready_src_o(req_ready_hipi), .busy_src_o(), .ack_src_o(req_ack_pulse),
  .clk_dst_i(clk_sys_i),  .rst_dst_ni(rst_sys_ni),
  .req_dst_o(req_dst_valid), .data_dst_o(req_dst_120),
  .ack_dst_i(req_dst_consumed)
);
// --- RESPONSE mailbox: clk_sys -> clk_hipi, 51-bit ---
// payload {epoch[15:0], is_read[0], resp[1:0], rdata[31:0]} = 16+1+2+32 = 51
cbb_req_ack_sync #(
  .DataWidth(51), .SyncStages(2)
) u_cdc_axil_response (
  .clk_src_i(clk_sys_i),  .rst_src_ni(rst_sys_ni),
  .req_src_i(rsp_pack_valid), .data_src_i(rsp_pack_51),
  .ready_src_o(rsp_ready_sys), .busy_src_o(), .ack_src_o(rsp_ack_pulse),
  .clk_dst_i(clk_hipi_i), .rst_dst_ni(rst_hipi_ni),
  .req_dst_o(rsp_dst_valid), .data_dst_o(rsp_dst_51),
  .ack_dst_i(rsp_dst_consumed)
);
// signature: cbb/rtl/cdc/cbb_req_ack_sync.sv
//   #(parameter int unsigned DataWidth=32, int unsigned SyncStages=2)
//   bundled-data held in source domain; req/ack levels via cbb_sync_2ff internally.
// NO raw multi-bit 2FF: both 120b/51b payloads go through the CBB hold register.

// clk_hipi AW/W-join + issue FSM (FSM.md §0): latch AW and W separately (either
// order); issue write only when BOTH present; issue read on AR; strictly
// single-outstanding (no 2nd txn until the response drives M11 B/R).
// On response-mailbox delivery: is_read ? drive M11 R (rdata,resp) : drive M11 B (resp).

// C-05 reset_epoch_handoff FSMs (one per side; see FSM.md §2):
//   epoch[15:0] carried IN both payloads; hipi side stamps from current_epoch_hipi_i,
//   sys side checks vs current_epoch_sys_i; response epoch must equal the pending
//   request's stamped epoch (else drop + EPOCH_FATAL; never drive stale B/R to M11).

// Sticky event: cbb_pulse_toggle_sync equivalent (uses cbb_sync_2ff + toggle reg).
```
## 4. FSM (see FSM.md — AW/W-join + issue FSM §0, two cbb_req_ack_sync internal 4-phase §1, reset_epoch_handoff per-side 3-state FSM §2)
## 5. RTL: full-duplex AXI4-Lite (64-bit addr, WSTRB[3:0], B/R return) <-> 120-bit request mailbox + 51-bit response mailbox (2× cbb_req_ack_sync) + sticky-event toggle + reset_epoch_handoff FSMs (C-05).
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.
## 7. Files to emit: `rtl/cdc/hipi_ctrl_cdc_bridge.sv`; update `rtl/file_list.f`.

## 8. C3G H-01.A deltas (do NOT revert prior content; do NOT alter the C3F drain-counter)
- New first-fault producer leg bundle to M05 via **LEG_HIPI** (record fields in clk_sys):
  `m13_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}` +
  `event_epoch[15:0]` (F-03) + `ack_i` (F-05/F-07), hold-until-ack. Instantiation:
```systemverilog
  // C3G H-01.A / C3H F-03/F-07: first-fault producer leg (LEG_HIPI, clk_sys record
  // fields — plain same-domain handshake; NOT via the 120/51 data mailboxes)
  .m13_first_fault_valid_o,
  .m13_first_fault_code_o(m13_first_fault_code_o[7:0]),      // 0x35 EPOCH_HANDOFF_STALE
  .m13_first_fault_reqid_o(m13_first_fault_reqid_o[7:0]),    // 0xF5 epoch_handoff
  .m13_first_fault_addr_o(m13_first_fault_addr_o[63:0]),
  .m13_first_fault_syndrome_o(m13_first_fault_syndrome_o[31:0]),  // {side,old_epoch,new_epoch,stuck_epoch,leg_id}
  .m13_first_fault_event_epoch_o(m13_first_fault_event_epoch_o[15:0]),  // C3H F-03: current_epoch_sys_i at capture
  .m13_first_fault_ack_i(m13_first_fault_ack_i)             // C3H F-05/F-07: same-domain hold-until-ack
```
- Code owned: `0x35` EPOCH_HANDOFF_STALE (from `epoch_handoff_fatal_o`; multi-producer
  M09/M12/M13/M16, disambiguated by reqid `0xF5` + syndrome `leg_id`).
- `epoch_handoff_fatal_o` remains the local FATAL control flag; the first-fault
  *record fields* now flow through the bundle.
- ⚠️ The C3F-closed `epoch_drain_count_q[5:0]` / `>= 6'd32` compare is UNCHANGED —
  this leg only adds bundle sourcing, it does NOT touch the counter width or compare.
- New assertion `assert_m13_first_fault_payload_hold_until_ack` (verification.md §1).
