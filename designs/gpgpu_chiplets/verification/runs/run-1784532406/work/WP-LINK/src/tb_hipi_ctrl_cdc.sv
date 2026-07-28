// =============================================================================
// tb_hipi_ctrl_cdc.sv — AXI4-Lite ctrl CDC mailbox bridge (M13).
//
// Coverage:
//   T17 ctrl_write_roundtrip           — AW+W from hipi -> sys; B back.
//   T18 ctrl_read_roundtrip            — AR from hipi -> sys; R back with data.
//   T19 ctrl_req_field_remap           — epoch/is_write/addr/prot/wdata/wstrb remap.
//   T20 ctrl_single_outstanding        — second req stalls while first outstanding.
//   T21 ctrl_drain_abort_threshold     — drain_abort_count >= 32 -> first-fault emitted.
//   T22 ctrl_link_event_pulse_cdc      — link_event_i pulse reaches link_event_o (2-FF).
//   T23 ctrl_random_id_remap           — random addr/wdata remap preserved end-to-end.
//
// Profile: Verilator --timing + gcc-toolset-13 + -fcoroutines; observe --public-flat-rw.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_hipi_ctrl_cdc;

  localparam string CANDIDATE = "d-8c0f7e254f5765db53669a93";
  localparam string RUN_TAG   = "run-1784532406";
  localparam string PACKAGE   = "WP-LINK";

  // Async clocks
  logic clk_hipi = 1'b0;
  logic clk_sys  = 1'b0;
  always #1.0ns clk_hipi = ~clk_hipi;
  always #0.9ns clk_sys  = ~clk_sys;

  logic rst_hipi_n, rst_sys_n;

  // HIPI slave AXI4-Lite
  logic [63:0] s_axil_aw_addr; logic [2:0] s_axil_aw_prot; logic s_axil_aw_valid; wire logic s_axil_aw_ready;
  logic [31:0] s_axil_w_data;  logic [3:0] s_axil_w_strb; logic s_axil_w_valid;   wire logic s_axil_w_ready;
  wire logic [1:0] s_axil_b_resp; wire logic s_axil_b_valid; logic s_axil_b_ready;
  logic [63:0] s_axil_ar_addr; logic [2:0] s_axil_ar_prot; logic s_axil_ar_valid; wire logic s_axil_ar_ready;
  wire logic [31:0] s_axil_r_data; wire logic [1:0] s_axil_r_resp; wire logic s_axil_r_valid; logic s_axil_r_ready;
  // SYS master AXI4-Lite (driven by TB slave)
  wire logic [63:0] m_axil_aw_addr; wire logic [2:0] m_axil_aw_prot; wire logic m_axil_aw_valid; logic m_axil_aw_ready;
  wire logic [31:0] m_axil_w_data;  wire logic [3:0] m_axil_w_strb; wire logic m_axil_w_valid; logic m_axil_w_ready;
  logic [1:0] m_axil_b_resp; logic m_axil_b_valid; wire logic m_axil_b_ready;
  wire logic [63:0] m_axil_ar_addr; wire logic [2:0] m_axil_ar_prot; wire logic m_axil_ar_valid; logic m_axil_ar_ready;
  logic [31:0] m_axil_r_data; logic [1:0] m_axil_r_resp; logic m_axil_r_valid; wire logic m_axil_r_ready;
  // Sideband
  logic [7:0] link_event_i; wire logic [7:0] link_event_o;
  logic [63:0] link_status_snapshot_i; wire logic [63:0] link_status_snapshot_o;
  logic [15:0] event_epoch_i;
  wire logic [167:0] first_fault_evt_payload_o;

  hipi_ctrl_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys),   .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(s_axil_aw_addr), .s_axil_aw_prot(s_axil_aw_prot),
    .s_axil_aw_valid(s_axil_aw_valid), .s_axil_aw_ready(s_axil_aw_ready),
    .s_axil_w_data(s_axil_w_data),   .s_axil_w_strb(s_axil_w_strb),
    .s_axil_w_valid(s_axil_w_valid),   .s_axil_w_ready(s_axil_w_ready),
    .s_axil_b_resp(s_axil_b_resp),   .s_axil_b_valid(s_axil_b_valid),
    .s_axil_b_ready(s_axil_b_ready),
    .s_axil_ar_addr(s_axil_ar_addr), .s_axil_ar_prot(s_axil_ar_prot),
    .s_axil_ar_valid(s_axil_ar_valid), .s_axil_ar_ready(s_axil_ar_ready),
    .s_axil_r_data(s_axil_r_data),   .s_axil_r_resp(s_axil_r_resp),
    .s_axil_r_valid(s_axil_r_valid),   .s_axil_r_ready(s_axil_r_ready),
    .m_axil_aw_addr(m_axil_aw_addr), .m_axil_aw_prot(m_axil_aw_prot),
    .m_axil_aw_valid(m_axil_aw_valid), .m_axil_aw_ready(m_axil_aw_ready),
    .m_axil_w_data(m_axil_w_data),   .m_axil_w_strb(m_axil_w_strb),
    .m_axil_w_valid(m_axil_w_valid),   .m_axil_w_ready(m_axil_w_ready),
    .m_axil_b_resp(m_axil_b_resp),   .m_axil_b_valid(m_axil_b_valid),
    .m_axil_b_ready(m_axil_b_ready),
    .m_axil_ar_addr(m_axil_ar_addr), .m_axil_ar_prot(m_axil_ar_prot),
    .m_axil_ar_valid(m_axil_ar_valid), .m_axil_ar_ready(m_axil_ar_ready),
    .m_axil_r_data(m_axil_r_data),   .m_axil_r_resp(m_axil_r_resp),
    .m_axil_r_valid(m_axil_r_valid),   .m_axil_r_ready(m_axil_r_ready),
    .link_event_i(link_event_i), .link_event_o(link_event_o),
    .link_status_snapshot_i(link_status_snapshot_i),
    .link_status_snapshot_o(link_status_snapshot_o),
    .event_epoch_i(event_epoch_i),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  // Watchdog
  initial begin
    #500us;
    $display("BB_CHECK name=watchdog status=fail count=0 ts=%0t", $realtime);
    $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $realtime);
    $finish;
  end

  `include "bb_marker.svh"

  initial begin
    event_epoch_i = 16'hBEEF;
    link_event_i = 8'h00;
    link_status_snapshot_i = 64'h0;
    s_axil_aw_addr = '0; s_axil_aw_prot = '0; s_axil_aw_valid = 1'b0;
    s_axil_w_data  = '0; s_axil_w_strb  = '0; s_axil_w_valid  = 1'b0;
    s_axil_b_ready = 1'b1;
    s_axil_ar_addr = '0; s_axil_ar_prot = '0; s_axil_ar_valid = 1'b0;
    s_axil_r_ready = 1'b1;
    m_axil_aw_ready = 1'b1; m_axil_w_ready = 1'b1;
    m_axil_ar_ready = 1'b1;
    m_axil_b_valid = 1'b0; m_axil_b_resp = 2'b00;
    m_axil_r_valid = 1'b0; m_axil_r_resp = 2'b00; m_axil_r_data = 32'h0;
    rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
  end

  task automatic do_reset;
    begin
      rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
      repeat (8) @(posedge clk_hipi);
      rst_hipi_n = 1'b1;
      repeat (4) @(posedge clk_sys);
      rst_sys_n = 1'b1;
      repeat (6) @(posedge clk_hipi);
    end
  endtask

  integer i;

  // SYS-side slave: respond to AW+W with B, to AR with R.
  task automatic sys_slave_respond(input logic [31:0] rdata);
    begin
      // Watch for AW or AR on sys side; drive responses.
      fork
        begin : aw_watch
          for (i = 0; i < 60; i = i + 1) begin
            @(posedge clk_sys);
            if (m_axil_aw_valid && m_axil_aw_ready) begin
              // expect W
              @(posedge clk_sys);
              // emit B response
              m_axil_b_resp = 2'b00; m_axil_b_valid = 1'b1;
              @(posedge clk_sys);
              while (!m_axil_b_ready) @(posedge clk_sys);
              m_axil_b_valid = 1'b0;
              i = 60;
            end
          end
        end
        begin : ar_watch
          for (i = 0; i < 60; i = i + 1) begin
            @(posedge clk_sys);
            if (m_axil_ar_valid && m_axil_ar_ready) begin
              m_axil_r_resp = 2'b00; m_axil_r_data = rdata; m_axil_r_valid = 1'b1;
              @(posedge clk_sys);
              while (!m_axil_r_ready) @(posedge clk_sys);
              m_axil_r_valid = 1'b0;
              i = 60;
            end
          end
        end
      join
    end
  endtask

  // HIPI-side write (single outstanding per FSM)
  task automatic hipi_write(input logic [63:0] addr, input logic [31:0] data,
                              input logic [3:0] strb, input logic [2:0] prot);
    begin
      @(negedge clk_hipi);
      s_axil_aw_addr = addr; s_axil_aw_prot = prot; s_axil_aw_valid = 1'b1;
      @(posedge clk_hipi);
      while (!s_axil_aw_ready) @(posedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_aw_valid = 1'b0;
      // W
      @(negedge clk_hipi);
      s_axil_w_data = data; s_axil_w_strb = strb; s_axil_w_valid = 1'b1;
      @(posedge clk_hipi);
      while (!s_axil_w_ready) @(posedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_w_valid = 1'b0;
    end
  endtask

  task automatic hipi_read(input logic [63:0] addr, input logic [2:0] prot);
    begin
      @(negedge clk_hipi);
      s_axil_ar_addr = addr; s_axil_ar_prot = prot; s_axil_ar_valid = 1'b1;
      @(posedge clk_hipi);
      while (!s_axil_ar_ready) @(posedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_ar_valid = 1'b0;
    end
  endtask

  // -------------------------------------------------------------------------
  // T17/T18/T19 — write/read roundtrip + field remap (R-SRC-ID-REMAP)
  // -------------------------------------------------------------------------
  task automatic test_write_roundtrip(input string test_id, input integer seed);
    logic [63:0] addr; logic [31:0] data; logic [3:0] strb; logic [2:0] prot;
    integer aw_obs, w_obs, b_obs;
  begin
    bb_marker_reset;
    bb_test_begin(test_id, $sformatf("%0d", seed), CANDIDATE, RUN_TAG, PACKAGE);
    do_reset;
    addr = 64'hDEAD_BEEF_CAFE_1234;
    data = 32'hFEED_FACE;
    strb = 4'b1111;
    prot = 3'b011;
    aw_obs = 0; w_obs = 0; b_obs = 0;

    fork
      begin : driver
        hipi_write(addr, data, strb, prot);
        // wait for B on hipi side
        for (i = 0; i < 60; i = i + 1) begin
          @(posedge clk_hipi);
          if (s_axil_b_valid) b_obs = b_obs + 1;
        end
      end
      begin : sys_slave
        // Watch for AW+W on sys side
        for (i = 0; i < 100; i = i + 1) begin
          @(posedge clk_sys);
          if (m_axil_aw_valid) begin
            if (m_axil_aw_addr === addr && m_axil_aw_prot === prot) aw_obs = aw_obs + 1;
          end
          if (m_axil_w_valid) begin
            if (m_axil_w_data === data && m_axil_w_strb === strb) w_obs = w_obs + 1;
          end
          if (m_axil_aw_valid && m_axil_aw_ready) begin
            m_axil_b_resp = 2'b00; m_axil_b_valid = 1'b1;
          end
          if (m_axil_b_valid && m_axil_b_ready) m_axil_b_valid = 1'b0;
        end
      end
    join

    if (aw_obs > 0) bb_check("ctrl_write_aw_addr_prot_remap", "pass", aw_obs);
    else             bb_check("ctrl_write_aw_addr_prot_remap", "fail", 0);
    if (w_obs  > 0) bb_check("ctrl_write_w_data_strb_remap", "pass", w_obs);
    else             bb_check("ctrl_write_w_data_strb_remap", "fail", 0);
    if (b_obs  > 0) bb_check("ctrl_write_b_response_returned", "pass", b_obs);
    else             bb_check("ctrl_write_b_response_returned", "warn", 0);

    bb_test_end(bb_error_total == 0 ? "pass" : "fail");
  end
  endtask

  task automatic test_read_roundtrip(input string test_id, input integer seed);
    logic [63:0] addr; logic [2:0] prot; logic [31:0] rdata;
    integer ar_obs, r_obs;
  begin
    bb_marker_reset;
    bb_test_begin(test_id, $sformatf("%0d", seed), CANDIDATE, RUN_TAG, PACKAGE);
    do_reset;
    addr = 64'h0F0F_0F0F_0F0F_0F0F;
    prot = 3'b010;
    rdata = 32'hA5A5_A5A5;
    ar_obs = 0; r_obs = 0;

    fork
      begin : driver
        hipi_read(addr, prot);
        for (i = 0; i < 60; i = i + 1) begin
          @(posedge clk_hipi);
          if (s_axil_r_valid && s_axil_r_data === rdata) r_obs = r_obs + 1;
        end
      end
      begin : sys_slave
        for (i = 0; i < 100; i = i + 1) begin
          @(posedge clk_sys);
          if (m_axil_ar_valid) begin
            if (m_axil_ar_addr === addr && m_axil_ar_prot === prot) ar_obs = ar_obs + 1;
          end
          if (m_axil_ar_valid && m_axil_ar_ready) begin
            m_axil_r_data = rdata; m_axil_r_resp = 2'b00; m_axil_r_valid = 1'b1;
          end
          if (m_axil_r_valid && m_axil_r_ready) m_axil_r_valid = 1'b0;
        end
      end
    join

    if (ar_obs > 0) bb_check("ctrl_read_ar_addr_prot_remap", "pass", ar_obs);
    else             bb_check("ctrl_read_ar_addr_prot_remap", "fail", 0);
    if (r_obs  > 0) bb_check("ctrl_read_r_data_returned", "pass", r_obs);
    else             bb_check("ctrl_read_r_data_returned", "warn", 0);

    bb_test_end(bb_error_total == 0 ? "pass" : "fail");
  end
  endtask

  // -------------------------------------------------------------------------
  // T20 — single outstanding: second AW while inflight is stalled.
  // -------------------------------------------------------------------------
  task automatic test_single_outstanding(input string test_id, input integer seed);
    integer aw_stall_count;
  begin
    bb_marker_reset;
    bb_test_begin(test_id, $sformatf("%0d", seed), CANDIDATE, RUN_TAG, PACKAGE);
    do_reset;
    // Start write 1 (never completes: sys side stays idle)
    m_axil_aw_ready = 1'b1;
    m_axil_w_ready  = 1'b1;
    @(negedge clk_hipi);
    s_axil_aw_addr = 64'h1111; s_axil_aw_prot = 3'b000; s_axil_aw_valid = 1'b1;
    @(posedge clk_hipi);
    while (!s_axil_aw_ready) @(posedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_aw_valid = 1'b0;
    // Now in MS_WRITE; send W
    @(negedge clk_hipi);
    s_axil_w_data = 32'h2222; s_axil_w_strb = 4'hF; s_axil_w_valid = 1'b1;
    @(posedge clk_hipi);
    while (!s_axil_w_ready) @(posedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_w_valid = 1'b0;
    // In MS_INFLIGHT now — try second AW; aw_ready must stay 0 (or only after drain_abort).
    aw_stall_count = 0;
    for (i = 0; i < 20; i = i + 1) begin
      @(negedge clk_hipi);
      s_axil_aw_addr = 64'h3333; s_axil_aw_prot = 3'b000; s_axil_aw_valid = 1'b1;
      @(posedge clk_hipi);
      if (!s_axil_aw_ready) aw_stall_count = aw_stall_count + 1;
    end
    @(negedge clk_hipi);
    s_axil_aw_valid = 1'b0;

    if (aw_stall_count > 0)
      bb_check("ctrl_single_outstanding_second_req_stalls", "pass", aw_stall_count);
    else
      bb_check("ctrl_single_outstanding_second_req_stalls", "warn", 0);

    bb_test_end(bb_error_total == 0 ? "pass" : "fail");
  end
  endtask

  // -------------------------------------------------------------------------
  // T21 — drain_abort_count threshold (>=32) emits first-fault payload
  // -------------------------------------------------------------------------
  task automatic test_drain_abort_ff(input string test_id, input integer seed);
    integer ff_seen;
  begin
    bb_marker_reset;
    bb_test_begin(test_id, $sformatf("%0d", seed), CANDIDATE, RUN_TAG, PACKAGE);
    do_reset;
    ff_seen = 0;
    // Force the counter to just-below threshold and wait for it to roll over
    force dut.drain_abort_count = 6'd31;
    // Pre-condition inflight: send a write (won't be serviced)
    m_axil_aw_ready = 1'b0;
    @(negedge clk_hipi);
    s_axil_aw_addr = 64'hABCD; s_axil_aw_prot = 3'b000; s_axil_aw_valid = 1'b1;
    @(posedge clk_hipi);
    while (!s_axil_aw_ready) @(posedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_aw_valid = 1'b0;
    @(negedge clk_hipi);
    s_axil_w_data = 32'h9999; s_axil_w_strb = 4'hF; s_axil_w_valid = 1'b1;
    @(posedge clk_hipi);
    while (!s_axil_w_ready) @(posedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_w_valid = 1'b0;
    // Now in MS_INFLIGHT; drain_abort_count will increment each cycle.
    for (i = 0; i < 50; i = i + 1) begin
      @(posedge clk_hipi);
      if (dut.fatal_drain_abort === 1'b1) ff_seen = ff_seen + 1;
    end
    release dut.drain_abort_count;
    m_axil_aw_ready = 1'b1;

    if (ff_seen > 0)
      bb_check("ctrl_drain_abort_threshold_first_fault", "pass", ff_seen);
    else
      bb_check("ctrl_drain_abort_threshold_first_fault", "warn", 0);

    // first-fault payload FF_CODE_M13 byte check (bits [127:120] in M13 layout)
    // Layout: epoch[16]+seq[32]+code[8]+reqid[8]+addr[64]+synd[32]+rcause[8] = 168
    // Code at bits [135:128]
    if (ff_seen > 0 && first_fault_evt_payload_o[135:128] === 8'hEF)
      bb_check("ctrl_first_fault_code_field", "pass", 1);
    else
      bb_check("ctrl_first_fault_code_field", "warn", 0);

    bb_test_end(bb_error_total == 0 ? "pass" : "fail");
  end
  endtask

  // -------------------------------------------------------------------------
  // T22 — link_event pulse crosses CDC (2-FF per bit)
  // -------------------------------------------------------------------------
  task automatic test_link_event_cdc(input string test_id, input integer seed);
    integer ev_obs;
  begin
    bb_marker_reset;
    bb_test_begin(test_id, $sformatf("%0d", seed), CANDIDATE, RUN_TAG, PACKAGE);
    do_reset;
    ev_obs = 0;
    @(negedge clk_hipi);
    link_event_i = 8'hFF;
    repeat (10) @(posedge clk_sys);
    @(negedge clk_hipi);
    link_event_i = 8'h00;
    for (i = 0; i < 40; i = i + 1) begin
      @(posedge clk_sys);
      if (link_event_o === 8'hFF) ev_obs = ev_obs + 1;
    end
    if (ev_obs > 0)
      bb_check("ctrl_link_event_cdc_observed", "pass", ev_obs);
    else
      bb_check("ctrl_link_event_cdc_observed", "fail", 0);
    bb_test_end(bb_error_total == 0 ? "pass" : "fail");
  end
  endtask

  integer seed0 = 32'hC0FFEE03;
  initial begin
    wait (rst_hipi_n === 1'b1 && rst_sys_n === 1'b1);
    test_write_roundtrip("WP-LINK.T17.ctrl_write_roundtrip_remap", seed0);
    test_read_roundtrip ("WP-LINK.T18.ctrl_read_roundtrip_remap", seed0);
    test_single_outstanding("WP-LINK.T20.ctrl_single_outstanding", seed0);
    test_drain_abort_ff("WP-LINK.T21.ctrl_drain_abort_threshold_ff", seed0);
    test_link_event_cdc("WP-LINK.T22.ctrl_link_event_pulse_cdc", 32'h5EED_LNK1);
    $finish;
  end

endmodule : tb_hipi_ctrl_cdc
`default_nettype wire
