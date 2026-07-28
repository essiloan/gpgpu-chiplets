// gpu_stub.sv -- WP-COMPUTE behavioral stub for frozen GPU.sv (46 ports).
// Purpose: provides the minimal port-compatible stub so M08
//   gpgpu_subsystem_wrapper can be elaborated in a focused harness.
//   The logic-under-test (doorbell FSM, 2-FF CDC, TL->AXI id path) is
//   the REAL RTL; only the GPU core execution model is stubbed here.
// TB stub -- NOT a signoff model.
// Written under PACKAGE_WRITE_SCOPE (WP-COMPUTE only).
`default_nettype none
`timescale 1ns/1ps

module GPU (
  input  wire         clock,
  input  wire         reset,
  // Host request channel (19 fields)
  input  wire         io_host_req_valid,
  output wire         io_host_req_ready,
  input  wire [31:0]  io_host_req_bits_host_wg_id,
  input  wire [3:0]   io_host_req_bits_host_num_wf,
  input  wire [5:0]   io_host_req_bits_host_wf_size,
  input  wire [31:0]  io_host_req_bits_host_start_pc,
  input  wire [15:0]  io_host_req_bits_host_kernel_asid,
  input  wire [10:0]  io_host_req_bits_host_kernel_size_3d_0,
  input  wire [10:0]  io_host_req_bits_host_kernel_size_3d_1,
  input  wire [10:0]  io_host_req_bits_host_kernel_size_3d_2,
  input  wire [31:0]  io_host_req_bits_host_csr_knl,
  input  wire [10:0]  io_host_req_bits_host_vgpr_size_total,
  input  wire [11:0]  io_host_req_bits_host_sgpr_size_total,
  input  wire [17:0]  io_host_req_bits_host_lds_size_total,
  input  wire [10:0]  io_host_req_bits_host_vgpr_size_per_wf,
  input  wire [11:0]  io_host_req_bits_host_sgpr_size_per_wf,
  input  wire [17:0]  io_host_req_bits_host_pds_size_per_wf,
  input  wire [31:0]  io_host_req_bits_host_pds_baseaddr,
  input  wire [31:0]  io_host_req_bits_host_gds_baseaddr,
  input  wire [31:0]  io_host_req_bits_host_gds_size_total,
  input  wire [15:0]  io_host_req_bits_host_asid,
  // Host response channel
  input  wire         io_host_rsp_ready,
  output wire         io_host_rsp_valid,
  output wire [31:0]  io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  // TileLink A channel (GPU is master)
  input  wire         io_out_a_0_ready,
  output wire         io_out_a_0_valid,
  output wire [2:0]   io_out_a_0_bits_opcode,
  output wire [2:0]   io_out_a_0_bits_size,
  output wire [15:0]  io_out_a_0_bits_source,
  output wire [31:0]  io_out_a_0_bits_address,
  output wire [127:0] io_out_a_0_bits_mask,
  output wire [1023:0] io_out_a_0_bits_data,
  output wire [2:0]   io_out_a_0_bits_param,
  // TileLink D channel (response to GPU)
  output wire         io_out_d_0_ready,
  input  wire         io_out_d_0_valid,
  input  wire [2:0]   io_out_d_0_bits_opcode,
  input  wire [6:0]   io_out_d_0_bits_size,
  input  wire [15:0]  io_out_d_0_bits_source,
  input  wire [1023:0] io_out_d_0_bits_data,
  input  wire [2:0]   io_out_d_0_bits_param,
  // Misc
  output wire [31:0]  io_inst_cnt_0,
  output wire [31:0]  io_inst_cnt_1,
  input  wire [19:0]  io_cycle_cnt,
  input  wire         io_icache_invalidate
);

  // -------------------------------------------------------------------
  // Behavioral stub: accepts host_req immediately, drives busy for a
  // fixed number of cycles, then raises host_rsp. Generates TileLink
  // memory requests to exercise the TL->AXI id path under test (fix D).
  //
  // EXEC_CYCLES=128 clk_gpgpu cycles = 256 ns = ~64 clk_sys cycles.
  // This ensures the busy window is OBSERVABLY LONG relative to the
  // AXI-Lite read round-trip (clk_sys: ~10 cycles), so that polling
  // STATUS in the TB always sees busy=1 during the active window.
  // Lengthening the stub's execution latency does NOT mask RTL behavior;
  // the doorbell FSM, CDC 2-FF, and id-remap logic are the REAL RTL.
  // -------------------------------------------------------------------
  localparam EXEC_CYCLES = 128;  // clk_gpgpu cycles; must be >> AXI-Lite RTT

  // --- Host request FSM ---
  reg         req_ready_r;
  reg         rsp_valid_r;
  reg [31:0]  rsp_wg_id_r;
  reg [7:0]   exec_cnt;         // 8-bit: holds 0..127 for EXEC_CYCLES=128

  always_ff @(posedge clock) begin
    if (reset) begin
      req_ready_r <= 1'b1;
      rsp_valid_r <= 1'b0;
      rsp_wg_id_r <= 32'd0;
      exec_cnt    <= 8'd0;
    end else begin
      if (rsp_valid_r && io_host_rsp_ready) begin
        rsp_valid_r <= 1'b0;
        req_ready_r <= 1'b1;    // ready for next request
      end
      if (io_host_req_valid && req_ready_r) begin
        req_ready_r <= 1'b0;    // busy from this cycle
        rsp_wg_id_r <= io_host_req_bits_host_wg_id;
        exec_cnt    <= 8'd0;
      end else if (!req_ready_r && !rsp_valid_r) begin
        exec_cnt <= exec_cnt + 8'd1;
        if (exec_cnt == (EXEC_CYCLES - 1)) begin
          rsp_valid_r <= 1'b1;
        end
      end
    end
  end

  assign io_host_req_ready = req_ready_r;
  assign io_host_rsp_valid = rsp_valid_r;
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = rsp_wg_id_r;

  // --- TileLink A traffic for fix-D id-remap test ---
  // The stub drives two outstanding TL Get requests with distinct source IDs
  // to exercise the round-trip id preservation through tl_a_source -> axi_arid_r
  // -> m_axi_rid -> tl_d_source path in M08.
  reg [1:0]  tl_state;   // 0=idle, 1=send_wr1, 2=send_rd1, 3=wait_rsp
  reg [15:0] tl_src_r;
  reg        tl_a_valid_r;
  reg [2:0]  tl_a_opcode_r;
  reg [15:0] tl_a_source_r;
  reg [31:0] tl_a_address_r;

  // Drive two write + two read requests with distinct source IDs when GPU is executing
  reg [3:0] tl_seq;

  always_ff @(posedge clock) begin
    if (reset) begin
      tl_a_valid_r  <= 1'b0;
      tl_a_opcode_r <= 3'b000;
      tl_a_source_r <= 16'd0;
      tl_a_address_r<= 32'd0;
      tl_seq        <= 4'd0;
    end else begin
      if (tl_a_valid_r && io_out_a_0_ready) begin
        tl_a_valid_r <= 1'b0;   // accepted
        tl_seq <= tl_seq + 4'd1;
      end
      // Inject requests when not busy and slot is free
      if (!tl_a_valid_r && !req_ready_r && tl_seq < 4'd4) begin
        tl_a_valid_r <= 1'b1;
        case (tl_seq)
          4'd0: begin  // Write with source=0xA1
            tl_a_opcode_r  <= 3'b000;   // PutFullData
            tl_a_source_r  <= 16'h00A1;
            tl_a_address_r <= 32'hDEAD_0010;
          end
          4'd1: begin  // Write with source=0xB2
            tl_a_opcode_r  <= 3'b000;
            tl_a_source_r  <= 16'h00B2;
            tl_a_address_r <= 32'hDEAD_0020;
          end
          4'd2: begin  // Read with source=0xC3
            tl_a_opcode_r  <= 3'b100;   // Get
            tl_a_source_r  <= 16'h00C3;
            tl_a_address_r <= 32'hDEAD_0030;
          end
          4'd3: begin  // Read with source=0xD4
            tl_a_opcode_r  <= 3'b100;
            tl_a_source_r  <= 16'h00D4;
            tl_a_address_r <= 32'hDEAD_0040;
          end
          default: tl_a_valid_r <= 1'b0;
        endcase
      end
    end
  end

  assign io_out_a_0_valid   = tl_a_valid_r;
  assign io_out_a_0_bits_opcode  = tl_a_opcode_r;
  assign io_out_a_0_bits_size    = 3'd7;
  assign io_out_a_0_bits_source  = tl_a_source_r;
  assign io_out_a_0_bits_address = tl_a_address_r;
  assign io_out_a_0_bits_mask    = {128{1'b1}};
  assign io_out_a_0_bits_data    = 1024'd0;
  assign io_out_a_0_bits_param   = 3'd0;

  assign io_out_d_0_ready = 1'b1;

  assign io_inst_cnt_0 = 32'd42;
  assign io_inst_cnt_1 = 32'd0;

endmodule
`default_nettype wire
