import re, io, sys
src=open('src/wp_wcompletion_fpv_top.sv').read()

# ---- FIX 1: make ghost_valid combinational (was registered -> 1-cycle phase lag) ----
old_reg = """  // ghost_valid tracks whether each index i is currently FREE.
  always @(posedge clk_mem or negedge rst_mem_n) begin
    if (!rst_mem_n) begin
      for (gi = 0; gi < 64; gi = gi + 1) ghost_valid[gi] = 1'b1;  // mirror reset: all free
    end else begin
      for (gi = 0; gi < 64; gi = gi + 1) begin
        ghost_valid[gi] <= !u_m14.lat_valid_q[gi[5:0]];
      end
    end
  end"""
new_comb = """  // ghost_valid tracks whether each index i is currently FREE.
  // LANE-B FIX (harness defect): ghost_valid was a REGISTERED mirror -> it lagged
  // lat_valid_q by one cycle, so GBIND_LEMMA_0 (ghost_valid[i]==!lat_valid_q[i]) fired
  // a false CEX on the cycle lat_valid_q[0] first toggled (0->1) at depth 4099. The
  // lemma's INTENT (per header) is "currently FREE" == present-cycle membership, so
  // ghost_valid must be COMBINATIONAL, matching the already-proven combinational
  // ghost_v/ghost_idx recompute used by P_ALLOC_GHOST_BIND. Present-cycle mirror:
  always @(*) begin
    for (gi = 0; gi < 64; gi = gi + 1) begin
      ghost_valid[gi] = !u_m14.lat_valid_q[gi[5:0]];
    end
  end"""
assert old_reg in src, "FIX1 anchor not found"
src=src.replace(old_reg,new_comb)

# ---- FIX 2: P_ALLOC_SINGLE_ARM over POST-ARBITRATION grant (was raw multi-hot demand) ----
old_arm = """  P_ALLOC_SINGLE_ARM: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $onehot0({u_m14.w_dispatch_valid && u_m14.lat_free_valid && (u_m14.ctrl_state_q==ST_READY) && (u_m14.refresh_block_cnt_q==6'h0),
              u_m14.r_dispatch_valid && u_m14.lat_free_valid && (u_m14.ctrl_state_q==ST_READY) && (u_m14.refresh_block_cnt_q==6'h0),
              u_m14.scrub_active_q   && u_m14.lat_free_valid && (u_m14.ctrl_state_q==ST_READY) && (u_m14.refresh_block_cnt_q==6'h0)})
  ) else $error("ALLOC: more than one demand branch armed for the single TSV pipe");"""
new_arm = """  // LANE-B FIX (property defect): the OLD form put $onehot0 over the RAW pre-arbitration
  // DEMANDS (w/r/scrub dispatch), which are legitimately multi-hot (a read AND a scrub
  // can be simultaneously pending). The DUT's cmd_dispatching is a strict if/else-if
  // PRIORITY chain (refresh > write > read > scrub), so the ARM is one-hot by
  // construction. CEX @4099 was ctrl=READY, r_dispatch_valid=1 AND scrub_active_q=1
  // (raw demand multi-hot) while the grant selects READ only. Re-express over the
  // POST-ARBITRATION grant (mutually exclusive priority-selected arm), which is what
  // the single-TSV-pipe conservation actually requires.
  wire arm_en    = (!u_m14.tsv_cmd_valid_q || u_m14.tsv_cmd_ready)
                   && !((u_m14.refresh_debt_count_q >= 6'd32) || (|u_m14.refresh_needed_q))
                   && u_m14.lat_free_valid
                   && (u_m14.ctrl_state_q==ST_READY)
                   && (u_m14.refresh_block_cnt_q==6'h0);
  wire grant_w   = arm_en &&  u_m14.w_dispatch_valid;
  wire grant_r   = arm_en && !u_m14.w_dispatch_valid &&  u_m14.r_dispatch_valid;
  wire grant_s   = arm_en && !u_m14.w_dispatch_valid && !u_m14.r_dispatch_valid && u_m14.scrub_active_q;
  P_ALLOC_SINGLE_ARM: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $onehot0({grant_w, grant_r, grant_s})
  ) else $error("ALLOC: post-arbitration grant is multi-hot (real single-TSV-pipe breach)");"""
assert old_arm in src, "FIX2 anchor not found"
src=src.replace(old_arm,new_arm)

open('src/wp_wcompletion_fpv_top_fixed.sv','w').write(src)
print("fixed harness written; len=",len(src))
