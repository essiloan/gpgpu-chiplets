---
title: "M08 gpgpu_subsystem_wrapper — Datapath"
module_id: M08
status: complete
revision: "mas-v3-g3-critical-round-a"
---

# M08 gpgpu_subsystem_wrapper — Datapath

## 1. Pipeline / latency
- tl_to_axi: AW→W→B = 3 cycles per write (single-beat); AR→R = 2 cycles per read.
- WPB-01 skid/register at GPU.io_out_a/d_0 → adapter input (1-cycle budget, SYS-055).
- scoreboard alloc/free: 1 cycle.
- doorbell descriptor snapshot: 1 cycle (ARMED entry), 19 CSR fields sampled together.
- ARMED_TIMEOUT: 64 cycles max for io_host_req_ready.
- WATCHDOG_CYCLES: 1_000_000 cycles max for io_host_rsp_valid per wg_id.
- DONE_HOLD_CYCLES: 1024 cycles for cached idempotent result.

## 2. Critical path
- 1024-bit WDATA path from GPU.io_out_a_0_bits_data → AXI WDATA (with WSTRB mapping + WLAST gen).
- source_id scoreboard read+mux: <0.5 ns.
- 19-field descriptor snapshot mux: 32-bit max-per-field, parallel register load (NOT a 19-deep chain).

## 3. Queue/buffer ownership
- source_id_remap_scoreboard: 16-entry, 16-bit raw source (cbb_credit_scoreboard).
- WPB-01 skid: cbb_skid_buffer at GPU.io_out_a/d_0 (Width=1024+16+16+1).
- doorbell launch shadow: 19-field snapshot register (1 cycle deep) + cached DONE result (wg_id + code + inst_cnt).
- watchdog counter: 20-bit (1_000_000 < 2^20).

## 4. CDC FIFO params
- None inside M08 (CDC at clk_gpgpu↔clk_mem is M09; M08 is purely clk_gpgpu).

## 5. Data/control/test summary
- Data: GPU.io_out_a_0 → gpgpu_tl_to_axi_mem_adapter → AXI4 master (1024-bit) → M09 → M10.
- Response: M09/M10 → AXI4 R/B → adapter → GPU.io_out_d_0.
- Control: AXI4-Lite slave (from M07) → gpgpu_cmd_csr_adapter → GPU.io_host_req/rsp (19 descriptor fields + 3 rsp wires).
- Status: io_inst_cnt_0/1 → M05 INST_CNT_0/1; io_cycle_cnt + io_icache_invalidate M08-driven.
- Test: M08 internals scanned; GPU core interior NOT scanned (frozen).

## 6. Epoch datapath (C-09 share)
- `epoch_o[15:0]` is a free-running 16-bit counter on `clk_gpgpu`, reset to 0 on `rst_ni`.
- On every AXI4 request M08 issues (AW or AR), the current `epoch_o` is written into the
  scoreboard entry's sideband (alongside the raw source[15:0]).
- On every AXI4 B/R response, the wrapper reads the stamped epoch from the scoreboard
  and compares to the current `epoch_o`. The check is "stamped_epoch ∈ {current, current-1}"
  (a 1-cycle skew tolerance window).
- Mismatch path: drop the response (do NOT deliver to GPU.io_out_d_0), raise
  `epoch_fault_o=1` → M05 first-fault (fatal). The mismatch typically indicates a
  response arriving after a reset or fence that flushed the scoreboard.

## 7. Doorbell atomicity datapath (B.3 / SYS-053; RB-01 Round C3A 2026-07-12)
- M08 slaves the launch_shadow_window (AXI-Lite slave from M07 slave0). M08 is the SOLE owner of DOORBELL write-decode, the 19-field atomic snapshot, the launch side-effect, AND the DOORBELL BRESP.
- The doorbell pulse `doorbell_commit_pulse` is **M08-INTERNAL** — derived from M08's own write-decode of `DOORBELL.commit` (the C2 `doorbell_commit_req_i` M05→M08 input is WITHDRAWN; M05 is not in the doorbell path). The 19 CSR fields are loaded into the snapshot register on the cycle `doorbell_commit_pulse=1`.
- A single-cycle write-enable gate ensures all 19 fields latch simultaneously; there is no
  per-field enable that could tear the descriptor.
- The snapshot register feeds the 19 `io_host_req_bits_*` output drivers directly (no
  post-snapshot mutation path exists). CSR writes during LAUNCHED are SLVERR-rejected
  before reaching the snapshot.
- The duplicate-doorbell FSM's `LAUNCHED` and `DONE` states gate `doorbell_commit_pulse` from
  re-asserting `io_host_req_valid` — there is NO combinational path from `doorbell_commit_pulse`
  to `io_host_req_valid`.

## 7a. M08→M05 completion mailbox SENDER (RB-02/RB-05 Round C3A; clk_gpgpu→clk_sys req/ack)
M08 is the source of two event classes to M05, each via a req/ack pulse-stretch mailbox (M08 holds req HIGH + payload stable until M05 asserts ack; NO multi-bit 2FF):
- **launch_accept_event**: fired when M08's doorbell FSM accepts a launch (IDLE→ARMED→LAUNCHED on `doorbell_commit_pulse` + descriptor_complete + novel-seq + OPERATIONAL). Payload `{launch_sequence[31:0]}` (the active launch from the dupdb FSM). Consumed by M05 → BUFFER_OWNERSHIP→DEVICE_OWNED.
- **completion_event**: fired when M08 observes `io_host_rsp_valid` (a workgroup finished). Payload `{launch_sequence[31:0], completion_sequence[31:0] (= io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id), completion_code[7:0] (M08-derived: 0x00 normal / 0x01 watchdog-timeout / 0x02 aborted), inst_cnt_0[31:0] (= io_inst_cnt_0 snapshot), inst_cnt_1[31:0] (= io_inst_cnt_1 snapshot), cycle_cnt[31:0] (M08 free-run cycle counter, zero-extended 20→32, snapshot)}`. All sources are real (frozen GPU outputs or M08-internal); RESULT_BYTES is NOT in the bundle (host-managed sw=rw, no HW source). Consumed by M05 → writes COMPLETION_* CSRs + BUFFER_OWNERSHIP→RESULT_READY.
- CDC: source=clk_gpgpu, dest=clk_sys (asynchronous); only the 1-bit req/ack cross via 2FF; multi-bit payload held stable by the hold-until-ack contract. See `arch_spec/SYS/clock_reset_crossing_matrix.yaml` CDC-08.

## First-fault leg envelope register (C3H F-01/F-03/F-05)
- `m08_first_fault_env_q` — first-fault hold register carrying the full 168-bit envelope `{event_epoch[15:0], launch_sequence[31:0], fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]=0}`. Loaded ATOMICALLY on the fault-detection cycle (single write-enable gating all fields); NOT back-filled at aggregation time.
- `event_epoch` = `current_epoch_i[15:0]` sampled on the SAME fault-detection cycle (F-03 real epoch source, clk_gpgpu). `launch_sequence` = the active LAUNCH_SEQUENCE of the in-flight launch. Driven out on `first_fault_event_epoch_o[15:0]`.
- Hold-until-ack: `first_fault_valid_o` + the envelope register are held stable until `first_fault_ack_i`; the leg crosses clk_gpgpu→clk_sys via the LEG_GPGPU req/ack hold-until-ack mailbox (bundled-data, no multi-bit 2FF of the raw fields).
