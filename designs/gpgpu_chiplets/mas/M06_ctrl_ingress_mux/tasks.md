---
title: "M06 ctrl_ingress_mux — tasks.md"
module_id: M06
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-drain-timeout-fatal"
---

# M06 ctrl_ingress_mux — tasks.md

## 1. Ports (see MAS.md §1 — Round B adds `fatal_drain_stuck_o`, `por_ni`, widens `owner_o` to 3-bit)
## 2. Params: `DRAIN_TIMEOUT_CYCLES = 64` (Round B)
## 3. CBB instances: none (FSM + AXI-Lite mux; project-owned)
## 4. FSM (see FSM.md — Round B widens state encoding to 3-bit, adds FATAL_DRAIN_STUCK terminal)
## 5. RTL
```systemverilog
ctrl_ingress_mux u_m06 (
  .clk_i(clk_sys), .rst_ni(rst_sys_n),
  .por_ni(por_n),                            // Round B: cold-POR-only FATAL clear
  .current_epoch_i(current_epoch_i[15:0]),   // C3H F-03: clk_sys current_epoch source
  .hipi_axil_m_*(...), .jtag_axil_m_*(...),
  .fabric_axil_s_*(...),
  .owner_o(owner_o[2:0]),                    // Round B: widened to 3-bit
  .switch_req_i, .quiescent_busy_o,
  .fatal_drain_stuck_o,                      // Round B: local terminal flag
  // C3G H-01.A / C3H F-01/F-03/F-05: first-fault producer leg (LEG_CTRL, clk_sys same-domain)
  .m06_first_fault_valid_o,
  .m06_first_fault_code_o(m06_first_fault_code_o[7:0]),      // 0x36 PA_HI / 0x66 DRAIN_STUCK
  .m06_first_fault_reqid_o(m06_first_fault_reqid_o[7:0]),    // AXI 0x00-0x17 or 0xF7
  .m06_first_fault_addr_o(m06_first_fault_addr_o[63:0]),
  .m06_first_fault_syndrome_o(m06_first_fault_syndrome_o[31:0]),
  .m06_first_fault_event_epoch_o(m06_first_fault_event_epoch_o[15:0]), // F-03: stamped from current_epoch_i
  .m06_first_fault_ack_i                                     // F-05: hold-until-ack from M05 LEG_CTRL
);
// Round B additions:
//   localparam DRAIN_TIMEOUT_CYCLES = 64;
//   reg [6:0] drain_count_q; reg fatal_drain_stuck_q; reg target_owner_q;
//   // DRAIN_FOR_SWITCH: drain_count_q <= (drain_count_q==0) ? 0 : drain_count_q - 1;
//   //   on drain_count_q==0 && !quiescent: -> FATAL_DRAIN_STUCK; raise first-fault.
//   // FATAL_DRAIN_STUCK: sticky; cleared ONLY by por_ni==0 (not rst_ni alone).
//   // In FATAL: fabric_axil_s_*_o driven to DECERR; owner_o[1:0]=2'b00; owner_o[2]=1.
```
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.
## 7. Files to emit: `rtl/control/ctrl_ingress_mux.sv`; update `rtl/file_list.f`.
## 8. Round B deltas (do NOT revert Round A content)
- New param `DRAIN_TIMEOUT_CYCLES=64`.
- New port `fatal_drain_stuck_o` to M05; widen `owner_o` 2→3 bit; add `por_ni` input.
- New state FATAL_DRAIN_STUCK (terminal; cold-POR-only).

## 9. C3G H-01.A deltas (do NOT revert prior content)
- New first-fault producer leg bundle to M05 via **LEG_CTRL** (clk_sys same-domain):
  `m06_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}`,
  hold-until-ack.
- Codes owned: `0x36` CTRL_PA_HI_VIOLATION (from `pa_hi_violation_o`), `0x66`
  CTRL_DRAIN_STUCK (from `fatal_drain_stuck_o`). Non-txn reqid `0xF7` ctrl_drain.
- `pa_hi_violation_o` / `fatal_drain_stuck_o` remain as local control flags; the
  first-fault *record fields* now flow through the bundle.
- New assertion `assert_m06_first_fault_payload_hold_until_ack` (verification.md §1).
