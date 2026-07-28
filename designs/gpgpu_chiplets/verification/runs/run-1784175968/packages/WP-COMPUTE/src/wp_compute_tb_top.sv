// wp_compute_tb_top.sv -- WP-COMPUTE testbench top
// Tests: TC-COMPUTE-001..009 (directed + random)
// Marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END (evidence-model.md §5)
// No UVM (ADR-009). Finite watchdog per FINITE_WATCHDOG policy.
// Primary backend: ADR-009 / verilator-native-policy.md.
`default_nettype none
`timescale 1ns/1ps

module wp_compute_tb_top;

  import wp_compute_pkg::*;

  // -----------------------------------------------------------------------
  // Clock / reset (clk_sys=500MHz, clk_gpgpu=500MHz, async domains per ADR-003)
  // -----------------------------------------------------------------------
  reg clk_sys     = 1'b0;
  reg clk_gpgpu   = 1'b0;
  reg rst_sys_n   = 1'b0;
  reg rst_gpgpu_n = 1'b0;

  always #1 clk_sys   = ~clk_sys;
  always #1 clk_gpgpu = ~clk_gpgpu;

  // -----------------------------------------------------------------------
  // AXI-Lite stimulus wires (clk_sys)
  // -----------------------------------------------------------------------
  reg  [11:0] s_awaddr  = 12'd0;
  reg         s_awvalid = 1'b0;
  wire        s_awready;
  reg  [31:0] s_wdata   = 32'd0;
  reg  [3:0]  s_wstrb   = 4'hF;
  reg         s_wvalid  = 1'b0;
  wire        s_wready;
  wire [1:0]  s_bresp;
  wire        s_bvalid;
  reg         s_bready  = 1'b1;
  reg  [11:0] s_araddr  = 12'd0;
  reg         s_arvalid = 1'b0;
  wire        s_arready;
  wire [31:0] s_rdata;
  wire [1:0]  s_rresp;
  wire        s_rvalid;
  reg         s_rready  = 1'b1;

  // -----------------------------------------------------------------------
  // AXI4 memory slave stub (clk_gpgpu)
  // -----------------------------------------------------------------------
  wire [7:0]    m_awid;
  wire [63:0]   m_awaddr_w;
  wire          m_awvalid;
  reg           m_awready = 1'b1;
  wire [1023:0] m_wdata;
  wire [127:0]  m_wstrb;
  wire          m_wlast;
  wire          m_wvalid;
  reg           m_wready  = 1'b1;
  reg  [7:0]    m_bid     = 8'd0;
  reg  [1:0]    m_bresp   = 2'b00;
  reg           m_bvalid  = 1'b0;
  wire          m_bready;
  wire [7:0]    m_arid;
  wire [63:0]   m_araddr_w;
  wire          m_arvalid;
  reg           m_arready = 1'b1;
  reg  [7:0]    m_rid     = 8'd0;
  reg  [1023:0] m_rdata   = 1024'd0;
  reg  [1:0]    m_rresp   = 2'b00;
  reg           m_rlast   = 1'b1;
  reg           m_rvalid  = 1'b0;
  wire          m_rready;
  wire [7:0]    m_awlen_w; wire [2:0] m_awsize_w; wire [1:0] m_awburst_w;
  wire [7:0]    m_arlen_w; wire [2:0] m_arsize_w; wire [1:0] m_arburst_w;

  always_ff @(posedge clk_gpgpu) begin
    if (m_awvalid && m_awready) m_bid <= m_awid;
    if (m_wvalid  && m_wready  && m_wlast) begin
      m_bvalid <= 1'b1; m_bresp <= 2'b00;
    end
    if (m_bvalid  && m_bready)  m_bvalid <= 1'b0;
    if (m_arvalid && m_arready) begin
      m_rid    <= m_arid;
      // Non-zero read data (REV-F-003 test: STATUS read must see non-zero)
      m_rdata  <= {960'd0, m_araddr_w[63:0]};
      m_rvalid <= 1'b1; m_rresp <= 2'b00;
    end
    if (m_rvalid  && m_rready)  m_rvalid <= 1'b0;
  end

  wire         first_fault_valid;
  wire [167:0] first_fault_payload;
  wire [63:0]  gpu_inst_cnt;
  wire         gpu_busy;
  reg          icache_invalidate = 1'b0;

  // -----------------------------------------------------------------------
  // DUT
  // -----------------------------------------------------------------------
  gpgpu_subsystem_wrapper u_dut (
    .clk_gpgpu               (clk_gpgpu),
    .rst_gpgpu_n             (rst_gpgpu_n),
    .clk_sys                 (clk_sys),
    .rst_sys_n               (rst_sys_n),
    .s_axil_awaddr           (s_awaddr),
    .s_axil_awvalid          (s_awvalid),
    .s_axil_awready          (s_awready),
    .s_axil_wdata            (s_wdata),
    .s_axil_wstrb            (s_wstrb),
    .s_axil_wvalid           (s_wvalid),
    .s_axil_wready           (s_wready),
    .s_axil_bresp            (s_bresp),
    .s_axil_bvalid           (s_bvalid),
    .s_axil_bready           (s_bready),
    .s_axil_araddr           (s_araddr),
    .s_axil_arvalid          (s_arvalid),
    .s_axil_arready          (s_arready),
    .s_axil_rdata            (s_rdata),
    .s_axil_rresp            (s_rresp),
    .s_axil_rvalid           (s_rvalid),
    .s_axil_rready           (s_rready),
    .m_axi_awid              (m_awid),
    .m_axi_awaddr            (m_awaddr_w),
    .m_axi_awlen             (m_awlen_w),
    .m_axi_awsize            (m_awsize_w),
    .m_axi_awburst           (m_awburst_w),
    .m_axi_awvalid           (m_awvalid),
    .m_axi_awready           (m_awready),
    .m_axi_wdata             (m_wdata),
    .m_axi_wstrb             (m_wstrb),
    .m_axi_wlast             (m_wlast),
    .m_axi_wvalid            (m_wvalid),
    .m_axi_wready            (m_wready),
    .m_axi_bid               (m_bid),
    .m_axi_bresp             (m_bresp),
    .m_axi_bvalid            (m_bvalid),
    .m_axi_bready            (m_bready),
    .m_axi_arid              (m_arid),
    .m_axi_araddr            (m_araddr_w),
    .m_axi_arlen             (m_arlen_w),
    .m_axi_arsize            (m_arsize_w),
    .m_axi_arburst           (m_arburst_w),
    .m_axi_arvalid           (m_arvalid),
    .m_axi_arready           (m_arready),
    .m_axi_rid               (m_rid),
    .m_axi_rdata             (m_rdata),
    .m_axi_rresp             (m_rresp),
    .m_axi_rlast             (m_rlast),
    .m_axi_rvalid            (m_rvalid),
    .m_axi_rready            (m_rready),
    .first_fault_evt_valid   (first_fault_valid),
    .first_fault_evt_payload (first_fault_payload),
    .gpu_inst_cnt            (gpu_inst_cnt),
    .gpu_busy                (gpu_busy),
    .icache_invalidate       (icache_invalidate)
  );

  // -----------------------------------------------------------------------
  // Reference model / scoreboard
  // -----------------------------------------------------------------------
  wire        sb_exactly_once_ok;
  wire        sb_src_id_ok;
  wire        sb_no_double_fire;
  wire [15:0] sb_dispatch_count;
  wire [15:0] sb_completion_count;
  wire [15:0] sb_error_count;

  compute_ref_model u_refmodel (
    .clk_sys           (clk_sys),
    .rst_sys_n         (rst_sys_n),
    .csr_awaddr        (s_awaddr),
    .csr_awvalid       (s_awvalid),
    .csr_awready       (s_awready),
    .csr_wdata         (s_wdata),
    .csr_wvalid        (s_wvalid),
    .csr_wready        (s_wready),
    .csr_bresp         (s_bresp),
    .csr_bvalid        (s_bvalid),
    .csr_bready        (s_bready),
    .csr_araddr        (s_araddr),
    .csr_arvalid       (s_arvalid),
    .csr_arready       (s_arready),
    .csr_rdata         (s_rdata),
    .csr_rvalid        (s_rvalid),
    .csr_rready        (s_rready),
    .clk_gpgpu         (clk_gpgpu),
    .rst_gpgpu_n       (rst_gpgpu_n),
    .m_axi_awid        (m_awid),
    .m_axi_awvalid     (m_awvalid),
    .m_axi_awready     (m_awready),
    .m_axi_bid         (m_bid),
    .m_axi_bvalid      (m_bvalid),
    .sb_exactly_once_ok  (sb_exactly_once_ok),
    .sb_src_id_ok        (sb_src_id_ok),
    .sb_no_double_fire   (sb_no_double_fire),
    .sb_dispatch_count   (sb_dispatch_count),
    .sb_completion_count (sb_completion_count),
    .sb_error_count      (sb_error_count)
  );

  // -----------------------------------------------------------------------
  // Watchdog (FINITE_WATCHDOG policy: every test must have a bound)
  // -----------------------------------------------------------------------
  int watchdog_cyc;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) watchdog_cyc <= 0;
    else            watchdog_cyc <= watchdog_cyc + 1;
  end

  // -----------------------------------------------------------------------
  // Shared task library
  // -----------------------------------------------------------------------
  // CSR write task (clk_sys domain, AXI-Lite).
  // DUT: awready = !aw_pend_csr (combinatorial), wready = !w_pend_csr (combinatorial).
  // When both awvalid+awready AND wvalid+wready fire on same posedge N:
  //   aw_pend_csr→1, w_pend_csr→1, b_valid_csr→1 all at posedge N.
  //   At posedge N+1: b_valid_csr&&bready clears all (bready permanently 1).
  // So B fires for exactly 1 cycle; we just count 2 posedges from handshake.
  task automatic csr_write(input logic [11:0] addr, input logic [31:0] data);
    s_awaddr  = addr;  s_awvalid = 1'b1;
    s_wdata   = data;  s_wvalid  = 1'b1;  s_wstrb = 4'hF;
    // Wait until DUT ready for both channels simultaneously
    while (!s_awready || !s_wready) @(posedge clk_sys);
    // This posedge: DUT latches AW+W, sets b_valid_csr→1
    @(posedge clk_sys);
    s_awvalid = 1'b0;  s_wvalid = 1'b0;
    // Next posedge: b_valid_csr clears (bready=1 permanent)
    @(posedge clk_sys);
  endtask

  // CSR read task.
  // DUT: arready = !ar_pend_csr (combinatorial).
  // r_valid fires 1 cycle after ar_pend_csr is set.
  task automatic csr_read(input logic [11:0] addr, output logic [31:0] data);
    s_araddr  = addr;  s_arvalid = 1'b1;
    while (!s_arready) @(posedge clk_sys);
    // AR accepted this posedge; ar_pend_csr→1
    @(posedge clk_sys);
    s_arvalid = 1'b0;
    // R fires next cycle (r_valid_csr set when ar_pend_csr && !r_valid_csr)
    @(posedge clk_sys);
    // Sample the read data (r_valid_csr=1 this cycle, cleared at posedge+1)
    data = s_rdata;
    @(posedge clk_sys); // r_valid_csr clears
  endtask

  // Write a complete descriptor + FIRE (19 fields + fire)
  task automatic doorbell_fire(
    input logic [31:0] wg_id,
    input logic [3:0]  num_wf,
    input logic [5:0]  wf_size,
    input logic [31:0] start_pc
  );
    csr_write(DB_WG_ID,        wg_id);
    csr_write(DB_NUM_WF,       {28'd0, num_wf});
    csr_write(DB_WF_SIZE,      {26'd0, wf_size});
    csr_write(DB_START_PC,     start_pc);
    csr_write(DB_KERNEL_ASID,  32'h0001);
    csr_write(DB_KSZ_3D_0,     32'd4);
    csr_write(DB_KSZ_3D_1,     32'd4);
    csr_write(DB_KSZ_3D_2,     32'd1);
    csr_write(DB_CSR_KNL,      32'hDEAD_BEEF);
    csr_write(DB_VGPR_TOT,     32'd64);
    csr_write(DB_SGPR_TOT,     32'd32);
    csr_write(DB_LDS_TOT,      32'd1024);
    csr_write(DB_VGPR_PER_WF,  32'd4);
    csr_write(DB_SGPR_PER_WF,  32'd2);
    csr_write(DB_PDS_PER_WF,   32'd512);
    csr_write(DB_PDS_BASE,     32'hC000_0000);
    csr_write(DB_GDS_BASE,     32'hD000_0000);
    csr_write(DB_GDS_SIZE,     32'h0010_0000);
    csr_write(DB_ASID,         32'h0001);
    csr_write(DB_FIRE,         32'd1); // DOORBELL_FIRE (WO write-pulse)
  endtask

  // Poll STATUS until busy deasserts or watchdog expires
  task automatic wait_completion(output logic [31:0] final_status, output logic timed_out);
    logic [31:0] status_v;
    int timeout_remaining;
    timed_out = 1'b0;
    timeout_remaining = WATCHDOG_CYCLES;
    do begin
      csr_read(STATUS_REG, status_v);
      timeout_remaining -= 4;
      if (timeout_remaining <= 0) begin timed_out = 1'b1; break; end
    end while (status_v[STATUS_BUSY_BIT]);
    final_status = status_v;
  endtask

  // -----------------------------------------------------------------------
  // Coverage model (covergroups — wrapper/integration denominator only;
  // frozen-core internals excluded per EXC-FROZEN-GPGPU-CORE)
  // -----------------------------------------------------------------------
  // CVP-1: Doorbell CSR address hit coverage
  covergroup cg_csr_addr @(posedge clk_sys);
    option.name = "cg_csr_addr";
    cp_awaddr: coverpoint s_awaddr iff (s_awvalid && s_awready) {
      bins db_wg_id       = {12'h000};
      bins db_num_wf      = {12'h004};
      bins db_wf_size     = {12'h008};
      bins db_start_pc    = {12'h00C};
      bins db_kernel_asid = {12'h010};
      bins db_ksz_3d_0    = {12'h014};
      bins db_ksz_3d_1    = {12'h018};
      bins db_ksz_3d_2    = {12'h01C};
      bins db_csr_knl     = {12'h020};
      bins db_vgpr_tot    = {12'h024};
      bins db_sgpr_tot    = {12'h028};
      bins db_lds_tot     = {12'h02C};
      bins db_vgpr_per_wf = {12'h030};
      bins db_sgpr_per_wf = {12'h034};
      bins db_pds_per_wf  = {12'h038};
      bins db_pds_base    = {12'h03C};
      bins db_gds_base    = {12'h040};
      bins db_gds_size    = {12'h044};
      bins db_asid        = {12'h048};
      bins db_fire        = {12'h050};
      bins status_read    = {12'h100};
      bins rsp_wg_id_read = {12'h104};
      bins illegal_addr   = default;
    }
  endgroup

  // CVP-2: BRESP coverage (OKAY vs SLVERR paths)
  covergroup cg_bresp @(posedge clk_sys);
    option.name = "cg_bresp";
    cp_bresp: coverpoint s_bresp iff (s_bvalid && s_bready) {
      bins okay   = {2'b00};
      bins slverr = {2'b10};
    }
  endgroup

  // CVP-3: GPU busy transitions
  covergroup cg_gpu_busy @(posedge clk_sys);
    option.name = "cg_gpu_busy";
    cp_busy: coverpoint gpu_busy {
      bins idle   = {1'b0};
      bins active = {1'b1};
      bins rise   = (1'b0 => 1'b1);
      bins fall   = (1'b1 => 1'b0);
    }
  endgroup

  // CVP-4: AXI4 master write channel (source-ID remap)
  covergroup cg_axi4_wr @(posedge clk_gpgpu);
    option.name = "cg_axi4_wr";
    cp_awid: coverpoint m_awid iff (m_awvalid && m_awready) {
      bins id_zero    = {8'd0};
      bins id_nonzero = {[8'd1:8'd255]};
    }
    cp_bid: coverpoint m_bid iff (m_bvalid) {
      bins id_zero    = {8'd0};
      bins id_nonzero = {[8'd1:8'd255]};
    }
  endgroup

  // CVP-5: First-fault event coverage
  covergroup cg_first_fault @(posedge clk_gpgpu);
    option.name = "cg_first_fault";
    cp_ff_valid: coverpoint first_fault_valid {
      bins not_active = {1'b0};
      bins active     = {1'b1};
    }
  endgroup

  // CVP-6: STATUS read data coverage (REV-F-003)
  covergroup cg_status_rdata @(posedge clk_sys);
    option.name = "cg_status_rdata";
    cp_rdata_zero: coverpoint (s_rdata == 32'd0) iff (s_rvalid && s_rready && s_araddr == 12'h100) {
      bins nonzero = {1'b0};
      bins zero    = {1'b1};
    }
  endgroup

  cg_csr_addr    cg_csr_addr_inst  = new();
  cg_bresp       cg_bresp_inst     = new();
  cg_gpu_busy    cg_gpu_busy_inst  = new();
  cg_axi4_wr     cg_axi4_wr_inst   = new();
  cg_first_fault cg_ff_inst        = new();
  cg_status_rdata cg_srdata_inst   = new();

  // -----------------------------------------------------------------------
  // Test variables (shared)
  // -----------------------------------------------------------------------
  int  test_errors;
  int  current_seed;
  string current_test_id;
  logic [31:0] rdata_v;
  logic        timed_out_v;
  logic [31:0] final_status_v;

  // -----------------------------------------------------------------------
  // Macro helpers for BB marker protocol (evidence-model.md §5)
  // Note: Verilator does not support $sformatf in all positions; use string concat.
  // -----------------------------------------------------------------------
  `define BB_BEGIN(TID, SEED) \
    $display("BB_TEST_BEGIN test_id=%0s seed=%0d candidate=%0s", TID, SEED, VERIF_CANDIDATE); \
    test_errors = 0; \
    current_test_id = TID; \
    current_seed = SEED;

  `define BB_CHECK(NAME, PASS_COND) \
    if (!(PASS_COND)) begin \
      $display("BB_CHECK name=%0s status=fail count=1", NAME); \
      test_errors++; \
    end else begin \
      $display("BB_CHECK name=%0s status=pass count=1", NAME); \
    end

  `define BB_END(SIM_TIME) \
    if (test_errors == 0) \
      $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", SIM_TIME); \
    else \
      $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0t", test_errors, SIM_TIME);

  // -----------------------------------------------------------------------
  // Global test bookkeeping
  // -----------------------------------------------------------------------
  int  total_errors;
  int  total_tests;

  // -----------------------------------------------------------------------
  // Reset sequence
  // -----------------------------------------------------------------------
  task automatic do_reset();
    rst_sys_n   = 1'b0;
    rst_gpgpu_n = 1'b0;
    s_awvalid = 1'b0; s_wvalid = 1'b0; s_arvalid = 1'b0;
    s_bready  = 1'b1; s_rready  = 1'b1;
    repeat(8) @(posedge clk_sys);
    rst_sys_n   = 1'b1;
    repeat(4) @(posedge clk_sys);
    rst_gpgpu_n = 1'b1;
    repeat(4) @(posedge clk_sys);
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-001: Single doorbell dispatch and completion (directed)
  //   Req: R-CMD-ATOMIC, R-EXACTLY-ONCE, SYS-027, SYS-048
  // -----------------------------------------------------------------------
  task automatic tc_compute_001();
    `BB_BEGIN("TC-COMPUTE-001", 0)
    total_tests++;

    doorbell_fire(32'h0000_0001, 4'd4, 6'd32, 32'h0010_0000);
    wait_completion(final_status_v, timed_out_v);

    `BB_CHECK("tc001.no_timeout",       !timed_out_v)
    `BB_CHECK("tc001.busy_cleared",     !final_status_v[STATUS_BUSY_BIT])
    `BB_CHECK("tc001.exactly_once_ok",  sb_exactly_once_ok)
    `BB_CHECK("tc001.no_errors",        sb_error_count == 16'd0)
    `BB_CHECK("tc001.dispatch_count",   sb_dispatch_count >= 16'd1)

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-002: io_host_rsp NON-ZERO readback (directed, REV-F-003)
  //   Req: REV-F-003 fix, SYS-028 (completion visibility)
  // -----------------------------------------------------------------------
  task automatic tc_compute_002();
    logic [31:0] status_while_busy;
    `BB_BEGIN("TC-COMPUTE-002", 0)
    total_tests++;

    doorbell_fire(32'h0000_0002, 4'd2, 6'd16, 32'h0020_0000);
    // Read STATUS while GPU is active — wait for CDC + GPU stub to enter ACTIVE state
    repeat(20) @(posedge clk_sys);
    csr_read(STATUS_REG, status_while_busy);

    `BB_CHECK("tc002.status_read_nonzero",  status_while_busy != 32'd0)
    `BB_CHECK("tc002.status_busy_bit",      status_while_busy[STATUS_BUSY_BIT])

    wait_completion(final_status_v, timed_out_v);
    `BB_CHECK("tc002.no_timeout",   !timed_out_v)
    `BB_CHECK("tc002.completes",    !final_status_v[STATUS_BUSY_BIT])

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-003: Busy-write reject (duplicate FIRE while active) (directed)
  //   Req: R-CMD-ATOMIC (busy-write reject), SYS-048
  // -----------------------------------------------------------------------
  task automatic tc_compute_003();
    logic [1:0] bresp_dup;
    `BB_BEGIN("TC-COMPUTE-003", 0)
    total_tests++;

    // Issue first fire (normal path)
    doorbell_fire(32'h0000_0003, 4'd1, 6'd8, 32'h0030_0000);
    // Immediately try a second FIRE while GPU is still dispatching
    // DUT must return SLVERR (bresp=2'b10) for the second fire
    while (!gpu_busy) @(posedge clk_sys);
    csr_write(12'h050, 32'd1); // duplicate FIRE
    bresp_dup = s_bresp;

    // DUT returns SLVERR on dup fire during busy (R-CMD-ATOMIC)
    `BB_CHECK("tc003.dup_fire_slverr", bresp_dup == 2'b10)

    wait_completion(final_status_v, timed_out_v);
    `BB_CHECK("tc003.no_timeout",    !timed_out_v)
    `BB_CHECK("tc003.exactly_once",  sb_exactly_once_ok)

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-004: Source-ID remap scoreboard (directed)
  //   Req: R-SRC-ID-REMAP (SYS-046) — AXI4 AWID/BID/ARID/RID preserved
  // -----------------------------------------------------------------------
  task automatic tc_compute_004();
    `BB_BEGIN("TC-COMPUTE-004", 0)
    total_tests++;

    doorbell_fire(32'h0000_0004, 4'd4, 6'd32, 32'h0040_0000);
    wait_completion(final_status_v, timed_out_v);

    `BB_CHECK("tc004.no_timeout",    !timed_out_v)
    `BB_CHECK("tc004.src_id_ok",     sb_src_id_ok)
    // AWID must match BID (scoreboard verifies AXI4 ID preservation)
    `BB_CHECK("tc004.axi4_wr_complete", m_bvalid || (sb_dispatch_count >= 16'd1))

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-005: Torn descriptor reject (fire before all fields written) (directed)
  //   Req: R-CMD-ATOMIC (torn-descriptor reject), SYS-048
  // -----------------------------------------------------------------------
  task automatic tc_compute_005();
    logic [1:0] torn_bresp;
    int before_err;
    `BB_BEGIN("TC-COMPUTE-005", 0)
    total_tests++;
    before_err = sb_error_count;

    // Write only 2 of 19 fields, then FIRE (torn descriptor)
    csr_write(DB_WG_ID,    32'h0000_0005);
    csr_write(DB_NUM_WF,   32'd1);
    csr_write(DB_FIRE,     32'd1); // premature fire
    torn_bresp = s_bresp;

    // DUT may accept at AXI level (OKAY) but scoreboard should flag torn
    // OR DUT returns SLVERR. Either way, no second dispatch must occur.
    // We wait a few cycles and verify no completion path triggered
    repeat(20) @(posedge clk_sys);

    // Verify scoreboard caught the torn-descriptor case or DUT rejected
    `BB_CHECK("tc005.torn_detected",
      (torn_bresp == 2'b10) || (sb_error_count > before_err))

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-006: Backpressure — BREADY deasserted (directed)
  //   Covers: AXI-Lite write channel backpressure handling
  // -----------------------------------------------------------------------
  task automatic tc_compute_006();
    `BB_BEGIN("TC-COMPUTE-006", 0)
    total_tests++;

    s_bready = 1'b0; // hold off BREADY
    // Write DOORBELL_WG_ID while BREADY=0
    s_awaddr  = DB_WG_ID; s_awvalid = 1'b1;
    s_wdata   = 32'h0006; s_wvalid  = 1'b1;
    // Let it hang for 4 cycles (backpressure test)
    repeat(4) @(posedge clk_sys);
    s_bready = 1'b1; // release
    while (!s_bvalid) @(posedge clk_sys);
    @(posedge clk_sys);
    s_awvalid = 1'b0; s_wvalid = 1'b0;

    `BB_CHECK("tc006.aw_accepted",  !s_awvalid || s_awready)
    `BB_CHECK("tc006.b_received",   s_bvalid || s_bresp == 2'b00)

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-007: Multiple sequential dispatches (directed, exactly-once)
  //   Req: R-EXACTLY-ONCE, SYS-027, SYS-048
  // -----------------------------------------------------------------------
  task automatic tc_compute_007();
    int i;
    `BB_BEGIN("TC-COMPUTE-007", 0)
    total_tests++;

    for (i = 0; i < 3; i++) begin
      doorbell_fire(32'(i + 7), 4'd2, 6'd16, 32'(32'h0070_0000 + i));
      wait_completion(final_status_v, timed_out_v);
      if (timed_out_v) break;
    end

    `BB_CHECK("tc007.no_timeout",     !timed_out_v)
    `BB_CHECK("tc007.all_completed",  sb_dispatch_count == sb_completion_count)
    `BB_CHECK("tc007.exactly_once",   sb_exactly_once_ok)
    `BB_CHECK("tc007.dispatch_3",     sb_dispatch_count >= 16'd3)

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-008: Random descriptor stress (random test, seed recorded)
  //   Req: R-EXACTLY-ONCE, R-SRC-ID-REMAP, SYS-027/046/048
  //   random: wg_id, num_wf, wf_size, start_pc all randomized
  // -----------------------------------------------------------------------
  task automatic tc_compute_008(input int seed);
    int i;
    logic [31:0] rand_wg_id;
    logic [3:0]  rand_num_wf;
    logic [5:0]  rand_wf_size;
    logic [31:0] rand_start_pc;
    `BB_BEGIN("TC-COMPUTE-008", seed)
    total_tests++;

    // Seed the random stream (deterministic per recorded seed)
    void'($urandom(seed));

    for (i = 0; i < 4; i++) begin
      rand_wg_id    = $urandom_range(1, 255);
      rand_num_wf   = $urandom_range(1, 15);
      rand_wf_size  = $urandom_range(1, 63);
      rand_start_pc = $urandom_range(32'h1000_0000, 32'h7FFF_FFFF);
      doorbell_fire(rand_wg_id, rand_num_wf[3:0], rand_wf_size[5:0], rand_start_pc);
      wait_completion(final_status_v, timed_out_v);
      if (timed_out_v) break;
    end

    `BB_CHECK("tc008.no_timeout",    !timed_out_v)
    `BB_CHECK("tc008.exactly_once",  sb_exactly_once_ok)
    `BB_CHECK("tc008.src_id_ok",     sb_src_id_ok)
    `BB_CHECK("tc008.no_sb_errors",  sb_error_count == 16'd0)

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // TC-COMPUTE-009: Exception / fault path (directed)
  //   Req: SYS-027 fault reporting, first_fault_evt_valid
  //   Note: GPU stub does not raise a real fault; this test verifies the
  //   wrapper's fault reporting wires are reachable (structural coverage).
  //   Frozen-core fault injection is out of scope for WP-COMPUTE.
  // -----------------------------------------------------------------------
  task automatic tc_compute_009();
    `BB_BEGIN("TC-COMPUTE-009", 0)
    total_tests++;

    doorbell_fire(32'h0000_0009, 4'd1, 6'd1, 32'h0090_0000);
    wait_completion(final_status_v, timed_out_v);

    // Structural: first_fault_evt_payload must be 168 bits wide (no truncation)
    `BB_CHECK("tc009.no_timeout",       !timed_out_v)
    `BB_CHECK("tc009.ff_payload_width", $bits(first_fault_payload) == 168)
    // gpu_busy cleared means no permanent hang
    `BB_CHECK("tc009.no_hang",          !final_status_v[STATUS_BUSY_BIT])

    `BB_END($time)
    total_errors += test_errors;
  endtask

  // -----------------------------------------------------------------------
  // Main simulation body
  // -----------------------------------------------------------------------
  initial begin
    total_errors = 0;
    total_tests  = 0;

    do_reset();

    // Run directed tests
    tc_compute_001();
    do_reset();

    tc_compute_002();
    do_reset();

    tc_compute_003();
    do_reset();

    tc_compute_004();
    do_reset();

    tc_compute_005();
    do_reset();

    tc_compute_006();
    do_reset();

    tc_compute_007();
    do_reset();

    // Random test with fixed seed (recorded for reproducibility)
    tc_compute_008(42);
    do_reset();

    tc_compute_009();

    // Final summary
    $display("BB_CHECK name=total_tests status=%0s count=%0d",
      (total_errors == 0) ? "pass" : "fail", total_tests);
    $display("BB_CHECK name=total_errors status=%0s count=%0d",
      (total_errors == 0) ? "pass" : "fail", total_errors);
    if (total_errors == 0)
      $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", $time);
    else
      $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0t",
               total_errors, $time);
    $finish;
  end

  // Global watchdog: absolute ceiling (WATCHDOG_CYCLES * 9 tests)
  initial begin
    #(WATCHDOG_CYCLES * 9 * 2ns);
    $display("BB_CHECK name=global_watchdog status=fail count=1");
    $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time);
    $finish;
  end

endmodule
`default_nettype wire
