---
title: "M17 dft_scan_mbist_controller — tasks.md"
module_id: M17
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-scan-abort-vs-mbist-fail-split"
---

# M17 dft_scan_mbist_controller — tasks.md

## 1. Ports (see MAS.md §1 — Round B adds scan_abort_i, mbist_fail_addr_o, mbist_fail_fatal_o, scan_status_o, por_ni)
## 2. Params: SCAN_WIDTH=8, PARTITIONS=6, MBIST_ALGORITHM=March-C, ABORT_DRAIN_CYCLES=4 (Round B), MBIST_FAIL_ADDR_WIDTH=20 (Round B)
## 3. CBB instances: none (project-specific; CBBs not used for DFT controllers)
## 4. FSM (see FSM.md — Round B adds scan-abort path (ABORT_EXIT) + MBIST-FAIL path (MBIST_FAIL_FATAL); disjoint)
## 5. RTL: scan_controller (with ABORT_EXIT arc) + occ_per_domain × 4 + mbist_engine (with MBIST_FAIL_FATAL arc) + test_mode_decoder.
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram. Frozen core interiors MUST NOT be in scan chains.
## 7. Files to emit: `rtl/dft/dft_scan_mbist_controller.sv`; update `rtl/file_list.f`.
## 8. Scan chain instantiation: each functional module (M02..M14, M16, M18) wraps its FFs with scan muxes; M17 drives the chain. Partition mapping: see FSM.md §1 table.
## 9. Round B deltas (do NOT revert Round A content)
- scan_controller FSM gains ABORT_EXIT state (clean exit on `scan_abort_i`).
- mbist_engine FSM gains MBIST_FAIL_FATAL state (terminal; latched FAIL + first-fault addr).
- New ports: scan_abort_i, mbist_fail_addr_o[19:0], mbist_fail_fatal_o, scan_status_o[3:0], por_ni.
- New params: ABORT_DRAIN_CYCLES=4, MBIST_FAIL_ADDR_WIDTH=20.
- mbist_status_o[7:0] encoding: bit[0]=PASS, bit[1]=FAIL (latched).
- mbist_fail_fatal_o cleared ONLY by cold-POR (por_ni==0) or operator `mbist_start_i` re-arm; NOT by warm/sw reset.

## 10. C3G H-01.A deltas (do NOT revert prior content)
- New first-fault producer leg bundle to M05 via **LEG_DFT** (functional → clk_sys req/ack):
  `m17_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}`,
  hold-until-ack. Instantiation:
```systemverilog
  // C3G H-01.A: first-fault producer leg (LEG_DFT, functional -> clk_sys req/ack)
  .current_epoch_i(current_epoch_i[15:0]),                  // C3H F-03 epoch source
  .m17_first_fault_valid_o,
  .m17_first_fault_code_o(m17_first_fault_code_o[7:0]),      // 0x68 DFT_MBIST_FAIL
  .m17_first_fault_reqid_o(m17_first_fault_reqid_o[7:0]),    // 0xF8 dft
  .m17_first_fault_addr_o(m17_first_fault_addr_o[63:0]),     // {44'h0, mbist_fail_addr_o[19:0]}
  .m17_first_fault_syndrome_o(m17_first_fault_syndrome_o[31:0]),  // {mbist_status_o[7:0], failing_partition, ...}
  .m17_first_fault_event_epoch_o(m17_first_fault_event_epoch_o[15:0]),  // C3H F-03 stamped from current_epoch_i
  .m17_first_fault_ack_i                                     // C3H F-05 hold-until-ack from M05 LEG_DFT
```
- Code owned: `0x68` DFT_MBIST_FAIL (from `mbist_fail_fatal_o`; reqid `0xF8` dft,
  addr = `mbist_fail_addr_o` zero-extended to 64).
- `mbist_fail_fatal_o` remains the local terminal control flag; the first-fault
  *record fields* now flow through the bundle.
- New assertion `assert_m17_first_fault_payload_hold_until_ack` (verification.md §1).
