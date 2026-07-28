// gpu_stub.sv -- TB-ONLY behavioral stub of the frozen GPU.sv for WP-CLK self-test.
//
// The frozen GPGPU core (rtl/gpgpu/**, 285 modules) is OUT OF SCOPE for WP-CLK and
// pulling it in would make the self-test infeasible and out-of-scope (it belongs
// to WP-COMPUTE/WP-SYS). This stub satisfies the gpgpu_subsystem_wrapper's GPU
// instantiation port-for-port (matching designs/gpgpu_chiplets/rtl/gpgpu/top/GPU.sv
// line-for-line) with quiescent behavior, so WP-CLK can verify the M08 launch_gate
// bypass-prevention logic in isolation.
//
// This file is a TESTBENCH artifact (lives in work/WP-CLK/src/), NOT an RTL edit.
// It is never compiled into the released RTL or referenced by the design.
`default_nettype none
`timescale 1ns/1ps

module GPU (
  input           clock,
  input           reset,
  output          io_host_req_ready,
  input           io_host_req_valid,
  input  [31:0]   io_host_req_bits_host_wg_id,
  input  [3:0]    io_host_req_bits_host_num_wf,
  input  [5:0]    io_host_req_bits_host_wf_size,
  input  [31:0]   io_host_req_bits_host_start_pc,
  input  [15:0]   io_host_req_bits_host_kernel_asid,
  input  [10:0]   io_host_req_bits_host_kernel_size_3d_0,
  input  [10:0]   io_host_req_bits_host_kernel_size_3d_1,
  input  [10:0]   io_host_req_bits_host_kernel_size_3d_2,
  input  [31:0]   io_host_req_bits_host_csr_knl,
  input  [10:0]   io_host_req_bits_host_vgpr_size_total,
  input  [11:0]   io_host_req_bits_host_sgpr_size_total,
  input  [17:0]   io_host_req_bits_host_lds_size_total,
  input  [10:0]   io_host_req_bits_host_vgpr_size_per_wf,
  input  [11:0]   io_host_req_bits_host_sgpr_size_per_wf,
  input  [17:0]   io_host_req_bits_host_pds_size_per_wf,
  input  [31:0]   io_host_req_bits_host_pds_baseaddr,
  input  [31:0]   io_host_req_bits_host_gds_baseaddr,
  input  [31:0]   io_host_req_bits_host_gds_size_total,
  input  [15:0]   io_host_req_bits_host_asid,
  input           io_host_rsp_ready,
  output          io_host_rsp_valid,
  output [31:0]   io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  input           io_out_a_0_ready,
  output          io_out_a_0_valid,
  output [2:0]    io_out_a_0_bits_opcode,
  output [6:0]    io_out_a_0_bits_size,
  output [15:0]   io_out_a_0_bits_source,
  output [31:0]   io_out_a_0_bits_address,
  output [127:0]  io_out_a_0_bits_mask,
  output [1023:0] io_out_a_0_bits_data,
  output [2:0]    io_out_a_0_bits_param,
  output          io_out_d_0_ready,
  input           io_out_d_0_valid,
  input  [2:0]    io_out_d_0_bits_opcode,
  input  [6:0]    io_out_d_0_bits_size,
  input  [15:0]   io_out_d_0_bits_source,
  input  [1023:0] io_out_d_0_bits_data,
  input  [2:0]    io_out_d_0_bits_param,
  output [31:0]   io_inst_cnt_0,
  output [31:0]   io_inst_cnt_1,
  input  [19:0]   io_cycle_cnt,
  input           io_icache_invalidate
);
  // Quiescent behavioral model (VB-04, run-1784845705): NEVER assert
  // io_host_req_ready. This makes any admitted DOORBELL_FIRE STICKY: the M08
  // launch FSM (gpgpu_subsystem_wrapper.sv:412-460) enters L_LAUNCH_PENDING on
  // db_req_gpgpu_r and never advances (L_LAUNCH_PENDING->L_ACTIVE requires
  // gpu_host_req_ready_w=1 at line 430). Consequently, after one admitted fire:
  //     db_req_vld  stays HIGH (no ack_sync_sys[1] rising edge to clear it,
  //                                  line 341-342)
  //     gpu_busy_gpgpu stays HIGH (lfsm != L_IDLE forever, line 462)
  //     gpu_busy_sync[1] goes HIGH after the 2-FF CDC into clk_sys (line 265)
  // This deterministically isolates the two non-launch_gate qualifiers of the
  // sealed RTL-C-0030 admission predicate (line 230):
  //     if (launch_gate && !gpu_busy_sync[1] && !db_req_vld) -> OKAY else SLVERR
  // so T05b (db_req_vld=1 -> SLVERR) and T05c (gpu_busy=1 -> SLVERR) are
  // race-free. The frozen GPU datapath is never exercised (out of WP-CLK scope).
  assign io_host_req_ready = 1'b0;
  assign io_host_rsp_valid = 1'b0;
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = 32'h0;
  assign io_out_a_0_valid        = 1'b0;
  assign io_out_a_0_bits_opcode  = 3'h0;
  assign io_out_a_0_bits_size    = 7'h0;
  assign io_out_a_0_bits_source  = 16'h0;
  assign io_out_a_0_bits_address = 32'h0;
  assign io_out_a_0_bits_mask    = {128{1'b0}};
  assign io_out_a_0_bits_data    = {1024{1'b0}};
  assign io_out_a_0_bits_param   = 3'h0;
  assign io_out_d_0_ready        = 1'b1;
  assign io_inst_cnt_0           = 32'h0;
  assign io_inst_cnt_1           = 32'h0;
endmodule
`default_nettype wire
