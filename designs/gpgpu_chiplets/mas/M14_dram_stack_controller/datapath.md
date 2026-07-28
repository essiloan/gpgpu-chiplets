---
title: "M14 dram_stack_controller — Datapath"
module_id: M14
status: complete
revision: "mas-v4-g3-fix-round-c1-2026-07-12-8w-capacity-contract"
---

# M14 dram_stack_controller — Datapath

## 1. Pipeline / latency
- Row-hit: ~4 cycles (activate cached, read/write, precharge-skipped).
- Row-miss: ~48 cycles (precharge + activate + read/write + precharge) per SYS-062.
- Refresh overhead: 32 cycles per refresh command, scheduled per-bank at 7.8 µs intervals.
- ECC: 1 cycle encode/check per 128-bit slice (8 slices parallel for 1024-bit).
- Write-completion latency: AW + W-beats accepted → TSV cmd issued → wr_rsp observed → AXI B emitted. Best-case ≈ 6-8 cycles (row-hit) / ≈ 50 cycles (row-miss) from AW acceptance to B emission.

## 2. Critical path
- 1024-bit AXI WDATA → 8× SECDED encode → TSV wdata (1024-bit payload; 128-bit wmask separate; 72-bit check bits computed in M14 and not serialized on TSV — only `ecc_status[15:0]` rides back).
- Scheduler grant + open-row lookup. WPB-05/WPB-06 budgets (1/2 cycle same-domain).
- write_completion FSM: pending-tag scoreboard lookup → AXI B compose (1 cycle); not on the read critical path.
- Thermal monitor: 5 × 8-bit signed comparisons every 1024 cycles; off critical path.

## 3. Queue/buffer ownership
- 32-context scheduler (cbb_credit_scoreboard MaxOutstanding=32).
- 64-bank open-row cache (cbb_sram_1p backing optional).
- ECC syndrome registers per slice (8 slices; CSR-readable).
- Write-completion pending table: up to 8 AW tags, each tracking {tag, aw_addr, wbeat_count, issue_time, state}. **RVB-01**: depth fixed at 8 (FROZEN 8W cap); `w_pending_count` (live occupancy) gates `s_axi_awready` (awready=0 at w_pending_count==8). Each occupied slot drains within WR_RSP_TIMEOUT_CYCLES=4096 (matching wr_rsp → B_EMIT, or timeout → first_fault + slot reclamation), so 8W-full backpressure is bounded and cannot deadlock.

## 4. CDC FIFO params
- None inside M14 (clk_mem only; status CDC to clk_sys via CDC-05 in M02/cbb_sync_2ff sticky-event).

## 5. CBB instances
- cbb_secded_codec @ cbb/rtl/memory/cbb_secded_codec.sv × 8 slices (DataWidth=128 each)
- cbb_credit_scoreboard @ cbb/rtl/gpgpu_chiplets_cbb.sv (MaxOutstanding=32)
- cbb_round_robin_arbiter @ cbb/rtl/gpgpu_chiplets_cbb.sv (RR + bounded FP override)
- cbb_sram_1p @ cbb/rtl/memory/cbb_sram_1p.sv (open-row cache backing, optional)

## 6. TSV bundle composition (1228 out + 1114 in = 2342 total)
- controller→blackbox (1228): cmd[16] + cmd_tag[8] + addr[48] + cmd_valid[1] + wdata[1024] + wmask[128] + wvalid[1] + rready[1] + wr_rsp_ready[1] = 1228.
- blackbox→controller (1114): cmd_ready[1] + wready[1] + rdata[1024] + rdata_tag[8] + rvalid[1] + rresp[2] + rpoison[1] + ecc_status[16] + bist_repair_status[8] + thermal[40] + wr_rsp_valid[1] + wr_rsp_tag[8] + wr_rsp_code[2] + wr_rsp_poison[1] = 1114.
- clk_mem register-slice at the M14↔M15 boundary: ~2342 FFs of pipeline buffering for DRAM-side timing closure + feedthrough isolation (M-10 PPA delta).

## 7. Data/control/test: data plane + RAS status + write-completion scoreboard.

## First-fault leg envelope register (C3H F-01/F-03/F-05)
- `first_fault_env_q` — a hold register carrying the 168-bit first-fault envelope {event_epoch[15:0], launch_sequence=0, fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause=0} presented on the M14 producer leg toward the M05 aggregator.
- Loaded ATOMICALLY on the fault-detection cycle (single write-enable): all fields captured together, no partial/back-filled update. `event_epoch` is stamped from `current_epoch_i[15:0]` sampled that same cycle (F-03 real epoch source).
- Held stable (bit-frozen) while `first_fault_valid_o` is high, until `first_fault_ack_i` from the M05 LEG_MEM sub-aggregator (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4); at most one un-ACKed event outstanding.
- Crosses clk_mem→clk_sys via the existing CDC-05 req/ack mailbox (stable-while-valid; no multi-bit 2FF of the raw fields).
