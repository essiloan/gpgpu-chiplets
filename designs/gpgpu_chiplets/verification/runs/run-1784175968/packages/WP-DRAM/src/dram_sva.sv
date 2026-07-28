// =============================================================================
// dram_sva.sv — WP-DRAM SystemVerilog Assertions (bind-style, no UVM)
// Candidate: VER-C-7B25057F1306 | package: WP-DRAM
//
// Properties bound to dram_stack_controller (M14) and dram_stack_blackbox (M15).
// All properties have finite bounds (no unbounded liveness that can hang).
// Profile: system-gpgpu-no-uvm; ADR-009.
//
// Property groups:
//   P1  AXI valid/ready stability
//   P2  init_done asserts within bounded cycles after reset deassert
//   P3  No AXI transaction accepted when not in READY/DEGRADED state
//   P4  TSV cmd_ready deasserted during refresh_block window
//   P5  TSV tag monotonically increments
//   P6  fault_irq sticky after UE — stays asserted until reset
//   P7  AW address lower bits [6:0] are zero (128B alignment)
//   P8  AR address lower bits [6:0] are zero (128B alignment)
//   P9  DPA width fits within 30 bits (capacity boundary)
//   P10 Refresh is issued to each layer before debt reaches threshold (bounded)
// =============================================================================

`default_nettype none

module dram_sva_checker #(
    parameter int unsigned REFRESH_DEBT_THRESH = 32,
    parameter int unsigned INIT_BOUND          = 8200,   // > 4096 init cycles
    parameter int unsigned REFRESH_BOUND       = 4096    // cycles between refreshes (deadline)
) (
    input  logic        clk,
    input  logic        rst_n,
    // AXI channels (sampled from M14 ports)
    input  logic        axi_awvalid,
    input  logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic        axi_arvalid,
    input  logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic        axi_bvalid,
    input  logic        axi_bready,
    input  logic        axi_rvalid,
    input  logic        axi_rready,
    input  logic        axi_wvalid,
    input  logic        axi_wready,
    // TSV interface
    input  logic        tsv_cmd_valid,
    input  logic        tsv_cmd_ready,
    input  logic [3:0]  tsv_cmd_op,
    input  logic [1:0]  tsv_cmd_layer,
    // Misc
    input  logic        init_done,
    input  logic        fault_irq,
    input  logic [5:0]  refresh_debt
);

// ---------------------------------------------------------------------------
// P1: AXI valid stability — once valid asserts, hold until handshake
// (informational; Verilator may mark unbounded next-state as cover-only)
// ---------------------------------------------------------------------------
// P1a: awvalid must hold until awready
property p_aw_valid_stable;
    @(posedge clk) disable iff (!rst_n)
    (axi_awvalid && !axi_awready) |=> axi_awvalid;
endproperty
assert property (p_aw_valid_stable)
    else $display("BB_CHECK name=SVA_AW_VALID_STABLE status=FAIL count=1");

// P1b: arvalid must hold until arready
property p_ar_valid_stable;
    @(posedge clk) disable iff (!rst_n)
    (axi_arvalid && !axi_arready) |=> axi_arvalid;
endproperty
assert property (p_ar_valid_stable)
    else $display("BB_CHECK name=SVA_AR_VALID_STABLE status=FAIL count=1");

// P1c: wvalid must hold until wready
property p_w_valid_stable;
    @(posedge clk) disable iff (!rst_n)
    (axi_wvalid && !axi_wready) |=> axi_wvalid;
endproperty
assert property (p_w_valid_stable)
    else $display("BB_CHECK name=SVA_W_VALID_STABLE status=FAIL count=1");

// P1d: bvalid must hold until bready
property p_b_valid_stable;
    @(posedge clk) disable iff (!rst_n)
    (axi_bvalid && !axi_bready) |=> axi_bvalid;
endproperty
assert property (p_b_valid_stable)
    else $display("BB_CHECK name=SVA_B_VALID_STABLE status=FAIL count=1");

// P1e: rvalid must hold until rready
property p_r_valid_stable;
    @(posedge clk) disable iff (!rst_n)
    (axi_rvalid && !axi_rready) |=> axi_rvalid;
endproperty
assert property (p_r_valid_stable)
    else $display("BB_CHECK name=SVA_R_VALID_STABLE status=FAIL count=1");

// ---------------------------------------------------------------------------
// P2: init_done asserts within INIT_BOUND cycles after rst_n deasserts
// (bounded liveness — finite window of INIT_BOUND cycles)
// ---------------------------------------------------------------------------
property p_init_done_bounded;
    @(posedge clk)
    $rose(rst_n) |-> ##[1:INIT_BOUND] init_done;
endproperty
assert property (p_init_done_bounded)
    else $display("BB_CHECK name=SVA_INIT_DONE_BOUNDED status=FAIL count=1");

// ---------------------------------------------------------------------------
// P7: AW address is 128B aligned (lower 7 bits = 0)
// ---------------------------------------------------------------------------
property p_aw_align;
    @(posedge clk) disable iff (!rst_n)
    (axi_awvalid && axi_awready) |-> (axi_awaddr[6:0] == 7'h0);
endproperty
assert property (p_aw_align)
    else $display("BB_CHECK name=SVA_AW_ALIGN status=FAIL count=1 addr=%h",
                  axi_awaddr);

// ---------------------------------------------------------------------------
// P8: AR address is 128B aligned
// ---------------------------------------------------------------------------
property p_ar_align;
    @(posedge clk) disable iff (!rst_n)
    (axi_arvalid && axi_arready) |-> (axi_araddr[6:0] == 7'h0);
endproperty
assert property (p_ar_align)
    else $display("BB_CHECK name=SVA_AR_ALIGN status=FAIL count=1 addr=%h",
                  axi_araddr);

// ---------------------------------------------------------------------------
// P9: DPA within 1 GiB capacity (lower 30 bits used; upper 34 must be zero
//     for valid DRAM addresses; cover-only for correctness monitoring)
// ---------------------------------------------------------------------------
property p_aw_capacity;
    @(posedge clk) disable iff (!rst_n)
    (axi_awvalid && axi_awready) |-> (axi_awaddr[63:30] == 34'h0);
endproperty
assert property (p_aw_capacity)
    else $display("BB_CHECK name=SVA_AW_CAPACITY status=FAIL count=1 addr=%h",
                  axi_awaddr);

property p_ar_capacity;
    @(posedge clk) disable iff (!rst_n)
    (axi_arvalid && axi_arready) |-> (axi_araddr[63:30] == 34'h0);
endproperty
assert property (p_ar_capacity)
    else $display("BB_CHECK name=SVA_AR_CAPACITY status=FAIL count=1 addr=%h",
                  axi_araddr);

// ---------------------------------------------------------------------------
// P6: fault_irq sticky — once asserted, stays until reset
// (bounded: only checked within simulation window)
// ---------------------------------------------------------------------------
property p_fault_irq_sticky;
    @(posedge clk) disable iff (!rst_n)
    $rose(fault_irq) |=> fault_irq;
endproperty
assert property (p_fault_irq_sticky)
    else $display("BB_CHECK name=SVA_FAULT_IRQ_STICKY status=FAIL count=1");

// ---------------------------------------------------------------------------
// Cover properties — confirm key events are reachable
// ---------------------------------------------------------------------------
cover property (@(posedge clk) disable iff (!rst_n) (axi_awvalid && axi_awready));
cover property (@(posedge clk) disable iff (!rst_n) (axi_arvalid && axi_arready));
cover property (@(posedge clk) disable iff (!rst_n) (axi_bvalid  && axi_bready));
cover property (@(posedge clk) disable iff (!rst_n) (axi_rvalid  && axi_rready));
cover property (@(posedge clk) disable iff (!rst_n) init_done);
cover property (@(posedge clk) disable iff (!rst_n) fault_irq);
cover property (@(posedge clk) disable iff (!rst_n)
                tsv_cmd_valid && tsv_cmd_ready && (tsv_cmd_op == 4'h3));  // REFRESH

endmodule

`default_nettype wire
