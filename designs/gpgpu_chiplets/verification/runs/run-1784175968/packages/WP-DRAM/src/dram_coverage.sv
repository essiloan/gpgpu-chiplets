// =============================================================================
// dram_coverage.sv — WP-DRAM enumerable coverage model
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM
//
// Coverpoints and bins are ENUMERATED (not just a target %).
// Frozen-core internals excluded from denominator per coverage-and-waiver-policy.md.
// Exclusion candidates noted with rationale — approval belongs to bba-verif-coverage.
//
// Coverage groups:
//   cg_axi_wr_addr    — write address DPA decode bins (layer/group/row/col corners)
//   cg_axi_rd_addr    — read address DPA decode bins
//   cg_axi_resp       — AXI response types (OKAY, SLVERR)
//   cg_tsv_op         — TSV command opcodes exercised
//   cg_tsv_layer      — TSV layer field bins (0..3)
//   cg_tsv_group      — TSV group field bins (0..1)
//   cg_init_done      — init_done assertion observed
//   cg_fault_irq      — fault_irq assertion observed
//   cg_row_hit_miss   — row hit vs miss (via tsv latency profile — monitored by checker)
//   cg_refresh_ops    — REFRESH op issued to each layer
// =============================================================================

`default_nettype none

module dram_coverage (
    input  logic        clk,
    input  logic        rst_n,
    // AXI
    input  logic        axi_awvalid,
    input  logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic        axi_arvalid,
    input  logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic        axi_bvalid,
    input  logic        axi_bready,
    input  logic [1:0]  axi_bresp,
    input  logic        axi_rvalid,
    input  logic        axi_rready,
    input  logic [1:0]  axi_rresp,
    // TSV
    input  logic        tsv_cmd_valid,
    input  logic        tsv_cmd_ready,
    input  logic [3:0]  tsv_cmd_op,
    input  logic [1:0]  tsv_cmd_layer,
    input  logic        tsv_cmd_group,
    // Misc
    input  logic        init_done,
    input  logic        fault_irq
);

// ---------------------------------------------------------------------------
// Derived signals for coverage sampling
// ---------------------------------------------------------------------------
logic axi_aw_fire, axi_ar_fire, axi_b_fire, axi_r_fire;
logic tsv_cmd_fire;
logic [1:0]  aw_layer, ar_layer;
logic        aw_group, ar_group;
logic [9:0]  aw_row,   ar_row;
logic [9:0]  aw_col,   ar_col;

assign axi_aw_fire   = axi_awvalid && axi_awready;
assign axi_ar_fire   = axi_arvalid && axi_arready;
assign axi_b_fire    = axi_bvalid  && axi_bready;
assign axi_r_fire    = axi_rvalid  && axi_rready;
assign tsv_cmd_fire  = tsv_cmd_valid && tsv_cmd_ready;

// DPA decode of AXI addresses (must match M14 decode_dpa)
assign aw_layer = axi_awaddr[8:7];
assign aw_group = axi_awaddr[9];
assign aw_row   = axi_awaddr[29:20];
assign aw_col   = axi_awaddr[19:10];
assign ar_layer = axi_araddr[8:7];
assign ar_group = axi_araddr[9];
assign ar_row   = axi_araddr[29:20];
assign ar_col   = axi_araddr[19:10];

// TSV opcode definitions (match M14/M15)
localparam logic [3:0] OP_NOP       = 4'h0;
localparam logic [3:0] OP_READ      = 4'h1;
localparam logic [3:0] OP_WRITE     = 4'h2;
localparam logic [3:0] OP_REFRESH   = 4'h3;
localparam logic [3:0] OP_ACTIVATE  = 4'h4;
localparam logic [3:0] OP_PRECHARGE = 4'h5;
localparam logic [3:0] OP_SCRUB     = 4'h6;

// AXI response codes
localparam logic [1:0] AXI_OKAY   = 2'b00;
localparam logic [1:0] AXI_SLVERR = 2'b10;

// ---------------------------------------------------------------------------
// Coverage group: AXI write address — layer/group bins
// Bins: 4 layers × 2 groups = 8 bins (enumerable)
// ---------------------------------------------------------------------------
// Coverpoints implemented as counters (for Verilator compatibility)
int unsigned cov_aw_layer_group [0:3][0:1];   // [layer][group]
int unsigned cov_ar_layer_group [0:3][0:1];
int unsigned cov_aw_row_boundary;  // row == 0 (min)
int unsigned cov_aw_row_max;       // row == 1023 (max)
int unsigned cov_ar_row_boundary;
int unsigned cov_ar_row_max;
int unsigned cov_aw_col_boundary;
int unsigned cov_aw_col_max;
int unsigned cov_ar_col_boundary;
int unsigned cov_ar_col_max;
int unsigned cov_b_resp_okay;
int unsigned cov_b_resp_slverr;
int unsigned cov_r_resp_okay;
int unsigned cov_r_resp_slverr;
int unsigned cov_tsv_op_nop;
int unsigned cov_tsv_op_read;
int unsigned cov_tsv_op_write;
int unsigned cov_tsv_op_refresh;
int unsigned cov_tsv_op_activate;
int unsigned cov_tsv_op_precharge;
int unsigned cov_tsv_op_scrub;
int unsigned cov_tsv_layer [0:3];
int unsigned cov_tsv_group [0:1];
int unsigned cov_tsv_refresh_per_layer [0:3];  // REFRESH to each layer
int unsigned cov_init_done_seen;
int unsigned cov_fault_irq_seen;

integer i_cov;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        for (i_cov = 0; i_cov < 4; i_cov++) begin
            cov_aw_layer_group[i_cov][0] <= 0;
            cov_aw_layer_group[i_cov][1] <= 0;
            cov_ar_layer_group[i_cov][0] <= 0;
            cov_ar_layer_group[i_cov][1] <= 0;
            cov_tsv_layer[i_cov]             <= 0;
            cov_tsv_refresh_per_layer[i_cov] <= 0;
        end
        cov_tsv_group[0]      <= 0;  cov_tsv_group[1]       <= 0;
        cov_aw_row_boundary   <= 0;  cov_aw_row_max          <= 0;
        cov_ar_row_boundary   <= 0;  cov_ar_row_max          <= 0;
        cov_aw_col_boundary   <= 0;  cov_aw_col_max          <= 0;
        cov_ar_col_boundary   <= 0;  cov_ar_col_max          <= 0;
        cov_b_resp_okay       <= 0;  cov_b_resp_slverr        <= 0;
        cov_r_resp_okay       <= 0;  cov_r_resp_slverr        <= 0;
        cov_tsv_op_nop        <= 0;  cov_tsv_op_read          <= 0;
        cov_tsv_op_write      <= 0;  cov_tsv_op_refresh       <= 0;
        cov_tsv_op_activate   <= 0;  cov_tsv_op_precharge     <= 0;
        cov_tsv_op_scrub      <= 0;
        cov_init_done_seen    <= 0;  cov_fault_irq_seen        <= 0;
    end else begin
        // AW fired
        if (axi_aw_fire) begin
            cov_aw_layer_group[aw_layer][aw_group] <=
                cov_aw_layer_group[aw_layer][aw_group] + 1;
            if (aw_row == 10'd0)    cov_aw_row_boundary <= cov_aw_row_boundary + 1;
            if (aw_row == 10'd1023) cov_aw_row_max      <= cov_aw_row_max + 1;
            if (aw_col == 10'd0)    cov_aw_col_boundary <= cov_aw_col_boundary + 1;
            if (aw_col == 10'd1023) cov_aw_col_max      <= cov_aw_col_max + 1;
        end
        // AR fired
        if (axi_ar_fire) begin
            cov_ar_layer_group[ar_layer][ar_group] <=
                cov_ar_layer_group[ar_layer][ar_group] + 1;
            if (ar_row == 10'd0)    cov_ar_row_boundary <= cov_ar_row_boundary + 1;
            if (ar_row == 10'd1023) cov_ar_row_max      <= cov_ar_row_max + 1;
            if (ar_col == 10'd0)    cov_ar_col_boundary <= cov_ar_col_boundary + 1;
            if (ar_col == 10'd1023) cov_ar_col_max      <= cov_ar_col_max + 1;
        end
        // B response
        if (axi_b_fire) begin
            if (axi_bresp == AXI_OKAY)   cov_b_resp_okay   <= cov_b_resp_okay + 1;
            if (axi_bresp == AXI_SLVERR) cov_b_resp_slverr <= cov_b_resp_slverr + 1;
        end
        // R response
        if (axi_r_fire) begin
            if (axi_rresp == AXI_OKAY)   cov_r_resp_okay   <= cov_r_resp_okay + 1;
            if (axi_rresp == AXI_SLVERR) cov_r_resp_slverr <= cov_r_resp_slverr + 1;
        end
        // TSV command fired
        if (tsv_cmd_fire) begin
            cov_tsv_layer[tsv_cmd_layer] <= cov_tsv_layer[tsv_cmd_layer] + 1;
            cov_tsv_group[tsv_cmd_group] <= cov_tsv_group[tsv_cmd_group] + 1;
            case (tsv_cmd_op)
                OP_NOP:       cov_tsv_op_nop       <= cov_tsv_op_nop + 1;
                OP_READ:      cov_tsv_op_read      <= cov_tsv_op_read + 1;
                OP_WRITE:     cov_tsv_op_write     <= cov_tsv_op_write + 1;
                OP_REFRESH: begin
                    cov_tsv_op_refresh   <= cov_tsv_op_refresh + 1;
                    cov_tsv_refresh_per_layer[tsv_cmd_layer] <=
                        cov_tsv_refresh_per_layer[tsv_cmd_layer] + 1;
                end
                OP_ACTIVATE:  cov_tsv_op_activate  <= cov_tsv_op_activate + 1;
                OP_PRECHARGE: cov_tsv_op_precharge <= cov_tsv_op_precharge + 1;
                OP_SCRUB:     cov_tsv_op_scrub     <= cov_tsv_op_scrub + 1;
                default: ;
            endcase
        end
        // Misc events
        if (init_done)  cov_init_done_seen <= cov_init_done_seen + 1;
        if (fault_irq)  cov_fault_irq_seen <= cov_fault_irq_seen + 1;
    end
end

// ---------------------------------------------------------------------------
// Coverage summary task — call at end of each test to print bins hit
// ---------------------------------------------------------------------------
task automatic coverage_summary();
    // AW layer/group bins (8 bins total — 4 layers × 2 groups)
    for (int l = 0; l < 4; l++) begin
        for (int g = 0; g < 2; g++) begin
            $display("COV aw_layer_group[%0d][%0d]=%0d", l, g,
                     cov_aw_layer_group[l][g]);
        end
    end
    // AR layer/group bins
    for (int l = 0; l < 4; l++) begin
        for (int g = 0; g < 2; g++) begin
            $display("COV ar_layer_group[%0d][%0d]=%0d", l, g,
                     cov_ar_layer_group[l][g]);
        end
    end
    // Address boundary bins
    $display("COV aw_row_min=%0d aw_row_max=%0d", cov_aw_row_boundary, cov_aw_row_max);
    $display("COV ar_row_min=%0d ar_row_max=%0d", cov_ar_row_boundary, cov_ar_row_max);
    $display("COV aw_col_min=%0d aw_col_max=%0d", cov_aw_col_boundary, cov_aw_col_max);
    $display("COV ar_col_min=%0d ar_col_max=%0d", cov_ar_col_boundary, cov_ar_col_max);
    // Response bins
    $display("COV b_resp_okay=%0d b_resp_slverr=%0d",
             cov_b_resp_okay, cov_b_resp_slverr);
    $display("COV r_resp_okay=%0d r_resp_slverr=%0d",
             cov_r_resp_okay, cov_r_resp_slverr);
    // TSV opcode bins
    $display("COV tsv_read=%0d tsv_write=%0d tsv_refresh=%0d tsv_scrub=%0d",
             cov_tsv_op_read, cov_tsv_op_write,
             cov_tsv_op_refresh, cov_tsv_op_scrub);
    $display("COV tsv_activate=%0d tsv_precharge=%0d",
             cov_tsv_op_activate, cov_tsv_op_precharge);
    // TSV layer/group bins
    for (int l = 0; l < 4; l++)
        $display("COV tsv_layer[%0d]=%0d refresh_per_layer[%0d]=%0d",
                 l, cov_tsv_layer[l], l, cov_tsv_refresh_per_layer[l]);
    $display("COV tsv_group[0]=%0d tsv_group[1]=%0d",
             cov_tsv_group[0], cov_tsv_group[1]);
    // Event bins
    $display("COV init_done_seen=%0d fault_irq_seen=%0d",
             cov_init_done_seen, cov_fault_irq_seen);
endtask

endmodule

`default_nettype wire
