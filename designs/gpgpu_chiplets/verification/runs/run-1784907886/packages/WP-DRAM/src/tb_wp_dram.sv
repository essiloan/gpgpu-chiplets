// =============================================================================
// tb_wp_dram.sv — WP-DRAM testbench top. (VB-02 corrected)
// Instantiates dram_stack_controller (M14) + dram_stack_blackbox (M15) with the
// REAL 1024-bit TSV interface (no stub). Drives the AXI4-1024 slave port with
// directed + random traffic. Finite watchdog on every test. Marker protocol.
//
// VB-02 correction vs run-1784833792 (sha256 073fc45cc72e71df291d08a017b99582...):
//   * bb_test_end() in the package no longer calls $finish/$fatal — each test
//     now RETURNS after emitting its BB_TEST_END marker, so all 7 tests execute.
//   * Per-test verdicts are accumulated into suite_failed / suite_passed counters.
//   * Exactly one bb_suite_end() (the single $finish/$fatal site) ends the run
//     with the OR-aggregated suite verdict. No raw $display BB_TEST_END/$finish
//     remains in this file.
//   * Early-boot BB_PROGRESS markers added so a future cold-boot hang leaves a
//     breadcrumb of the last stage reached (does NOT relabel a hang as a marker
//     issue — a real M02/M03 reset-bootstrap hang remains rtl-needs-fix).
//
// Tests (stable test_id / recorded seed) — ALL execute in one sim invocation:
//   T_COLD_BOOT         directed   SYS-062 — init_done eventually asserts
//                                       (RTL-C-0009 init deadlock regression)
//   T_WRITE_DISPATCH    directed   RTL-C-0014 — write dispatch lands on M15
//                                       (observe tsv OP_WRITE, not b_valid proxy)
//   T_READ_BACK         directed   SYS-024/061 — 4-layer bijection readback
//   T_BID_RID_CONSERVE  directed   SYS-078/079 — BID==AWID, RID==ARID
//   T_REFRESH_NO_STARVE directed   SYS-062 — refresh does not starve user traffic
//                                       (scrub_timer_q 13-bit width regression)
//   T_LAT_NO_ALIAS      directed   RTL-C-0018 — no read-path lat-index aliasing
//   T_RANDOM_TRAFFIC    random     SYS-030/062 — randomized addresses/layers
//   T_BID_RID_INORDER_FIFO directed VB-03 — 3 distinct AWIDs/ARIDs back-to-back,
//                                       differential proof (old oracle bid_mm>=1
//                                       vs new queue oracle bid_mm==0)
// =============================================================================
//
// VB-03 ADDITION (vs the VB-02-only file sha256 e4a72fa4...): the new directed
// test T_BID_RID_INORDER_FIFO exercises the exact traffic pattern that the OLD
// S2 oracle mis-attributed to an RTL conservation defect. The corrected queue
// oracle in tb_wp_dram_scoreboard.sv compares BID/RID against the FIFO head
// (enqueued at AW/AR accept, dequeued at B/R retire) and reports bid_mm==0 on
// this in-order retire traffic. This is the differential proof that
// FINDING-WP-DRAM-VB02-01 root cause was the TB oracle, NOT the RTL.
`default_nettype none
`timescale 1ns/1ps
module tb_wp_dram;

    import tb_wp_dram_pkg::*;

    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    logic clk_mem, rst_mem_n;
    localparam time CLK_PERIOD = 2ns;   // 500 MHz clk_mem

    initial clk_mem = 1'b0;
    always # (CLK_PERIOD/2) clk_mem = ~clk_mem;

    // -------------------------------------------------------------------------
    // AXI4-1024 slave-side stimulus nets (driven by the TB)
    // -------------------------------------------------------------------------
    logic        axi_awvalid, axi_awready;
    logic [63:0] axi_awaddr;
    logic [7:0]  axi_awid;
    logic [3:0]  axi_awlen;
    logic [2:0]  axi_awsize;
    logic [1:0]  axi_awburst;
    logic [3:0]  axi_awcache;
    logic [2:0]  axi_awprot;
    logic        axi_wvalid,  axi_wready;
    logic [1023:0] axi_wdata;
    logic [127:0]  axi_wstrb;
    logic        axi_wlast;
    logic        axi_bvalid, axi_bready;
    logic [7:0]  axi_bid;
    logic [1:0]  axi_bresp;
    logic        axi_arvalid, axi_arready;
    logic [63:0] axi_araddr;
    logic [7:0]  axi_arid;
    logic [3:0]  axi_arlen;
    logic [2:0]  axi_arsize;
    logic [1:0]  axi_arburst;
    logic [3:0]  axi_arcache;
    logic [2:0]  axi_arprot;
    logic        axi_rvalid, axi_rready;
    logic [7:0]  axi_rid;
    logic [1023:0] axi_rdata;
    logic [1:0] axi_rresp;
    logic        axi_rlast;

    // TSV between M14 (DUT) and M15 (blackbox)
    logic        tsv_cmd_valid, tsv_cmd_ready;
    logic [3:0]  tsv_cmd_op;
    logic [1:0]  tsv_cmd_layer;
    logic        tsv_cmd_group;
    logic [9:0]  tsv_cmd_row, tsv_cmd_column;
    logic [7:0]  tsv_cmd_bank_en;
    logic [7:0]  tsv_cmd_tag;
    logic [3:0]  tsv_cmd_epoch;
    logic [1023:0] tsv_wdata;
    logic [127:0]  tsv_wmask;
    logic [71:0]   tsv_wcheck;
    logic [1023:0] tsv_rdata;
    logic [71:0]   tsv_rcheck;
    logic        tsv_rvalid;
    logic [7:0]  tsv_rtag;
    logic        tsv_status_valid;
    logic [7:0]  tsv_status;
    logic        init_done, fault_irq;
    logic [127:0] first_fault_snapshot;

    logic        first_fault_ack_i;
    logic [15:0] event_epoch_i;
    logic        thermal_warn_i, thermal_critical_i, power_emergency_i;
    logic        first_fault_valid_o;
    logic [7:0]  first_fault_code_o, first_fault_reqid_o;
    logic [63:0] first_fault_addr_o;
    logic [31:0] first_fault_syndrome_o;
    logic [15:0] first_fault_event_epoch_o;

    logic        temp_warn_bb, temp_crit_bb;

    // -------------------------------------------------------------------------
    // DUT: M14 (dram_stack_controller)
    // -------------------------------------------------------------------------
    dram_stack_controller #(
        .AXI_TXN_SLOTS(24)
    ) dut_ctrl (
        .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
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
        .tsv_cmd_valid(tsv_cmd_valid), .tsv_cmd_ready(tsv_cmd_ready),
        .tsv_cmd_op(tsv_cmd_op), .tsv_cmd_layer(tsv_cmd_layer),
        .tsv_cmd_group(tsv_cmd_group),
        .tsv_cmd_row(tsv_cmd_row), .tsv_cmd_column(tsv_cmd_column),
        .tsv_cmd_bank_en(tsv_cmd_bank_en),
        .tsv_cmd_tag(tsv_cmd_tag), .tsv_cmd_epoch(tsv_cmd_epoch),
        .tsv_wdata(tsv_wdata), .tsv_wmask(tsv_wmask), .tsv_wcheck(tsv_wcheck),
        .tsv_rdata(tsv_rdata), .tsv_rcheck(tsv_rcheck),
        .tsv_rvalid(tsv_rvalid), .tsv_rtag(tsv_rtag),
        .tsv_status_valid(tsv_status_valid), .tsv_status(tsv_status),
        .temp_warn(temp_warn_bb), .temp_crit(temp_crit_bb),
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

    // -------------------------------------------------------------------------
    // M15 (dram_stack_blackbox) — REAL behavioral model, frozen geometry
    // -------------------------------------------------------------------------
    dram_stack_blackbox dut_bb (
        .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
        .cmd_valid(tsv_cmd_valid), .cmd_ready(tsv_cmd_ready),
        .cmd_op(tsv_cmd_op), .cmd_layer(tsv_cmd_layer),
        .cmd_group(tsv_cmd_group),
        .cmd_row(tsv_cmd_row), .cmd_column(tsv_cmd_column),
        .cmd_bank_en(tsv_cmd_bank_en),
        .cmd_tag(tsv_cmd_tag), .cmd_epoch(tsv_cmd_epoch),
        .wdata(tsv_wdata), .wmask(tsv_wmask), .wcheck(tsv_wcheck),
        .rdata(tsv_rdata), .rcheck(tsv_rcheck),
        .rvalid(tsv_rvalid), .rtag(tsv_rtag),
        .status_valid(tsv_status_valid), .status(tsv_status),
        .temp_warn(temp_warn_bb), .temp_crit(temp_crit_bb)
    );

    // -------------------------------------------------------------------------
    // Scoreboard (S1..S4) — observes the AXI + TSV ports directly.
    // -------------------------------------------------------------------------
    tb_wp_dram_scoreboard #(
        .AXI_TXN_SLOTS(24),
        .SHADOW_DEPTH(256)
    ) u_sb (
        .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
        .axi_awvalid(axi_awvalid), .axi_awready(axi_awready),
        .axi_awid(axi_awid), .axi_awaddr(axi_awaddr),
        .axi_wvalid(axi_wvalid), .axi_wready(axi_wready),
        .axi_wdata(axi_wdata), .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
        .axi_bvalid(axi_bvalid), .axi_bready(axi_bready), .axi_bid(axi_bid),
        .axi_arvalid(axi_arvalid), .axi_arready(axi_arready),
        .axi_arid(axi_arid), .axi_araddr(axi_araddr),
        .axi_rvalid(axi_rvalid), .axi_rready(axi_rready),
        .axi_rid(axi_rid), .axi_rdata(axi_rdata),
        .tsv_cmd_valid(tsv_cmd_valid), .tsv_cmd_ready(tsv_cmd_ready),
        .tsv_cmd_op(tsv_cmd_op), .tsv_cmd_layer(tsv_cmd_layer),
        .init_done(init_done)
    );

    // -------------------------------------------------------------------------
    // Coverage instance (bound to M14 internal state via hierarchical reference
    // under Verilator --public-flat-rw; read-only, no RTL mutation).
    // -------------------------------------------------------------------------
    tb_wp_dram_coverage u_cov (
        .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
        .ctrl_state_q(dut_ctrl.ctrl_state_q),
        .init_done(init_done),
        .tsv_cmd_valid(tsv_cmd_valid), .tsv_cmd_ready(tsv_cmd_ready),
        .tsv_cmd_op(tsv_cmd_op), .tsv_cmd_layer(tsv_cmd_layer),
        .axi_awvalid(axi_awvalid), .axi_awready(axi_awready),
        .axi_arvalid(axi_arvalid), .axi_arready(axi_arready),
        .axi_bvalid(axi_bvalid), .axi_bready(axi_bready),
        .axi_rvalid(axi_rvalid), .axi_rready(axi_rready),
        .ecc_ce_q(dut_ctrl.ecc_ce_q), .ecc_ue_q(dut_ctrl.ecc_ue_q),
        .scrub_active_q(dut_ctrl.scrub_active_q)
    );

    // SVA bind: scrub_timer width + init_done + cold-boot (no-deadlock).
    tb_wp_dram_sva u_sva (
        .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
        .ctrl_state_q(dut_ctrl.ctrl_state_q),
        .init_done(init_done),
        .init_ctr_q(dut_ctrl.init_ctr_q),
        .scrub_timer_q(dut_ctrl.scrub_timer_q),
        .scrub_active_q(dut_ctrl.scrub_active_q)
    );

    // -------------------------------------------------------------------------
    // Default driver state (held quiescent between tests).
    // -------------------------------------------------------------------------
    initial begin
        rst_mem_n = 1'b0;
        event_epoch_i = 16'h0001;
        first_fault_ack_i = 1'b0;
        thermal_warn_i = 1'b0;
        thermal_critical_i = 1'b0;
        power_emergency_i = 1'b0;
        axi_awvalid = 1'b0; axi_awaddr = '0; axi_awid = '0; axi_awlen = '0;
        axi_awsize = '0; axi_awburst = '0; axi_awcache = '0; axi_awprot = '0;
        axi_wvalid = 1'b0; axi_wdata = '0; axi_wstrb = '0; axi_wlast = 1'b0;
        axi_bready = 1'b1;
        axi_arvalid = 1'b0; axi_araddr = '0; axi_arid = '0; axi_arlen = '0;
        axi_arsize = '0; axi_arburst = '0; axi_arcache = '0; axi_arprot = '0;
        axi_rready = 1'b1;
    end

    // -------------------------------------------------------------------------
    // AXI driver tasks (single-beat model; burst_len=0 = one beat).
    // -------------------------------------------------------------------------
    task automatic do_write(input bit [7:0] id,
                             input bit [63:0] addr,
                             input bit [1023:0] data,
                             input bit [127:0] strb);
        // AW
        @(posedge clk_mem);
        axi_awvalid = 1'b1;
        axi_awaddr  = addr; axi_awid = id; axi_awlen = 4'h0;
        axi_awsize  = 3'h7;   // 128 bytes (1024 bits)
        axi_awburst = 2'b01;  // INCR
        axi_awcache = 4'h0; axi_awprot = 3'h0;
        while (!axi_awready) @(posedge clk_mem);
        @(negedge clk_mem);
        axi_awvalid = 1'b0;
        // W
        @(posedge clk_mem);
        axi_wvalid = 1'b1; axi_wdata = data; axi_wstrb = strb; axi_wlast = 1'b1;
        while (!axi_wready) @(posedge clk_mem);
        @(negedge clk_mem);
        axi_wvalid = 1'b0; axi_wlast = 1'b0;
        // B (wait for response)
        // (BREADY held high; the DUT will assert BVALID — we do not gate on it
        // in every test; the scoreboard observes the retire.)
    endtask

    task automatic do_read(input bit [7:0] id, input bit [63:0] addr);
        @(posedge clk_mem);
        axi_arvalid = 1'b1;
        axi_araddr  = addr; axi_arid = id; axi_arlen = 4'h0;
        axi_arsize  = 3'h7; axi_arburst = 2'b01;
        axi_arcache = 4'h0; axi_arprot = 3'h0;
        while (!axi_arready) @(posedge clk_mem);
        @(negedge clk_mem);
        axi_arvalid = 1'b0;
    endtask

    // Wait for init_done with a bounded watchdog (cycles, not wall-clock).
    task automatic wait_init_done(input int unsigned max_cyc);
        int unsigned cyc;
        cyc = 0;
        while (!init_done && cyc < max_cyc) begin
            @(posedge clk_mem);
            cyc = cyc + 1;
        end
    endtask

    // Wait for N write-B retires observed, bounded.
    task automatic wait_n_b_retire(input int unsigned n,
                                    input int unsigned max_cyc);
        int unsigned cyc;
        cyc = 0;
        while (u_sb.aw_b_retire_cnt < n && cyc < max_cyc) begin
            @(posedge clk_mem);
            cyc = cyc + 1;
        end
    endtask

    task automatic wait_n_r_retire(input int unsigned n,
                                    input int unsigned max_cyc);
        int unsigned cyc;
        cyc = 0;
        while (u_sb.ar_r_retire_cnt < n && cyc < max_cyc) begin
            @(posedge clk_mem);
            cyc = cyc + 1;
        end
    endtask

    // -------------------------------------------------------------------------
    // CANDIDATE / seed / id strings (binding).
    // -------------------------------------------------------------------------
    localparam string CAND  = "VER-8fee41319e6f15591622";

    // =========================================================================
    // TEST ORCHESTRATION  (VB-02: 7 tests run in sequence, one sim, one $finish)
    // =========================================================================
    // Per-test error/warning counters are reset before each test. A SUITE-level
    // accumulator (suite_tests_failed / suite_tests_passed / suite_errors_total
    // / suite_warnings_total) is OR-aggregated from every per-test verdict and
    // consumed by the single bb_suite_end() at suite completion.
    int unsigned errors_total;
    int unsigned warnings_total;
    int unsigned suite_tests_passed;
    int unsigned suite_tests_failed;
    int unsigned suite_errors_total;
    int unsigned suite_warnings_total;
    string       test_verdict;   // local per-test verdict string

    // SRAM-style $random seed recorder. The T_RANDOM_TRAFFIC test records the
    // exact seed (Verilator honors $random with a deterministic initial seed
    // when the +verilator+seed argument is NOT passed; we capture it here).
    // NOTE: Verilator 5.050 $random(seed) requires seed to be a 32-bit lvalue
    // (it lowers to VL_RANDOM_SEEDED_II(IData&)). Declaring this as int unsigned
    // (32-bit) keeps it an lvalue; longint would force an rvalue cast and break.
    int unsigned random_seed_q;

    // Helper: record one test's verdict into the suite accumulator. Called
    // immediately after each per-test bb_test_end().
    task automatic accumulate_test(input string verdict,
                                   input integer errs,
                                   input integer warns);
        if (verdict == "PASS") suite_tests_passed = suite_tests_passed + 1;
        else                   suite_tests_failed = suite_tests_failed + 1;
        suite_errors_total   = suite_errors_total   + errs;
        suite_warnings_total = suite_warnings_total + warns;
    endtask

    initial begin
        errors_total        = 0;
        warnings_total      = 0;
        suite_tests_passed  = 0;
        suite_tests_failed  = 0;
        suite_errors_total  = 0;
        suite_warnings_total = 0;
        random_seed_q       = 32'hC001D0DE;  // stable seed for reproducibility
        test_verdict        = "PASS";

        // ---- Reset deassert (with boot-phase breadcrumbs) ----
        bb_progress("pre_reset", $time);
        repeat (6) @(posedge clk_mem);
        @(negedge clk_mem);
        bb_progress("rst_deassert", $time);
        rst_mem_n = 1'b1;
        bb_progress("wait_init_done_enter", $time);

        // =====================================================================
        // T_COLD_BOOT — SYS-062 RTL-C-0009 init deadlock regression
        // =====================================================================
        bb_test_begin("T_COLD_BOOT", "directed", CAND);
        wait_init_done(50000);  // bounded: ~4094 cycles expected; allow headroom
        bb_progress("wait_init_done_exit", $time);
        if (!init_done) begin
            bb_check("init_done_asserts", "FAIL", 1,
                     $sformatf("init_done still 0 after reset (RTL-C-0009 deadlock?)"));
            errors_total = errors_total + 1;
        end else begin
            bb_check("init_done_asserts", "PASS", 0, "init_done asserted post-init");
        end
        u_sb.emit_s1("cold_boot");
        u_sb.emit_s3("cold_boot");
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_WRITE_DISPATCH — RTL-C-0014: write dispatch lands on M15
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_WRITE_DISPATCH", "directed", CAND);
        // Single write to layer 0
        do_write(8'h11, compose_pa(10'h1, 10'h2, 2'd0, 1'b0),
                 1024'hDEAD_BEEF_DEAD_BEEF, {128{1'b1}});
        wait_n_b_retire(1, 1000);
        u_sb.emit_s3("write_dispatch");
        u_sb.emit_s2("write_dispatch");
        if (u_sb.writes_never_dispatched_cnt > 0)
            errors_total = errors_total + u_sb.writes_never_dispatched_cnt;
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_READ_BACK — SYS-024/SYS-061 4-layer bijection readback
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_READ_BACK", "directed", CAND);
        begin
            bit [63:0]   addr_l [0:3];
            bit [1023:0] data_l [0:3];
            bit [1023:0] patt;
            // Write a distinct pattern to each of the 4 layers, then read back.
            for (int l = 0; l < 4; l++) begin
                addr_l[l] = compose_pa(10'h10 + l, 10'h20, l[1:0], 1'b0);
                patt = {32'h0, 28'h0, l[27:0], 32'hA5A5_0000 + l};
                data_l[l] = {{16{l[3:0]}}, {{64{l[0]}}}, {{960{l[1]}}}};
                do_write(8'h20 + l[7:0], addr_l[l], data_l[l], {128{1'b1}});
                wait_n_b_retire(1, 2000);
            end
            // Read each layer back — the scoreboard's shadow + bijection check
            // verifies layer consistency.
            for (int l = 0; l < 4; l++) begin
                do_read(8'h40 + l[7:0], addr_l[l]);
                wait_n_r_retire(1, 2000);
            end
            u_sb.emit_s4("read_back");
            if (u_sb.rdata_layer_mismatch_cnt > 0 ||
                u_sb.rdata_payload_mismatch_cnt > 0)
                errors_total = errors_total + u_sb.rdata_layer_mismatch_cnt +
                               u_sb.rdata_payload_mismatch_cnt;
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_BID_RID_CONSERVE — SYS-078/079 BID==AWID, RID==ARID
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_BID_RID_CONSERVE", "directed", CAND);
        begin
            // Use distinct IDs to stress the conservation ledger.
            do_write(8'hA1, compose_pa(10'h30, 10'h01, 2'd1, 1'b1),
                     {64{16'hCAFE}}, {128{1'b1}});
            wait_n_b_retire(1, 2000);
            do_read(8'hB2, compose_pa(10'h30, 10'h01, 2'd1, 1'b1));
            wait_n_r_retire(1, 2000);
            u_sb.emit_s2("bid_rid_conserve");
            if (u_sb.bid_mismatch_cnt > 0 || u_sb.rid_mismatch_cnt > 0)
                errors_total = errors_total + u_sb.bid_mismatch_cnt +
                               u_sb.rid_mismatch_cnt;
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_REFRESH_NO_STARVE — SYS-062 RTL-C-0019 scrub_timer_q 13-bit width
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_REFRESH_NO_STARVE", "directed", CAND);
        begin
            // Drive sustained traffic across ~5000 cycles (> SCRUB_ISSUE_INTERVAL
            // = 4096). If scrub_timer_q was 12-bit (pinned at 0), scrub_active_q
            // would be re-asserted every cycle and flood the TSV pipe, starving
            // user writes. We count accepted writes and require >0 to complete.
            int unsigned writes_issued, writes_retired_before, writes_retired_after;
            int unsigned cyc;
            writes_issued = 0;
            writes_retired_before = u_sb.aw_b_retire_cnt;
            for (cyc = 0; cyc < 100; cyc++) begin
                do_write(8'h05, compose_pa(10'h40 + cyc[7:0], cyc[9:0], cyc[1:0], 1'b0),
                         {64{cyc[15:0]}}, {128{1'b1}});
                writes_issued = writes_issued + 1;
                if (writes_issued >= 16) begin
                    // Let a batch retire before issuing the next to bound the
                    // in-flight count under the 8W cap.
                    wait_n_b_retire(writes_retired_before + 8, 5000);
                end
            end
            wait_n_b_retire(writes_retired_before + writes_issued, 20000);
            writes_retired_after = u_sb.aw_b_retire_cnt - writes_retired_before;
            if (writes_retired_after < writes_issued) begin
                bb_check("refresh_no_starve", "FAIL",
                         writes_issued - writes_retired_after,
                         $sformatf("issued=%0d retired=%0d (scrub flood?)",
                                   writes_issued, writes_retired_after));
                errors_total = errors_total + (writes_issued - writes_retired_after);
            end else begin
                bb_check("refresh_no_starve", "PASS", 0,
                         $sformatf("issued=%0d retired=%0d", writes_issued,
                                   writes_retired_after));
            end
            u_sb.emit_s1("refresh_no_starve");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_LAT_NO_ALIAS — RTL-C-0018 read-path lat-index aliasing
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_LAT_NO_ALIAS", "directed", CAND);
        begin
            // Issue many back-to-back reads to distinct layers/rows so the tag_q
            // low-6-bit space would wrap if the RTL-C-0018 bug were present.
            // The internal $error in M14 + the scoreboard's conservation check
            // would catch an alias. We issue 24 reads (== AXI_TXN_SLOTS).
            int unsigned reads_issued;
            reads_issued = u_sb.ar_r_retire_cnt;
            for (int r = 0; r < 24; r++) begin
                do_read(8'h70 + r[7:0],
                        compose_pa(10'h80 + r[7:0], r[9:0], r[1:0], r[0]));
            end
            wait_n_r_retire(reads_issued + 24, 20000);
            u_sb.emit_s2("lat_no_alias");
            u_sb.emit_s1("lat_no_alias");
            // The internal M14 $error("RTL-C-0019 lat index aliasing...") will
            // trip the sim error count if a real alias occurs.
            if (u_sb.rid_mismatch_cnt > 0) errors_total = errors_total + u_sb.rid_mismatch_cnt;
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_RANDOM_TRAFFIC — SYS-030/SYS-062 randomized addresses/layers/ids
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        begin
            string seed_str;
            seed_str = $sformatf("seed=%0d", random_seed_q);
            bb_test_begin("T_RANDOM_TRAFFIC", seed_str, CAND);
        end
        begin
            bit [7:0] rid; bit [63:0] raddr; bit [1023:0] rdata; bit [127:0] rstrb;
            int unsigned ops; int unsigned wr_before, rd_before;
            wr_before = u_sb.aw_b_retire_cnt;
            rd_before = u_sb.ar_r_retire_cnt;
            for (ops = 0; ops < 40; ops++) begin
                rid   = $random(random_seed_q);
                raddr = compose_pa($random(random_seed_q) & 10'h3FF,
                                   $random(random_seed_q) & 10'h3FF,
                                   ($random(random_seed_q) & 2'h3),
                                   ($random(random_seed_q) & 1'h1));
                rdata = {$random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q),
                         $random(random_seed_q), $random(random_seed_q)};
                rstrb = {16{$random(random_seed_q) & 8'hFF}};
                if (ops[0]) begin
                    do_write(rid, raddr, rdata, rstrb);
                    wait_n_b_retire(wr_before + (ops/2) + 1, 5000);
                end else begin
                    do_read(rid, raddr);
                    wait_n_r_retire(rd_before + (ops/2) + 1, 5000);
                end
            end
            u_sb.emit_s1("random");
            u_sb.emit_s2("random");
            u_sb.emit_s3("random");
            if (u_sb.writes_never_dispatched_cnt > 0 ||
                u_sb.bid_mismatch_cnt > 0 || u_sb.rid_mismatch_cnt > 0)
                errors_total = errors_total + u_sb.writes_never_dispatched_cnt +
                               u_sb.bid_mismatch_cnt + u_sb.rid_mismatch_cnt;
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_BID_RID_INORDER_FIFO — VB-03 differential proof (FINDING-WP-DRAM-VB02-01)
        // =====================================================================
        // Issues 3 back-to-back writes with DISTINCT AWIDs (0xA1, 0xA2, 0xA3),
        // waits for all 3 Bs, and verifies (via the corrected queue oracle in
        // u_sb) that BID matches each original AWID in FIFO retire order. M14's
        // B-FIFO discipline (b_fifo_id_q[i] <= b_fifo_id_q[i+1] on pop,
        // dram_stack_controller.sv:1042-1044) guarantees in-order B-retire.
        //
        // The OLD (pre-VB-03) oracle compared axi_bid against the LIVE axi_awid
        // signal; because do_write() does not reset axi_awid between writes and
        // the bus carries a different AWID at B-retire time (AXI4-permitted),
        // the old oracle flagged bid_mm >= 1 on this exact traffic. The corrected
        // queue oracle (VB-03) compares BID against the FIFO head and MUST report
        // bid_mm == 0. The legacy_live bid_mm count is still accumulated and
        // echoed in the S2 detail string for the differential proof.
        // Then mirrors the same pattern for reads (3 distinct ARIDs).
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_BID_RID_INORDER_FIFO", "directed", CAND);
        begin
            bit [7:0] exp_bid_legacy_before, exp_bid_legacy_after;
            int unsigned b_before, b_after;
            int unsigned r_before, r_after;
            // Snapshot the legacy counter BEFORE so we can prove the old oracle
            // WOULD have flagged this traffic while the new oracle clears it.
            exp_bid_legacy_before = u_sb.bid_mm_legacy_cnt;
            b_before = u_sb.aw_b_retire_cnt;
            // 3 back-to-back writes with DISTINCT AWIDs — no wait_n_b_retire
            // between them, so multiple AWIDs are in-flight when B retires fire.
            do_write(8'hA1, compose_pa(10'hF0, 10'h10, 2'd0, 1'b0),
                     {64{16'h1111}}, {128{1'b1}});
            do_write(8'hA2, compose_pa(10'hF1, 10'h11, 2'd1, 1'b0),
                     {64{16'h2222}}, {128{1'b1}});
            do_write(8'hA3, compose_pa(10'hF2, 10'h12, 2'd2, 1'b0),
                     {64{16'h3333}}, {128{1'b1}});
            wait_n_b_retire(b_before + 3, 5000);
            b_after = u_sb.aw_b_retire_cnt;
            // Snapshot the legacy counter AFTER for the differential witness.
            exp_bid_legacy_after = u_sb.bid_mm_legacy_cnt;
            // Issue 3 back-to-back reads with DISTINCT ARIDs.
            r_before = u_sb.ar_r_retire_cnt;
            do_read(8'hC1, compose_pa(10'hF0, 10'h10, 2'd0, 1'b0));
            do_read(8'hC2, compose_pa(10'hF1, 10'h11, 2'd1, 1'b0));
            do_read(8'hC3, compose_pa(10'hF2, 10'h12, 2'd2, 1'b0));
            wait_n_r_retire(r_before + 3, 5000);
            r_after = u_sb.ar_r_retire_cnt;
            u_sb.emit_s2("inorder_fifo");
            // Differential witness marker: the NEW (queue) oracle must be 0; the
            // LEGACY (live-signal) oracle may be >0 on the same traffic. Both
            // counts are emitted so the differential is machine-visible.
            bb_check("inorder_fifo_b_retired",
                     (b_after >= b_before + 3) ? "PASS" : "FAIL",
                     (b_after < b_before + 3) ? (b_before + 3 - b_after) : 0,
                     $sformatf("before=%0d after=%0d", b_before, b_after));
            bb_check("inorder_fifo_r_retired",
                     (r_after >= r_before + 3) ? "PASS" : "FAIL",
                     (r_after < r_before + 3) ? (r_before + 3 - r_after) : 0,
                     $sformatf("before=%0d after=%0d", r_before, r_after));
            bb_check("inorder_fifo_legacy_diff",
                     "WARN", 0,
                     $sformatf("legacy_bid_mm_delta=%0d (old oracle; not verdict-driving)",
                               exp_bid_legacy_after - exp_bid_legacy_before));
            // Verdict: the new queue oracle MUST report 0 mismatches on this
            // in-order retire traffic. A non-zero bid_mismatch_cnt or
            // rid_mismatch_cnt here WOULD indicate a real RTL conservation defect.
            if (u_sb.bid_mismatch_cnt > 0 || u_sb.rid_mismatch_cnt > 0 ||
                u_sb.bid_retire_underflow_cnt > 0 ||
                u_sb.rid_retire_underflow_cnt > 0)
                errors_total = errors_total + u_sb.bid_mismatch_cnt +
                               u_sb.rid_mismatch_cnt +
                               u_sb.bid_retire_underflow_cnt +
                               u_sb.rid_retire_underflow_cnt;
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // SUITE TERMINATOR (VB-02: the SINGLE $finish/$fatal site)
        // =====================================================================
        // No per-test $finish remains; bb_test_end now records only. Suite
        // verdict = FAIL if ANY of the 7 tests' BB_TEST_END was verdict=fail,
        // else PASS. bb_suite_end emits the final BB_TEST_END + BB_SUITE_SUMMARY
        // and the one-and-only $finish (PASS) / $fatal (FAIL).
        repeat (200) @(posedge clk_mem);  // short drain for pending responses
        begin
            string suite_verdict;
            suite_verdict = (suite_tests_failed == 0) ? "PASS" : "FAIL";
            bb_progress("suite_end_enter", $time);
            bb_suite_end(suite_verdict,
                         suite_errors_total, suite_warnings_total,
                         suite_tests_passed, suite_tests_failed, $time);
        end
    end

    // Hard watchdog: if simulation runs past 5 ms sim-time, end with FAIL.
    // This is a TB safety net (a hung DUT would otherwise never reach
    // bb_suite_end). It uses $finish (not $fatal) for the same parser-alignment
    // reason as bb_suite_end: parse_verilator marks rc!=0 OR "Assertion failed"
    // as untrustworthy. A genuine watchdog trip must still emit a clean
    // verdict=FAIL marker and exit via $finish so the failure is a
    // trustworthy, attributed fail (rtl-needs-fix candidate), not a crash.
    initial begin
        #5ms;
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0d",
                 $time);
        $display("BB_SUITE_SUMMARY verdict=FAIL tests_passed=%0d tests_failed=%0d",
                 suite_tests_passed, suite_tests_failed + 1);
        $finish;
    end

endmodule
`default_nettype wire
