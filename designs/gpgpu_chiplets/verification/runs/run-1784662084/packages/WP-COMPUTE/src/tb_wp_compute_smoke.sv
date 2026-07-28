// tb_wp_compute_smoke.sv -- WP-COMPUTE smoke / self-test TB
//
// Minimal build-proof + marker-fire test. Used by Step 4 of the test-author
// worker to confirm the package compiles and emits BB_TEST_BEGIN/CHECK/END
// markers on a tiny stimulus. NOT a coverage driver.
//
// Watchdog: 20000 clk_sys cycles. test_id: WP-COMPUTE-SMOKE-000 (directed).
`default_nettype none
`timescale 1ns/1ps

module tb_wp_compute_smoke;
  reg clk_sys, clk_gpgpu, rst_sys_n, rst_gpgpu_n;
  initial clk_sys = 0;  always #2.0 clk_sys = ~clk_sys;
  initial clk_gpgpu = 0; always #1.0 clk_gpgpu = ~clk_gpgpu;

  integer watchdog_cnt; initial watchdog_cnt = 0;
  always @(posedge clk_sys) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 20000) begin
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $display("VERILATOR_RUN_COMPLETE");
      $display("exit:1");
      $finish;
    end
  end

  reg  [11:0] s_axil_awaddr; reg s_axil_awvalid; wire s_axil_awready;
  reg  [31:0] s_axil_wdata;  reg [3:0] s_axil_wstrb; reg s_axil_wvalid; wire s_axil_wready;
  wire [1:0]  s_axil_bresp;  wire s_axil_bvalid; reg s_axil_bready;
  reg  [11:0] s_axil_araddr; reg s_axil_arvalid; wire s_axil_arready;
  wire [31:0] s_axil_rdata;  wire [1:0] s_axil_rresp; wire s_axil_rvalid; reg s_axil_rready;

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

  // Trivial responder
  reg [7:0] exp_aw, exp_ar;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      m_axi_awready<=1; m_axi_wready<=1;
      m_axi_bvalid<=0; m_axi_bid<=0; m_axi_bresp<=0;
      m_axi_arready<=1; m_axi_rvalid<=0;
      m_axi_rid<=0; m_axi_rdata<=0; m_axi_rresp<=0; m_axi_rlast<=1;
      exp_aw<=0; exp_ar<=0;
    end else begin
      if (m_axi_awvalid && m_axi_awready) exp_aw <= m_axi_awid;
      if (m_axi_arvalid && m_axi_arready) exp_ar <= m_axi_arid;
      if (!m_axi_bvalid && m_axi_awvalid && m_axi_awready) begin
        m_axi_bvalid<=1; m_axi_bid<=m_axi_awid; m_axi_bresp<=2'b00;
      end
      if (m_axi_bvalid && m_axi_bready) m_axi_bvalid<=0;
      if (!m_axi_rvalid && m_axi_arvalid && m_axi_arready) begin
        m_axi_rvalid<=1; m_axi_rid<=m_axi_arid; m_axi_rresp<=2'b00; m_axi_rlast<=1;
        m_axi_rdata <= {128{m_axi_arid}};
      end
      if (m_axi_rvalid && m_axi_rready) m_axi_rvalid<=0;
    end
  end

  reg         tb_tl_valid; reg [2:0] tb_tl_opcode; reg [15:0] tb_tl_source;
  reg  [31:0] tb_tl_address; reg [127:0] tb_tl_mask; reg [1023:0] tb_tl_data;
  reg  [1:0]  tb_fault_mode_in; wire [11:0] tl_seq_o;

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

  task axil_write;
    input [11:0] addr; input [31:0] data; output [1:0] bresp_out;
    begin
      @(posedge clk_sys);
      s_axil_awaddr<=addr; s_axil_awvalid<=1; s_axil_wdata<=data;
      s_axil_wstrb<=4'hF; s_axil_wvalid<=1; s_axil_bready<=1;
      @(posedge clk_sys);
      while (!s_axil_awready) @(posedge clk_sys);
      s_axil_awvalid<=0;
      while (!s_axil_wready)  @(posedge clk_sys);
      s_axil_wvalid<=0;
      while (!s_axil_bvalid)  @(posedge clk_sys);
      bresp_out<=s_axil_bresp;
      @(posedge clk_sys);
      s_axil_bready<=0;
    end
  endtask

  task axil_read;
    input [11:0] addr; output [31:0] data_out;
    begin
      @(posedge clk_sys);
      s_axil_araddr<=addr; s_axil_arvalid<=1; s_axil_rready<=1;
      @(posedge clk_sys);
      while (!s_axil_arready) @(posedge clk_sys);
      s_axil_arvalid<=0;
      while (!s_axil_rvalid)  @(posedge clk_sys);
      data_out<=s_axil_rdata;
      @(posedge clk_sys);
      s_axil_rready<=0;
    end
  endtask

  integer errors; reg [1:0] bresp_cap; reg [31:0] rdata_cap;
  initial begin
    errors=0;
    rst_sys_n=0; rst_gpgpu_n=0;
    s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0;
    s_axil_bready=0; s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0;
    icache_invalidate=0;
    tb_tl_valid=0; tb_tl_opcode=0; tb_tl_source=0; tb_tl_address=0;
    tb_tl_mask=0; tb_tl_data=0; tb_fault_mode_in=0;
    repeat (8) @(posedge clk_sys);
    @(posedge clk_sys); rst_sys_n=1;
    @(posedge clk_sys); rst_gpgpu_n=1;
    repeat (8) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-SMOKE-000 seed=0 candidate=VER-C-RTL-C-0018 package=WP-COMPUTE run_tag=run-1784602218");

    axil_read(12'h100, rdata_cap);
    if (rdata_cap[1] === 1'b0)
      $display("BB_CHECK name=SMOKE_STATUS_POSTRESET status=pass count=1");
    else begin
      errors=errors+1;
      $display("BB_CHECK name=SMOKE_STATUS_POSTRESET status=fail count=1");
    end

    axil_write(12'h000, 32'hAAAA, bresp_cap);
    axil_write(12'h004, 32'h1, bresp_cap);
    axil_write(12'h050, 32'h1, bresp_cap);
    if (bresp_cap == 2'b00)
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=pass count=1");
    else begin
      errors=errors+1;
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=fail count=1");
    end

    // Wait a bounded number of cycles and end (smoke does not require done).
    repeat (2000) @(posedge clk_sys);

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors==0)?"pass":"fail", errors, $time*1000);
    $display("VERILATOR_RUN_COMPLETE");
    if (errors==0) $display("exit:0");
    else           $display("exit:1");
    $finish;
  end
endmodule
`default_nettype wire
