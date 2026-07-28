// SPDX-License-Identifier: Apache-2.0
//
// M04c / M11c hipi_logic_phy — Phase-1 behavioral logic-PHY. PAIF / CPIF
// pipeline + sideband FSM hooks. PAIF pipeline depth parameterized
// (PAIF_PIPE_STAGES, default 4) so synthesis can apply R-06 fallback without
// RTL rewrite.

`default_nettype none

module hipi_logic_phy #(
    parameter int PAIF_WIDTH          = 768,
    parameter int PAIF_PIPE_STAGES    = 4
) (
    input  logic                  hipi_logic_clk,
    input  logic                  hipi_sb_clk,
    input  logic                  rst_n,
    input  logic                  hipi_sb_rst_n,

    // PAIF (toward protocol_layer)
    input  logic                  paif_tx_valid,
    input  logic [PAIF_WIDTH-1:0] paif_tx_data,
    output logic                  paif_tx_ready,
    output logic                  paif_rx_valid,
    output logic [PAIF_WIDTH-1:0] paif_rx_data,
    input  logic                  paif_rx_ready,

    // CPIF (toward hipi_elec_phy_model)
    output logic                  cpif_tx_valid,
    output logic [PAIF_WIDTH-1:0] cpif_tx_data,
    input  logic                  cpif_tx_ready,
    input  logic                  cpif_rx_valid,
    input  logic [PAIF_WIDTH-1:0] cpif_rx_data,
    output logic                  cpif_rx_ready,

    // Sideband
    input  logic                  deskew_done,
    input  logic                  lane_repair_done,
    output logic                  logic_phy_ready
);

    // PAIF pipeline shift register with PAIF_PIPE_STAGES depth
    logic [PAIF_WIDTH-1:0] paif_pipe_tx [PAIF_PIPE_STAGES];
    logic [PAIF_PIPE_STAGES-1:0] paif_pipe_tx_v;

    always_ff @(posedge hipi_logic_clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < PAIF_PIPE_STAGES; i++) begin
                paif_pipe_tx[i]   <= '0;
                paif_pipe_tx_v[i] <= 1'b0;
            end
        end else begin
            paif_pipe_tx[0]   <= paif_tx_data;
            paif_pipe_tx_v[0] <= paif_tx_valid && paif_tx_ready;
            for (int i = 1; i < PAIF_PIPE_STAGES; i++) begin
                paif_pipe_tx[i]   <= paif_pipe_tx[i-1];
                paif_pipe_tx_v[i] <= paif_pipe_tx_v[i-1];
            end
        end
    end

    assign cpif_tx_valid  = paif_pipe_tx_v[PAIF_PIPE_STAGES-1];
    assign cpif_tx_data   = paif_pipe_tx[PAIF_PIPE_STAGES-1];
    assign paif_tx_ready  = cpif_tx_ready;
    assign paif_rx_valid  = cpif_rx_valid;
    assign paif_rx_data   = cpif_rx_data;
    assign cpif_rx_ready  = paif_rx_ready;

    assign logic_phy_ready = deskew_done & lane_repair_done;

endmodule

`default_nettype wire
