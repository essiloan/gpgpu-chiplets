// dram_control_projection_miter.sv  (VERIFICATION-OWNED)
// Original-vs-abstract CONTROL-PROJECTION miter for the M15 storage-data abstraction.
//
// Obligation (run-1784211569 abstraction round, authorized item 6):
//   On a REDUCED precise storage instance, prove that the abstract M15
//   (dram_stack_blackbox_abs) and the precise M15 (dram_stack_blackbox), fed the SAME
//   legal inputs, produce BIT-IDENTICAL observable CONTROL-PROJECTION traces for
//   READY/FAILED/refresh/handshake and all property-referenced control state — for ANY
//   value of the abstract read-data cutpoint (abs_rdata_free/abs_rcheck_free left FREE).
//
// Reduction: both instances use SPARSE_DEPTH=4 (parameter override in the harness only;
//   the sealed RTL text and its default 256 are unchanged). LAT_PIPE_DEPTH is a fixed
//   localparam in the RTL and is NOT reduced, so the handshake/latency control logic is
//   exercised at full width. Storage DATA content is the only thing that shrinks.
//
// If EQUIV holds for all free read data, the storage-data content is provably outside the
// control projection => the abstraction is a sound control-equivalent over-approximation.
`default_nettype none
`timescale 1ns/1ps

module dram_control_projection_miter;

  localparam int unsigned RD = 4;  // reduced sparse depth for the precise golden instance

  reg clk_mem, rst_mem_n;

  // Shared legal inputs driven to BOTH instances
  reg         cmd_valid;
  reg [3:0]   cmd_op;
  reg [1:0]   cmd_layer;
  reg         cmd_group;
  reg [9:0]   cmd_row;
  reg [9:0]   cmd_column;
  reg [7:0]   cmd_bank_en;
  reg [7:0]   cmd_tag;
  reg [3:0]   cmd_epoch;
  reg [1023:0] wdata;
  reg [127:0]  wmask;
  reg [71:0]   wcheck;

  // Free symbolic read payload for the ABSTRACT instance (the cutpoint under test)
  reg [1023:0] abs_rdata_free;
  reg [71:0]   abs_rcheck_free;

  // ---- precise (golden) M15 outputs ----
  wire        c_cmd_ready;
  wire [1023:0] c_rdata; wire [71:0] c_rcheck; wire c_rvalid; wire [7:0] c_rtag;
  wire        c_status_valid; wire [7:0] c_status; wire c_temp_warn, c_temp_crit;

  // ---- abstract M15 outputs ----
  wire        a_cmd_ready;
  wire [1023:0] a_rdata; wire [71:0] a_rcheck; wire a_rvalid; wire [7:0] a_rtag;
  wire        a_status_valid; wire [7:0] a_status; wire a_temp_warn, a_temp_crit;

  // Precise (golden) instance — full storage, reduced depth
  dram_stack_blackbox #(.SPARSE_DEPTH(RD)) u_concrete (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .cmd_valid(cmd_valid), .cmd_ready(c_cmd_ready), .cmd_op(cmd_op),
    .cmd_layer(cmd_layer), .cmd_group(cmd_group), .cmd_row(cmd_row),
    .cmd_column(cmd_column), .cmd_bank_en(cmd_bank_en), .cmd_tag(cmd_tag), .cmd_epoch(cmd_epoch),
    .wdata(wdata), .wmask(wmask), .wcheck(wcheck),
    .rdata(c_rdata), .rcheck(c_rcheck), .rvalid(c_rvalid), .rtag(c_rtag),
    .status_valid(c_status_valid), .status(c_status),
    .temp_warn(c_temp_warn), .temp_crit(c_temp_crit)
  );

  // Abstract instance — storage data cut, reduced depth
  dram_stack_blackbox_abs #(.SPARSE_DEPTH(RD)) u_abstract (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .cmd_valid(cmd_valid), .cmd_ready(a_cmd_ready), .cmd_op(cmd_op),
    .cmd_layer(cmd_layer), .cmd_group(cmd_group), .cmd_row(cmd_row),
    .cmd_column(cmd_column), .cmd_bank_en(cmd_bank_en), .cmd_tag(cmd_tag), .cmd_epoch(cmd_epoch),
    .wdata(wdata), .wmask(wmask), .wcheck(wcheck),
    .rdata(a_rdata), .rcheck(a_rcheck), .rvalid(a_rvalid), .rtag(a_rtag),
    .status_valid(a_status_valid), .status(a_status),
    .temp_warn(a_temp_warn), .temp_crit(a_temp_crit),
    .abs_rdata_free(abs_rdata_free), .abs_rcheck_free(abs_rcheck_free)
  );

  // ==========================================================================
  // CONTROL-PROJECTION EQUIVALENCE (must-prove). Data outputs rdata/rcheck are
  // deliberately EXCLUDED (they are the abstracted datapath; expected to differ).
  // Everything below is control/handshake/status/thermal + the two property-
  // referenced M15 internal registers.
  // ==========================================================================
  M_EQ_CMD_READY:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_cmd_ready     == a_cmd_ready);
  M_EQ_RVALID:        assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_rvalid        == a_rvalid);
  M_EQ_RTAG:          assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_rvalid |-> (c_rtag == a_rtag));
  M_EQ_STATUS_VALID:  assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_status_valid  == a_status_valid);
  M_EQ_STATUS:        assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_status        == a_status);
  M_EQ_TEMP_WARN:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_temp_warn     == a_temp_warn);
  M_EQ_TEMP_CRIT:     assert property (@(posedge clk_mem) disable iff (!rst_mem_n) c_temp_crit     == a_temp_crit);
  // Internal control state referenced directly by the two must-prove properties:
  M_EQ_BB_STATE:      assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.bb_state_q              == u_abstract.bb_state_q);
  M_EQ_OVERDUE:       assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.refresh_overdue_count_q == u_abstract.refresh_overdue_count_q);
  M_EQ_UNINIT:        assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.ret_uninit_q            == u_abstract.ret_uninit_q);
  M_EQ_REFRESH_ACT:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.refresh_active_q        == u_abstract.refresh_active_q);
  M_EQ_REFRESH_BLK:   assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.refresh_block_q         == u_abstract.refresh_block_q);
  M_EQ_INIT_CTR:      assert property (@(posedge clk_mem) disable iff (!rst_mem_n) u_concrete.init_ctr_q              == u_abstract.init_ctr_q);

  // Helper lemmas: the RETAINED sparse address bookkeeping is written by identical logic
  // in both instances, so it is pairwise equal cycle-by-cycle. Proving these shallow
  // invariants lets induction close M_EQ_UNINIT / M_EQ_STATUS (whose only inputs are this
  // bookkeeping + the FSM state already proven equal). RD=4 => 4 entries.
  genvar gi;
  generate
    for (gi = 0; gi < RD; gi++) begin : g_store_eq
      M_EQ_STORE_VALID: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
        u_concrete.store_q[gi].valid == u_abstract.store_q[gi].valid);
      M_EQ_STORE_ADDR: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
        u_concrete.store_q[gi].valid |->
          (u_concrete.store_q[gi].layer == u_abstract.store_q[gi].layer &&
           u_concrete.store_q[gi].group == u_abstract.store_q[gi].group &&
           u_concrete.store_q[gi].row   == u_abstract.store_q[gi].row   &&
           u_concrete.store_q[gi].col   == u_abstract.store_q[gi].col));
    end
  endgenerate

  // Latency-pipe equivalence (drives which return fires when — identical logic both sides).
  genvar li;
  generate
    for (li = 0; li < 64; li++) begin : g_lat_eq
      M_EQ_LAT_VALID: assert property (@(posedge clk_mem) disable iff (!rst_mem_n)
        u_concrete.lat_valid_q[li] == u_abstract.lat_valid_q[li]);
    end
  endgenerate

  // Reachability witnesses so the equivalence is non-vacuous.
  MCOV_ABS_READY:  cover property (@(posedge clk_mem) disable iff (!rst_mem_n) u_abstract.bb_state_q == 3'b010);
  MCOV_ABS_RETURN: cover property (@(posedge clk_mem) disable iff (!rst_mem_n) a_rvalid);
  MCOV_ABS_UNINIT: cover property (@(posedge clk_mem) disable iff (!rst_mem_n) u_abstract.ret_uninit_q);

endmodule
`default_nettype wire
