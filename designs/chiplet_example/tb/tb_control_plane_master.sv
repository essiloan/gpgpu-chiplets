// SPDX-License-Identifier: Apache-2.0
//
// FTP-001..005, FTP-051, FTP-054 — control_plane_master.
// Boot FSM S0->S8 walk, CSR visibility, cycle counter, irq pass-through.

`timescale 1ns/1ps

module tb_control_plane_master;
    logic host_clk, core_clk, csr_clk, hipi_sb_clk, mem_clk, por_n;
    logic core_pll_locked, hipi_pll_locked;
    logic sideband_remote_presence, training_done;
    logic [2:0] link_state_from_endpoint;
    logic mem_init_done;

    logic host_csr_req_valid, host_csr_req_wr;
    logic [31:0] host_csr_req_addr, host_csr_req_wdata;
    wire  host_csr_req_ready;
    wire  [31:0] host_csr_req_rdata;

    wire hipi_csr_req_valid, hipi_csr_req_wr;
    wire [15:0] hipi_csr_req_addr;
    wire [31:0] hipi_csr_req_wdata;
    logic hipi_csr_req_ready = 1;
    logic [31:0] hipi_csr_req_rdata = 0;

    wire bridge_csr_req_valid, bridge_csr_req_wr;
    wire [19:0] bridge_csr_req_addr;
    wire [31:0] bridge_csr_req_wdata;
    logic bridge_csr_req_ready = 1;
    logic [31:0] bridge_csr_req_rdata = 0;

    wire proxy_csr_req_valid, proxy_csr_req_wr;
    wire [19:0] proxy_csr_req_addr;
    wire [31:0] proxy_csr_req_wdata;
    logic proxy_csr_req_ready = 1;
    logic [31:0] proxy_csr_req_rdata = 0;

    wire dbg_csr_req_valid, dbg_csr_req_wr;
    wire [15:0] dbg_csr_req_addr;
    wire [31:0] dbg_csr_req_wdata;
    logic dbg_csr_req_ready = 1;
    logic [31:0] dbg_csr_req_rdata = 0;

    wire core_rst_n, hipi_rst_n, hipi_sb_rst_n, mem_rst_n, csr_rst_n, bridge_rst_n, gpu_reset_n;
    wire cgpu_clk_en, bridge_clk_en, hipi_clk_en, mem_clk_en;
    wire [19:0] io_cycle_cnt;
    wire        io_icache_invalidate;
    wire [3:0]  boot_fsm_state;

    logic i_link_fatal, i_link_degraded, i_bridge_error, i_mem_ecc, i_security_fault;
    wire  irq_link_fatal, irq_link_degraded, irq_bridge_error, irq_mem_ecc, irq_security_fault;

    control_plane_master #(.CYCLE_CNT_WIDTH(20)) dut (
        .host_clk(host_clk), .core_clk(core_clk), .csr_clk(csr_clk),
        .hipi_sb_clk(hipi_sb_clk), .mem_clk(mem_clk), .por_n(por_n),
        .core_pll_locked(core_pll_locked), .hipi_pll_locked(hipi_pll_locked),
        .sideband_remote_presence(sideband_remote_presence),
        .training_done(training_done),
        .link_state_from_endpoint(link_state_from_endpoint),
        .mem_init_done(mem_init_done),
        .host_csr_req_valid(host_csr_req_valid), .host_csr_req_wr(host_csr_req_wr),
        .host_csr_req_addr(host_csr_req_addr), .host_csr_req_wdata(host_csr_req_wdata),
        .host_csr_req_ready(host_csr_req_ready), .host_csr_req_rdata(host_csr_req_rdata),
        .hipi_csr_req_valid(hipi_csr_req_valid), .hipi_csr_req_wr(hipi_csr_req_wr),
        .hipi_csr_req_addr(hipi_csr_req_addr), .hipi_csr_req_wdata(hipi_csr_req_wdata),
        .hipi_csr_req_ready(hipi_csr_req_ready), .hipi_csr_req_rdata(hipi_csr_req_rdata),
        .bridge_csr_req_valid(bridge_csr_req_valid), .bridge_csr_req_wr(bridge_csr_req_wr),
        .bridge_csr_req_addr(bridge_csr_req_addr), .bridge_csr_req_wdata(bridge_csr_req_wdata),
        .bridge_csr_req_ready(bridge_csr_req_ready), .bridge_csr_req_rdata(bridge_csr_req_rdata),
        .proxy_csr_req_valid(proxy_csr_req_valid), .proxy_csr_req_wr(proxy_csr_req_wr),
        .proxy_csr_req_addr(proxy_csr_req_addr), .proxy_csr_req_wdata(proxy_csr_req_wdata),
        .proxy_csr_req_ready(proxy_csr_req_ready), .proxy_csr_req_rdata(proxy_csr_req_rdata),
        .dbg_csr_req_valid(dbg_csr_req_valid), .dbg_csr_req_wr(dbg_csr_req_wr),
        .dbg_csr_req_addr(dbg_csr_req_addr), .dbg_csr_req_wdata(dbg_csr_req_wdata),
        .dbg_csr_req_ready(dbg_csr_req_ready), .dbg_csr_req_rdata(dbg_csr_req_rdata),
        .core_rst_n(core_rst_n), .hipi_rst_n(hipi_rst_n), .hipi_sb_rst_n(hipi_sb_rst_n),
        .mem_rst_n(mem_rst_n), .csr_rst_n(csr_rst_n), .bridge_rst_n(bridge_rst_n),
        .gpu_reset_n(gpu_reset_n),
        .cgpu_clk_en(cgpu_clk_en), .bridge_clk_en(bridge_clk_en),
        .hipi_clk_en(hipi_clk_en), .mem_clk_en(mem_clk_en),
        .io_cycle_cnt(io_cycle_cnt), .io_icache_invalidate(io_icache_invalidate),
        .boot_fsm_state(boot_fsm_state),
        .i_link_fatal(i_link_fatal), .i_link_degraded(i_link_degraded),
        .i_bridge_error(i_bridge_error), .i_mem_ecc(i_mem_ecc),
        .i_security_fault(i_security_fault),
        .irq_link_fatal(irq_link_fatal), .irq_link_degraded(irq_link_degraded),
        .irq_bridge_error(irq_bridge_error), .irq_mem_ecc(irq_mem_ecc),
        .irq_security_fault(irq_security_fault)
    );

    initial host_clk = 0;
    initial core_clk = 0;
    initial csr_clk  = 0;
    initial hipi_sb_clk = 0;
    initial mem_clk = 0;
    always #5  host_clk = ~host_clk;
    always #5  core_clk = ~core_clk; // same rate for sim
    always #50 hipi_sb_clk = ~hipi_sb_clk;
    always #5  mem_clk = ~mem_clk;
    always #5  csr_clk = ~csr_clk;

    int errors = 0, cases = 0;
    logic [19:0] cyc0;

    task automatic csr_rd(input logic [31:0] a, output logic [31:0] d);
        @(negedge csr_clk);
        host_csr_req_valid = 1; host_csr_req_wr = 0;
        host_csr_req_addr = a; host_csr_req_wdata = 0;
        #1;
        d = host_csr_req_rdata;
        @(negedge csr_clk);
        host_csr_req_valid = 0;
    endtask

    task automatic csr_wr(input logic [31:0] a, input logic [31:0] d);
        @(negedge csr_clk);
        host_csr_req_valid = 1; host_csr_req_wr = 1;
        host_csr_req_addr = a; host_csr_req_wdata = d;
        @(negedge csr_clk);
        host_csr_req_valid = 0; host_csr_req_wr = 0;
    endtask

    logic [31:0] rdata;
    initial begin
        por_n = 0; core_pll_locked = 0; hipi_pll_locked = 0;
        sideband_remote_presence = 0; training_done = 0;
        link_state_from_endpoint = 3'b000; mem_init_done = 0;
        host_csr_req_valid = 0; host_csr_req_wr = 0; host_csr_req_addr = 0; host_csr_req_wdata = 0;
        i_link_fatal = 0; i_link_degraded = 0; i_bridge_error = 0;
        i_mem_ecc = 0; i_security_fault = 0;
        repeat(3) @(posedge host_clk);

        // FTP-001/051: S0 after reset
        cases = cases + 1;
        if (boot_fsm_state !== 4'd0) begin errors = errors + 1; $display("FAIL S0 got=%0d", boot_fsm_state); end
        else $display("PASS S0");

        // Walk: por_n=1 -> S1
        por_n = 1;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd1) begin errors = errors + 1; $display("FAIL S1 got=%0d", boot_fsm_state); end
        else $display("PASS S1");

        // PLLs locked -> S2
        core_pll_locked = 1; hipi_pll_locked = 1;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd2) begin errors = errors + 1; $display("FAIL S2 got=%0d", boot_fsm_state); end
        else $display("PASS S2");

        // sideband_remote_presence -> S3
        sideband_remote_presence = 1;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd3) begin errors = errors + 1; $display("FAIL S3 got=%0d", boot_fsm_state); end
        else $display("PASS S3");

        // training_done -> S4
        training_done = 1;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd4) begin errors = errors + 1; $display("FAIL S4 got=%0d", boot_fsm_state); end
        else $display("PASS S4");

        // link READY -> S5
        link_state_from_endpoint = 3'b010;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd5) begin errors = errors + 1; $display("FAIL S5 got=%0d", boot_fsm_state); end
        else $display("PASS S5");

        // mem_init_done -> S6
        mem_init_done = 1;
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd6) begin errors = errors + 1; $display("FAIL S6 got=%0d", boot_fsm_state); end
        else $display("PASS S6");

        // bridge_cfg CSR write -> bridge_cfg_done_q -> S7
        // Host addr FF80_xxxx -> bridge CSR
        csr_wr(32'hFF80_0000, 32'h0000_0001);
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd7) begin errors = errors + 1; $display("FAIL S7 got=%0d", boot_fsm_state); end
        else $display("PASS S7");

        // S7 -> S8
        @(posedge host_clk); @(posedge host_clk);
        cases = cases + 1;
        if (boot_fsm_state !== 4'd8) begin errors = errors + 1; $display("FAIL S8 got=%0d", boot_fsm_state); end
        else $display("PASS S8");

        // FTP-002: data plane gating. tl_a_ready lives in the bridge; here we
        // check core_rst_n deasserted at S7/S8.
        cases = cases + 1;
        if (!core_rst_n) begin errors = errors + 1; $display("FAIL core_rst_n=0 in S8"); end
        else $display("PASS core_rst_n=1 in S8");

        // FTP-004: io_cycle_cnt increments
        cyc0 = io_cycle_cnt;
        repeat(5) @(posedge core_clk);
        cases = cases + 1;
        if (io_cycle_cnt <= cyc0) begin errors = errors + 1; $display("FAIL cyc_cnt not incrementing"); end
        else $display("PASS cyc_cnt %0d -> %0d", cyc0, io_cycle_cnt);

        // FTP-051: CSR visibility of boot_fsm_state
        csr_rd(32'hFF00_0000, rdata);
        cases = cases + 1;
        if (rdata[3:0] !== 4'd8) begin errors = errors + 1; $display("FAIL CSR boot_fsm_state=%0d", rdata[3:0]); end
        else $display("PASS CSR boot_fsm_state=8");

        // FTP-054: irq pass-through
        i_link_fatal = 1; @(posedge host_clk);
        cases = cases + 1;
        if (!irq_link_fatal) begin errors = errors + 1; $display("FAIL irq_link_fatal pass"); end
        else $display("PASS irq_link_fatal pass");
        i_link_fatal = 0;
        i_security_fault = 1; @(posedge host_clk);
        cases = cases + 1;
        if (!irq_security_fault) begin errors = errors + 1; $display("FAIL irq_security_fault pass"); end
        else $display("PASS irq_security_fault pass");
        i_security_fault = 0;

        if (errors == 0) $display("TB_CONTROL_PLANE_MASTER: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_CONTROL_PLANE_MASTER: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
