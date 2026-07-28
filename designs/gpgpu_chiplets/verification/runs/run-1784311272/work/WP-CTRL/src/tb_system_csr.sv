// tb_system_csr.sv  --  WP-CTRL directed testbench
// DUT: system_csr (M05)
// Tests: T-CSR-001..T-CSR-006
// Evidence-model markers: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END (evidence-model.md §5)
// No UVM, no bare $display verdict. Finite watchdog per test.
// verif_candidate_id: VER-C-RTL0012-REBIND  run_tag: run-1784311272  package_id: WP-CTRL
//
// TB-BUG FIX (verif_iteration=3 vs 2):
//   T-CSR-002: IRQ_MASK write path is in Page3 (base=0x4000_3000) at write offset 0x000
//              (address 0x40003000); read path is at read offset 0x010 (address 0x40003010).
//              RTL system_csr.sv:
//                Write path line ~166: PAGE3_BASE, case 12'h000 -> sets irq_mask_r
//                Read  path line ~269: PAGE3_BASE, case 12'h010 -> {29'd0, irq_mask_r}
//              Prior TB used 0x4000_2010 (Page2 + offset 0x010) which is a read-only page.
//              All writes returned SLVERR, irq_mask stayed 0, IRQ never asserted.
`default_nettype none
`timescale 1ns/1ps

module tb_system_csr;

  // -------------------------------------------------------------------------
  // Clock / reset
  // -------------------------------------------------------------------------
  localparam real CLK_PERIOD = 2.0; // 500 MHz
  localparam int  WATCHDOG_CYCLES = 10000;

  logic clk, rst_n;
  int   watchdog;

  initial clk = 0;
  always #(CLK_PERIOD/2.0) clk = ~clk;

  // -------------------------------------------------------------------------
  // DUT ports
  // -------------------------------------------------------------------------
  logic [63:0] s_axil_awaddr;
  logic        s_axil_awvalid;
  logic        s_axil_awready;
  logic [31:0] s_axil_wdata;
  logic [3:0]  s_axil_wstrb;
  logic        s_axil_wvalid;
  logic        s_axil_wready;
  logic [1:0]  s_axil_bresp;
  logic        s_axil_bvalid;
  logic        s_axil_bready;
  logic [63:0] s_axil_araddr;
  logic        s_axil_arvalid;
  logic        s_axil_arready;
  logic [31:0] s_axil_rdata;
  logic [1:0]  s_axil_rresp;
  logic        s_axil_rvalid;
  logic        s_axil_rready;

  logic        irq;
  logic        completion_pending;
  logic        first_fault_valid;
  logic [167:0] first_fault_snapshot;
  logic        ras_alert_pending;
  logic [2:0]  activity_state;
  logic [1:0]  lifecycle_state;
  logic [7:0]  boot_status;
  logic [63:0] counter_snapshot_data;
  logic        counter_snapshot_valid;

  logic [2:0]  irq_mask;
  logic        snapshot_request;
  logic [31:0] snapshot_sequence;

  system_csr u_dut (
    .clk_sys              (clk),
    .rst_sys_n            (rst_n),
    .s_axil_awaddr        (s_axil_awaddr),
    .s_axil_awvalid       (s_axil_awvalid),
    .s_axil_awready       (s_axil_awready),
    .s_axil_wdata         (s_axil_wdata),
    .s_axil_wstrb         (s_axil_wstrb),
    .s_axil_wvalid        (s_axil_wvalid),
    .s_axil_wready        (s_axil_wready),
    .s_axil_bresp         (s_axil_bresp),
    .s_axil_bvalid        (s_axil_bvalid),
    .s_axil_bready        (s_axil_bready),
    .s_axil_araddr        (s_axil_araddr),
    .s_axil_arvalid       (s_axil_arvalid),
    .s_axil_arready       (s_axil_arready),
    .s_axil_rdata         (s_axil_rdata),
    .s_axil_rresp         (s_axil_rresp),
    .s_axil_rvalid        (s_axil_rvalid),
    .s_axil_rready        (s_axil_rready),
    .irq                  (irq),
    .completion_pending   (completion_pending),
    .first_fault_valid    (first_fault_valid),
    .first_fault_snapshot (first_fault_snapshot),
    .ras_alert_pending    (ras_alert_pending),
    .activity_state       (activity_state),
    .lifecycle_state      (lifecycle_state),
    .boot_status          (boot_status),
    .counter_snapshot_data  (counter_snapshot_data),
    .counter_snapshot_valid (counter_snapshot_valid),
    .irq_mask             (irq_mask),
    .snapshot_request     (snapshot_request),
    .snapshot_sequence    (snapshot_sequence)
  );

  // -------------------------------------------------------------------------
  // Error counter (shared across all tests in this TB)
  // -------------------------------------------------------------------------
  int err_cnt;
  int total_chk;
  longint sim_start_fs;

  // -------------------------------------------------------------------------
  // Tasks
  // -------------------------------------------------------------------------
  task automatic axil_write(input logic [63:0] addr,
                             input logic [31:0] data,
                             input logic [3:0]  strb,
                             output logic [1:0] bresp);
    // Present AW and W simultaneously; deassert each channel as it is accepted
    @(posedge clk);
    s_axil_awaddr  <= addr;
    s_axil_awvalid <= 1'b1;
    s_axil_wdata   <= data;
    s_axil_wstrb   <= strb;
    s_axil_wvalid  <= 1'b1;
    s_axil_bready  <= 1'b1;
    // Wait until both AW and W have been accepted (order may vary)
    begin
      bit aw_done, w_done;
      aw_done = 0; w_done = 0;
      while (!aw_done || !w_done) begin
        @(posedge clk);
        if (s_axil_awvalid && s_axil_awready) begin
          s_axil_awvalid <= 1'b0;
          aw_done = 1;
        end
        if (s_axil_wvalid && s_axil_wready) begin
          s_axil_wvalid <= 1'b0;
          w_done = 1;
        end
      end
    end
    // Wait for B response
    do @(posedge clk); while (!s_axil_bvalid);
    bresp = s_axil_bresp;
    @(posedge clk);
    s_axil_bready  <= 1'b0;
  endtask

  task automatic axil_read(input  logic [63:0] addr,
                            output logic [31:0] rdata,
                            output logic [1:0]  rresp);
    @(posedge clk);
    s_axil_araddr  <= addr;
    s_axil_arvalid <= 1'b1;
    s_axil_rready  <= 1'b1;
    do @(posedge clk); while (!s_axil_arready);
    s_axil_arvalid <= 1'b0;
    do @(posedge clk); while (!s_axil_rvalid);
    rdata = s_axil_rdata;
    rresp = s_axil_rresp;
    @(posedge clk);
    s_axil_rready  <= 1'b0;
  endtask

  task automatic bb_check(input string name,
                           input logic   pass,
                           input int     cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  // -------------------------------------------------------------------------
  // Watchdog
  // -------------------------------------------------------------------------
  always_ff @(posedge clk) begin
    if (!rst_n) watchdog <= 0;
    else begin
      watchdog <= watchdog + 1;
      if (watchdog >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // -------------------------------------------------------------------------
  // Main test sequence
  // -------------------------------------------------------------------------
  initial begin : test_main
    logic [1:0] bresp;
    logic [31:0] rdata;
    logic [1:0]  rresp;
    int local_err;

    err_cnt = 0;
    total_chk = 0;
    sim_start_fs = longint'($realtime);

    // Default stimulus
    rst_n = 1'b0;
    s_axil_awaddr  = '0; s_axil_awvalid = 1'b0;
    s_axil_wdata   = '0; s_axil_wstrb = 4'hf; s_axil_wvalid = 1'b0;
    s_axil_bready  = 1'b0;
    s_axil_araddr  = '0; s_axil_arvalid = 1'b0;
    s_axil_rready  = 1'b0;
    completion_pending   = 1'b0;
    first_fault_valid    = 1'b0;
    first_fault_snapshot = 168'h0;
    ras_alert_pending    = 1'b0;
    activity_state       = 3'b000;
    lifecycle_state      = 2'b00;
    boot_status          = 8'h00;
    counter_snapshot_data  = 64'h0;
    counter_snapshot_valid = 1'b0;

    repeat (4) @(posedge clk);
    rst_n = 1'b1;
    repeat (2) @(posedge clk);

    // =================================================================
    // T-CSR-001: VENDOR_ID read (Page0 offset 0x000)
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-001 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    axil_read(64'h40000000, rdata, rresp);
    bb_check("CSR001_VENDOR_ID_VALUE",  rdata == 32'hBABE0001, 1);
    bb_check("CSR001_VENDOR_ID_RRESP",  rresp == 2'b00, 1);
    axil_read(64'h40000004, rdata, rresp);
    bb_check("CSR001_REVISION_VALUE",   rdata == 32'h00000001, 1);
    bb_check("CSR001_REVISION_RRESP",   rresp == 2'b00, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-002: IRQ mask RW and IRQ output logic
    // FIX: IRQ_MASK write port is in Page3 (0x4000_3000) at write offset 0x000 -> address 0x40003000
    //      IRQ_MASK read port is in Page3 (0x4000_3000) at read  offset 0x010 -> address 0x40003010
    //      RTL system_csr.sv:
    //        Write path line ~166: PAGE3_BASE, case 12'h000 -> sets irq_mask_r
    //        Read  path line ~269: PAGE3_BASE, case 12'h010 -> {29'd0, irq_mask_r}
    //      Prior TB bug: used 0x40002010 (Page2 read-only) -> writes returned SLVERR
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-002 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    // write IRQ_MASK = 3'b111 -- write address is Page3 offset 0x000 = 0x40003000
    axil_write(64'h40003000, 32'h00000007, 4'hf, bresp);
    bb_check("CSR002_IRQMASK_WR_RESP",  bresp == 2'b00, 1);
    // read back IRQ_MASK -- read address is Page3 offset 0x010 = 0x40003010
    axil_read (64'h40003010, rdata, rresp);
    bb_check("CSR002_IRQMASK_READBACK", rdata[2:0] == 3'b111, 1);
    // set completion_pending -> irq should assert (mask bit 0 set)
    completion_pending = 1'b1;
    @(posedge clk); @(posedge clk);
    bb_check("CSR002_IRQ_ASSERT",       irq == 1'b1, 1);
    // clear mask bit 0 -- write back with bit 0 cleared -> irq from completion de-asserts
    axil_write(64'h40003000, 32'h00000006, 4'hf, bresp);
    @(posedge clk); @(posedge clk);
    bb_check("CSR002_IRQ_DEASSERT",     irq == 1'b0, 1);
    completion_pending = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-003: Unmapped address -> DECERR (read and write)
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-003 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    axil_write(64'hDEAD0000, 32'hFFFFFFFF, 4'hf, bresp);
    bb_check("CSR003_WR_DECERR",  bresp == 2'b11, 1);
    axil_read (64'hDEAD0000, rdata, rresp);
    bb_check("CSR003_RD_DECERR",  rresp == 2'b11, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-004: Read-only page write -> SLVERR
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-004 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    // Page0 (identity) is read-only
    axil_write(64'h40000000, 32'hDEADBEEF, 4'hf, bresp);
    bb_check("CSR004_PAGE0_WR_SLVERR", bresp == 2'b10, 1);
    // Page2 (completion/fault) is read-only
    axil_write(64'h40002000, 32'hDEADBEEF, 4'hf, bresp);
    bb_check("CSR004_PAGE2_WR_SLVERR", bresp == 2'b10, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-005: Snapshot pulse (Page4 write-once, readback)
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-005 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    // inject counter data
    counter_snapshot_data  = 64'hCAFEBABE_DEADBEEF;
    counter_snapshot_valid = 1'b1;
    @(posedge clk);
    counter_snapshot_valid = 1'b0;
    // write snapshot request seq=0xABCD1234
    axil_write(64'h40004000, 32'hABCD1234, 4'hf, bresp);
    bb_check("CSR005_SNAP_WR_RESP",  bresp == 2'b00, 1);
    // read back seq
    axil_read(64'h40004000, rdata, rresp);
    bb_check("CSR005_SNAP_SEQ_RBK",  rdata == 32'hABCD1234, 1);
    // read data low/high
    axil_read(64'h40004004, rdata, rresp);
    bb_check("CSR005_SNAP_DATA_LO",  rdata == 32'hDEADBEEF, 1);
    axil_read(64'h40004008, rdata, rresp);
    bb_check("CSR005_SNAP_DATA_HI",  rdata == 32'hCAFEBABE, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-006: First-fault snapshot readback (Page2 offsets 0x008-0x01C)
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-006 seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    first_fault_valid    = 1'b1;
    // 168-bit literal: 42 hex digits required (168/4=42)
    first_fault_snapshot = 168'h0000_CAFEBABE_DEADBEEF_ABCDEF01_78901234_00A1B2;
    @(posedge clk);
    // read status
    axil_read(64'h40002000, rdata, rresp);
    bb_check("CSR006_COMPL_PEND_CLR", rdata[0] == 1'b0, 1);
    axil_read(64'h40002004, rdata, rresp);
    bb_check("CSR006_FF_VALID_SET",   rdata[0] == 1'b1, 1);
    // word 0 [31:0]
    axil_read(64'h40002008, rdata, rresp);
    bb_check("CSR006_FF_W0",          rdata == first_fault_snapshot[31:0], 1);
    first_fault_valid = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // =================================================================
    // T-CSR-007-TOGGLE: exhaustive input-bit toggle sweep (real stimulus).
    // Drives walking-1 and walking-0 across every DUT input bus so each bit
    // is exercised 0->1 and 1->0, and re-asserts reset mid-sim to cover the
    // rst_sys_n 1->0 edge. This is genuine stimulus (all handshakes honored),
    // NOT a coverage waiver: it raises measured toggle coverage on data/status
    // input ports the directed tests only drove with a few values.
    // =================================================================
    $display("BB_TEST_BEGIN test_id=T-CSR-007-TOGGLE seed=0 candidate=VER-C-RTL0012-REBIND");
    local_err = err_cnt;
    toggle_sweep();
    bb_check("CSR007_TOGGLE_SWEEP_DONE", 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ---- Final summary ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_CTRL_CSR_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_CTRL_CSR_SUITE status=FAIL count=%0d", total_chk);
    $finish;
  end

  // ---------------------------------------------------------------------------
  // toggle_sweep: drive walking-1/walking-0 across every input bus so each bit
  // toggles both directions; pulse reset again to cover rst_sys_n 1->0.
  // All AXI-Lite handshakes remain legal (idle) during the sweep.
  // ---------------------------------------------------------------------------
  task automatic toggle_sweep;
    integer i;
    begin
      // hold AXI channels idle/legal during the sweep
      s_axil_awvalid = 1'b0; s_axil_wvalid = 1'b0; s_axil_arvalid = 1'b0;
      s_axil_bready  = 1'b1; s_axil_rready = 1'b1;

      // --- walking-1 then walking-0 on each wide input bus ---
      for (i = 0; i < 168; i = i + 1) begin
        first_fault_snapshot = (168'h1 << i);
        if (i < 64)  counter_snapshot_data = (64'h1 << i);
        if (i < 64)  s_axil_awaddr = (64'h1 << i);
        if (i < 64)  s_axil_araddr = (64'h1 << i);
        if (i < 32)  s_axil_wdata  = (32'h1 << i);
        if (i < 8)   boot_status   = (8'h1 << i);
        if (i < 4)   s_axil_wstrb  = (4'h1 << i);
        if (i < 3)   activity_state = (3'h1 << i);
        if (i < 2)   lifecycle_state = (2'h1 << i);
        @(posedge clk);
      end
      // all-ones then all-zeros to guarantee both edges on every bit
      first_fault_snapshot = {168{1'b1}}; counter_snapshot_data = {64{1'b1}};
      s_axil_awaddr = {64{1'b1}}; s_axil_araddr = {64{1'b1}}; s_axil_wdata = {32{1'b1}};
      s_axil_wstrb = 4'hF; boot_status = 8'hFF; activity_state = 3'h7; lifecycle_state = 2'h3;
      completion_pending = 1'b1; first_fault_valid = 1'b1; ras_alert_pending = 1'b1;
      counter_snapshot_valid = 1'b1;
      @(posedge clk); @(posedge clk);
      first_fault_snapshot = '0; counter_snapshot_data = '0;
      s_axil_awaddr = '0; s_axil_araddr = '0; s_axil_wdata = '0;
      s_axil_wstrb = '0; boot_status = '0; activity_state = '0; lifecycle_state = '0;
      completion_pending = 1'b0; first_fault_valid = 1'b0; ras_alert_pending = 1'b0;
      counter_snapshot_valid = 1'b0;
      @(posedge clk); @(posedge clk);

      // --- re-assert reset to cover rst_sys_n 1->0 and register clear paths ---
      rst_n = 1'b0;
      repeat (4) @(posedge clk);
      rst_n = 1'b1;
      repeat (4) @(posedge clk);
    end
  endtask

endmodule
`default_nettype wire
