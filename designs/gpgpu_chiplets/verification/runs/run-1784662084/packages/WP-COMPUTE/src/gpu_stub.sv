// gpu_stub.sv -- WP-COMPUTE behavioral stub for frozen GPU.sv
// Behaviorally models the frozen Ventus GPU host_req/rsp + TileLink-A/D
// interface so that the M08 wrapper can be exercised without elaborating
// the full 287-module frozen core. Frozen-core-excluded denominator.
//
// TB backdoor ports (tb_tl_*) let the directed TBs push explicit TL-A beats
// into the wrapper's adapter without forcing the autonomous generator.
// NOTE: the wrapper does NOT wire tb_tl_* (those are stub-only). To remain
// robust when tb_tl_valid is left undriven (Verilator PINMISSING warning,
// default 1'bz / X), the autonomous-vs-directed mux below uses a strict
// 4-state compare: the directed path is taken ONLY when tb_tl_valid === 1'b1.
// X/Z selects the autonomous generator, so simulation never sees X on
// io_out_a_0_*.
//
// verif_candidate_id: VER-C-RTL-C-0021
// rtl_candidate_id  : RTL-C-0021
// run_tag           : run-1784662084
// package_id        : WP-COMPUTE
`default_nettype none
`timescale 1ns/1ps

module GPU (
  // ---------- Frozen GPU native interface (matched to GPU.sv) ----------
  input  wire         clock,
  input  wire         reset,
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
  input  wire         io_host_rsp_ready,
  output wire         io_host_rsp_valid,
  output wire [31:0]  io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,
  input  wire         io_out_a_0_ready,
  output wire         io_out_a_0_valid,
  output wire [2:0]   io_out_a_0_bits_opcode,
  output wire [6:0]   io_out_a_0_bits_size,
  output wire [15:0]  io_out_a_0_bits_source,
  output wire [31:0]  io_out_a_0_bits_address,
  output wire [127:0] io_out_a_0_bits_mask,
  output wire [1023:0] io_out_a_0_bits_data,
  output wire [2:0]   io_out_a_0_bits_param,
  output wire         io_out_d_0_ready,
  input  wire         io_out_d_0_valid,
  input  wire [2:0]   io_out_d_0_bits_opcode,
  input  wire [6:0]   io_out_d_0_bits_size,
  input  wire [15:0]  io_out_d_0_bits_source,
  input  wire [1023:0] io_out_d_0_bits_data,
  input  wire [2:0]   io_out_d_0_bits_param,
  output wire [31:0]  io_inst_cnt_0,
  output wire [31:0]  io_inst_cnt_1,
  input  wire [19:0]  io_cycle_cnt,
  input  wire         io_icache_invalidate,
  // ---------- TB backdoor (behavioral stub only; never on real GPU.sv) ----------
  input  wire         tb_tl_valid,
  input  wire [2:0]   tb_tl_opcode,
  input  wire [15:0]  tb_tl_source,
  input  wire [31:0]  tb_tl_address,
  input  wire [127:0] tb_tl_mask,
  input  wire [1023:0] tb_tl_data,
  input  wire [1:0]   tb_fault_mode_in,
  output wire [11:0]  tl_seq_o
);

  // EXEC length chosen per accept; bounded to <= 4095 cycles.
  reg [11:0]  exec_length;
  reg [11:0]  exec_cnt;
  reg         req_pending;
  reg         req_ready_r;
  reg         rsp_valid_r;
  reg [31:0]  rsp_wg_id_r;
  reg [31:0]  inst_cnt_0_r;
  reg [31:0]  inst_cnt_1_r;
  reg         icache_inv_seen;
  reg [19:0]  cycle_cnt_seen;
  reg [1:0]   fault_mode_r;

  always_ff @(posedge clock) begin
    if (reset) begin
      req_pending    <= 1'b0;
      req_ready_r    <= 1'b1;
      rsp_valid_r    <= 1'b0;
      rsp_wg_id_r    <= 32'd0;
      exec_cnt       <= 12'd0;
      exec_length    <= 12'd32;
      inst_cnt_0_r   <= 32'd0;
      inst_cnt_1_r   <= 32'd0;
      icache_inv_seen<= 1'b0;
      cycle_cnt_seen <= 20'd0;
      fault_mode_r   <= 2'd0;
    end else begin
      fault_mode_r   <= tb_fault_mode_in;
      cycle_cnt_seen <= io_cycle_cnt;
      if (io_icache_invalidate) icache_inv_seen <= 1'b1;

      if (rsp_valid_r && io_host_rsp_ready) begin
        rsp_valid_r  <= 1'b0;
        req_ready_r  <= 1'b1;
        inst_cnt_1_r <= inst_cnt_1_r + 32'd1;
      end

      if (io_host_req_valid && req_ready_r && !rsp_valid_r) begin
        req_ready_r <= 1'b0;
        rsp_wg_id_r <= (fault_mode_r == 2'd2)
                       ? (io_host_req_bits_host_wg_id ^ 32'hFFFF_FFFF)
                       : io_host_req_bits_host_wg_id;
        exec_cnt    <= 12'd0;
        exec_length <= 12'd16 + {2'b0, io_host_req_bits_host_wg_id[9:0]};
        req_pending <= 1'b1;
        inst_cnt_0_r<= inst_cnt_0_r + {28'd0, io_host_req_bits_host_num_wf};
      end else if (req_pending && !rsp_valid_r && fault_mode_r != 2'd1) begin
        exec_cnt <= exec_cnt + 12'd1;
        if (exec_cnt >= exec_length) begin
          rsp_valid_r <= 1'b1;
          req_pending <= 1'b0;
        end
      end
    end
  end

  // fault_mode_r is set inside the main always_ff above (single writer).

  assign io_host_req_ready = req_ready_r;
  assign io_host_rsp_valid = rsp_valid_r;
  assign io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id = rsp_wg_id_r;
  assign io_inst_cnt_0 = inst_cnt_0_r;
  assign io_inst_cnt_1 = inst_cnt_1_r;
  assign io_out_d_0_ready = 1'b1;

  // -----------------------------------------------------------------------
  // Autonomous TL-A generator: walks 64 mixed transactions across
  // PutFullData / Get / PutPartialData so axi_awid, axi_arid, axi_awaddr,
  // axi_araddr and axi_wstrb all toggle. Suppressed when the TB drives
  // tb_tl_valid (directed beats).
  // -----------------------------------------------------------------------
  reg [2:0]   tl_a_opcode_r;
  reg [15:0]  tl_a_source_r;
  reg [31:0]  tl_a_address_r;
  reg [127:0] tl_a_mask_r;
  reg [1023:0] tl_a_data_r;
  reg [6:0]   tl_seq;
  reg         tl_a_valid_r;

  always_ff @(posedge clock) begin
    if (reset) begin
      tl_a_valid_r  <= 1'b0;
      tl_a_opcode_r <= 3'b000;
      tl_a_source_r <= 16'd0;
      tl_a_address_r<= 32'd0;
      tl_a_mask_r   <= 128'd0;
      tl_a_data_r   <= 1024'd0;
      tl_seq        <= 7'd0;
    end else begin
      if (tl_a_valid_r && io_out_a_0_ready) begin
        tl_a_valid_r <= 1'b0;
        tl_seq       <= tl_seq + 7'd1;
      end else if (!tl_a_valid_r && req_pending && tl_seq < 7'd64) begin
        tl_a_valid_r <= 1'b1;
        case (tl_seq[1:0])
          2'b00: begin
            tl_a_opcode_r <= 3'b000;
            tl_a_mask_r   <= {128{1'b1}};
            tl_a_data_r   <= {16{tl_seq[5:0], 26'd0}};
          end
          2'b01: begin
            tl_a_opcode_r <= 3'b100;
            tl_a_mask_r   <= {128{1'b1}};
            tl_a_data_r   <= 1024'd0;
          end
          2'b10: begin
            tl_a_opcode_r <= 3'b001;
            tl_a_mask_r   <= {64'h0, {64{1'b1}}};
            tl_a_data_r   <= {1024{1'b1}};
          end
          2'b11: begin
            tl_a_opcode_r <= 3'b001;
            tl_a_mask_r   <= {{64{1'b1}}, 64'h0};
            tl_a_data_r   <= {1024{1'b1}};
          end
        endcase
        tl_a_source_r  <= {8'h01, tl_seq[7:0]};
        tl_a_address_r <= {1'b1, tl_seq[5:0], 25'd0};
      end
    end
  end

  // Strict 4-state compare: directed path is selected ONLY on an explicit
  // tb_tl_valid === 1'b1. When the wrapper leaves tb_tl_valid undriven (X/Z),
  // we fall through to the autonomous TL generator, so no X ever reaches
  // io_out_a_0_*.
  wire tb_tl_drive = (tb_tl_valid === 1'b1);
  assign io_out_a_0_valid        = tb_tl_drive ? 1'b1           : tl_a_valid_r;
  assign io_out_a_0_bits_opcode  = tb_tl_drive ? tb_tl_opcode   : tl_a_opcode_r;
  assign io_out_a_0_bits_size    = tb_tl_drive ? 3'd7           : 3'd7;
  assign io_out_a_0_bits_source  = tb_tl_drive ? tb_tl_source   : tl_a_source_r;
  assign io_out_a_0_bits_address = tb_tl_drive ? tb_tl_address  : tl_a_address_r;
  assign io_out_a_0_bits_mask    = tb_tl_drive ? tb_tl_mask     : tl_a_mask_r;
  assign io_out_a_0_bits_data    = tb_tl_drive ? tb_tl_data     : tl_a_data_r;
  assign io_out_a_0_bits_param   = 3'd0;
  assign tl_seq_o                = {4'd0, tl_seq};

endmodule
`default_nettype wire
