// =============================================================================
// WP-LINK / tb_m11_failclosed.sv  (VB-04 WPLINK-M10 rework, run-1784845705)
// DUT: hipi_endpoint (M11) — RTL-C-0030@d-8478cb3714cf2f8552f952ca
//                             (SEALED READ-ONLY, carried forward from predecessor)
//
// Scope (ARCH-R-0002 PARTIAL): M11 9-state lifecycle FSM, CRC9 LFSR shape,
// PAIF 768b framing idle, fail-closed policy, first-fault 168b envelope on
// crc_err_thresh_hit / retrain_thresh_hit, SYS-076 provenance (M11->M01).
// NOT in scope: Flit/ARQ/PHY field layout, OPERATIONAL traffic (DUT stubs it).
//
// Carried forward verbatim from run-1784833792 except:
//   * verdict literal lower-cased ("pass"/"fail") for VB-08 parser robustness
//     (the harness BB_TEST_END verdict regex is case-sensitive; the formal
//      cross-ref to canonical M11_FAIL_CLOSED property is preserved).
//
// Methodology: directed_sva_scoreboard_no_uvm. Markers only.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m11_failclosed;

  // ---- Clock/reset (async 500 MHz hipi domain per profile; TB uses 2.0 ns) --
  logic clk_hipi;
  logic rst_hipi_n;

  initial clk_hipi = 1'b0;
  always #1.0 clk_hipi = ~clk_hipi;   // 500 MHz nominal

  // ---- DUT signals ---------------------------------------------------------
  logic [767:0] paif_tx_data;
  logic         paif_tx_valid;
  logic         paif_tx_ready;
  logic [767:0] paif_rx_data;
  logic         paif_rx_valid;
  logic         paif_rx_ready;
  logic         sideband_tx;
  logic         sideband_rx;

  // AXI4 mem (M12-facing) — DUT ties to zero under fail-closed; observe idle
  wire  [125:0]  m_axi_mem_aw;
  wire           m_axi_mem_aw_valid;
  logic          m_axi_mem_aw_ready = 1'b1;
  wire  [1177:0] m_axi_mem_w;
  wire           m_axi_mem_w_valid;
  logic          m_axi_mem_w_ready = 1'b1;
  logic  [34:0]  m_axi_mem_b = '0;
  logic          m_axi_mem_b_valid = 1'b0;
  wire           m_axi_mem_b_ready;
  wire  [125:0]  m_axi_mem_ar;
  wire           m_axi_mem_ar_valid;
  logic          m_axi_mem_ar_ready = 1'b1;
  logic [1059:0] m_axi_mem_r = '0;
  logic          m_axi_mem_r_valid = 1'b0;
  wire           m_axi_mem_r_ready;

  // AXI4-Lite ctrl (M13-facing) — DUT ties to zero; observe idle
  wire  [66:0]   m_axil_ctrl_aw;
  wire           m_axil_ctrl_aw_valid;
  logic          m_axil_ctrl_aw_ready = 1'b1;
  wire  [35:0]   m_axil_ctrl_w;
  wire           m_axil_ctrl_w_valid;
  logic          m_axil_ctrl_w_ready = 1'b1;
  logic  [1:0]   m_axil_ctrl_b = 2'b00;
  logic          m_axil_ctrl_b_valid = 1'b0;
  wire           m_axil_ctrl_b_ready;
  wire  [66:0]   m_axil_ctrl_ar;
  wire           m_axil_ctrl_ar_valid;
  logic          m_axil_ctrl_ar_ready = 1'b1;
  logic  [33:0]  m_axil_ctrl_r = '0;
  logic          m_axil_ctrl_r_valid = 1'b0;
  wire           m_axil_ctrl_r_ready;

  // First-fault 168b -> M01 u_ff_cdc_hipi
  wire  [167:0] first_fault_evt_payload_o;
  wire          first_fault_evt_valid_o;
  logic         first_fault_evt_ack_i = 1'b0;

  logic [15:0]  event_epoch_i = 16'hABCD;
  wire  [3:0]   link_state_o;
  wire  [63:0]  link_status_snapshot_o;
  wire          fail_closed_paif_field_layout;

  // ---- DUT instantiation ---------------------------------------------------
  hipi_endpoint #(
    .DUT_PARTIAL_IMPLEMENTATION(1'b1)
  ) dut (
    .clk_hipi(clk_hipi),
    .rst_hipi_n(rst_hipi_n),
    .paif_tx_data(paif_tx_data),
    .paif_tx_valid(paif_tx_valid),
    .paif_tx_ready(paif_tx_ready),
    .paif_rx_data(paif_rx_data),
    .paif_rx_valid(paif_rx_valid),
    .paif_rx_ready(paif_rx_ready),
    .sideband_tx(sideband_tx),
    .sideband_rx(sideband_rx),
    .m_axi_mem_aw(m_axi_mem_aw),
    .m_axi_mem_aw_valid(m_axi_mem_aw_valid),
    .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
    .m_axi_mem_w(m_axi_mem_w),
    .m_axi_mem_w_valid(m_axi_mem_w_valid),
    .m_axi_mem_w_ready(m_axi_mem_w_ready),
    .m_axi_mem_b(m_axi_mem_b),
    .m_axi_mem_b_valid(m_axi_mem_b_valid),
    .m_axi_mem_b_ready(m_axi_mem_b_ready),
    .m_axi_mem_ar(m_axi_mem_ar),
    .m_axi_mem_ar_valid(m_axi_mem_ar_valid),
    .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
    .m_axi_mem_r(m_axi_mem_r),
    .m_axi_mem_r_valid(m_axi_mem_r_valid),
    .m_axi_mem_r_ready(m_axi_mem_r_ready),
    .m_axil_ctrl_aw(m_axil_ctrl_aw),
    .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid),
    .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
    .m_axil_ctrl_w(m_axil_ctrl_w),
    .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid),
    .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
    .m_axil_ctrl_b(m_axil_ctrl_b),
    .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid),
    .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
    .m_axil_ctrl_ar(m_axil_ctrl_ar),
    .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid),
    .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
    .m_axil_ctrl_r(m_axil_ctrl_r),
    .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid),
    .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o(first_fault_evt_valid_o),
    .first_fault_evt_ack_i(first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .link_state_o(link_state_o),
    .link_status_snapshot_o(link_status_snapshot_o),
    .fail_closed_paif_field_layout(fail_closed_paif_field_layout)
  );

  // ---- Marker protocol helpers --------------------------------------------
  integer errors  = 0;
  integer warns   = 0;
  integer checks  = 0;
  localparam string TEST_ID = "WPLINK-M11-FAILCLOSED";

  task automatic chk(input string name, input logic cond);
    begin
      checks = checks + 1;
      if (cond) $display("BB_CHECK name=%s status=PASS count=%0d", name, checks);
      else begin
        errors = errors + 1;
        $display("BB_CHECK name=%s status=FAIL count=%0d", name, checks);
      end
    end
  endtask

  // ---- 9-state FSM encodings (mirrored from DUT, observation-only) --------
  localparam logic [3:0] ST_RESET=4'd0, ST_SIDEBAND_ALIVE=4'd1, ST_LINK_PROFILE_CHK=4'd2,
                         ST_TRAINING=4'd3, ST_U0_MGMT_SERVICE=4'd4, ST_SW_COMPAT_CHECK=4'd5,
                         ST_READY=4'd6, ST_RETRAIN=4'd7, ST_FATAL=4'd8;

  // =========================================================================
  // SVA: fail-closed invariants (continuous, observed on real DUT outputs).
  // These SVA double as the dynamic cross-reference for the canonical formal
  // must_prove property M11_FAIL_CLOSED (formal_partition: M11_FAIL_CLOSED).
  //
  // VERILATOR 5.050 --timing SVA parser note (SCOPE-FIX 2026-07-25,
  // run-1784956044): an inline `disable iff (!rst_hipi_n)` followed by a
  // newline-then-property triggers internal error V3Localize.cpp:203
  // (AstVarRef not under function). The supported form is to pre-compute the
  // disable condition into a single `logic` identifier and reference the
  // bare identifier inside `disable iff (...)`. This is the same workaround
  // already in use in tb_m13_cdc_b2b.sv / tb_m13_mutation_srcidle.sv.
  // =========================================================================
  logic sva_disable_m11;
  assign sva_disable_m11 = (!rst_hipi_n);

  // Precomputed property expressions (V3Localize.cpp:203 workaround, see header).
  logic sva_not_ready;
  assign sva_not_ready = (link_state_o != ST_READY);
  logic sva_paif_tx_idle;
  assign sva_paif_tx_idle = (!paif_tx_valid);
  logic sva_axi_mem_idle;
  assign sva_axi_mem_idle = (!m_axi_mem_aw_valid && !m_axi_mem_w_valid &&
                             !m_axi_mem_ar_valid);
  logic sva_axil_ctrl_idle;
  assign sva_axil_ctrl_idle = (!m_axil_ctrl_aw_valid && !m_axil_ctrl_w_valid &&
                               !m_axil_ctrl_ar_valid);
  // For implications, encode the full consequent as a single boolean.
  logic sva_ff_provenance_ok;
  assign sva_ff_provenance_ok = (!first_fault_evt_valid_o) ||
                                ((first_fault_evt_payload_o[111:104] == 8'hFB) &&
                                 (first_fault_evt_payload_o[167:152] == event_epoch_i));
  logic sva_ff_code_ok;
  assign sva_ff_code_ok = (!first_fault_evt_valid_o) ||
                         (first_fault_evt_payload_o[119:112] inside {8'h11, 8'h21});

  a_never_ready : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                 sva_not_ready)
  else begin $display("BB_CHECK name=SVA_NEVER_READY status=FAIL"); errors=errors+1; end

  a_paif_tx_idle : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                  sva_paif_tx_idle)
  else begin $display("BB_CHECK name=SVA_PAIF_TX_IDLE status=FAIL"); errors=errors+1; end

  a_axi_mem_idle : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                  sva_axi_mem_idle)
  else begin $display("BB_CHECK name=SVA_AXI_MEM_IDLE status=FAIL"); errors=errors+1; end

  a_axil_ctrl_idle : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                   sva_axil_ctrl_idle)
  else begin $display("BB_CHECK name=SVA_AXIL_CTRL_IDLE status=FAIL"); errors=errors+1; end

  a_ff_reqid_hipi : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                   sva_ff_provenance_ok)
  else begin $display("BB_CHECK name=SVA_FF_PROVENANCE status=FAIL"); errors=errors+1; end

  a_ff_code_owned : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                   sva_ff_code_ok)
  else begin $display("BB_CHECK name=SVA_FF_CODE_OWNED status=FAIL"); errors=errors+1; end

  // a_leaves_reset uses a temporal ##[1:2] — encoded as a 2-cycle-deep shift
  // sampled into bare identifiers so the assert property body references only
  // bare logic. The property holds if at either of the next two posedges the
  // state was non-RESET. The final disjunction is precomputed into a single
  // identifier so the property body is a bare identifier (V3Localize workaround
  // extends to `||` in the property body).
  logic sva_left_reset_p1, sva_left_reset_p2, sva_left_reset_ok;
  always_ff @(posedge clk_hipi) begin
    if (sva_disable_m11) begin
      sva_left_reset_p1 <= 1'b1;  // vacuous during reset
      sva_left_reset_p2 <= 1'b1;
    end else begin
      sva_left_reset_p1 <= (link_state_o != ST_RESET);
      sva_left_reset_p2 <= sva_left_reset_p1;
    end
  end
  assign sva_left_reset_ok = (sva_left_reset_p1 || sva_left_reset_p2);
  a_leaves_reset : assert property (@(posedge clk_hipi) disable iff (sva_disable_m11)
                   sva_left_reset_ok)
  else begin $display("BB_CHECK name=SVA_LEAVES_RESET status=FAIL"); errors=errors+1; end

  // ---- Coverage (functional bins, observed) -------------------------------
  covergroup cg_m11 @(posedge clk_hipi);
    option.per_instance = 1;
    cp_state : coverpoint link_state_o {
      bins reset   = {ST_RESET};
      bins sb      = {ST_SIDEBAND_ALIVE};
      bins prof    = {ST_LINK_PROFILE_CHK};
      bins train   = {ST_TRAINING};
      bins u0      = {ST_U0_MGMT_SERVICE};
      bins swc     = {ST_SW_COMPAT_CHECK};
      bins ready   = {ST_READY};       // expected UNCOVERED under fail-closed
      bins retrain = {ST_RETRAIN};
      bins fatal   = {ST_FATAL};
    }
    cp_failclosed : coverpoint fail_closed_paif_field_layout {
      bins asserted = {1'b1};
    }
    cp_ff_valid : coverpoint first_fault_evt_valid_o {
      bins asserted = {1'b1};
      bins idle     = {1'b0};
    }
  endgroup
  cg_m11 cg_inst = new();

  // =========================================================================
  // Stimulus — directed, deterministic, finite.
  // M11 crc9_rx_error is tied to 0 and arq counters are stubbed under the
  // PARTIAL contract, so under pure no-fault-injection stimulus the
  // threshold-driven first-fault envelope will NOT fire on its own. We verify
  // the fail-closed + idle invariants + steady-state envelope idle.
  // Threshold-driven envelope emission is exercised in tb_m11_force.sv.
  // =========================================================================
  initial begin
    rst_hipi_n = 1'b0;
    paif_tx_ready = 1'b1;
    paif_rx_valid = 1'b0;
    paif_rx_data  = '0;
    sideband_rx   = 1'b1;
    repeat (4) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;

    $display("BB_TEST_BEGIN test_id=%s seed=1 candidate=RTL-C-0031", TEST_ID);

    // --- Steady-state fail-closed observation window -----------------------
    repeat (200) @(posedge clk_hipi);

    chk("FAIL_CLOSED_PIN_ASSERTED", fail_closed_paif_field_layout === 1'b1);
    chk("FSM_NEVER_REACHED_READY",  link_state_o != ST_READY);
    chk("FSM_LEFT_RESET",           link_state_o != ST_RESET);
    chk("PAIF_TX_IDLE",             paif_tx_valid === 1'b0);
    chk("PAIF_TX_DATA_ZERO",        paif_tx_data === 768'h0);
    chk("PAIF_RX_READY_CLOSED",     paif_rx_ready === 1'b0);
    chk("AXI_MEM_AW_IDLE",          m_axi_mem_aw_valid === 1'b0);
    chk("AXI_MEM_W_IDLE",           m_axi_mem_w_valid === 1'b0);
    chk("AXI_MEM_AR_IDLE",          m_axi_mem_ar_valid === 1'b0);
    chk("AXIL_CTRL_AW_IDLE",        m_axil_ctrl_aw_valid === 1'b0);
    chk("AXIL_CTRL_W_IDLE",         m_axil_ctrl_w_valid === 1'b0);
    chk("AXIL_CTRL_AR_IDLE",        m_axil_ctrl_ar_valid === 1'b0);
    chk("SIDEBAND_TX_IDLE_HIGH",    sideband_tx === 1'b1);

    // --- First-fault envelope steady-state: must NOT spuriously fire --------
    chk("FF_VALID_IDLE_NO_FAULT",   first_fault_evt_valid_o === 1'b0);
    chk("FF_NO_SPURIOUS_PROVENANCE", first_fault_evt_valid_o === 1'b0);

    // --- Mutate epoch mid-run to confirm idle envelope does not latch it ----
    event_epoch_i = 16'h0123;
    repeat (20) @(posedge clk_hipi);
    chk("FF_IDLE_UNDER_EPOCH_CHANGE", first_fault_evt_valid_o === 1'b0);
    event_epoch_i = 16'hABCD;

    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             (errors==0) ? "pass" : "fail", errors, warns, $time);
    if (errors != 0) $finish(1);
    $finish(0);
  end

  // ---- Watchdog: finite, 20 us hard cap ------------------------------------
  initial begin
    #20000;
    $display("BB_CHECK name=WATCHDOG status=FAIL count=0");
    $display("BB_TEST_END verdict=fail errors=99 warnings=0 sim_time_fs=%0d", $time);
    $finish(2);
  end

endmodule
`default_nettype wire
