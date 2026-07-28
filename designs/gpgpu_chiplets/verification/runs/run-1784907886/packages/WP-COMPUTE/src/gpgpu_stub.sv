// gpgpu_stub.sv - Minimal behavioral stub of frozen GPU.sv for WP-COMPUTE
// wrapper isolation. The frozen core (rtl/gpgpu/**, 285 files) is READ-ONLY and
// outside this package's stimulus unit; this stub reproduces ONLY the port-level
// contract of GPU.sv (46 ports) needed to drive M08's host_req / host_rsp /
// TileLink-A / TileLink-D interfaces plus the misc ports M08 reads
// (io_inst_cnt_0/1, io_cycle_cnt input, io_icache_invalidate input).
//
// The stub's host_rsp path emits a completion (host_rsp_valid pulse +
// inflight_wg_buffer_host_wf_done_wg_id echo) after a launch is accepted, which
// is what M08 needs to retire a work-group. It is NOT a model of GPU internals.
//
// Authority: this file lives under WP-COMPUTE write-scope and is TB-only; it
// does NOT edit or override any frozen core file.
//
// VB-01 rework (run-1784845705): byte-for-byte copy of the sealed stub from
// run-1784833792 (sha256 578345513828ec1c68fdd88ea77bd2ced15908a39162e7f3c81f2aad3a50b4b2).
// The VB-01 defect is entirely in the TB verdict aggregator + the runner's
// missing --coverage flag; the stub itself is unchanged.
`default_nettype none
`timescale 1ns/1ps

module GPU (
  input  wire         clock,
  input  wire         reset,
  // host_req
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
  // host_rsp
  input  wire         io_host_rsp_ready,
  output wire         io_host_rsp_valid,
  output wire [31:0]  io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  // TileLink A (GPU is source; M08 is sink here — GPU drives A)
  output wire         io_out_a_0_valid,
  input  wire         io_out_a_0_ready,
  output wire [2:0]   io_out_a_0_bits_opcode,
  output wire [2:0]   io_out_a_0_bits_param,
  output wire [6:0]   io_out_a_0_bits_size,
  output wire [15:0]  io_out_a_0_bits_source,
  output wire [31:0]  io_out_a_0_bits_address,
  output wire [127:0] io_out_a_0_bits_mask,
  output wire [1023:0] io_out_a_0_bits_data,
  // TileLink D (GPU is sink; M08 drives D back)
  input  wire         io_out_d_0_valid,
  output wire         io_out_d_0_ready,
  input  wire [2:0]   io_out_d_0_bits_opcode,
  input  wire [2:0]   io_out_d_0_bits_param,
  input  wire [6:0]   io_out_d_0_bits_size,
  input  wire [15:0]  io_out_d_0_bits_source,
  input  wire [1023:0] io_out_d_0_bits_data,
  // misc
  output wire [31:0]  io_inst_cnt_0,
  output wire [31:0]  io_inst_cnt_1,
  input  wire [19:0]  io_cycle_cnt,
  input  wire         io_icache_invalidate
);

  // Host-req accept + completion model.
  // TB-controlled completion enable (clocked into the stub so the TB can drive
  // deterministic latency via the `tb_force_done` hierarchy reference).
  reg [31:0] accepted_wg_id_q;
  reg        accepted_q;     // a launch was accepted, awaiting completion
  reg        do_done_q;      // TB forces a completion this cycle
  reg [5:0]  done_timer_q;   // auto-completion countdown (deterministic latency)

  // Drive A/D default quiescent (M08 wrapper observes tl_a_ready etc.).
  // The stub does NOT autonomously issue TileLink traffic in the default config;
  // the directed TL tests force tl traffic via a separate hierarchy hook
  // (tb_force_tl_a_*) so the source-ID scoreboard can be exercised deterministically.
  reg        a_valid_q;
  reg [2:0]  a_opcode_q;
  reg [6:0]  a_size_q;
  reg [15:0] a_source_q;
  reg [31:0] a_address_q;
  reg [127:0] a_mask_q;
  reg [1023:0] a_data_q;

  // inst counters increment per accepted launch (deterministic, observable)
  reg [31:0] inst_cnt_0_q;
  reg [31:0] inst_cnt_1_q;

  assign io_host_req_ready            = ~accepted_q | do_done_q;
  assign io_host_rsp_valid            = do_done_q & accepted_q;
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = accepted_wg_id_q;

  assign io_out_a_0_valid             = a_valid_q;
  assign io_out_a_0_bits_opcode       = a_opcode_q;
  assign io_out_a_0_bits_param        = 3'b000;
  assign io_out_a_0_bits_size         = a_size_q;
  assign io_out_a_0_bits_source       = a_source_q;
  assign io_out_a_0_bits_address      = a_address_q;
  assign io_out_a_0_bits_mask         = a_mask_q;
  assign io_out_a_0_bits_data         = a_data_q;
  assign io_out_d_0_ready             = 1'b1;

  assign io_inst_cnt_0 = inst_cnt_0_q;
  assign io_inst_cnt_1 = inst_cnt_1_q;

  always_ff @(posedge clock) begin
    if (reset) begin
      accepted_q    <= 1'b0;
      accepted_wg_id_q <= 32'd0;
      do_done_q     <= 1'b0;
      done_timer_q  <= 6'd0;
      a_valid_q     <= 1'b0;
      a_opcode_q    <= 3'b000;
      a_size_q      <= 7'd7;
      a_source_q    <= 16'd0;
      a_address_q   <= 32'd0;
      a_mask_q      <= 128'h0;
      a_data_q      <= 1024'h0;
      inst_cnt_0_q  <= 32'd0;
      inst_cnt_1_q  <= 32'd0;
    end else begin
      do_done_q <= 1'b0; // default: no completion pulse
      // Auto-completion countdown (deterministic latency model). When accepted
      // and the timer elapses, pulse do_done_q for one cycle. TB can still
      // force an immediate do_done_q via hierarchy to test early/late paths.
      if (accepted_q && done_timer_q < 6'd20) done_timer_q <= done_timer_q + 6'd1;
      if (accepted_q && done_timer_q == 6'd20) do_done_q <= 1'b1;
      // Accept a launch
      if (io_host_req_valid && io_host_req_ready && !accepted_q) begin
        accepted_q       <= 1'b1;
        accepted_wg_id_q <= io_host_req_bits_host_wg_id;
        done_timer_q     <= 6'd0;
        inst_cnt_0_q     <= inst_cnt_0_q + 32'd1;
      end
      // Emit completion when TB forces it
      if (do_done_q && accepted_q) begin
        accepted_q  <= 1'b0;
        done_timer_q <= 6'd0;
      end
      // Clear A after handshake
      if (a_valid_q && io_out_a_0_ready) a_valid_q <= 1'b0;
    end
  end

endmodule
`default_nettype wire
