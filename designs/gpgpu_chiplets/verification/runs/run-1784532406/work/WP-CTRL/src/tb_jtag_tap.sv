// tb_jtag_tap.sv -- WP-CTRL directed testbench for jtag_tap_debug_gateway (M16)
// Profile: system-gpgpu-no-uvm. Directed + SVA + coverage, no UVM.
// Scope: TAP FSM walks IEEE 1149.1; BYPASS + IDCODE always allowed;
//   SYSDBG_ACCESS allowed in TEST always, DEV+auth, never LOCKED;
//   SAFE_STATUS readable in LOCKED; ingress_owner_jtag gated by LOCKED;
//   max 1 outstanding AXI op; per-op permission re-check in clk_sys.
`default_nettype none
`timescale 1ns/1ps

module tb_jtag_tap;
  // ---------------------- DUT ----------------------
  logic         TCK, TMS, TDI;
  wire          TDO, tdo_oe;
  logic         TRST_n, por_n;
  logic         clk_sys, rst_sys_n;
  // AXI4-Lite master
  wire [63:0]   axi4l_m_awaddr; wire axi4l_m_awvalid; logic axi4l_m_awready;
  wire [31:0]   axi4l_m_wdata;  wire [3:0] axi4l_m_wstrb; wire axi4l_m_wvalid; logic axi4l_m_wready;
  wire [1:0]    axi4l_m_bresp;  logic axi4l_m_bvalid; wire axi4l_m_bready;
  wire [63:0]   axi4l_m_araddr; wire axi4l_m_arvalid; logic axi4l_m_arready;
  wire [31:0]   axi4l_m_rdata;  wire [1:0] axi4l_m_rresp; logic axi4l_m_rvalid; wire axi4l_m_rready;
  // control
  logic [1:0]   lifecycle_state;
  logic         auth_result;
  wire          ingress_owner_jtag;
  // instrument
  wire          instrument_tdr_out;
  logic         instrument_tdr_in;
  wire          instrument_sel;

  jtag_tap_debug_gateway #(
    .IDCODE_PART_NUMBER(16'h1234),
    .IDCODE_MANUFACTURER(11'h4E5),
    .IDCODE_VERSION(4'h1)
  ) dut (
    .TCK, .TMS, .TDI, .TDO, .tdo_oe, .TRST_n,
    .clk_sys, .rst_sys_n,
    .axi4l_m_awaddr, .axi4l_m_awvalid, .axi4l_m_awready,
    .axi4l_m_wdata,  .axi4l_m_wstrb,   .axi4l_m_wvalid,  .axi4l_m_wready,
    .axi4l_m_bresp,  .axi4l_m_bvalid,  .axi4l_m_bready,
    .axi4l_m_araddr, .axi4l_m_arvalid, .axi4l_m_arready,
    .axi4l_m_rdata,  .axi4l_m_rresp,   .axi4l_m_rvalid,  .axi4l_m_rready,
    .lifecycle_state, .auth_result,
    .ingress_owner_jtag, .por_n,
    .instrument_tdr_out, .instrument_tdr_in, .instrument_sel
  );

  // ---------------------- clocks ----------------------
  localparam SYS_PERIOD_NS = 2.0;
  localparam TCK_PERIOD_NS = 8.0;   // 125 MHz
  initial clk_sys = 1'b0;
  always #(SYS_PERIOD_NS/2.0) clk_sys = ~clk_sys;
  initial TCK = 1'b0;
  always #(TCK_PERIOD_NS/2.0) TCK = ~TCK;

  initial begin
    #(SYS_PERIOD_NS * 2_000_000);
    $display("BB_CHECK name=WATCHDOG_EXPIRED status=FAIL count=1");
    $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
    $finish;
  end

  localparam string CAND = "VER-run-1784532406";
  integer errors = 0;
  task automatic emit_check(input string name, input bit ok);
    begin
      $display("BB_CHECK name=%s status=%s count=%0d", name, ok ? "PASS" : "FAIL", 1);
      if (!ok) errors = errors + 1;
    end
  endtask

  // SVA: ingress_owner_jtag never high in LOCKED
  default disable iff (!rst_sys_n);
  locked_owner_never: assert property (
    @(posedge clk_sys)
    (lifecycle_state == 2'b10) |-> (ingress_owner_jtag === 1'b0)
  ) else begin $display("BB_CHECK name=SVA_LOCKED_OWNER status=FAIL count=1"); errors=errors+1; end

  // SVA: at most 1 outstanding AXI op (awvalid+arvalid not both at once)
  one_outstanding: assert property (
    @(posedge clk_sys)
    !(axi4l_m_awvalid && axi4l_m_arvalid)
  ) else begin $display("BB_CHECK name=SVA_ONE_OUTSTANDING status=FAIL count=1"); errors=errors+1; end

  // ---------------------- TAP driving helpers ----------------------
  // walk to TLR via 5 TMS=1 pulses
  task automatic goto_tlr;
    integer i;
    begin
      for (i = 0; i < 5; i = i + 1) begin
        @(negedge TCK); TMS <= 1'b1; TDI <= 1'b0;
        @(posedge TCK);
      end
    end
  endtask

  task automatic goto_rti;
    begin
      goto_tlr;
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // TLR -> RTI
    end
  endtask

  // Shift IR: assumes we are in RTI; sends IR_WIDTH bits, returns shift-reg LSB-first
  task automatic shift_ir(input logic [3:0] ir_val);
    integer i;
    begin
      // RTI -> SDR -> SIR -> CIR -> SHIR
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // RTI -> SDR
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // SDR -> SIR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // SIR -> CIR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // CIR -> SHIR
      // shift IR_WIDTH-1 bits with TMS=0, last bit with TMS=1
      for (i = 0; i < 4; i = i + 1) begin
        @(negedge TCK);
        TDI <= ir_val[i];
        TMS <= (i == 3) ? 1'b1 : 1'b0;
        @(posedge TCK);
      end
      // now in E1IR -> UIR
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // E1IR -> UIR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // UIR -> RTI
    end
  endtask

  // Capture DR (read IDCODE / SAFE_STATUS / etc.) by going through CDR/SHDR/UDR.
  // Captures into `rd_shift` (32 bits, LSB first).
  logic [31:0] rd_shift;
  task automatic capture_dr_32(output logic [31:0] cap);
    integer i;
    begin
      // RTI -> SDR -> CDR -> SHDR
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // RTI -> SDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // SDR -> CDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // CDR -> SHDR
      // shift 32 bits LSB-first; TMS=0 for first 31, TMS=1 on last
      cap = 32'd0;
      for (i = 0; i < 32; i = i + 1) begin
        @(negedge TCK);
        TDI <= 1'b0;
        TMS <= (i == 31) ? 1'b1 : 1'b0;
        // sample TDO on posedge+delay (TDO is registered on negedge)
        @(posedge TCK);
        cap[i] = TDO;
      end
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // E1DR -> UDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // UDR -> RTI
    end
  endtask

  // Submit SYSDBG request: addr(64) data(32) wstrb(4) wr(1) = 101 bits.
  // sysdbg_sr_q layout (LSB first): [0]=wr, [4:1]=wstrb, [36:5]=data, [100:37]=addr.
  // We shift 101 bits LSB-first into sysdbg_sr_q, then UDR fires the request.
  task automatic submit_sysdbg(input logic [63:0] a, input logic [31:0] d,
                               input logic [3:0] st, input logic wr);
    integer i;
    logic [100:0] payload;
    begin
      payload[0]      = wr;
      payload[4:1]    = st;
      payload[36:5]   = d;
      payload[100:37] = a;
      // RTI -> SDR -> CDR -> SHDR
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // RTI -> SDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // SDR -> CDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // CDR -> SHDR
      for (i = 0; i < 101; i = i + 1) begin
        @(negedge TCK);
        TDI <= payload[i];
        TMS <= (i == 100) ? 1'b1 : 1'b0;
        @(posedge TCK);
      end
      @(negedge TCK); TMS <= 1'b1; @(posedge TCK);  // E1DR -> UDR
      @(negedge TCK); TMS <= 1'b0; @(posedge TCK);  // UDR -> RTI
    end
  endtask

  // ---------------------- downstream AXI slave model ----------------------
  // Always-ready slave that returns OKAY and a fixed data pattern on reads.
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      axi4l_m_awready <= 1'b0;
      axi4l_m_wready  <= 1'b0;
      axi4l_m_arready <= 1'b0;
      axi4l_m_bvalid  <= 1'b0; axi4l_m_bresp <= 2'b00;
      axi4l_m_rvalid  <= 1'b0; axi4l_m_rdata <= 32'd0; axi4l_m_rresp <= 2'b00;
    end else begin
      axi4l_m_awready <= axi4l_m_awvalid && !axi4l_m_bvalid;
      axi4l_m_wready  <= axi4l_m_wvalid  && !axi4l_m_bvalid;
      if (axi4l_m_awvalid && axi4l_m_awready && axi4l_m_wvalid && axi4l_m_wready && !axi4l_m_bvalid) begin
        axi4l_m_bvalid <= 1'b1; axi4l_m_bresp <= 2'b00;
      end else if (axi4l_m_bvalid && axi4l_m_bready) axi4l_m_bvalid <= 1'b0;

      axi4l_m_arready <= axi4l_m_arvalid && !axi4l_m_rvalid;
      if (axi4l_m_arvalid && axi4l_m_arready && !axi4l_m_rvalid) begin
        axi4l_m_rvalid <= 1'b1;
        axi4l_m_rdata  <= 32'hA5A5_0000 | axi4l_m_araddr[15:0];
        axi4l_m_rresp  <= 2'b00;
      end else if (axi4l_m_rvalid && axi4l_m_rready) axi4l_m_rvalid <= 1'b0;
    end
  end
  assign axi4l_m_bready = 1'b1;
  assign axi4l_m_rready = 1'b1;

  // ---------------------- main flow ----------------------
  logic [31:0] idcode_seen;
  initial begin
    TMS = 1'b1; TDI = 1'b0;
    TRST_n = 1'b1; por_n = 1'b1;
    lifecycle_state = 2'b00; auth_result = 1'b0;
    rst_sys_n = 1'b0;
    instrument_tdr_in = 1'b0;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (4) @(posedge clk_sys);

    // TAP reset
    goto_tlr;
    repeat (3) @(posedge TCK);

    $display("BB_TEST_BEGIN test_id=T-TAP-001 seed=0 candidate=%s", CAND);

    // ---------- IDCODE readback ----------
    // After TLR, IR defaults to BYPASS. Force IDCODE first.
    shift_ir(4'd1); // OPCODE_IDCODE
    capture_dr_32(idcode_seen);
    emit_check("IDCODE_VERSION_OK",    (idcode_seen[31:28] == 4'h1));
    emit_check("IDCODE_PARTNUM_OK",    (idcode_seen[27:12] == 16'h1234));
    emit_check("IDCODE_MFG_OK",        (idcode_seen[11:1]  == 11'h4E5));
    emit_check("IDCODE_LSB_ONE",       (idcode_seen[0]     == 1'b1));

    // ---------- TEST lifecycle SYSDBG read ----------
    shift_ir(4'd4); // OPCODE_SYSDBG_ACCESS
    submit_sysdbg(64'h4000_1000, 32'd0, 4'h0, 1'b0);  // read
    // wait for downstream response
    repeat (50) @(posedge clk_sys);
    emit_check("SYSDBG_TEST_READ_FIRED", (axi4l_m_arvalid === 1'b1) || (axi4l_m_rvalid === 1'b1));
    repeat (50) @(posedge clk_sys);

    // ---------- SYSDBG write in TEST ----------
    shift_ir(4'd4);
    submit_sysdbg(64'h4000_2000, 32'hDEAD_BEEF, 4'hF, 1'b1);
    repeat (40) @(posedge clk_sys);
    emit_check("SYSDBG_TEST_WRITE_FIRED", (axi4l_m_awvalid === 1'b1) || (axi4l_m_bvalid === 1'b1));
    repeat (50) @(posedge clk_sys);

    // ---------- DEV without auth -> denied (SLVERR) ----------
    lifecycle_state = 2'b01; auth_result = 1'b0;
    repeat (10) @(posedge clk_sys);
    shift_ir(4'd4);
    submit_sysdbg(64'h4000_1000, 32'd0, 4'h0, 1'b0);
    repeat (60) @(posedge clk_sys);
    emit_check("DEV_NO_AUTH_BLOCKED", (ingress_owner_jtag === 1'b0));

    // ---------- DEV with auth -> granted ----------
    auth_result = 1'b1;
    repeat (10) @(posedge clk_sys);
    shift_ir(4'd4);
    submit_sysdbg(64'h4000_1000, 32'd0, 4'h0, 1'b0);
    repeat (40) @(posedge clk_sys);
    emit_check("DEV_AUTH_FIRED", (axi4l_m_arvalid === 1'b1) || (axi4l_m_rvalid === 1'b1));
    repeat (50) @(posedge clk_sys);
    auth_result = 1'b0;
    repeat (5) @(posedge clk_sys);

    // ---------- LOCKED blocks SYSDBG, but BYPASS/IDCODE/SAFE_STATUS ok ----------
    lifecycle_state = 2'b10;
    repeat (10) @(posedge clk_sys);
    shift_ir(4'd4);
    submit_sysdbg(64'h4000_1000, 32'd0, 4'h0, 1'b0);
    repeat (60) @(posedge clk_sys);
    emit_check("LOCKED_SYSDBG_NEVER_FIRED", (ingress_owner_jtag === 1'b0));

    // SAFE_STATUS still allowed
    shift_ir(4'd6); // OPCODE_SAFE_STATUS
    capture_dr_32(idcode_seen);   // reuse var
    emit_check("LOCKED_SAFE_STATUS_OK", (idcode_seen == 32'h0));

    // IDCODE still allowed
    shift_ir(4'd1);
    capture_dr_32(idcode_seen);
    emit_check("LOCKED_IDCODE_OK", (idcode_seen[11:1] == 11'h4E5));

    repeat (5) @(posedge clk_sys);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime);
    if (errors > 0) $finish(1); else $finish(0);
  end

  covergroup cg_tap @(posedge clk_sys);
    cp_ir:     coverpoint dut.ir_update_q {
      bins idcode  = {4'd1};
      bins sysdbg  = {4'd4};
      bins instr   = {4'd5};
      bins safest  = {4'd6};
      bins bypass  = {4'hF};
    }
    cp_lc:     coverpoint lifecycle_state;
    cp_owner:  coverpoint ingress_owner_jtag;
    cp_awvalid:coverpoint axi4l_m_awvalid;
    cp_arvalid:coverpoint axi4l_m_arvalid;
  endgroup
  cg_tap u_cg_tap = new();
endmodule
`default_nettype wire
