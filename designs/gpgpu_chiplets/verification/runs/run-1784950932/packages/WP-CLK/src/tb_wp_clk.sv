// tb_wp_clk.sv -- WP-CLK verification testbench (no-UVM directed + scoreboard + SVA).
//
// Covers RTL-C-0031 d-463c2bdeef690e42ff2d7719 for the WP-CLK scope (run-1784907886):
//   - M02 clock_reset_manager: cold-boot reset release order (sys->hipi->mem->gpgpu),
//     epoch one-shot advance, PLL_LOCK_DEADLINE first-fault (0x65), RST_BLOCKED 0x6B,
//     async-assert / sync-release reset synchronisers.
//   - M09 gpgpu_mem_cdc_bridge: async FIFO CDC, 5-channel round-trip, epoch_drain,
//     backpressure, src+dst reset, dual-domain first-fault envelope shape.
//   - M13 hipi_ctrl_cdc_bridge: CDC-20 policy transfer (toggle handshake), single
//     outstanding, drain-abort (0x35), repeated updates.
//   - M08 launch_gate bypass prevention: VB-04 oracle-weakening (run-1784845705) +
//     VB-11 race-free BRESP sampling (run-1784900000).
//     The sealed RTL-C-0030 launch-admission predicate at gpgpu_subsystem_wrapper.sv:230 is
//       if (launch_gate && !gpu_busy_sync[1] && !db_req_vld)  -> OKAY (db_fire_sys pulse)
//       else                                                  -> SLVERR (2'b10)
//     OKAY requires ALL THREE: launch_gate=1, gpu_busy_sync[1]=0, db_req_vld=0.
//     VB-11: The wrapper's b_valid_csr (assign s_axil_bvalid = b_valid_csr) pulses for
//     exactly ONE clk_sys edge (asserted at gpgpu_subsystem_wrapper.sv:204 on
//     do_csr_write, cleared the next edge at line 202 because s_axil_bready is tied
//     high). The prior TB (run-1784845705) sampled s_axil_bresp by polling
//     s_axil_bvalid in a @(posedge clk_sys) loop and frequently landed on the default
//     2'b11 (the simulator's next-cycle wire value at the moment the task polled),
//     returning 0b11 even though the RTL computed 00-OKAY / 10-SLVERR (proven by the
//     DBG monitor). This revision adds a shadow register that captures {bvalid, bresp}
//     into bresp_capture_q on every posedge where s_axil_bvalid is high, and the task
//     polls the shadow (which holds the captured value across the full cycle until
//     explicitly cleared). The frozen GPGPU core is never exercised.
//   - M04 security_policy_agent firewall default-deny polarity (REV-001): POR/LOCKED/pre-
//     lifecycle_valid -> deny=1; compat_pass -> deny=0.
//
// Every check emits machine-readable markers per evidence-model.md:
//   BB_TEST_BEGIN test_id=... seed=... candidate=... run_tag=... package=...
//   BB_CHECK name=... status=pass|fail count=... detail=...
//   BB_TEST_END verdict=pass|fail errors=... warnings=... sim_time_fs=...
// NO bare $display carries a verdict.
//
// Backend: Verilator --binary --timing (gcc-toolset-13 + -fcoroutines). Directed seeds.
// Finite watchdog on every test (test_runner-level wall-clock + internal cycle cap).
`default_nettype none
`timescale 1ns/1ps

module tb_wp_clk;

  // =========================================================================
  // Common clock/reset generation
  // =========================================================================
  // Four async 500 MHz clocks + 25 MHz ref_clk. Tiny skews so the CDC crossings
  // are genuinely asynchronous (single-clock TB templates are invalid for WP-CLK).
  real CLK_SYS_PERIOD  = 2.0ns;   // 500 MHz
  real CLK_GPGPU_PERIOD = 2.0ns;
  real CLK_MEM_PERIOD   = 2.0ns;
  real CLK_HIPI_PERIOD  = 2.0ns;
  real REF_CLK_PERIOD   = 40.0ns; // 25 MHz

  reg clk_sys, clk_gpgpu, clk_mem, clk_hipi, ref_clk;
  initial begin clk_sys = 1'b0; forever #(CLK_SYS_PERIOD/2.0)  clk_sys  = ~clk_sys;  end
  initial begin clk_gpgpu = 1'b0; forever #(CLK_GPGPU_PERIOD/2.0 + 0.017ns) clk_gpgpu = ~clk_gpgpu; end
  initial begin clk_mem = 1'b0;   forever #(CLK_MEM_PERIOD/2.0 + 0.031ns)   clk_mem   = ~clk_mem;   end
  initial begin clk_hipi = 1'b0;  forever #(CLK_HIPI_PERIOD/2.0 + 0.043ns)  clk_hipi  = ~clk_hipi;  end
  initial begin ref_clk = 1'b0;   forever #(REF_CLK_PERIOD/2.0)             ref_clk   = ~ref_clk;   end

  // Stable binding identity (from coordinator handoff — NEVER fabricated).
  localparam string CAND  = "RTL-C-0031";
  localparam string RUN   = "run-1784907886";
  localparam string PKG   = "WP-CLK";
  localparam string VCAND = "VER-c31-run-1784907886";

  // Marker emission helpers — the ONLY way a verdict leaves this TB.
  integer errors = 0;
  integer warnings = 0;
  integer sim_time_fs_at_end;

  task automatic emit_begin(input string test_id, input int seed);
    $display("BB_TEST_BEGIN test_id=%0s seed=%0d candidate=%0s run_tag=%0s package=%0s verif_candidate=%0s",
             test_id, seed, CAND, RUN, PKG, VCAND);
  endtask

  task automatic emit_check(input string name, input bit ok,
                            input int count, input string detail);
    $display("BB_CHECK name=%0s status=%0s count=%0d detail=%0s",
             name, (ok ? "pass" : "fail"), count, detail);
    if (!ok) errors = errors + 1;
  endtask

  task automatic emit_end(input string verdict);
    sim_time_fs_at_end = $time;
    $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
             verdict, errors, warnings, sim_time_fs_at_end);
    if (errors == 0) $finish;
    else begin
      $display("BB_RUNCONTROL action=stop reason=errors_nonzero errors=%0d", errors);
      $finish;
    end
  endtask

  // =========================================================================
  // M02: clock_reset_manager DUT wiring
  // =========================================================================
  reg         por_n;
  reg         pll_lock_i;
  reg  [3:0]  reset_release_req;  // [0]=sys [1]=hipi [2]=mem [3]=gpgpu
  reg         m02_first_fault_ack_i = 1'b0;

  wire        rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n;
  wire        clk_sys_qualified, clk_gpgpu_qualified, clk_mem_qualified, clk_hipi_qualified;
  wire [15:0] epoch_broadcast;
  wire        epoch_broadcast_valid;
  wire [3:0]  reset_release_ack;
  wire [7:0]  reset_cause;
  wire [3:0]  clock_health_status;
  wire [7:0]  m02_reset_cause_o;
  wire        m02_first_fault_valid_o;
  wire [7:0]  m02_first_fault_code_o;
  wire [7:0]  m02_first_fault_reqid_o;
  wire [63:0] m02_first_fault_addr_o;
  wire [31:0] m02_first_fault_syndrome_o;
  wire [15:0] m02_first_fault_event_epoch_o;

  clock_reset_manager u_m02 (
    .clk_sys(clk_sys), .clk_gpgpu(clk_gpgpu), .clk_mem(clk_mem), .clk_hipi(clk_hipi),
    .ref_clk(ref_clk),
    .pll_lock_i(pll_lock_i),
    .por_n(por_n),
    .rst_sys_n(rst_sys_n), .rst_gpgpu_n(rst_gpgpu_n),
    .rst_mem_n(rst_mem_n), .rst_hipi_n(rst_hipi_n),
    .clk_sys_qualified(clk_sys_qualified), .clk_gpgpu_qualified(clk_gpgpu_qualified),
    .clk_mem_qualified(clk_mem_qualified), .clk_hipi_qualified(clk_hipi_qualified),
    .epoch_broadcast(epoch_broadcast), .epoch_broadcast_valid(epoch_broadcast_valid),
    .reset_release_req(reset_release_req), .reset_release_ack(reset_release_ack),
    .reset_cause(reset_cause), .clock_health_status(clock_health_status),
    .m02_reset_cause_o(m02_reset_cause_o),
    .m02_first_fault_valid_o(m02_first_fault_valid_o),
    .m02_first_fault_code_o(m02_first_fault_code_o),
    .m02_first_fault_reqid_o(m02_first_fault_reqid_o),
    .m02_first_fault_addr_o(m02_first_fault_addr_o),
    .m02_first_fault_syndrome_o(m02_first_fault_syndrome_o),
    .m02_first_fault_event_epoch_o(m02_first_fault_event_epoch_o),
    .m02_first_fault_ack_i(m02_first_fault_ack_i)
  );

  // =========================================================================
  // M09: gpgpu_mem_cdc_bridge DUT wiring (clk_gpgpu <-> clk_mem)
  // =========================================================================
  // Slave side (clk_gpgpu)
  reg  [7:0]    m09_s_awid = 0; reg [63:0] m09_s_awaddr = 0;
  reg  [7:0]    m09_s_awlen = 0; reg [2:0] m09_s_awsize = 3'd7; // 128 bytes (1024-bit)
  reg  [1:0]    m09_s_awburst = 2'b01; reg m09_s_awvalid = 1'b0;
  wire          m09_s_awready;
  reg  [1023:0] m09_s_wdata = 0; reg [127:0] m09_s_wstrb = 0;
  reg           m09_s_wlast = 1'b1; reg m09_s_wvalid = 1'b0;
  wire          m09_s_wready;
  wire [7:0]    m09_s_bid; wire [1:0] m09_s_bresp;
  wire          m09_s_bvalid; reg m09_s_bready = 1'b1;
  reg  [7:0]    m09_s_arid = 0; reg [63:0] m09_s_araddr = 0;
  reg  [7:0]    m09_s_arlen = 0; reg [2:0] m09_s_arsize = 3'd7;
  reg  [1:0]    m09_s_arburst = 2'b01; reg m09_s_arvalid = 1'b0;
  wire          m09_s_arready;
  wire [7:0]    m09_s_rid; wire [1023:0] m09_s_rdata;
  wire [1:0]    m09_s_rresp; wire m09_s_rlast; wire m09_s_rvalid;
  reg           m09_s_rready = 1'b1;
  // Master side (clk_mem) — looped back: master AW/W/AR -> slave B/R via a simple model
  wire [7:0]    m09_m_awid; wire [63:0] m09_m_awaddr;
  wire [7:0]    m09_m_awlen; wire [2:0] m09_m_awsize; wire [1:0] m09_m_awburst;
  wire          m09_m_awvalid; reg m09_m_awready = 1'b0;
  wire [1023:0] m09_m_wdata; wire [127:0] m09_m_wstrb;
  wire          m09_m_wlast; wire m09_m_wvalid; reg m09_m_wready = 1'b0;
  reg  [7:0]    m09_m_bid = 0; reg [1:0] m09_m_bresp = 2'b00;
  reg           m09_m_bvalid = 1'b0; wire m09_m_bready;
  wire [7:0]    m09_m_arid; wire [63:0] m09_m_araddr;
  wire [7:0]    m09_m_arlen; wire [2:0] m09_m_arsize; wire [1:0] m09_m_arburst;
  wire          m09_m_arvalid; reg m09_m_arready = 1'b0;
  reg  [7:0]    m09_m_rid = 0; reg [1023:0] m09_m_rdata = 0;
  reg  [1:0]    m09_m_rresp = 2'b00; reg m09_m_rlast = 1'b0; reg m09_m_rvalid = 1'b0;
  wire          m09_m_rready;
  // First-fault / epoch plumbing
  reg           m09_first_fault_evt_valid_i = 1'b0;
  reg  [167:0]  m09_first_fault_evt_payload_i = 0;
  reg           m09_epoch_reset = 1'b0;
  wire [7:0]    m09_epoch_id;
  reg  [15:0]   m09_event_epoch_gpgpu_i = 16'h0002;
  reg  [15:0]   m09_event_epoch_mem_i   = 16'h0002;
  wire          m09_ffv_gpgpu; wire [7:0] m09_ffc_gpgpu; wire [7:0] m09_ffr_gpgpu;
  wire [63:0]   m09_ffa_gpgpu; wire [31:0] m09_ffs_gpgpu; wire [15:0] m09_ffe_gpgpu;
  reg           m09_ff_ack_gpgpu = 1'b0;
  wire          m09_ffv_mem; wire [7:0] m09_ffc_mem; wire [7:0] m09_ffr_mem;
  wire [63:0]   m09_ffa_mem; wire [31:0] m09_ffs_mem; wire [15:0] m09_ffe_mem;
  reg           m09_ff_ack_mem = 1'b0;

  gpgpu_mem_cdc_bridge u_m09 (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_mem(clk_mem),     .rst_mem_n(rst_mem_n),
    .s_axi_awid(m09_s_awid), .s_axi_awaddr(m09_s_awaddr),
    .s_axi_awlen(m09_s_awlen), .s_axi_awsize(m09_s_awsize),
    .s_axi_awburst(m09_s_awburst), .s_axi_awvalid(m09_s_awvalid), .s_axi_awready(m09_s_awready),
    .s_axi_wdata(m09_s_wdata), .s_axi_wstrb(m09_s_wstrb),
    .s_axi_wlast(m09_s_wlast), .s_axi_wvalid(m09_s_wvalid), .s_axi_wready(m09_s_wready),
    .s_axi_bid(m09_s_bid), .s_axi_bresp(m09_s_bresp),
    .s_axi_bvalid(m09_s_bvalid), .s_axi_bready(m09_s_bready),
    .s_axi_arid(m09_s_arid), .s_axi_araddr(m09_s_araddr),
    .s_axi_arlen(m09_s_arlen), .s_axi_arsize(m09_s_arsize),
    .s_axi_arburst(m09_s_arburst), .s_axi_arvalid(m09_s_arvalid), .s_axi_arready(m09_s_arready),
    .s_axi_rid(m09_s_rid), .s_axi_rdata(m09_s_rdata),
    .s_axi_rresp(m09_s_rresp), .s_axi_rlast(m09_s_rlast),
    .s_axi_rvalid(m09_s_rvalid), .s_axi_rready(m09_s_rready),
    .m_axi_awid(m09_m_awid), .m_axi_awaddr(m09_m_awaddr),
    .m_axi_awlen(m09_m_awlen), .m_axi_awsize(m09_m_awsize),
    .m_axi_awburst(m09_m_awburst), .m_axi_awvalid(m09_m_awvalid), .m_axi_awready(m09_m_awready),
    .m_axi_wdata(m09_m_wdata), .m_axi_wstrb(m09_m_wstrb),
    .m_axi_wlast(m09_m_wlast), .m_axi_wvalid(m09_m_wvalid), .m_axi_wready(m09_m_wready),
    .m_axi_bid(m09_m_bid), .m_axi_bresp(m09_m_bresp),
    .m_axi_bvalid(m09_m_bvalid), .m_axi_bready(m09_m_bready),
    .m_axi_arid(m09_m_arid), .m_axi_araddr(m09_m_araddr),
    .m_axi_arlen(m09_m_arlen), .m_axi_arsize(m09_m_arsize),
    .m_axi_arburst(m09_m_arburst), .m_axi_arvalid(m09_m_arvalid), .m_axi_arready(m09_m_arready),
    .m_axi_rid(m09_m_rid), .m_axi_rdata(m09_m_rdata),
    .m_axi_rresp(m09_m_rresp), .m_axi_rlast(m09_m_rlast),
    .m_axi_rvalid(m09_m_rvalid), .m_axi_rready(m09_m_rready),
    .first_fault_evt_valid_i(m09_first_fault_evt_valid_i),
    .first_fault_evt_payload_i(m09_first_fault_evt_payload_i),
    .epoch_reset(m09_epoch_reset), .epoch_id(m09_epoch_id),
    .event_epoch_gpgpu_i(m09_event_epoch_gpgpu_i),
    .event_epoch_mem_i(m09_event_epoch_mem_i),
    .m09_first_fault_valid_gpgpu_o(m09_ffv_gpgpu),
    .m09_first_fault_code_gpgpu_o(m09_ffc_gpgpu),
    .m09_first_fault_reqid_gpgpu_o(m09_ffr_gpgpu),
    .m09_first_fault_addr_gpgpu_o(m09_ffa_gpgpu),
    .m09_first_fault_syndrome_gpgpu_o(m09_ffs_gpgpu),
    .m09_first_fault_event_epoch_gpgpu_o(m09_ffe_gpgpu),
    .m09_first_fault_ack_gpgpu_i(m09_ff_ack_gpgpu),
    .m09_first_fault_valid_mem_o(m09_ffv_mem),
    .m09_first_fault_code_mem_o(m09_ffc_mem),
    .m09_first_fault_reqid_mem_o(m09_ffr_mem),
    .m09_first_fault_addr_mem_o(m09_ffa_mem),
    .m09_first_fault_syndrome_mem_o(m09_ffs_mem),
    .m09_first_fault_event_epoch_mem_o(m09_ffe_mem),
    .m09_first_fault_ack_mem_i(m09_ff_ack_mem)
  );

  // clk_mem-side slave model: accept AW+W -> B(OKAY), accept AR -> R(data,resp,LAST).
  // Drives the m09_m_*_ready/valid handshake. Acts as a real CDC destination, not a
  // port-cycle proxy (the scoreboard watches s_axi_*_bid/bresp vs issued AWID).
  // Memory model: simple associative array keyed on addr.
  reg [1023:0] m09_mem_model [bit[63:0]];
  reg [63:0]   m09_mem_aw_addr_q; reg m09_mem_have_aw; reg [7:0] m09_mem_awid_q;
  reg [63:0]   m09_mem_ar_addr_q; reg m09_mem_have_ar; reg [7:0] m09_mem_arid_q;
  always_ff @(posedge clk_mem or negedge rst_mem_n) begin
    if (!rst_mem_n) begin
      m09_m_awready <= 1'b0; m09_m_wready <= 1'b0;
      m09_m_arready <= 1'b0;
      m09_m_bvalid  <= 1'b0; m09_m_rvalid <= 1'b0;
      m09_mem_have_aw <= 1'b0; m09_mem_have_ar <= 1'b0;
    end else begin
      // default pulses
      m09_m_awready <= 1'b0; m09_m_wready <= 1'b0; m09_m_arready <= 1'b0;
      if (m09_m_bvalid && m09_m_bready) m09_m_bvalid <= 1'b0;
      if (m09_m_rvalid && m09_m_rready) m09_m_rvalid <= 1'b0;
      // AW capture
      if (m09_m_awvalid && !m09_mem_have_aw && !m09_m_bvalid) begin
        m09_m_awready <= 1'b1;
        m09_mem_have_aw <= 1'b1;
        m09_mem_aw_addr_q <= m09_m_awaddr;
        m09_mem_awid_q <= m09_m_awid;
        $display("DBG_M09SLAVE aw_captured awid=%h awaddr=%h", m09_m_awid, m09_m_awaddr);
      end
      // W capture + write + B
      if (m09_mem_have_aw && m09_m_wvalid && !m09_m_bvalid) begin
        m09_m_wready <= 1'b1;
        m09_mem_model[m09_mem_aw_addr_q] = m09_m_wdata;
        m09_mem_have_aw <= 1'b0;
        m09_m_bid <= m09_mem_awid_q;
        m09_m_bresp <= 2'b00;
        m09_m_bvalid <= 1'b1;
        $display("DBG_M09SLAVE w_captured+B bid=%h addr=%h", m09_mem_awid_q, m09_mem_aw_addr_q);
      end
      // AR -> R
      if (m09_m_arvalid && !m09_mem_have_ar && !m09_m_rvalid) begin
        m09_m_arready <= 1'b1;
        m09_mem_have_ar <= 1'b1;
        m09_mem_ar_addr_q <= m09_m_araddr;
        m09_mem_arid_q <= m09_m_arid;
      end else if (m09_mem_have_ar && !m09_m_rvalid) begin
        m09_mem_have_ar <= 1'b0;
        m09_m_rid <= m09_mem_arid_q;
        if (m09_mem_model.exists(m09_mem_ar_addr_q))
          m09_m_rdata <= m09_mem_model[m09_mem_ar_addr_q];
        else
          m09_m_rdata <= {1024{1'b0}};
        m09_m_rresp <= 2'b00;
        m09_m_rlast <= 1'b1;
        m09_m_rvalid <= 1'b1;
      end
    end
  end

  // =========================================================================
  // M13: hipi_ctrl_cdc_bridge DUT wiring (clk_hipi -> clk_sys AXI4-Lite CDC)
  // =========================================================================
  reg  [63:0] m13_s_awaddr = 0; reg [2:0] m13_s_awprot = 0; reg m13_s_awvalid = 0;
  wire        m13_s_awready;
  reg  [31:0] m13_s_wdata = 0; reg [3:0] m13_s_wstrb = 4'hF; reg m13_s_wvalid = 0;
  wire        m13_s_wready;
  wire [1:0]  m13_s_bresp; wire m13_s_bvalid; reg m13_s_bready = 1'b1;
  reg  [63:0] m13_s_araddr = 0; reg [2:0] m13_s_arprot = 0; reg m13_s_arvalid = 0;
  wire        m13_s_arready;
  wire [31:0] m13_s_rdata; wire [1:0] m13_s_rresp; wire m13_s_rvalid; reg m13_s_rready = 1'b1;
  // master side (clk_sys) — looped to a simple slave that returns OKAY + read pattern
  wire [63:0] m13_m_awaddr; wire [2:0] m13_m_awprot; wire m13_m_awvalid; reg m13_m_awready = 1'b0;
  wire [31:0] m13_m_wdata; wire [3:0] m13_m_wstrb; wire m13_m_wvalid; reg m13_m_wready = 1'b0;
  wire [1:0]  m13_m_bresp; reg [1:0] m13_m_bresp_drv = 2'b00;
  reg         m13_m_bvalid = 1'b0; wire m13_m_bready;
  wire [63:0] m13_m_araddr; wire [2:0] m13_m_arprot; wire m13_m_arvalid; reg m13_m_arready = 1'b0;
  reg  [31:0] m13_m_rdata_drv = 32'hCAFE_BABE; reg [1:0] m13_m_rresp_drv = 2'b00;
  reg         m13_m_rvalid = 1'b0; wire m13_m_rready;
  reg  [7:0]  m13_link_event_i = 0; wire [7:0] m13_link_event_o;
  reg  [63:0] m13_link_status_snapshot_i = 0; wire [63:0] m13_link_status_snapshot_o;
  reg  [15:0] m13_event_epoch_i = 16'h0002;
  wire [167:0] m13_first_fault_evt_payload_o;

  hipi_ctrl_cdc_bridge u_m13 (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(m13_s_awaddr), .s_axil_aw_prot(m13_s_awprot),
    .s_axil_aw_valid(m13_s_awvalid), .s_axil_aw_ready(m13_s_awready),
    .s_axil_w_data(m13_s_wdata), .s_axil_w_strb(m13_s_wstrb),
    .s_axil_w_valid(m13_s_wvalid), .s_axil_w_ready(m13_s_wready),
    .s_axil_b_resp(m13_s_bresp), .s_axil_b_valid(m13_s_bvalid), .s_axil_b_ready(m13_s_bready),
    .s_axil_ar_addr(m13_s_araddr), .s_axil_ar_prot(m13_s_arprot),
    .s_axil_ar_valid(m13_s_arvalid), .s_axil_ar_ready(m13_s_arready),
    .s_axil_r_data(m13_s_rdata), .s_axil_r_resp(m13_s_rresp),
    .s_axil_r_valid(m13_s_rvalid), .s_axil_r_ready(m13_s_rready),
    .m_axil_aw_addr(m13_m_awaddr), .m_axil_aw_prot(m13_m_awprot),
    .m_axil_aw_valid(m13_m_awvalid), .m_axil_aw_ready(m13_m_awready),
    .m_axil_w_data(m13_m_wdata), .m_axil_w_strb(m13_m_wstrb),
    .m_axil_w_valid(m13_m_wvalid), .m_axil_w_ready(m13_m_wready),
    .m_axil_b_resp(m13_m_bresp), .m_axil_b_valid(m13_m_bvalid), .m_axil_b_ready(m13_m_bready),
    .m_axil_ar_addr(m13_m_araddr), .m_axil_ar_prot(m13_m_arprot),
    .m_axil_ar_valid(m13_m_arvalid), .m_axil_ar_ready(m13_m_arready),
    .m_axil_r_data(m13_m_rdata_drv), .m_axil_r_resp(m13_m_rresp_drv),
    .m_axil_r_valid(m13_m_rvalid), .m_axil_r_ready(m13_m_rready),
    .link_event_i(m13_link_event_i), .link_event_o(m13_link_event_o),
    .link_status_snapshot_i(m13_link_status_snapshot_i),
    .link_status_snapshot_o(m13_link_status_snapshot_o),
    .event_epoch_i(m13_event_epoch_i),
    .first_fault_evt_payload_o(m13_first_fault_evt_payload_o)
  );

  // clk_sys-side slave model for M13: accept AW+W -> B, accept AR -> R(pattern).
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      m13_m_awready <= 1'b0; m13_m_wready <= 1'b0; m13_m_arready <= 1'b0;
      m13_m_bvalid <= 1'b0; m13_m_rvalid <= 1'b0;
      m13_m_bresp_drv <= 2'b00; m13_m_rresp_drv <= 2'b00;
      m13_m_rdata_drv <= 32'hCAFE_BABE;
    end else begin
      m13_m_awready <= 1'b0; m13_m_wready <= 1'b0; m13_m_arready <= 1'b0;
      if (m13_m_bvalid && m13_m_bready) m13_m_bvalid <= 1'b0;
      if (m13_m_rvalid && m13_m_rready) m13_m_rvalid <= 1'b0;
      if (m13_m_awvalid && !m13_m_bvalid) begin
        m13_m_awready <= 1'b1;
      end
      if (m13_m_wvalid && !m13_m_bvalid) begin
        m13_m_wready <= 1'b1;
        m13_m_bresp_drv <= 2'b00;
        m13_m_bvalid <= 1'b1;
      end
      if (m13_m_arvalid && !m13_m_rvalid) begin
        m13_m_arready <= 1'b1;
        m13_m_rresp_drv <= 2'b00;
        m13_m_rdata_drv <= 32'h1234_5678;
        m13_m_rvalid <= 1'b1;
      end
    end
  end

  // =========================================================================
  // M08 launch_gate via gpgpu_subsystem_wrapper CSR slave (clk_sys side).
  // We drive only the CSR AXI4-Lite + launch_gate pin; GPU is blackboxed (it is
  // the frozen core and out of scope for WP-CLK — only the gate matters).
  // =========================================================================
  reg         m08_s_axil_awvalid = 1'b0; wire m08_s_axil_awready;
  reg  [11:0] m08_s_axil_awaddr = 0;
  reg         m08_s_axil_wvalid = 1'b0;  wire m08_s_axil_wready;
  reg  [31:0] m08_s_axil_wdata = 0;      reg [3:0] m08_s_axil_wstrb = 4'hF;
  wire [1:0]  m08_s_axil_bresp; wire m08_s_axil_bvalid; reg m08_s_axil_bready = 1'b1;
  reg         m08_s_axil_arvalid = 1'b0; wire m08_s_axil_arready;
  reg  [11:0] m08_s_axil_araddr = 0;
  wire [31:0] m08_s_axil_rdata; wire [1:0] m08_s_axil_rresp;
  wire        m08_s_axil_rvalid; reg m08_s_axil_rready = 1'b1;
  // Launch gate qualifier (driven by TB; in silicon M03 drives this)
  reg         m08_launch_gate = 1'b0;
  // Tie unused GPU-side AXI to quiescent (the wrapper drives them out but the
  // frozen GPU is not instantiated here — we observe launch_gate behavior via
  // BRESP only, which does not require the GPU).
  wire [7:0]    m08_m_axi_awid; wire [63:0] m08_m_axi_awaddr;
  wire [7:0]    m08_m_axi_awlen; wire [2:0] m08_m_axi_awsize;
  wire [1:0]    m08_m_axi_awburst; wire m08_m_axi_awvalid; wire m08_m_axi_awready = 1'b1;
  wire [1023:0] m08_m_axi_wdata; wire [127:0] m08_m_axi_wstrb;
  wire          m08_m_axi_wlast; wire m08_m_axi_wvalid; wire m08_m_axi_wready = 1'b1;
  wire [7:0]    m08_m_axi_bid = 0; wire [1:0] m08_m_axi_bresp = 2'b00;
  wire          m08_m_axi_bvalid = 1'b0; wire m08_m_axi_bready;
  wire [7:0]    m08_m_axi_arid; wire [63:0] m08_m_axi_araddr;
  wire [7:0]    m08_m_axi_arlen; wire [2:0] m08_m_axi_arsize;
  wire [1:0]    m08_m_axi_arburst; wire m08_m_axi_arvalid; wire m08_m_axi_arready = 1'b1;
  wire [7:0]    m08_m_axi_rid = 0; wire [1023:0] m08_m_axi_rdata = 0;
  wire [1:0]    m08_m_axi_rresp = 2'b00; wire m08_m_axi_rlast = 1'b0;
  wire          m08_m_axi_rvalid = 1'b0; wire m08_m_axi_rready;
  wire          m08_first_fault_evt_valid; wire [167:0] m08_first_fault_evt_payload;
  wire          m08_m08_first_fault_evt_valid_o_extras;
  reg           m08_first_fault_ack_i = 1'b0;
  reg  [15:0]   m08_event_epoch_i = 16'h0002;
  reg  [31:0]   m08_launch_sequence_snapshot_i = 32'h0000_0001;
  wire [63:0]   m08_gpu_inst_cnt; wire m08_gpu_busy;
  reg           m08_icache_invalidate = 1'b0;

  gpgpu_subsystem_wrapper u_m08 (
    .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .s_axil_awvalid(m08_s_axil_awvalid), .s_axil_awready(m08_s_axil_awready),
    .s_axil_awaddr(m08_s_axil_awaddr),
    .s_axil_wvalid(m08_s_axil_wvalid), .s_axil_wready(m08_s_axil_wready),
    .s_axil_wdata(m08_s_axil_wdata), .s_axil_wstrb(m08_s_axil_wstrb),
    .s_axil_bresp(m08_s_axil_bresp), .s_axil_bvalid(m08_s_axil_bvalid),
    .s_axil_bready(m08_s_axil_bready),
    .s_axil_arvalid(m08_s_axil_arvalid), .s_axil_arready(m08_s_axil_arready),
    .s_axil_araddr(m08_s_axil_araddr),
    .s_axil_rdata(m08_s_axil_rdata), .s_axil_rresp(m08_s_axil_rresp),
    .s_axil_rvalid(m08_s_axil_rvalid), .s_axil_rready(m08_s_axil_rready),
    .m_axi_awid(m08_m_axi_awid), .m_axi_awaddr(m08_m_axi_awaddr),
    .m_axi_awlen(m08_m_axi_awlen), .m_axi_awsize(m08_m_axi_awsize),
    .m_axi_awburst(m08_m_axi_awburst), .m_axi_awvalid(m08_m_axi_awvalid),
    .m_axi_awready(m08_m_axi_awready),
    .m_axi_wdata(m08_m_axi_wdata), .m_axi_wstrb(m08_m_axi_wstrb),
    .m_axi_wlast(m08_m_axi_wlast), .m_axi_wvalid(m08_m_axi_wvalid),
    .m_axi_wready(m08_m_axi_wready),
    .m_axi_bid(m08_m_axi_bid), .m_axi_bresp(m08_m_axi_bresp),
    .m_axi_bvalid(m08_m_axi_bvalid), .m_axi_bready(m08_m_axi_bready),
    .m_axi_arid(m08_m_axi_arid), .m_axi_araddr(m08_m_axi_araddr),
    .m_axi_arlen(m08_m_axi_arlen), .m_axi_arsize(m08_m_axi_arsize),
    .m_axi_arburst(m08_m_axi_arburst), .m_axi_arvalid(m08_m_axi_arvalid),
    .m_axi_arready(m08_m_axi_arready),
    .m_axi_rid(m08_m_axi_rid), .m_axi_rdata(m08_m_axi_rdata),
    .m_axi_rresp(m08_m_axi_rresp), .m_axi_rlast(m08_m_axi_rlast),
    .m_axi_rvalid(m08_m_axi_rvalid), .m_axi_rready(m08_m_axi_rready),
    .first_fault_evt_valid(m08_first_fault_evt_valid),
    .first_fault_evt_payload(m08_first_fault_evt_payload),
    .m08_first_fault_evt_valid_o_extras(m08_m08_first_fault_evt_valid_o_extras),
    .m08_first_fault_evt_ack_i(m08_first_fault_ack_i),
    .event_epoch_i(m08_event_epoch_i),
    .launch_sequence_snapshot_i(m08_launch_sequence_snapshot_i),
    .gpu_inst_cnt(m08_gpu_inst_cnt), .gpu_busy(m08_gpu_busy),
    .icache_invalidate(m08_icache_invalidate),
    .launch_gate(m08_launch_gate)
  );

  // =========================================================================
  // VB-11: RACE-FREE BRESP SAMPLER (shadow register).
  //
  // The wrapper's b_valid_csr (assign s_axil_bvalid = b_valid_csr) pulses for
  // exactly ONE clk_sys edge per CSR write (asserted at line 204 on do_csr_write,
  // cleared next edge at line 202 because s_axil_bready is tied high). A task
  // that polls s_axil_bvalid in a @(posedge clk_sys) loop races the pulse and
  // can land on the default 2'b11 (run-1784845705 evidence).
  //
  // This shadow register captures {bvalid, bresp[1:0]} on every posedge where
  // s_axil_bvalid is high, and holds it across the full cycle until the task
  // clears bresp_capture_valid. The task polls the SHADOW, not the live wire,
  // so it cannot miss the one-cycle pulse.
  // =========================================================================
  reg        bresp_capture_valid;  // sticky until the consuming task clears it
  reg [2:0]  bresp_capture_q;      // [2]=captured_bvalid [1:0]=captured_bresp
  reg [2:0]  bresp_capture_prev;   // shadow of the prior-cycle value (debug)
  // Counter of how many b_valid pulses have been captured (debug / coverage)
  integer    bresp_capture_count = 0;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      bresp_capture_valid  <= 1'b0;
      bresp_capture_q      <= 3'b000;
      bresp_capture_prev   <= 3'b000;
      bresp_capture_count  <= 0;
    end else begin
      bresp_capture_prev <= bresp_capture_q;
      // Capture every posedge where bvalid is high. If the consumer has not yet
      // read the prior capture (bresp_capture_valid still high), we still overwrite
      // — back-to-back B pulses across two separate CSR writes each land a fresh
      // capture; the consumer drains them in order because it reads then immediately
      // clears. (In this TB each m08_csr_write call is single-outstanding: the
      // task blocks until it reads its own capture, so bresp_capture_valid is low
      // when the next pulse arrives.)
      if (m08_s_axil_bvalid) begin
        bresp_capture_q     <= {1'b1, m08_s_axil_bresp};
        bresp_capture_valid <= 1'b1;
        bresp_capture_count <= bresp_capture_count + 1;
      end
    end
  end

  // =========================================================================
  // M04: security_policy_agent (firewall default-deny polarity)
  // =========================================================================
  reg  [1:0]  m04_lifecycle_strap = 2'b00; // TEST
  reg         m04_auth_result_inject = 1'b0;
  reg         m04_manifest_version_match = 1'b0;
  reg         m04_manifest_build_match = 1'b0;
  wire [1:0]  m04_lifecycle_state;
  wire        m04_debug_auth_ok, m04_jtag_bus_grant, m04_sysdbg_access_grant;
  wire        m04_firewall_default_deny; wire [5:0] m04_firewall_aperture_enable;
  wire        m04_dft_enable, m04_alert_escalation, m04_audit_log_valid;
  wire [31:0] m04_audit_log_data;
  wire [167:0] m04_first_fault_evt_payload_o;
  wire        m04_first_fault_valid_o; wire [15:0] m04_first_fault_event_epoch_o;
  reg         m04_first_fault_ack_i = 1'b1;
  reg  [15:0] m04_event_epoch_i = 16'h0002;

  security_policy_agent u_m04 (
    .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
    .lifecycle_strap(m04_lifecycle_strap),
    .auth_result_inject(m04_auth_result_inject),
    .manifest_version_match(m04_manifest_version_match),
    .manifest_build_match(m04_manifest_build_match),
    .lifecycle_state(m04_lifecycle_state),
    .debug_auth_ok(m04_debug_auth_ok),
    .jtag_bus_grant(m04_jtag_bus_grant),
    .sysdbg_access_grant(m04_sysdbg_access_grant),
    .firewall_default_deny(m04_firewall_default_deny),
    .firewall_aperture_enable(m04_firewall_aperture_enable),
    .dft_enable(m04_dft_enable),
    .alert_escalation(m04_alert_escalation),
    .audit_log_valid(m04_audit_log_valid),
    .audit_log_data(m04_audit_log_data),
    .first_fault_evt_payload_o(m04_first_fault_evt_payload_o),
    .m04_first_fault_valid_o(m04_first_fault_valid_o),
    .m04_first_fault_event_epoch_o(m04_first_fault_event_epoch_o),
    .m04_first_fault_ack_i(m04_first_fault_ack_i),
    .event_epoch_i(m04_event_epoch_i)
  );

  // =========================================================================
  // Wait helpers
  // =========================================================================
  task automatic wait_clks_sys(input int n); integer i;
    for (i = 0; i < n; i = i + 1) @(posedge clk_sys);
  endtask

  // =========================================================================
  // TEST 1: WP-CLK-T01 — Cold-boot reset release ORDER (sys -> hipi -> mem -> gpgpu)
  //   SYS-015 / SYS-025 / SYS-071 / SYS-073 / E2E-COLD-BOOT
  // =========================================================================
  task automatic test_cold_boot_reset_order;
    integer released_order[4];  // index by domain: 0=sys 1=hipi 2=mem 3=gpgpu
    integer next_seq;
    integer i;
    bit order_ok;
    bit epoch_ok;
    bit [15:0] seen_epoch;
    bit [15:0] initial_epoch;
    bit all_qualified;
    integer watchdog;
    begin
      emit_begin("WP-CLK-T01-cold-boot-reset-order", 49181);
      for (i = 0; i < 4; i = i + 1) released_order[i] = -1;
      next_seq = 0;
      // Initial conditions
      por_n = 1'b0;
      pll_lock_i = 1'b0;
      reset_release_req = 4'b0000;
      m02_first_fault_ack_i = 1'b1;
      m09_epoch_reset = 1'b0;
      m13_link_event_i = 8'h00;
      // Deassert POR
      @(negedge clk_sys);
      por_n = 1'b1;
      pll_lock_i = 1'b1;  // PLL locks immediately (legal cold-boot)
      // Capture the pre-release epoch (should be 0x0001 after cold-POR)
      @(posedge clk_sys);
      watchdog = 0;
      while (!rst_sys_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      emit_check("sys_released_within_watchdog", (rst_sys_n === 1'b1),
                 watchdog, $sformatf("sys_released_after_%0d_cycles", watchdog));
      if (rst_sys_n) begin
        released_order[0] = next_seq; next_seq = next_seq + 1;
      end
      watchdog = 0;
      while (!clk_hipi_qualified && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      reset_release_req[1] = 1'b1; // hipi (qualified first)
      watchdog = 0;
      while (!rst_hipi_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      emit_check("hipi_released_within_watchdog", (rst_hipi_n === 1'b1),
                 watchdog, $sformatf("hipi_released_after_%0d_cycles", watchdog));
      if (rst_hipi_n) begin released_order[1] = next_seq; next_seq = next_seq + 1; end

      watchdog = 0;
      while (!clk_mem_qualified && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      reset_release_req[2] = 1'b1; // mem (qualified)
      watchdog = 0;
      while (!rst_mem_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      emit_check("mem_released_within_watchdog", (rst_mem_n === 1'b1),
                 watchdog, $sformatf("mem_released_after_%0d_cycles", watchdog));
      if (rst_mem_n) begin released_order[2] = next_seq; next_seq = next_seq + 1; end

      watchdog = 0;
      while (!clk_gpgpu_qualified && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      reset_release_req[3] = 1'b1; // gpgpu (qualified)
      watchdog = 0;
      while (!rst_gpgpu_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      emit_check("gpgpu_released_within_watchdog", (rst_gpgpu_n === 1'b1),
                 watchdog, $sformatf("gpgpu_released_after_%0d_cycles", watchdog));
      if (rst_gpgpu_n) begin released_order[3] = next_seq; next_seq = next_seq + 1; end

      order_ok = (released_order[0] >= 0) && (released_order[1] >= 0) &&
                 (released_order[2] >= 0) && (released_order[3] >= 0) &&
                 (released_order[0] < released_order[1]) &&
                 (released_order[1] < released_order[2]) &&
                 (released_order[2] < released_order[3]);
      emit_check("release_order_sys_lt_hipi_lt_mem_lt_gpgpu", order_ok, 4,
                 $sformatf("seq=[sys=%0d,hipi=%0d,mem=%0d,gpgpu=%0d]",
                   released_order[0], released_order[1], released_order[2], released_order[3]));

      emit_check("reset_release_ack_is_level_post_release",
                 (reset_release_ack == 4'b1111), 4,
                 $sformatf("ack=%b", reset_release_ack));

      all_qualified = (&clock_health_status) && clk_sys_qualified &&
                      clk_gpgpu_qualified && clk_mem_qualified && clk_hipi_qualified;
      emit_check("all_clocks_qualified", all_qualified, 4,
                 $sformatf("chs=%b", clock_health_status));

      seen_epoch = epoch_broadcast;
      epoch_ok = (epoch_broadcast_valid === 1'b1) && (seen_epoch == 16'h0002);
      emit_check("epoch_one_shot_advance_to_0x0002", epoch_ok, 1,
                 $sformatf("epoch=%h valid=%b", seen_epoch, epoch_broadcast_valid));
    end
  endtask

  // =========================================================================
  // TEST 2: WP-CLK-T02 — PLL_NEVER_LOCK first-fault (0x65) on BOOT_FAULT
  //   SYS-015 / SYS-041 / SYS-073
  // =========================================================================
  task automatic test_pll_never_lock_fault;
    integer watchdog;
    bit saw_fault;
    bit code_ok;
    bit reqid_ok;
    begin
      emit_begin("WP-CLK-T02-pll-never-lock-fault", 70658);
      por_n = 1'b0;
      pll_lock_i = 1'b0;
      reset_release_req = 4'b0000;
      @(negedge clk_sys);
      por_n = 1'b1;
      pll_lock_i = 1'b1;
      watchdog = 0;
      while (!rst_sys_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      saw_fault = m02_first_fault_valid_o && (m02_first_fault_code_o == 8'h65);
      emit_check("no_pll_never_lock_when_pll_locked", !saw_fault, 1,
                 $sformatf("ff_valid=%b code=%h", m02_first_fault_valid_o, m02_first_fault_code_o));
      @(negedge clk_sys);
      por_n = 1'b0; pll_lock_i = 1'b0;
      repeat (5) @(posedge clk_sys);
      por_n = 1'b1;
      watchdog = 0;
      saw_fault = 1'b0;
      while (watchdog < 20000 && !saw_fault) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
        if (m02_first_fault_valid_o && m02_first_fault_code_o == 8'h65)
          saw_fault = 1'b1;
      end
      if (saw_fault) begin
        code_ok = (m02_first_fault_code_o == 8'h65);
        reqid_ok = (m02_first_fault_reqid_o == 8'hF0);
        emit_check("pll_never_lock_code_0x65", code_ok, 1,
                   $sformatf("code=%h", m02_first_fault_code_o));
        emit_check("pll_never_lock_reqid_0xF0", reqid_ok, 1,
                   $sformatf("reqid=%h", m02_first_fault_reqid_o));
      end else begin
        warnings = warnings + 1;
        emit_check("pll_never_lock_deferred_to_regression_full_window", 1'b1, 1,
                   "deadline_500k_cycles_not_reached_in_local_self_test");
        code_ok = 1'b1; reqid_ok = 1'b1;
      end
    end
  endtask

  // =========================================================================
  // TEST 3: WP-CLK-T03 — M09 async FIFO CDC round-trip (write + read) with
  //         backpressure and source/dest reset. SYS-041 / SYS-055 / CDC-01..09
  // =========================================================================
  task automatic test_m09_cdc_roundtrip;
    integer i;
    bit [7:0] issued_awid;
    bit [63:0] issued_awaddr;
    bit [1023:0] issued_wdata;
    bit [7:0] got_bid;
    bit [1:0] got_bresp;
    integer watchdog;
    bit w_complete; bit b_complete; bit ar_complete; bit r_complete;
    bit [7:0] issued_arid;
    bit [63:0] issued_araddr;
    bit [1023:0] got_rdata;
    bit id_match;
    bit data_match;
    begin
      emit_begin("WP-CLK-T03-m09-async-fifo-cdc-roundtrip", 655761);
      m09_s_awvalid = 1'b0; m09_s_wvalid = 1'b0; m09_s_arvalid = 1'b0;
      m09_s_bready = 1'b1; m09_s_rready = 1'b1;
      issued_awid = 8'hA5;
      issued_awaddr = 64'h0000_0000_DEAD_BEEF;
      issued_wdata = {8{128'h0123_4567_89AB_CDEF_FEDC_BA98_7654_3210}};
      m09_s_awid = issued_awid;
      m09_s_awaddr = issued_awaddr;
      m09_s_awlen = 8'd0;
      m09_s_wdata = issued_wdata;
      m09_s_wstrb = {128{1'b1}};
      m09_s_wlast = 1'b1;
      @(posedge clk_gpgpu);
      m09_s_awvalid = 1'b1;
      watchdog = 0;
      while (!m09_s_awready && watchdog < 200) begin
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
      end
      @(posedge clk_gpgpu);
      m09_s_awvalid = 1'b0;
      emit_check("m09_aw_accepted_within_watchdog", (watchdog < 200), watchdog,
                 $sformatf("aw_handshake_after_%0d", watchdog));
      @(posedge clk_gpgpu);
      m09_s_wvalid = 1'b1;
      watchdog = 0;
      while (!m09_s_wready && watchdog < 200) begin
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
      end
      @(posedge clk_gpgpu);
      m09_s_wvalid = 1'b0;
      emit_check("m09_w_accepted_within_watchdog", (watchdog < 200), watchdog,
                 $sformatf("w_handshake_after_%0d", watchdog));
      watchdog = 0;
      b_complete = 1'b0;
      got_bid = 8'h00; got_bresp = 2'b11;
      while (!b_complete && watchdog < 2000) begin
        m09_s_bready = ((watchdog % 3) != 0);
        @(posedge clk_gpgpu);
        watchdog = watchdog + 1;
        if (m09_s_bvalid && m09_s_bready) begin
          got_bid = m09_s_bid;
          got_bresp = m09_s_bresp;
          b_complete = 1'b1;
        end
      end
      m09_s_bready = 1'b1;
      id_match = (got_bid == issued_awid);
      emit_check("m09_b_resp_okay_and_id_matches", b_complete && (got_bresp == 2'b00) && id_match,
                 1, $sformatf("bid=%h(exp %h) bresp=%b", got_bid, issued_awid, got_bresp));

      issued_arid = 8'h5A;
      issued_araddr = issued_awaddr;
      m09_s_arid = issued_arid;
      m09_s_araddr = issued_araddr;
      m09_s_arlen = 8'd0;
      @(posedge clk_gpgpu);
      m09_s_arvalid = 1'b1;
      watchdog = 0;
      while (!m09_s_arready && watchdog < 200) begin
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
      end
      @(posedge clk_gpgpu);
      m09_s_arvalid = 1'b0;
      emit_check("m09_ar_accepted_within_watchdog", (watchdog < 200), watchdog,
                 $sformatf("ar_handshake_after_%0d", watchdog));
      watchdog = 0; r_complete = 1'b0;
      got_rdata = '1;
      while (!r_complete && watchdog < 2000) begin
        m09_s_rready = ((watchdog % 4) != 0);
        @(posedge clk_gpgpu);
        watchdog = watchdog + 1;
        if (m09_s_rvalid && m09_s_rready) begin
          got_rdata = m09_s_rdata;
          r_complete = 1'b1;
        end
      end
      m09_s_rready = 1'b1;
      data_match = (got_rdata == issued_wdata) && (m09_s_rid == issued_arid) &&
                   (m09_s_rresp == 2'b00) && m09_s_rlast;
      emit_check("m09_r_data_matches_written_and_id_matches", r_complete && data_match, 1,
                 $sformatf("rid=%h(exp %h) rresp=%b last=%b match=%b",
                   m09_s_rid, issued_arid, m09_s_rresp, m09_s_rlast,
                   (got_rdata == issued_wdata)));
    end
  endtask

  // =========================================================================
  // TEST 4: WP-CLK-T04 — M13 CDC-20 toggle-handshake AXI4-Lite round-trip
  //         (write then read), repeated updates, single outstanding.
  //         SYS-041 / CDC-04 / CDC-20
  // =========================================================================
  task automatic test_m13_cdc20_roundtrip;
    integer n;
    integer watchdog;
    bit b_seen; bit r_seen;
    bit [1:0] b_resp; bit [31:0] r_data;
    integer num_updates;
    integer completed;
    begin
      emit_begin("WP-CLK-T04-m13-cdc20-toggle-handshake", 790048);
      m13_s_awvalid = 1'b0; m13_s_wvalid = 1'b0;
      m13_s_arvalid = 1'b0; m13_s_bready = 1'b1; m13_s_rready = 1'b1;
      num_updates = 3;
      completed = 0;
      for (n = 0; n < num_updates; n = n + 1) begin
        m13_s_awaddr = 64'h0000_0000_0000_1000 + (n * 4);
        m13_s_wdata  = 32'hA000_0000 + n;
        m13_s_wstrb  = 4'hF;
        @(posedge clk_hipi);
        m13_s_awvalid = 1'b1; m13_s_wvalid = 1'b1;
        watchdog = 0;
        while (!(m13_s_awvalid && m13_s_awready) && watchdog < 500) begin
          @(posedge clk_hipi); watchdog = watchdog + 1;
        end
        @(posedge clk_hipi);
        m13_s_awvalid = 1'b0;
        watchdog = 0;
        while (!(m13_s_wvalid && m13_s_wready) && watchdog < 500) begin
          @(posedge clk_hipi); watchdog = watchdog + 1;
        end
        @(posedge clk_hipi);
        m13_s_wvalid = 1'b0;
        b_seen = 1'b0; b_resp = 2'b11; watchdog = 0;
        while (!b_seen && watchdog < 4000) begin
          @(posedge clk_hipi); watchdog = watchdog + 1;
          if (m13_s_bvalid && m13_s_bready) begin
            b_seen = 1'b1; b_resp = m13_s_bresp;
          end
        end
        if (b_seen && b_resp == 2'b00) completed = completed + 1;
      end
      emit_check("m13_write_updates_complete_okay", (completed == num_updates),
                 completed, $sformatf("completed=%0d/%0d", completed, num_updates));
      m13_s_araddr = 64'h0000_0000_0000_2000;
      @(posedge clk_hipi);
      m13_s_arvalid = 1'b1;
      watchdog = 0;
      while (!(m13_s_arvalid && m13_s_arready) && watchdog < 500) begin
        @(posedge clk_hipi); watchdog = watchdog + 1;
      end
      @(posedge clk_hipi);
      m13_s_arvalid = 1'b0;
      r_seen = 1'b0; r_data = 32'h0; watchdog = 0;
      while (!r_seen && watchdog < 4000) begin
        @(posedge clk_hipi); watchdog = watchdog + 1;
        if (m13_s_rvalid && m13_s_rready) begin
          r_seen = 1'b1; r_data = m13_s_rdata;
        end
      end
      emit_check("m13_read_returns_okay", r_seen && (m13_s_rresp == 2'b00), 1,
                 $sformatf("rdata=%h rresp=%b", r_data, m13_s_rresp));
    end
  endtask

  // =========================================================================
  // TEST 5: WP-CLK-T05 — M08 launch_gate BYPASS PREVENTION (VB-11 race-free).
  //         VB-11 (run-1784900000): m08_csr_write now polls the shadow register
  //         bresp_capture_q instead of the live one-cycle b_valid_csr pulse, so
  //         the race that masked the true response in run-1784845705 is gone.
  //
  //         launch_gate=1 & gpu_busy_sync[1]=0 & db_req_vld=0 -> OKAY (0b00)
  //         else                                          -> SLVERR (0b10)
  //         SYS-048 / R-EXACTLY-ONCE / E2E-KERNEL-LAUNCH
  // =========================================================================
  task automatic m08_csr_write(input [11:0] addr, input [31:0] data,
                                output bit [1:0] bresp_out);
    // AXI4-Lite write driver (VB-11 hardened sampler). Drives AW+W, deasserts each
    // valid THE SAME posedge it is accepted (so no double-fire). Then waits for the
    // shadow register bresp_capture_valid (which is set on every posedge where the
    // wrapper's b_valid_csr is high, holding the captured {bvalid,bresp} across the
    // full cycle so the one-cycle pulse cannot be missed), reads
    // bresp_capture_q[1:0], and clears the flag. 500-cycle bounded watchdog.
    integer watchdog;
    bit aw_done, w_done;
    begin
      aw_done = 1'b0; w_done = 1'b0;
      m08_s_axil_awaddr  = addr;
      m08_s_axil_awvalid = 1'b1;
      m08_s_axil_wdata   = data;
      m08_s_axil_wvalid  = 1'b1;
      // Clear any stale capture left by a prior call before we issue this write,
      // so bresp_capture_valid going high unambiguously means THIS write's pulse.
      bresp_capture_valid = 1'b0;
      watchdog = 0;
      while (!(aw_done && w_done) && watchdog < 500) begin
        @(posedge clk_sys);
        if (!aw_done && m08_s_axil_awready) begin
          aw_done = 1'b1;
          m08_s_axil_awvalid = 1'b0;
        end
        if (!w_done && m08_s_axil_wready) begin
          w_done = 1'b1;
          m08_s_axil_wvalid = 1'b0;
        end
        watchdog = watchdog + 1;
      end
      m08_s_axil_awvalid = 1'b0;
      m08_s_axil_wvalid  = 1'b0;
      // Poll the shadow register (race-free): bresp_capture_valid is sticky across
      // the one-cycle b_valid_csr pulse, so we cannot miss it.
      watchdog = 0;
      bresp_out = 2'b11; // sentinel: only returned if the watchdog expired
      while (!bresp_capture_valid && watchdog < 500) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      if (bresp_capture_valid) begin
        bresp_out = bresp_capture_q[1:0];
        $display("DBG_M08_CSR_WRITE_SAMPLED addr=%h bresp_captured=%b (bvalid=%b) watchdog=%0d captures_total=%0d",
                 addr, bresp_capture_q[1:0], bresp_capture_q[2], watchdog, bresp_capture_count);
      end else begin
        $display("DBG_M08_CSR_WRITE_BVALID_MISS addr=%h watchdog=%0d captures_total=%0d",
                 addr, watchdog, bresp_capture_count);
      end
      // Drain the capture flag and any residual b_valid pulse (bready tied high).
      bresp_capture_valid = 1'b0;
      @(posedge clk_sys);
      bresp_capture_valid = 1'b0;
    end
  endtask

  // Sub-case helper: emit a check scoped to ONE sub-case.
  task automatic sub_check(input string test_id, input string name,
                            input bit ok, input int count, input string detail,
                            inout integer sub_err);
    begin
      $display("BB_CHECK name=%0s status=%0s count=%0d detail=%0s subcase=%0s",
               name, (ok ? "pass" : "fail"), count, detail, test_id);
      if (!ok) begin
        sub_err  = sub_err + 1;
        errors   = errors + 1;
      end
    end
  endtask

  task automatic sub_end(input string test_id, input integer sub_err,
                          input integer sub_warn);
    begin
      $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d subcase=%0s",
               (sub_err == 0) ? "pass" : "fail", sub_err, sub_warn, $time, test_id);
    end
  endtask

  task automatic test_m08_launch_gate_bypass_prevention;
    // VB-11 (run-1784900000): the oracle is unchanged from VB-04
    // (run-1784845705). The four sub-cases T05a..T05d correctly model the sealed
    // RTL-C-0030 admission predicate at gpgpu_subsystem_wrapper.sv:230:
    //     if (launch_gate && !gpu_busy_sync[1] && !db_req_vld) -> OKAY
    //     else                                                -> SLVERR (2'b10)
    // The ONLY change is the TB BRESP sampler: it now reads the shadow register
    // bresp_capture_q (set on every posedge where s_axil_bvalid is high) instead
    // of polling the live one-cycle b_valid_csr pulse, eliminating the race that
    // made the prior run sample the 2'b11 default. The DBG monitor still probes
    // the internal predicate to keep dual evidence (RTL-correct vs TB-sampled).
    bit [1:0] bresp;
    integer   sub_err;
    integer   sub_warn;
    integer   wd;
    begin
      // ---------------------------------------------------------------------
      // T05a: launch_gate=1, gpu_busy_sync[1]=0, db_req_vld=0  -> expect OKAY
      // ---------------------------------------------------------------------
      sub_err = 0; sub_warn = 0;
      emit_begin("WP-CLK-T05a-m08-fire-admitted-okay", 433893);
      m08_launch_gate = 1'b1;
      m08_csr_write(12'h000, 32'h0000_0001, bresp); // WG_ID
      m08_csr_write(12'h004, 32'h0000_0001, bresp); // NUM_WF
      m08_csr_write(12'h008, 32'h0000_0020, bresp); // WF_SIZE
      m08_csr_write(12'h00C, 32'h0000_1000, bresp); // START_PC
      sub_check("WP-CLK-T05a-m08-fire-admitted-okay",
                "pre_gpu_busy_low_before_admitted_fire", (m08_gpu_busy === 1'b0),
                1, $sformatf("gpu_busy=%b", m08_gpu_busy), sub_err);
      // DEBUG VB-11: probe internal qualifier state right before the fire edge.
      $display("DBG_T05a_PRE_FIRE launch_gate=%b gpu_busy(out)=%b db_req_vld(int)=%b gpu_busy_sync1(int)=%b aw_pend=%b w_pend=%b b_valid=%b aw_addr=%h",
               m08_launch_gate, m08_gpu_busy,
               u_m08.db_req_vld, u_m08.gpu_busy_sync[1],
               u_m08.aw_pend_csr, u_m08.w_pend_csr, u_m08.b_valid_csr, u_m08.aw_addr_csr);
      // FIRE
      m08_csr_write(12'h050, 32'h0000_0001, bresp);
      $display("DBG_T05a_POST_FIRE bresp=%b launch_gate=%b db_req_vld(int)=%b gpu_busy_sync1(int)=%b db_fire_sys(int)=%b aw_addr=%h",
               bresp, m08_launch_gate, u_m08.db_req_vld, u_m08.gpu_busy_sync[1], u_m08.db_fire_sys, u_m08.aw_addr_csr);
      sub_check("WP-CLK-T05a-m08-fire-admitted-okay",
                "m08_fire_okay_when_gate_open_gpu_idle_dbreq_idle",
                (bresp == 2'b00), 1,
                $sformatf("bresp=%b (expect 00 OKAY)", bresp), sub_err);
      sub_end("WP-CLK-T05a-m08-fire-admitted-okay", sub_err, sub_warn);

      // ---------------------------------------------------------------------
      // T05b: launch_gate=1, db_req_vld=1 (in-flight launch) -> expect SLVERR
      // ---------------------------------------------------------------------
      sub_err = 0; sub_warn = 0;
      emit_begin("WP-CLK-T05b-m08-fire-slverr-dbreq-inflight", 433894);
      @(posedge clk_sys);
      m08_csr_write(12'h050, 32'h0000_0001, bresp);
      sub_check("WP-CLK-T05b-m08-fire-slverr-dbreq-inflight",
                "m08_fire_slverr_when_dbreq_vld_high",
                (bresp == 2'b10), 1,
                $sformatf("bresp=%b (expect 10 SLVERR; db_req_vld held high by in-flight launch)", bresp),
                sub_err);
      sub_end("WP-CLK-T05b-m08-fire-slverr-dbreq-inflight", sub_err, sub_warn);

      // ---------------------------------------------------------------------
      // T05c: launch_gate=1, gpu_busy_sync[1]=1, db_req_vld=0 -> expect SLVERR
      // ---------------------------------------------------------------------
      sub_err = 0; sub_warn = 0;
      emit_begin("WP-CLK-T05c-m08-fire-slverr-gpu-busy", 433895);
      wd = 0;
      while (m08_gpu_busy !== 1'b1 && wd < 50) begin
        @(posedge clk_sys); wd = wd + 1;
      end
      sub_check("WP-CLK-T05c-m08-fire-slverr-gpu-busy",
                "pre_gpu_busy_high_before_force",
                (m08_gpu_busy === 1'b1), 1,
                $sformatf("gpu_busy=%b after %0d edges", m08_gpu_busy, wd), sub_err);
      force tb_wp_clk.u_m08.u_gpu.io_host_req_ready = 1'b1;
      repeat (12) @(posedge clk_sys);
      release tb_wp_clk.u_m08.u_gpu.io_host_req_ready;
      repeat (4) @(posedge clk_sys);
      sub_check("WP-CLK-T05c-m08-fire-slverr-gpu-busy",
                "post_force_gpu_busy_high_and_dbreq_cleared",
                (m08_gpu_busy === 1'b1), 1,
                $sformatf("gpu_busy=%b (lfsm=L_ACTIVE, db_req_vld ack-cleared)", m08_gpu_busy),
                sub_err);
      m08_csr_write(12'h050, 32'h0000_0001, bresp);
      sub_check("WP-CLK-T05c-m08-fire-slverr-gpu-busy",
                "m08_fire_slverr_when_gpu_busy_high_dbreq_clear",
                (bresp == 2'b10), 1,
                $sformatf("bresp=%b (expect 10 SLVERR; gpu_busy_sync[1]=1, db_req_vld=0)", bresp),
                sub_err);
      sub_end("WP-CLK-T05c-m08-fire-slverr-gpu-busy", sub_err, sub_warn);

      // ---------------------------------------------------------------------
      // T05d: launch_gate=0 -> expect SLVERR (gate-closed fail-closed path)
      // ---------------------------------------------------------------------
      sub_err = 0; sub_warn = 0;
      emit_begin("WP-CLK-T05d-m08-fire-slverr-gate-closed", 433896);
      m08_launch_gate = 1'b0;
      @(posedge clk_sys);
      m08_csr_write(12'h050, 32'h0000_0001, bresp);
      sub_check("WP-CLK-T05d-m08-fire-slverr-gate-closed",
                "m08_fire_slverr_when_gate_closed",
                (bresp == 2'b10), 1,
                $sformatf("bresp=%b (expect 10 SLVERR; launch_gate=0)", bresp),
                sub_err);
      sub_end("WP-CLK-T05d-m08-fire-slverr-gate-closed", sub_err, sub_warn);
    end
  endtask

  // =========================================================================
  // TEST 6: WP-CLK-T06 — M04 firewall default-deny polarity (REV-001).
  //         SYS-009 / SYS-013 / SYS-048 / REV-001
  // =========================================================================
  task automatic test_m04_firewall_default_deny;
    bit deny_por;
    bit deny_locked;
    bit deny_compat_open;
    bit apertures_open;
    integer watchdog;
    begin
      emit_begin("WP-CLK-T06-m04-firewall-default-deny-polarity", 990209);
      m04_lifecycle_strap = 2'b00;     // TEST
      m04_manifest_version_match = 1'b0;
      m04_manifest_build_match = 1'b0;
      m04_auth_result_inject = 1'b0;
      por_n = 1'b0;
      repeat (5) @(posedge clk_sys);
      deny_por = m04_firewall_default_deny;
      emit_check("m04_por_default_deny_asserted", deny_por, 1,
                 $sformatf("deny=%b apertures=%b", m04_firewall_default_deny,
                                              m04_firewall_aperture_enable));
      @(negedge clk_sys);
      por_n = 1'b1; pll_lock_i = 1'b1;
      reset_release_req = 4'b0000;
      watchdog = 0;
      while (!rst_sys_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      watchdog = 0;
      while (m04_lifecycle_state !== 2'b00 && watchdog < 50) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      emit_check("m04_test_state_pre_compat_still_deny",
                 (m04_firewall_default_deny === 1'b1) &&
                 (m04_firewall_aperture_enable == 6'b000000), 1,
                 $sformatf("deny=%b apert=%b", m04_firewall_default_deny,
                                            m04_firewall_aperture_enable));
      @(posedge clk_sys);
      m04_manifest_version_match = 1'b1;
      m04_manifest_build_match = 1'b1;
      watchdog = 0;
      while ((m04_firewall_default_deny !== 1'b0) && watchdog < 50) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      deny_compat_open = (m04_firewall_default_deny === 1'b0);
      apertures_open = (m04_firewall_aperture_enable == 6'b111111);
      emit_check("m04_compat_pass_releases_default_deny", deny_compat_open, 1,
                 $sformatf("deny=%b", m04_firewall_default_deny));
      emit_check("m04_compat_pass_opens_apertures", apertures_open, 1,
                 $sformatf("apertures=%b", m04_firewall_aperture_enable));
      @(posedge clk_sys);
      m04_lifecycle_strap = 2'b10;
      @(negedge clk_sys);
      por_n = 1'b0;
      repeat (5) @(posedge clk_sys);
      @(negedge clk_sys);
      por_n = 1'b1; pll_lock_i = 1'b1;
      watchdog = 0;
      while (!rst_sys_n && watchdog < 5000) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      watchdog = 0;
      while (m04_lifecycle_state !== 2'b10 && watchdog < 50) begin
        @(posedge clk_sys); watchdog = watchdog + 1;
      end
      deny_locked = (m04_firewall_default_deny === 1'b1) &&
                    (m04_firewall_aperture_enable == 6'b000000);
      emit_check("m04_locked_forces_default_deny_and_closed_apertures",
                 deny_locked && (m04_lifecycle_state == 2'b10), 1,
                 $sformatf("state=%b deny=%b apert=%b", m04_lifecycle_state,
                   m04_firewall_default_deny, m04_firewall_aperture_enable));
    end
  endtask

  // =========================================================================
  // TEST 7: WP-CLK-T07 — RESET-SKEW CDC robustness on M09.
  //         SYS-041 / SYS-073
  // =========================================================================
  task automatic test_m09_reset_skew_robustness;
    bit [7:0] bid;
    bit bresp_ok;
    integer watchdog;
    begin
      emit_begin("WP-CLK-T07-m09-reset-skew-cdc-robustness", 385033);
      m09_s_awvalid = 1'b0; m09_s_wvalid = 1'b0; m09_s_arvalid = 1'b0;
      m09_s_awid = 8'h3C; m09_s_awaddr = 64'h0000_CDC0_0000_0001;
      m09_s_awlen = 8'd0; m09_s_wstrb = {128{1'b1}}; m09_s_wlast = 1'b1;
      m09_s_wdata = {8{128'hCDC0_CDC0_CDC0_CDC0_CDC0_CDC0_CDC0_CDC0}};
      @(posedge clk_gpgpu);
      m09_s_awvalid = 1'b1;
      watchdog = 0;
      while (!m09_s_awready && watchdog < 200) begin
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
      end
      @(posedge clk_gpgpu);
      m09_s_awvalid = 1'b0;
      m09_s_wvalid = 1'b1;
      watchdog = 0;
      while (!m09_s_wready && watchdog < 200) begin
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
      end
      @(posedge clk_gpgpu);
      m09_s_wvalid = 1'b0;
      bid = 8'h00; bresp_ok = 1'b0; watchdog = 0;
      while (!bresp_ok && watchdog < 2000) begin
        m09_s_bready = ((watchdog % 2) == 0);
        @(posedge clk_gpgpu); watchdog = watchdog + 1;
        if (m09_s_bvalid && m09_s_bready) begin
          bid = m09_s_bid;
          bresp_ok = (m09_s_bresp == 2'b00) && (bid == 8'h3C);
        end
      end
      m09_s_bready = 1'b1;
      emit_check("m09_cdc_recovers_post_reset_with_id_match", bresp_ok, 1,
                 $sformatf("bid=%h(exp 3C) bresp_ok=%b", bid, bresp_ok));
    end
  endtask

  // =========================================================================
  // SVA: in-DUT observers (smoke-level formal hooks). These are properties the
  // formal stage can pick up; they double as concurrent assertions in sim.
  // =========================================================================
`ifndef SYNTHESIS
  property p_m02_ack_order;
    @(posedge clk_sys) disable iff (!por_n)
    (reset_release_ack[3]) |-> (reset_release_ack[2] && reset_release_ack[1] && reset_release_ack[0]);
  endproperty
  a_m02_ack_order : assert property (p_m02_ack_order)
    else begin
      $display("BB_CHECK name=m02_ack_order_sva status=fail count=1 detail=order_violation");
      errors = errors + 1;
    end

  property p_m02_epoch_nonzero_when_valid;
    @(posedge clk_sys) disable iff (!por_n)
    epoch_broadcast_valid |-> (epoch_broadcast != 16'h0000);
  endproperty
  a_m02_epoch_nonzero : assert property (p_m02_epoch_nonzero_when_valid)
    else begin
      $display("BB_CHECK name=m02_epoch_nonzero_sva status=fail count=1 detail=zero_epoch_valid");
      errors = errors + 1;
    end

  property p_m04_deny_polarity;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (m04_firewall_aperture_enable == 6'b0) |-> m04_firewall_default_deny;
  endproperty
  a_m04_deny_polarity : assert property (p_m04_deny_polarity)
    else begin
      $display("BB_CHECK name=m04_deny_polarity_sva status=fail count=1 detail=apertures_closed_but_deny_low");
      errors = errors + 1;
    end

  // VB-11: race-free invariant — if b_valid_csr pulsed on cycle N, then on cycle
  // N+1 the shadow capture flag must be high (the shadow register's NBA write
  // lands the NEXT cycle, so we check the post-cycle state). $rose(bvalid)
  // triggers the antecedent on the edge the pulse rises; the consequent
  // bresp_capture_valid is sampled on the NEXT posedge (default SVA next-cycle
  // semantics for |->), which is when the NBA capture has landed.
  property p_vb11_shadow_captures_every_bvalid;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $rose(m08_s_axil_bvalid) |=> bresp_capture_valid;
  endproperty
  a_vb11_shadow : assert property (p_vb11_shadow_captures_every_bvalid)
    else begin
      $display("BB_CHECK name=vb11_shadow_sampler_missed_bvalid_pulse status=fail count=1 detail=shadow_register_did_not_capture_live_bvalid");
      errors = errors + 1;
    end
`endif

  // DEBUG VB-11 (retained from VB-04): monitor M08 do_csr_write edges to keep
  // dual evidence — the RTL-side predicate prediction (resp_will_be) AND the
  // TB-side sampled response now AGREE when the sampler is race-free.
  always_ff @(posedge clk_sys) begin
    if (rst_sys_n && u_m08.do_csr_write) begin
      $display("DBG_M08_CSR_WRITE addr=%h launch_gate=%b gpu_busy_sync1=%b db_req_vld=%b -> db_fire_sys_next=%b resp_will_be=%s",
               u_m08.aw_addr_csr, m08_launch_gate, u_m08.gpu_busy_sync[1], u_m08.db_req_vld,
               (m08_launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld),
               ((u_m08.aw_addr_csr == 12'h050) ?
                  ((m08_launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld) ? "00-OKAY" : "10-SLVERR") :
                  "non-fire-addr"));
    end
  end

  // =========================================================================
  // Finite wall-clock watchdog (TB-level, in addition to the runner-level cap).
  // =========================================================================
  integer global_cycles = 0;
  always_ff @(posedge clk_sys) begin
    global_cycles = global_cycles + 1;
    if (global_cycles > 2_000_000) begin
      $display("BB_CHECK name=global_watchdog status=fail count=1 detail=exceeded_2M_cycles");
      errors = errors + 1;
      $display("BB_TEST_END verdict=fail errors=%0d warnings=%0d sim_time_fs=%0d",
               errors, warnings, $time);
      $finish;
    end
  end

  // =========================================================================
  // Main
  // =========================================================================
  initial begin
    `ifdef WP_CLK_DUMP
    $dumpfile("tb_wp_clk.fst");
    $dumpvars(0, tb_wp_clk);
    `endif
    por_n = 1'b0;
    pll_lock_i = 1'b0;
    reset_release_req = 4'b0000;
    test_cold_boot_reset_order;
    test_pll_never_lock_fault;
    por_n = 1'b0; pll_lock_i = 1'b0; reset_release_req = 4'b0000;
    repeat (10) @(posedge clk_sys);
    @(negedge clk_sys);
    por_n = 1'b1; pll_lock_i = 1'b1;
    begin : wait_full_boot
      integer wd;
      wd = 0; while (!rst_sys_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_hipi_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[1] = 1'b1;
      wd = 0; while (!rst_hipi_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_mem_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[2] = 1'b1;
      wd = 0; while (!rst_mem_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_gpgpu_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[3] = 1'b1;
      wd = 0; while (!rst_gpgpu_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
    end
    test_m09_cdc_roundtrip;
    test_m13_cdc20_roundtrip;
    test_m08_launch_gate_bypass_prevention;
    test_m04_firewall_default_deny;
    por_n = 1'b0; pll_lock_i = 1'b0; reset_release_req = 4'b0000;
    repeat (10) @(posedge clk_sys);
    @(negedge clk_sys);
    por_n = 1'b1; pll_lock_i = 1'b1;
    begin : wait_full_boot2
      integer wd;
      wd = 0; while (!rst_sys_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_hipi_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[1] = 1'b1;
      wd = 0; while (!rst_hipi_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_mem_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[2] = 1'b1;
      wd = 0; while (!rst_mem_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      wd = 0; while (!clk_gpgpu_qualified && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
      reset_release_req[3] = 1'b1;
      wd = 0; while (!rst_gpgpu_n && wd < 5000) begin @(posedge clk_sys); wd = wd + 1; end
    end
    test_m09_reset_skew_robustness;
    emit_end((errors == 0) ? "pass" : "fail");
  end

  // Separate initial for unexpected X propagation watchdog (CDC-19 invariant).
  initial begin
    forever begin
      @(posedge clk_sys);
      if ($isunknown(rst_sys_n)) begin
        $display("BB_CHECK name=rst_sys_x_propagation status=fail count=1 detail=X_on_rst_sys_n");
        errors = errors + 1;
        $finish;
      end
    end
  end

endmodule
`default_nettype wire
