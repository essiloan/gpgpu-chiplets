// SPDX-License-Identifier: Apache-2.0
//
// bb_sync_fifo — asynchronous (dual-clock) FIFO used as the CDC isolator for all
// crossings enumerated in mas.json `cdc_waivers[]`. Wraps the `sync-fifo` CBB
// contract (wiki/cbb/fifo-buffer/sync-fifo.md) but extends it to two-clock-domain operation
// with Gray-coded pointer synchronization, satisfying FEAS-04 crossings #1/#3,
// host_clk<->core_clk, core_clk<->csr_clk, and host_clk<->hipi_sb_clk.
//
// Width/depth parameterized. Each pointer crossing uses a 2ff-sync chain
// (bb_two_ff_sync instantiated inline) per wiki/cbb/sync/2ff-sync.md.
//
// This is a structural CBB instantiation: do NOT modify per design rule
// SDC_OWNERSHIP / CDC_OWNERSHIP (RTL provides the structure; synthesis runs
// bb-check-cdc).
//
// rtl-needs-fix iter5 (verilator UNOPTFLAT closure): converted the pointer
// discipline to a standard Gray-pointer async-FIFO form. `full` is now a
// combinational function of `wr_ptr_next_gray` and the synchronized read
// pointer ONLY — it no longer depends on `wr_ptr_d`, breaking the previous
// `full` -> `wr_ptr_d` -> `full` zero-cycle loop. Module interface and the
// WIDTH/DEPTH/AW parameters are unchanged; behavior (32-outstanding-capacity-
// style CDC FIFO semantics, full/empty backpressure, single-cycle ready/valid)
// is preserved. The 2ff synchronizers are retained verbatim.

`default_nettype none

module bb_sync_fifo #(
    parameter int WIDTH       = 32,
    parameter int DEPTH       = 16,        // must be power of 2
    parameter int AW          = $clog2(DEPTH)
) (
    // Write clock domain
    input  logic             wr_clk,
    input  logic             wr_rst_n,
    input  logic             wr_en,
    input  logic [WIDTH-1:0] wr_data,
    output logic             full,

    // Read clock domain
    input  logic             rd_clk,
    input  logic             rd_rst_n,
    input  logic             rd_en,
    output logic [WIDTH-1:0] rd_data,
    output logic             empty
);

    // Memory storage
    logic [WIDTH-1:0] mem [DEPTH];

    // ----------------------------------------------------------------------
    // Pointers (binary + Gray). AW+1 bits: top bit disambiguates full vs empty.
    // ----------------------------------------------------------------------
    logic [AW:0] wr_bin_q;
    logic [AW:0] wr_gray_q;
    logic [AW:0] rd_bin_q;
    logic [AW:0] rd_gray_q;

    // Next-pointer values (pure combinational, independent of full/empty).
    logic [AW:0] wr_bin_next, wr_gray_next;
    logic [AW:0] rd_bin_next, rd_gray_next;

    // Synchronized pointers (2ff chain), kept in Gray code across the boundary.
    logic [AW:0] wr_gray_sync_meta1, wr_gray_sync_meta2;   // wr -> rd
    logic [AW:0] rd_gray_sync_meta1, rd_gray_sync_meta2;   // rd -> wr

    // ----------------------------------------------------------------------
    // Write domain
    // ----------------------------------------------------------------------
    // wr_bin_next / wr_gray_next are INDEPENDENT of `full`: they describe the
    // "would-be-next" pointer if a push is accepted this cycle. `wr_en && !full`
    // is applied only at the register update, never fed back into `full`.
    assign wr_bin_next  = wr_bin_q + 1'b1;
    assign wr_gray_next = wr_bin_next ^ (wr_bin_next >> 1);

    // full: compares the *next* Gray write pointer against the synchronized
    // read Gray pointer. MSB and (AW-1) differ + low bits equal => full. This
    // is the textbook Gray-pointer full condition and contains no path back to
    // wr_bin_q / wr_gray_q's next-value computation, so there is no
    // combinational loop.
    assign full = (wr_gray_next[AW]   != rd_gray_sync_meta2[AW])   &&
                  (wr_gray_next[AW-1] != rd_gray_sync_meta2[AW-1]) &&
                  (wr_gray_next[AW-2:0] == rd_gray_sync_meta2[AW-2:0]);

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_bin_q  <= '0;
            wr_gray_q <= '0;
        end else begin
            if (wr_en && !full) begin
                wr_bin_q  <= wr_bin_next;
                wr_gray_q <= wr_gray_next;
            end
        end
    end

    always_ff @(posedge wr_clk) begin
        if (wr_en && !full) begin
            mem[wr_bin_q[AW-1:0]] <= wr_data;
        end
    end

    // ----------------------------------------------------------------------
    // Read domain
    // ----------------------------------------------------------------------
    assign rd_bin_next  = rd_bin_q + 1'b1;
    assign rd_gray_next = rd_bin_next ^ (rd_bin_next >> 1);

    assign empty = (rd_gray_q == wr_gray_sync_meta2);

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_bin_q  <= '0;
            rd_gray_q <= '0;
        end else begin
            if (rd_en && !empty) begin
                rd_bin_q  <= rd_bin_next;
                rd_gray_q <= rd_gray_next;
            end
        end
    end

    assign rd_data = mem[rd_bin_q[AW-1:0]];

    // ----------------------------------------------------------------------
    // 2ff synchronizers (pointers cross in Gray code; meta-stability resolved
    // by the standard two-flop chain per wiki/cbb/sync/2ff-sync.md).
    // ----------------------------------------------------------------------
    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_gray_sync_meta1 <= '0;
            wr_gray_sync_meta2 <= '0;
        end else begin
            wr_gray_sync_meta1 <= wr_gray_q;
            wr_gray_sync_meta2 <= wr_gray_sync_meta1;
        end
    end

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rd_gray_sync_meta1 <= '0;
            rd_gray_sync_meta2 <= '0;
        end else begin
            rd_gray_sync_meta1 <= rd_gray_q;
            rd_gray_sync_meta2 <= rd_gray_sync_meta1;
        end
    end

endmodule

`default_nettype wire
