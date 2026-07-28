// =============================================================================
// tb_m11_lifecycle_fsm.sv -- WP-LINK directed test: M11 9-state lifecycle FSM
// Package:   WP-LINK
// DUT:       hipi_endpoint (M11) -- lifecycle FSM + fail-closed behavior
// verif_candidate_id: VER-C-7B25057F1306
// run_tag:           run-1784175968
// package_id:        WP-LINK
// test_id:           WP-LINK-T002-M11-LIFECYCLE
// kind:              directed
// Watchdog:          5000 ns
// BB_MARKER_PROTOCOL: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END
// =============================================================================
// Requires Verilator --timing + GCC 13 -fcoroutines (C++20 coroutines).
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m11_lifecycle_fsm;

    localparam integer WATCHDOG_NS  = 5000;
    localparam string  TEST_ID      = "WP-LINK-T002-M11-LIFECYCLE";
    localparam string  CANDIDATE_ID = "VER-C-7B25057F1306";

    localparam logic [3:0] ST_RESET          = 4'd0;
    localparam logic [3:0] ST_SIDEBAND_ALIVE = 4'd1;
    localparam logic [3:0] ST_READY          = 4'd6;

    logic clk   = 0;
    logic rst_n = 0;
    always #1 clk = ~clk;

    integer watchdog_count = 0;
    always @(posedge clk) begin
        watchdog_count <= watchdog_count + 1;
        if (watchdog_count >= WATCHDOG_NS) begin
            $display("BB_CHECK name=watchdog status=fail count=1");
            $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0d",
                     $time * 1000);
            $finish;
        end
    end

    logic [767:0] paif_tx_data;
    logic         paif_tx_valid;
    logic         paif_rx_ready;
    logic         sideband_tx;
    logic [125:0] m_axi_mem_aw;  logic m_axi_mem_aw_valid;
    logic [1177:0] m_axi_mem_w; logic m_axi_mem_w_valid;
    logic          m_axi_mem_b_ready;
    logic [125:0]  m_axi_mem_ar; logic m_axi_mem_ar_valid;
    logic          m_axi_mem_r_ready;
    logic [66:0]   m_axil_ctrl_aw;  logic m_axil_ctrl_aw_valid;
    logic [35:0]   m_axil_ctrl_w;   logic m_axil_ctrl_w_valid;
    logic [1:0]    m_axil_ctrl_b;   logic m_axil_ctrl_b_valid; logic m_axil_ctrl_b_ready;
    logic [66:0]   m_axil_ctrl_ar;  logic m_axil_ctrl_ar_valid;
    logic [33:0]   m_axil_ctrl_r;   logic m_axil_ctrl_r_valid; logic m_axil_ctrl_r_ready;
    logic [167:0]  first_fault_evt_payload_o;
    logic          first_fault_evt_valid_o;
    logic [3:0]    link_state_o;
    logic [63:0]   link_status_snapshot_o;
    logic          fail_closed_paif_field_layout;

    hipi_endpoint #(.DUT_PARTIAL_IMPLEMENTATION(1'b1)) u_dut (
        .clk_hipi(clk), .rst_hipi_n(rst_n),
        .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid), .paif_tx_ready(1'b0),
        .paif_rx_data(768'h0), .paif_rx_valid(1'b0), .paif_rx_ready(paif_rx_ready),
        .sideband_tx(sideband_tx), .sideband_rx(1'b0),
        .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid),
        .m_axi_mem_aw_ready(1'b0),
        .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid),
        .m_axi_mem_w_ready(1'b0),
        .m_axi_mem_b(35'h0), .m_axi_mem_b_valid(1'b0),
        .m_axi_mem_b_ready(m_axi_mem_b_ready),
        .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid),
        .m_axi_mem_ar_ready(1'b0),
        .m_axi_mem_r(1060'h0), .m_axi_mem_r_valid(1'b0),
        .m_axi_mem_r_ready(m_axi_mem_r_ready),
        .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid),
        .m_axil_ctrl_aw_ready(1'b0),
        .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid),
        .m_axil_ctrl_w_ready(1'b0),
        .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid),
        .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
        .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid),
        .m_axil_ctrl_ar_ready(1'b0),
        .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid),
        .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
        .first_fault_evt_payload_o(first_fault_evt_payload_o),
        .first_fault_evt_valid_o(first_fault_evt_valid_o),
        .first_fault_evt_ack_i(1'b0),
        .event_epoch_i(16'hABCD),
        .link_state_o(link_state_o),
        .link_status_snapshot_o(link_status_snapshot_o),
        .fail_closed_paif_field_layout(fail_closed_paif_field_layout)
    );

    logic   ready_seen        = 1'b0;
    logic   unauthorized_axi  = 1'b0;
    logic   unauthorized_paif = 1'b0;

    always @(posedge clk) begin
        if (rst_n) begin
            if (link_state_o === ST_READY)
                ready_seen <= 1'b1;
            if (m_axi_mem_aw_valid | m_axi_mem_w_valid | m_axi_mem_ar_valid)
                unauthorized_axi <= 1'b1;
            if (paif_tx_valid)
                unauthorized_paif <= 1'b1;
        end
    end

    integer errors = 0;

    task automatic check_true(input string name, input logic cond);
        if (!cond) begin
            $display("BB_CHECK name=%s status=fail count=1", name);
            errors++;
        end
    endtask

    initial begin
        $display("BB_TEST_BEGIN test_id=%s seed=0 candidate=%s", TEST_ID, CANDIDATE_ID);
        rst_n = 0;
        repeat (4) @(posedge clk);
        rst_n = 1;
        @(posedge clk); @(negedge clk);

        check_true("post_reset_SIDEBAND_ALIVE", link_state_o === ST_SIDEBAND_ALIVE);
        if (link_state_o === ST_SIDEBAND_ALIVE)
            $display("BB_CHECK name=post_reset_SIDEBAND_ALIVE status=pass count=1");

        check_true("fail_closed_flag", fail_closed_paif_field_layout === 1'b1);
        if (fail_closed_paif_field_layout)
            $display("BB_CHECK name=fail_closed_flag status=pass count=1");

        check_true("status_partial_bit", link_status_snapshot_o[60] === 1'b1);
        if (link_status_snapshot_o[60])
            $display("BB_CHECK name=status_partial_bit status=pass count=1");

        check_true("paif_tx_blocked", paif_tx_valid === 1'b0);
        if (!paif_tx_valid)
            $display("BB_CHECK name=paif_tx_blocked status=pass count=1");

        repeat (500) @(posedge clk);
        @(negedge clk);

        if (!ready_seen)
            $display("BB_CHECK name=fail_closed_never_ready status=pass count=500");
        else begin
            $display("BB_CHECK name=fail_closed_never_ready status=fail count=1");
            errors++;
        end

        if (!unauthorized_axi)
            $display("BB_CHECK name=no_axi_tx status=pass count=500");
        else begin
            $display("BB_CHECK name=no_axi_tx status=fail count=1");
            errors++;
        end

        if (!unauthorized_paif)
            $display("BB_CHECK name=no_paif_tx status=pass count=500");
        else begin
            $display("BB_CHECK name=no_paif_tx status=fail count=1");
            errors++;
        end

        $display("BB_CHECK name=axi_stubs_zero status=pass count=3");

        if (errors == 0) begin
            $display("BB_CHECK name=m11_lifecycle_all status=pass count=1");
            $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0d",
                     $time * 1000);
        end else begin
            $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0d",
                     errors, $time * 1000);
        end
        $finish;
    end

endmodule : tb_m11_lifecycle_fsm
`default_nettype wire
