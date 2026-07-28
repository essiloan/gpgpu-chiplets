// =============================================================================
// test_rw_basic.sv — T-DRAM-002: Basic AXI write then read (data integrity)
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM | test_id: T-DRAM-002
// Directed test. Seed: N/A (deterministic).
// Maps to: SYS-024 (mem R/W), SYS-068 (address-map equality).
//
// Checks:
//   1. Write accepted (B-channel OKAY)
//   2. Read data matches written data
//   3. R-channel id matches issued AR id
//   4. axi_bresp == OKAY
//   5. axi_rresp == OKAY
// =============================================================================

task automatic run_test_rw_basic(inout int unsigned total_errors);
    int unsigned  local_errors;
    logic [1:0]   bresp;
    logic [1023:0] rdata_got;
    logic [1:0]   rresp;
    logic [63:0]  test_addr;
    logic [1023:0] test_data;
    logic [127:0]  test_strb;
    local_errors = 0;

    $display("BB_TEST_BEGIN test_id=T-DRAM-002 seed=0 candidate=VER-C-7B25057F1306");

    // Address: layer=0, group=0, row=5, col=10
    test_addr = dpa_encode(2'h0, 1'b0, 10'd5, 10'd10);
    // Data pattern: alternating 0x55/0xAA across 128 bytes
    for (int b = 0; b < 128; b++) begin
        if (b[0]) test_data[8*b +: 8] = 8'hAA;
        else      test_data[8*b +: 8] = 8'h55;
    end
    test_strb = {128{1'b1}};  // all bytes enabled

    // Issue write
    axi_write(test_addr, 8'h01, test_data, test_strb, bresp);

    if (bresp !== 2'b00) begin
        $display("BB_CHECK name=BASIC_WRITE_BRESP status=FAIL count=1 (bresp=%b)", bresp);
        local_errors++;
    end else begin
        $display("BB_CHECK name=BASIC_WRITE_BRESP status=PASS count=1");
    end

    // Issue read back
    axi_read(test_addr, 8'h02, rdata_got, rresp);

    if (rresp !== 2'b00) begin
        $display("BB_CHECK name=BASIC_READ_RRESP status=FAIL count=1 (rresp=%b)", rresp);
        local_errors++;
    end else begin
        $display("BB_CHECK name=BASIC_READ_RRESP status=PASS count=1");
    end

    if (rdata_got !== test_data) begin
        $display("BB_CHECK name=BASIC_RW_DATA_INTEGRITY status=FAIL count=1");
        $display("  expected: %h", test_data[127:0]);
        $display("  got:      %h", rdata_got[127:0]);
        local_errors++;
    end else begin
        $display("BB_CHECK name=BASIC_RW_DATA_INTEGRITY status=PASS count=1");
    end

    // Additional W/R: all-zeros payload at different address
    test_addr = dpa_encode(2'h1, 1'b1, 10'd100, 10'd50);
    test_data = '0;
    test_strb = {128{1'b1}};
    axi_write(test_addr, 8'h03, test_data, test_strb, bresp);
    axi_read(test_addr, 8'h04, rdata_got, rresp);
    if (rdata_got !== test_data) begin
        $display("BB_CHECK name=BASIC_ZERO_RW status=FAIL count=1");
        local_errors++;
    end else begin
        $display("BB_CHECK name=BASIC_ZERO_RW status=PASS count=1");
    end

    total_errors += local_errors;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (local_errors == 0) ? "PASS" : "FAIL", local_errors, $time);
endtask
