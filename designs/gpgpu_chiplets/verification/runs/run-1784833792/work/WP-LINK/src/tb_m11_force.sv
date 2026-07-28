// =============================================================================
// WP-LINK / tb_m11_force.sv
// DUT: hipi_endpoint (M11) — RTL-C-0030
//
// Structural first-fault envelope exercise. M11 has NO operational
// fault-injection port (crc9_rx_error=1'b0, arq counters stubbed per the
// PARTIAL contract). To cover the threshold-driven envelope emission path
// (SYS-076 M11->M01 provenance, fail-closed -> first-fault), this TB uses
// hierarchical force on the DUT-internal threshold-hit nets. This is an
// observation of the REAL envelope logic, not a port-cycle proxy: it directly
// exercises the always-block that assembles the 168-bit envelope and the
// hold-until-ack handshake on first_fault_evt_valid_o / _ack_i.
//
// Markers only: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m11_force;

  logic clk_hipi, rst_hipi_n;
  initial clk_hipi = 1'b0;
  always #1.0 clk_hipi = ~clk_hipi;

  // minimal tie-offs
  logic paif_tx_ready = 1'b1;
  logic paif_rx_valid = 1'b0;
  logic [767:0] paif_rx_data = '0;
  logic sideband_rx = 1'b1;
  logic m_axi_mem_aw_ready = 1'b1, m_axi_mem_w_ready = 1'b1;
  logic [34:0] m_axi_mem_b = '0; logic m_axi_mem_b_valid = 1'b0;
  logic m_axi_mem_ar_ready = 1'b1;
  logic [1059:0] m_axi_mem_r = '0; logic m_axi_mem_r_valid = 1'b0;
  logic m_axil_ctrl_aw_ready=1'b1, m_axil_ctrl_w_ready=1'b1;
  logic [1:0] m_axil_ctrl_b=2'b0; logic m_axil_ctrl_b_valid=1'b0;
  logic m_axil_ctrl_ar_ready=1'b1; logic [33:0] m_axil_ctrl_r='0;
  logic m_axil_ctrl_r_valid=1'b0;

  wire [767:0] paif_tx_data; wire paif_tx_valid;
  wire paif_rx_ready; wire sideband_tx;
  wire [125:0] m_axi_mem_aw; wire m_axi_mem_aw_valid;
  wire [1177:0] m_axi_mem_w; wire m_axi_mem_w_valid; wire m_axi_mem_b_ready;
  wire [125:0] m_axi_mem_ar; wire m_axi_mem_ar_valid; wire m_axi_mem_r_ready;
  wire [66:0] m_axil_ctrl_aw; wire m_axil_ctrl_aw_valid;
  wire [35:0] m_axil_ctrl_w; wire m_axil_ctrl_w_valid; wire m_axil_ctrl_b_ready;
  wire [66:0] m_axil_ctrl_ar; wire m_axil_ctrl_ar_valid; wire m_axil_ctrl_r_ready;

  wire [167:0] first_fault_evt_payload_o;
  wire         first_fault_evt_valid_o;
  logic        first_fault_evt_ack_i = 1'b0;
  logic [15:0] event_epoch_i = 16'h0001;
  wire [3:0]   link_state_o;
  wire [63:0]  link_status_snapshot_o;
  wire         fail_closed_paif_field_layout;

  hipi_endpoint #(.DUT_PARTIAL_IMPLEMENTATION(1'b1)) dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid),
    .paif_tx_ready(paif_tx_ready),
    .paif_rx_data(paif_rx_data), .paif_rx_valid(paif_rx_valid),
    .paif_rx_ready(paif_rx_ready),
    .sideband_tx(sideband_tx), .sideband_rx(sideband_rx),
    .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid),
    .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
    .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid),
    .m_axi_mem_w_ready(m_axi_mem_w_ready),
    .m_axi_mem_b(m_axi_mem_b), .m_axi_mem_b_valid(m_axi_mem_b_valid),
    .m_axi_mem_b_ready(m_axi_mem_b_ready),
    .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid),
    .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
    .m_axi_mem_r(m_axi_mem_r), .m_axi_mem_r_valid(m_axi_mem_r_valid),
    .m_axi_mem_r_ready(m_axi_mem_r_ready),
    .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid),
    .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
    .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid),
    .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
    .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid),
    .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
    .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid),
    .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
    .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid),
    .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o(first_fault_evt_valid_o),
    .first_fault_evt_ack_i(first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .link_state_o(link_state_o),
    .link_status_snapshot_o(link_status_snapshot_o),
    .fail_closed_paif_field_layout(fail_closed_paif_field_layout)
  );

  integer errors=0, warns=0, checks=0;
  localparam string TEST_ID = "WPLINK-M11-FF-ENVELOPE";

  task automatic chk(input string name, input logic cond);
    begin
      checks = checks + 1;
      if (cond) $display("BB_CHECK name=%s status=PASS count=%0d", name, checks);
      else begin errors = errors + 1;
        $display("BB_CHECK name=%s status=FAIL count=%0d", name, checks); end
    end
  endtask

  // FSM codes
  localparam logic [3:0] ST_READY=4'd6, ST_RETRAIN=4'd7, ST_FATAL=4'd8;

  // ---- Envelope field layout (mirror of DUT) -------------------------------
  function automatic logic [7:0] env_code(input logic [167:0] e); env_code = e[119:112]; endfunction
  function automatic logic [7:0] env_reqid(input logic [167:0] e); env_reqid = e[111:104]; endfunction
  function automatic logic [15:0] env_epoch(input logic [167:0] e); env_epoch = e[167:152]; endfunction
  function automatic logic [15:0] env_synd_hi(input logic [167:0] e); env_synd_hi = e[39:24]; endfunction
  function automatic logic [3:0]  env_synd_state(input logic [167:0] e); env_synd_state = e[23:20]; endfunction

  // PROVENANCE: valid envelope must always carry reqid 0xFB + echoed epoch.
  a_ff_provenance : assert property (@(posedge clk_hipi) disable iff (!rst_hipi_n)
                   first_fault_evt_valid_o |->
                   first_fault_evt_payload_o[111:104] == 8'hFB &&
                   first_fault_evt_payload_o[167:152] == event_epoch_i)
  else begin $display("BB_CHECK name=SVA_FF_PROVENANCE_FORCE status=FAIL"); errors=errors+1; end

  // Hold-until-ack (observed): once valid asserted, it remains asserted until
  // an ack cycle is observed. Form: valid rose -> stays valid until ack seen.
  // Implemented as: if valid is high in cycle N and ack is low in cycle N,
  // then valid is high in cycle N+1 OR ack was high in cycle N+1.
  a_ff_hold_until_ack : assert property (@(posedge clk_hipi) disable iff (!rst_hipi_n)
             first_fault_evt_valid_o && !first_fault_evt_ack_i |=>
             first_fault_evt_valid_o || first_fault_evt_ack_i)
  else begin $display("BB_CHECK name=SVA_FF_HOLD_UNTIL_ACK status=FAIL"); errors=errors+1; end

  initial begin
    rst_hipi_n = 1'b0;
    repeat (4) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;
    repeat (5) @(posedge clk_hipi);

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=VER-8fee41319e6f15591622", TEST_ID);

    // --- Force crc_err_thresh_hit to exercise 0x11 envelope path -----------
    // The DUT internal net is crc_err_count_q-driven; force the threshold-hit
    // expression result by driving the count register directly.
    // Note: force is released before $finish so we never leave the DUT in a
    // forced state for downstream tools.
    force dut.crc_err_count_q = 14'd8192;   // == CRC_ERR_THRESHOLD -> thresh hit
    @(posedge clk_hipi); #0.1;
    // envelope should latch within 1 cycle
    repeat (3) @(posedge clk_hipi);
    chk("FF_CRC_THRESH_FIRED",   first_fault_evt_valid_o === 1'b1);
    chk("FF_CRC_CODE_IS_0x11",   env_code(first_fault_evt_payload_o) === 8'h11);
    chk("FF_REQID_IS_HIPILINK",  env_reqid(first_fault_evt_payload_o) === 8'hFB);
    chk("FF_EPOCH_ECHOED",       env_epoch(first_fault_evt_payload_o) === event_epoch_i);
    chk("FF_SYNDROME_HAS_STATE", env_synd_state(first_fault_evt_payload_o) === link_state_o);

    // --- Ack the envelope; verify hold-until-ack clears it -----------------
    first_fault_evt_ack_i = 1'b1;
    @(posedge clk_hipi); #0.1;
    first_fault_evt_ack_i = 1'b0;
    repeat (2) @(posedge clk_hipi);
    // After ack, crc_err_count_q is still forced high -> should re-fire (new event)
    chk("FF_RE_FIRES_AFTER_ACK", first_fault_evt_valid_o === 1'b1);

    // --- Retrain threshold path -> 0x21 code -------------------------------
    // Must clear crc_err_count_q first: the DUT ff_trigger checks crc_err_thresh_hit
    // FIRST, so a stale crc count would mask the retrain code. Drive FSM into
    // RETRAIN/RESET clear by forcing retrain_count_q high while crc count is 0.
    // Hold ack to drain the pending crc envelope, then drop crc force to 0.
    first_fault_evt_ack_i = 1'b1;
    force dut.crc_err_count_q = 14'd0;       // clear crc thresh
    @(posedge clk_hipi); #0.1;
    first_fault_evt_ack_i = 1'b0;
    repeat (2) @(posedge clk_hipi);
    chk("FF_IDLE_AFTER_CRC_CLEAR", first_fault_evt_valid_o === 1'b0);

    // Now force retrain_count_q to its threshold (32) -> retrain_thresh_hit
    force dut.retrain_count_q = 6'd32;       // == RETRAIN_THRESHOLD -> thresh hit
    repeat (3) @(posedge clk_hipi);
    chk("FF_RETRAIN_FIRED",      first_fault_evt_valid_o === 1'b1);
    chk("FF_RETRAIN_CODE_0x21",  env_code(first_fault_evt_payload_o) === 8'h21);
    chk("FF_RETRAIN_REQID",      env_reqid(first_fault_evt_payload_o) === 8'hFB);
    // ack + release
    first_fault_evt_ack_i = 1'b1;
    @(posedge clk_hipi); #0.1;
    release dut.retrain_count_q;
    release dut.crc_err_count_q;
    first_fault_evt_ack_i = 1'b0;
    repeat (3) @(posedge clk_hipi);

    // --- Fail-closed still holds throughout -------------------------------
    chk("FAIL_CLOSED_STILL_ASSERTED", fail_closed_paif_field_layout === 1'b1);
    chk("FSM_STILL_NEVER_READY",      link_state_o != ST_READY);

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             (errors==0) ? "PASS" : "FAIL", errors, warns, $time);
    if (errors != 0) $finish(1);
    $finish(0);
  end

  initial begin
    #20000;
    $display("BB_CHECK name=WATCHDOG status=FAIL count=0");
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0d", $time);
    $finish(2);
  end

endmodule
`default_nettype wire
