// gpu_stub.sv -- Behavioral stub for frozen GPU.sv (46 ports)
// Used ONLY in WP-COMPUTE testbench compilation (no frozen-core internals exposed).
// Change authority: WP-COMPUTE wrapper/monitor/checker only.
// DO NOT use in synthesis or regression against the real GPU.sv.
`default_nettype none
`timescale 1ns/1ps

module GPU (
  input  wire          clock,
  input  wire          reset,
  // Host request channel (19 fields)
  input  wire          io_host_req_valid,
  output wire          io_host_req_ready,
  input  wire [31:0]   io_host_req_bits_host_wg_id,
  input  wire [3:0]    io_host_req_bits_host_num_wf,
  input  wire [5:0]    io_host_req_bits_host_wf_size,
  input  wire [31:0]   io_host_req_bits_host_start_pc,
  input  wire [15:0]   io_host_req_bits_host_kernel_asid,
  input  wire [10:0]   io_host_req_bits_host_kernel_size_3d_0,
  input  wire [10:0]   io_host_req_bits_host_kernel_size_3d_1,
  input  wire [10:0]   io_host_req_bits_host_kernel_size_3d_2,
  input  wire [31:0]   io_host_req_bits_host_csr_knl,
  input  wire [10:0]   io_host_req_bits_host_vgpr_size_total,
  input  wire [11:0]   io_host_req_bits_host_sgpr_size_total,
  input  wire [17:0]   io_host_req_bits_host_lds_size_total,
  input  wire [10:0]   io_host_req_bits_host_vgpr_size_per_wf,
  input  wire [11:0]   io_host_req_bits_host_sgpr_size_per_wf,
  input  wire [17:0]   io_host_req_bits_host_pds_size_per_wf,
  input  wire [31:0]   io_host_req_bits_host_pds_baseaddr,
  input  wire [31:0]   io_host_req_bits_host_gds_baseaddr,
  input  wire [31:0]   io_host_req_bits_host_gds_size_total,
  input  wire [15:0]   io_host_req_bits_host_asid,
  // Host response channel
  input  wire          io_host_rsp_ready,
  output wire          io_host_rsp_valid,
  output wire [31:0]   io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  // TileLink A channel
  input  wire          io_out_a_0_ready,
  output wire          io_out_a_0_valid,
  output wire [2:0]    io_out_a_0_bits_opcode,
  output wire [6:0]    io_out_a_0_bits_size,
  output wire [15:0]   io_out_a_0_bits_source,
  output wire [31:0]   io_out_a_0_bits_address,
  output wire [127:0]  io_out_a_0_bits_mask,
  output wire [1023:0] io_out_a_0_bits_data,
  output wire [2:0]    io_out_a_0_bits_param,
  // TileLink D channel
  output wire          io_out_d_0_ready,
  input  wire          io_out_d_0_valid,
  input  wire [2:0]    io_out_d_0_bits_opcode,
  input  wire [6:0]    io_out_d_0_bits_size,
  input  wire [15:0]   io_out_d_0_bits_source,
  input  wire [1023:0] io_out_d_0_bits_data,
  input  wire [2:0]    io_out_d_0_bits_param,
  // Misc
  output wire [31:0]   io_inst_cnt_0,
  output wire [31:0]   io_inst_cnt_1,
  input  wire [19:0]   io_cycle_cnt,
  input  wire          io_icache_invalidate
);

  // -----------------------------------------------------------------------
  // Stub FSM: IDLE -> ACCEPT -> EXECUTE -> RESPOND
  // Accepts a host_req, fires a non-zero completion after EXEC_CYCLES,
  // produces one TL write beat (source_id preserved), then goes back to IDLE.
  // -----------------------------------------------------------------------
  localparam integer EXEC_CYCLES = 8;

  typedef enum logic [1:0] {
    S_IDLE    = 2'b00,
    S_ACCEPT  = 2'b01,
    S_EXECUTE = 2'b10,
    S_RESPOND = 2'b11
  } stub_fsm_t;

  stub_fsm_t fsm_q;
  reg [31:0]  wg_id_q;
  reg [7:0]   exec_cnt_q;

  // Host request ready: accept when idle
  assign io_host_req_ready = (fsm_q == S_IDLE);

  // Host response: valid in RESPOND state with NON-ZERO wg_id (REV-F-003 test target)
  assign io_host_rsp_valid = (fsm_q == S_RESPOND);
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = wg_id_q;

  // TL A channel: one write beat issued during EXECUTE (source_id = wg_id[15:0])
  // drives source_id through the TL->AXI adapter for source-ID-remap scoreboard
  reg tl_issued_q;
  assign io_out_a_0_valid   = (fsm_q == S_EXECUTE) && !tl_issued_q;
  assign io_out_a_0_bits_opcode  = 3'b000; // PutFullData
  assign io_out_a_0_bits_size    = 7'd7;
  assign io_out_a_0_bits_source  = wg_id_q[15:0];
  assign io_out_a_0_bits_address = {wg_id_q[3:0], 28'hABC_1234};
  assign io_out_a_0_bits_mask    = {128{1'b1}};
  assign io_out_a_0_bits_data    = {1024{1'b0}};
  assign io_out_a_0_bits_param   = 3'b000;

  // TL D channel: always ready to consume responses
  assign io_out_d_0_ready = 1'b1;

  // Perf counters (non-zero when active)
  assign io_inst_cnt_0 = (fsm_q != S_IDLE) ? (32'd1 + {12'd0, wg_id_q[19:0]}) : 32'd0;
  assign io_inst_cnt_1 = 32'd0;

  always_ff @(posedge clock) begin
    if (reset) begin
      fsm_q       <= S_IDLE;
      wg_id_q     <= 32'd0;
      exec_cnt_q  <= 8'd0;
      tl_issued_q <= 1'b0;
    end else begin
      case (fsm_q)
        S_IDLE: begin
          tl_issued_q <= 1'b0;
          if (io_host_req_valid) begin
            wg_id_q    <= io_host_req_bits_host_wg_id;
            exec_cnt_q <= 8'd0;
            fsm_q      <= S_ACCEPT;
          end
        end
        S_ACCEPT: begin
          // one-cycle handshake; move to execute
          fsm_q <= S_EXECUTE;
        end
        S_EXECUTE: begin
          // Issue one TL write on first cycle
          if (!tl_issued_q && io_out_a_0_ready) begin
            tl_issued_q <= 1'b1;
          end
          exec_cnt_q <= exec_cnt_q + 8'd1;
          if (exec_cnt_q >= 8'(EXEC_CYCLES - 1)) begin
            fsm_q <= S_RESPOND;
          end
        end
        S_RESPOND: begin
          if (io_host_rsp_ready) begin
            fsm_q <= S_IDLE;
          end
        end
        default: fsm_q <= S_IDLE;
      endcase
    end
  end

endmodule
`default_nettype wire
