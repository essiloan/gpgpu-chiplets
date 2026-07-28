`default_nettype wire
`timescale 1ns/1ps
module wp_firewall_replay_top;
  wp_firewall_fpv_top u_harness();
  DRT_REPLAY_FIXED: assert property (
    @(posedge u_harness.clk_mem) disable iff (!u_harness.rst_mem_n)
    $rose(u_harness.m0_aw_granted_denied || u_harness.m1_aw_granted_denied) |->
      ##1 (u_harness.u_m10.b_decerr_pending_q ||
           u_harness.u_m10.w_sink_active_q ||
           u_harness.m0_bvalid ||
           u_harness.m1_bvalid)[*0:$]
  ) else $error("DRT_REPLAY_FIXED: failed");
  DRT_OLD_FORM_CONTROL: assert property (
    @(posedge u_harness.clk_mem) disable iff (!u_harness.rst_mem_n)
    (u_harness.m0_aw_granted_denied || u_harness.m1_aw_granted_denied) |->
      (u_harness.u_m10.b_decerr_pending_q ||
       u_harness.u_m10.w_sink_active_q ||
       u_harness.m0_bvalid ||
       u_harness.m1_bvalid)
  ) else $error("DRT_OLD_FORM_CONTROL: failed");
endmodule
`default_nettype wire
