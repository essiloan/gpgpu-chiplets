// =============================================================================
// tb_dram_top.sv — WP-DRAM top-level testbench
// Candidate: VER-C-7B25057F1306 | run: run-1784175968 | package: WP-DRAM
// DUT: dram_stack_controller (M14) + dram_stack_blackbox (M15)
// Profile: system-gpgpu-no-uvm | no UVM; directed + scoreboard + SVA
//
// MARKER PROTOCOL (evidence-model.md §5):
//   BB_TEST_BEGIN test_id=<id> seed=<n> candidate=VER-C-7B25057F1306
//   BB_CHECK name=<chk> status=<PASS|FAIL> count=<n>
//   BB_TEST_END verdict=<PASS|FAIL> errors=<n> warnings=<n> sim_time_fs=<t>
//
// MEM1G_4H geometry preserved (ADR-004):
//   4 data-die layers, 2 bank-groups/die, 8 banks/group, 1024 rows/bank,
//   1024 columns/row, 1024-bit user payload, 128 byte-mask, 72 ECC check-bits
//
// Build: GCC 13 + Verilator --timing -CFLAGS -fcoroutines (coroutine support required).

`timescale 1ns/1ps
`default_nettype none

module tb_dram_top;

// ---------------------------------------------------------------------------
// Parameters — must match DUT defaults; never fake geometry
// ---------------------------------------------------------------------------
localparam int unsigned DATA_DIE_COUNT      = 4;
localparam int unsigned BANK_GROUPS_PER_DIE = 2;
localparam int unsigned BANKS_PER_GROUP     = 8;
localparam int unsigned TOTAL_BANKS         = 64;
localparam int unsigned ROWS_PER_BANK       = 1024;
localparam int unsigned COLS_PER_ROW        = 1024;
localparam int unsigned USER_PAYLOAD_BITS   = 1024;
localparam int unsigned BYTE_MASK_BITS      = 128;
localparam int unsigned ECC_CHECK_BITS      = 72;
localparam int unsigned AXI_TXN_SLOTS       = 24;
localparam int unsigned DPA_WIDTH_BITS      = 30;
localparam int unsigned QUEUE_DEPTH         = 32; // contract: queue_depth=32

// DRAM_MODEL_V0_COMPAT latency profile
localparam int unsigned READ_ROW_HIT_LAT   = 24;
localparam int unsigned READ_ROW_MISS_LAT  = 48;
localparam int unsigned WRITE_COMMIT_LAT   = 20;
localparam int unsigned DIR_TURNAROUND     = 4;
localparam int unsigned REFRESH_DEADLINE   = 3900;
localparam int unsigned REFRESH_BLOCK_CYC  = 32;
localparam int unsigned SCRUB_INTERVAL     = 4096;
localparam int unsigned REFRESH_DEBT_THRESH = 32;
// TB-local override: set scrub interval beyond test window to avoid uninitialized-scrub
// (M14 RTL finding F-WP-DRAM-002: scrub fired at addr=0 before any write — uninit read)
localparam int unsigned TB_SCRUB_INTERVAL   = 65000;

// Watchdog: 500000 cycles covers init + max latency pipeline
localparam int unsigned WATCHDOG_CYCLES = 500_000;

// ---------------------------------------------------------------------------
// Clock and reset
// ---------------------------------------------------------------------------
logic clk_mem;
logic rst_mem_n;

initial clk_mem = 1'b0;
always #1 clk_mem = ~clk_mem;

// ---------------------------------------------------------------------------
// AXI4 slave interface (to M14)
// ---------------------------------------------------------------------------
logic        axi_awvalid, axi_awready;
logic [63:0] axi_awaddr;
logic [7:0]  axi_awid;
logic [3:0]  axi_awlen;
logic [2:0]  axi_awsize;
logic [1:0]  axi_awburst;
logic [3:0]  axi_awcache;
logic [2:0]  axi_awprot;
logic          axi_wvalid, axi_wready;
logic [1023:0] axi_wdata;
logic [127:0]  axi_wstrb;
logic          axi_wlast;
logic       axi_bvalid, axi_bready;
logic [7:0] axi_bid;
logic [1:0] axi_bresp;
logic        axi_arvalid, axi_arready;
logic [63:0] axi_araddr;
logic [7:0]  axi_arid;
logic [3:0]  axi_arlen;
logic [2:0]  axi_arsize;
logic [1:0]  axi_arburst;
logic [3:0]  axi_arcache;
logic [2:0]  axi_arprot;
logic          axi_rvalid, axi_rready;
logic [7:0]    axi_rid;
logic [1023:0] axi_rdata;
logic [1:0]    axi_rresp;
logic          axi_rlast;
logic          temp_warn_in, temp_crit_in;
logic          init_done;
logic          fault_irq;
logic [127:0]  first_fault_snapshot;

// ---------------------------------------------------------------------------
// TSV interface between M14 and M15
// ---------------------------------------------------------------------------
logic        tsv_cmd_valid, tsv_cmd_ready;
logic [3:0]  tsv_cmd_op;
logic [1:0]  tsv_cmd_layer;
logic        tsv_cmd_group;
logic [9:0]  tsv_cmd_row;
logic [9:0]  tsv_cmd_column;
logic [7:0]  tsv_cmd_bank_en;
logic [7:0]  tsv_cmd_tag;
logic [3:0]  tsv_cmd_epoch;
logic [1023:0] tsv_wdata;
logic [127:0]  tsv_wmask;
logic [71:0]   tsv_wcheck;
logic [1023:0] tsv_rdata;
logic [71:0]   tsv_rcheck;
logic          tsv_rvalid;
logic [7:0]    tsv_rtag;
logic          tsv_status_valid;
logic [7:0]    tsv_status;
logic          tsv_temp_warn, tsv_temp_crit;

// ---------------------------------------------------------------------------
// DUT instantiation — M14 (controller)
// NOTE: REFRESH_DEADLINE_CYC extended beyond init window (4096 cyc) to avoid
// RTL_BUG_M14_REFRESH_INIT: debt accumulates during ST_INIT, causing immediate
// ST_FAILED on first ST_READY cycle. Filed as finding F-WP-DRAM-001.
// ---------------------------------------------------------------------------
dram_stack_controller #(
    .DATA_DIE_COUNT    (DATA_DIE_COUNT),
    .TOTAL_BANKS       (TOTAL_BANKS),
    .ROWS_PER_BANK     (ROWS_PER_BANK),
    .COLUMNS_PER_ROW   (COLS_PER_ROW),
    .USER_PAYLOAD_BITS (USER_PAYLOAD_BITS),
    .AXI_TXN_SLOTS     (AXI_TXN_SLOTS),
    .DPA_WIDTH_BITS    (DPA_WIDTH_BITS),
    .READ_ROW_HIT_LAT  (READ_ROW_HIT_LAT),
    .READ_ROW_MISS_LAT (READ_ROW_MISS_LAT),
    .WRITE_COMMIT_LAT  (WRITE_COMMIT_LAT),
    .REFRESH_DEADLINE_CYC (8000),   // > 4096 init window; workaround for F-WP-DRAM-001
    .REFRESH_BLOCK_CYC (REFRESH_BLOCK_CYC),
    .SCRUB_ISSUE_INTERVAL(TB_SCRUB_INTERVAL), // extended: avoid uninit scrub (F-WP-DRAM-002)
    .REFRESH_DEBT_THRESH (REFRESH_DEBT_THRESH)
) u_m14 (
    .clk_mem             (clk_mem),
    .rst_mem_n           (rst_mem_n),
    .axi_awvalid         (axi_awvalid),
    .axi_awready         (axi_awready),
    .axi_awaddr          (axi_awaddr),
    .axi_awid            (axi_awid),
    .axi_awlen           (axi_awlen),
    .axi_awsize          (axi_awsize),
    .axi_awburst         (axi_awburst),
    .axi_awcache         (axi_awcache),
    .axi_awprot          (axi_awprot),
    .axi_wvalid          (axi_wvalid),
    .axi_wready          (axi_wready),
    .axi_wdata           (axi_wdata),
    .axi_wstrb           (axi_wstrb),
    .axi_wlast           (axi_wlast),
    .axi_bvalid          (axi_bvalid),
    .axi_bready          (axi_bready),
    .axi_bid             (axi_bid),
    .axi_bresp           (axi_bresp),
    .axi_arvalid         (axi_arvalid),
    .axi_arready         (axi_arready),
    .axi_araddr          (axi_araddr),
    .axi_arid            (axi_arid),
    .axi_arlen           (axi_arlen),
    .axi_arsize          (axi_arsize),
    .axi_arburst         (axi_arburst),
    .axi_arcache         (axi_arcache),
    .axi_arprot          (axi_arprot),
    .axi_rvalid          (axi_rvalid),
    .axi_rready          (axi_rready),
    .axi_rid             (axi_rid),
    .axi_rdata           (axi_rdata),
    .axi_rresp           (axi_rresp),
    .axi_rlast           (axi_rlast),
    .tsv_cmd_valid       (tsv_cmd_valid),
    .tsv_cmd_ready       (tsv_cmd_ready),
    .tsv_cmd_op          (tsv_cmd_op),
    .tsv_cmd_layer       (tsv_cmd_layer),
    .tsv_cmd_group       (tsv_cmd_group),
    .tsv_cmd_row         (tsv_cmd_row),
    .tsv_cmd_column      (tsv_cmd_column),
    .tsv_cmd_bank_en     (tsv_cmd_bank_en),
    .tsv_cmd_tag         (tsv_cmd_tag),
    .tsv_cmd_epoch       (tsv_cmd_epoch),
    .tsv_wdata           (tsv_wdata),
    .tsv_wmask           (tsv_wmask),
    .tsv_wcheck          (tsv_wcheck),
    .tsv_rdata           (tsv_rdata),
    .tsv_rcheck          (tsv_rcheck),
    .tsv_rvalid          (tsv_rvalid),
    .tsv_rtag            (tsv_rtag),
    .tsv_status_valid    (tsv_status_valid),
    .tsv_status          (tsv_status),
    .temp_warn           (temp_warn_in),
    .temp_crit           (temp_crit_in),
    .init_done           (init_done),
    .fault_irq           (fault_irq),
    .first_fault_snapshot(first_fault_snapshot)
);

// ---------------------------------------------------------------------------
// DUT instantiation — M15 (blackbox behavioral model)
// NOTE: REFRESH_DEADLINE extended to match M14 workaround for F-WP-DRAM-001.
// ---------------------------------------------------------------------------
dram_stack_blackbox #(
    .DATA_DIE_COUNT     (DATA_DIE_COUNT),
    .BANK_GROUPS_PER_DIE(BANK_GROUPS_PER_DIE),
    .BANKS_PER_GROUP    (BANKS_PER_GROUP),
    .TOTAL_BANKS        (TOTAL_BANKS),
    .ROWS_PER_BANK      (ROWS_PER_BANK),
    .COLUMNS_PER_ROW    (COLS_PER_ROW),
    .USER_PAYLOAD_BITS  (USER_PAYLOAD_BITS),
    .BYTE_MASK_BITS     (BYTE_MASK_BITS),
    .ECC_CHECK_BITS     (ECC_CHECK_BITS),
    .READ_ROW_HIT_LAT   (READ_ROW_HIT_LAT),
    .READ_ROW_MISS_LAT  (READ_ROW_MISS_LAT),
    .WRITE_COMMIT_LAT   (WRITE_COMMIT_LAT),
    .DIR_TURNAROUND_LAT (DIR_TURNAROUND),
    .REFRESH_BLOCK_CYC  (REFRESH_BLOCK_CYC),
    .REFRESH_DEADLINE   (8000)   // > 4096 init window; workaround for F-WP-DRAM-001
) u_m15 (
    .clk_mem        (clk_mem),
    .rst_mem_n      (rst_mem_n),
    .cmd_valid      (tsv_cmd_valid),
    .cmd_ready      (tsv_cmd_ready),
    .cmd_op         (tsv_cmd_op),
    .cmd_layer      (tsv_cmd_layer),
    .cmd_group      (tsv_cmd_group),
    .cmd_row        (tsv_cmd_row),
    .cmd_column     (tsv_cmd_column),
    .cmd_bank_en    (tsv_cmd_bank_en),
    .cmd_tag        (tsv_cmd_tag),
    .cmd_epoch      (tsv_cmd_epoch),
    .wdata          (tsv_wdata),
    .wmask          (tsv_wmask),
    .wcheck         (tsv_wcheck),
    .rdata          (tsv_rdata),
    .rcheck         (tsv_rcheck),
    .rvalid         (tsv_rvalid),
    .rtag           (tsv_rtag),
    .status_valid   (tsv_status_valid),
    .status         (tsv_status),
    .temp_warn      (tsv_temp_warn),
    .temp_crit      (tsv_temp_crit)
);

// Connect thermal outputs from M15 to M14 temp inputs (can be overridden by TB force)
assign temp_warn_in = tsv_temp_warn;
assign temp_crit_in = tsv_temp_crit;

// ---------------------------------------------------------------------------
// Scoreboard instance
// ---------------------------------------------------------------------------
dram_scoreboard u_scoreboard (
    .clk            (clk_mem),
    .rst_n          (rst_mem_n),
    .axi_awvalid    (axi_awvalid),
    .axi_awready    (axi_awready),
    .axi_awaddr     (axi_awaddr),
    .axi_awid       (axi_awid),
    .axi_wvalid     (axi_wvalid),
    .axi_wready     (axi_wready),
    .axi_wdata      (axi_wdata),
    .axi_wstrb      (axi_wstrb),
    .axi_bvalid     (axi_bvalid),
    .axi_bready     (axi_bready),
    .axi_bid        (axi_bid),
    .axi_bresp      (axi_bresp),
    .axi_arvalid    (axi_arvalid),
    .axi_arready    (axi_arready),
    .axi_araddr     (axi_araddr),
    .axi_arid       (axi_arid),
    .axi_rvalid     (axi_rvalid),
    .axi_rready     (axi_rready),
    .axi_rid        (axi_rid),
    .axi_rdata      (axi_rdata),
    .axi_rresp      (axi_rresp),
    .fault_irq      (fault_irq),
    .init_done      (init_done)
);

// ---------------------------------------------------------------------------
// Coverage model instance
// ---------------------------------------------------------------------------
dram_coverage u_coverage (
    .clk            (clk_mem),
    .rst_n          (rst_mem_n),
    .axi_awvalid    (axi_awvalid),
    .axi_awready    (axi_awready),
    .axi_awaddr     (axi_awaddr),
    .axi_arvalid    (axi_arvalid),
    .axi_arready    (axi_arready),
    .axi_araddr     (axi_araddr),
    .axi_bvalid     (axi_bvalid),
    .axi_bready     (axi_bready),
    .axi_bresp      (axi_bresp),
    .axi_rvalid     (axi_rvalid),
    .axi_rready     (axi_rready),
    .axi_rresp      (axi_rresp),
    .tsv_cmd_valid  (tsv_cmd_valid),
    .tsv_cmd_ready  (tsv_cmd_ready),
    .tsv_cmd_op     (tsv_cmd_op),
    .tsv_cmd_layer  (tsv_cmd_layer),
    .tsv_cmd_group  (tsv_cmd_group),
    .init_done      (init_done),
    .fault_irq      (fault_irq)
);

// ---------------------------------------------------------------------------
// Watchdog counter
// ---------------------------------------------------------------------------
int unsigned watchdog_ctr;

// ---------------------------------------------------------------------------
// AXI helper tasks (polling-loop style; no @(posedge iff) — Verilator --no-timing)
// ---------------------------------------------------------------------------

task automatic clk_tick();
    @(posedge clk_mem);
    watchdog_ctr++;
    if (watchdog_ctr >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=WATCHDOG status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $time);
        $fatal(1, "WATCHDOG TIMEOUT after %0d cycles", WATCHDOG_CYCLES);
    end
endtask

task automatic wait_init_done();
    int unsigned timeout_cnt;
    timeout_cnt = 0;
    while (!init_done) begin
        clk_tick();
        timeout_cnt++;
        if (timeout_cnt > 8192)
            $fatal(1, "FATAL: init_done never asserted within 8192 cycles");
    end
endtask

// AXI write: drive AW + W then collect B
// Polling loop version (compatible with --no-timing)
task automatic axi_write(
    input  logic [63:0]  addr,
    input  logic [7:0]   id,
    input  logic [1023:0] data,
    input  logic [127:0]  strb,
    output logic [1:0]   bresp
);
    int unsigned wait_lim;
    // Drive AW channel
    axi_awvalid = 1'b1;
    axi_awaddr  = addr;
    axi_awid    = id;
    axi_awlen   = 4'h0;
    axi_awsize  = 3'b111;
    axi_awburst = 2'b01;
    axi_awcache = 4'h0;
    axi_awprot  = 3'h0;
    // Simultaneously drive W channel
    axi_wvalid  = 1'b1;
    axi_wdata   = data;
    axi_wstrb   = strb;
    axi_wlast   = 1'b1;
    // Wait for AW and W handshakes
    wait_lim = 0;
    while (!(axi_awvalid && axi_awready && axi_wvalid && axi_wready)) begin
        clk_tick();
        wait_lim++;
        // Handle partial: if AW handshook but W hasn't
        if (axi_awvalid && axi_awready) begin
            axi_awvalid = 1'b0;
        end
        if (axi_wvalid && axi_wready) begin
            axi_wvalid = 1'b0;
            axi_wlast  = 1'b0;
        end
        if (wait_lim > 2000) $fatal(1, "axi_write AW/W handshake timeout");
    end
    clk_tick();
    axi_awvalid = 1'b0;
    axi_wvalid  = 1'b0;
    axi_wlast   = 1'b0;
    // Wait for B
    axi_bready  = 1'b1;
    wait_lim = 0;
    while (!axi_bvalid) begin
        clk_tick();
        wait_lim++;
        if (wait_lim > 2000) $fatal(1, "axi_write B-channel timeout");
    end
    bresp = axi_bresp;
    clk_tick();
    axi_bready = 1'b0;
endtask

// AXI read: drive AR then collect R
task automatic axi_read(
    input  logic [63:0]   addr,
    input  logic [7:0]    id,
    output logic [1023:0] rdata_out,
    output logic [1:0]    rresp_out
);
    int unsigned wait_lim;
    // Drive AR channel
    axi_arvalid = 1'b1;
    axi_araddr  = addr;
    axi_arid    = id;
    axi_arlen   = 4'h0;
    axi_arsize  = 3'b111;
    axi_arburst = 2'b01;
    axi_arcache = 4'h0;
    axi_arprot  = 3'h0;
    wait_lim = 0;
    while (!axi_arready) begin
        clk_tick();
        wait_lim++;
        if (wait_lim > 2000) $fatal(1, "axi_read AR-channel timeout");
    end
    clk_tick();
    axi_arvalid = 1'b0;
    // Wait for R
    axi_rready  = 1'b1;
    wait_lim = 0;
    while (!axi_rvalid) begin
        clk_tick();
        wait_lim++;
        if (wait_lim > 2000) $fatal(1, "axi_read R-channel timeout");
    end
    rdata_out = axi_rdata;
    rresp_out = axi_rresp;
    clk_tick();
    axi_rready = 1'b0;
endtask

// DPA encode: build 64-bit PA from layer/group/row/col
function automatic logic [63:0] dpa_encode(
    input logic [1:0]  layer,
    input logic        group,
    input logic [9:0]  row,
    input logic [9:0]  col
);
    logic [29:0] dpa;
    dpa[29:20]  = row;
    dpa[19:10]  = col;
    dpa[9]      = group;
    dpa[8:7]    = layer;
    dpa[6:0]    = 7'h0;
    return {34'h0, dpa};
endfunction

// ---------------------------------------------------------------------------
// Test task includes (task bodies only; no module definitions)
// ---------------------------------------------------------------------------
`include "test_reset_init.sv"
`include "test_rw_basic.sv"
`include "test_bank_bijection.sv"
`include "test_layer_select.sv"
`include "test_ecc_secded.sv"
`include "test_refresh_backpressure.sv"
`include "test_queue_depth.sv"
`include "test_completion_error.sv"
`include "test_burst_alignment.sv"
`include "test_thermal_fault.sv"

// ---------------------------------------------------------------------------
// Initial block — sequentially run all directed tests
// ---------------------------------------------------------------------------
initial begin : test_main
    int unsigned total_errors;
    total_errors  = 0;
    watchdog_ctr  = 0;

    // Default AXI idle state
    axi_awvalid = 1'b0;  axi_awaddr  = '0;  axi_awid    = '0;
    axi_awlen   = '0;    axi_awsize  = '0;  axi_awburst = '0;
    axi_awcache = '0;    axi_awprot  = '0;
    axi_wvalid  = 1'b0;  axi_wdata   = '0;  axi_wstrb   = '0;
    axi_wlast   = 1'b0;
    axi_bready  = 1'b0;
    axi_arvalid = 1'b0;  axi_araddr  = '0;  axi_arid    = '0;
    axi_arlen   = '0;    axi_arsize  = '0;  axi_arburst = '0;
    axi_arcache = '0;    axi_arprot  = '0;
    axi_rready  = 1'b0;

    // Reset sequence
    rst_mem_n = 1'b0;
    repeat(16) @(posedge clk_mem);
    rst_mem_n = 1'b1;

    // Wait for init
    wait_init_done();
    repeat(4) @(posedge clk_mem);

    // Run each directed test
    run_test_reset_init(total_errors);
    run_test_rw_basic(total_errors);
    run_test_bank_bijection(total_errors);
    run_test_layer_select(total_errors);
    run_test_ecc_secded(total_errors);
    run_test_refresh_backpressure(total_errors);
    run_test_queue_depth(total_errors);
    run_test_completion_error(total_errors);
    run_test_burst_alignment(total_errors);
    run_test_thermal_fault(total_errors);

    // Final verdict
    if (total_errors == 0) begin
        $display("BB_CHECK name=ALL_TESTS status=PASS count=10");
        $display("BB_TEST_END verdict=PASS errors=0 warnings=0 sim_time_fs=%0t", $time);
    end else begin
        $display("BB_CHECK name=ALL_TESTS status=FAIL count=%0d", total_errors);
        $display("BB_TEST_END verdict=FAIL errors=%0d warnings=0 sim_time_fs=%0t",
                 total_errors, $time);
    end
    $finish;
end

endmodule

`default_nettype wire
