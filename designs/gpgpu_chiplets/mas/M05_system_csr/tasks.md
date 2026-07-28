---
title: "M05 system_csr — tasks.md"
module_id: M05
status: complete
revision: "mas-v4-g3-round-c3a-2026-07-12-completion-mailbox-ownership"
---

# M05 system_csr — tasks.md

## 1. Ports (see MAS.md §1 — includes `m04_clear_authorized_i`, the M08→M05 completion mailbox (`m08_launch_accept_req_i`/`_ack_o`/`_seq_i[31:0]`, `m08_completion_req_i`/`_ack_o` + bundle payload seq/done_id/code/inst_cnt_0/1/cycle_cnt), the **C3F/C3G/C3H first-fault event mailbox** (`first_fault_evt_req_i`/`first_fault_evt_ack_o`/`first_fault_evt_payload_i[151:0]`) driven by the **M01 aggregator (`m01_first_fault_aggregator`, C3H F-01/F-02/F-03 — relocated out of M05)**, and `m08_ras_alert_pending_i`). **RETIRED (C3F H-01, do NOT re-add): the 1-bit `m05_first_fault_local_i` / `m08_first_fault_valid_i` first-fault inputs and the 64-bit `m05_first_fault_log_o` width — superseded by the 152-bit payload mailbox; `m05_first_fault_log_o` is now a 36-bit lossy debug summary.**
## 2. Params: address map from arch_spec/ID/address_map.yaml AND arch_spec/REG/system_registers.rdl
## 3. CBB instances: none (project CSR bank; no CBB for CSR register file in baseline)
## 4. FSM (see FSM.md — includes FIRST_FAULT_CLEAR write-decode accept/deny path)
## 5. RTL
```systemverilog
system_csr u_m05 (
  .clk_i(clk_sys), .rst_ni(rst_sys_n),
  .s_aw_valid_i, .s_aw_ready_o, .s_aw_addr_i, .s_aw_prot_i,
  .s_w_valid_i,  .s_w_ready_o,  .s_w_data_i,  .s_w_strb_i,
  .s_b_valid_o,  .s_b_ready_i,  .s_b_resp_o,
  .s_ar_valid_i, .s_ar_ready_o, .s_ar_addr_i, .s_ar_prot_i,
  .s_r_valid_o,  .s_r_ready_i,  .s_r_data_o,  .s_r_resp_o,
  .m02_status_i, .m03_activity_state_i, .m03_telemetry_i,
  .m04_lifecycle_i, .m04_clear_authorized_i,               // C-14 authorized-clear qualifier
  .m04_aperture_policy_o, .m04_lifecycle_unlock_o,
  // M08->M05 completion mailbox (RB-02/RB-05 Round C3A; req/ack, clk_gpgpu->clk_sys; NO multi-bit 2FF):
  .m08_launch_accept_req_i, .m08_launch_accept_ack_o, .m08_launch_accept_seq_i,
  .m08_completion_req_i, .m08_completion_ack_o,
  .m08_completion_seq_i, .m08_completion_done_id_i, .m08_completion_code_i,
  .m08_completion_inst_cnt_0_i, .m08_completion_inst_cnt_1_i, .m08_completion_cycle_cnt_i,
  // C3F/C3G/C3H H-01 first-fault event mailbox (driven by M01 m01_first_fault_aggregator; 152-bit payload; hold-until-ack):
  .first_fault_evt_req_i, .first_fault_evt_ack_o, .first_fault_evt_payload_i,  // [151:0]
  .m08_ras_alert_pending_i,                                // RAS IRQ source
  .m05_first_fault_log_o, .irq_o                           // log_o = 36-bit lossy debug summary (C3F)
);
// C-14 (M05 write-decode of FIRST_FAULT_CLEAR.clear; NOT an RDL output — C3A RVD-02):
//   accept_clear = first_fault_clear_req && m04_clear_authorized_i;
//   // accept: clear sticky + BRESP=OKAY; deny (LOCKED): BRESP=SLVERR + no state change.
//   // RB-08 set-dominates-clear: same-cycle new fault wins (captured fresh), OLD retired, BRESP OKAY.
// C3A BUFFER_OWNERSHIP ownership FSM (RB-03; sole HW writer; see FSM §8):
//   HOST_OWNED --launch_accept_event--> DEVICE_OWNED --completion_event--> RESULT_READY
//              --host COMPLETION_ACK--> HOST_OWNED (clears COMPLETION_VALID).
// C3A IRQ driver (RB-02; CSR-name equation, NO m08_completion_pending_i alias; see MAS §3):
//   completion_src = COMPLETION_VALID_q && (BUFFER_OWNERSHIP_q == RESULT_READY);
//   irq_pending = completion_src | FIRST_FAULT_VALID_q
//               | (ECC_STATUS_q!=0) | (ALERT_CAUSE_q!=0) | (POISON_GENERATED_CNT_q!=0);
//   assign irq_o = irq_mask_reg[0] & irq_pending;
```
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram. Canonical name `system_csr`.
## 7. Files to emit: `rtl/csr/system_csr.sv`; update `rtl/file_list.f`.
## 8. Round B deltas (do NOT revert Round A §2/§3 — authorized-clear + IRQ equation unchanged)
- Per-register `denied` gate (D1..D4 OR) on W1C writeback (REQ-M05-F06).
- One-hot reg_select from AW decode (single-register-per-beat) (REQ-M05-F07).
- `m05_status.SLVERR_LAST[D]` and `m05_status.DECERR_LAST` first-fault latches.
- DECERR reserved for decode_fail (no such register); SLVERR for D1..D4 (register exists, write refused).
- Per-register atomicity: each CSR has its own `_q`; no shared W1C across registers.
