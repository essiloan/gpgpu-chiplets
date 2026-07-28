// cbb_async_fifo_gray.sv -- Verification stub for WP-CTRL package
// Simplified gray-code async FIFO model for simulation-only use.
// Port interface matches instantiation in jtag_tap_debug_gateway (M16).
// Simulation model only; no frozen-RTL edit. No UVM.
// verif_candidate_id: VER-C-CTRL-1784602218  run_tag: run-1784602218  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module cbb_async_fifo_gray #(
  parameter int unsigned Width      = 8,
  parameter int unsigned Depth      = 4,
  parameter int unsigned SyncStages = 2
) (
  // Write port
  input  logic             clk_w_i,
  input  logic             rst_w_ni,
  input  logic             w_valid_i,
  output logic             w_ready_o,
  input  logic [Width-1:0] w_data_i,
  // Read port
  input  logic             clk_r_i,
  input  logic             rst_r_ni,
  output logic             r_valid_o,
  input  logic             r_ready_i,
  output logic [Width-1:0] r_data_o
);
  localparam int AWIDTH = (Depth <= 1) ? 1 : $clog2(Depth);

  logic [Width-1:0] mem [0:Depth-1];
  logic [AWIDTH:0]  wptr, rptr;
  logic             full_w, empty_r;

  assign full_w  = ((wptr[AWIDTH] != rptr[AWIDTH]) && (wptr[AWIDTH-1:0] == rptr[AWIDTH-1:0]));
  assign empty_r = (wptr == rptr);

  assign w_ready_o = !full_w;
  assign r_valid_o = !empty_r;

  always_ff @(posedge clk_w_i or negedge rst_w_ni) begin
    if (!rst_w_ni) begin
      wptr <= '0;
    end else if (w_valid_i && !full_w) begin
      mem[wptr[AWIDTH-1:0]] <= w_data_i;
      wptr <= wptr + 1;
    end
  end

  always_ff @(posedge clk_r_i or negedge rst_r_ni) begin
    if (!rst_r_ni) begin
      rptr <= '0;
    end else if (r_ready_i && !empty_r) begin
      rptr <= rptr + 1;
    end
  end

  assign r_data_o = mem[rptr[AWIDTH-1:0]];
endmodule
`default_nettype wire
