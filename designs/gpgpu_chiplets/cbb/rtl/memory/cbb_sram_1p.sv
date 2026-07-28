// Technology-independent single-port memory wrapper. Reset clears control
// state only; array contents are intentionally not reset.

`default_nettype none

module cbb_sram_1p #(
  parameter int unsigned DataWidth = 64,
  parameter int unsigned Depth = 1024,
  localparam int unsigned ByteWidth = DataWidth / 8,
  localparam int unsigned AddrWidth = (Depth <= 1) ? 1 : $clog2(Depth)
) (
  input  logic                 clk_i,
  input  logic                 rst_ni,
  input  logic                 req_i,
  input  logic                 we_i,
  input  logic [ByteWidth-1:0] be_i,
  input  logic [AddrWidth-1:0] addr_i,
  input  logic [DataWidth-1:0] wdata_i,
  output logic                 rvalid_o,
  output logic [DataWidth-1:0] rdata_o,
  output logic                 err_o
);
  logic [DataWidth-1:0] mem_q [0:Depth-1];
  localparam logic [AddrWidth:0] DepthValue = (AddrWidth + 1)'(Depth);
  wire addr_legal = ({1'b0, addr_i} < DepthValue);

  initial begin
    assert (DataWidth > 0 && (DataWidth % 8) == 0)
      else $fatal(1, "cbb_sram_1p DataWidth must be a positive multiple of 8");
    assert (Depth > 0)
      else $fatal(1, "cbb_sram_1p Depth must be positive");
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rvalid_o <= 1'b0;
      rdata_o  <= '0;
      err_o    <= 1'b0;
    end else begin
      rvalid_o <= 1'b0;
      err_o    <= 1'b0;

      if (req_i && !addr_legal) begin
        err_o <= 1'b1;
      end else if (req_i && we_i) begin
        for (int unsigned byte_idx = 0; byte_idx < ByteWidth; byte_idx++) begin
          if (be_i[byte_idx]) begin
            mem_q[addr_i][byte_idx*8 +: 8] <= wdata_i[byte_idx*8 +: 8];
          end
        end
      end else if (req_i) begin
        rvalid_o <= 1'b1;
        rdata_o  <= mem_q[addr_i];
      end
    end
  end
endmodule

`default_nettype wire
