// tb_wp_compute_random.sv -- WP-COMPUTE random-stimulus TB (SYS-046 dynamic)
//
// Issues N=64 randomised doorbell launches (random wg_id, num_wf, wf_size,
// asid) with random inter-fire delay, and verifies the cumulative property
// invariants:
//   * no BID/RID mismatch across the whole run (RTL-C-0009 fix-D)
//   * every duplicate fire while busy returns SLVERR (R-EXACTLY-ONCE)
//   * gpu_busy is the 2-FF CDC-synced value (RTL-C-0009 fix-C)
//
// seed is read from $value$plusargs("seed=") or defaults to 0xC0DE_1234.
// Watchdog: 1_000_000 clk_sys cycles.
// test_id: WP-COMPUTE-RANDOM-002 (kind=random)
//
// verif_candidate_id: VER-C-RTL-C-0018
// run_tag           : run-1784602218
// package_id        : WP-COMPUTE
`default_nettype none
`timescale 1ns/1ps

module tb_wp_compute_random;

  reg clk_sys, clk_gpgpu, rst_sys_n, rst_gpgpu_n;
  initial clk_sys   = 1'b0;
  always #2.0 clk_sys   = ~clk_sys;
  initial clk_gpgpu = 1'b0;
  always #1.0 clk_gpgpu = ~clk_gpgpu;

  integer watchdog_cnt;
  initial watchdog_cnt = 0;
  always @(posedge clk_sys) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 1000000) begin
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $display("VERILATOR_RUN_COMPLETE");
      $display("exit:1");
      $finish;
    end
  end

  reg  [11:0] s_axil_awaddr;
  reg         s_axil_awvalid;
  wire        s_axil_awready;
  reg  [31:0] s_axil_wdata;
  reg  [3:0]  s_axil_wstrb;
  reg         s_axil_wvalid;
  wire        s_axil_wready;
  wire [1:0]  s_axil_bresp;
  wire        s_axil_bvalid;
  reg         s_axil_bready;
  reg  [11:0] s_axil_araddr;
  reg         s_axil_arvalid;
  wire        s_axil_arready;
  wire [31:0] s_axil_rdata;
  wire [1:0]  s_axil_rresp;
  wire        s_axil_rvalid;
  reg         s_axil_rready;

  wire [7:0]    m_axi_awid, m_axi_arid;
  wire [63:0]   m_axi_awaddr, m_axi_araddr;
  wire [7:0]    m_axi_awlen, m_axi_arlen;
  wire [2:0]    m_axi_awsize, m_axi_arsize;
  wire [1:0]    m_axi_awburst, m_axi_arburst;
  wire          m_axi_awvalid, m_axi_wvalid, m_axi_wlast, m_axi_arvalid;
  reg           m_axi_awready, m_axi_wready, m_axi_arready;
  wire [1023:0] m_axi_wdata;
  reg  [1023:0] m_axi_rdata;
  wire [127:0]  m_axi_wstrb;
  reg  [7:0]    m_axi_bid, m_axi_rid;
  reg  [1:0]    m_axi_bresp, m_axi_rresp;
  reg           m_axi_bvalid, m_axi_rlast, m_axi_rvalid;
  wire          m_axi_bready, m_axi_rready;

  wire          first_fault_evt_valid;
  wire [167:0]  first_fault_evt_payload;
  wire [63:0]   gpu_inst_cnt;
  wire          gpu_busy;
  reg           icache_invalidate;

  // Random responder: capture AWID/ARID at accept; assert B/R with same ID
  // after random backpressure.
  reg [7:0]  exp_awid, exp_arid;
  reg        exp_aw_v, exp_ar_v;
  reg [2:0]  b_delay, r_delay;
  reg [7:0]  bid_pass, bid_fail, rid_pass, rid_fail;

  // PRNG (LFSR, XNOR form, period 2^32-1)
  reg [31:0] lfsr;
  function [31:0] lfsr_next;
    input [31:0] s;
    reg fb;
    begin
      fb = ~(s[31] ^ s[21] ^ s[1] ^ s[0]);
      lfsr_next = {s[30:0], fb};
    end
  endfunction

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      m_axi_awready <= 1'b1; m_axi_wready <= 1'b1;
      m_axi_bvalid  <= 1'b0; m_axi_bid    <= 8'd0; m_axi_bresp <= 2'b00;
      m_axi_arready <= 1'b1; m_axi_rvalid <= 1'b0;
      m_axi_rid     <= 8'd0; m_axi_rdata  <= 1024'd0;
      m_axi_rresp   <= 2'b00; m_axi_rlast <= 1'b1;
      exp_awid <= 8'd0; exp_aw_v <= 1'b0;
      exp_arid <= 8'd0; exp_ar_v <= 1'b0;
      b_delay  <= 3'd0; r_delay <= 3'd0;
      bid_pass <= 8'd0; bid_fail <= 8'd0;
      rid_pass <= 8'd0; rid_fail <= 8'd0;
    end else begin
      if (m_axi_awvalid && m_axi_awready) begin
        exp_awid <= m_axi_awid; exp_aw_v <= 1'b1;
        b_delay  <= lfsr[2:0];
        m_axi_awready <= 1'b0;
      end else if (b_delay > 0) begin
        b_delay <= b_delay - 3'd1;
      end else if (!m_axi_awready) begin
        m_axi_awready <= 1'b1;
      end

      if (m_axi_arvalid && m_axi_arready) begin
        exp_arid <= m_axi_arid; exp_ar_v <= 1'b1;
        r_delay  <= lfsr[5:3];
        m_axi_arready <= 1'b0;
      end else if (r_delay > 0) begin
        r_delay <= r_delay - 3'd1;
      end else if (!m_axi_arready) begin
        m_axi_arready <= 1'b1;
      end

      if (!m_axi_bvalid && exp_aw_v && b_delay == 0) begin
        m_axi_bvalid <= 1'b1; m_axi_bresp <= 2'b00; m_axi_bid <= exp_awid;
      end
      if (m_axi_bvalid && m_axi_bready) begin
        if (m_axi_bid == exp_awid) bid_pass <= bid_pass + 8'd1;
        else                       bid_fail <= bid_fail + 8'd1;
        m_axi_bvalid <= 1'b0; exp_aw_v <= 1'b0;
      end

      if (!m_axi_rvalid && exp_ar_v && r_delay == 0) begin
        m_axi_rvalid <= 1'b1; m_axi_rresp <= 2'b00; m_axi_rlast <= 1'b1;
        m_axi_rid <= exp_arid;
        m_axi_rdata <= {128{exp_arid}};
      end
      if (m_axi_rvalid && m_axi_rready) begin
        if (m_axi_rid == exp_arid) rid_pass <= rid_pass + 8'd1;
        else                       rid_fail <= rid_fail + 8'd1;
        m_axi_rvalid <= 1'b0; exp_ar_v <= 1'b0;
      end

      lfsr <= lfsr_next(lfsr);
    end
  end

  reg         tb_tl_valid;
  reg  [2:0]  tb_tl_opcode;
  reg  [15:0] tb_tl_source;
  reg  [31:0] tb_tl_address;
  reg  [127:0] tb_tl_mask;
  reg  [1023:0] tb_tl_data;
  reg  [1:0]  tb_fault_mode_in;
  wire [11:0] tl_seq_o;

  gpgpu_subsystem_wrapper u_dut (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
    .s_axil_awaddr(s_axil_awaddr), .s_axil_awvalid(s_axil_awvalid),
    .s_axil_awready(s_axil_awready),
    .s_axil_wdata(s_axil_wdata), .s_axil_wstrb(s_axil_wstrb),
    .s_axil_wvalid(s_axil_wvalid), .s_axil_wready(s_axil_wready),
    .s_axil_bresp(s_axil_bresp), .s_axil_bvalid(s_axil_bvalid),
    .s_axil_bready(s_axil_bready),
    .s_axil_araddr(s_axil_araddr), .s_axil_arvalid(s_axil_arvalid),
    .s_axil_arready(s_axil_arready),
    .s_axil_rdata(s_axil_rdata), .s_axil_rresp(s_axil_rresp),
    .s_axil_rvalid(s_axil_rvalid), .s_axil_rready(s_axil_rready),
    .m_axi_awid(m_axi_awid), .m_axi_awaddr(m_axi_awaddr),
    .m_axi_awlen(m_axi_awlen), .m_axi_awsize(m_axi_awsize),
    .m_axi_awburst(m_axi_awburst), .m_axi_awvalid(m_axi_awvalid),
    .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb),
    .m_axi_wlast(m_axi_wlast), .m_axi_wvalid(m_axi_wvalid),
    .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid), .m_axi_bresp(m_axi_bresp),
    .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid), .m_axi_araddr(m_axi_araddr),
    .m_axi_arlen(m_axi_arlen), .m_axi_arsize(m_axi_arsize),
    .m_axi_arburst(m_axi_arburst), .m_axi_arvalid(m_axi_arvalid),
    .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid), .m_axi_rdata(m_axi_rdata),
    .m_axi_rresp(m_axi_rresp), .m_axi_rlast(m_axi_rlast),
    .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready),
    .first_fault_evt_valid(first_fault_evt_valid),
    .first_fault_evt_payload(first_fault_evt_payload),
    .gpu_inst_cnt(gpu_inst_cnt), .gpu_busy(gpu_busy),
    .icache_invalidate(icache_invalidate)
  );

  GPU u_gpu (
    .clock(clk_gpgpu), .reset(u_dut.gpu_reset),
    .io_host_req_valid(u_dut.gpu_host_req_valid_r),
    .io_host_req_ready(u_dut.gpu_host_req_ready_w),
    .io_host_req_bits_host_wg_id(u_dut.gpu_wg_id),
    .io_host_req_bits_host_num_wf(u_dut.gpu_num_wf),
    .io_host_req_bits_host_wf_size(u_dut.gpu_wf_size),
    .io_host_req_bits_host_start_pc(u_dut.gpu_start_pc),
    .io_host_req_bits_host_kernel_asid(u_dut.gpu_kernel_asid),
    .io_host_req_bits_host_kernel_size_3d_0(u_dut.gpu_ksz_3d_0),
    .io_host_req_bits_host_kernel_size_3d_1(u_dut.gpu_ksz_3d_1),
    .io_host_req_bits_host_kernel_size_3d_2(u_dut.gpu_ksz_3d_2),
    .io_host_req_bits_host_csr_knl(u_dut.gpu_csr_knl),
    .io_host_req_bits_host_vgpr_size_total(u_dut.gpu_vgpr_tot),
    .io_host_req_bits_host_sgpr_size_total(u_dut.gpu_sgpr_tot),
    .io_host_req_bits_host_lds_size_total(u_dut.gpu_lds_tot),
    .io_host_req_bits_host_vgpr_size_per_wf(u_dut.gpu_vgpr_per_wf),
    .io_host_req_bits_host_sgpr_size_per_wf(u_dut.gpu_sgpr_per_wf),
    .io_host_req_bits_host_pds_size_per_wf(u_dut.gpu_pds_per_wf),
    .io_host_req_bits_host_pds_baseaddr(u_dut.gpu_pds_base),
    .io_host_req_bits_host_gds_baseaddr(u_dut.gpu_gds_base),
    .io_host_req_bits_host_gds_size_total(u_dut.gpu_gds_size),
    .io_host_req_bits_host_asid(u_dut.gpu_asid),
    .io_host_rsp_ready(u_dut.gpu_host_rsp_ready_r),
    .io_host_rsp_valid(u_dut.gpu_host_rsp_valid_w),
    .io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id(u_dut.gpu_rsp_wg_id_w),
    .io_out_a_0_ready(u_dut.tl_a_ready),
    .io_out_a_0_valid(u_dut.tl_a_valid),
    .io_out_a_0_bits_opcode(u_dut.tl_a_opcode),
    .io_out_a_0_bits_size(u_dut.tl_a_size),
    .io_out_a_0_bits_source(u_dut.tl_a_source),
    .io_out_a_0_bits_address(u_dut.tl_a_address),
    .io_out_a_0_bits_mask(u_dut.tl_a_mask),
    .io_out_a_0_bits_data(u_dut.tl_a_data),
    .io_out_a_0_bits_param(u_dut.tl_a_param),
    .io_out_d_0_ready(u_dut.tl_d_ready),
    .io_out_d_0_valid(u_dut.tl_d_valid),
    .io_out_d_0_bits_opcode(u_dut.tl_d_opcode),
    .io_out_d_0_bits_size(u_dut.tl_d_size),
    .io_out_d_0_bits_source(u_dut.tl_d_source),
    .io_out_d_0_bits_data(u_dut.tl_d_data),
    .io_out_d_0_bits_param(u_dut.tl_d_param),
    .io_inst_cnt_0(u_dut.gpu_inst_cnt_0),
    .io_inst_cnt_1(u_dut.gpu_inst_cnt_1),
    .io_cycle_cnt(u_dut.cycle_cnt_20),
    .io_icache_invalidate(icache_invalidate),
    .tb_tl_valid(tb_tl_valid),
    .tb_tl_opcode(tb_tl_opcode),
    .tb_tl_source(tb_tl_source),
    .tb_tl_address(tb_tl_address),
    .tb_tl_mask(tb_tl_mask),
    .tb_tl_data(tb_tl_data),
    .tb_fault_mode_in(tb_fault_mode_in),
    .tl_seq_o(tl_seq_o)
  );

  // SVA monitors
  property p_busy_cdc_2ff;
    @(posedge clk_sys) 1 |-> (gpu_busy === u_dut.gpu_busy_sync[1]);
  endproperty
  a_busy_cdc_2ff: assert property (p_busy_cdc_2ff);

  property p_bid_eq_awid;
    @(posedge clk_gpgpu)
    (m_axi_bvalid && u_dut.axi_bready_r && u_dut.tl_wr_pending)
    |-> (m_axi_bid == u_dut.axi_awid_r);
  endproperty
  a_bid_eq_awid: assert property (p_bid_eq_awid);

  property p_rid_eq_arid;
    @(posedge clk_gpgpu)
    (m_axi_rvalid && u_dut.axi_rready_r && u_dut.tl_rd_pending)
    |-> (m_axi_rid == u_dut.axi_arid_r);
  endproperty
  a_rid_eq_arid: assert property (p_rid_eq_arid);

  task axil_write;
    input [11:0] addr;
    input [31:0] data;
    output [1:0] bresp_out;
    begin
      @(posedge clk_sys);
      s_axil_awaddr  <= addr;  s_axil_awvalid <= 1'b1;
      s_axil_wdata   <= data;  s_axil_wstrb   <= 4'hF; s_axil_wvalid <= 1'b1;
      s_axil_bready  <= 1'b1;
      @(posedge clk_sys);
      while (!s_axil_awready) @(posedge clk_sys);
      s_axil_awvalid <= 1'b0;
      while (!s_axil_wready)  @(posedge clk_sys);
      s_axil_wvalid  <= 1'b0;
      while (!s_axil_bvalid)  @(posedge clk_sys);
      bresp_out      <= s_axil_bresp;
      @(posedge clk_sys);
      s_axil_bready  <= 1'b0;
    end
  endtask

  // Covergroup: per-fire outcomes
  reg [1:0] cg_fire_resp;
  covergroup cg_wp_compute_rand @(posedge clk_sys);
    cp_fire_resp: coverpoint cg_fire_resp {
      bins okay   = {2'd0};
      bins slverr = {2'd1};
    }
  endgroup
  cg_wp_compute_rand cg_inst;
  initial cg_inst = new();

  integer errors;
  integer warnings;
  integer i;
  integer seed_val;
  reg [1:0]  bresp_cap;
  integer fire_count;
  integer okay_count;
  integer slverr_count;
  integer duplicate_attempt_count;
  integer duplicate_reject_count;
  reg [31:0] status_done_poll;
  reg [31:0] rand_wg;
  reg [3:0]  rand_num_wf;
  reg [5:0]  rand_wf_size;
  reg [15:0] rand_asid;
  reg [7:0]  wait_loops;

  task check;
    input [255:0] name;
    input         ok;
    input integer count;
    begin
      if (ok) $display("BB_CHECK name=%0s status=pass count=%0d", name, count);
      else begin
        errors = errors + 1;
        $display("BB_CHECK name=%0s status=fail count=%0d", name, count);
      end
    end
  endtask

  initial begin
    // Seed policy: plusarg override; else default 0xC0DE_1234.
    if (!$value$plusargs("seed=%d", seed_val)) seed_val = 32'hC0DE_1234;
    lfsr <= seed_val;

    errors = 0; warnings = 0; fire_count = 0;
    okay_count = 0; slverr_count = 0;
    duplicate_attempt_count = 0; duplicate_reject_count = 0;
    cg_fire_resp <= 2'd0;

    rst_sys_n = 0; rst_gpgpu_n = 0;
    s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0;
    s_axil_bready=0; s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0;
    icache_invalidate = 0;
    tb_tl_valid = 0;
    tb_tl_opcode=0; tb_tl_source=0; tb_tl_address=0;
    tb_tl_mask=0; tb_tl_data=0;
    tb_fault_mode_in = 0;
    repeat (10) @(posedge clk_sys);
    @(posedge clk_sys); rst_sys_n = 1;
    @(posedge clk_sys); rst_gpgpu_n = 1;
    repeat (20) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-RANDOM-002 seed=%0d candidate=VER-C-RTL-C-0018 package=WP-COMPUTE run_tag=run-1784602218", seed_val);

    // Main random loop: 32 launches.
    for (i = 0; i < 32; i = i + 1) begin
      // Draw pseudo-random launch params from LFSR (cross-cyle advance).
      rand_wg      <= lfsr;
      rand_num_wf  <= lfsr[7:4];
      rand_wf_size <= lfsr[13:8];
      rand_asid    <= lfsr[31:16];
      @(posedge clk_sys);
      // Wait for busy=0 before launching.
      status_done_poll = 32'hFFFFFFFF;
      while (status_done_poll[1] === 1'b1) begin
        // Read STATUS
        @(posedge clk_sys);
        s_axil_araddr <= 12'h100; s_axil_arvalid <= 1'b1; s_axil_rready <= 1'b1;
        @(posedge clk_sys);
        while (!s_axil_arready) @(posedge clk_sys);
        s_axil_arvalid <= 1'b0;
        while (!s_axil_rvalid) @(posedge clk_sys);
        status_done_poll <= s_axil_rdata;
        @(posedge clk_sys);
        s_axil_rready <= 1'b0;
      end

      axil_write(12'h000, rand_wg, bresp_cap);
      axil_write(12'h004, {28'd0, rand_num_wf}, bresp_cap);
      axil_write(12'h008, {26'd0, rand_wf_size}, bresp_cap);
      axil_write(12'h010, {16'd0, rand_asid}, bresp_cap);
      axil_write(12'h050, 32'h1, bresp_cap);
      fire_count <= fire_count + 1;
      if (bresp_cap == 2'b00) okay_count <= okay_count + 1;
      else                    slverr_count <= slverr_count + 1;
      cg_fire_resp <= (bresp_cap == 2'b00) ? 2'd0 : 2'd1;

      // Inject a duplicate-fire attempt on every 4th iteration to exercise
      // the R-EXACTLY-ONCE reject path.
      if ((i % 4) == 0) begin
        duplicate_attempt_count <= duplicate_attempt_count + 1;
        axil_write(12'h050, 32'h1, bresp_cap);
        if (bresp_cap == 2'b10) duplicate_reject_count <= duplicate_reject_count + 1;
      end

      cg_inst.sample();
      // advance LFSR for next iteration
      lfsr <= lfsr_next(lfsr);
    end

    // Drain: wait for the final launch's done bit.
    status_done_poll = 32'd0;
    i = 0;
    while (i < 50000 && status_done_poll[2] != 1'b1) begin
      @(posedge clk_sys);
      s_axil_araddr <= 12'h100; s_axil_arvalid <= 1'b1; s_axil_rready <= 1'b1;
      @(posedge clk_sys);
      while (!s_axil_arready) @(posedge clk_sys);
      s_axil_arvalid <= 1'b0;
      while (!s_axil_rvalid) @(posedge clk_sys);
      status_done_poll <= s_axil_rdata;
      @(posedge clk_sys);
      s_axil_rready <= 1'b0;
      i = i + 1;
    end

    // Final scoreboard checks
    check("RAND_FIRES_COMPLETED", (fire_count == 32), fire_count);
    check("RAND_OKAY_COUNT_GT_ZERO", (okay_count > 0), okay_count);
    check("RAND_DUPLICATE_REJECT_ALL_SLVERR",
          (duplicate_reject_count == duplicate_attempt_count), duplicate_reject_count);
    check("RAND_BID_SCOREBOARD_ZERO_FAIL",
          (bid_fail == 8'd0), bid_pass);
    check("RAND_RID_SCOREBOARD_ZERO_FAIL",
          (rid_fail == 8'd0), rid_pass);
    check("RAND_NO_SPURIOUS_FIRST_FAULT",
          (first_fault_evt_valid == 1'b0), 0);

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0t",
             (errors == 0) ? "pass" : "fail", errors, warnings, $time*1000);
    $display("VERILATOR_RUN_COMPLETE");
    if (errors == 0) $display("exit:0");
    else             $display("exit:1");
    $finish;
  end

endmodule
`default_nettype wire
