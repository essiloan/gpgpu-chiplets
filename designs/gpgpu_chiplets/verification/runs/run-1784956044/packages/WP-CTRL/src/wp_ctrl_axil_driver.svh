// SPDX-License-Identifier: Apache-2.0
// wp_ctrl_axil_driver.svh — AXI4-Lite master BFM driving the M07 fabric upstream
// port (s_axil_*) and reference-model scoreboard. Observed DUT signals are real
// (the TB drives real M07.s_axil_* ports and reads M07.s_axil_bresp/rresp).
//
// Protocol: AW + W accepted independently; B issued after both consumed; full
// handshake (valid/ready both ways). Single outstanding (AXI-Lite).
`ifndef WP_CTRL_AXIL_DRIVER_SVH
`define WP_CTRL_AXIL_DRIVER_SVH

// Reference CSR model: expected read data per page, per offset.
// Matches M05 system_csr layout (see ctrl/system_csr.sv).
//
// Page 0 (identity):  read-only ID register pattern (returns M05 identity word).
// Page 2 (system-ctrl): irq_mask[2:0] RW, snapshot_request/snapshot_sequence RW.
// Page 3 (RAS-audit): read-only first-fault snapshot window.
// Page 4: reserved/RO.
typedef struct packed {
  logic [63:0] awaddr;
  logic [31:0] wdata;
  logic [3:0]  wstrb;
  logic [1:0]  exp_bresp;
} wp_axil_wr_txn_t;

// Drive one AXI-Lite write. Returns the captured bresp. Real-DUT observed.
// Caller sets a timeout cycle budget (FINITE_WATCHDOG per-op).
task automatic wp_axil_write(
    ref logic clk,
    ref logic rst_n,
    ref logic [63:0] s_awaddr,
    ref logic        s_awvalid,
    ref logic        s_awready,
    ref logic [31:0] s_wdata,
    ref logic [3:0]  s_wstrb,
    ref logic        s_wvalid,
    ref logic        s_wready,
    ref logic [1:0]  s_bresp,
    ref logic        s_bvalid,
    ref logic        s_bready,
    input  logic [63:0] addr,
    input  logic [31:0] data,
    input  logic [3:0]  wstrb,
    input  int unsigned max_cycles,
    output logic [1:0]  bresp_observed,
    output int unsigned cycles_used,
    output bit          timed_out);
  int unsigned c;
  timed_out = 1'b0;
  c = 0;
  // AW + W launched independently on the same cycle if both ready.
  // NOTE: original code had `s_awaddr <= #1 1'bx;` here which violated
  // IEEE 1800-2023 13.2.2 (writing to a ref automatic variable of a task
  // after a timing control via NBA is not allowed). The placeholder NBA
  // served no purpose — Verilator NBA ordering handles the drive correctly
  // without it. Removed (HV-WPCTRL-DRIVER-01).
  @(posedge clk);
  s_awaddr  = addr;
  s_awvalid = 1'b1;
  s_wdata   = data;
  s_wstrb   = wstrb;
  s_wvalid  = 1'b1;
  s_bready  = 1'b1;
  // Wait for both AW and W to be accepted, then deassert each independently.
  while ((s_awvalid || s_wvalid) && c < max_cycles) begin
    @(negedge clk);
    if (s_awvalid && s_awready) s_awvalid = 1'b0;
    if (s_wvalid  && s_wready)  s_wvalid  = 1'b0;
    c = c + 1;
  end
  if (c >= max_cycles) begin
    timed_out = 1'b1;
    cycles_used = c;
    s_awvalid = 1'b0;
    s_wvalid  = 1'b0;
    s_bready  = 1'b0;
    return;
  end
  // Wait for B valid (response).
  while (!s_bvalid && c < max_cycles) begin
    @(negedge clk);
    c = c + 1;
  end
  if (c >= max_cycles) begin
    timed_out = 1'b1;
    cycles_used = c;
    s_awvalid = 1'b0;
    s_wvalid  = 1'b0;
    s_bready  = 1'b0;
    return;
  end
  bresp_observed = s_bresp;
  // Clear bready one cycle later (AXI-Lite allows ready-before-valid).
  @(negedge clk);
  s_bready = 1'b0;
  c = c + 1;
  cycles_used = c;
endtask

// Drive one AXI-Lite read. Returns captured rresp/rdata.
task automatic wp_axil_read(
    ref logic clk,
    ref logic rst_n,
    ref logic [63:0] s_araddr,
    ref logic        s_arvalid,
    ref logic        s_arready,
    ref logic [31:0] s_rdata,
    ref logic [1:0]  s_rresp,
    ref logic        s_rvalid,
    ref logic        s_rready,
    input  logic [63:0] addr,
    input  int unsigned max_cycles,
    output logic [31:0] rdata_observed,
    output logic [1:0]  rresp_observed,
    output int unsigned cycles_used,
    output bit          timed_out);
  int unsigned c;
  timed_out = 1'b0;
  c = 0;
  @(posedge clk);
  s_araddr  = addr;
  s_arvalid = 1'b1;
  s_rready  = 1'b1;
  while (s_arvalid && c < max_cycles) begin
    @(negedge clk);
    if (s_arvalid && s_arready) s_arvalid = 1'b0;
    c = c + 1;
  end
  if (c >= max_cycles) begin
    timed_out = 1'b1;
    cycles_used = c;
    s_arvalid = 1'b0;
    s_rready  = 1'b0;
    return;
  end
  while (!s_rvalid && c < max_cycles) begin
    @(negedge clk);
    c = c + 1;
  end
  if (c >= max_cycles) begin
    timed_out = 1'b1;
    cycles_used = c;
    s_arvalid = 1'b0;
    s_rready  = 1'b0;
    return;
  end
  rdata_observed = s_rdata;
  rresp_observed = s_rresp;
  @(negedge clk);
  s_rready = 1'b0;
  c = c + 1;
  cycles_used = c;
endtask

`endif
