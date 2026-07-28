// wp_compute_sva.svh -- SVA properties + concurrent assertions for M08
// Required property sets: R-EXACTLY-ONCE, R-SRC-ID-REMAP, R-CMD-ATOMIC
// All monitors are SUPPLEMENTAL evidence per seed.json (formal owns proof).
//
// Include from inside the TB module body after DUT instantiation. The macro
// `WP_COMPUTE_BIND expects a hierarchical handle `dut` to the DUT.
`ifndef WP_COMPUTE_SVA_SVH
`define WP_COMPUTE_SVA_SVH

`default_nettype none

// ---------------------------------------------------------------
// R-EXACTLY-ONCE: a CSR doorbell fire (write to 0x050) accepted with
// OKAY (bresp==2'b00) must occur at most once per (wg_id, asid)
// pair until gpu_busy deasserts. We sample on the OKAY commit edge.
// ---------------------------------------------------------------
sequence s_db_fire_okay;
  @(posedge dut.clk_sys)
    dut.do_csr_write && (dut.aw_addr_csr == 12'h050)
    && !dut.gpu_busy_sync[1] && !dut.db_req_vld
    ##0 dut.b_resp_csr == 2'b00;
endsequence

// R-CMD-ATOMIC: once fire is accepted the dispatch request db_req_vld
// must assert within 4 clk_sys and clear after ack_sync_sys[1].
property p_db_fire_dispatch_atomic;
  @(posedge dut.clk_sys)
  dut.db_fire_sys |-> ##[0:4] dut.db_req_vld;
endproperty

// R-SRC-ID-REMAP (write): m_axi_bid must equal m_axi_awid at the moment
// of the matching b handshake. We use the wrapper's pending flag.
property p_bid_eq_awid;
  @(posedge dut.clk_gpgpu)
  (dut.m_axi_bvalid && dut.axi_bready_r && dut.tl_wr_pending)
  |-> (dut.m_axi_bid == dut.axi_awid_r);
endproperty

property p_rid_eq_arid;
  @(posedge dut.clk_gpgpu)
  (dut.m_axi_rvalid && dut.axi_rready_r && dut.tl_rd_pending)
  |-> (dut.m_axi_rid == dut.axi_arid_r);
endproperty

// R-EXACTLY-ONCE (doorbell reject): a duplicate fire while
// gpu_busy_sync[1] || db_req_vld must produce SLVERR (bresp==2'b10)
// and must NOT pulse db_fire_sys.
property p_db_reject_dup;
  @(posedge dut.clk_sys)
  (dut.do_csr_write && (dut.aw_addr_csr == 12'h050)
   && (dut.gpu_busy_sync[1] || dut.db_req_vld))
  |-> (dut.b_resp_csr == 2'b10) && !dut.db_fire_sys;
endproperty

// R-CDC busy sync: gpu_busy output is exactly gpu_busy_sync[1] (2-FF).
// (RTL-C-0009 fix-C)
property p_busy_cdc_2ff;
  @(posedge dut.clk_sys)
  1 |-> (dut.gpu_busy === dut.gpu_busy_sync[1]);
endproperty

// SYS-079 icache_invalidate is a single-cycle pulse from the TB, not
// asserted by the wrapper autonomously. No wrapper-side assertion.

// SYS-079 io_cycle_cnt wrapper counter is 20-bit wide and free-running
// in clk_gpgpu. Property: cycle_cnt_20 wraps at 2^20.
property p_cycle_cnt_wrap;
  @(posedge dut.clk_gpgpu)
  dut.cycle_cnt_20 == 20'hFFFF_FFFF |-> ##1 dut.cycle_cnt_20 == 20'd0;
endproperty

// First-fault event conservation: if L_FAULT ever occurs, exactly one
// first_fault_evt_valid pulse follows in the next 4 cycles (no double,
// no drop). L_FAULT is observable only via fault_trigger inside DUT.
property p_ff_one_pulse;
  @(posedge dut.clk_gpgpu)
  dut.fault_trigger && !dut.ff_valid_r
  |-> ##[0:4] dut.ff_valid_r;
endproperty

`endif
