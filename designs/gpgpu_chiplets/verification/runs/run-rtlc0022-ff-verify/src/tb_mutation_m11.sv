// Mutation-catch for M11 mutations (MUT3=OLD_ENVELOPE, MUT4=EPOCH_MISPACK)
// Force crc_err_count_q to trigger FF, then check canonical layout fails.
`default_nettype none
`timescale 1ns/1ps
module tb_mutation_m11;
    task automatic bb_test_begin(input string t); $display("BB_TEST_BEGIN test_id=%s", t); endtask
    task automatic bb_check(input string n, input bit ok); $display("BB_CHECK name=%s status=%s count=%0d", n, ok?"PASS":"FAIL", ok); endtask
    task automatic bb_test_end(input string v, input int e); $display("BB_TEST_END verdict=%s errors=%0d", v, e); endtask

    logic clk_hipi, rst_hipi_n;
    initial clk_hipi = 1'b0;
    always #5 clk_hipi = ~clk_hipi;

    logic [767:0] paif_tx_data; logic paif_tx_valid, paif_tx_ready;
    logic [767:0] paif_rx_data; logic paif_rx_valid, paif_rx_ready;
    logic sideband_tx, sideband_rx;
    logic [125:0] m_axi_mem_aw; logic m_axi_mem_aw_valid, m_axi_mem_aw_ready;
    logic [1177:0] m_axi_mem_w; logic m_axi_mem_w_valid, m_axi_mem_w_ready;
    logic [34:0] m_axi_mem_b; logic m_axi_mem_b_valid, m_axi_mem_b_ready;
    logic [125:0] m_axi_mem_ar; logic m_axi_mem_ar_valid, m_axi_mem_ar_ready;
    logic [1059:0] m_axi_mem_r; logic m_axi_mem_r_valid, m_axi_mem_r_ready;
    logic [66:0] m_axil_ctrl_aw; logic m_axil_ctrl_aw_valid, m_axil_ctrl_aw_ready;
    logic [35:0] m_axil_ctrl_w; logic m_axil_ctrl_w_valid, m_axil_ctrl_w_ready;
    logic [1:0] m_axil_ctrl_b; logic m_axil_ctrl_b_valid, m_axil_ctrl_b_ready;
    logic [66:0] m_axil_ctrl_ar; logic m_axil_ctrl_ar_valid, m_axil_ctrl_ar_ready;
    logic [33:0] m_axil_ctrl_r; logic m_axil_ctrl_r_valid, m_axil_ctrl_r_ready;
    logic [3:0] link_state_o;
    logic [63:0] link_status_snapshot_o;
    logic fail_closed_paif_field_layout;
    logic [167:0] ff_payload; logic ff_valid, ff_ack;
    logic [15:0] event_epoch_hipi;
    initial event_epoch_hipi = 16'h5678;

`ifdef MUT3
    hipi_endpoint_mut3_OLD_ENVELOPE u_dut (
`elsif MUT4
    hipi_endpoint_mut4_EPOCH_MISPACK u_dut (
`else
    hipi_endpoint u_dut (
`endif
        .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
        .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid), .paif_tx_ready(paif_tx_ready),
        .paif_rx_data(paif_rx_data), .paif_rx_valid(paif_rx_valid), .paif_rx_ready(paif_rx_ready),
        .sideband_tx(sideband_tx), .sideband_rx(sideband_rx),
        .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid), .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
        .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid), .m_axi_mem_w_ready(m_axi_mem_w_ready),
        .m_axi_mem_b(m_axi_mem_b), .m_axi_mem_b_valid(m_axi_mem_b_valid), .m_axi_mem_b_ready(m_axi_mem_b_ready),
        .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid), .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
        .m_axi_mem_r(m_axi_mem_r), .m_axi_mem_r_valid(m_axi_mem_r_valid), .m_axi_mem_r_ready(m_axi_mem_r_ready),
        .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid), .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
        .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid), .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
        .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid), .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
        .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid), .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
        .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid), .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
        .link_state_o(link_state_o),
        .link_status_snapshot_o(link_status_snapshot_o),
        .fail_closed_paif_field_layout(fail_closed_paif_field_layout),
        .first_fault_evt_payload_o(ff_payload),
        .first_fault_evt_valid_o(ff_valid),
        .first_fault_evt_ack_i(ff_ack),
        .event_epoch_i(event_epoch_hipi)
    );

    int fail_count = 0;
    bit observed = 0;

    initial begin
        rst_hipi_n = 0;
        paif_tx_ready = 0; paif_rx_valid = 0; sideband_rx = 0;
        m_axi_mem_aw_ready = 0; m_axi_mem_w_ready = 0; m_axi_mem_b_valid = 0;
        m_axi_mem_ar_ready = 0; m_axi_mem_r_valid = 0;
        m_axil_ctrl_aw_ready = 0; m_axil_ctrl_w_ready = 0; m_axil_ctrl_b_valid = 0;
        m_axil_ctrl_ar_ready = 0; m_axil_ctrl_r_valid = 0;
        ff_ack = 0;
        repeat (5) @(posedge clk_hipi);
        rst_hipi_n = 1;
        repeat (5) @(posedge clk_hipi);

        bb_test_begin("T-RTLC0022-MUT-M11");
        force u_dut.crc_err_count_q = 16'hFFFF;
        repeat (10) @(posedge clk_hipi);

        if (ff_valid) begin
            observed = 1;
            // For MUT3 (old envelope): event_code at [23:16], event_epoch at [15:0]
            //   -> [119:112] != 0x11 AND [167:152] != event_epoch_hipi
            // For MUT4 (epoch mispack): event_epoch at [15:0] instead of [167:152]
            //   -> [167:152] == 0 (not event_epoch_hipi)
            if (ff_payload[119:112] != 8'h11) fail_count = fail_count + 1;
            if (ff_payload[167:152] != event_epoch_hipi) fail_count = fail_count + 1;
            if (ff_payload[111:104] != 8'hFB) fail_count = fail_count + 1;
            bb_check("MUT_caught_at_least_one_property_violation", fail_count > 0);
        end else begin
            bb_check("MUT_ff_observed", 0);
        end
        bb_test_end(fail_count > 0 && observed ? "PASS" : "FAIL", 0);
        $finish;
    end
    initial begin #50000; $display("BB_TEST_END verdict=FAIL errors=999 timeout"); $finish; end
endmodule
`default_nettype wire
