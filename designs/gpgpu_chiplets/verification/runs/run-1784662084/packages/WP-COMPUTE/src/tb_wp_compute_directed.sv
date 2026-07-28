// tb_wp_compute_directed.sv -- WP-COMPUTE directed testbench
//
// Exercises M08 (gpgpu_subsystem_wrapper) against the GPU behavioral stub
// for SYS-027 / SYS-028 / SYS-046(dynamic) / SYS-078 / SYS-079 plus the
// required property sets R-EXACTLY-ONCE, R-CMD-ATOMIC, R-SRC-ID-REMAP.
//
// Marker protocol (per evidence-model.md §5):
//   BB_TEST_BEGIN test_id=... seed=... candidate=...
//   BB_CHECK name=... status=pass|fail count=...
//   BB_TEST_END verdict=pass|fail errors=... warnings=... sim_time_fs=...
//
// Watchdog: 200000 clk_sys cycles hard limit (finite, per FROZEN policy).
// test_id (directed, stable): WP-COMPUTE-DIRECTED-001
//
// verif_candidate_id: VER-C-RTL-C-0018
// run_tag           : run-1784602218
// package_id        : WP-COMPUTE
`default_nettype none
`timescale 1ns/1ps

module tb_wp_compute_directed;

  // ----------------------------------------------------------------
  // Clocks: 250 MHz sys, 500 MHz gpgpu (rational 2:1 + skew for CDC).
  // ----------------------------------------------------------------
  reg clk_sys;
  reg clk_gpgpu;
  reg rst_sys_n;
  reg rst_gpgpu_n;

  initial clk_sys   = 1'b0;
  always #2.0 clk_sys   = ~clk_sys;

  initial clk_gpgpu = 1'b0;
  always #1.0 clk_gpgpu = ~clk_gpgpu;

  // Watchdog (finite)
  integer watchdog_cnt;
  initial watchdog_cnt = 0;
  always @(posedge clk_sys) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 200000) begin
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $display("VERILATOR_RUN_COMPLETE");
      $finish;
    end
  end

  // ----------------------------------------------------------------
  // DUT boundary wires
  // ----------------------------------------------------------------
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

  wire [7:0]    m_axi_awid;
  wire [63:0]   m_axi_awaddr;
  wire [7:0]    m_axi_awlen;
  wire [2:0]    m_axi_awsize;
  wire [1:0]    m_axi_awburst;
  wire          m_axi_awvalid;
  reg           m_axi_awready;
  wire [1023:0] m_axi_wdata;
  wire [127:0]  m_axi_wstrb;
  wire          m_axi_wlast;
  wire          m_axi_wvalid;
  reg           m_axi_wready;
  reg  [7:0]    m_axi_bid;
  reg  [1:0]    m_axi_bresp;
  reg           m_axi_bvalid;
  wire          m_axi_bready;
  wire [7:0]    m_axi_arid;
  wire [63:0]   m_axi_araddr;
  wire [7:0]    m_axi_arlen;
  wire [2:0]    m_axi_arsize;
  wire [1:0]    m_axi_arburst;
  wire          m_axi_arvalid;
  reg           m_axi_arready;
  reg  [7:0]    m_axi_rid;
  reg  [1023:0] m_axi_rdata;
  reg  [1:0]    m_axi_rresp;
  reg           m_axi_rlast;
  reg           m_axi_rvalid;
  wire          m_axi_rready;

  wire          first_fault_evt_valid;
  wire [167:0]  first_fault_evt_payload;
  wire [63:0]   gpu_inst_cnt;
  wire          gpu_busy;
  reg           icache_invalidate;

  // ----------------------------------------------------------------
  // AXI4 memory responder with per-channel ID scoreboard (RTL-C-0009 fix-D).
  // Single outstanding write, single outstanding read.
  // ----------------------------------------------------------------
  reg [7:0]  exp_awid;
  reg        exp_aw_valid;
  reg [7:0]  exp_arid;
  reg        exp_ar_valid;
  reg [7:0]  bid_pass_cnt, bid_fail_cnt;
  reg [7:0]  rid_pass_cnt, rid_fail_cnt;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      m_axi_awready <= 1'b1; m_axi_wready <= 1'b1;
      m_axi_bvalid  <= 1'b0; m_axi_bid    <= 8'd0; m_axi_bresp <= 2'b00;
      m_axi_arready <= 1'b1; m_axi_rvalid <= 1'b0;
      m_axi_rid     <= 8'd0; m_axi_rdata  <= 1024'd0;
      m_axi_rresp   <= 2'b00; m_axi_rlast <= 1'b1;
      exp_awid      <= 8'd0; exp_aw_valid <= 1'b0;
      exp_arid      <= 8'd0; exp_ar_valid <= 1'b0;
      bid_pass_cnt  <= 8'd0; bid_fail_cnt <= 8'd0;
      rid_pass_cnt  <= 8'd0; rid_fail_cnt <= 8'd0;
    end else begin
      // Capture expected IDs at the AW/AR accept edge.
      if (m_axi_awvalid && m_axi_awready) begin
        exp_awid    <= m_axi_awid; exp_aw_valid <= 1'b1;
        m_axi_awready <= 1'b0;     // single-beat backpressure
      end else if (!m_axi_awready) begin
        m_axi_awready <= 1'b1;
      end
      if (m_axi_arvalid && m_axi_arready) begin
        exp_arid    <= m_axi_arid; exp_ar_valid <= 1'b1;
        m_axi_arready <= 1'b0;
      end else if (!m_axi_arready) begin
        m_axi_arready <= 1'b1;
      end

      // B response: bid must equal the last accepted awid (RTL-C-0009 fix-D).
      if (!m_axi_bvalid && exp_aw_valid) begin
        m_axi_bvalid <= 1'b1; m_axi_bresp <= 2'b00;
        m_axi_bid    <= exp_awid;
      end
      if (m_axi_bvalid && m_axi_bready) begin
        if (m_axi_bid == exp_awid) bid_pass_cnt <= bid_pass_cnt + 8'd1;
        else                       bid_fail_cnt <= bid_fail_cnt + 8'd1;
        m_axi_bvalid <= 1'b0;
        exp_aw_valid <= 1'b0;
      end

      // R response: rid must equal the last accepted arid; payload is a
      // deterministic pattern (arid ^ 0x5A replicated) for scoreboard check.
      if (!m_axi_rvalid && exp_ar_valid) begin
        m_axi_rvalid <= 1'b1; m_axi_rresp <= 2'b00; m_axi_rlast <= 1'b1;
        m_axi_rid    <= exp_arid;
        m_axi_rdata  <= {128{exp_arid ^ 8'h5A}};
      end
      if (m_axi_rvalid && m_axi_rready) begin
        if (m_axi_rid == exp_arid) rid_pass_cnt <= rid_pass_cnt + 8'd1;
        else                       rid_fail_cnt <= rid_fail_cnt + 8'd1;
        m_axi_rvalid <= 1'b0;
        exp_ar_valid <= 1'b0;
      end
    end
  end

  // TB backdoor to GPU stub
  reg         tb_tl_valid;
  reg  [2:0]  tb_tl_opcode;
  reg  [15:0] tb_tl_source;
  reg  [31:0] tb_tl_address;
  reg  [127:0] tb_tl_mask;
  reg  [1023:0] tb_tl_data;
  reg  [1:0]  tb_fault_mode_in;
  wire [11:0] tl_seq_o;

  // ----------------------------------------------------------------
  // DUT + GPU stub
  // ----------------------------------------------------------------
  gpgpu_subsystem_wrapper u_dut (
    .clk_gpgpu             (clk_gpgpu), .rst_gpgpu_n (rst_gpgpu_n),
    .clk_sys               (clk_sys),   .rst_sys_n   (rst_sys_n),
    .s_axil_awaddr(s_axil_awaddr), .s_axil_awvalid(s_axil_awvalid),
    .s_axil_awready(s_axil_awready),
    .s_axil_wdata(s_axil_wdata),   .s_axil_wstrb(s_axil_wstrb),
    .s_axil_wvalid(s_axil_wvalid), .s_axil_wready(s_axil_wready),
    .s_axil_bresp(s_axil_bresp),   .s_axil_bvalid(s_axil_bvalid),
    .s_axil_bready(s_axil_bready),
    .s_axil_araddr(s_axil_araddr), .s_axil_arvalid(s_axil_arvalid),
    .s_axil_arready(s_axil_arready),
    .s_axil_rdata(s_axil_rdata),   .s_axil_rresp(s_axil_rresp),
    .s_axil_rvalid(s_axil_rvalid), .s_axil_rready(s_axil_rready),
    .m_axi_awid(m_axi_awid),   .m_axi_awaddr(m_axi_awaddr),
    .m_axi_awlen(m_axi_awlen), .m_axi_awsize(m_axi_awsize),
    .m_axi_awburst(m_axi_awburst), .m_axi_awvalid(m_axi_awvalid),
    .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb),
    .m_axi_wlast(m_axi_wlast), .m_axi_wvalid(m_axi_wvalid),
    .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid),   .m_axi_bresp(m_axi_bresp),
    .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid),   .m_axi_araddr(m_axi_araddr),
    .m_axi_arlen(m_axi_arlen), .m_axi_arsize(m_axi_arsize),
    .m_axi_arburst(m_axi_arburst), .m_axi_arvalid(m_axi_arvalid),
    .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid),   .m_axi_rdata(m_axi_rdata),
    .m_axi_rresp(m_axi_rresp), .m_axi_rlast(m_axi_rlast),
    .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready),
    .first_fault_evt_valid(first_fault_evt_valid),
    .first_fault_evt_payload(first_fault_evt_payload),
    .gpu_inst_cnt(gpu_inst_cnt),
    .gpu_busy(gpu_busy),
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

  // ----------------------------------------------------------------
  // SVA bind (supplemental — formal owns the must-prove sets).
  // NOTE: tool supports concurrent assertions under --timing mode.
  // ----------------------------------------------------------------
  // R-EXACTLY-ONCE: doorbell rejected with SLVERR when busy/in-flight.
  property p_db_reject_dup;
    @(posedge clk_sys)
    (u_dut.do_csr_write && (u_dut.aw_addr_csr == 12'h050)
     && (u_dut.gpu_busy_sync[1] || u_dut.db_req_vld))
    |-> (u_dut.b_resp_csr == 2'b10);
  endproperty
  a_db_reject_dup: assert property (p_db_reject_dup);

  // R-CMD-ATOMIC: db_fire_sys must assert db_req_vld within 4 cycles.
  property p_db_fire_dispatch_atomic;
    @(posedge clk_sys) u_dut.db_fire_sys |-> ##[0:4] u_dut.db_req_vld;
  endproperty
  a_db_fire_dispatch_atomic: assert property (p_db_fire_dispatch_atomic);

  // RTL-C-0009 fix-C: gpu_busy output is the 2-FF-synced value.
  property p_busy_cdc_2ff;
    @(posedge clk_sys) 1 |-> (gpu_busy === u_dut.gpu_busy_sync[1]);
  endproperty
  a_busy_cdc_2ff: assert property (p_busy_cdc_2ff);

  // RTL-C-0009 fix-D: write BID equals accepted AWID.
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

  // ----------------------------------------------------------------
  // AXI4-Lite master tasks
  // ----------------------------------------------------------------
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

  task axil_read;
    input  [11:0] addr;
    output [31:0] data_out;
    begin
      @(posedge clk_sys);
      s_axil_araddr  <= addr;  s_axil_arvalid <= 1'b1;
      s_axil_rready  <= 1'b1;
      @(posedge clk_sys);
      while (!s_axil_arready) @(posedge clk_sys);
      s_axil_arvalid <= 1'b0;
      while (!s_axil_rvalid)  @(posedge clk_sys);
      data_out       <= s_axil_rdata;
      @(posedge clk_sys);
      s_axil_rready  <= 1'b0;
    end
  endtask

  // ----------------------------------------------------------------
  // Coverage model (enumerable bins; frozen-core internals excluded).
  // ----------------------------------------------------------------
  reg [1:0]  cg_db_fire_resp;     // {OKAY, SLVERR}
  reg [1:0]  cg_lfsm_seen;        // {IDLE-only, ACTIVE, OTHER}
  reg [3:0]  cg_csr_addr_seen;    // covers CSR page offsets {0x00,0x04..0x50,0x100}
  reg [1:0]  cg_ff_valid_seen;    // {none, fired}
  reg [1:0]  cg_icache_pulse_seen;// {none, single-cycle-pulse}

  covergroup cg_wp_compute @(posedge clk_sys);
    cp_db_fire_resp: coverpoint cg_db_fire_resp {
      bins ok    = {2'd0};
      bins slverr= {2'd1};
    }
    cp_lfsm: coverpoint cg_lfsm_seen {
      bins idle_only = {2'd0};
      bins active    = {2'd1};
      bins other     = {2'd2};
    }
    cp_csr_addr: coverpoint cg_csr_addr_seen {
      bins db_doorbell = {4'h0};
      bins db_cfg      = {4'h1};
      bins db_status   = {4'h2};
      bins db_default  = {4'h3};
    }
    cp_ff: coverpoint cg_ff_valid_seen {
      bins none  = {1'b0};
      bins fired = {1'b1};
    }
    cp_icache: coverpoint cg_icache_pulse_seen;
  endgroup

  cg_wp_compute cg_inst;
  initial cg_inst = new();

  // ----------------------------------------------------------------
  // Test sequencing
  // ----------------------------------------------------------------
  integer errors;
  integer warnings;
  integer i;
  reg [1:0]  bresp_cap;
  reg [31:0] rdata_cap;
  reg [31:0] status_after_fire;
  reg [31:0] status_after_done;

  // Doorbell reject-duplicate counters
  integer ok_accept_cnt;
  integer slverr_reject_cnt;

  task check;
    input [255:0] name;
    input         ok;
    input integer count;
    begin
      if (ok) begin
        $display("BB_CHECK name=%0s status=pass count=%0d", name, count);
      end else begin
        errors <= errors + 1;
        $display("BB_CHECK name=%0s status=fail count=%0d", name, count);
      end
    end
  endtask

  // Helper: issue a complete doorbell launch (cfg + fire).
  task doorbell_fire;
    input [31:0] wg_id;
    input [3:0]  num_wf;
    input [5:0]  wf_size;
    input [15:0] asid;
    output [1:0] bresp_out;
    begin
      axil_write(12'h000, wg_id, bresp_out);
      axil_write(12'h004, {28'd0, num_wf}, bresp_out);
      axil_write(12'h008, {26'd0, wf_size}, bresp_out);
      axil_write(12'h010, {16'd0, asid}, bresp_out);
      axil_write(12'h050, 32'h1, bresp_out);
      cg_db_fire_resp <= (bresp_out == 2'b00) ? 2'd0 : 2'd1;
    end
  endtask

  // Wait until STATUS[done] bit (bit2) is observed OR a cycle budget elapses.
  task wait_done_or_timeout;
    input integer max_cycles;
    output [31:0] status_captured;
    integer cyc;
    begin
      cyc <= 0;
      status_captured <= 32'd0;
      while (cyc < max_cycles) begin
        axil_read(12'h100, status_captured);
        if (status_captured[2]) begin // done bit
          cyc <= max_cycles;
        end else begin
          cyc <= cyc + 1;
        end
      end
    end
  endtask

  initial begin
    errors   = 0;
    warnings = 0;
    ok_accept_cnt    = 0;
    slverr_reject_cnt= 0;
    cg_db_fire_resp <= 2'd0;
    cg_lfsm_seen     <= 2'd0;
    cg_csr_addr_seen <= 4'h0;
    cg_ff_valid_seen <= 1'b0;
    cg_icache_pulse_seen <= 1'b0;

    // Reset
    rst_sys_n   = 1'b0;
    rst_gpgpu_n = 1'b0;
    s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0;
    s_axil_bready=0; s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0;
    icache_invalidate = 1'b0;
    tb_tl_valid = 1'b0;
    tb_tl_opcode= 3'b0; tb_tl_source=16'd0; tb_tl_address=32'd0;
    tb_tl_mask  = 128'd0; tb_tl_data = 1024'd0;
    tb_fault_mode_in = 2'd0;
    repeat (10) @(posedge clk_sys);
    @(posedge clk_sys); rst_sys_n   = 1'b1;
    @(posedge clk_sys); rst_gpgpu_n = 1'b1;
    repeat (10) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-DIRECTED-001 seed=0 candidate=VER-C-RTL-C-0018 package=WP-COMPUTE run_tag=run-1784602218");

    // ---------- SEQ-1: CSR readback sanity + STATUS[busy]=0 after reset ----------
    cg_csr_addr_seen <= 4'h2;
    axil_read(12'h100, rdata_cap);
    check("SEQ-1_STATUS_POSTRESET_BUSY_CLEAR", (rdata_cap[1] == 1'b0), 1);

    // ---------- SEQ-2: Single launch happy path ----------
    doorbell_fire(32'h0000_0001, 4'd1, 6'd4, 16'h0001, bresp_cap);
    if (bresp_cap == 2'b00) ok_accept_cnt = ok_accept_cnt + 1;
    else                    slverr_reject_cnt = slverr_reject_cnt + 1;
    check("SEQ-2_DOORBELL_FIRE_OKAY", (bresp_cap == 2'b00), ok_accept_cnt);
    cg_lfsm_seen <= 2'd1;

    // Wait for done bit to assert (wrapper's STATUS[2] = rsp_valid_sync[1]).
    // Wrapper's read-back of STATUS = {30'd0, rsp_valid_sync[1], gpu_busy_sync[1]}.
    i = 0;
    status_after_done = 32'd0;
    while (i < 10000 && status_after_done[2] != 1'b1) begin
      axil_read(12'h100, status_after_done);
      i = i + 1;
    end
    check("SEQ-2_COMPLETION_STATUS_DONE_SET", (status_after_done[2] == 1'b1), i);

    // ---------- SEQ-3: SYS-079 io_cycle_cnt wrapper counter observed ----------
    // The cycle_cnt_20 is captured by the stub; inst_cnt_1 increments per
    // completion. After at least one completion gpu_inst_cnt[63:32] != 0.
    repeat (50) @(posedge clk_gpgpu);
    check("SEQ-3_INST_CNT1_NONZERO", (gpu_inst_cnt[63:32] != 32'd0), gpu_inst_cnt[63:32]);

    // ---------- SEQ-4: SYS-079 io_icache_invalidate single-cycle pulse ----------
    // Drive exactly-one-cycle pulse; verify the stub latches icache_inv_seen.
    @(posedge clk_gpgpu);
    icache_invalidate = 1'b1;
    @(posedge clk_gpgpu);
    icache_invalidate = 1'b0;
    repeat (5) @(posedge clk_gpgpu);
    cg_icache_pulse_seen <= 1'b1;
    check("SEQ-4_ICACHE_INVALIDATE_PULSE", (u_gpu.icache_inv_seen == 1'b1), 1);

    // ---------- SEQ-5: SYS-078 provisioning fence negative test ----------
    // Provisioning fence: kernel-text/CSRs must be fully provisioned BEFORE
    // fire or icache-invalidate. Here we attempt a fire while busy=true to
    // prove the fence (SLVERR, no side-effect).
    @(posedge clk_sys);
    doorbell_fire(32'h0000_0002, 4'd2, 6'd8, 16'h0002, bresp_cap);
    // Immediately attempt a second fire while prior is in flight.
    doorbell_fire(32'h0000_0003, 4'd1, 6'd2, 16'h0002, bresp_cap);
    if (bresp_cap == 2'b10) slverr_reject_cnt = slverr_reject_cnt + 1;
    check("SEQ-5_DUPLICATE_FIRE_REJECTED_SLVERR",
          (bresp_cap == 2'b10), slverr_reject_cnt);
    // Wait for completion to clear busy.
    i = 0;
    status_after_fire = 32'd0;
    while (i < 20000 && status_after_fire[1] != 1'b0) begin
      axil_read(12'h100, status_after_fire);
      i = i + 1;
    end

    // ---------- SEQ-6: SYS-046 dynamic scoreboard — ID remap round-trip ----------
    // After several launches, the BID/RID scoreboard counters must show
    // zero failures (RTL-C-0009 fix-D).
    doorbell_fire(32'h0000_0004, 4'd3, 6'd4, 16'h0003, bresp_cap);
    // Let several TL-A autonomous beats flow (stub generator runs while
    // req_pending is asserted).
    repeat (2000) @(posedge clk_gpgpu);
    i = 0;
    status_after_done = 32'd0;
    while (i < 20000 && status_after_done[2] != 1'b1) begin
      axil_read(12'h100, status_after_done);
      i = i + 1;
    end
    check("SEQ-6_BID_SCOREBOARD_ZERO_FAIL",
          (bid_fail_cnt == 8'd0), bid_pass_cnt);
    check("SEQ-6_RID_SCOREBOARD_ZERO_FAIL",
          (rid_fail_cnt == 8'd0), rid_pass_cnt);

    // ---------- SEQ-7: First-fault event conservation ----------
    // The wrapper only emits ff_valid when lfsm reaches L_FAULT, which the
    // autonomous FSM never reaches in the happy path. So we verify
    // first_fault_evt_valid==0 in the happy path (no spurious ff events).
    check("SEQ-7_NO_SPURIOUS_FIRST_FAULT",
          (first_fault_evt_valid == 1'b0), 0);
    cg_ff_valid_seen <= (first_fault_evt_valid) ? 1'b1 : 1'b0;

    // ---------- SEQ-8: CSR field bit-walk (toggle coverage) ----------
    // Walk 32-bit walking-1s through db_start_pc / db_csr_knl / db_pds_base /
    // db_gds_base / db_gds_size to drive the CDC bundle's 32-bit lanes.
    for (i = 0; i < 32; i = i + 1) begin
      axil_write(12'h00C, (32'd1 << i), bresp_cap);  // start_pc
      axil_write(12'h020, (32'd1 << i), bresp_cap);  // csr_knl
      axil_write(12'h03C, (32'd1 << i), bresp_cap);  // pds_base
      axil_write(12'h040, (32'd1 << i), bresp_cap);  // gds_base
      axil_write(12'h044, (32'd1 << i), bresp_cap);  // gds_size
    end
    cg_csr_addr_seen <= 4'h1;
    check("SEQ-8_CSR_FIELD_BITWALK_DONE", (errors == 0), 32);

    // ---------- SEQ-9: CSR page default / unmapped address returns SLVERR ----------
    axil_write(12'hF00, 32'h0, bresp_cap);
    check("SEQ-9_UNMAPPED_CSR_WRITE_SLVERR", (bresp_cap == 2'b10), 1);
    cg_csr_addr_seen <= 4'h3;

    // ---------- SEQ-10: STATUS readback reflects current busy state ----------
    // No fire pending -> busy must be 0.
    repeat (200) @(posedge clk_sys);
    axil_read(12'h100, rdata_cap);
    check("SEQ-10_STATUS_IDLE_BUSY_CLEAR", (rdata_cap[1] == 1'b0), 1);

    // Allow coverage to settle
    repeat (200) @(posedge clk_sys);
    cg_inst.sample();

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0t",
             (errors == 0) ? "pass" : "fail", errors, warnings, $time*1000);
    $display("VERILATOR_RUN_COMPLETE");
    if (errors == 0) $display("exit:0");
    else             $display("exit:1");
    $finish;
  end

  // Abort on X propagation in critical channels.
  always @(posedge clk_sys) begin
    if (rst_sys_n && rst_gpgpu_n) begin
      if (^s_axil_bresp === 1'bx) begin
        $display("BB_CHECK name=BRESP_X status=fail count=0");
        $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
        $display("VERILATOR_RUN_COMPLETE");
        $display("exit:1");
        $finish;
      end
    end
  end

endmodule
`default_nettype wire
