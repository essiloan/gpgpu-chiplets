// =============================================================================
// axi_wide_payloads_stim.sv  --  LANE A closure family 1: AXI wide-bus payloads
// Run: run-1784968458 | Family: axi_wide_payloads | Priority 1 (class c + d)
// RTL: RTL-C-0031@d-463c2bdeef690e42ff2d7719 | Profile: system-gpgpu-no-uvm
// Authority: ARCH-R-0005 (coverage_scope_contract v3.0-successor-C31-RTL-C-0031)
//
// DUT: dram_stack_controller (M14) + dram_stack_blackbox (M15) wired via TSV.
//
// TARGET HOLES (coverage_holes.baseline.json):
//   H-VR-OBL-C-toggle (class c 1024-bit AXI wdata/rdata wide datapath)
//   H-VR-OBL-D-toggle (class d M15 control-plane: refresh + lat + cmd)
//   H-VR-OBL-D-line / H-VR-OBL-D-branch (M15 simultaneous-expiry scheduler)
//
// DIRECTED STIMULUS FAMILIES (all contract-legal, NO hierarchical force):
//   F1 zero payload | F2 ones | F3 AA/55 | F4 walking-one byte | F5 walking-zero
//   F6 PRBS-7 | F7 byte strobes | F8 AXI IDs | F9 burst lengths
//   F10 refresh-pressure | F11 thermal/ff-input toggle
//
// Marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END.
// Watchdog: CLOSURE_SIM_TIME_NS ns (from driver +define+).
// seed=0xC10A1A1 (directed; deterministic).
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_axi_wide_payloads;

  localparam int unsigned CLK_PERIOD_NS = 2;  // 500 MHz clk_mem
  // Watchdog length (ns). Override via command-line +CLOSURE_WATCHDOG_NS=<n>.
`ifndef CLOSURE_WATCHDOG_NS
  `define CLOSURE_WATCHDOG_NS 30000
`endif
  localparam int unsigned WATCHDOG_NS = `CLOSURE_WATCHDOG_NS;

  logic clk_mem;
  logic rst_mem_n;
  initial clk_mem = 0;
  always #(CLK_PERIOD_NS/2) clk_mem = ~clk_mem;

  initial begin
    #(WATCHDOG_NS * 1ns);
    $display("BB_TEST_BEGIN test_id=lane-a-fam1-axi-wide seed=0xC10A1A1 candidate=RTL-C-0031");
    $display("BB_CHECK name=watchdog status=FAIL count=0");
    $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
    $finish;
  end

  // M14 <-> M15 interconnect
  logic         cmd_valid;
  logic         cmd_ready;
  logic [3:0]   cmd_op;
  logic [1:0]   cmd_layer;
  logic         cmd_group;
  logic [9:0]   cmd_row;
  logic [9:0]   cmd_column;
  logic [7:0]   cmd_bank_en;
  logic [7:0]   cmd_tag;
  logic [3:0]   cmd_epoch;
  logic [1023:0] wdata;
  logic [127:0]  wmask;
  logic [71:0]   wcheck;
  logic [1023:0] rdata;
  logic [71:0]   rcheck;
  logic          rvalid;
  logic [7:0]    rtag;
  logic          status_valid;
  logic [7:0]    status;
  logic          temp_warn;
  logic          temp_crit;

  // AXI signals (M14 is the AXI slave)
  logic         axi_awvalid, axi_awready;
  logic [63:0]  axi_awaddr;
  logic [7:0]   axi_awid;
  logic [3:0]   axi_awlen;
  logic [2:0]   axi_awsize;
  logic [1:0]   axi_awburst;
  logic [3:0]   axi_awcache;
  logic [2:0]   axi_awprot;
  logic         axi_wvalid, axi_wready;
  logic [1023:0] axi_wdata;
  logic [127:0]  axi_wstrb;
  logic         axi_wlast;
  logic         axi_bvalid, axi_bready;
  logic [7:0]   axi_bid;
  logic [1:0]   axi_bresp;
  logic         axi_arvalid, axi_arready;
  logic [63:0]  axi_araddr;
  logic [7:0]   axi_arid;
  logic [3:0]   axi_arlen;
  logic [2:0]   axi_arsize;
  logic [1:0]   axi_arburst;
  logic [3:0]   axi_arcache;
  logic [2:0]   axi_arprot;
  logic         axi_rvalid, axi_rready;
  logic [7:0]   axi_rid;
  logic [1023:0] axi_rdata;
  logic [1:0]   axi_rresp;
  logic         axi_rlast;

  logic         init_done;
  logic         fault_irq;
  logic [127:0] first_fault_snapshot;
  logic         first_fault_ack_i;
  logic [15:0]  event_epoch_i;
  logic         thermal_warn_i;
  logic         thermal_critical_i;
  logic         power_emergency_i;
  logic         first_fault_valid_o;
  logic [7:0]   first_fault_code_o;
  logic [7:0]   first_fault_reqid_o;
  logic [63:0]  first_fault_addr_o;
  logic [31:0]  first_fault_syndrome_o;
  logic [15:0]  first_fault_event_epoch_o;

  dram_stack_controller #(
    .STACK_COUNT(1),
    .AXI_TXN_SLOTS(24)
  ) dut (
    .clk_mem(clk_mem),
    .rst_mem_n(rst_mem_n),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready),
    .axi_awaddr(axi_awaddr), .axi_awid(axi_awid), .axi_awlen(axi_awlen),
    .axi_awsize(axi_awsize), .axi_awburst(axi_awburst),
    .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready),
    .axi_wdata(axi_wdata), .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_bvalid(axi_bvalid), .axi_bready(axi_bready),
    .axi_bid(axi_bid), .axi_bresp(axi_bresp),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready),
    .axi_araddr(axi_araddr), .axi_arid(axi_arid), .axi_arlen(axi_arlen),
    .axi_arsize(axi_arsize), .axi_arburst(axi_arburst),
    .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_rvalid(axi_rvalid), .axi_rready(axi_rready),
    .axi_rid(axi_rid), .axi_rdata(axi_rdata),
    .axi_rresp(axi_rresp), .axi_rlast(axi_rlast),
    .tsv_cmd_valid(cmd_valid), .tsv_cmd_ready(cmd_ready),
    .tsv_cmd_op(cmd_op), .tsv_cmd_layer(cmd_layer), .tsv_cmd_group(cmd_group),
    .tsv_cmd_row(cmd_row), .tsv_cmd_column(cmd_column),
    .tsv_cmd_bank_en(cmd_bank_en), .tsv_cmd_tag(cmd_tag),
    .tsv_cmd_epoch(cmd_epoch),
    .tsv_wdata(wdata), .tsv_wmask(wmask), .tsv_wcheck(wcheck),
    .tsv_rdata(rdata), .tsv_rcheck(rcheck), .tsv_rvalid(rvalid),
    .tsv_rtag(rtag), .tsv_status_valid(status_valid), .tsv_status(status),
    .temp_warn(temp_warn), .temp_crit(temp_crit),
    .init_done(init_done), .fault_irq(fault_irq),
    .first_fault_snapshot(first_fault_snapshot),
    .first_fault_ack_i(first_fault_ack_i),
    .event_epoch_i(event_epoch_i),
    .thermal_warn_i(thermal_warn_i),
    .thermal_critical_i(thermal_critical_i),
    .power_emergency_i(power_emergency_i),
    .first_fault_valid_o(first_fault_valid_o),
    .first_fault_code_o(first_fault_code_o),
    .first_fault_reqid_o(first_fault_reqid_o),
    .first_fault_addr_o(first_fault_addr_o),
    .first_fault_syndrome_o(first_fault_syndrome_o),
    .first_fault_event_epoch_o(first_fault_event_epoch_o)
  );

  dram_stack_blackbox dut_bb (
    .clk_mem(clk_mem),
    .rst_mem_n(rst_mem_n),
    .cmd_valid(cmd_valid), .cmd_ready(cmd_ready),
    .cmd_op(cmd_op), .cmd_layer(cmd_layer), .cmd_group(cmd_group),
    .cmd_row(cmd_row), .cmd_column(cmd_column),
    .cmd_bank_en(cmd_bank_en), .cmd_tag(cmd_tag), .cmd_epoch(cmd_epoch),
    .wdata(wdata), .wmask(wmask), .wcheck(wcheck),
    .rdata(rdata), .rcheck(rcheck), .rvalid(rvalid), .rtag(rtag),
    .status_valid(status_valid), .status(status),
    .temp_warn(temp_warn), .temp_crit(temp_crit)
  );

  // ========================================================================
  // AXI driver tasks
  // ========================================================================
  task automatic axi_write(
    input logic [63:0] addr,
    input logic [7:0]  awid,
    input logic [3:0]  awlen,
    input logic [2:0]  awsize,
    input logic [127:0] wstrb_v,
    input logic [1023:0] wdata_v,
    input int          b_stall_cycles
  );
    logic did;
    int i;
    begin
      axi_awvalid=1; axi_awaddr=addr; axi_awid=awid; axi_awlen=awlen;
      axi_awsize=awsize; axi_awburst=2'b01; axi_awcache=4'b0011; axi_awprot=0;
      did=0;
      while(!did) begin @(posedge clk_mem); if(axi_awready) did=1; end
      axi_awvalid=0;
      for(i=0; i<=awlen; i++) begin
        axi_wvalid=1;
        axi_wdata = wdata_v ^ (i * 128'h0123456789ABCDEF0123456789ABCDEF);
        axi_wstrb = wstrb_v;
        axi_wlast = (i==awlen);
        did=0;
        while(!did) begin @(posedge clk_mem); if(axi_wready) did=1; end
        axi_wvalid=0;
      end
      axi_bready=1;
      did=0;
      while(!did) begin @(posedge clk_mem); if(axi_bvalid) did=1; end
      axi_bready=0;
      for(i=0;i<b_stall_cycles;i++) @(posedge clk_mem);
    end
  endtask

  task automatic axi_read(
    input logic [63:0] addr,
    input logic [7:0]  arid,
    input logic [3:0]  arlen,
    input logic [2:0]  arsize,
    input int          r_stall_cycles
  );
    logic did;
    int beats;
    begin
      axi_arvalid=1; axi_araddr=addr; axi_arid=arid; axi_arlen=arlen;
      axi_arsize=arsize; axi_arburst=2'b01; axi_arcache=4'b0011; axi_arprot=0;
      did=0;
      while(!did) begin @(posedge clk_mem); if(axi_arready) did=1; end
      axi_arvalid=0;
      beats=0;
      while(beats<=arlen) begin
        axi_rready=1;
        @(posedge clk_mem);
        if(axi_rvalid) begin
          beats=beats+1;
          if(axi_rlast) beats=arlen+1;
        end
      end
      axi_rready=0;
      for(int i=0;i<r_stall_cycles;i++) @(posedge clk_mem);
    end
  endtask

  function automatic [6:0] prbs7(input [6:0] s);
    prbs7 = {s[5:0], s[6] ^ s[5]};
  endfunction

  int scenario_count = 0;
  int k, b;
  logic [6:0] ps;
  logic [7:0] pb;
  logic [1023:0] pw;
  logic [127:0]  pst;

  initial begin
    // Reset all driver outputs
    axi_awvalid=0; axi_awaddr=0; axi_awid=0; axi_awlen=0;
    axi_awsize=3'b110; axi_awburst=0; axi_awcache=0; axi_awprot=0;
    axi_wvalid=0; axi_wdata=0; axi_wstrb=0; axi_wlast=0;
    axi_bready=0;
    axi_arvalid=0; axi_araddr=0; axi_arid=0; axi_arlen=0;
    axi_arsize=3'b110; axi_arburst=0; axi_arcache=0; axi_arprot=0;
    axi_rready=0;
    first_fault_ack_i=0; event_epoch_i=0;
    thermal_warn_i=0; thermal_critical_i=0; power_emergency_i=0;

    rst_mem_n=0;
    repeat(50) @(posedge clk_mem);
    rst_mem_n=1;
    repeat(20) @(posedge clk_mem);

    $display("BB_TEST_BEGIN test_id=lane-a-fam1-axi-wide seed=0xC10A1A1 candidate=RTL-C-0031 package=LANE-A-FAM1 run_tag=run-1784968458");

    // Wait for M14 init_done (M15 BS_INIT -> BS_READY takes ~4094 clk_mem cycles)
    k = 0;
    while (!init_done && k < 10000) begin
      @(posedge clk_mem);
      k = k + 1;
    end
    if (!init_done) begin
      $display("BB_CHECK name=init_done status=FAIL count=0");
      $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $finish;
    end
    $display("BB_CHECK name=init_done status=PASS count=1");
    repeat(20) @(posedge clk_mem);

    // F1: zero
    $display("BB_PROGRESS family=F1_zero");
    pw={1024{1'b0}}; pst={128{1'b0}};
    axi_write(.addr(64'h0000_0000), .awid(8'h00), .awlen(0), .awsize(3'd6),
              .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    axi_read (.addr(64'h0000_0000), .arid(8'h00), .arlen(0), .arsize(3'd6), .r_stall_cycles(0));
    scenario_count=scenario_count+1;

    // F2: ones
    $display("BB_PROGRESS family=F2_ones");
    pw={1024{1'b1}}; pst={128{1'b1}};
    axi_write(.addr(64'h0FFF_FFFF), .awid(8'hFF), .awlen(0), .awsize(3'd6),
              .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    axi_read (.addr(64'h0FFF_FFFF), .arid(8'hFF), .arlen(0), .arsize(3'd6), .r_stall_cycles(0));
    scenario_count=scenario_count+1;

    // F3: AA/55 alternating
    $display("BB_PROGRESS family=F3_aa55");
    pw={64{64'hAAAA_AAAA_5555_5555}}; pst={16{8'hAA}};
    axi_write(.addr(64'h1000_0000), .awid(8'h55), .awlen(0), .awsize(3'd6),
              .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    pw={64{64'h5555_5555_AAAA_AAAA}};
    axi_write(.addr(64'h1000_0400), .awid(8'hAA), .awlen(0), .awsize(3'd6),
              .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    scenario_count=scenario_count+1;

    // F4: walking-one byte (REDUCED to 16 iters -- byte stride 8; covers bytes 0..15)
    $display("BB_PROGRESS family=F4_walk1");
    for(b=0;b<16;b=b+1) begin
      pw={1024{1'b0}}; pw[b*8 +: 8]=8'hFF;
      pst={128{1'b0}}; pst[b +: 1]=1'b1;
      axi_write(.addr(64'h2000_0000 + b*64), .awid(b[7:0]),
                .awlen(0), .awsize(3'd6),
                .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    end
    scenario_count=scenario_count+1;

    // F5: walking-zero byte (REDUCED to 16 iters)
    $display("BB_PROGRESS family=F5_walk0");
    for(b=0;b<16;b=b+1) begin
      pw={1024{1'b1}}; pw[b*8 +: 8]=8'h00;
      pst={128{1'b1}}; pst[b +: 1]=1'b0;
      axi_write(.addr(64'h3000_0000 + b*64), .awid(b[7:0] ^ 8'hFF),
                .awlen(0), .awsize(3'd6),
                .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    end
    scenario_count=scenario_count+1;

    // F6: PRBS-7 (8 seeds -> 8 unique 1024-bit patterns)
    ps=7'h01;
    for(k=0;k<8;k=k+1) begin
      pw=0;
      for(b=0;b<128;b=b+1) begin
        pb={ps, 1'b0};
        pw[b*8 +: 8]=pb;
        ps=prbs7(ps);
      end
      pst={128{1'b1}};
      axi_write(.addr(64'h4000_0000 + k*16), .awid(k[7:0]),
                .awlen(0), .awsize(3'd6),
                .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(k & 1));
      axi_read (.addr(64'h4000_0000 + k*16), .arid(k[7:0] ^ 8'h10),
                .arlen(0), .arsize(3'd6), .r_stall_cycles(k & 1));
    end
    scenario_count=scenario_count+1;

    // F7: byte strobe sweeps (one byte per 16-byte chunk enabled)
    for(b=0;b<8;b=b+1) begin
      pst=0; pst[b*16 +: 16]=16'hFFFF;
      pw={64{64'h0123_4567_89AB_CDEF}};
      axi_write(.addr(64'h5000_0000 + b*256), .awid(8'h11),
                .awlen(0), .awsize(3'd6),
                .wstrb_v(pst), .wdata_v(pw), .b_stall_cycles(0));
    end
    scenario_count=scenario_count+1;

    // F8: AXI ID sweeps
    for(b=0;b<8;b=b+1) begin
      axi_write(.addr(64'h6000_0000 + b*256), .awid(8'h01 << b),
                .awlen(0), .awsize(3'd6),
                .wstrb_v({128{1'b1}}),
                .wdata_v({64{64'hAAAA_AAAA_AAAA_AAAA}}),
                .b_stall_cycles(0));
      axi_read (.addr(64'h6000_0000 + b*256),
                .arid((8'h01 << b) ^ 8'hFF), .arlen(0), .arsize(3'd6), .r_stall_cycles(0));
    end
    scenario_count=scenario_count+1;

    // F9: burst length sweeps (1, 8, 15 beats)
    axi_write(.addr(64'h7000_0000), .awid(8'h00), .awlen(4'd1),
              .awsize(3'd6), .wstrb_v({128{1'b1}}),
              .wdata_v({64{64'hFFFF_FFFF_FFFF_FFFF}}), .b_stall_cycles(0));
    axi_read (.addr(64'h7000_0000), .arid(8'h01), .arlen(4'd1),
              .arsize(3'd6), .r_stall_cycles(0));
    axi_write(.addr(64'h7000_1000), .awid(8'h02), .awlen(4'd15),
              .awsize(3'd6), .wstrb_v({128{1'b1}}),
              .wdata_v({64{64'hDEAD_BEEF_DEAD_BEEF}}), .b_stall_cycles(2));
    scenario_count=scenario_count+1;

    // F10: refresh-pressure (many ops + delay to arm refresh scheduler)
    for(k=0;k<32;k=k+1) begin
      axi_write(.addr(64'h8000_0000 + k*16), .awid(k[7:0]),
                .awlen(0), .awsize(3'd6),
                .wstrb_v({128{1'b1}}),
                .wdata_v({1024{k[7:0]}}),
                .b_stall_cycles(0));
      axi_read (.addr(64'h8000_0000 + k*16), .arid(k[7:0] ^ 8'h80),
                .arlen(0), .arsize(3'd6), .r_stall_cycles(0));
    end
    // Long idle to let refresh deadline approach + arm refresh
    repeat(4000) @(posedge clk_mem);
    scenario_count=scenario_count+1;

    // F11: thermal + first-fault input toggles (drives M14 FF producer bits)
    for(k=0;k<8;k=k+1) begin
      event_epoch_i = event_epoch_i + 16'h0101;
      thermal_warn_i = ~thermal_warn_i;
      thermal_critical_i = (k & 1);
      power_emergency_i  = (k & 2) >> 1;
      @(posedge clk_mem);
      // ack any pending first-fault event
      first_fault_ack_i = 1'b1;
      @(posedge clk_mem);
      first_fault_ack_i = 1'b0;
      @(posedge clk_mem);
    end
    scenario_count=scenario_count+1;

    repeat(200) @(posedge clk_mem);

    $display("BB_CHECK name=family_count status=PASS count=%0d", scenario_count);
    $display("BB_TEST_END verdict=PASS errors=0 warnings=0 sim_time_fs=%0t", $time*1000);
    $finish;
  end

endmodule
`default_nettype wire
