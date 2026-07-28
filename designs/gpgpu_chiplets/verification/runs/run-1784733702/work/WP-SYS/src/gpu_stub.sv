// =============================================================================
// gpu_stub.sv  -- behavioral stand-in for the frozen Ventus `GPU` core
// run-1784733702 / RTL-C-0024 / WP-SYS
//
// PURPOSE (EXC-FROZEN-GPGPU-CORE, profile system-gpgpu-no-uvm):
//   `GPU` is the SINGLE frozen-core module instantiated by M08
//   (gpgpu_subsystem_wrapper `GPU u_gpu`). Substituting this behavioral stub
//   for the sealed GPU.sv severs all 285 frozen rtl/gpgpu/** files from the
//   sim --binary --timing build, so the REAL integrated
//   gpgpu_chiplet_top (M01 top + M02..M18 + the inline
//   m01_first_fault_aggregator + real M14/M15 DRAM) elaborates and runs.
//   The frozen core is OUTSIDE the coverage denominator per profile, so
//   modelling it behaviorally is sanctioned; we do NOT edit the sealed GPU.sv.
//
//   Port list is an EXACT copy of GPU.sv:82-129 (RTL-C-0024 sealed bytes).
//   Behavior: minimal host-launch handshake + busy window + done response +
//   monotonic instruction counters; memory master (io_out_a) held idle.
//   This is enough to exercise the M08 wrapper's doorbell/busy/completion
//   FSM (E2E-KERNEL-LAUNCH / E2E-COMPLETION-READBACK) at the chiplet boundary.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module GPU (
  input           clock,
                  reset,
  output          io_host_req_ready,
  input           io_host_req_valid,
  input  [31:0]   io_host_req_bits_host_wg_id,
  input  [3:0]    io_host_req_bits_host_num_wf,
  input  [5:0]    io_host_req_bits_host_wf_size,
  input  [31:0]   io_host_req_bits_host_start_pc,
  input  [15:0]   io_host_req_bits_host_kernel_asid,
  input  [10:0]   io_host_req_bits_host_kernel_size_3d_0,
                  io_host_req_bits_host_kernel_size_3d_1,
                  io_host_req_bits_host_kernel_size_3d_2,
  input  [31:0]   io_host_req_bits_host_csr_knl,
  input  [10:0]   io_host_req_bits_host_vgpr_size_total,
  input  [11:0]   io_host_req_bits_host_sgpr_size_total,
  input  [17:0]   io_host_req_bits_host_lds_size_total,
  input  [10:0]   io_host_req_bits_host_vgpr_size_per_wf,
  input  [11:0]   io_host_req_bits_host_sgpr_size_per_wf,
  input  [17:0]   io_host_req_bits_host_pds_size_per_wf,
  input  [31:0]   io_host_req_bits_host_pds_baseaddr,
                  io_host_req_bits_host_gds_baseaddr,
                  io_host_req_bits_host_gds_size_total,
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
                  io_inst_cnt_1,
  input  [19:0]   io_cycle_cnt,
  input           io_icache_invalidate
);

  // ---------------------------------------------------------------------------
  // Behavioral launch FSM: IDLE -> BUSY(N) -> DONE(rsp) -> IDLE
  // ---------------------------------------------------------------------------
  localparam [1:0] S_IDLE = 2'd0, S_BUSY = 2'd1, S_DONE = 2'd2;
  localparam int unsigned BUSY_CYCLES = 32;

  reg [1:0]  st;
  reg [31:0] busy_ctr;
  reg [31:0] wg_id_q;
  reg [31:0] inst_acc;

  always @(posedge clock or posedge reset) begin
    if (reset) begin
      st       <= S_IDLE;
      busy_ctr <= 32'd0;
      wg_id_q  <= 32'd0;
      inst_acc <= 32'd0;
    end else begin
      case (st)
        S_IDLE: begin
          if (io_host_req_valid) begin
            wg_id_q  <= io_host_req_bits_host_wg_id;
            busy_ctr <= 32'd0;
            st       <= S_BUSY;
          end
        end
        S_BUSY: begin
          inst_acc <= inst_acc + 32'd1;   // monotone instruction retire model
          busy_ctr <= busy_ctr + 32'd1;
          if (busy_ctr >= BUSY_CYCLES) st <= S_DONE;
        end
        S_DONE: begin
          if (io_host_rsp_ready) st <= S_IDLE;
        end
        default: st <= S_IDLE;
      endcase
    end
  end

  // Host request accepted only when idle (exactly-once launch admission)
  assign io_host_req_ready = (st == S_IDLE);

  // Completion response held until host consumes it
  assign io_host_rsp_valid = (st == S_DONE);
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = wg_id_q;

  // Instruction counters (split 2x32 as the wrapper expects)
  assign io_inst_cnt_0 = inst_acc;
  assign io_inst_cnt_1 = 32'd0;

  // Memory master idle (no L2 traffic modelled); drain any D-channel beats.
  assign io_out_a_0_valid        = 1'b0;
  assign io_out_a_0_bits_opcode  = 3'd0;
  assign io_out_a_0_bits_size    = 7'd0;
  assign io_out_a_0_bits_source  = 16'd0;
  assign io_out_a_0_bits_address = 32'd0;
  assign io_out_a_0_bits_mask    = 128'd0;
  assign io_out_a_0_bits_data    = 1024'd0;
  assign io_out_a_0_bits_param   = 3'd0;
  assign io_out_d_0_ready        = 1'b1;

endmodule

`default_nettype wire
