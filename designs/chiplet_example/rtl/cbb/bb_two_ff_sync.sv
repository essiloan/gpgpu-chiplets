// SPDX-License-Identifier: Apache-2.0
//
// bb_two_ff_sync — 2-flop synchronizer (wiki/cbb/sync/2ff-sync.md). Used for
// 1-bit CDC crossings in mas.json `cdc_waivers[]` (link_state, irq_link_*,
// host<->core valid/ready single-bit lanes).

`default_nettype none

module bb_two_ff_sync #(
    parameter int WIDTH = 1
) (
    input  logic             dst_clk,
    input  logic             dst_rst_n,
    input  logic [WIDTH-1:0] d_src,
    output logic [WIDTH-1:0] q_dst
);

    logic [WIDTH-1:0] meta_q;
    logic [WIDTH-1:0] stable_q;

    always_ff @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            meta_q  <= '0;
            stable_q <= '0;
        end else begin
            meta_q  <= d_src;
            stable_q <= meta_q;
        end
    end

    assign q_dst = stable_q;

endmodule

`default_nettype wire
