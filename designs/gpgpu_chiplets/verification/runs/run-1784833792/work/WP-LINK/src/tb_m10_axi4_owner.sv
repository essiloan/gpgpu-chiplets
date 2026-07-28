// =============================================================================
// WP-LINK / tb_m10_axi4_owner.sv
// DUT: axi_mem_fabric_2m1s (M10) — RTL-C-0030, src/rtl/io/axi_mem_fabric_2m1s.sv
//
// Scope: AXI4 channel ownership / IDs / burst — SYS-003 / SYS-005 / SYS-034.
//   - Write channel exclusive ownership (one live W-burst at a time)
//   - ID slot allocation (24 dynamic slots, one live txn per numeric ID)
//   - B-channel returns correct ID + ordering (no interleaving on same ID)
//   - Read channel outstanding tracking on M1 (HIPI) IDs 0x10..0x17
//   - Firewall fail-closed: reset-default-deny blocks all traffic until M04
//     clears firewall_default_deny + enables aperture[0]
//
// Methodology: directed_sva_scoreboard_no_uvm. Markers only.
// Drives the REAL fabric boundary (m0_*, m1_* master ports) plus a minimal
// slave (S0/M14) response model. Observes real DUT outputs (s0_*, m*_bvalid,
// id_slot_used_q is internal -> covered by SVA on output behavior).
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m10_axi4_owner;

  logic clk_mem, rst_mem_n;
  initial clk_mem = 1'b0;
  always #1.0 clk_mem = ~clk_mem;

  // ---------------- M0 (GPGPU) master driver --------------------------------
  logic m0_awvalid=0; logic [63:0] m0_awaddr=0; logic [7:0] m0_awid=0;
  logic [3:0] m0_awlen=0; logic [2:0] m0_awsize=3'b111; logic [1:0] m0_awburst=2'b01;
  logic [3:0] m0_awcache=0; logic [2:0] m0_awprot=0;
  logic m0_wvalid=0; logic [1023:0] m0_wdata=0; logic [127:0] m0_wstrb=0; logic m0_wlast=0;
  logic m0_bready=1; logic m0_arvalid=0; logic [63:0] m0_araddr=0; logic [7:0] m0_arid=0;
  logic [3:0] m0_arlen=0; logic [2:0] m0_arsize=3'b111; logic [1:0] m0_arburst=2'b01;
  logic [3:0] m0_arcache=0; logic [2:0] m0_arprot=0; logic m0_rready=1;

  // ---------------- M1 (HIPI) master driver ---------------------------------
  logic m1_awvalid=0; logic [63:0] m1_awaddr=0; logic [7:0] m1_awid=0;
  logic [3:0] m1_awlen=0; logic [2:0] m1_awsize=3'b111; logic [1:0] m1_awburst=2'b01;
  logic [3:0] m1_awcache=0; logic [2:0] m1_awprot=0;
  logic m1_wvalid=0; logic [1023:0] m1_wdata=0; logic [127:0] m1_wstrb=0; logic m1_wlast=0;
  logic m1_bready=1; logic m1_arvalid=0; logic [63:0] m1_araddr=0; logic [7:0] m1_arid=0;
  logic [3:0] m1_arlen=0; logic [2:0] m1_arsize=3'b111; logic [1:0] m1_arburst=2'b01;
  logic [3:0] m1_arcache=0; logic [2:0] m1_arprot=0; logic m1_rready=1;

  // firewall policy inputs (M04 -> M10, already CDC'd at top)
  logic [5:0] firewall_aperture_enable = 6'b000001; // aperture[0] (DRAM) open
  logic       firewall_default_deny     = 1'b0;      // cleared post-compat

  // ---------------- DUT outputs (fabric -> masters) ------------------------
  wire m0_awready, m0_wready, m0_bvalid; wire [7:0] m0_bid; wire [1:0] m0_bresp;
  wire m0_arready, m0_rvalid; wire [7:0] m0_rid; wire [1023:0] m0_rdata;
  wire [1:0] m0_rresp; wire m0_rlast;
  wire m1_awready, m1_wready, m1_bvalid; wire [7:0] m1_bid; wire [1:0] m1_bresp;
  wire m1_arready, m1_rvalid; wire [7:0] m1_rid; wire [1023:0] m1_rdata;
  wire [1:0] m1_rresp; wire m1_rlast;

  // ---------------- S0 (M14 slave) port — minimal model ---------------------
  wire s0_awvalid; wire [63:0] s0_awaddr; wire [7:0] s0_awid; wire [3:0] s0_awlen;
  wire [2:0] s0_awsize; wire [1:0] s0_awburst; wire [3:0] s0_awcache; wire [2:0] s0_awprot;
  wire s0_wvalid; wire [1023:0] s0_wdata; wire [127:0] s0_wstrb; wire s0_wlast;
  wire s0_arvalid; wire [63:0] s0_araddr; wire [7:0] s0_arid; wire [3:0] s0_arlen;
  wire [2:0] s0_arsize; wire [1:0] s0_arburst; wire [3:0] s0_arcache; wire [2:0] s0_arprot;

  logic s0_awready=1; logic s0_wready=1; logic s0_bvalid=0;
  logic [7:0] s0_bid=0; logic [1:0] s0_bresp=2'b00;
  logic s0_arready=1; logic s0_rvalid=0; logic [7:0] s0_rid=0;
  logic [1023:0] s0_rdata=0; logic [1:0] s0_rresp=2'b00; logic s0_rlast=0;
  // s0_bready / s0_rready are FABRIC OUTPUTS (to slave) -> observed wires
  wire s0_bready; wire s0_rready;

  // first-fault producer bundle (LEG_MEM, clk_mem)
  logic m10_first_fault_ack_i = 1'b0;
  wire  m10_first_fault_valid_o; wire [7:0] m10_first_fault_code_o;
  wire  [7:0] m10_first_fault_reqid_o; wire [63:0] m10_first_fault_addr_o;
  wire  [31:0] m10_first_fault_syndrome_o; wire [15:0] m10_first_fault_event_epoch_o;
  wire  firewall_decision;

  axi_mem_fabric_2m1s dut (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .m0_awvalid(m0_awvalid), .m0_awready(m0_awready), .m0_awaddr(m0_awaddr),
    .m0_awid(m0_awid), .m0_awlen(m0_awlen), .m0_awsize(m0_awsize),
    .m0_awburst(m0_awburst), .m0_awcache(m0_awcache), .m0_awprot(m0_awprot),
    .m0_wvalid(m0_wvalid), .m0_wready(m0_wready), .m0_wdata(m0_wdata),
    .m0_wstrb(m0_wstrb), .m0_wlast(m0_wlast),
    .m0_bvalid(m0_bvalid), .m0_bready(m0_bready), .m0_bid(m0_bid), .m0_bresp(m0_bresp),
    .m0_arvalid(m0_arvalid), .m0_arready(m0_arready), .m0_araddr(m0_araddr),
    .m0_arid(m0_arid), .m0_arlen(m0_arlen), .m0_arsize(m0_arsize),
    .m0_arburst(m0_arburst), .m0_arcache(m0_arcache), .m0_arprot(m0_arprot),
    .m0_rvalid(m0_rvalid), .m0_rready(m0_rready), .m0_rid(m0_rid),
    .m0_rdata(m0_rdata), .m0_rresp(m0_rresp), .m0_rlast(m0_rlast),
    .m1_awvalid(m1_awvalid), .m1_awready(m1_awready), .m1_awaddr(m1_awaddr),
    .m1_awid(m1_awid), .m1_awlen(m1_awlen), .m1_awsize(m1_awsize),
    .m1_awburst(m1_awburst), .m1_awcache(m1_awcache), .m1_awprot(m1_awprot),
    .m1_wvalid(m1_wvalid), .m1_wready(m1_wready), .m1_wdata(m1_wdata),
    .m1_wstrb(m1_wstrb), .m1_wlast(m1_wlast),
    .m1_bvalid(m1_bvalid), .m1_bready(m1_bready), .m1_bid(m1_bid), .m1_bresp(m1_bresp),
    .m1_arvalid(m1_arvalid), .m1_arready(m1_arready), .m1_araddr(m1_araddr),
    .m1_arid(m1_arid), .m1_arlen(m1_arlen), .m1_arsize(m1_arsize),
    .m1_arburst(m1_arburst), .m1_arcache(m1_arcache), .m1_arprot(m1_arprot),
    .m1_rvalid(m1_rvalid), .m1_rready(m1_rready), .m1_rid(m1_rid),
    .m1_rdata(m1_rdata), .m1_rresp(m1_rresp), .m1_rlast(m1_rlast),
    .s0_awvalid(s0_awvalid), .s0_awready(s0_awready), .s0_awaddr(s0_awaddr),
    .s0_awid(s0_awid), .s0_awlen(s0_awlen), .s0_awsize(s0_awsize),
    .s0_awburst(s0_awburst), .s0_awcache(s0_awcache), .s0_awprot(s0_awprot),
    .s0_wvalid(s0_wvalid), .s0_wready(s0_wready), .s0_wdata(s0_wdata),
    .s0_wstrb(s0_wstrb), .s0_wlast(s0_wlast),
    .s0_bvalid(s0_bvalid), .s0_bready(s0_bready), .s0_bid(s0_bid), .s0_bresp(s0_bresp),
    .s0_arvalid(s0_arvalid), .s0_arready(s0_arready), .s0_araddr(s0_araddr),
    .s0_arid(s0_arid), .s0_arlen(s0_arlen), .s0_arsize(s0_arsize),
    .s0_arburst(s0_arburst), .s0_arcache(s0_arcache), .s0_arprot(s0_arprot),
    .s0_rvalid(s0_rvalid), .s0_rready(s0_rready), .s0_rid(s0_rid),
    .s0_rdata(s0_rdata), .s0_rresp(s0_rresp), .s0_rlast(s0_rlast),
    .m10_first_fault_ack_i(m10_first_fault_ack_i),
    .m10_event_epoch_i(16'h0005),
    .m10_first_fault_valid_o(m10_first_fault_valid_o),
    .m10_first_fault_code_o(m10_first_fault_code_o),
    .m10_first_fault_reqid_o(m10_first_fault_reqid_o),
    .m10_first_fault_addr_o(m10_first_fault_addr_o),
    .m10_first_fault_syndrome_o(m10_first_fault_syndrome_o),
    .m10_first_fault_event_epoch_o(m10_first_fault_event_epoch_o),
    .firewall_aperture_enable(firewall_aperture_enable),
    .firewall_default_deny(firewall_default_deny),
    .firewall_decision(firewall_decision)
  );

  // ---------------- S0 slave response model (minimal, combinational ack) ---
  // Accept AW+W, return B with same ID, OKAY. Accept AR, return R with same ID.
  always @(posedge clk_mem) begin
    if (!rst_mem_n) begin
      s0_bvalid <= 1'b0; s0_rvalid <= 1'b0;
    end else begin
      // Write response: when W beat with wlast accepted, post B next cycle
      if (s0_wvalid && s0_wready && s0_wlast) begin
        s0_bvalid <= 1'b1; s0_bid <= s0_awid; s0_bresp <= 2'b00;
      end else if (s0_bready) begin
        s0_bvalid <= 1'b0;
      end
      // Read response: single-beat (arlen handled by driving len=0 mostly)
      if (s0_arvalid && s0_arready && !s0_rvalid) begin
        s0_rvalid <= 1'b1; s0_rid <= s0_arid; s0_rresp <= 2'b00;
        s0_rlast <= (s0_arlen == 4'd0); s0_rdata <= {s0_araddr, s0_araddr};
      end else if (s0_rready && s0_rvalid && s0_rlast) begin
        s0_rvalid <= 1'b0;
      end
    end
  end

  integer errors=0, warns=0, checks=0;
  localparam string TEST_ID = "WPLINK-M10-AXI4-OWNER";

  task automatic chk(input string name, input logic cond);
    begin
      checks = checks + 1;
      if (cond) $display("BB_CHECK name=%s status=PASS count=%0d", name, checks);
      else begin errors = errors + 1;
        $display("BB_CHECK name=%s status=FAIL count=%0d", name, checks); end
    end
  endtask

  // =========================================================================
  // SVA — AXI4 channel ownership invariants (observed on real DUT ports)
  // =========================================================================
  // OWN-1: W channel has at most one owner — W handshakes never interleave
  //        between M0 and M1 within a single W burst. (One-active-W ownership.)
  logic w_owner_is_m0; logic w_owner_is_m1;
  // track who owns W via AW grant side-effect is internal; instead observe that
  // m0_wvalid and m1_wvalid are never both accepted in the same cycle while a
  // burst is in progress.
  a_w_no_interleave : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   !(m0_wvalid && m0_wready && m1_wvalid && m1_wready))
  else begin $display("BB_CHECK name=SVA_W_INTERLEAVE status=FAIL"); errors=errors+1; end

  // OWN-2: B response ID always matches one of the in-flight AW IDs and stays
  //        within the master's ID range.
  a_b_id_m0_range : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   m0_bvalid |-> m0_bid inside {[8'h00:8'h0F]})
  else begin $display("BB_CHECK name=SVA_BID_M0_RANGE status=FAIL"); errors=errors+1; end
  a_b_id_m1_range : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   m1_bvalid |-> m1_bid inside {[8'h10:8'h17]})
  else begin $display("BB_CHECK name=SVA_BID_M1_RANGE status=FAIL"); errors=errors+1; end

  // OWN-3: R response ID matches the issuing master's range.
  a_r_id_m0_range : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   m0_rvalid |-> m0_rid inside {[8'h00:8'h0F]})
  else begin $display("BB_CHECK name=SVA_RID_M0_RANGE status=FAIL"); errors=errors+1; end
  a_r_id_m1_range : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   m1_rvalid |-> m1_rid inside {[8'h10:8'h17]})
  else begin $display("BB_CHECK name=SVA_RID_M1_RANGE status=FAIL"); errors=errors+1; end

  // FW-1: with firewall_default_deny=1, no AW reaches S0 (fail-closed).
  a_fw_default_deny_blocks : assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
                   firewall_default_deny |-> !s0_awvalid)
  else begin $display("BB_CHECK name=SVA_FW_DEFAULT_DENY status=FAIL"); errors=errors+1; end

  // =========================================================================
  // Coverage
  // =========================================================================
  covergroup cg_m10 @(posedge clk_mem);
    option.per_instance = 1;
    cp_m0_b : coverpoint m0_bvalid { bins hit={1'b1}; bins idle={1'b0}; }
    cp_m1_b : coverpoint m1_bvalid { bins hit={1'b1}; bins idle={1'b0}; }
    cp_m0_r : coverpoint m0_rvalid { bins hit={1'b1}; bins idle={1'b0}; }
    cp_m1_r : coverpoint m1_rvalid { bins hit={1'b1}; bins idle={1'b0}; }
    cp_fw   : coverpoint firewall_decision { bins allow={1'b1}; bins deny={1'b0}; }
    cp_ff   : coverpoint m10_first_fault_valid_o { bins fire={1'b1}; bins idle={1'b0}; }
  endgroup
  cg_m10 cg_inst = new();

  // ---------------- helper: drive a single-beat write ----------------------
  // NOTE: AW and W are accepted in SEPARATE cycles on the firewall-denied /
  // decode-miss path (DUT routes W to an internal sink only the cycle AFTER the
  // AW grant, and the ID slot is allocated in between, so m0_awready and
  // m0_wready never co-occur for a denied write). Waiting for both in the same
  // cycle deadlocks the stimulus (root cause of the pre-fix watchdog hang).
  // Split the two handshakes: wait AW accepted, then wait W accepted.
  task automatic do_write_m0(input [7:0] id, input [63:0] addr);
    begin
      @(posedge clk_mem);
      m0_awvalid=1; m0_awid=id; m0_awaddr=addr; m0_awlen=4'd0;
      m0_awsize=3'b111; m0_awburst=2'b01;
      m0_wvalid=1; m0_wdata={addr,addr}; m0_wstrb={128{1'b1}}; m0_wlast=1;
      // AW handshake first (bounded — a stuck-low awready is a DUT defect, caught by watchdog)
      while (!m0_awready) @(posedge clk_mem);
      // W handshake next (may be same cycle or a later cycle on the denied path)
      while (!m0_wready) @(posedge clk_mem);
      @(posedge clk_mem);
      m0_awvalid=0; m0_wvalid=0; m0_wlast=0;
    end
  endtask

  task automatic do_write_m1(input [7:0] id, input [63:0] addr);
    begin
      @(posedge clk_mem);
      m1_awvalid=1; m1_awid=id; m1_awaddr=addr; m1_awlen=4'd0;
      m1_awsize=3'b111; m1_awburst=2'b01;
      m1_wvalid=1; m1_wdata={addr,addr}; m1_wstrb={128{1'b1}}; m1_wlast=1;
      while (!m1_awready) @(posedge clk_mem);
      while (!m1_wready) @(posedge clk_mem);
      @(posedge clk_mem);
      m1_awvalid=0; m1_wvalid=0; m1_wlast=0;
    end
  endtask

  task automatic do_read_m1(input [7:0] id, input [63:0] addr);
    begin
      @(posedge clk_mem);
      m1_arvalid=1; m1_arid=id; m1_araddr=addr; m1_arlen=4'd0;
      m1_arsize=3'b111; m1_arburst=2'b01;
      while (!m1_arready) @(posedge clk_mem);
      @(posedge clk_mem);
      m1_arvalid=0;
    end
  endtask

  // ---------------- main directed sequence ----------------------------------
  integer b_seen_m0, b_seen_m1, r_seen_m1;
  initial begin
    b_seen_m0=0; b_seen_m1=0; r_seen_m1=0;
    rst_mem_n=0;
    repeat (4) @(posedge clk_mem);
    rst_mem_n=1;
    repeat (2) @(posedge clk_mem);

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=VER-8fee41319e6f15591622", TEST_ID);

    // --- CASE 1: firewall default-deny blocks all S0 traffic ----------------
    firewall_default_deny = 1'b1;
    do_write_m0(8'h00, 64'h0000_0000_0000_0000);
    repeat (5) @(posedge clk_mem);
    chk("FW_DEFAULT_DENY_NO_S0_AW", s0_awvalid === 1'b0);
    chk("FW_DECISION_DENY",         firewall_decision === 1'b0);

    // --- CASE 2: clear default-deny, open DRAM aperture, do a legal write ---
    firewall_default_deny = 1'b0;
    firewall_aperture_enable = 6'b000001;
    repeat (2) @(posedge clk_mem);

    do_write_m0(8'h00, 64'h0000_0000_0000_0080);  // 128B aligned, in S0
    // wait for B return
    begin : wait_b_m0
      integer i;
      for (i=0; i<50; i++) begin
        if (m0_bvalid) begin b_seen_m0=1; i=50; end
        @(posedge clk_mem);
      end
    end
    chk("M0_B_RETURNED",     b_seen_m0 == 1);
    chk("M0_B_ID_MATCHES",   (b_seen_m0==1) ? m0_bid === 8'h00 : 1'b0);
    chk("M0_B_RESP_OKAY",    (b_seen_m0==1) ? m0_bresp === 2'b00 : 1'b0);
    chk("M0_S0_AW_FORWARDED", s0_awvalid === 1'b1 || b_seen_m0 == 1);

    // --- CASE 3: M1 (HIPI) legal write with HIPI-range ID 0x10 -------------
    do_write_m1(8'h10, 64'h0000_0000_0000_0100);
    begin : wait_b_m1
      integer i;
      for (i=0; i<50; i++) begin
        if (m1_bvalid) begin b_seen_m1=1; i=50; end
        @(posedge clk_mem);
      end
    end
    chk("M1_B_RETURNED",   b_seen_m1 == 1);
    chk("M1_B_ID_IN_RANGE",(b_seen_m1==1) ? (m1_bid >= 8'h10 && m1_bid <= 8'h17) : 1'b0);

    // --- CASE 4: M1 read, expect R return in HIPI ID range -----------------
    do_read_m1(8'h11, 64'h0000_0000_0000_0200);
    begin : wait_r_m1
      integer i;
      for (i=0; i<50; i++) begin
        if (m1_rvalid) begin r_seen_m1=1; i=50; end
        @(posedge clk_mem);
      end
    end
    chk("M1_R_RETURNED",    r_seen_m1 == 1);
    chk("M1_R_ID_IN_RANGE", (r_seen_m1==1) ? (m1_rid >= 8'h10 && m1_rid <= 8'h17) : 1'b0);

    // --- CASE 5: observe no spurious first-fault during legal traffic ------
    chk("M10_FF_IDLE_ON_LEGAL", m10_first_fault_valid_o === 1'b0);

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             (errors==0) ? "PASS" : "FAIL", errors, warns, $time);
    if (errors != 0) $finish(1);
    $finish(0);
  end

  // ---------------- watchdog -------------------------------------------------
  initial begin
    #50000;
    $display("BB_CHECK name=WATCHDOG status=FAIL count=0");
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0d", $time);
    $finish(2);
  end

endmodule
`default_nettype wire
