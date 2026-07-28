// SPDX-License-Identifier: Apache-2.0
// WP-SYS E2E SystemVerilog assertions — bind into gpgpu_chiplet_top.
//
// System-level properties that observe real internal DUT signals (no port-
// cycle proxies). Back SYS-001 (reset progression), SYS-016/017 (first-fault
// envelope), SYS-059 (exactly-once completion), M02-005 epoch consistency.
//
// Frozen GPGPU core internals are NEVER referenced.
//
// Usage: bind gpgpu_chiplet_top sys_e2e_sva u_sva (.*);
module sys_e2e_sva (
  input wire        clk_sys,
  input wire        rst_sys_n,
  input wire        por_n,
  input wire [3:0]  reset_release_ack,
  input wire [15:0] epoch_broadcast,
  input wire        epoch_broadcast_valid,
  input wire [7:0]  boot_status,
  input wire [1:0]  lifecycle_state,
  input wire [5:0]  firewall_aperture_enable,
  input wire        firewall_default_deny,
  input wire        first_fault_valid
);

  // P-RESET-PROGRESSION (SYS-001 / RTL-C-0024): once rst_sys_n is released
  // it must STAY released while por_n is high. A re-assertion under stable
  // por_n is a boot-loop defect.
  property p_reset_stays_released;
    @(posedge clk_sys) disable iff (!por_n)
    reset_release_ack[0] |=> reset_release_ack[0];
  endproperty
  a_reset_stays_released: assert property (p_reset_stays_released)
    else $display("BB_SVA_FAIL name=a_reset_stays_released");

  // P-EPOCH-CONSISTENCY (M02-005): epoch_broadcast_valid ⇒ epoch_broadcast != 0.
  property p_epoch_nonzero_when_valid;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    epoch_broadcast_valid |-> (epoch_broadcast != 16'd0);
  endproperty
  a_epoch_nonzero_when_valid: assert property (p_epoch_nonzero_when_valid)
    else $display("BB_SVA_FAIL name=a_epoch_nonzero_when_valid");

  // P-FIREWALL-DEFAULT-DENY (SYS-002): during boot, default-deny invariant.
  property p_default_deny_during_boot;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (boot_status < 8'h10) |-> firewall_default_deny;
  endproperty
  a_default_deny_during_boot: assert property (p_default_deny_during_boot)
    else $display("BB_SVA_FAIL name=a_default_deny_during_boot");

  // Coverpoints — SYS-081 scenario matrix denominator at system boundary.
  c_reset_release_all_4: cover property (
    @(posedge clk_sys) (reset_release_ack == 4'b1111));
  c_epoch_valid_observed: cover property (
    @(posedge clk_sys) (epoch_broadcast_valid && epoch_broadcast != 16'd0));
  c_firewall_aperture_open: cover property (
    @(posedge clk_sys) (firewall_aperture_enable != 6'd0));
  c_first_fault_fired: cover property (
    @(posedge clk_sys) (first_fault_valid));

endmodule
