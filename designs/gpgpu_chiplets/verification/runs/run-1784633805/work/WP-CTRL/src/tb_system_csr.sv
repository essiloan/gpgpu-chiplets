// tb_system_csr.sv  --  WP-CTRL directed testbench
// DUT: system_csr (M05)
// Tests: T-CSR-001..T-CSR-009 (page decode, RW, readback, snapshot pulse, IRQ eq)
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END.
// verif_candidate_id: VER-C-CTRL-1784633805  run_tag: run-1784633805  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_system_csr;

  localparam real CLK_PERIOD = 2.0;
  localparam int  WATCHDOG_CYCLES = 20000;

  logic clk, rst_n;
  int   wd;

  initial clk = 0;
  always #(CLK_PERIOD/2.0) clk = ~clk;

  // ---------------- DUT signals ----------------
  logic [63:0] s_axil_awaddr;
  logic        s_axil_awvalid;
  wire         s_axil_awready;
  logic [31:0] s_axil_wdata;
  logic [3:0]  s_axil_wstrb;
  logic        s_axil_wvalid;
  wire         s_axil_wready;
  wire  [1:0]  s_axil_bresp;
  wire         s_axil_bvalid;
  logic        s_axil_bready;
  logic [63:0] s_axil_araddr;
  logic        s_axil_arvalid;
  wire         s_axil_arready;
  wire  [31:0] s_axil_rdata;
  wire  [1:0]  s_axil_rresp;
  wire         s_axil_rvalid;
  logic        s_axil_rready;
  wire         irq;
  logic        completion_pending = 1'b0;
  logic        first_fault_valid  = 1'b0;
  logic [167:0] first_fault_snapshot = '0;
  logic        ras_alert_pending  = 1'b0;
  logic [2:0]  activity_state = 3'b011;  // OPERATIONAL
  logic [1:0]  lifecycle_state = 2'b01;
  logic [7:0]  boot_status = 8'hFF;
  logic [63:0] counter_snapshot_data = '0;
  logic        counter_snapshot_valid = 1'b0;
  wire  [2:0]  irq_mask;
  wire         snapshot_request;
  wire  [31:0] snapshot_sequence;

  system_csr u_dut (
    .clk_sys                 (clk),
    .rst_sys_n               (rst_n),
    .s_axil_awaddr           (s_axil_awaddr),
    .s_axil_awvalid          (s_axil_awvalid),
    .s_axil_awready          (s_axil_awready),
    .s_axil_wdata            (s_axil_wdata),
    .s_axil_wstrb            (s_axil_wstrb),
    .s_axil_wvalid           (s_axil_wvalid),
    .s_axil_wready           (s_axil_wready),
    .s_axil_bresp            (s_axil_bresp),
    .s_axil_bvalid           (s_axil_bvalid),
    .s_axil_bready           (s_axil_bready),
    .s_axil_araddr           (s_axil_araddr),
    .s_axil_arvalid          (s_axil_arvalid),
    .s_axil_arready          (s_axil_arready),
    .s_axil_rdata            (s_axil_rdata),
    .s_axil_rresp            (s_axil_rresp),
    .s_axil_rvalid           (s_axil_rvalid),
    .s_axil_rready           (s_axil_rready),
    .irq                     (irq),
    .completion_pending      (completion_pending),
    .first_fault_valid       (first_fault_valid),
    .first_fault_snapshot    (first_fault_snapshot),
    .ras_alert_pending       (ras_alert_pending),
    .activity_state          (activity_state),
    .lifecycle_state         (lifecycle_state),
    .boot_status             (boot_status),
    .counter_snapshot_data   (counter_snapshot_data),
    .counter_snapshot_valid  (counter_snapshot_valid),
    .irq_mask                (irq_mask),
    .snapshot_request        (snapshot_request),
    .snapshot_sequence       (snapshot_sequence)
  );

  // ---------------- AXI-Lite master tasks ----------------
  int err_cnt;
  int total_chk;

  task automatic bb_check(input string name,
                           input logic   pass,
                           input int     cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  // AXI-Lite master: drive all stimulus with NBA (<=) so the DUT samples it
  // cleanly on the next posedge with no race against combinational awready.
  task automatic axil_write(input logic [63:0] addr,
                             input logic [31:0] data,
                             input logic [3:0]  wstrb,
                             output logic [1:0] bresp);
    // Drive AW + W simultaneously (both valid together). bready held high.
    s_axil_awaddr  <= addr;
    s_axil_awvalid <= 1'b1;
    s_axil_wdata   <= data;
    s_axil_wstrb   <= wstrb;
    s_axil_wvalid  <= 1'b1;
    s_axil_bready  <= 1'b1;
    // Wait until both AW and W have been accepted (awready+wready handshake)
    forever begin
      @(posedge clk);
      if (s_axil_awready) s_axil_awvalid <= 1'b0;
      if (s_axil_wready)  s_axil_wvalid  <= 1'b0;
      // Once awvalid/wvalid have been dropped, both AW and W were accepted; the
      // loop then just waits for bvalid below. (Removed a stray `void'(1);`
      // no-op that is not a legal statement and broke Verilator 5.050 parsing.)
      if (s_axil_bvalid) begin
        bresp = s_axil_bresp;
        break;
      end
    end
    // Sample and dismiss b
    @(posedge clk);
    s_axil_bready <= 1'b0;
  endtask

  task automatic axil_read(input  logic [63:0] addr,
                            output logic [31:0] rdata,
                            output logic [1:0]  rresp);
    s_axil_araddr  <= addr;
    s_axil_arvalid <= 1'b1;
    s_axil_rready  <= 1'b1;
    forever begin
      @(posedge clk);
      if (s_axil_arready) s_axil_arvalid <= 1'b0;
      if (s_axil_rvalid) begin
        rdata = s_axil_rdata;
        rresp = s_axil_rresp;
        break;
      end
    end
    @(posedge clk);
    s_axil_rready <= 1'b0;
  endtask

  // ---------------- Watchdog ----------------
  always_ff @(posedge clk) begin
    if (!rst_n) wd <= 0;
    else begin
      wd <= wd + 1;
      if (wd >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=CSR_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // ---------------- SVA: AXI-Lite never both valid+ready without handshake collapse ----------------
  // bvalid must deassert after bready handshake (RTL invariant)
  property p_b_handshake;
    @(posedge clk) disable iff (!rst_n)
      (s_axil_bvalid && s_axil_bready) |=> !s_axil_bvalid;
  endproperty
  a_b_handshake: assert property (p_b_handshake)
    else begin $display("BB_CHECK name=CSR_SVA_B_HANDSHAKE status=FAIL count=1"); err_cnt++; end

  // ---------------- Main ----------------
  logic [1:0]  resp_catch;
  logic [31:0] data_catch;
  int          local_err;

  initial begin : test_main
    err_cnt = 0; total_chk = 0;
    s_axil_awaddr  = '0; s_axil_awvalid = 1'b0;
    s_axil_wdata   = '0; s_axil_wstrb   = 4'h0; s_axil_wvalid = 1'b0;
    s_axil_bready  = 1'b0;
    s_axil_araddr  = '0; s_axil_arvalid = 1'b0;
    s_axil_rready  = 1'b0;
    rst_n = 1'b0;
    repeat (5) @(posedge clk);
    rst_n = 1'b1;
    repeat (5) @(posedge clk);

    // ---------------- T-CSR-001: read PAGE0 identity (VEN/DEV) ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-001 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    axil_read(64'h0000_0000_4000_0000, data_catch, resp_catch);
    bb_check("CSR001_P0_ID_OKAY", resp_catch == 2'b00, 1);
    bb_check("CSR001_P0_ID_MAGIC", data_catch == 32'hBABE_0001, 1);
    axil_read(64'h0000_0000_4000_0004, data_catch, resp_catch);
    bb_check("CSR001_P0_REV_OKAY", resp_catch == 2'b00, 1);
    bb_check("CSR001_P0_REV_VAL",  data_catch == 32'h0000_0001, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-002: unmapped page -> DECERR ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-002 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    // Page 1 is owned by M08 gpgpu_cmd_csr_adapter; M05 returns DECERR for it.
    axil_read(64'h0000_0000_4000_1000, data_catch, resp_catch);
    bb_check("CSR002_UNMAPPED_DECERR", resp_catch == 2'b11, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-003: write irq_mask PAGE3 RW ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-003 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    axil_write(64'h0000_0000_4000_3000, 32'h0000_0007, 4'hF, resp_catch);
    bb_check("CSR003_IRQMASK_W_OK", resp_catch == 2'b00, 1);
    axil_read (64'h0000_0000_4000_3010, data_catch, resp_catch);
    bb_check("CSR003_IRQMASK_RDBK", data_catch[2:0] == 3'b111, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-004: write to read-only PAGE0 -> SLVERR ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-004 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    axil_write(64'h0000_0000_4000_0000, 32'hDEAD_BEEF, 4'hF, resp_catch);
    bb_check("CSR004_P0_W_SLVERR", resp_catch == 2'b10, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-005: snapshot write pulse on PAGE4 ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-005 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    counter_snapshot_data  = 64'hCAFE_BABE_DEAD_BEEF;
    @(posedge clk); counter_snapshot_valid = 1'b1;
    @(posedge clk); counter_snapshot_valid = 1'b0;
    axil_write(64'h0000_0000_4000_4000, 32'h1234_5678, 4'hF, resp_catch);
    bb_check("CSR005_SNAP_W_OK", resp_catch == 2'b00, 1);
    axil_read (64'h0000_0000_4000_4000, data_catch, resp_catch);
    bb_check("CSR005_SNAP_SEQ_RDBK", data_catch == 32'h1234_5678, 1);
    axil_read (64'h0000_0000_4000_4004, data_catch, resp_catch);
    bb_check("CSR005_SNAP_DATALO", data_catch == 32'hDEAD_BEEF, 1);
    axil_read (64'h0000_0000_4000_4008, data_catch, resp_catch);
    bb_check("CSR005_SNAP_DATAHI", data_catch == 32'hCAFE_BABE, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-006: IRQ equation ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-006 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    // mask=7, all sources active => irq=1
    completion_pending = 1'b1; first_fault_valid = 1'b1; ras_alert_pending = 1'b1;
    repeat (3) @(posedge clk);
    bb_check("CSR006_IRQ_ALL_ACTIVE", irq == 1'b1, 1);
    // mask=0, all sources active => irq=0
    axil_write(64'h0000_0000_4000_3000, 32'h0000_0000, 4'hF, resp_catch);
    repeat (3) @(posedge clk);
    bb_check("CSR006_IRQ_MASKED_OFF", irq == 1'b0, 1);
    // mask=2 (first_fault), only completion active => irq=0
    axil_write(64'h0000_0000_4000_3000, 32'h0000_0002, 4'hF, resp_catch);
    completion_pending = 1'b1; first_fault_valid = 1'b0; ras_alert_pending = 1'b0;
    repeat (3) @(posedge clk);
    bb_check("CSR006_IRQ_MASKED_MISMATCH", irq == 1'b0, 1);
    // mask=2 and first_fault active => irq=1
    first_fault_valid = 1'b1;
    repeat (3) @(posedge clk);
    bb_check("CSR006_IRQ_MASKED_HIT", irq == 1'b1, 1);
    completion_pending = 1'b0; first_fault_valid = 1'b0; ras_alert_pending = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-007: first-fault snapshot readback (168b as 6 words) ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-007 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    // Drive the first-fault snapshot AND its valid input. M05 exposes PAGE2
    // offset 0x004 as {31'd0, first_fault_valid} (system_csr.sv:253); the valid
    // bit is a CSR *input* the TB owns. T-CSR-006 cleared first_fault_valid, so
    // this test must re-assert it to exercise the sticky-snapshot readback path.
    // (This is CSR input stimulus only; it does not model or touch the M01
    // first-fault aggregator conservation contract, which owns event production.)
    first_fault_snapshot = 168'h0001_1234_5678_DEAD_0004_AAAA_BBBB_CCCC_DDDD_EEEE;
    first_fault_valid    = 1'b1;
    @(posedge clk);
    axil_read(64'h0000_0000_4000_2004, data_catch, resp_catch);  // first_fault_valid
    bb_check("CSR007_FF_VALID_BIT", data_catch[0] == 1'b1, 1);
    axil_read(64'h0000_0000_4000_2008, data_catch, resp_catch);
    bb_check("CSR007_FF_W0", data_catch == first_fault_snapshot[31:0], 1);
    axil_read(64'h0000_0000_4000_201C, data_catch, resp_catch);
    bb_check("CSR007_FF_EPOCH_HI", data_catch == {16'd0, first_fault_snapshot[167:152]}, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-008: PAGE3 read-only offsets after RW return activity/lifecycle/boot ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-008 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    activity_state = 3'b100; lifecycle_state = 2'b10; boot_status = 8'hAB;
    repeat (2) @(posedge clk);
    axil_read(64'h0000_0000_4000_3000, data_catch, resp_catch);
    bb_check("CSR008_ACT_STATE_RDBK", data_catch[2:0] == 3'b100, 1);
    axil_read(64'h0000_0000_4000_3004, data_catch, resp_catch);
    bb_check("CSR008_LC_STATE_RDBK", data_catch[1:0] == 2'b10, 1);
    axil_read(64'h0000_0000_4000_3008, data_catch, resp_catch);
    bb_check("CSR008_BOOT_STATUS_RDBK", data_catch[7:0] == 8'hAB, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-CSR-009-TOGGLE: walking-1/0 on control inputs ----------------
    $display("BB_TEST_BEGIN test_id=T-CSR-009-TOGGLE seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    completion_pending = 0; first_fault_valid = 0; ras_alert_pending = 0;
    repeat (2) @(posedge clk); bb_check("CSR009_IN_ALL0", irq == 1'b0, 1);
    completion_pending = 1; repeat (2) @(posedge clk);
    bb_check("CSR009_IN_CP_1", irq == 1'b0, 1);  // mask still 2
    completion_pending = 0; first_fault_valid = 1; repeat (2) @(posedge clk);
    bb_check("CSR009_IN_FF_1", irq == 1'b1, 1);
    first_fault_valid = 0; ras_alert_pending = 1; repeat (2) @(posedge clk);
    bb_check("CSR009_IN_RA_1", irq == 1'b0, 1);
    ras_alert_pending = 0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // Final summary marker for downstream self_test parser
    $display("BB_TEST_BEGIN test_id=T-CSR-SUMMARY seed=0 candidate=VER-C-CTRL-1784633805");
    $display("BB_CHECK name=CSR_TOTAL status=%s count=%0d", (err_cnt==0)?"PASS":"FAIL", total_chk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, $realtime);

    $finish;
  end

endmodule
`default_nettype wire
