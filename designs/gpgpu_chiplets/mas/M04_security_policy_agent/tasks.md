---
title: "M04 security_policy_agent — tasks.md"
module_id: M04
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-invalid-strap-fail-secure"
---

# M04 security_policy_agent — tasks.md

## 1. Ports (see MAS.md §1 — Round B adds `invalid_strap_flag_o` and requires `por_ni` for cold-POR-only clear)
## 2. Params: none
## 3. CBB instances: none (project-owned; product RoT is OI-SEC-001 outside baseline)
## 4. FSM (see FSM.md — Round B adds fail-secure 2'b11 → LOCKED sanitize at strap-sample edge)
## 5. RTL
```systemverilog
security_policy_agent u_m04 (
  .clk_i(clk_sys), .rst_ni(rst_sys_n),
  .por_ni(por_n),                            // Round B: cold-POR reference
  .lifecycle_strap_i, .csr_lifecycle_unlock_i, .csr_aperture_policy_i,
  .csr_debug_policy_grant_i,                 // C-14: from M05 status_window.DEBUG_POLICY[0]
  .m10_firewall_check_i, .m14_firewall_check_i,
  .current_epoch_i,                          // C3H F-03: clk_sys current_epoch source for the event-epoch stamp
  .lifecycle_o, .auth_result_o, .firewall_decision_o,
  .first_fault_o,                            // bare local strobe (retained for internal FSM use)
  // C3H F-01/F-03/F-05 first-fault producer leg (LEG_SEC, clk_sys same-domain):
  .m04_first_fault_valid_o, .m04_first_fault_code_o, .m04_first_fault_reqid_o,
  .m04_first_fault_addr_o, .m04_first_fault_syndrome_o,
  .m04_first_fault_event_epoch_o,            // F-03: stamped from current_epoch_i at fault time
  .m04_first_fault_ack_i,                    // F-05: hold-until-ack from M05 LEG_SEC sub-aggregator
  .clear_authorized_o,                       // C-14: to M05 first-fault clear gate
  .invalid_strap_flag_o                      // Round B: to M05 telemetry (sticky)
);
// C-14 generatable equation (Round A, unchanged):
//   assign clear_authorized_o = (lifecycle_o != 2'b10) && csr_debug_policy_grant_i;
// Round B fail-secure strap sanitize (at cold-POR sample edge):
//   wire [1:0] sanitized_strap = (lifecycle_strap_i == 2'b11) ? 2'b10 : lifecycle_strap_i;
//   always @(posedge clk_i or negedge por_ni) begin
//     if (!por_ni) begin lifecycle_q <= 2'b10; invalid_strap_flag_q <= 1'b0; end  // cold-POR default LOCKED
//     else if (sample_edge) begin
//       lifecycle_q <= sanitized_strap;
//       if (lifecycle_strap_i == 2'b11) begin
//         invalid_strap_flag_q <= 1'b1;       // sticky telemetry
//         raise_first_fault(M04_INVALID_STRAP, lifecycle_strap_i);  // one-shot
//       end
//     end
//   end
//   // lifecycle_q NEVER holds 2'b11 (formal property).
```
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.
## 7. Files to emit: `rtl/security/security_policy_agent.sv`; update `rtl/file_list.f`.
## 8. Round B deltas (do NOT revert Round A §2 clear_authorized equation)
- New port: `invalid_strap_flag_o` to M05 telemetry; add `por_ni` input.
- Strap sanitize: 2'b11 → 2'b10 (LOCKED) at the cold-POR sample edge.
- `invalid_strap_flag_q` sticky; cleared ONLY by cold-POR (por_ni==0); NOT by warm/sw reset.
- First-fault pulse to M05 cause=M04_INVALID_STRAP on a 2'b11 sample (one-shot).
- Formal property: `lifecycle_q` never holds 2'b11.
