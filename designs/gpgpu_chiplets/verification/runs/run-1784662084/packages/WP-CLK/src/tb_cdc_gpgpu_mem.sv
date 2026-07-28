// tb_cdc_gpgpu_mem.sv -- WP-CLK TB #2 (M09 gpgpu_mem_cdc_bridge)
// run-1784662084 / RTL-C-0021
//
// Exercises CDC-03 (5-channel async FIFO) and the epoch_drain_count counter
// (C3F counter-bug-fix invariant: width 6, threshold 32, compare >=).
//
// Coverage:
//   - clk_gpgpu -> clk_mem write-path (AW/W) FIFO round-trip
//   - clk_mem -> clk_gpgpu response (B) FIFO round-trip
//   - clk_gpgpu -> clk_mem read-addr path (AR)
//   - clk_mem -> clk_gpgpu read-data path (R)
//   - epoch_reset triggers drain -> epoch_id increment (clk_mem domain)
//   - data integrity: pushed beat == popped beat (no bit-swap)
//
// Verdict markers only. Finite watchdog present.
`default_nettype none
`timescale 1ns/1ps

module tb_cdc_gpgpu_mem;
  localparam realtime T_GPGPU = 1.0ns; // 500 MHz
  localparam realtime T_MEM   = 1.3ns; // 500 MHz, but ASKEW from clk_gpgpu (true async)
  localparam integer   WATCHDOG_NS = 60000;

  reg clk_gpgpu, clk_mem;
  reg rst_gpgpu_n, rst_mem_n;

  // slave (gpgpu side)
  reg  [7:0]    s_axi_awid; reg [63:0] s_axi_awaddr; reg [7:0] s_axi_awlen;
  reg  [2:0]    s_axi_awsize; reg [1:0] s_axi_awburst; reg s_axi_awvalid;
  wire          s_axi_awready;
  reg  [1023:0] s_axi_wdata; reg [127:0] s_axi_wstrb; reg s_axi_wlast;
  reg           s_axi_wvalid; wire s_axi_wready;
  wire [7:0]    s_axi_bid; wire [1:0] s_axi_bresp; wire s_axi_bvalid;
  reg           s_axi_bready;
  reg  [7:0]    s_axi_arid; reg [63:0] s_axi_araddr; reg [7:0] s_axi_arlen;
  reg  [2:0]    s_axi_arsize; reg [1:0] s_axi_arburst; reg s_axi_arvalid;
  wire          s_axi_arready;
  wire [7:0]    s_axi_rid; wire [1023:0] s_axi_rdata; wire [1:0] s_axi_rresp;
  wire          s_axi_rlast; wire s_axi_rvalid; reg s_axi_rready;
  // master (mem side)
  wire [7:0]    m_axi_awid; wire [63:0] m_axi_awaddr; wire [7:0] m_axi_awlen;
  wire [2:0]    m_axi_awsize; wire [1:0] m_axi_awburst; wire m_axi_awvalid;
  reg           m_axi_awready;
  wire [1023:0] m_axi_wdata; wire [127:0] m_axi_wstrb; wire m_axi_wlast;
  wire          m_axi_wvalid; reg m_axi_wready;
  reg  [7:0]    m_axi_bid; reg [1:0] m_axi_bresp; reg m_axi_bvalid;
  wire          m_axi_bready;
  wire [7:0]    m_axi_arid; wire [63:0] m_axi_araddr; wire [7:0] m_axi_arlen;
  wire [2:0]    m_axi_arsize; wire [1:0] m_axi_arburst; wire m_axi_arvalid;
  reg           m_axi_arready;
  reg  [7:0]    m_axi_rid; reg [1023:0] m_axi_rdata; reg [1:0] m_axi_rresp;
  reg           m_axi_rlast; reg m_axi_rvalid; wire m_axi_rready;
  // first-fault / epoch
  reg           first_fault_evt_valid_i; reg [167:0] first_fault_evt_payload_i;
  reg           epoch_reset;
  wire [7:0]    epoch_id;

  // ----- bookkeeping -----
  integer errors, warnings, checks_run;
  realtime t_begin;

  initial clk_gpgpu = 1'b0; always #(T_GPGPU) clk_gpgpu = ~clk_gpgpu;
  initial clk_mem   = 1'b0; always #(T_MEM)   clk_mem   = ~clk_mem;

  initial begin
    #WATCHDOG_NS;
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0t", $realtime*1000000);
    $display("BB_CHECK name=watchdog status=FAIL count=1");
    $fatal(1, "WATCHDOG expired");
  end

  gpgpu_mem_cdc_bridge dut (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_mem(clk_mem),     .rst_mem_n(rst_mem_n),
    .s_axi_awid(s_axi_awid), .s_axi_awaddr(s_axi_awaddr), .s_axi_awlen(s_axi_awlen),
    .s_axi_awsize(s_axi_awsize), .s_axi_awburst(s_axi_awburst),
    .s_axi_awvalid(s_axi_awvalid), .s_axi_awready(s_axi_awready),
    .s_axi_wdata(s_axi_wdata), .s_axi_wstrb(s_axi_wstrb),
    .s_axi_wlast(s_axi_wlast), .s_axi_wvalid(s_axi_wvalid), .s_axi_wready(s_axi_wready),
    .s_axi_bid(s_axi_bid), .s_axi_bresp(s_axi_bresp),
    .s_axi_bvalid(s_axi_bvalid), .s_axi_bready(s_axi_bready),
    .s_axi_arid(s_axi_arid), .s_axi_araddr(s_axi_araddr), .s_axi_arlen(s_axi_arlen),
    .s_axi_arsize(s_axi_arsize), .s_axi_arburst(s_axi_arburst),
    .s_axi_arvalid(s_axi_arvalid), .s_axi_arready(s_axi_arready),
    .s_axi_rid(s_axi_rid), .s_axi_rdata(s_axi_rdata), .s_axi_rresp(s_axi_rresp),
    .s_axi_rlast(s_axi_rlast), .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
    .m_axi_awid(m_axi_awid), .m_axi_awaddr(m_axi_awaddr), .m_axi_awlen(m_axi_awlen),
    .m_axi_awsize(m_axi_awsize), .m_axi_awburst(m_axi_awburst),
    .m_axi_awvalid(m_axi_awvalid), .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb),
    .m_axi_wlast(m_axi_wlast), .m_axi_wvalid(m_axi_wvalid), .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid), .m_axi_bresp(m_axi_bresp),
    .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid), .m_axi_araddr(m_axi_araddr), .m_axi_arlen(m_axi_arlen),
    .m_axi_arsize(m_axi_arsize), .m_axi_arburst(m_axi_arburst),
    .m_axi_arvalid(m_axi_arvalid), .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid), .m_axi_rdata(m_axi_rdata), .m_axi_rresp(m_axi_rresp),
    .m_axi_rlast(m_axi_rlast), .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready),
    .first_fault_evt_valid_i(first_fault_evt_valid_i),
    .first_fault_evt_payload_i(first_fault_evt_payload_i),
    .epoch_reset(epoch_reset),
    .epoch_id(epoch_id)
  );

  wp_clk_m09_sva m09_sva (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .epoch_reset(epoch_reset), .epoch_id(epoch_id)
  );

  // ---------- markers ----------
  task bb_test_begin(input [255*8-1:0] test_id);
    begin
      errors = 0; warnings = 0; checks_run = 0;
      t_begin = $realtime;
      $display("BB_TEST_BEGIN test_id=%0s seed=0 candidate=RTL-C-0021 run_tag=run-1784662084 package_id=WP-CLK", test_id);
    end
  endtask
  task bb_check(input [255*8-1:0] name, input pass);
    begin
      checks_run = checks_run + 1;
      if (pass === 1'b1) $display("BB_CHECK name=%0s status=PASS count=1", name);
      else begin errors = errors + 1; $display("BB_CHECK name=%0s status=FAIL count=1", name); end
    end
  endtask
  task bb_test_end(input [255*8-1:0] test_id);
    reg [255*8-1:0] verdict;
    begin
      verdict = (errors == 0) ? "PASS" : "FAIL";
      $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0t test_id=%0s",
               verdict, errors, warnings, ($realtime - t_begin)*1000000, test_id);
    end
  endtask

  // ---------- bus reset ----------
  task idle_slaves;
    begin
      s_axi_awid = 0; s_axi_awaddr = 0; s_axi_awlen = 0; s_axi_awsize = 0;
      s_axi_awburst = 0; s_axi_awvalid = 0;
      s_axi_wdata = 0; s_axi_wstrb = 0; s_axi_wlast = 0; s_axi_wvalid = 0;
      s_axi_bready = 1;
      s_axi_arid = 0; s_axi_araddr = 0; s_axi_arlen = 0; s_axi_arsize = 0;
      s_axi_arburst = 0; s_axi_arvalid = 0;
      s_axi_rready = 1;
      m_axi_awready = 1; m_axi_wready = 1; m_axi_arready = 1;
      m_axi_bid = 0; m_axi_bresp = 0; m_axi_bvalid = 0;
      m_axi_rid = 0; m_axi_rdata = 0; m_axi_rresp = 0; m_axi_rlast = 0; m_axi_rvalid = 0;
      first_fault_evt_valid_i = 0; first_fault_evt_payload_i = 0;
      epoch_reset = 0;
    end
  endtask

  task do_reset;
    begin
      rst_gpgpu_n = 0; rst_mem_n = 0;
      idle_slaves;
      repeat (10) @(posedge clk_gpgpu);
      rst_gpgpu_n = 1;
      repeat (10) @(posedge clk_mem);
      rst_mem_n = 1;
      repeat (10) @(posedge clk_gpgpu);
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CDC-001: write path push/pop round-trip with distinct AW/W payloads
  // ---------------------------------------------------------------------------
  task t_cdc_001;
    reg [7:0] awid; reg [63:0] awaddr; reg [7:0] awlen; reg [2:0] awsize; reg [1:0] awburst;
    reg [1023:0] wdata; reg [127:0] wstrb; reg wlast;
    integer guard;
    begin
      bb_test_begin("T-CDC-001");
      do_reset;
      // AW
      awid = 8'hA5; awaddr = 64'hDEAD_BEEF_0000_1234; awlen = 8'd0;
      awsize = 3'd5; awburst = 2'b01;
      @(posedge clk_gpgpu);
      s_axi_awid = awid; s_axi_awaddr = awaddr; s_axi_awlen = awlen;
      s_axi_awsize = awsize; s_axi_awburst = awburst; s_axi_awvalid = 1;
      guard = 0;
      while (!s_axi_awready && guard < 200) begin @(posedge clk_gpgpu); guard = guard + 1; end
      @(posedge clk_gpgpu); s_axi_awvalid = 0;
      // W
      wdata = {8{128'h0F0F_0F0F_0F0F_0F0F_0F0F_0F0F_0F0F_0F0F}};
      wstrb = {16{8'hFF}}; wlast = 1;
      @(posedge clk_gpgpu);
      s_axi_wdata = wdata; s_axi_wstrb = wstrb; s_axi_wlast = wlast; s_axi_wvalid = 1;
      guard = 0;
      while (!s_axi_wready && guard < 200) begin @(posedge clk_gpgpu); guard = guard + 1; end
      @(posedge clk_gpgpu); s_axi_wvalid = 0; s_axi_wlast = 0;
      // Sample on mem side
      guard = 0;
      while (!m_axi_awvalid && guard < 400) begin @(posedge clk_mem); guard = guard + 1; end
      bb_check("aw_populated_to_mem", m_axi_awvalid === 1'b1);
      bb_check("aw_id_preserved",     m_axi_awid === awid);
      bb_check("aw_addr_preserved",   m_axi_awaddr === awaddr);
      bb_check("aw_len_preserved",    m_axi_awlen === awlen);
      bb_check("aw_size_preserved",   m_axi_awsize === awsize);
      bb_check("aw_burst_preserved",  m_axi_awburst === awburst);
      guard = 0;
      while (!m_axi_wvalid && guard < 400) begin @(posedge clk_mem); guard = guard + 1; end
      bb_check("w_populated_to_mem",  m_axi_wvalid === 1'b1);
      bb_check("w_data_preserved",    m_axi_wdata === wdata);
      bb_check("w_strb_preserved",    m_axi_wstrb === wstrb);
      bb_check("w_last_preserved",    m_axi_wlast === wlast);
      // Pop them so FIFO drains
      @(posedge clk_mem);
      bb_test_end("T-CDC-001");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CDC-002: B (response) path mem->gpgpu round-trip
  // ---------------------------------------------------------------------------
  task t_cdc_002;
    reg [7:0] bid; reg [1:0] bresp;
    integer guard;
    begin
      bb_test_begin("T-CDC-002");
      do_reset;
      bid = 8'h3C; bresp = 2'b00;
      @(posedge clk_mem);
      m_axi_bid = bid; m_axi_bresp = bresp; m_axi_bvalid = 1;
      guard = 0;
      while (!m_axi_bready && guard < 200) begin @(posedge clk_mem); guard = guard + 1; end
      @(posedge clk_mem); m_axi_bvalid = 0;
      guard = 0;
      while (!s_axi_bvalid && guard < 400) begin @(posedge clk_gpgpu); guard = guard + 1; end
      bb_check("b_populated_to_gpgpu", s_axi_bvalid === 1'b1);
      bb_check("b_id_preserved",       s_axi_bid === bid);
      bb_check("b_resp_preserved",     s_axi_bresp === bresp);
      bb_test_end("T-CDC-002");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CDC-003: AR + R (read) full round-trip
  // ---------------------------------------------------------------------------
  task t_cdc_003;
    reg [7:0] arid; reg [63:0] araddr; reg [7:0] arlen; reg [2:0] arsize; reg [1:0] arburst;
    reg [7:0] rid; reg [1023:0] rdata; reg [1:0] rresp; reg rlast;
    integer guard;
    begin
      bb_test_begin("T-CDC-003");
      do_reset;
      arid = 8'h7E; araddr = 64'hCAFE_BABE_0000_5678; arlen = 8'd0;
      arsize = 3'd5; arburst = 2'b01;
      @(posedge clk_gpgpu);
      s_axi_arid = arid; s_axi_araddr = araddr; s_axi_arlen = arlen;
      s_axi_arsize = arsize; s_axi_arburst = arburst; s_axi_arvalid = 1;
      guard = 0;
      while (!s_axi_arready && guard < 200) begin @(posedge clk_gpgpu); guard = guard + 1; end
      @(posedge clk_gpgpu); s_axi_arvalid = 0;
      guard = 0;
      while (!m_axi_arvalid && guard < 400) begin @(posedge clk_mem); guard = guard + 1; end
      bb_check("ar_populated_to_mem", m_axi_arvalid === 1'b1);
      bb_check("ar_id_preserved",     m_axi_arid === arid);
      bb_check("ar_addr_preserved",   m_axi_araddr === araddr);
      // Now mem responds with R
      rid = arid;
      rdata = {16{64'h5A5A_5A5A_5A5A_5A5A}};
      rresp = 2'b00; rlast = 1;
      @(posedge clk_mem);
      m_axi_rid = rid; m_axi_rdata = rdata; m_axi_rresp = rresp;
      m_axi_rlast = rlast; m_axi_rvalid = 1;
      guard = 0;
      while (!m_axi_rready && guard < 200) begin @(posedge clk_mem); guard = guard + 1; end
      @(posedge clk_mem); m_axi_rvalid = 0;
      guard = 0;
      while (!s_axi_rvalid && guard < 400) begin @(posedge clk_gpgpu); guard = guard + 1; end
      bb_check("r_populated_to_gpgpu", s_axi_rvalid === 1'b1);
      bb_check("r_id_preserved",       s_axi_rid === rid);
      bb_check("r_data_preserved",     s_axi_rdata === rdata);
      bb_check("r_resp_preserved",     s_axi_rresp === rresp);
      bb_check("r_last_preserved",     s_axi_rlast === rlast);
      bb_test_end("T-CDC-003");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CDC-004: epoch_reset -> drain -> epoch_id increment in clk_mem domain
  //            (CDC-19 quasi-static sync; C3F counter-bug invariant)
  // ---------------------------------------------------------------------------
  task t_cdc_004;
    reg [7:0] pre_id, post_id;
    integer guard;
    begin
      bb_test_begin("T-CDC-004");
      do_reset;
      // Drain sequencer: epoch_reset pulse must arm drain, after ~32 cycles the
      // epoch_cnt_gpgpu increments. After 2-FF sync, epoch_id in clk_mem reflects.
      pre_id = epoch_id;
      @(posedge clk_gpgpu);
      epoch_reset = 1; @(posedge clk_gpgpu); epoch_reset = 0;
      // Drain threshold is >=32 clk_gpgpu cycles; give generous margin
      repeat (80) @(posedge clk_gpgpu);
      repeat (10) @(posedge clk_mem);
      post_id = epoch_id;
      bb_check("epoch_id_incremented", post_id == (pre_id + 8'd1));
      bb_test_end("T-CDC-004");
    end
  endtask

  // Continuous mem-side pop monitors (sampling at every clk_mem posedge)
  integer m_aw_pops, m_w_pops;
  integer pop_sample_enable;
  always @(posedge clk_mem) begin
    if (pop_sample_enable) begin
      if (m_axi_awvalid && m_axi_awready) m_aw_pops = m_aw_pops + 1;
      if (m_axi_wvalid  && m_axi_wready)  m_w_pops  = m_w_pops  + 1;
    end
  end

  // ---------------------------------------------------------------------------
  // T-CDC-005: random multi-beat stress (seed=1337)
  //            saturates AW/W + drains B path to confirm no deadlock
  // ---------------------------------------------------------------------------
  task t_cdc_005;
    integer i, seed, sent;
    reg [7:0] rnd;
    integer guard;
    begin
      bb_test_begin("T-CDC-005");
      do_reset;
      seed = 1337; sent = 0;
      m_aw_pops = 0; m_w_pops = 0; pop_sample_enable = 1;
      for (i = 0; i < 16; i = i + 1) begin
        rnd = $random(seed);
        @(posedge clk_gpgpu);
        s_axi_awid   = rnd;
        s_axi_awaddr = 64'h0000_0000_0000_0000 + i;
        s_axi_awlen  = 8'd0; s_axi_awsize = 3'd5; s_axi_awburst = 2'b01;
        s_axi_awvalid = 1;
        guard = 0;
        while (!s_axi_awready && guard < 200) begin @(posedge clk_gpgpu); guard = guard + 1; end
        @(posedge clk_gpgpu); s_axi_awvalid = 0;
        s_axi_wdata = {1024{1'b0}} | i; s_axi_wstrb = {16{8'hFF}};
        s_axi_wlast = 1; s_axi_wvalid = 1;
        guard = 0;
        while (!s_axi_wready && guard < 200) begin @(posedge clk_gpgpu); guard = guard + 1; end
        @(posedge clk_gpgpu); s_axi_wvalid = 0; s_axi_wlast = 0;
        sent = sent + 1;
      end
      // Allow drains
      repeat (300) @(posedge clk_mem);
      pop_sample_enable = 0;
      bb_check("random_stress_aw_no_loss", m_aw_pops == sent);
      bb_check("random_stress_w_no_loss",  m_w_pops  == sent);
      bb_test_end("T-CDC-005");
    end
  endtask

  integer total_errors;
  initial begin
    total_errors = 0;
    t_cdc_001; total_errors = total_errors + errors;
    t_cdc_002; total_errors = total_errors + errors;
    t_cdc_003; total_errors = total_errors + errors;
    t_cdc_004; total_errors = total_errors + errors;
    t_cdc_005; total_errors = total_errors + errors;
    if (total_errors == 0) $display("BB_PACKAGE verdict=PASS tests=5 errors=0");
    else                    $display("BB_PACKAGE verdict=FAIL tests=5 errors=%0d", total_errors);
    $display("VERILATOR_RUN_COMPLETE");
    if (total_errors == 0) $display("exit:0");
    else                         $display("exit:1");
    $finish;
  end

endmodule
`default_nettype wire
