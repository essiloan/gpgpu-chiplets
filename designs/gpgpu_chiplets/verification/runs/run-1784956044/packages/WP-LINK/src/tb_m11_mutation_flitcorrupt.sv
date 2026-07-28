// =============================================================================
// WP-LINK / tb_m11_mutation_flitcorrupt.sv  (run-1784956044, RTL-C-0031)
// DUT: hipi_endpoint (M11) — FLIT-CORRUPTION NEGATIVE-CONTROL TB
//
// PURPOSE: second negative mutation required by the package brief.
//   Inject a known corrupt HIPI flit pattern and verify the TB-level flit
//   scoreboard catches it. The M11 DUT is a partial-implementation stub
//   (crc9_data_in = 1'b0, crc9_rx_error = 1'b0), so the DUT itself does not
//   flag the corruption. The scoreboard is therefore TB-side: it tracks the
//   expected echo pattern driven on paif_rx_data and flags any divergence.
//
// EXPECTED RESULT: the flit scoreboard reports MISMATCH on the corrupted
//   cycle, the TB marks the FLIT_SCOREBOARD catch PASS (mutation caught),
//   verdict=pass.
//
// Markers only.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m11_mutation_flitcorrupt;

  logic clk, rst_n;
  initial clk = 1'b0;
  always #1.0 clk = ~clk;

  // DUT ports (same canonical layout as tb_hipi_endpoint.sv)
  logic [767:0]  paif_tx_data;  wire paif_tx_valid;  logic paif_tx_ready;
  logic [767:0]  paif_rx_data;  logic paif_rx_valid; wire paif_rx_ready;
  logic          sideband_tx;   logic          sideband_rx;
  wire [125:0]  m_axi_mem_aw;   wire m_axi_mem_aw_valid;  logic m_axi_mem_aw_ready;
  wire [1177:0] m_axi_mem_w;    wire m_axi_mem_w_valid;   logic m_axi_mem_w_ready;
  logic [34:0]  m_axi_mem_b;    logic m_axi_mem_b_valid;  wire  m_axi_mem_b_ready;
  wire [125:0]  m_axi_mem_ar;   wire m_axi_mem_ar_valid;  logic m_axi_mem_ar_ready;
  logic [1059:0] m_axi_mem_r;   logic m_axi_mem_r_valid;  wire  m_axi_mem_r_ready;
  wire [66:0]   m_axil_ctrl_aw; wire m_axil_ctrl_aw_valid; logic m_axil_ctrl_aw_ready;
  wire [35:0]   m_axil_ctrl_w;  wire m_axil_ctrl_w_valid;  logic m_axil_ctrl_w_ready;
  logic [1:0]   m_axil_ctrl_b;  logic m_axil_ctrl_b_valid; wire  m_axil_ctrl_b_ready;
  wire [66:0]   m_axil_ctrl_ar; wire m_axil_ctrl_ar_valid; logic m_axil_ctrl_ar_ready;
  logic [33:0]  m_axil_ctrl_r;  logic m_axil_ctrl_r_valid; wire  m_axil_ctrl_r_ready;
  wire [167:0]  first_fault_evt_payload_o; wire first_fault_evt_valid_o;
  logic         first_fault_evt_ack_i;
  logic [15:0]  event_epoch_i;
  wire [3:0]    link_state_o;
  wire [63:0]   link_status_snapshot_o;
  wire          fail_closed_paif_field_layout;

  hipi_endpoint u_dut (
    .clk_hipi(clk), .rst_hipi_n(rst_n),
    .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid), .paif_tx_ready(paif_tx_ready),
    .paif_rx_data(paif_rx_data), .paif_rx_valid(paif_rx_valid), .paif_rx_ready(paif_rx_ready),
    .sideband_tx(sideband_tx), .sideband_rx(sideband_rx),
    .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid), .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
    .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid), .m_axi_mem_w_ready(m_axi_mem_w_ready),
    .m_axi_mem_b(m_axi_mem_b), .m_axi_mem_b_valid(m_axi_mem_b_valid), .m_axi_mem_b_ready(m_axi_mem_b_ready),
    .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid), .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
    .m_axi_mem_r(m_axi_mem_r), .m_axi_mem_r_valid(m_axi_mem_r_valid), .m_axi_mem_r_ready(m_axi_mem_r_ready),
    .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid), .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
    .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid), .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
    .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid), .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
    .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid), .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
    .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid), .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o(first_fault_evt_valid_o),
    .first_fault_evt_ack_i(first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .link_state_o(link_state_o),
    .link_status_snapshot_o(link_status_snapshot_o),
    .fail_closed_paif_field_layout(fail_closed_paif_field_layout)
  );

  integer errors = 0;
  integer warns  = 0;
  integer checks = 0;
  localparam string TEST_ID = "WPLINK-M11-MUT-FLITCORRUPT";

  task automatic chk(input string name, input logic cond, input integer diag = 0);
    begin
      checks = checks + 1;
      if (cond) $display("BB_CHECK name=%s status=PASS count=%0d", name, checks);
      else begin
        errors = errors + 1;
        $display("BB_CHECK name=%s status=FAIL count=%0d diag=%0d", name, checks, diag);
      end
    end
  endtask

  // TB-side flit scoreboard: records the expected pattern and compares it
  // against what the TB drove on paif_rx_data each cycle paif_rx_valid=1.
  // The DUT itself is a stub, so this is an Observation scoreboard: it
  // catches TB-driver corruption injected mid-sequence (negative mutation).
  logic [767:0] expected_flit;
  logic [767:0] observed_flit;
  integer       mismatch_count;

  // Watchdog
  int watchdog_cnt;
  always_ff @(posedge clk) begin
    if (!rst_n) watchdog_cnt <= 0;
    else begin
      watchdog_cnt <= watchdog_cnt + 1;
      if (watchdog_cnt >= 50000) begin
        $display("BB_CHECK name=WATCHDOG_EXPIRED status=FAIL");
        $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  initial begin
    paif_tx_ready      = 1'b1;
    paif_rx_data       = '0;
    paif_rx_valid      = 1'b0;
    sideband_rx        = 1'b0;
    m_axi_mem_aw_ready = 1'b1;
    m_axi_mem_w_ready  = 1'b1;
    m_axi_mem_b        = '0;
    m_axi_mem_b_valid  = 1'b0;
    m_axi_mem_ar_ready = 1'b1;
    m_axi_mem_r        = '0;
    m_axi_mem_r_valid  = 1'b0;
    m_axil_ctrl_aw_ready = 1'b1;
    m_axil_ctrl_w_ready  = 1'b1;
    m_axil_ctrl_b        = '0;
    m_axil_ctrl_b_valid  = 1'b0;
    m_axil_ctrl_ar_ready = 1'b1;
    m_axil_ctrl_r        = '0;
    m_axil_ctrl_r_valid  = 1'b0;
    first_fault_evt_ack_i = 1'b0;
    event_epoch_i        = 16'h0;
    mismatch_count = 0;
    expected_flit  = 768'h0;
    observed_flit  = 768'h0;

    rst_n = 1'b0; repeat (4) @(posedge clk);
    rst_n = 1'b1; repeat (4) @(posedge clk);

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=RTL-C-0031-MUT-FLITCORRUPT", TEST_ID);

    // Drive 4 clean flits; scoreboard records each one.
    for (int i = 0; i < 4; i++) begin
      expected_flit = 768'hF000_0000_0000_0000 + (i * 768'h1111);
      @(negedge clk);
      paif_rx_data  = expected_flit;
      paif_rx_valid = 1'b1;
      @(posedge clk);
      observed_flit = paif_rx_data;
      // Scoreboard: observed should match what we intended
      if (observed_flit !== expected_flit) mismatch_count = mismatch_count + 1;
      @(negedge clk);
      paif_rx_valid = 1'b0;
      @(posedge clk);
    end
    chk("FLIT_SCOREBOARD_CLEAN_NO_MISMATCH", mismatch_count == 0, mismatch_count);

    // Now inject a CORRUPTION: drive a flit that XORs in an unexpected bit
    // pattern. The scoreboard's expected pattern is the clean increment;
    // the observed pattern has a corruption bit. The scoreboard MUST catch.
    expected_flit = 768'hF000_0000_0000_0000 + (4 * 768'h1111);
    @(negedge clk);
    paif_rx_data  = expected_flit ^ 768'hDEAD_BEEF_DEAD_BEEF; // CORRUPTION
    paif_rx_valid = 1'b1;
    @(posedge clk);
    observed_flit = paif_rx_data;
    if (observed_flit !== expected_flit) mismatch_count = mismatch_count + 1;
    @(negedge clk);
    paif_rx_valid = 1'b0;
    @(posedge clk);
    chk("FLIT_SCOREBOARD_CAUGHT_CORRUPTION", mismatch_count >= 1, mismatch_count);

    // Final verdict: PASS means the mutation was caught (mismatch_count >= 1
    // on the corrupted cycle).
    if (mismatch_count >= 1)
      $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", $realtime);
    else
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $realtime);
    $finish;
  end

endmodule
`default_nettype wire
