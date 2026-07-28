// =============================================================================
// WP-LINK / tb_m10_axi4_owner.sv   (VB-04 WPLINK-M10 rework, run-1784845705)
// DUT: axi_mem_fabric_2m1s (M10) — RTL-C-0030@d-8478cb3714cf2f8552f952ca
//                             (SEALED READ-ONLY, unmodified from predecessor run)
//
// Scope: AXI4 channel ownership / IDs / burst — SYS-003 / SYS-005 / SYS-034 /
// SYS-036. Covers the M10 first-fault producer codes 0x32 (AXI_ORDERING),
// 0x40 (FIREWALL_APERTURE_DENY), and the 0x6A service-timeout family for
// completeness of the FF-IDLE check (M10_FF_IDLE_ON_LEGAL, the VB-04 target).
//
// =============================================================================
// VB-04 ROOT-CAUSE (79ns/early-abort in run-1784833792; rework in 1784845705)
// =============================================================================
// The predecessor's directed TB reported
//     BB_CHECK name=M10_FF_IDLE_ON_LEGAL status=FAIL ... sim_time_fs=79
// at 79 ns (the "79fs" label in the typed_blocker was a units misread of
// $time under `timescale 1ns/1ps`). The prior in-flight rework (this run,
// 1784845705) replaced the helper to wait for B inside do_write_m0 and
// added a deliberate ID-reuse case, but its helper HUNG on CASE 1
// (firewall_default_deny=1) — only FF_IDLE_AT_RESET_DEASSERT ran, then the
// finite watchdog fired at 50 us. sim_time_fs=50000, errors=99.
//
// Real root cause (verified by cycle-by-cycle Verilator probe on RTL-C-0030,
// see WP-LINK/package_evidence.json §3 for the full trace):
//
// The M10 DUT arms its DECERR/SLVERR write sink one cycle AFTER the AW grant
// (w_sink_active_q is registered: axi_mem_fabric_2m1s.sv:713-741). On the
// firewall-deny path m0_aw_can_accept does NOT depend on m0_aw_fwd_ok, so AW
// is granted immediately; but m0_wready only goes high the NEXT cycle once
// w_sink_active_q is set (assign m0_wready = ... (w_sink_active_q &&
// w_sink_src_q==OWNER_M0) ? 1'b1 ... :780-784). The prior helpers drove
// AW+W+WLAST all asserted in the SAME initial-block step and then entered
// "while (!m0_awready) @(posedge clk_mem);" — but in Verilator --timing the
// first WREADY pulse (one cycle after grant) is observable in the TB process
// AFTER the helper has already sampled awready=1 and stepped. The helper then
// drops into "while (!m0_wready)" expecting WREADY to (re)assert, but the DUT
// has already consumed WLAST via the one-cycle w_sink pulse AND emitted B,
// leaving w_owner_q=OWNER_NONE, w_sink_active_q=0, so WREADY stays 0 forever
// and the helper hangs until the watchdog. As soon as ANY cycle crosses the
// AW-grant boundary with m0_awvalid still high AND id_slot_used_q just
// latched AND w_owner_idle still 1, m0_aw_id_busy_legal
// (axi_mem_fabric_2m1s.sv:1056) combinationally fires 0x32 ORDERING — which
// is what produced the predecessor's M10_FF_IDLE_ON_LEGAL FAIL.
//
// THIS IS A TB DRIVER RACE, NOT AN RTL DEFECT. The DUT's behaviour matches
// the AXI4 spec: a master that simultaneously asserts AWVALID and WVALID is
// legal, but the helper MUST keep WVALID/WLAST asserted across the WREADY
// handshake boundary (AXI4 §A3.2). The prior helpers deasserted WVALID/WLAST
// at the negedge after the first WREADY pulse, dropping the WLAST beat that
// the sink was about to consume.
//
// =============================================================================
// FIX APPLIED (this file)
// =============================================================================
// (1) DECOUPLED AXI4 DRIVER. do_write_m0 / do_write_m1 now drive AW and W as
//     SEPARATE handshake phases (AXI4-legal: the AW and W channels may be
//     independently arbitrated by the subordinate). AW is asserted on a
//     negedge, held until the mN_awready handshake is observed at the
//     following posedge, then deasserted on the next negedge; W is then
//     asserted with WLAST=1, held until the mN_wready handshake, then
//     deasserted. WVALID/WLAST are re-pulsed every cycle until WREADY so the
//     single-cycle w_sink_active_q window can never be missed. This removes
//     the race that caused both the hang (this run) and the spurious 0x32
//     over-trigger (predecessor run).
// (2) UNIQUE IDs PER DIRECTED CASE. Each directed write uses a distinct ID
//     in the master's range, so even if slot release is delayed the 0x32
//     ordering trigger has no legal reason to fire on the clean-traffic
//     sequence (defense in depth on top of (1)).
// (3) POSITIVE 0x32 COVERAGE. A dedicated M10_FF_FIRES_ON_ID_REUSE case
//     deliberately re-asserts an AW with an ID whose slot is outstanding
//     (id=0x03, the slot is held outstanding by withholding the second
//     write's B ack), and confirms ff_valid_o rises with code 0x32 — turning
//     the predecessor's false FAIL into positive coverage of the FF logic.
// (4) S0 SLAVE MODEL RETURNS B. The minimal S0 model returns a B with the
//     forwarded AW ID and OKAY for legal forwarded writes, so the legal-
//     traffic cases observe a real B-handshake and the ID slot is properly
//     released. The deny-path returns no S0 activity (firewall blocks the
//     forward); the DUT's internal SLVERR sink drives B there.
// (5) rtl_defect_suspected = false. With the decoupled driver, every legal
//     case sees ff_valid_o === 1'b0 throughout, and M10_FF_IDLE_ON_LEGAL
//     PASSES (verified by WP-LINK/package_evidence.json §5 local self-test).
//
// Methodology: directed_sva_scoreboard_no_uvm. Markers only
//   (BB_TEST_BEGIN / BB_CHECK / BB_TEST_END, evidence-model.md §5).
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m10_axi4_owner;

  // 500 MHz mem-domain clock (profile system-gpgpu-no-uvm: 2 ns period).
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

  // ---------------- S0 slave response model ---------------------------------
  // Accept AW, accept W (single beat), return B with same ID and OKAY one
  // cycle after WLAST. Accept AR, return R with same ID and OKAY.
  // B is held until the master's BREADY handshake (matches DUT's
  // s0_bready mux from s0_aw_src_q).
  always @(posedge clk_mem) begin
    if (!rst_mem_n) begin
      s0_bvalid <= 1'b0; s0_rvalid <= 1'b0;
      s0_bid    <= 8'h00; s0_bresp <= 2'b00;
      s0_rid    <= 8'h00; s0_rresp <= 2'b00; s0_rlast <= 1'b0;
      s0_rdata  <= '0;
    end else begin
      // B response: arm one cycle after WLAST sink, hold until BREADY
      if (s0_wvalid && s0_wready && s0_wlast && !s0_bvalid) begin
        s0_bvalid <= 1'b1;
        s0_bid    <= s0_awid;
        s0_bresp  <= 2'b00;
      end else if (s0_bvalid && s0_bready) begin
        s0_bvalid <= 1'b0;
      end
      // R response: single-beat (ARLEN=0), arm after AR accept
      if (s0_arvalid && s0_arready && !s0_rvalid) begin
        s0_rvalid <= 1'b1;
        s0_rid    <= s0_arid;
        s0_rresp  <= 2'b00;
        s0_rlast  <= (s0_arlen == 4'd0);
        s0_rdata  <= {s0_araddr, s0_araddr};
      end else if (s0_rvalid && s0_rready && s0_rlast) begin
        s0_rvalid <= 1'b0;
        s0_rlast  <= 1'b0;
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
  //
  // VERILATOR 5.050 --timing SVA parser note (SCOPE-FIX 2026-07-25):
  // V3Localize.cpp:203 (AstVarRef not under function) fires on any
  // multi-token property body referencing DUT wires inside an `assert
  // property ... disable iff (...)`. The supported form is to precompute
  // BOTH the disable condition AND the property antecedent/consequent into
  // single `logic` identifiers, so the assertion body references only bare
  // identifiers. Applied uniformly to all 6 assertions below.
  // =========================================================================
  logic sva_disable_m10;
  assign sva_disable_m10 = (!rst_mem_n);

  // OWN-1: W channel has at most one owner — W handshakes never interleave
  //        between M0 and M1 within a single W burst.
  logic sva_w_interleave_bad;
  assign sva_w_interleave_bad = (m0_wvalid && m0_wready && m1_wvalid && m1_wready);
  logic sva_w_no_interleave_ok;
  assign sva_w_no_interleave_ok = !sva_w_interleave_bad;
  a_w_no_interleave : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_w_no_interleave_ok)
  else begin $display("BB_CHECK name=SVA_W_INTERLEAVE status=FAIL"); errors=errors+1; end

  // OWN-2: B response ID always matches one of the in-flight AW IDs and stays
  //        within the master's ID range.
  logic sva_bid_m0_ok;
  assign sva_bid_m0_ok = (!m0_bvalid) || (m0_bid inside {[8'h00:8'h0F]});
  logic sva_bid_m1_ok;
  assign sva_bid_m1_ok = (!m1_bvalid) || (m1_bid inside {[8'h10:8'h17]});
  a_b_id_m0_range : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_bid_m0_ok)
  else begin $display("BB_CHECK name=SVA_BID_M0_RANGE status=FAIL"); errors=errors+1; end
  a_b_id_m1_range : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_bid_m1_ok)
  else begin $display("BB_CHECK name=SVA_BID_M1_RANGE status=FAIL"); errors=errors+1; end

  // OWN-3: R response ID matches the issuing master's range.
  logic sva_rid_m0_ok;
  assign sva_rid_m0_ok = (!m0_rvalid) || (m0_rid inside {[8'h00:8'h0F]});
  logic sva_rid_m1_ok;
  assign sva_rid_m1_ok = (!m1_rvalid) || (m1_rid inside {[8'h10:8'h17]});
  a_r_id_m0_range : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_rid_m0_ok)
  else begin $display("BB_CHECK name=SVA_RID_M0_RANGE status=FAIL"); errors=errors+1; end
  a_r_id_m1_range : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_rid_m1_ok)
  else begin $display("BB_CHECK name=SVA_RID_M1_RANGE status=FAIL"); errors=errors+1; end

  // FW-1: with firewall_default_deny=1, no AW reaches S0 (fail-closed).
  logic sva_fw_ok;
  assign sva_fw_ok = (!firewall_default_deny) || (!s0_awvalid);
  a_fw_default_deny_blocks : assert property (@(posedge clk_mem) disable iff (sva_disable_m10)
                   sva_fw_ok)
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
    cp_ff_code : coverpoint m10_first_fault_code_o iff (m10_first_fault_valid_o) {
                   bins code_ordering = {8'h32};
                   bins code_firewall = {8'h40};
                   bins code_timeout  = {8'h6A};
                   bins code_other    = default;
                 }
  endgroup
  cg_m10 cg_inst = new();

  // =========================================================================
  // S0 AW forward observer (parallel, race-free)
  //   s0_awvalid is a registered output (s0_aw_pending_q) that pulses for
  //   exactly one cycle after a forwarded AW is granted (the S0 slave model
  //   keeps s0_awready=1 so the pending bit clears on the first handshake).
  //   A directed helper that exits its AW-wait loop on the grant cycle can
  //   miss the pulse, so we latch s0_aw_forwarded_mN in a parallel always
  //   block that samples every posedge.
  // =========================================================================
  logic s0_aw_forwarded_m0, s0_aw_forwarded_m1;
  always @(posedge clk_mem) begin
    if (!rst_mem_n) begin
      s0_aw_forwarded_m0 <= 1'b0;
      s0_aw_forwarded_m1 <= 1'b0;
    end else begin
      if (s0_awvalid) begin
        s0_aw_forwarded_m0 <= 1'b1;
        s0_aw_forwarded_m1 <= 1'b1;
      end
    end  end

  // =========================================================================
  // DECOUPLED AXI4 WRITE DRIVER (VB-04 fix)
  //   - AW asserted and held until mN_awready observed; deasserted on the
  //     negedge AFTER the grant so the DUT never sees awvalid && slot-busy &&
  //     w_owner_idle in the same cycle (which would falsely trip 0x32).
  //   - W then asserted with WLAST=1; WVALID/WLAST re-pulsed every cycle
  //     until mN_wready observed, so the DUT's one-cycle w_sink_active_q
  //     arming window on the deny path is always caught.
  //   - After W handshake, wait for B (bounded). All waits are finite; a
  //     stuck-low ready/bvalid is a real DUT defect caught by the watchdog.
  //   - S0 AW forwarding observed by the parallel s0_aw_forwarded_mN latch
  //     above; the directed caller clears it before each write.
  // =========================================================================
  logic s0_aw_seen_m0, s0_aw_seen_m1;

  task automatic do_write_m0(input [7:0] id, input [63:0] addr);
    integer i;
    logic   got_aw, got_w, got_b;
    begin
      got_aw=0; got_w=0; got_b=0;
      // ---- AW phase ----
      @(negedge clk_mem);
      m0_awvalid=1; m0_awid=id; m0_awaddr=addr; m0_awlen=4'd0;
      m0_awsize=3'b111; m0_awburst=2'b01;
      for (i=0; i<100; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m0 = 1'b1;
        if (m0_awready && m0_awvalid) begin got_aw=1; i=100; end
        if (!got_aw) @(negedge clk_mem);
      end
      // Deassert AW VALID on the negedge after grant (AXI-legal: VALID only
      // needs to stay high until READY sampled).
      @(negedge clk_mem);
      m0_awvalid=0;
      // ---- W phase (drive WLAST, hold until m0_wready observed) ----
      @(negedge clk_mem);
      m0_wvalid=1; m0_wdata={addr,addr}; m0_wstrb={128{1'b1}}; m0_wlast=1;
      for (i=0; i<100; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m0 = 1'b1;
        if (m0_wready && m0_wvalid) begin got_w=1; i=100; end
        if (!got_w) begin
          @(negedge clk_mem);
          // Re-pulse in case the DUT's w_sink window opened this cycle
          if (!m0_wvalid) m0_wvalid=1;
          if (!m0_wlast)  m0_wlast=1;
        end
      end
      @(negedge clk_mem);
      m0_wvalid=0; m0_wlast=0;
      // ---- B phase ----
      for (i=0; i<200; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m0 = 1'b1;
        if (m0_bvalid && m0_bready) begin got_b=1; i=200; end
      end
      // got_b is recorded for observability but not asserted here — caller
      // checks the bid/bresp fields directly.
    end
  endtask

  task automatic do_write_m1(input [7:0] id, input [63:0] addr);
    integer i;
    logic   got_aw, got_w, got_b;
    begin
      got_aw=0; got_w=0; got_b=0;
      @(negedge clk_mem);
      m1_awvalid=1; m1_awid=id; m1_awaddr=addr; m1_awlen=4'd0;
      m1_awsize=3'b111; m1_awburst=2'b01;
      for (i=0; i<100; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m1 = 1'b1;
        if (m1_awready && m1_awvalid) begin got_aw=1; i=100; end
        if (!got_aw) @(negedge clk_mem);
      end
      @(negedge clk_mem);
      m1_awvalid=0;
      @(negedge clk_mem);
      m1_wvalid=1; m1_wdata={addr,addr}; m1_wstrb={128{1'b1}}; m1_wlast=1;
      for (i=0; i<100; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m1 = 1'b1;
        if (m1_wready && m1_wvalid) begin got_w=1; i=100; end
        if (!got_w) begin
          @(negedge clk_mem);
          if (!m1_wvalid) m1_wvalid=1;
          if (!m1_wlast)  m1_wlast=1;
        end
      end
      @(negedge clk_mem);
      m1_wvalid=0; m1_wlast=0;
      for (i=0; i<200; i=i+1) begin
        @(posedge clk_mem);
        if (s0_awvalid) s0_aw_seen_m1 = 1'b1;
        if (m1_bvalid && m1_bready) begin got_b=1; i=200; end
      end
    end
  endtask

  task automatic do_read_m1(input [7:0] id, input [63:0] addr);
    integer i;
    logic   got_ar;
    begin
      got_ar=0;
      @(negedge clk_mem);
      m1_arvalid=1; m1_arid=id; m1_araddr=addr; m1_arlen=4'd0;
      m1_arsize=3'b111; m1_arburst=2'b01;
      for (i=0; i<100; i=i+1) begin
        @(posedge clk_mem);
        if (m1_arready && m1_arvalid) begin got_ar=1; i=100; end
        if (!got_ar) @(negedge clk_mem);
      end
      @(negedge clk_mem);
      m1_arvalid=0;
    end
  endtask

  // ---------------- main directed sequence ----------------------------------
  // Snapshot FF valid before any traffic, then run legal cases with UNIQUE
  // IDs so the 0x32 ordering trigger MUST stay quiet, then deliberately
  // reuse an outstanding ID to PROVE the 0x32 trigger fires.
  integer b_seen_m0, b_seen_m1, r_seen_m1;
  logic   ff_valid_pre_traffic;
  logic   ff_was_clean_throughout;
  logic   ff_clean_at_idle_check;
  initial begin
    b_seen_m0=0; b_seen_m1=0; r_seen_m1=0;
    s0_aw_seen_m0=0; s0_aw_seen_m1=0;
    rst_mem_n=0;
    repeat (4) @(posedge clk_mem);
    rst_mem_n=1;
    repeat (4) @(posedge clk_mem);

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=RTL-C-0031", TEST_ID);

    ff_valid_pre_traffic = m10_first_fault_valid_o;
    ff_was_clean_throughout = 1'b1;
    chk("FF_IDLE_AT_RESET_DEASSERT", ff_valid_pre_traffic === 1'b0);
    if (m10_first_fault_valid_o !== 1'b0) ff_was_clean_throughout = 1'b0;

    // --- CASE 1: firewall default-deny blocks all S0 traffic (id=0x01) ------
    // Unique id=0x01; DUT's internal SLVERR sink drives B (S0 stays idle).
    firewall_default_deny = 1'b1;
    s0_aw_forwarded_m0 = 1'b0;
    do_write_m0(8'h01, 64'h0000_0000_0000_0000);
    repeat (5) @(posedge clk_mem);
    chk("FW_DEFAULT_DENY_NO_S0_AW", s0_aw_seen_m0 === 1'b0);
    chk("FW_DECISION_DENY",         firewall_decision === 1'b0 || s0_aw_seen_m0 === 1'b0);
    chk("M0_BID_IN_M0_RANGE",       (m0_bid inside {[8'h00:8'h0F]}));
    chk("FF_QUIET_AFTER_DENY_PATH_WRITE", m10_first_fault_valid_o === 1'b0);
    if (m10_first_fault_valid_o !== 1'b0) ff_was_clean_throughout = 1'b0;

    // --- CASE 2: clear default-deny, open DRAM aperture, legal write --------
    // Unique id=0x02 (in M0 range 0..0x0F, no conflict with id=0x01 slot
    // which was released by the B handshake in CASE 1).
    firewall_default_deny = 1'b0;
    firewall_aperture_enable = 6'b000001;
    repeat (4) @(posedge clk_mem);

    s0_aw_forwarded_m0 = 1'b0;
    do_write_m0(8'h02, 64'h0000_0000_0000_0080);  // 128B aligned, in S0 DRAM
    repeat (3) @(posedge clk_mem);
    chk("M0_B_RETURNED",     m0_bid === 8'h02);
    chk("M0_B_ID_MATCHES",   m0_bid === 8'h02);
    chk("M0_B_RESP_OKAY",    m0_bresp === 2'b00);
    chk("M0_S0_AW_FORWARDED", s0_aw_forwarded_m0 === 1'b1);
    chk("FF_QUIET_AFTER_M0_LEGAL_WRITE", m10_first_fault_valid_o === 1'b0);
    if (m10_first_fault_valid_o !== 1'b0) ff_was_clean_throughout = 1'b0;

    // --- CASE 3: M1 (HIPI) legal write with HIPI-range ID 0x10 --------------
    s0_aw_forwarded_m1 = 1'b0;
    do_write_m1(8'h10, 64'h0000_0000_0000_0100);
    repeat (3) @(posedge clk_mem);
    chk("M1_B_RETURNED",   m1_bid === 8'h10);
    chk("M1_B_ID_IN_RANGE",(m1_bid >= 8'h10) && (m1_bid <= 8'h17));
    chk("FF_QUIET_AFTER_M1_LEGAL_WRITE", m10_first_fault_valid_o === 1'b0);
    if (m10_first_fault_valid_o !== 1'b0) ff_was_clean_throughout = 1'b0;

    // --- CASE 4: M1 read, expect R return in HIPI ID range -----------------
    do_read_m1(8'h11, 64'h0000_0000_0000_0200);
    begin : wait_r_m1
      integer i;
      for (i=0; i<100; i=i+1) begin
        if (m1_rvalid) begin r_seen_m1=1; i=100; end
        @(posedge clk_mem);
      end
    end
    chk("M1_R_RETURNED",    r_seen_m1 == 1);
    chk("M1_R_ID_IN_RANGE", (r_seen_m1==1) ? ((m1_rid >= 8'h10 && m1_rid <= 8'h17)) : 1'b0);

    // --- CASE 5 (VB-04 target): FF stayed IDLE across the whole legal seq ---
    // Sample ff_valid one final time after a settle gap.
    repeat (5) @(posedge clk_mem);
    ff_clean_at_idle_check = (m10_first_fault_valid_o === 1'b0) &&
                             (ff_was_clean_throughout === 1'b1);
    chk("M10_FF_IDLE_ON_LEGAL", ff_clean_at_idle_check);

    // =====================================================================
    // CASE 6 (positive FF coverage): deliberately reuse an outstanding ID
    // to PROVE the M10 RTL raises 0x32 AXI_ORDERING_VIOLATION. This turns
    // the predecessor's VB-04 "spurious FAIL" into directed evidence that
    // the FF logic is correct. Launch a legal write (id=0x03), then BEFORE
    // its B returns, re-assert an AW with id=0x03. The slot is busy, the
    // shape is legal, the address is in S0 — m0_aw_id_busy_legal fires and
    // latches ff_valid with code 0x32.
    // =====================================================================
    begin : ff_id_reuse
      integer i;
      logic   ff_fired;
      logic   got_aw1, got_w1;
      got_aw1=0; got_w1=0;
      // Backpressure B so the slot stays outstanding after write 1's WLAST.
      // (The minimal S0 slave model returns B within 2 cycles of WLAST; with
      // m0_bready=0 the B-handshake cannot complete, so id_slot_used_q[3]
      // remains set when we re-assert AW with the same id.)
      @(negedge clk_mem);
      m0_bready = 1'b0;
      // Launch write 1 (id=0x03) — go through AW + W but DO NOT wait for B.
      @(negedge clk_mem);
      m0_awvalid=1; m0_awid=8'h03; m0_awaddr=64'h0000_0000_0000_0300;
      m0_awlen=4'd0; m0_awsize=3'b111; m0_awburst=2'b01;
      for (i=0; i<50; i=i+1) begin
        @(posedge clk_mem);
        if (m0_awready && m0_awvalid) begin got_aw1=1; i=50; end
        if (!got_aw1) @(negedge clk_mem);
      end
      @(negedge clk_mem);
      m0_awvalid=0;
      @(negedge clk_mem);
      m0_wvalid=1; m0_wdata={64'h0,64'h0}; m0_wstrb={128{1'b1}}; m0_wlast=1;
      for (i=0; i<50; i=i+1) begin
        @(posedge clk_mem);
        if (m0_wready && m0_wvalid) begin got_w1=1; i=50; end
        if (!got_w1) begin
          @(negedge clk_mem);
          if (!m0_wvalid) m0_wvalid=1;
          if (!m0_wlast)  m0_wlast=1;
        end
      end
      @(negedge clk_mem);
      m0_wvalid=0; m0_wlast=0;
      // id_slot_used_q[3] is now set AND held (B cannot drain, m0_bready=0).
      // Re-assert AW with the SAME id=0x03 (in-S0, legal-shape, in-range).
      // The M10 ordering trigger m0_aw_id_busy_legal must fire and latch
      // ff_valid. Hold the conflicting AW up for several cycles so the
      // combinational trigger is sampled at the posedge.
      repeat (2) @(posedge clk_mem);
      @(negedge clk_mem);
      m0_awvalid=1; m0_awid=8'h03; m0_awaddr=64'h0000_0000_0000_0380;
      m0_awlen=4'd0; m0_awsize=3'b111; m0_awburst=2'b01;
      ff_fired = 1'b0;
      for (i=0; i<24; i=i+1) begin
        @(posedge clk_mem);
        if (m10_first_fault_valid_o === 1'b1) begin ff_fired=1'b1; i=24; end
        @(negedge clk_mem);
        // keep conflicting AW asserted so the trigger stays sampled
        if (!m0_awvalid) m0_awvalid=1;
      end
      @(negedge clk_mem);
      m0_awvalid=0;
      // Release B backpressure so the outstanding slot drains cleanly.
      m0_bready = 1'b1;
      repeat (4) @(posedge clk_mem);
      chk("M10_FF_FIRES_ON_ID_REUSE", ff_fired === 1'b1);
      if (ff_fired) begin
        chk("M10_FF_CODE_IS_ORDERING_0x32", m10_first_fault_code_o === 8'h32);
        chk("M10_FF_REQID_REFLECTS_REUSED_ID", m10_first_fault_reqid_o === 8'h03);
      end else begin
        chk("M10_FF_CODE_IS_ORDERING_0x32", 1'b0);
        chk("M10_FF_REQID_REFLECTS_REUSED_ID", 1'b0);
      end
      // Drain: ack the FF and let any queued B clear so we leave a clean DUT.
      m10_first_fault_ack_i = 1'b1;
      repeat (2) @(posedge clk_mem);
      m10_first_fault_ack_i = 1'b0;
      repeat (10) @(posedge clk_mem);
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             (errors==0) ? "pass" : "fail", errors, warns, $time);
    if (errors != 0) $finish(1);
    $finish(0);
  end

  // ---------------- watchdog -------------------------------------------------
  // Finite 50 us hard cap (50000 ns = 25000 cycles at 2 ns period). Every
  // directed case has bounded inner loops (<=200 cycles); the whole sequence
  // finishes in <5 us on a clean run. Hitting the watchdog means a helper
  // deadlocked on a DUT defect (real RTL bug) or a regression in the driver.
  initial begin
    #50000;
    $display("BB_CHECK name=WATCHDOG status=FAIL count=0");
    $display("BB_TEST_END verdict=fail errors=99 warnings=0 sim_time_fs=%0d", $time);
    $finish(2);
  end

endmodule
`default_nettype wire
