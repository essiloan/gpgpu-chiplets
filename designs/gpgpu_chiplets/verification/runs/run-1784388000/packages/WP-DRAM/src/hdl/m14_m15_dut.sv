`default_nettype none
// m14_m15_dut.sv — verif-owned minimal harness binding M14 (dram_stack_controller)
// to M15 (dram_stack_blackbox). Exposes ONLY the AXI4-slave + init_done + temperature
// pins so the directed C++ TB can drive stimulus and observe responses.
//
// This is a verification-owned harness — NOT an RTL edit. It instantiates the
// pre-existing frozen RTL modules unmodified.
module m14_m15_dut (
    input  logic        clk_mem,
    input  logic        rst_mem_n,
    // AXI4 write-address channel
    input  logic        axi_awvalid,
    output logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic [7:0]  axi_awid,
    input  logic [3:0]  axi_awlen,
    input  logic [2:0]  axi_awsize,
    input  logic [1:0]  axi_awburst,
    input  logic [3:0]  axi_awcache,
    input  logic [2:0]  axi_awprot,
    // AXI4 write-data channel
    input  logic          axi_wvalid,
    output logic          axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,
    // AXI4 write-response channel
    output logic       axi_bvalid,
    input  logic       axi_bready,
    output logic [7:0] axi_bid,
    output logic [1:0] axi_bresp,
    // AXI4 read-address channel
    input  logic        axi_arvalid,
    output logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic [7:0]  axi_arid,
    input  logic [3:0]  axi_arlen,
    input  logic [2:0]  axi_arsize,
    input  logic [1:0]  axi_arburst,
    input  logic [3:0]  axi_arcache,
    input  logic [2:0]  axi_arprot,
    // AXI4 read-data channel
    output logic          axi_rvalid,
    input  logic          axi_rready,
    output logic [1023:0] axi_rdata,
    output logic [7:0]    axi_rid,
    output logic [1:0]    axi_rresp,
    output logic          axi_rlast,
    // Status
    output logic        init_done
);

    // ----- M14 <-> M15 TSV wires -----
    logic        m14_tsv_cmd_valid;
    logic        m14_tsv_cmd_ready;
    logic [3:0]  m14_tsv_cmd_op;
    logic [1:0]  m14_tsv_cmd_layer;
    logic        m14_tsv_cmd_group;
    logic [9:0]  m14_tsv_cmd_row;
    logic [9:0]  m14_tsv_cmd_column;
    logic [7:0]  m14_tsv_cmd_bank_en;
    logic [7:0]  m14_tsv_cmd_tag;
    logic [3:0]  m14_tsv_cmd_epoch;
    logic [1023:0] m14_tsv_wdata;
    logic [127:0]  m14_tsv_wmask;
    logic [71:0]   m14_tsv_wcheck;
    logic [1023:0] m14_tsv_rdata;
    logic [71:0]   m14_tsv_rcheck;
    logic          m14_tsv_rvalid;
    logic [7:0]    m14_tsv_rtag;
    logic          m14_tsv_status_valid;
    logic [7:0]    m14_tsv_status;
    logic          m15_temp_warn;
    logic          m15_temp_crit;

    dram_stack_controller u_m14 (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        // AXI4 slave
        .axi_awvalid          (axi_awvalid),
        .axi_awready          (axi_awready),
        .axi_awaddr           (axi_awaddr),
        .axi_awid             (axi_awid),
        .axi_awlen            (axi_awlen),
        .axi_awsize           (axi_awsize),
        .axi_awburst          (axi_awburst),
        .axi_awcache          (axi_awcache),
        .axi_awprot           (axi_awprot),
        .axi_wvalid           (axi_wvalid),
        .axi_wready           (axi_wready),
        .axi_wdata            (axi_wdata),
        .axi_wstrb            (axi_wstrb),
        .axi_wlast            (axi_wlast),
        .axi_bvalid           (axi_bvalid),
        .axi_bready           (axi_bready),
        .axi_bid              (axi_bid),
        .axi_bresp            (axi_bresp),
        .axi_arvalid          (axi_arvalid),
        .axi_arready          (axi_arready),
        .axi_araddr           (axi_araddr),
        .axi_arid             (axi_arid),
        .axi_arlen            (axi_arlen),
        .axi_arsize           (axi_arsize),
        .axi_arburst          (axi_arburst),
        .axi_arcache          (axi_arcache),
        .axi_arprot           (axi_arprot),
        .axi_rvalid           (axi_rvalid),
        .axi_rready           (axi_rready),
        .axi_rdata            (axi_rdata),
        .axi_rid              (axi_rid),
        .axi_rresp            (axi_rresp),
        .axi_rlast            (axi_rlast),
        // TSV master -> M15
        .tsv_cmd_valid        (m14_tsv_cmd_valid),
        .tsv_cmd_ready        (m14_tsv_cmd_ready),
        .tsv_cmd_op           (m14_tsv_cmd_op),
        .tsv_cmd_layer        (m14_tsv_cmd_layer),
        .tsv_cmd_group        (m14_tsv_cmd_group),
        .tsv_cmd_row          (m14_tsv_cmd_row),
        .tsv_cmd_column       (m14_tsv_cmd_column),
        .tsv_cmd_bank_en      (m14_tsv_cmd_bank_en),
        .tsv_cmd_tag          (m14_tsv_cmd_tag),
        .tsv_cmd_epoch        (m14_tsv_cmd_epoch),
        .tsv_wdata            (m14_tsv_wdata),
        .tsv_wmask            (m14_tsv_wmask),
        .tsv_wcheck           (m14_tsv_wcheck),
        // TSV response <- M15
        .tsv_rdata            (m14_tsv_rdata),
        .tsv_rcheck           (m14_tsv_rcheck),
        .tsv_rvalid           (m14_tsv_rvalid),
        .tsv_rtag             (m14_tsv_rtag),
        .tsv_status_valid     (m14_tsv_status_valid),
        .tsv_status           (m14_tsv_status),
        .temp_warn            (m15_temp_warn),
        .temp_crit            (m15_temp_crit),
        // Status
        .init_done            (init_done)
    );

    dram_stack_blackbox u_m15 (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        // TSV command from M14
        .cmd_valid            (m14_tsv_cmd_valid),
        .cmd_ready            (m14_tsv_cmd_ready),
        .cmd_op               (m14_tsv_cmd_op),
        .cmd_layer            (m14_tsv_cmd_layer),
        .cmd_group            (m14_tsv_cmd_group),
        .cmd_row              (m14_tsv_cmd_row),
        .cmd_column           (m14_tsv_cmd_column),
        .cmd_bank_en          (m14_tsv_cmd_bank_en),
        .cmd_tag              (m14_tsv_cmd_tag),
        .cmd_epoch            (m14_tsv_cmd_epoch),
        .wdata                (m14_tsv_wdata),
        .wmask                (m14_tsv_wmask),
        .wcheck               (m14_tsv_wcheck),
        // TSV response to M14
        .rdata                (m14_tsv_rdata),
        .rcheck               (m14_tsv_rcheck),
        .rvalid               (m14_tsv_rvalid),
        .rtag                 (m14_tsv_rtag),
        .status_valid         (m14_tsv_status_valid),
        .status               (m14_tsv_status),
        .temp_warn            (m15_temp_warn),
        .temp_crit            (m15_temp_crit)
    );

endmodule
`default_nettype wire
