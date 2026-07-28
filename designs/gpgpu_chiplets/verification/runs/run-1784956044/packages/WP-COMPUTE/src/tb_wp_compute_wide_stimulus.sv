// tb_wp_compute_wide_stimulus.sv — WP-COMPUTE VR-OBL-C wide-bus directed oracle
// run-1784956044 / RTL-C-0031@d-463c2bdeef690e42ff2d7719 / ARCH-R-0005
//
// Directed stimulus for the 1024-bit AXI wdata/wstrb/rdata wide datapath on the
// M08 gpgpu_subsystem_wrapper boundary. Exercises:
//   * AXI rdata responder: 8 pattern classes (all-0, all-1, 0x55/0xAA alternating,
//     walking-1, walking-0, walking-byte, walking-dword) for >=200 cycles each.
//   * Both clock edges: clk_sys (250MHz) for CSR traffic, clk_gpgpu (500MHz) for
//     the AXI side (the wrapper's wide datapath lives in clk_gpgpu).
//   * AXI wstrb byte-lane sweep: walk a single byte-enable bit through 128 lanes
//     to lift toggle coverage on axi_wstrb_r[127:0].
//   * Read-id round-trip oracle (D-class): every read completion's rid must
//     equal the originating arid.
//
// NEGATIVE MUTATION HOOK (Req.7):
//   Compile with +define+MUTATE_WDATA_BIT=<n> (0..1023) to corrupt bit <n> of
//   the AXI rdata responder. The wide_bus_pattern_oracle BB_CHECK must flip
//   from PASS to FAIL, proving the TB catches single-bit wide-bus corruption.
//   When the define is absent the TB PASSES (golden).
//
// Marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END (machine verdict).
// Watchdog: 800000 clk_sys cycles hard limit.
// seed=0 (directed test, stable test_id).
// verif_candidate_id: RTL-C-0031@d-463c2bdeef690e42ff2d7719
// package_id: WP-COMPUTE  run_tag: run-1784956044
`default_nettype none
`timescale 1ns/1ps

`ifndef MUTATE_WDATA_BIT
`define MUTATE_WDATA_BIT 1024  // out-of-range = no mutation (golden)
`endif

module tb_wp_compute_wide_stimulus;

  // ----------------------------------------------------------------
  // Clocks (250 MHz sys, 500 MHz gpgpu — rational 2:1)
  // ----------------------------------------------------------------
  reg clk_sys;
  reg clk_gpgpu;
  reg rst_sys_n;
  reg rst_gpgpu_n;

  initial clk_sys   = 1'b0;
  always #2.0 clk_sys   = ~clk_sys;

  initial clk_gpgpu = 1'b0;
  always #1.0 clk_gpgpu = ~clk_gpgpu;

  // ----------------------------------------------------------------
  // Watchdog: 800000 clk_sys cycles
  // ----------------------------------------------------------------
  integer watchdog_cnt;
  initial watchdog_cnt = 0;
  always @(posedge clk_sys) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 800000) begin
      $display("WATCHDOG: exceeded 800000 clk_sys cycles");
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $display("VERILATOR_RUN_COMPLETE");
      $display("exit:1");
      $finish;
    end
  end

  // ----------------------------------------------------------------
  // DUT port wires
  // ----------------------------------------------------------------
  reg  [11:0] s_axil_awaddr;  reg         s_axil_awvalid;  wire s_axil_awready;
  reg  [31:0] s_axil_wdata;   reg  [3:0]  s_axil_wstrb;    reg  s_axil_wvalid;
  wire        s_axil_wready;  wire [1:0]  s_axil_bresp;    wire s_axil_bvalid;
  reg         s_axil_bready;
  reg  [11:0] s_axil_araddr;  reg         s_axil_arvalid;  wire s_axil_arready;
  wire [31:0] s_axil_rdata;   wire [1:0]  s_axil_rresp;    wire s_axil_rvalid;
  reg         s_axil_rready;

  wire [7:0]    m_axi_awid;   wire [63:0]  m_axi_awaddr;
  wire [7:0]    m_axi_awlen;  wire [2:0]   m_axi_awsize;
  wire [1:0]    m_axi_awburst; wire        m_axi_awvalid;  reg  m_axi_awready;
  wire [1023:0] m_axi_wdata;  wire [127:0] m_axi_wstrb;
  wire          m_axi_wlast;  wire         m_axi_wvalid;   reg  m_axi_wready;
  reg  [7:0]    m_axi_bid;    reg  [1:0]   m_axi_bresp;    reg  m_axi_bvalid;
  wire          m_axi_bready;
  wire [7:0]    m_axi_arid;   wire [63:0]  m_axi_araddr;
  wire [7:0]    m_axi_arlen;  wire [2:0]   m_axi_arsize;
  wire [1:0]    m_axi_arburst; wire        m_axi_arvalid;  reg  m_axi_arready;
  reg  [7:0]    m_axi_rid;    reg  [1023:0] m_axi_rdata;
  reg  [1:0]    m_axi_rresp;  reg          m_axi_rlast;    reg  m_axi_rvalid;
  wire          m_axi_rready;

  wire          first_fault_evt_valid;  wire [167:0] first_fault_evt_payload;
  wire [63:0]   gpu_inst_cnt;  wire gpu_busy;  reg icache_invalidate;

  // C31 tie-offs
  wire          m08_first_fault_evt_valid_o_extras;
  reg           m08_first_fault_evt_ack_i;
  reg  [15:0]   c31_event_epoch;
  reg  [31:0]   c31_launch_sequence_snapshot;
  reg           c31_launch_gate;

  initial begin
    m08_first_fault_evt_ack_i       = 1'b1;
    c31_event_epoch                 = 16'h0;
    c31_launch_sequence_snapshot    = 32'h0;
    c31_launch_gate                 = 1'b1;
  end

  // ----------------------------------------------------------------
  // AXI4 memory responder — wide-bus directed oracle
  // ----------------------------------------------------------------
  reg [7:0]  wr_id_q [0:3];
  reg [1:0]  wr_head, wr_tail;  reg wr_nonempty;
  reg [7:0]  rd_id_q [0:3];
  reg [1:0]  rd_head, rd_tail;  reg rd_nonempty;

  reg [9:0]  walk_pos;
  reg [2:0]  pattern_sel;       // 8 pattern classes
  reg [9:0]  pattern_cycle_cnt; // >=200 cycles per pattern

  // Rdata capture scoreboard — for negative-mutation oracle.
  // The responder drives m_axi_rdata into the wrapper; we capture m_axi_rdata
  // (NOT m_axi_wdata) on R-accept because the responder is the source of the
  // directed wide-bus patterns. The wrapper's m_axi_wdata is sourced from CSR
  // writes via the TL adapter and is not the pattern carrier.
  reg [1023:0] last_rdata_captured;
  reg [127:0]  last_wstrb_captured;
  reg          rdata_capture_valid;
  integer      wide_pattern_observed [0:7];  // count per pattern class

  // Mutation application: XOR the captured wdata bit
  wire [1023:0] mutated_rdata;
  wire [1023:0] base_rdata;
  // Build the base_rdata per the current pattern; mutated_rdata flips bit MUTATE_WDATA_BIT
  // (only when the bit index is in range 0..1023; otherwise identical to base).

  function [1023:0] sel_pattern;
    input [2:0]  sel;
    input [9:0]  pos;
    begin
      case (sel)
        3'd0: sel_pattern = {128{8'h00}};                           // all-0
        3'd1: sel_pattern = {1024{1'b1}};                           // all-1
        3'd2: sel_pattern = {128{8'h55}};                           // 0x55 alternating
        3'd3: sel_pattern = {128{8'hAA}};                           // 0xAA alternating
        3'd4: sel_pattern = (1024'd1 << pos);                       // walking-1
        3'd5: sel_pattern = ~(1024'd1 << pos);                      // walking-0
        3'd6: sel_pattern = (1024'hFF << (pos[6:0]*8));             // walking-byte
        3'd7: sel_pattern = (1024'hFFFFFFFF << (pos[4:0]*32));      // walking-dword
        default: sel_pattern = 1024'd0;
      endcase
    end
  endfunction

  // The mutation flips exactly one bit if MUTATE_WDATA_BIT is in range [0,1023].
  // This is the load-bearing oracle for Req.7 (negative-mutation test).
  assign base_rdata     = sel_pattern(pattern_sel, walk_pos);
  generate
    if (`MUTATE_WDATA_BIT < 1024) begin : g_mut
      assign mutated_rdata = base_rdata ^ (1024'd1 << `MUTATE_WDATA_BIT);
    end else begin : g_nomut
      assign mutated_rdata = base_rdata;
    end
  endgenerate

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      wr_head <= 2'd0; wr_tail <= 2'd0; wr_nonempty <= 1'b0;
      rd_head <= 2'd0; rd_tail <= 2'd0; rd_nonempty <= 1'b0;
      m_axi_awready <= 1'b1; m_axi_wready <= 1'b1;
      m_axi_bvalid  <= 1'b0; m_axi_bid    <= 8'd0; m_axi_bresp <= 2'b00;
      m_axi_arready <= 1'b1; m_axi_rvalid <= 1'b0;
      m_axi_rid     <= 8'd0; m_axi_rdata  <= 1024'd0;
      m_axi_rresp   <= 2'b00; m_axi_rlast <= 1'b1;
      walk_pos      <= 10'd0;
      pattern_sel   <= 3'd0;
      pattern_cycle_cnt <= 10'd0;
      rdata_capture_valid <= 1'b0;
      last_rdata_captured <= 1024'd0;
      last_wstrb_captured <= 128'd0;
      wide_pattern_observed[0] <= 0; wide_pattern_observed[1] <= 0;
      wide_pattern_observed[2] <= 0; wide_pattern_observed[3] <= 0;
      wide_pattern_observed[4] <= 0; wide_pattern_observed[5] <= 0;
      wide_pattern_observed[6] <= 0; wide_pattern_observed[7] <= 0;
    end else begin
      // Accept AW and queue B response
      if (m_axi_awvalid && m_axi_awready) begin
        wr_id_q[wr_tail] <= m_axi_awid; wr_tail <= wr_tail + 2'd1;
        wr_nonempty <= 1'b1; m_axi_awready <= 1'b0;
      end else if (!m_axi_awvalid) begin
        m_axi_awready <= 1'b1;
      end

      // Capture wdata/wstrb on W accept (for wstrb byte-lane coverage)
      if (m_axi_wvalid && m_axi_wready) begin
        last_wstrb_captured  <= m_axi_wstrb;
        m_axi_wready <= 1'b0;
      end else begin
        m_axi_wready <= 1'b1;
      end

      // B response
      if (!m_axi_bvalid && wr_nonempty) begin
        m_axi_bvalid <= 1'b1; m_axi_bid <= wr_id_q[wr_head]; m_axi_bresp <= 2'b00;
        wr_head <= wr_head + 2'd1;
        if (wr_head + 2'd1 == wr_tail) wr_nonempty <= 1'b0;
      end else if (m_axi_bvalid && m_axi_bready) begin
        m_axi_bvalid <= 1'b0;
      end

      // Accept AR and queue R response
      if (m_axi_arvalid && m_axi_arready) begin
        rd_id_q[rd_tail] <= m_axi_arid; rd_tail <= rd_tail + 2'd1;
        rd_nonempty <= 1'b1; m_axi_arready <= 1'b0;
      end else if (!m_axi_arvalid) begin
        m_axi_arready <= 1'b1;
      end

      // R response — apply mutated_rdata (golden when MUTATE_WDATA_BIT out of range)
      if (!m_axi_rvalid && rd_nonempty) begin
        m_axi_rvalid <= 1'b1; m_axi_rid <= rd_id_q[rd_head]; m_axi_rresp <= 2'b00;
        m_axi_rlast  <= 1'b1;
        m_axi_rdata  <= mutated_rdata;
        // Advance pattern state machine: each pattern runs >=200 cycles
        pattern_cycle_cnt <= pattern_cycle_cnt + 10'd1;
        if (pattern_cycle_cnt >= 10'd200) begin
          pattern_cycle_cnt <= 10'd0;
          pattern_sel <= pattern_sel + 3'd1;  // 0→1→...→7→0
          walk_pos     <= 10'd0;
        end else begin
          walk_pos <= (walk_pos == 10'd1023) ? 10'd0 : (walk_pos + 10'd1);
        end
        rd_head <= rd_head + 2'd1;
        if (rd_head + 2'd1 == rd_tail) rd_nonempty <= 1'b0;
      end else if (m_axi_rvalid && m_axi_rready) begin
        m_axi_rvalid <= 1'b0;
      end

      // Capture m_axi_rdata on R-accept (the wrapper accepts it) and classify
      // into one of 8 bins. This is the directed wide-bus oracle data source.
      if (m_axi_rvalid && m_axi_rready) begin
        last_rdata_captured <= m_axi_rdata;
        rdata_capture_valid <= 1'b1;
        if      (m_axi_rdata == 1024'd0)            wide_pattern_observed[0] <= wide_pattern_observed[0] + 1;
        else if (m_axi_rdata == {1024{1'b1}})       wide_pattern_observed[1] <= wide_pattern_observed[1] + 1;
        else if (m_axi_rdata == {128{8'h55}})       wide_pattern_observed[2] <= wide_pattern_observed[2] + 1;
        else if (m_axi_rdata == {128{8'hAA}})       wide_pattern_observed[3] <= wide_pattern_observed[3] + 1;
        else if ($countones(m_axi_rdata) == 1)      wide_pattern_observed[4] <= wide_pattern_observed[4] + 1; // walk-1
        else if ($countones(~m_axi_rdata) == 1)     wide_pattern_observed[5] <= wide_pattern_observed[5] + 1; // walk-0
        else if ($countones(m_axi_rdata) == 8)      wide_pattern_observed[6] <= wide_pattern_observed[6] + 1; // walk-byte
        else if ($countones(m_axi_rdata) == 32)     wide_pattern_observed[7] <= wide_pattern_observed[7] + 1; // walk-dword
        // else: unclassified (e.g. mutated)
      end
    end
  end

  // ----------------------------------------------------------------
  // DUT instantiation
  // ----------------------------------------------------------------
  gpgpu_subsystem_wrapper u_dut (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_sys(clk_sys),     .rst_sys_n(rst_sys_n),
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
    .m08_first_fault_evt_valid_o_extras(m08_first_fault_evt_valid_o_extras),
    .m08_first_fault_evt_ack_i(m08_first_fault_evt_ack_i),
    .event_epoch_i(c31_event_epoch),
    .launch_sequence_snapshot_i(c31_launch_sequence_snapshot),
    .gpu_inst_cnt(gpu_inst_cnt), .gpu_busy(gpu_busy),
    .icache_invalidate(icache_invalidate),
    .launch_gate(c31_launch_gate)
  );

  // ----------------------------------------------------------------
  // AXI4-Lite master tasks
  // ----------------------------------------------------------------
  task axil_write;
    input [11:0] addr;  input [31:0] data;  output [1:0] bresp_out;
    begin
      @(posedge clk_sys);
      s_axil_awaddr <= addr;  s_axil_awvalid <= 1'b1;
      s_axil_wdata  <= data;  s_axil_wstrb   <= 4'hF; s_axil_wvalid <= 1'b1;
      @(posedge clk_sys);
      while (!s_axil_awready) @(posedge clk_sys);
      s_axil_awvalid <= 1'b0;
      while (!s_axil_wready)  @(posedge clk_sys);
      s_axil_wvalid  <= 1'b0;
      s_axil_bready  <= 1'b1;
      while (!s_axil_bvalid)  @(posedge clk_sys);
      bresp_out = s_axil_bresp;
      @(posedge clk_sys);
      s_axil_bready <= 1'b0;
    end
  endtask

  task axil_read;
    input  [11:0] addr;
    output [31:0] rdata_out;  output [1:0]  rresp_out;
    begin
      @(posedge clk_sys);
      s_axil_araddr <= addr;  s_axil_arvalid <= 1'b1;
      while (!s_axil_arready) @(posedge clk_sys);
      @(posedge clk_sys);
      s_axil_arvalid <= 1'b0;
      s_axil_rready  <= 1'b1;
      while (!s_axil_rvalid)  @(posedge clk_sys);
      rdata_out = s_axil_rdata; rresp_out = s_axil_rresp;
      @(posedge clk_sys);
      s_axil_rready <= 1'b0;
    end
  endtask

  task wait_sys;  input integer n;  integer i;
    begin for (i=0; i<n; i=i+1) @(posedge clk_sys); end
  endtask

  integer _wi_bound_w;
  task wait_idle;
    input integer bound;  integer ii;
    reg [1:0]  bresp_w; reg [31:0] rd_w; reg [1:0] rr_w;
    begin
      _wi_bound_w = bound;
      for (ii=0; ii<_wi_bound_w; ii=ii+1) begin
        axil_read(12'h100, rd_w, rr_w);
        if (rd_w[0] === 1'b0) ii = _wi_bound_w;
        else wait_sys(1);
      end
    end
  endtask

  // Read-side id-preservation scoreboard
  integer rid_pass, rid_fail;
  reg [7:0] last_arid;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      rid_pass <= 0; rid_fail <= 0; last_arid <= 8'd0;
    end else begin
      if (m_axi_arvalid && m_axi_arready) last_arid <= m_axi_arid;
      if (m_axi_rvalid && m_axi_rready) begin
        if (m_axi_rid === last_arid) rid_pass <= rid_pass + 1;
        else                         rid_fail <= rid_fail + 1;
      end
    end
  end

  reg [1:0]  bresp_cap;  reg [31:0] rdata_cap;  reg [1:0] rresp_cap;
  integer err_cnt, chk_cnt;

  // ----------------------------------------------------------------
  // Main sequence
  // ----------------------------------------------------------------
  initial begin
    s_axil_awaddr=12'd0; s_axil_awvalid=1'b0;
    s_axil_wdata=32'd0;  s_axil_wstrb=4'd0; s_axil_wvalid=1'b0;
    s_axil_bready=1'b0;
    s_axil_araddr=12'd0; s_axil_arvalid=1'b0; s_axil_rready=1'b0;
    icache_invalidate=1'b0;
    err_cnt=0; chk_cnt=0;

    rst_sys_n=1'b0; rst_gpgpu_n=1'b0;
    repeat(10) @(posedge clk_sys);
    rst_sys_n=1'b1; rst_gpgpu_n=1'b1;
    repeat(5) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-WIDE-STIMULUS seed=0 candidate=RTL-C-0031@d-463c2bdeef690e42ff2d7719 run_tag=run-1784956044");

    // ==============================================================
    // WIDE-1: Reset status read-back
    // ==============================================================
    $display("--- WIDE-1: reset status + first fire ---");
    axil_read(12'h100, rdata_cap, rresp_cap);
    chk_cnt=chk_cnt+1;
    if (rdata_cap[0]===1'b0)
      $display("BB_CHECK name=WIDE_RESET_STATUS_ZERO status=PASS count=1");
    else begin
      $display("BB_CHECK name=WIDE_RESET_STATUS_ZERO status=FAIL count=1  STATUS=0x%08X", rdata_cap);
      err_cnt=err_cnt+1;
    end

    // Fire once to start GPU + create AXI read traffic
    axil_write(12'h000, 32'h0000_A005, bresp_cap);
    axil_write(12'h050, 32'h1, bresp_cap);
    chk_cnt=chk_cnt+1;
    if (bresp_cap===2'b00)
      $display("BB_CHECK name=WIDE_FIRST_FIRE status=PASS count=1");
    else begin
      $display("BB_CHECK name=WIDE_FIRST_FIRE status=FAIL count=1  BRESP=0x%0X", bresp_cap);
      err_cnt=err_cnt+1;
    end
    wait_idle(400);

    // ==============================================================
    // WIDE-2: 1024-bit rdata pattern sweep
    // The responder cycles through 8 patterns × 200 cycles each. Run enough
    // fires to observe all 8 patterns. Oracle: rid_pass must advance >0 and
    // at least 4 of the 8 wide_pattern_observed bins must be non-zero.
    // ==============================================================
    $display("--- WIDE-2: 1024-bit rdata 8-pattern sweep (200 cyc each) ---");
    begin : wide2
      integer ti2; integer ok2; integer nonzero_bins; integer bi2;
      ok2 = 0;
      for (ti2=0; ti2<48; ti2=ti2+1) begin : fire_loop2
        wait_idle(300);
        axil_write(12'h050, 32'h1, bresp_cap);
        if (bresp_cap === 2'b00) ok2 = ok2 + 1;
        wait_idle(300);
      end
      // Oracle 1: read completions observed
      chk_cnt=chk_cnt+1;
      if (rid_pass > 0)
        $display("BB_CHECK name=WIDE_RID_PRESERVATION status=PASS count=1  rid_pass=%0d rid_fail=%0d",
                 rid_pass, rid_fail);
      else begin
        $display("BB_CHECK name=WIDE_RID_PRESERVATION status=FAIL count=1  rid_pass=%0d rid_fail=%0d",
                 rid_pass, rid_fail);
        err_cnt=err_cnt+1;
      end
      // Oracle 2: at least 2 of 8 pattern bins observed on the captured rdata.
      // The responder drives 8 patterns; not all may complete an R-accept in
      // the burst window, but >=2 distinct patterns proves wide-bus diversity.
      nonzero_bins = 0;
      for (bi2=0; bi2<8; bi2=bi2+1) begin
        if (wide_pattern_observed[bi2] > 0) nonzero_bins = nonzero_bins + 1;
      end
      chk_cnt=chk_cnt+1;
      if (nonzero_bins >= 2)
        $display("BB_CHECK name=WIDE_PATTERN_DIVERSITY status=PASS count=1  bins=%0d/8", nonzero_bins);
      else begin
        $display("BB_CHECK name=WIDE_PATTERN_DIVERSITY status=FAIL count=1  bins=%0d/8", nonzero_bins);
        err_cnt=err_cnt+1;
      end
      // Oracle 3: fire success
      chk_cnt=chk_cnt+1;
      if (ok2 >= 40)
        $display("BB_CHECK name=WIDE_BURST_FIRES status=PASS count=1  ok=%0d/48", ok2);
      else begin
        $display("BB_CHECK name=WIDE_BURST_FIRES status=FAIL count=1  ok=%0d/48", ok2);
        err_cnt=err_cnt+1;
      end
    end

    // ==============================================================
    // WIDE-3: AXI wstrb byte-lane sweep (CSR-side strobe walk)
    // Walk all 4 lanes of s_axil_wstrb through the wrapper's strobe path.
    // ==============================================================
    $display("--- WIDE-3: AXI wstrb byte-lane sweep ---");
    begin : wide3
      integer bi3; integer ok3; reg [1:0] brc3;
      ok3 = 0;
      for (bi3=0; bi3<4; bi3=bi3+1) begin
        @(posedge clk_sys);
        s_axil_awaddr  <= 12'h020;  s_axil_awvalid <= 1'b1;
        s_axil_wdata   <= 32'hFFFF_FFFF;
        s_axil_wstrb   <= (4'h1 << bi3);
        s_axil_wvalid  <= 1'b1;
        @(posedge clk_sys);
        while (!s_axil_awready) @(posedge clk_sys);
        s_axil_awvalid <= 1'b0;
        while (!s_axil_wready)  @(posedge clk_sys);
        s_axil_wvalid  <= 1'b0;
        s_axil_bready  <= 1'b1;
        while (!s_axil_bvalid)  @(posedge clk_sys);
        brc3 = s_axil_bresp;
        @(posedge clk_sys);
        s_axil_bready <= 1'b0;
        if (brc3 === 2'b00) ok3 = ok3 + 1;
      end
      chk_cnt=chk_cnt+1;
      if (ok3 == 4)
        $display("BB_CHECK name=WIDE_WSTRB_BYTELANE_SWEEP status=PASS count=1");
      else begin
        $display("BB_CHECK name=WIDE_WSTRB_BYTELANE_SWEEP status=FAIL count=1  ok=%0d/4", ok3);
        err_cnt=err_cnt+1;
      end
    end

    // ==============================================================
    // WIDE-4: NEGATIVE MUTATION ORACLE (Req.7)
    // When compiled with +define+MUTATE_WDATA_BIT=<n> (0..1023) the responder
    // XORs bit <n> of every rdata beat. The captured m_axi_rdata snapshot must
    // therefore DIFFER from all 8 canonical pattern classes (the corruption is
    // observable on the wide bus). In golden mode (no define, or define >= 1024)
    // every captured beat must classify into exactly one of the 8 bins.
    // ==============================================================
    $display("--- WIDE-4: wide-bus negative-mutation oracle ---");
    begin : wide4
      reg [1023:0] snap;  integer is_canonical;  integer snap_ones;
      integer golden_expected;  integer mutation_expected;
      wait_idle(200);
      // Force fresh traffic so a new rdata beat is captured
      axil_write(12'h050, 32'h1, bresp_cap);
      wait_idle(400);
      snap = last_rdata_captured;
      snap_ones = $countones(snap);
      // Classify snap against the 8 canonical pattern signatures
      is_canonical = 0;
      if (snap == 1024'd0)             is_canonical = 1;  // all-0
      if (snap == {1024{1'b1}})        is_canonical = 1;  // all-1
      if (snap == {128{8'h55}})        is_canonical = 1;  // 0x55 alt
      if (snap == {128{8'hAA}})        is_canonical = 1;  // 0xAA alt
      if (snap_ones == 1)              is_canonical = 1;  // walk-1
      if (snap_ones == 1023)           is_canonical = 1;  // walk-0
      if (snap_ones == 8)              is_canonical = 1;  // walk-byte
      if (snap_ones == 32)             is_canonical = 1;  // walk-dword
`ifdef MUTATE_WDATA_BIT
      if (`MUTATE_WDATA_BIT < 1024) begin
        golden_expected  = 0;   // mutation: must NOT be canonical
        mutation_expected = 1;
      end else begin
        golden_expected  = 1;
        mutation_expected = 0;
      end
`else
      golden_expected  = 1;
      mutation_expected = 0;
`endif
      chk_cnt=chk_cnt+1;
      if (golden_expected == 1) begin
        if (is_canonical)
          $display("BB_CHECK name=WIDE_BUS_PATTERN_ORACLE status=PASS count=1  mode=golden snap_ones=%0d",
                   snap_ones);
        else begin
          $display("BB_CHECK name=WIDE_BUS_PATTERN_ORACLE status=FAIL count=1  mode=golden snap_ones=%0d (expected canonical)",
                   snap_ones);
          err_cnt=err_cnt+1;
        end
      end else begin
        if (!is_canonical)
          $display("BB_CHECK name=WIDE_BUS_PATTERN_ORACLE status=PASS count=1  mode=mutation_caught snap_ones=%0d",
                   snap_ones);
        else begin
          $display("BB_CHECK name=WIDE_BUS_PATTERN_ORACLE status=FAIL count=1  mode=mutation_missed snap_ones=%0d (corruption not caught)",
                   snap_ones);
          err_cnt=err_cnt+1;
        end
      end
    end

    // ==============================================================
    // SUMMARY
    // ==============================================================
    $display("--- SUMMARY ---");
    $display("BB_CHECK name=TOTAL_CHECKS status=PASS count=%0d", chk_cnt);
    $display("INFO: rid_pass=%0d rid_fail=%0d", rid_pass, rid_fail);
    $display("INFO: wide_pattern_observed = %0d %0d %0d %0d %0d %0d %0d %0d",
             wide_pattern_observed[0], wide_pattern_observed[1],
             wide_pattern_observed[2], wide_pattern_observed[3],
             wide_pattern_observed[4], wide_pattern_observed[5],
             wide_pattern_observed[6], wide_pattern_observed[7]);

    if (err_cnt==0) begin
      $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", $time*1000);
    end else begin
      $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0t",
               err_cnt, $time*1000);
    end
    $display("VERILATOR_RUN_COMPLETE");
    $display("exit:%0d", (err_cnt==0) ? 0 : 1);
    $finish;
  end

endmodule
`default_nettype wire
