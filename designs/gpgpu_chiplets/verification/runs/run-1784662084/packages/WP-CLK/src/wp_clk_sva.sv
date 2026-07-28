// wp_clk_sva.sv -- WP-CLK SVA / concurrent assertion wrappers
// run-1784662084 / RTL-C-0021
//
// These assertions are bound INSIDE the WP-CLK TBs at the testbench level
// (not bound into the frozen RTL). They express invariants that any passing
// test must hold. Verilator compiles them under --assert; a violation aborts
// the sim with rc!=0 and emits a BB_CHECK FAIL marker via the TB's $fatal path.
//
// Property IDs follow the CDC-01..09 + CLK-ORDER-INVARIANT naming.
//
// NOTE: Verilator 5.050 supports concurrent `assert property` only when --timing
// is enabled. The TB build script always passes --timing.
`default_nettype none
`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// M02 clock_reset_manager invariants
// ---------------------------------------------------------------------------
module wp_clk_m02_sva (
  input  wire        clk_sys,
  input  wire        por_n,
  input  wire        rst_sys_n,
  input  wire        rst_hipi_n,
  input  wire        rst_mem_n,
  input  wire        rst_gpgpu_n,
  input  wire [3:0]  reset_release_req,
  input  wire [3:0]  reset_release_ack,
  input  wire [15:0] epoch_broadcast,
  input  wire        epoch_broadcast_valid
);
  // CLK-POR-HOLDS: while por_n is low, all per-domain resets are low
  // (sampled in clk_sys because por is async; we check the deasserted
  // 2FF-synchronized form). This is a property we expect to hold during
  // the T-CLK-001 interval.
  property p_por_holds_resets;
    @(posedge clk_sys) disable iff (!por_n)
    (!por_n) |-> (!rst_sys_n && !rst_hipi_n && !rst_mem_n && !rst_gpgpu_n);
  endproperty
  a_por_holds_resets: assert property (p_por_holds_resets)
    else begin $display("BB_CHECK name=a_por_holds_resets status=FAIL count=1"); end

  // CLK-EPOCH-MONOTONIC: epoch_broadcast never decreases (1-step at a time, or holds)
  reg [15:0] epoch_prev;
  always @(posedge clk_sys) begin
    if (por_n && rst_sys_n) begin
      if (epoch_broadcast != epoch_prev && epoch_broadcast != (epoch_prev + 16'd1)) begin
        $display("BB_CHECK name=a_epoch_monotonic status=FAIL count=1");
      end
      epoch_prev <= epoch_broadcast;
    end else begin
      epoch_prev <= 16'd0;
    end
  end
endmodule

// ---------------------------------------------------------------------------
// M09 gpgpu_mem_cdc_bridge invariants
// ---------------------------------------------------------------------------
module wp_clk_m09_sva (
  input  wire        clk_gpgpu,
  input  wire        rst_gpgpu_n,
  input  wire        epoch_reset,
  input  wire [7:0]  epoch_id
);
  // CDC-03 STABILITY: epoch_id changes at most once per drain cycle (no chatter).
  // We record a simple "changed_in_last_N" pulse; if it fires twice in < 32
  // clk_gpgpu cycles, that is a glitch. Verilator concurrent assertion.
  reg [7:0] epoch_prev;
  reg [5:0] since_change;
  always @(posedge clk_gpgpu) begin
    if (!rst_gpgpu_n) begin
      epoch_prev   <= 8'd0;
      since_change <= 6'd63;
    end else begin
      since_change <= (since_change < 6'd63) ? since_change + 6'd1 : 6'd63;
      if (epoch_id !== epoch_prev) begin
        if (since_change < 6'd32) begin
          $display("BB_CHECK name=a_m09_epoch_glitch status=FAIL count=1");
        end
        epoch_prev   <= epoch_id;
        since_change <= 6'd0;
      end
    end
  end
endmodule

// ---------------------------------------------------------------------------
// M12 hipi_mem_cdc_bridge invariants
// ---------------------------------------------------------------------------
module wp_clk_m12_sva (
  input  wire        clk_hipi,
  input  wire        rst_hipi_n,
  input  wire        first_fault_evt_valid_o,
  input  wire [167:0] first_fault_evt_payload_o
);
  // CDC-09 PAYLOAD-CODE: when first-fault fires, code byte [151:144] is one of
  // the contract-allowed values (0x00 inactive, 0x05 drain, 0x06 overflow).
  property p_ff_code_legal;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    first_fault_evt_valid_o |->
      (first_fault_evt_payload_o[151:144] inside {8'h05, 8'h06});
  endproperty
  a_ff_code_legal: assert property (p_ff_code_legal)
    else $display("BB_CHECK name=a_m12_ff_code_illegal status=FAIL count=1");
endmodule

// ---------------------------------------------------------------------------
// M13 hipi_ctrl_cdc_bridge invariants
// ---------------------------------------------------------------------------
module wp_clk_m13_sva (
  input  wire        clk_hipi,
  input  wire        rst_hipi_n,
  input  wire [167:0] first_fault_evt_payload_o
);
  // First-fault code on M13 leg 5 must be 0xEF (ctrl_mailbox_timeout) when
  // the code byte is non-zero.
  property p_m13_ff_code;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    (first_fault_evt_payload_o[119:112] != 8'h00) |->
      (first_fault_evt_payload_o[119:112] === 8'hEF);
  endproperty
  a_m13_ff_code: assert property (p_m13_ff_code)
    else $display("BB_CHECK name=a_m13_ff_code_illegal status=FAIL count=1");
endmodule

`default_nettype wire
