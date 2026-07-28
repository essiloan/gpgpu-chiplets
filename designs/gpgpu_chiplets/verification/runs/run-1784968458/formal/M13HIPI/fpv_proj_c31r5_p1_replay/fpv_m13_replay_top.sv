`default_nettype wire
`timescale 1ns/1ps
module fpv_m13_replay_top;
  fpv_m13_top u_harness();
  P1_REPLAY_FIXED: assert property (
    @(posedge u_harness.clk_hipi) disable iff (!u_harness.rst_hipi_n)
    u_harness.dut.req_valid_hipi |=>
      (!u_harness.dut.req_valid_hipi) until (u_harness.dut.rsp_received_hipi || u_harness.dut.abort_pulse_hipi)
  ) else $error("P1_REPLAY_FIXED: failed");
endmodule
`default_nettype wire
