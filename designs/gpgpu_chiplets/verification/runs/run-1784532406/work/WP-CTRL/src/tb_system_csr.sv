// tb_system_csr.sv -- WP-CTRL directed testbench for system_csr (M05)
// Profile: system-gpgpu-no-uvm (directed + scoreboard + SVA, no UVM).
// Bound to: RTL-C-0017, run-1784532406, VERIF-gpgpu_chiplets-1784532406
// Scope: AXI4-Lite R/W to identity/fault/system-ctrl/snapshot pages; W1Pulse
//        SNAPSHOT_REQUEST; sticky first_fault_snapshot read-back; irq equation;
//        DECERR on unmapped page; SLVERR on RO pages.
// Evidence markers: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END (evidence-model.md §5).
`default_nettype none
`timescale 1ns/1ps

module tb_system_csr;
  // ---------------------- DUT instance ----------------------
  logic         clk_sys;
  logic         rst_sys_n;
  logic [63:0]  s_axil_awaddr;
  logic         s_axil_awvalid;
  wire          s_axil_awready;
  logic [31:0]  s_axil_wdata;
  logic [3:0]   s_axil_wstrb;
  logic         s_axil_wvalid;
  wire          s_axil_wready;
  wire  [1:0]   s_axil_bresp;
  wire          s_axil_bvalid;
  logic         s_axil_bready;
  logic [63:0]  s_axil_araddr;
  logic         s_axil_arvalid;
  wire          s_axil_arready;
  wire  [31:0]  s_axil_rdata;
  wire  [1:0]   s_axil_rresp;
  wire          s_axil_rvalid;
  logic         s_axil_rready;

  wire          irq;
  logic         completion_pending = 1'b0;
  logic         first_fault_valid = 1'b0;
  logic [167:0] first_fault_snapshot = 168'd0;
  logic         ras_alert_pending = 1'b0;
  logic [2:0]   activity_state = 3'b000;
  logic [1:0]   lifecycle_state = 2'b00;
  logic [7:0]   boot_status = 8'h00;
  logic [63:0]  counter_snapshot_data = 64'd0;
  logic         counter_snapshot_valid = 1'b0;
  wire  [2:0]   irq_mask;
  wire          snapshot_request;
  wire [31:0]   snapshot_sequence;

  system_csr dut (
    .clk_sys, .rst_sys_n,
    .s_axil_awaddr, .s_axil_awvalid, .s_axil_awready,
    .s_axil_wdata, .s_axil_wstrb, .s_axil_wvalid, .s_axil_wready,
    .s_axil_bresp, .s_axil_bvalid, .s_axil_bready,
    .s_axil_araddr, .s_axil_arvalid, .s_axil_arready,
    .s_axil_rdata, .s_axil_rresp, .s_axil_rvalid, .s_axil_rready,
    .irq,
    .completion_pending, .first_fault_valid, .first_fault_snapshot,
    .ras_alert_pending, .activity_state, .lifecycle_state, .boot_status,
    .counter_snapshot_data, .counter_snapshot_valid,
    .irq_mask, .snapshot_request, .snapshot_sequence
  );

  // ---------------------- Clock / reset ----------------------
  localparam CLK_PERIOD_NS = 2.0;   // 500 MHz
  initial clk_sys = 1'b0;
  always #(CLK_PERIOD_NS/2.0) clk_sys = ~clk_sys;

  // Finite watchdog: 100k cycles cap (200us)
  initial begin
    #(CLK_PERIOD_NS * 200_000);
    $display("BB_CHECK name=WATCHDOG_EXPIRED status=FAIL count=1");
    $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
    $finish;
  end

  // ---------------------- Marker protocol helpers ----------------------
  localparam string CAND = "VER-run-1784532406";
  integer errors = 0;

  task automatic emit_check(input string name, input bit ok);
    begin
      $display("BB_CHECK name=%s status=%s count=%0d",
               name, ok ? "PASS" : "FAIL", 1);
      if (!ok) errors = errors + 1;
    end
  endtask

  // AXI4-Lite write: drive AW+W, await B
  task automatic axil_write(input logic [63:0] addr,
                            input logic [31:0] data,
                            input logic [3:0]  strb,
                            output logic [1:0] resp);
    integer guard;
    begin
      @(posedge clk_sys);
      s_axil_awaddr  <= addr;
      s_axil_awvalid <= 1'b1;
      s_axil_wdata   <= data;
      s_axil_wstrb   <= strb;
      s_axil_wvalid  <= 1'b1;
      s_axil_bready  <= 1'b1;
      guard = 0;
      while (!(s_axil_bvalid) && guard < 5000) begin
        @(posedge clk_sys); guard = guard + 1;
      end
      resp = s_axil_bresp;
      @(posedge clk_sys);
      s_axil_awvalid <= 1'b0;
      s_axil_wvalid  <= 1'b0;
      s_axil_bready  <= 1'b0;
    end
  endtask

  task automatic axil_read(input logic [63:0] addr,
                           output logic [31:0] data,
                           output logic [1:0]  resp);
    integer guard;
    begin
      @(posedge clk_sys);
      s_axil_araddr  <= addr;
      s_axil_arvalid <= 1'b1;
      s_axil_rready  <= 1'b1;
      guard = 0;
      while (!s_axil_rvalid && guard < 5000) begin
        @(posedge clk_sys); guard = guard + 1;
      end
      data = s_axil_rdata;
      resp = s_axil_rresp;
      @(posedge clk_sys);
      s_axil_arvalid <= 1'b0;
      s_axil_rready  <= 1'b0;
    end
  endtask

  // ---------------------- Stimulus ----------------------
  logic [31:0] rdata;
  logic [1:0]  rresp;
  logic [1:0]  wresp;

  // SVA: default-deny (DECERR) on fully unmapped page
  localparam logic [63:0] UNMAPPED_ADDR = 64'h0000_0000_4000_5000; // page 5 — not decoded
  default disable iff (!rst_sys_n);
  decerr_unmapped: assert property (
    @(posedge clk_sys)
    (s_axil_arvalid && s_axil_araddr == UNMAPPED_ADDR) |-> ##[1:6] (s_axil_rvalid && s_axil_rresp == 2'b11)
  ) else begin $display("BB_CHECK name=SVA_DECERR_UNMAPPED status=FAIL count=1"); errors=errors+1; end

  // SVA: BVALID is stable until BREADY (AXI stability)
  bvalid_stable: assert property (
    @(posedge clk_sys)
    (s_axil_bvalid && !s_axil_bready) |=> $stable(s_axil_bresp)
  ) else begin $display("BB_CHECK name=SVA_BRESP_STABLE status=FAIL count=1"); errors=errors+1; end

  initial begin
    // Reset stimulus
    s_axil_awaddr  = 64'd0; s_axil_awvalid = 1'b0;
    s_axil_wdata   = 32'd0; s_axil_wstrb = 4'd0; s_axil_wvalid = 1'b0;
    s_axil_bready  = 1'b0;
    s_axil_araddr  = 64'd0; s_axil_arvalid = 1'b0;
    s_axil_rready  = 1'b0;
    rst_sys_n      = 1'b0;
    repeat (10) @(posedge clk_sys);
    rst_sys_n      = 1'b1;
    repeat (4) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=T-CSR-001 seed=0 candidate=%s", CAND);

    // ---------- T-CSR-001: identity page reads ----------
    axil_read(64'h0000_0000_4000_0000, rdata, rresp);
    emit_check("IDENT_VENDOR_DEV", (rdata == 32'hBABE_0001) && (rresp == 2'b00));
    axil_read(64'h0000_0000_4000_0004, rdata, rresp);
    emit_check("IDENT_REVISION",   (rdata == 32'h0000_0001) && (rresp == 2'b00));

    // ---------- T-CSR-002: first-fault snapshot sticky read-back ----------
    first_fault_valid     = 1'b1;
    first_fault_snapshot  = 168'h0001_22223333_44445555_66667777_88889999_AAAA;
    @(posedge clk_sys);
    axil_read(64'h0000_0000_4000_2004, rdata, rresp);
    emit_check("FF_VALID_BIT", (rdata[0] == 1'b1) && (rresp == 2'b00));
    // Snapshot 6 words
    axil_read(64'h0000_0000_4000_2008, rdata, rresp);
    emit_check("FF_W0_LSB", (rdata == first_fault_snapshot[31:0]) && (rresp == 2'b00));
    axil_read(64'h4000_201C, rdata, rresp);
    emit_check("FF_W5_TOP16", (rdata == {16'd0, first_fault_snapshot[167:152]}) && (rresp == 2'b00));

    // ---------- T-CSR-003: RW irq_mask (page 3 offset 0) ----------
    axil_write(64'h4000_3000, 32'h0000_0007, 4'hF, wresp);
    emit_check("IRQ_MASK_WR_OKAY", (wresp == 2'b00));
    axil_read (64'h4000_3010, rdata, rresp);
    emit_check("IRQ_MASK_RD_BACK", (rdata[2:0] == 3'b111) && (rresp == 2'b00));

    // ---------- T-CSR-004: irq equation ----------
    // irq = |(irq_mask & {ras_alert, first_fault_valid, completion_pending})
    ras_alert_pending    = 1'b0;
    completion_pending   = 1'b1;
    @(posedge clk_sys); #1;
    emit_check("IRQ_EQ_COMPLETION", (irq == 1'b1));
    completion_pending   = 1'b0;
    @(posedge clk_sys); #1;
    emit_check("IRQ_EQ_ZERO",       (irq == 1'b0));

    // ---------- T-CSR-005: RO page write -> SLVERR ----------
    axil_write(64'h4000_0000, 32'hDEAD_BEEF, 4'hF, wresp);
    emit_check("RO_PAGE_SLVERR", (wresp == 2'b10));

    // ---------- T-CSR-006: unmapped page read -> DECERR ----------
    axil_read(UNMAPPED_ADDR, rdata, rresp);
    emit_check("UNMAPPED_DECERR", (rresp == 2'b11));

    // ---------- T-CSR-007: W1Pulse SNAPSHOT_REQUEST ----------
    snapshot_request_seen: assert property (
      @(posedge clk_sys)
      (snapshot_request === 1'b1) |-> !($past(snapshot_request === 1'b1, 1) && rst_sys_n)
    ) else begin $display("BB_CHECK name=SVA_SNAPSHOT_PULSE status=FAIL count=1"); errors=errors+1; end
    counter_snapshot_data  = 64'hCAFE_BABE_DEAD_BEEF;
    counter_snapshot_valid = 1'b1;
    @(posedge clk_sys);
    counter_snapshot_valid = 1'b0;
    axil_write(64'h4000_4000, 32'h0000_1234, 4'hF, wresp);
    emit_check("SNAPSHOT_REQ_OKAY", (wresp == 2'b00));
    // captured data should be visible at 0x4000_4004 / 0x4000_4008
    axil_read(64'h4000_4004, rdata, rresp);
    emit_check("SNAP_DATA_LO", (rdata == 32'hDEAD_BEEF) && (rresp == 2'b00));
    axil_read(64'h4000_4008, rdata, rresp);
    emit_check("SNAP_DATA_HI", (rdata == 32'hCAFE_BABE) && (rresp == 2'b00));
    axil_read(64'h4000_4000, rdata, rresp);
    emit_check("SNAPSHOT_SEQ", (rdata == 32'h0000_1234) && (rresp == 2'b00));

    repeat (5) @(posedge clk_sys);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime);
    if (errors > 0) $finish(1); else $finish(0);
  end

  // coverage hooks
  covergroup cg_csr @(posedge clk_sys);
    cp_aw_addr_page: coverpoint dut.aw_addr_r & ~64'hFFF {
      bins p0_id  = {64'h0000_0000_4000_0000};
      bins p2_ff   = {64'h0000_0000_4000_2000};
      bins p3_sys  = {64'h0000_0000_4000_3000};
      bins p4_snap = {64'h0000_0000_4000_4000};
    }
    cp_bresp: coverpoint dut.b_resp_r {
      bins okay   = {2'b00};
      bins slverr = {2'b10};
      bins decerr = {2'b11};
    }
    cp_irq: coverpoint irq;
    cx_page_resp: cross cp_aw_addr_page, cp_bresp;
  endgroup
  cg_csr u_cg_csr = new();

endmodule
`default_nettype wire
