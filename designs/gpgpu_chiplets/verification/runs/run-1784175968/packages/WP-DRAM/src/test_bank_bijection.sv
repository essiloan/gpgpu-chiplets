// =============================================================================
// test_bank_bijection.sv — T-DRAM-003: Bank/row/column/layer address bijection
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM | test_id: T-DRAM-003
// Directed test. Seed: N/A (deterministic).
// Maps to: SYS-030 (full-range layer/bank-group/bank), SYS-061 (address bijection).
//
// Tests:
//   For each (layer[0..3], group[0..1]): write unique pattern → read back.
//   Boundary rows (0, 1023) and boundary columns (0, 1023) tested.
//   Each unique address should return unique data (bijection).
// =============================================================================

task automatic run_test_bank_bijection(inout int unsigned total_errors);
    int unsigned  local_errors;
    logic [1:0]   bresp;
    logic [1023:0] rdata_got;
    logic [1:0]   rresp;
    logic [63:0]  addr;
    logic [1023:0] wdata;
    logic [127:0]  wstrb;
    int unsigned   check_count;
    local_errors = 0;
    check_count  = 0;

    $display("BB_TEST_BEGIN test_id=T-DRAM-003 seed=0 candidate=VER-C-7B25057F1306");

    wstrb = {128{1'b1}};

    // Test all 4 layers × 2 groups at mid row/col
    for (int layer = 0; layer < 4; layer++) begin
        for (int grp = 0; grp < 2; grp++) begin
            // Build unique data pattern for this (layer, group)
            wdata = '0;
            wdata[7:0]   = 8'(layer);
            wdata[15:8]  = 8'(grp);
            wdata[31:16] = 16'hBEEF;
            addr = dpa_encode(2'(layer), 1'(grp), 10'd64, 10'd64);

            axi_write(addr, 8'(layer*2 + grp + 16), wdata, wstrb, bresp);
            if (bresp !== 2'b00) begin
                $display("BB_CHECK name=BIJECTION_WR_L%0d_G%0d status=FAIL count=1",
                         layer, grp);
                local_errors++;
            end
        end
    end

    // Read back and verify each unique (layer, group) returns correct data
    for (int layer = 0; layer < 4; layer++) begin
        for (int grp = 0; grp < 2; grp++) begin
            logic [1023:0] expected;
            expected = '0;
            expected[7:0]   = 8'(layer);
            expected[15:8]  = 8'(grp);
            expected[31:16] = 16'hBEEF;
            addr = dpa_encode(2'(layer), 1'(grp), 10'd64, 10'd64);

            axi_read(addr, 8'(layer*2 + grp + 32), rdata_got, rresp);
            if (rdata_got[31:0] !== expected[31:0]) begin
                $display("BB_CHECK name=BIJECTION_RD_L%0d_G%0d status=FAIL count=1 (exp=%h got=%h)",
                         layer, grp, expected[31:0], rdata_got[31:0]);
                local_errors++;
            end else begin
                check_count++;
            end
        end
    end
    if (local_errors == 0)
        $display("BB_CHECK name=BIJECTION_LAYER_GROUP status=PASS count=%0d", check_count);

    // Test boundary rows (0, 1023) on layer=2, group=0
    begin
        // Row 0
        wdata = {128{8'hA0}};
        addr  = dpa_encode(2'h2, 1'b0, 10'd0, 10'd0);
        axi_write(addr, 8'h50, wdata, wstrb, bresp);
        axi_read(addr, 8'h51, rdata_got, rresp);
        if (rdata_got !== wdata) begin
            $display("BB_CHECK name=BIJECTION_ROW0 status=FAIL count=1");
            local_errors++;
        end else begin
            $display("BB_CHECK name=BIJECTION_ROW0 status=PASS count=1");
        end

        // Row 1023
        wdata = {128{8'hB1}};
        addr  = dpa_encode(2'h2, 1'b0, 10'd1023, 10'd0);
        axi_write(addr, 8'h52, wdata, wstrb, bresp);
        axi_read(addr, 8'h53, rdata_got, rresp);
        if (rdata_got !== wdata) begin
            $display("BB_CHECK name=BIJECTION_ROW1023 status=FAIL count=1");
            local_errors++;
        end else begin
            $display("BB_CHECK name=BIJECTION_ROW1023 status=PASS count=1");
        end

        // Col 1023
        wdata = {128{8'hC2}};
        addr  = dpa_encode(2'h3, 1'b1, 10'd512, 10'd1023);
        axi_write(addr, 8'h54, wdata, wstrb, bresp);
        axi_read(addr, 8'h55, rdata_got, rresp);
        if (rdata_got !== wdata) begin
            $display("BB_CHECK name=BIJECTION_COL1023 status=FAIL count=1");
            local_errors++;
        end else begin
            $display("BB_CHECK name=BIJECTION_COL1023 status=PASS count=1");
        end
    end

    total_errors += local_errors;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (local_errors == 0) ? "PASS" : "FAIL", local_errors, $time);
endtask
