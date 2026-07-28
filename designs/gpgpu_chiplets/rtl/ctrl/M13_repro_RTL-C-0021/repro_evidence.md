# Independent M13 defect reproduction — coordinator pre-edit (live disk)

Date: 2026-07-21
Source file: designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
SHA256 (live, pre-edit): cbbdba65e5ff7f3f3da69d2e273899dafca8ae6552f14ce9ff1905cd97d49654
Lines: 408

## DEFECT-1 — CRITICAL — M13-MAILBOX-ONESHOT (independently re-derived)

Module `cbb_req_ack_sync` (req mailbox 120-bit AND rsp mailbox 51-bit both use it).

Source-side toggle (L43-51):
```
always_ff @(posedge src_clk or negedge src_rst_n) begin
  if (!src_rst_n) begin toggle_src <= 1'b0; data_latch <= {WIDTH{1'b0}}; end
  else if (src_valid && src_ack) begin
    // do nothing – already acked
  end else if (src_valid && !toggle_src) begin
    toggle_src <= ~toggle_src;
    data_latch <= src_data;
  end
end
```
- After reset toggle_src=0. First src_valid=1 → toggle_src flips 0→1.
- There is NO path that flips toggle_src back to 0. The `src_valid && src_ack`
  branch is a "do nothing". So after the first transaction toggle_src saturates at 1.

Destination edge-detect (L63):
`data_valid_dst <= (toggle_dst_sync[SYNC_STAGES-1] != toggle_dst_prev);`
- Only fires on a *change* of the synced toggle. Since toggle_src changes only
  once (0→1), data_valid_dst is asserted for exactly one dst_clk cycle for the
  entire lifetime of the design.

Consequence: the mailbox delivers EXACTLY ONE transaction to the destination,
then can never re-arm. The req mailbox (hipi→sys) AND the rsp mailbox (sys→hipi)
both one-shot. So the AXI-Lite control plane completes the first transaction
and PERMANENTLY HANGS from the 2nd onward.

Deterministic trace (re-derived from source):
- t0: src_valid=1, src_ack=0, toggle_src=0 → fires toggle_src<=1, data_latch<=data.
- t_sync: dst sees toggle_dst_sync go 0→1 after 2 FFs → data_valid_dst=1 for 1 cycle.
- dst_ack arrives → toggle_ack flips 0→1.
- ack syncs back to src (toggle_ack_src_sync[1]=1) → src_ack=1 from then on.
- Any subsequent src_valid: `src_valid && src_ack`=true branch → "do nothing".
  toggle_src stays at 1. data_latch frozen. dst edge-detect silent.
- The src can NEVER send a 2nd transaction.

## DEFECT-2 — HIGH — M13-INFLIGHT-NO-EXIT (independently re-derived)

Main FSM (L197-239). MS_INFLIGHT (L226-236):
```
MS_INFLIGHT: begin
  drain_abort_count <= drain_abort_count + 6'd1;
  if (drain_abort_count >= 6'd32) begin
    drain_abort_count <= 6'd0;
    mstate            <= MS_IDLE; // abort + first-fault
  end
  // Normal completion handled by rsp_received (see below)
end
```
- Only exit path from MS_INFLIGHT is `drain_abort_count >= 32` (timeout/FATAL).
- L333 computes `rsp_received_hipi = rsp_valid_hipi && (s_axil_b_ready || s_axil_r_ready)`
  but NOTHING in the FSM reads it; L334-337 comment admits this.
- So a normal AXI-Lite transaction does NOT cause MS_INFLIGHT to exit. It only
  exits via the 32-cycle drain-abort FATAL. Every transaction is force-aborted,
  the FSM spends 32 clk_hipi idle cycles per txn, and first-fault is raised
  spuriously.

Fix scope (for implementer): BOTH defects live entirely in
`designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv`. Frozen core, M14/M15,
ARCH/PRD/MAS, coverage policy, and .claude/** must remain byte-identical.
