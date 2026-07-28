// Mutation-catch oracle: instantiate a MUTATED DUT (selected via +MUTATION=<n>)
// and verify that the canonical-payload checks FAIL (the mutation is detected).
`default_nettype none
`timescale 1ns/1ps

module tb_mutation_catch;

    task automatic bb_test_begin(input string t); $display("BB_TEST_BEGIN test_id=%s", t); endtask
    task automatic bb_check(input string n, input bit ok); $display("BB_CHECK name=%s status=%s count=%0d", n, ok ? "PASS":"FAIL", ok); endtask
    task automatic bb_test_end(input string v, input int e); $display("BB_TEST_END verdict=%s errors=%0d", v, e); endtask

    logic clk_hipi, rst_hipi_n;
    initial clk_hipi = 1'b0;
    always #5 clk_hipi = ~clk_hipi;

    // M12 mutation DUT signals
    logic [125:0]  s_axi_aw;   logic s_axi_aw_valid, s_axi_aw_ready;
    logic [1177:0] s_axi_w;    logic s_axi_w_valid, s_axi_w_ready;
    logic [34:0]   s_axi_b;    logic s_axi_b_valid, s_axi_b_ready;
    logic [125:0]  s_axi_ar;   logic s_axi_ar_valid, s_axi_ar_ready;
    logic [1059:0] s_axi_r;    logic s_axi_r_valid, s_axi_r_ready;
    logic [125:0]  m_axi_aw;   logic m_axi_aw_valid, m_axi_aw_ready;
    logic [1177:0] m_axi_w;    logic m_axi_w_valid, m_axi_w_ready;
    logic [34:0]   m_axi_b;    logic m_axi_b_valid, m_axi_b_ready;
    logic [125:0]  m_axi_ar;   logic m_axi_ar_valid, m_axi_ar_ready;
    logic [1059:0] m_axi_r;    logic m_axi_r_valid, m_axi_r_ready;
    logic [167:0]  ff_payload; logic ff_valid, ff_ack;
    logic          drain_request_i;
    logic [15:0]   event_epoch_hipi;
    initial event_epoch_hipi = 16'hABCD;

    assign m_axi_aw_ready = 1'b0;
    assign m_axi_w_ready  = 1'b0;
    assign m_axi_ar_ready = 1'b0;
    assign m_axi_b_valid  = 1'b0;
    assign m_axi_r_valid  = 1'b0;

`ifdef MUT1
    hipi_mem_cdc_bridge_mut1_BAD_SLICE u_dut (
`elsif MUT2
    hipi_mem_cdc_bridge_mut2_BAD_CODE u_dut (
`elsif MUT6
    hipi_mem_cdc_bridge_mut6_LAUNCH_SEQ_POLLUTE u_dut (
`else
    hipi_mem_cdc_bridge u_dut (
`endif
        .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
        .clk_mem(clk_hipi),  .rst_mem_n(rst_hipi_n),
        .s_axi_aw(s_axi_aw), .s_axi_aw_valid(s_axi_aw_valid), .s_axi_aw_ready(s_axi_aw_ready),
        .s_axi_w(s_axi_w),   .s_axi_w_valid(s_axi_w_valid),   .s_axi_w_ready(s_axi_w_ready),
        .s_axi_b(s_axi_b),   .s_axi_b_valid(s_axi_b_valid),   .s_axi_b_ready(s_axi_b_ready),
        .s_axi_ar(s_axi_ar), .s_axi_ar_valid(s_axi_ar_valid), .s_axi_ar_ready(s_axi_ar_ready),
        .s_axi_r(s_axi_r),   .s_axi_r_valid(s_axi_r_valid),   .s_axi_r_ready(s_axi_r_ready),
        .m_axi_aw(m_axi_aw), .m_axi_aw_valid(m_axi_aw_valid), .m_axi_aw_ready(m_axi_aw_ready),
        .m_axi_w(m_axi_w),   .m_axi_w_valid(m_axi_w_valid),   .m_axi_w_ready(m_axi_w_ready),
        .m_axi_b(m_axi_b),   .m_axi_b_valid(m_axi_b_valid),   .m_axi_b_ready(m_axi_b_ready),
        .m_axi_ar(m_axi_ar), .m_axi_ar_valid(m_axi_ar_valid), .m_axi_ar_ready(m_axi_ar_ready),
        .m_axi_r(m_axi_r),   .m_axi_r_valid(m_axi_r_valid),   .m_axi_r_ready(m_axi_r_ready),
        .first_fault_evt_payload_o(ff_payload),
        .first_fault_evt_valid_o(ff_valid),
        .first_fault_evt_ack_i(ff_ack),
        .event_epoch_i(event_epoch_hipi),
        .drain_request_i(drain_request_i)
    );

    int errors = 0;
    int cycle = 0;
    int fail_count = 0;
    bit observed = 0;

    initial begin
        rst_hipi_n = 0; drain_request_i = 0;
        s_axi_aw_valid = 0; s_axi_w_valid = 0; s_axi_b_ready = 1;
        s_axi_ar_valid = 0; s_axi_r_ready = 1; ff_ack = 0;
        repeat (5) @(posedge clk_hipi);
        rst_hipi_n = 1;
        repeat (3) @(posedge clk_hipi);

        bb_test_begin("T-RTLC0022-MUT-catch");

        // Flood to trigger ff
        s_axi_aw_valid = 1; s_axi_w_valid = 1;
        repeat (256) @(posedge clk_hipi);
        s_axi_aw_valid = 0; s_axi_w_valid = 0;

        cycle = 0;
        while (cycle < 400 && !ff_valid) begin
            @(posedge clk_hipi); cycle = cycle + 1;
        end

        if (ff_valid) begin
            observed = 1;
            // Each of these checks SHOULD FAIL on a mutation (the mutation is caught)
            // For MUT1 (bad slice): fault_code[119:112] != 0x35 (it's at [151:144])
            // For MUT2 (bad code): fault_code[119:112] = 0x05 != 0x35
            // For MUT6 (launch_seq pollute): launch_sequence != 0
            if (ff_payload[119:112] != 8'h35) begin fail_count = fail_count + 1; end
            if (ff_payload[151:120] != 32'h0) begin fail_count = fail_count + 1; end
            if (ff_payload[111:104] != 8'hF5) begin fail_count = fail_count + 1; end
            if (ff_payload[167:152] != event_epoch_hipi) begin fail_count = fail_count + 1; end
            // ORACLE: AT LEAST ONE of the canonical-property checks should FAIL on a mutation
            bb_check("MUT_caught_at_least_one_property_violation", fail_count > 0);
        end else begin
            bb_check("MUT_ff_observed", 0);
            errors = errors + 1;
        end

        bb_test_end(fail_count > 0 && observed ? "PASS" : "FAIL", errors);
        $finish;
    end

    initial begin #100000; $display("BB_TEST_END verdict=FAIL errors=999 timeout"); $finish; end

endmodule
`default_nettype wire
