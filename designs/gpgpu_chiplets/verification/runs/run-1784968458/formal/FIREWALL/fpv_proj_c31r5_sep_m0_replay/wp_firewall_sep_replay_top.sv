`default_nettype wire
`timescale 1ns/1ps
module wp_firewall_sep_replay_top;
  wp_firewall_fpv_top u_harness();
  SEP_M0_ANTECEDENT_REACHABLE: cover property (
    @(posedge u_harness.clk_mem) disable iff (!u_harness.rst_mem_n)
    (u_harness.u_m10.aw_arb_valid && u_harness.u_m10.aw_grant_m0 && !u_harness.u_m10.m0_aw_fw_allow)
  );
  SEP_M0_LEGAL_TERMINATION_AFTER_GRANT: assert property (
    @(posedge u_harness.clk_mem) disable iff (!u_harness.rst_mem_n)
    (u_harness.u_m10.aw_arb_valid && u_harness.u_m10.aw_grant_m0 && !u_harness.u_m10.m0_aw_fw_allow) |->
      ##1 (u_harness.u_m10.b_decerr_pending_q || u_harness.u_m10.w_sink_active_q)[*0:$]
  ) else $error("SEP_M0_LEGAL_TERMINATION: failed");
endmodule
`default_nettype wire
