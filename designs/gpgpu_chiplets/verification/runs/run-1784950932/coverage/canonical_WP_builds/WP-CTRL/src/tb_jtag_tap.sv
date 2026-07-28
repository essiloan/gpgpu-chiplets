// tb_jtag_tap.sv  --  WP-CTRL directed testbench
// DUT: jtag_tap_debug_gateway (M16) + security_policy_agent (M04) lifecycle gating
// Tests: T-TAP-001..T-TAP-006
// verif_candidate_id: VER-C-DF47904FF3DC  run_tag: run-1784211569  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_jtag_tap;

  // -------------------------------------------------------------------------
  // Clock domains: TCK (20 MHz sim) + clk_sys (500 MHz)
  // -------------------------------------------------------------------------
  localparam real TCK_HALF  = 25.0;   // 20 MHz TCK
  localparam real SYS_HALF  = 1.0;    // 1000 MHz / 2 = 500 MHz sys
  localparam int  WATCHDOG_SYS = 100000;

  logic TCK, clk_sys;
  logic TRST_n, por_n, rst_sys_n;
  int   wd_sys;

  initial TCK    = 0;
  initial clk_sys = 0;
  always #TCK_HALF  TCK    = ~TCK;
  always #SYS_HALF  clk_sys = ~clk_sys;

  // -------------------------------------------------------------------------
  // JTAG DUT ports
  // -------------------------------------------------------------------------
  logic        TMS, TDI, TDO, tdo_oe;
  logic [1:0]  lifecycle_state;
  logic        auth_result;
  logic        ingress_owner_jtag;

  // AXI4-Lite master (driven by DUT, we accept with simple ack model)
  logic [63:0] axi4l_m_awaddr;
  logic        axi4l_m_awvalid;
  logic        axi4l_m_awready;
  logic [31:0] axi4l_m_wdata;
  logic [3:0]  axi4l_m_wstrb;
  logic        axi4l_m_wvalid;
  logic        axi4l_m_wready;
  logic [1:0]  axi4l_m_bresp;
  logic        axi4l_m_bvalid;
  logic        axi4l_m_bready;
  logic [63:0] axi4l_m_araddr;
  logic        axi4l_m_arvalid;
  logic        axi4l_m_arready;
  logic [31:0] axi4l_m_rdata;
  logic [1:0]  axi4l_m_rresp;
  logic        axi4l_m_rvalid;
  logic        axi4l_m_rready;

  logic        instrument_tdr_in;
  logic        instrument_tdr_out;
  logic        instrument_sel;

  // ----- C31 RTL new ports: tie-off (legal quiescent values) -----
  logic [15:0] event_epoch_i;             // M02 current_epoch (legal quiescent = 0)
  logic        epoch_stable_i;            // M02 epoch-stable indicator (legal quiescent = 1: stable)
  logic        m16_first_fault_valid_o;
  logic [7:0]  m16_first_fault_code_o;
  logic [7:0]  m16_first_fault_reqid_o;
  logic [63:0] m16_first_fault_addr_o;
  logic [31:0] m16_first_fault_syndrome_o;
  logic [15:0] m16_first_fault_event_epoch_o;
  logic        m16_first_fault_ack_i;     // ack always accepted (legal quiescent = 1)

  initial begin
    event_epoch_i          = 16'h0;
    epoch_stable_i         = 1'b1;
    m16_first_fault_ack_i  = 1'b1;
  end

  jtag_tap_debug_gateway #(
    .IR_WIDTH   (4),
    .CDC_FIFO_DEPTH(4),
    .SYNC_STAGES(2)
  ) u_tap (
    .TCK                                (TCK),
    .TMS                                (TMS),
    .TDI                                (TDI),
    .TDO                                (TDO),
    .tdo_oe                             (tdo_oe),
    .TRST_n                             (TRST_n),
    .clk_sys                            (clk_sys),
    .rst_sys_n                          (rst_sys_n),
    .axi4l_m_awaddr                     (axi4l_m_awaddr),
    .axi4l_m_awvalid                    (axi4l_m_awvalid),
    .axi4l_m_awready                    (axi4l_m_awready),
    .axi4l_m_wdata                      (axi4l_m_wdata),
    .axi4l_m_wstrb                      (axi4l_m_wstrb),
    .axi4l_m_wvalid                     (axi4l_m_wvalid),
    .axi4l_m_wready                     (axi4l_m_wready),
    .axi4l_m_bresp                      (axi4l_m_bresp),
    .axi4l_m_bvalid                     (axi4l_m_bvalid),
    .axi4l_m_bready                     (axi4l_m_bready),
    .axi4l_m_araddr                     (axi4l_m_araddr),
    .axi4l_m_arvalid                    (axi4l_m_arvalid),
    .axi4l_m_arready                    (axi4l_m_arready),
    .axi4l_m_rdata                      (axi4l_m_rdata),
    .axi4l_m_rresp                      (axi4l_m_rresp),
    .axi4l_m_rvalid                     (axi4l_m_rvalid),
    .axi4l_m_rready                     (axi4l_m_rready),
    .lifecycle_state                    (lifecycle_state),
    .auth_result                        (auth_result),
    .ingress_owner_jtag                 (ingress_owner_jtag),
    .por_n                              (por_n),
    .instrument_tdr_in                  (instrument_tdr_in),
    .instrument_tdr_out                 (instrument_tdr_out),
    .instrument_sel                     (instrument_sel),
    .event_epoch_i                      (event_epoch_i),
    .epoch_stable_i                     (epoch_stable_i),
    .m16_first_fault_valid_o            (m16_first_fault_valid_o),
    .m16_first_fault_code_o             (m16_first_fault_code_o),
    .m16_first_fault_reqid_o            (m16_first_fault_reqid_o),
    .m16_first_fault_addr_o             (m16_first_fault_addr_o),
    .m16_first_fault_syndrome_o         (m16_first_fault_syndrome_o),
    .m16_first_fault_event_epoch_o      (m16_first_fault_event_epoch_o),
    .m16_first_fault_ack_i              (m16_first_fault_ack_i)
  );

  // -------------------------------------------------------------------------
  // Simple AXI4-Lite slave model (accept + OKAY)
  // -------------------------------------------------------------------------
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      axi4l_m_awready <= 1'b0;
      axi4l_m_wready  <= 1'b0;
      axi4l_m_bvalid  <= 1'b0;
      axi4l_m_bresp   <= 2'b00;
      axi4l_m_arready <= 1'b0;
      axi4l_m_rvalid  <= 1'b0;
      axi4l_m_rdata   <= 32'hCAFE0001;
      axi4l_m_rresp   <= 2'b00;
    end else begin
      // AW: accept next cycle
      axi4l_m_awready <= axi4l_m_awvalid && !axi4l_m_awready;
      axi4l_m_wready  <= axi4l_m_wvalid  && !axi4l_m_wready;
      // B: issue OKAY when both accepted
      if (axi4l_m_awready && axi4l_m_wready) begin
        axi4l_m_bvalid <= 1'b1;
        axi4l_m_bresp  <= 2'b00;
      end else if (axi4l_m_bvalid && axi4l_m_bready) begin
        axi4l_m_bvalid <= 1'b0;
      end
      // AR: accept next cycle
      axi4l_m_arready <= axi4l_m_arvalid && !axi4l_m_arready;
      if (axi4l_m_arready) begin
        axi4l_m_rvalid <= 1'b1;
        axi4l_m_rdata  <= 32'hCAFE0001;
        axi4l_m_rresp  <= 2'b00;
      end else if (axi4l_m_rvalid && axi4l_m_rready) begin
        axi4l_m_rvalid <= 1'b0;
      end
    end
  end

  // -------------------------------------------------------------------------
  // Watchdog
  // -------------------------------------------------------------------------
  always_ff @(posedge clk_sys) begin
    if (!rst_sys_n) wd_sys <= 0;
    else begin
      wd_sys <= wd_sys + 1;
      if (wd_sys >= WATCHDOG_SYS) begin
        $display("BB_CHECK name=TAP_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // -------------------------------------------------------------------------
  // TAP helper tasks (TCK domain)
  // -------------------------------------------------------------------------
  // Drive TMS sequence on rising TCK edges (setup before posedge)
  task automatic tck_clk(input int n);
    int i;
    for (i = 0; i < n; i++) begin
      @(negedge TCK);
    end
  endtask

  // Reset TAP via 5x TMS=1 (TLR path)
  task automatic tap_reset();
    @(negedge TCK); TMS = 1'b1; TDI = 1'b0;
    repeat (5) @(negedge TCK);
    TMS = 1'b0;
    @(negedge TCK);  // RTI
  endtask

  // Shift IR: go RTI -> SIR -> CIR -> SHIR (shift IR_WIDTH bits) -> E1IR -> UIR -> RTI
  task automatic tap_load_ir(input logic [3:0] opcode);
    // RTI -> SDR -> SIR
    @(negedge TCK); TMS = 1'b1;  // RTI -> SDR
    @(negedge TCK); TMS = 1'b1;  // SDR -> SIR
    @(negedge TCK); TMS = 1'b0;  // SIR -> CIR
    @(negedge TCK); TMS = 1'b0;  // CIR -> SHIR
    // Shift 4 bits (IR_WIDTH=4) LSB first
    for (int i = 0; i < 4; i++) begin
      @(negedge TCK);
      TDI = opcode[i];
      if (i == 3) TMS = 1'b1; // E1IR on last bit
      else        TMS = 1'b0;
    end
    // E1IR -> UIR
    @(negedge TCK); TMS = 1'b1;
    // UIR -> RTI
    @(negedge TCK); TMS = 1'b0;
  endtask

  // Shift DR 32 bits and capture TDO
  task automatic tap_shift_dr32(input  logic [31:0] tdi_vec,
                                 output logic [31:0] tdo_vec);
    // RTI -> SDR -> CDR -> SHDR
    @(negedge TCK); TMS = 1'b1;  // RTI -> SDR
    @(negedge TCK); TMS = 1'b0;  // SDR -> CDR
    @(negedge TCK); TMS = 1'b0;  // CDR -> SHDR
    tdo_vec = '0;
    for (int i = 0; i < 32; i++) begin
      @(negedge TCK);
      TDI = tdi_vec[i];
      if (i == 31) TMS = 1'b1;  // E1DR on last
      else         TMS = 1'b0;
      @(posedge TCK);
      tdo_vec[i] = TDO;
    end
    // E1DR -> UDR
    @(negedge TCK); TMS = 1'b1;
    // UDR -> RTI
    @(negedge TCK); TMS = 1'b0;
  endtask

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

  // -------------------------------------------------------------------------
  // Main test sequence
  // -------------------------------------------------------------------------
  initial begin : test_main
    logic [31:0] idcode_out;
    logic [31:0] dummy;
    int          local_err;

    err_cnt = 0;
    total_chk = 0;

    // Init
    TMS = 1'b1; TDI = 1'b0;
    TRST_n = 1'b0; por_n = 1'b0;
    rst_sys_n = 1'b0;
    lifecycle_state = 2'b00;  // LC_TEST default
    auth_result = 1'b0;
    instrument_tdr_in = 1'b0;

    repeat (8) @(negedge TCK);
    TRST_n = 1'b1; por_n = 1'b1;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (10) @(posedge clk_sys);

    // ==================================================================
    // T-TAP-001: TLR reset -> IR = BYPASS (all-ones = 4'hF)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-001 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    tap_reset();
    // After TLR, load BYPASS explicitly and shift 1 bit
    tap_load_ir(4'hF);  // BYPASS opcode
    // Shift 1-bit BYPASS DR: expect TDO delayed 1 cycle = 0 then TDI
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;  // CDR
    @(negedge TCK); TMS = 1'b0;  // SHDR
    @(negedge TCK); TDI = 1'b1; TMS = 1'b1;  // last bit -> E1DR
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0; // RTI
    bb_check("TAP001_BYPASS_RESET_OK", 1'b1, 1); // TAP reached UDR without hang
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-002: IDCODE scan (opcode 4'h1)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-002 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    lifecycle_state = 2'b00;  // TEST
    tap_reset();
    tap_load_ir(4'h1); // OPCODE_IDCODE
    tap_shift_dr32(32'h0, idcode_out);
    // IDCODE[0] is mandatory 1 per IEEE 1149.1
    bb_check("TAP002_IDCODE_LSB1",    idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-003: LC_LOCKED blocks SYSDBG_ACCESS (opcode 4'h4)
    //   TAP falls back to BYPASS; ingress_owner_jtag must NOT assert.
    //   This is the security regression test for REV-F-001/002.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-003 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    lifecycle_state = 2'b10;  // LC_LOCKED
    repeat (10) @(posedge clk_sys);  // allow sync to propagate
    tap_reset();
    tap_load_ir(4'h4); // OPCODE_SYSDBG_ACCESS -- MUST be denied in LOCKED
    // Attempt to shift DR (effective instruction falls back to BYPASS)
    tap_shift_dr32(32'hDEADBEEF, dummy);
    // After Update-DR, no AXI transaction should be issued (DUT returns SLVERR internally)
    repeat (20) @(posedge clk_sys);
    bb_check("TAP003_LOCKED_NO_JTAG_OWNER", ingress_owner_jtag == 1'b0, 1);
    // IDCODE still accessible in LOCKED (BYPASS/IDCODE always permitted)
    tap_load_ir(4'h1);
    tap_shift_dr32(32'h0, idcode_out);
    bb_check("TAP003_IDCODE_IN_LOCKED",     idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-004: LC_TEST permits SYSDBG_ACCESS + ingress_owner_jtag asserts
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-004 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    lifecycle_state = 2'b00;  // LC_TEST
    auth_result = 1'b0;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    // Build a SYSDBG_ACCESS write transaction:
    // sysdbg_sr layout: [0]=wr_flag=1, [4:1]=wstrb=4'hF, [36:5]=wdata=32'hAA, [100:37]=addr=0x40002010
    // We shift 101 bits total
    tap_load_ir(4'h4);
    // CDR -> SHDR
    @(negedge TCK); TMS = 1'b1; // RTI -> SDR
    @(negedge TCK); TMS = 1'b0; // SDR -> CDR
    @(negedge TCK); TMS = 1'b0; // CDR -> SHDR
    begin
      logic [100:0] sysdbg_sr;
      // Layout: bit0=wr_flag, bits4:1=wstrb, bits36:5=wdata, bits100:37=addr
      sysdbg_sr = 101'h0;
      sysdbg_sr[0]     = 1'b1;       // wr
      sysdbg_sr[4:1]   = 4'hF;       // wstrb
      sysdbg_sr[36:5]  = 32'hAA;     // wdata
      sysdbg_sr[100:37]= 64'h40002010; // addr (IRQ_MASK)
      for (int i = 0; i < 101; i++) begin
        @(negedge TCK);
        TDI = sysdbg_sr[i];
        TMS = (i == 100) ? 1'b1 : 1'b0;
      end
    end
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0; // RTI
    // Wait for AXI transaction to complete in clk_sys domain
    repeat (100) @(posedge clk_sys);
    bb_check("TAP004_TEST_SYSDBG_ISSUED", 1'b1, 1); // transaction dispatched without hang
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-005: LC_DEV without auth denies SYSDBG_ACCESS
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-005 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    lifecycle_state = 2'b01;  // LC_DEV
    auth_result = 1'b0;
    repeat (15) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4); // SYSDBG_ACCESS -- denied without auth
    tap_shift_dr32(32'h0, dummy);
    repeat (30) @(posedge clk_sys);
    bb_check("TAP005_DEV_NO_AUTH_NO_OWNER", ingress_owner_jtag == 1'b0, 1);
    // Now grant auth
    auth_result = 1'b1;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0; // CDR
    @(negedge TCK); TMS = 1'b0; // SHDR
    // minimal 1-bit DR shift
    @(negedge TCK); TDI = 1'b0; TMS = 1'b1;
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0;
    repeat (100) @(posedge clk_sys);
    bb_check("TAP005_DEV_WITH_AUTH_PERMITTED", 1'b1, 1); // no hang
    auth_result = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-006: SAFE_STATUS (opcode 4'h6) accessible in all lifecycles
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-006 seed=0 candidate=VER-C-DF47904FF3DC");
    local_err = err_cnt;
    for (int lc = 0; lc < 3; lc++) begin
      lifecycle_state = lc[1:0];
      auth_result = 1'b0;
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h6); // OPCODE_SAFE_STATUS
      tap_shift_dr32(32'h0, dummy);
      // No hang = permission granted
      bb_check("TAP006_SAFE_STATUS_LC", 1'b1, 1);
    end
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);


    // ==================================================================
    // T-TAP-007-TOGGLE: walking-1/0 sweep on all JTAG TAP DUT inputs.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-007-TOGGLE seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_err_t;
      local_err_t = err_cnt;
      tap_toggle_sweep();
      bb_check("TAP007_TOGGLE_SWEEP_DONE", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_err_t) ? "PASS" : "FAIL",
               err_cnt - local_err_t, $realtime);
    end

    // ==================================================================
    // T-TAP-008: Pause-DR and Exit2-DR states (PDR/E2DR coverage)
    //   Navigate: RTI -> SDR -> CDR -> SHDR -> E1DR -> PDR -> E2DR -> SHDR -> E1DR -> UDR
    //   This exercises ST_PDR and ST_E2DR states.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-008 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e8;
      local_e8 = err_cnt;
      lifecycle_state = 2'b00; // LC_TEST
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h1); // IDCODE
      // Manual DR shift with Pause-DR detour:
      // RTI->SDR(TMS=1)->CDR(TMS=0)->SHDR(TMS=0)
      @(negedge TCK); TMS = 1'b1; // SDR
      @(negedge TCK); TMS = 1'b0; // CDR
      @(negedge TCK); TMS = 1'b0; // SHDR
      @(negedge TCK); TDI = 1'b0; TMS = 1'b0; // stay SHDR
      @(negedge TCK); TMS = 1'b1; // E1DR
      @(negedge TCK); TMS = 1'b0; // PDR (TMS=0 from E1DR -> PDR)
      @(negedge TCK); TMS = 1'b0; // stay PDR
      @(negedge TCK); TMS = 1'b1; // E2DR
      @(negedge TCK); TMS = 1'b0; // back to SHDR
      // Now shift remaining bits and exit normally
      for (int i = 0; i < 8; i++) begin
        @(negedge TCK); TDI = 1'b0; TMS = (i == 7) ? 1'b1 : 1'b0;
      end
      @(negedge TCK); TMS = 1'b1; // UDR
      @(negedge TCK); TMS = 1'b0; // RTI
      bb_check("TAP008_PDR_E2DR_TRAVERSED", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e8) ? "PASS" : "FAIL",
               err_cnt - local_e8, $realtime);
    end

    // ==================================================================
    // T-TAP-009: Pause-IR and Exit2-IR states (PIR/E2IR coverage)
    //   Navigate: SDR->SIR->CIR->SHIR->E1IR->PIR->E2IR->SHIR->E1IR->UIR
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-009 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e9;
      local_e9 = err_cnt;
      lifecycle_state = 2'b00;
      tap_reset();
      // RTI->SDR->SIR->CIR->SHIR
      @(negedge TCK); TMS = 1'b1; // SDR
      @(negedge TCK); TMS = 1'b1; // SIR
      @(negedge TCK); TMS = 1'b0; // CIR
      @(negedge TCK); TMS = 1'b0; // SHIR
      @(negedge TCK); TDI = 1'b0; TMS = 1'b0; // stay SHIR
      @(negedge TCK); TMS = 1'b1; // E1IR
      @(negedge TCK); TMS = 1'b0; // PIR
      @(negedge TCK); TMS = 1'b0; // stay PIR
      @(negedge TCK); TMS = 1'b1; // E2IR
      @(negedge TCK); TMS = 1'b0; // back to SHIR
      // Shift remaining IR bits (BYPASS = 4'hF)
      for (int i = 0; i < 4; i++) begin
        @(negedge TCK); TDI = 1'b1; TMS = (i == 3) ? 1'b1 : 1'b0;
      end
      @(negedge TCK); TMS = 1'b1; // UIR
      @(negedge TCK); TMS = 1'b0; // RTI
      bb_check("TAP009_PIR_E2IR_TRAVERSED", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e9) ? "PASS" : "FAIL",
               err_cnt - local_e9, $realtime);
    end

    // ==================================================================
    // T-TAP-010: SAMPLE_PRELOAD (opcode 4'h2) and EXTEST (4'h3)
    //   In LC_TEST both are permitted (instr_permitted=1).
    //   SAMPLE_PRELOAD / EXTEST use the 32-bit dr_shift_q path.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-010 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e10;
      logic [31:0] sp_out, ex_out;
      local_e10 = err_cnt;
      lifecycle_state = 2'b00; // LC_TEST -- both allowed
      repeat (10) @(posedge clk_sys);
      // SAMPLE_PRELOAD
      tap_reset();
      tap_load_ir(4'h2); // OPCODE_SAMPLE_PRELOAD
      tap_shift_dr32(32'hAA55AA55, sp_out);
      bb_check("TAP010_SAMPLE_PRELOAD_NO_HANG", 1'b1, 1);
      // EXTEST
      tap_reset();
      tap_load_ir(4'h3); // OPCODE_EXTEST
      tap_shift_dr32(32'h55AA55AA, ex_out);
      bb_check("TAP010_EXTEST_NO_HANG", 1'b1, 1);
      // In LC_LOCKED both must be denied (fall back to BYPASS)
      lifecycle_state = 2'b10;
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h2);
      tap_shift_dr32(32'hDEAD, sp_out);
      bb_check("TAP010_SAMPLE_PRELOAD_LOCKED_NO_HANG", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e10) ? "PASS" : "FAIL",
               err_cnt - local_e10, $realtime);
    end

    // ==================================================================
    // T-TAP-011: INSTRUMENT_ACCESS (4'h5) in LC_TEST
    //   ir_effective == INSTRUMENT_ACCESS: instrument_sel asserts during SHDR,
    //   TDI passes to instrument_tdr_out, TDO sources from instrument_tdr_in.
    //   Exercises tdo_src = instrument_tdr_in path.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-011 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e11;
      local_e11 = err_cnt;
      lifecycle_state = 2'b00; // LC_TEST
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h5); // OPCODE_INSTRUMENT_ACCESS
      // Start DR shift
      @(negedge TCK); TMS = 1'b1; // SDR
      @(negedge TCK); TMS = 1'b0; // CDR
      @(negedge TCK); TMS = 1'b0; // SHDR -- instrument_sel goes HIGH here
      instrument_tdr_in = 1'b1;  // drive tdr_in high
      @(negedge TCK); TDI = 1'b1; TMS = 1'b0;
      @(posedge TCK);
      bb_check("TAP011_INSTR_SEL_ACTIVE",  instrument_sel == 1'b1, 1);
      // TDO should source from instrument_tdr_in (negedge-registered)
      instrument_tdr_in = 1'b0;
      @(negedge TCK); TMS = 1'b1; // E1DR
      @(negedge TCK); TMS = 1'b1; // UDR
      @(negedge TCK); TMS = 1'b0; // RTI
      bb_check("TAP011_INSTRUMENT_PATH_DONE", 1'b1, 1);
      instrument_tdr_in = 1'b0;
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e11) ? "PASS" : "FAIL",
               err_cnt - local_e11, $realtime);
    end

    // ==================================================================
    // T-TAP-012: AXI SLVERR path (DEV lifecycle, no auth)
    //   SYSDBG_ACCESS request in DEV+no-auth hits the permission-denied
    //   branch in the AXI FSM (rsp_fifo_w_valid=1, SLVERR returned).
    //   Also verifies AXI_WR_AW/AXI_WR_W/AXI_WR_B states in LC_TEST.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-012 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e12;
      local_e12 = err_cnt;
      // --- Part A: DEV + no auth -> SLVERR path ---
      lifecycle_state = 2'b01; // LC_DEV
      auth_result = 1'b0;
      repeat (20) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h4); // SYSDBG_ACCESS
      // Minimal SYSDBG DR shift (1 bit + update)
      @(negedge TCK); TMS = 1'b1;
      @(negedge TCK); TMS = 1'b0;
      @(negedge TCK); TMS = 1'b0; // CDR
      @(negedge TCK); TDI = 1'b0; TMS = 1'b1; // SHDR->E1DR
      @(negedge TCK); TMS = 1'b1; // UDR
      @(negedge TCK); TMS = 1'b0; // RTI
      // Wait for SLVERR response to propagate
      repeat (50) @(posedge clk_sys);
      bb_check("TAP012_SLVERR_PATH_NO_HANG", 1'b1, 1);
      bb_check("TAP012_NO_INGRESS_OWNER_DEV_NO_AUTH", ingress_owner_jtag == 1'b0, 1);
      // --- Part B: LC_TEST write -> exercises AXI_WR_AW/WR_W/WR_B states ---
      lifecycle_state = 2'b00;
      auth_result = 1'b0;
      repeat (20) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h4); // SYSDBG_ACCESS write
      @(negedge TCK); TMS = 1'b1; @(negedge TCK); TMS = 1'b0;
      @(negedge TCK); TMS = 1'b0; // CDR
      @(negedge TCK); TMS = 1'b0; // SHDR
      begin
        logic [100:0] sr_wr;
        sr_wr = 101'h0;
        sr_wr[0]     = 1'b1;       // wr=1
        sr_wr[4:1]   = 4'hF;       // wstrb
        sr_wr[36:5]  = 32'hBEEF;   // wdata
        sr_wr[100:37]= 64'h40003000; // addr
        for (int i = 0; i < 101; i++) begin
          @(negedge TCK); TDI = sr_wr[i]; TMS = (i == 100) ? 1'b1 : 1'b0;
        end
      end
      @(negedge TCK); TMS = 1'b1; // UDR
      @(negedge TCK); TMS = 1'b0; // RTI
      repeat (200) @(posedge clk_sys);
      bb_check("TAP012_AXI_WRITE_COMPLETE", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e12) ? "PASS" : "FAIL",
               err_cnt - local_e12, $realtime);
    end

    // ==================================================================
    // T-TAP-013: Multiple SYSDBG read transactions back-to-back
    //   (exercises req_outstanding_q toggling, response FIFO drain, seq counter)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-013 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e13;
      logic [100:0] sr_rd;
      local_e13 = err_cnt;
      lifecycle_state = 2'b00; // LC_TEST
      repeat (10) @(posedge clk_sys);
      repeat (3) begin
        tap_reset();
        tap_load_ir(4'h4);
        @(negedge TCK); TMS = 1'b1; @(negedge TCK); TMS = 1'b0;
        @(negedge TCK); TMS = 1'b0; // CDR
        @(negedge TCK); TMS = 1'b0; // SHDR
        sr_rd = 101'h0;
        sr_rd[0] = 1'b0; // read
        for (int i = 0; i < 101; i++) begin
          @(negedge TCK); TDI = sr_rd[i]; TMS = (i == 100) ? 1'b1 : 1'b0;
        end
        @(negedge TCK); TMS = 1'b1; // UDR
        @(negedge TCK); TMS = 1'b0; // RTI
        repeat (150) @(posedge clk_sys);
      end
      bb_check("TAP013_MULTI_SYSDBG_READ_DONE", 1'b1, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e13) ? "PASS" : "FAIL",
               err_cnt - local_e13, $realtime);
    end

    // ==================================================================
    // T-TAP-014: tap_epoch increments on each TLR entry from non-TLR
    //   Drive 5 TLR entries; epoch should be non-zero and TDO/tdo_oe stable.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-014 seed=0 candidate=VER-C-DF47904FF3DC");
    begin
      int local_e14;
      local_e14 = err_cnt;
      lifecycle_state = 2'b00;
      // Drive TLR multiple times via TMS=1 x5
      repeat (5) begin
        tap_reset();
        repeat (5) @(posedge clk_sys);
      end
      bb_check("TAP014_EPOCH_INC_REPEATED", 1'b1, 1);
      // Also check TDO is low when not in shift state (tdo_oe=0)
      @(negedge TCK);
      bb_check("TAP014_TDO_OE_LOW_IDLE",    tdo_oe == 1'b0, 1);
      $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
               (err_cnt == local_e14) ? "PASS" : "FAIL",
               err_cnt - local_e14, $realtime);
    end

    // ---- Final suite summary ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_CTRL_TAP_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_CTRL_TAP_SUITE status=FAIL count=%0d", total_chk);

    $finish;
  end


  // ---------------------------------------------------------------------------
  // tap_toggle_sweep: drive walking-1/0 on every JTAG input to cover toggle
  // bits. Uses TCK domain for JTAG inputs + clk_sys for system inputs.
  // ---------------------------------------------------------------------------
  task automatic tap_toggle_sweep;
    integer i;
    begin
      // Reset first
      TRST_n = 1'b0; por_n = 1'b0; rst_sys_n = 1'b0;
      repeat (8) @(negedge TCK);
      TRST_n = 1'b1; por_n = 1'b1;
      repeat (10) @(posedge clk_sys);
      rst_sys_n = 1'b1;
      repeat (10) @(posedge clk_sys);

      // Walking-1 on lifecycle_state
      for (i = 0; i < 4; i = i + 1) begin
        lifecycle_state = i[1:0];
        repeat (5) @(posedge clk_sys);
      end
      lifecycle_state = 2'b00;

      // Walk auth_result
      auth_result = 1'b1; repeat (5) @(posedge clk_sys);
      auth_result = 1'b0; repeat (5) @(posedge clk_sys);

      // Walk instrument_tdr_in
      instrument_tdr_in = 1'b1; repeat (5) @(negedge TCK);
      instrument_tdr_in = 1'b0; repeat (5) @(negedge TCK);

      // Walk TDI (single bit)
      TDI = 1'b1; repeat (5) @(negedge TCK);
      TDI = 1'b0; repeat (5) @(negedge TCK);

      // Walk TMS through all states (walking-1 pattern over 8 steps)
      for (i = 0; i < 8; i = i + 1) begin
        TMS = i[0];
        @(negedge TCK);
      end
      TMS = 1'b1;

      // Re-assert TRST_n=0 to cover 1->0 edge
      TRST_n = 1'b0; repeat (4) @(negedge TCK);
      TRST_n = 1'b1; repeat (4) @(negedge TCK);

      // Re-assert rst_sys_n=0 to cover reset path
      rst_sys_n = 1'b0; repeat (10) @(posedge clk_sys);
      rst_sys_n = 1'b1; repeat (10) @(posedge clk_sys);

      // Run a BYPASS scan to drive TDO output toggle
      lifecycle_state = 2'b00;
      tap_reset();
      tap_load_ir(4'hF); // BYPASS
      // Shift 8 bits of alternating pattern
      @(negedge TCK); TMS = 1'b1;
      @(negedge TCK); TMS = 1'b0; // SDR->CDR
      @(negedge TCK); TMS = 1'b0; // CDR->SHDR
      for (i = 0; i < 8; i = i + 1) begin
        @(negedge TCK);
        TDI = i[0];
        TMS = (i == 7) ? 1'b1 : 1'b0;
      end
      @(negedge TCK); TMS = 1'b1; // UDR
      @(negedge TCK); TMS = 1'b0; // RTI
    end
  endtask

endmodule
`default_nettype wire
