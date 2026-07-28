// =============================================================================
// test_reset_init.sv — T-DRAM-001: Reset and init sequence
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM | test_id: T-DRAM-001
// Directed test. Seed: N/A (deterministic).
// Timeout: 20000 cycles (covers init_ctr 4096 + margin).
//
// Checks:
//   1. init_done is asserted (reached via wait_init_done in test_main)
//   2. AXI channels not spuriously valid after init
//   3. M15 status is READY (0x02) — not FAILED (0xFF)
//   4. init_done stays asserted (monotonicity) over 8 cycles
// =============================================================================

task automatic run_test_reset_init(inout int unsigned total_errors);
    int unsigned local_errors;
    logic        init_was_asserted;
    local_errors = 0;

    $display("BB_TEST_BEGIN test_id=T-DRAM-001 seed=0 candidate=VER-C-7B25057F1306");

    // Check 1: init_done is currently asserted
    if (!init_done) begin
        $display("BB_CHECK name=INIT_DONE_ASSERTED status=FAIL count=1");
        local_errors++;
    end else begin
        $display("BB_CHECK name=INIT_DONE_ASSERTED status=PASS count=1");
    end

    // Check 2: M15 status is not FAILED (0xFF)
    if (tsv_status === 8'hFF) begin
        $display("BB_CHECK name=M15_NOT_FAILED status=FAIL count=1 (status=0x%h)", tsv_status);
        local_errors++;
    end else begin
        $display("BB_CHECK name=M15_NOT_FAILED status=PASS count=1 (status=0x%h)", tsv_status);
    end

    // Check 3: AXI channels quiet
    if (axi_bvalid || axi_rvalid) begin
        $display("BB_CHECK name=AXI_IDLE_AFTER_INIT status=FAIL count=1");
        local_errors++;
    end else begin
        $display("BB_CHECK name=AXI_IDLE_AFTER_INIT status=PASS count=1");
    end

    // Check 4: init_done stays asserted over 8 cycles (monotonicity)
    init_was_asserted = init_done;
    repeat(8) @(posedge clk_mem);
    if (init_was_asserted && !init_done) begin
        $display("BB_CHECK name=INIT_MONOTONIC status=FAIL count=1");
        local_errors++;
    end else begin
        $display("BB_CHECK name=INIT_MONOTONIC status=PASS count=1");
    end

    total_errors += local_errors;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (local_errors == 0) ? "PASS" : "FAIL", local_errors, $time);
endtask
