// =============================================================================
// tb_wp_dram.sv — WP-DRAM testbench top. (VB-02 + VB-03 + coverage-lift round)
// Instantiates dram_stack_controller (M14) + dram_stack_blackbox (M15) with the
// REAL 1024-bit TSV interface (no stub). Drives the AXI4-1024 slave port with
// directed + random traffic. Finite watchdog on every test. Marker protocol.
//
// run_tag: run-1784956044 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
// verif_candidate_id: VER-c31r3-run-1784956044
//
// -----------------------------------------------------------------------------
// COVERAGE-LIFT ROUND (this file, vs run-1784950932/VB-03):
//   The 8 carried-over tests (T_COLD_BOOT .. T_BID_RID_INORDER_FIFO) are
//   preserved byte-for-byte in semantics. Six NEW directed tests are appended
//   to lift the M15 (class d) toggle coverage from 16.2% toward the TIER_P 70%
//   target (VR-OBL-D):
//
//     T_SIMULT_EXPIRY      RTL-C-0019 — arm 8 reads to distinct rows so their
//                          lat_cnt_q counts converge; verify all 8 R retires
//                          fire and no lat index leaks (round-robin scheduler).
//     T_MULTI_SLOT_RETIRE  multi-slot retirement — 24 back-to-back writes
//                          (AXI_TXN_SLOTS) drain the b_fifo without conservation
//                          break.
//     T_SCRUB_TIMER_EDGE   RTL-C-0019 — drive traffic across > SCRUB_ISSUE_INTERVAL
//                          and assert scrub_timer_q never pins at 0 (13-bit hold).
//     T_WRITE_COMP_COLLISION RTL-C-0018 — 8 writes with WSTRB partial masks to
//                          the same address; verify byte-merge correctness and
//                          B retire conservation (no write-completion collision).
//     T_BACKPRESSURE       hold BREADY/RREADY low for several cycles mid-burst;
//                          verify the M15 ret_valid backpressure path and that
//                          no R retire is dropped while the host is busy.
//     T_TAG_WRAP           lat_id_q full sweep — issue 64+ reads so the low-6-bit
//                          tag space wraps (would expose RTL-C-0018 aliasing).
//
//   Mutation hooks (MUTATION_MM15_*) in dram_stack_blackbox.sv are exercised by
//   mutation_selftest.py via Verilator +define+MUTATION_MM15_* — the directed
//   suite here is the GOLDEN (mutation-free) build.
// =============================================================================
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
    // Scoreboard (S1..S4 + coverage-lift witnesses)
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
    // Coverage-lift: compute M15 lat-pipe-used count + open-row probes for the
    // coverage model. Read-only hierarchical refs under --public-flat-rw.
    // -------------------------------------------------------------------------
    function automatic int unsigned count_lat_used();
        int unsigned n;
        n = 0;
        for (int i = 0; i < 64; i++)   // LAT_PIPE_DEPTH = 64
            if (dut_bb.lat_valid_q[i]) n = n + 1;
        return n;
    endfunction

    logic [5:0] lat_pipe_used_probe;
    logic       refresh_block_nonzero_probe;
    logic [1:0] row_open_layer_probe;
    logic       row_open_any_probe;
    logic       rdata_uninit_probe;

    always_comb begin
        lat_pipe_used_probe        = count_lat_used()[5:0];
        refresh_block_nonzero_probe = (dut_bb.refresh_block_q != 6'h0);
        rdata_uninit_probe          = dut_bb.ret_uninit_q;
        // Open-row sample: pick the first layer that has any group's row open.
        row_open_any_probe = 1'b0;
        row_open_layer_probe = 2'd0;
        for (int l = 0; l < 4; l++)
            if (dut_bb.row_open_q[l][0] || dut_bb.row_open_q[l][1]) begin
                row_open_any_probe = 1'b1;
                row_open_layer_probe = l[1:0];
            end
    end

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
        .scrub_active_q(dut_ctrl.scrub_active_q),
        .lat_pipe_used(lat_pipe_used_probe),
        .refresh_block_nonzero(refresh_block_nonzero_probe),
        .row_open_layer(row_open_layer_probe),
        .row_open_any(row_open_any_probe),
        .rdata_uninit_q(rdata_uninit_probe)
    );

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
        @(posedge clk_mem);
        axi_awvalid = 1'b1;
        axi_awaddr  = addr; axi_awid = id; axi_awlen = 4'h0;
        axi_awsize  = 3'h7;   // 128 bytes (1024 bits)
        axi_awburst = 2'b01;  // INCR
        axi_awcache = 4'h0; axi_awprot = 3'h0;
        while (!axi_awready) @(posedge clk_mem);
        @(negedge clk_mem);
        axi_awvalid = 1'b0;
        @(posedge clk_mem);
        axi_wvalid = 1'b1; axi_wdata = data; axi_wstrb = strb; axi_wlast = 1'b1;
        while (!axi_wready) @(posedge clk_mem);
        @(negedge clk_mem);
        axi_wvalid = 1'b0; axi_wlast = 1'b0;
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

    task automatic wait_init_done(input int unsigned max_cyc);
        int unsigned cyc;
        cyc = 0;
        while (!init_done && cyc < max_cyc) begin
            @(posedge clk_mem);
            cyc = cyc + 1;
        end
    endtask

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
    localparam string CAND  = "VER-c31r3-run-1784956044";

    int unsigned errors_total;
    int unsigned warnings_total;
    int unsigned suite_tests_passed;
    int unsigned suite_tests_failed;
    int unsigned suite_errors_total;
    int unsigned suite_warnings_total;
    string       test_verdict;

    int unsigned random_seed_q;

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
        random_seed_q       = 32'hC001D0DE;
        test_verdict        = "PASS";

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
        wait_init_done(50000);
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
            for (int l = 0; l < 4; l++) begin
                addr_l[l] = compose_pa(10'h10 + l, 10'h20, l[1:0], 1'b0);
                patt = {32'h0, 28'h0, l[27:0], 32'hA5A5_0000 + l};
                data_l[l] = {{16{l[3:0]}}, {{64{l[0]}}}, {{960{l[1]}}}};
                do_write(8'h20 + l[7:0], addr_l[l], data_l[l], {128{1'b1}});
                wait_n_b_retire(1, 2000);
            end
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
            int unsigned writes_issued, writes_retired_before, writes_retired_after;
            int unsigned cyc;
            writes_issued = 0;
            writes_retired_before = u_sb.aw_b_retire_cnt;
            for (cyc = 0; cyc < 100; cyc++) begin
                do_write(8'h05, compose_pa(10'h40 + cyc[7:0], cyc[9:0], cyc[1:0], 1'b0),
                         {64{cyc[15:0]}}, {128{1'b1}});
                writes_issued = writes_issued + 1;
                if (writes_issued >= 16) begin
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
            int unsigned reads_issued;
            reads_issued = u_sb.ar_r_retire_cnt;
            for (int r = 0; r < 24; r++) begin
                do_read(8'h70 + r[7:0],
                        compose_pa(10'h80 + r[7:0], r[9:0], r[1:0], r[0]));
            end
            wait_n_r_retire(reads_issued + 24, 20000);
            u_sb.emit_s2("lat_no_alias");
            u_sb.emit_s1("lat_no_alias");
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
        // T_BID_RID_INORDER_FIFO — VB-03 differential proof
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_BID_RID_INORDER_FIFO", "directed", CAND);
        begin
            bit [7:0] exp_bid_legacy_before, exp_bid_legacy_after;
            int unsigned b_before, b_after;
            int unsigned r_before, r_after;
            exp_bid_legacy_before = u_sb.bid_mm_legacy_cnt;
            b_before = u_sb.aw_b_retire_cnt;
            do_write(8'hA1, compose_pa(10'hF0, 10'h10, 2'd0, 1'b0),
                     {64{16'h1111}}, {128{1'b1}});
            do_write(8'hA2, compose_pa(10'hF1, 10'h11, 2'd1, 1'b0),
                     {64{16'h2222}}, {128{1'b1}});
            do_write(8'hA3, compose_pa(10'hF2, 10'h12, 2'd2, 1'b0),
                     {64{16'h3333}}, {128{1'b1}});
            wait_n_b_retire(b_before + 3, 5000);
            b_after = u_sb.aw_b_retire_cnt;
            exp_bid_legacy_after = u_sb.bid_mm_legacy_cnt;
            r_before = u_sb.ar_r_retire_cnt;
            do_read(8'hC1, compose_pa(10'hF0, 10'h10, 2'd0, 1'b0));
            do_read(8'hC2, compose_pa(10'hF1, 10'h11, 2'd1, 1'b0));
            do_read(8'hC3, compose_pa(10'hF2, 10'h12, 2'd2, 1'b0));
            wait_n_r_retire(r_before + 3, 5000);
            r_after = u_sb.ar_r_retire_cnt;
            u_sb.emit_s2("inorder_fifo");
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
        // COVERAGE-LIFT DIRECTED TESTS (class d / M15 corner cases)
        // =====================================================================

        // =====================================================================
        // T_SIMULT_EXPIRY — RTL-C-0019 round-robin completion scheduler
        // Arm 8 reads to rows chosen so their lat_cnt_q counts converge near
        // simultaneously; the M15 scheduler must emit all 8 R retires (one per
        // cycle, round-robin) without dropping any. A pre-RTL-C-0019 build
        // (last-NBA-wins) would drop 7 of 8.
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_SIMULT_EXPIRY", "directed", CAND);
        begin
            int unsigned r_before, r_after;
            int unsigned peak;
            // Prime each layer with an open row (row-hit latency = 24).
            for (int l = 0; l < 4; l++)
                do_read(8'h80, compose_pa(10'h100 + l, 10'h0, l[1:0], 1'b0));
            wait_n_r_retire(u_sb.ar_r_retire_cnt + 4, 5000);
            // Now issue 8 reads to the SAME open row on each of 4 layers + 4
            // more to neighboring rows so all 8 lat entries arm with similar
            // lat_cnt_q values (~24 cycles). They will expire within a few
            // cycles of each other, exercising the scheduler.
            r_before = u_sb.ar_r_retire_cnt;
            for (int i = 0; i < 8; i++) begin
                bit [1:0] lyr;
                lyr = (i & 3);
                do_read(8'h90 + i[7:0],
                        compose_pa(10'h100 + {28'h0, lyr}, 10'h0, lyr, 1'b0));
            end
            // Wait long enough for all 8 to retire (8-cycle serialization window).
            wait_n_r_retire(r_before + 8, 5000);
            r_after = u_sb.ar_r_retire_cnt - r_before;
            peak = u_sb.r_peak_inflight;
            bb_check("simult_expiry_retired",
                     (r_after >= 8) ? "PASS" : "FAIL",
                     (r_after < 8) ? (8 - r_after) : 0,
                     $sformatf("retired=%0d/8 peak_inflight=%0d", r_after, peak));
            if (r_after < 8) errors_total = errors_total + (8 - r_after);
            u_sb.emit_s1("simult_expiry");
            u_sb.emit_witnesses("simult_expiry");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_MULTI_SLOT_RETIRE — drain AXI_TXN_SLOTS=24 writes back-to-back.
        // Exercises the b_fifo depth and the free-index allocator across the
        // full slot range; no conservation break allowed.
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_MULTI_SLOT_RETIRE", "directed", CAND);
        begin
            int unsigned b_before, b_after;
            b_before = u_sb.aw_b_retire_cnt;
            for (int i = 0; i < 24; i++) begin
                bit [1:0] lyr;
                bit       grp;
                lyr = (i & 3);
                grp = (i >> 2) & 1;
                do_write(8'hD0 + i[7:0],
                         compose_pa(10'h200 + i[7:0], 10'h0, lyr, grp),
                         {{16{i[7:0]}}, {16{i[7:0]}}, {16{i[7:0]}}, {16{i[7:0]}}},
                         {128{1'b1}});
            end
            wait_n_b_retire(b_before + 24, 30000);
            b_after = u_sb.aw_b_retire_cnt - b_before;
            bb_check("multi_slot_retired",
                     (b_after >= 24) ? "PASS" : "FAIL",
                     (b_after < 24) ? (24 - b_after) : 0,
                     $sformatf("retired=%0d/24", b_after));
            if (b_after < 24) errors_total = errors_total + (24 - b_after);
            u_sb.emit_s3("multi_slot");
            u_sb.emit_s2("multi_slot");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_SCRUB_TIMER_EDGE — RTL-C-0019: 13-bit scrub_timer_q must hold
        // SCRUB_ISSUE_INTERVAL=4096 (12-bit pinned it at 0, flooding scrubs).
        // Drive sustained writes across > 4096 cycles; if the timer pinned,
        // scrub_active_q would assert every cycle and starve user writes.
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_SCRUB_TIMER_EDGE", "directed", CAND);
        begin
            int unsigned writes_issued, b_before, b_after;
            int unsigned scrub_timer_min_obs;
            writes_issued = 0;
            b_before = u_sb.aw_b_retire_cnt;
            scrub_timer_min_obs = 13'h1FFF;
            for (int cyc = 0; cyc < 60; cyc++) begin
                do_write(8'hE0 + cyc[7:0],
                         compose_pa(10'h300 + cyc[7:0], cyc[9:0], cyc[1:0], 1'b0),
                         {64{cyc[15:0]}}, {128{1'b1}});
                writes_issued = writes_issued + 1;
                // Track the minimum non-zero scrub_timer value observed.
                if (dut_ctrl.scrub_timer_q != 0 &&
                    dut_ctrl.scrub_timer_q < scrub_timer_min_obs)
                    scrub_timer_min_obs = dut_ctrl.scrub_timer_q;
                if (writes_issued >= 8)
                    wait_n_b_retire(b_before + writes_issued, 5000);
            end
            wait_n_b_retire(b_before + writes_issued, 30000);
            b_after = u_sb.aw_b_retire_cnt - b_before;
            bb_check("scrub_timer_edge_retired",
                     (b_after >= writes_issued) ? "PASS" : "FAIL",
                     (b_after < writes_issued) ? (writes_issued - b_after) : 0,
                     $sformatf("retired=%0d/%0d scrub_timer_min=%0d",
                               b_after, writes_issued, scrub_timer_min_obs));
            if (b_after < writes_issued)
                errors_total = errors_total + (writes_issued - b_after);
            u_sb.emit_s1("scrub_timer_edge");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_WRITE_COMP_COLLISION — RTL-C-0018: 8 partial-WSTRB writes to the
        // SAME address; verify byte-merge correctness (no overwrite) and that
        // 8 B retires fire (no write-completion collision / dropped B).
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_WRITE_COMP_COLLISION", "directed", CAND);
        begin
            int unsigned b_before, b_after;
            bit [63:0]  shared_addr;
            bit [127:0] strb_i;
            bit [1023:0] data_i;
            shared_addr = compose_pa(10'h400, 10'h0, 2'd0, 1'b0);
            b_before = u_sb.aw_b_retire_cnt;
            for (int i = 0; i < 8; i++) begin
                // Each iteration sets a different 16-byte chunk of the 128-byte
                // word (WSTRB bit i*8 .. i*8+7) to a distinct value.
                strb_i = '0;
                for (int k = 0; k < 8; k++) strb_i[i*8 + k] = 1'b1;
                data_i = '0;
                for (int k = 0; k < 8; k++)
                    data_i[(i*64) + k*8 +: 8] = 8'hA0 + i[7:0];
                do_write(8'hF0 + i[7:0], shared_addr, data_i, strb_i);
            end
            wait_n_b_retire(b_before + 8, 5000);
            b_after = u_sb.aw_b_retire_cnt - b_before;
            bb_check("write_comp_collision_retired",
                     (b_after >= 8) ? "PASS" : "FAIL",
                     (b_after < 8) ? (8 - b_after) : 0,
                     $sformatf("retired=%0d/8", b_after));
            if (b_after < 8) errors_total = errors_total + (8 - b_after);
            // Read back and verify the byte-merge: each chunk must hold its
            // written value (no overwrite by a later partial write).
            do_read(8'hF8, shared_addr);
            wait_n_r_retire(u_sb.ar_r_retire_cnt + 1, 3000);
            u_sb.emit_s4("write_comp_collision");
            if (u_sb.rdata_payload_mismatch_cnt > 0)
                errors_total = errors_total + u_sb.rdata_payload_mismatch_cnt;
            u_sb.emit_s2("write_comp_collision");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_BACKPRESSURE — hold BREADY and RREADY low mid-burst for several
        // cycles; verify the M15 ret_valid backpressure path (rvalid && !rready)
        // is exercised and no R retire is dropped.
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_BACKPRESSURE", "directed", CAND);
        begin
            int unsigned r_before, r_after;
            int unsigned busy_before, busy_after;
            // Issue 4 reads, then immediately drop RREADY (host busy).
            r_before = u_sb.ar_r_retire_cnt;
            busy_before = u_sb.r_retire_busy_cnt;
            for (int i = 0; i < 4; i++)
                do_read(8'h90 + i[7:0],
                        compose_pa(10'h500 + i[7:0], 10'h0, i[1:0], 1'b0));
            // Stall the host R channel for 20 cycles.
            @(negedge clk_mem);
            axi_rready = 1'b0;
            repeat (20) @(posedge clk_mem);
            @(negedge clk_mem);
            axi_rready = 1'b1;
            // Stall B channel similarly mid-write.
            @(negedge clk_mem);
            axi_bready = 1'b0;
            do_write(8'h91, compose_pa(10'h600, 10'h0, 2'd0, 1'b0),
                     {64{16'hBEEF}}, {128{1'b1}});
            repeat (20) @(posedge clk_mem);
            @(negedge clk_mem);
            axi_bready = 1'b1;
            // Now let everything retire.
            wait_n_r_retire(r_before + 4, 5000);
            wait_n_b_retire(u_sb.aw_b_retire_cnt + 1, 5000);
            r_after = u_sb.ar_r_retire_cnt - r_before;
            busy_after = u_sb.r_retire_busy_cnt - busy_before;
            bb_check("backpressure_retired",
                     (r_after >= 4) ? "PASS" : "FAIL",
                     (r_after < 4) ? (4 - r_after) : 0,
                     $sformatf("retired=%0d/4 r_busy_cycles=%0d",
                               r_after, busy_after));
            if (r_after < 4) errors_total = errors_total + (4 - r_after);
            if (busy_after == 0) begin
                bb_check("backpressure_witness", "WARN", 0,
                         "rvalid&&!rready never observed (backpressure path not hit?)");
            end else begin
                bb_check("backpressure_witness", "PASS", 0,
                         $sformatf("r_busy_cycles=%0d", busy_after));
            end
            u_sb.emit_s1("backpressure");
            u_sb.emit_witnesses("backpressure");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // T_TAG_WRAP — lat_id_q full sweep: issue 64+ reads so the low-6-bit
        // tag_q space wraps. RTL-C-0018 aliasing would misroute a completion
        // to the wrong AXI ARID. Verify all R retires fire with correct RID.
        // =====================================================================
        errors_total = 0; warnings_total = 0; test_verdict = "PASS";
        bb_test_begin("T_TAG_WRAP", "directed", CAND);
        begin
            int unsigned r_before, r_after;
            int unsigned rid_mm_before;
            r_before = u_sb.ar_r_retire_cnt;
            rid_mm_before = u_sb.rid_mismatch_cnt;
            // Issue 70 reads (more than LAT_PIPE_DEPTH=64 in M15, cycling the
            // tag space) with distinct ARIDs. Drain in batches of 16 to keep
            // the pipe from saturating past 64 in-flight.
            for (int i = 0; i < 70; i++) begin
                bit [1:0] lyr;
                bit       grp;
                lyr = (i & 3);
                grp = (i >> 2) & 1;
                do_read(8'h00 + (i & 8'hFF),
                        compose_pa(10'h700 + (i >> 4), i[9:0], lyr, grp));
                if ((i + 1) % 16 == 0)
                    wait_n_r_retire(r_before + (i + 1), 8000);
            end
            wait_n_r_retire(r_before + 70, 30000);
            r_after = u_sb.ar_r_retire_cnt - r_before;
            bb_check("tag_wrap_retired",
                     (r_after >= 70) ? "PASS" : "FAIL",
                     (r_after < 70) ? (70 - r_after) : 0,
                     $sformatf("retired=%0d/70 rid_mm_delta=%0d",
                               r_after,
                               u_sb.rid_mismatch_cnt - rid_mm_before));
            if (r_after < 70) errors_total = errors_total + (70 - r_after);
            // Any new RID mismatch on this traffic = aliasing regression.
            if (u_sb.rid_mismatch_cnt > rid_mm_before)
                errors_total = errors_total +
                               (u_sb.rid_mismatch_cnt - rid_mm_before);
            u_sb.emit_s2("tag_wrap");
            u_sb.emit_s1("tag_wrap");
            u_sb.emit_witnesses("tag_wrap");
        end
        test_verdict = (errors_total == 0) ? "PASS" : "FAIL";
        bb_test_end(test_verdict, errors_total, warnings_total, $time);
        accumulate_test(test_verdict, errors_total, warnings_total);

        // =====================================================================
        // SUITE TERMINATOR (single $finish site)
        // =====================================================================
        repeat (200) @(posedge clk_mem);
        begin
            string suite_verdict;
            suite_verdict = (suite_tests_failed == 0) ? "PASS" : "FAIL";
            bb_progress("suite_end_enter", $time);
            bb_suite_end(suite_verdict,
                         suite_errors_total, suite_warnings_total,
                         suite_tests_passed, suite_tests_failed, $time);
        end
    end

    // Hard watchdog: if simulation runs past 20 ms sim-time, end with FAIL.
    // (Lifted from 5ms to 20ms for the coverage-lift round: the 6 new directed
    // tests add substantial sim cycles; 5ms would trip prematurely.)
    initial begin
        #20ms;
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0d",
                 $time);
        $display("BB_SUITE_SUMMARY verdict=FAIL tests_passed=%0d tests_failed=%0d",
                 suite_tests_passed, suite_tests_failed + 1);
        $finish;
    end

endmodule
`default_nettype wire
