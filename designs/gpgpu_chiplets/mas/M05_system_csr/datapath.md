---
title: "M05 system_csr — Datapath"
module_id: M05
status: complete
revision: "mas-v4-g3-round-c3a-2026-07-12-completion-mailbox-cdc"
---

# M05 system_csr — Datapath

## 1. Pipeline / latency
- AXI-Lite single-cycle write/read; 1-cycle B/R response.
- First-fault capture (C3F/C3G H-01): on an accepted first-fault event mailbox handshake
  (`first_fault_evt_req_i && first_fault_evt_ack_o` while `FIRST_FAULT_VALID==0`), the six
  FIRST_FAULT_* fields latch from `first_fault_evt_payload_i[151:0]` slices and FIRST_FAULT_VALID
  sets (first-wins-sticky; no overwrite until authorized C-14 clear). Supersedes the retired 1-bit
  `m05_first_fault_local_i` edge-latch scheme.

## 2. Critical path
- Address decode + read mux (32-bit). <0.4 ns at 500 MHz.
- **Round B:** adds a per-register denied-OR (D1..D4) into the W1C writeback gate. This is a 4-input OR into a single gate-enable on each register's `_q` write — negligible slack impact (the OR is absorbed into the existing write-decode timing arc).

## 3. Queue/buffer: small CSR register file (~32 32-bit registers, each with its own `_q` flop — Round B invariants rely on this; there is NO shared W1C state across registers).
## 4. CDC FIFO params: none internal (clk_sys only) — but M05 has a clk_gpgpu→clk_sys CDC at its M08 boundary (RB-02/RB-05 Round C3A 2026-07-12).
## 5. Data/control/test summary: control plane only (AXI-Lite slave + status aggregation + IRQ generation).
## 6. Round B datapath additions (REQ-M05-F06/F07)
- Per-register denied gate: `R_w1c_writeback_en = reg_select[R] AND (NOT denied)`. When denied, the register's `_q` write is held (no change).
- One-hot `reg_select` from AW address decode — guarantees single-register-per-beat.
- `m05_status.SLVERR_LAST[D]` and `m05_status.DECERR_LAST` latches — first-fault-style (one-shot per cold-POR epoch).
- NO shared W1C bus — every register has its own read-modify-writeback path.

## 7. Round C3A datapath — M08→M05 completion mailbox (RB-02/RB-05, clk_gpgpu→clk_sys)

The M08→M05 completion path crosses clk_gpgpu (M08) → clk_sys (M05). It uses a
**req/ack pulse-stretch mailbox** (NOT multi-bit 2FF). Two independent mailboxes:

- **launch_accept mailbox**: 1-bit `m08_launch_accept_req_i`/`m08_launch_accept_ack_o`
  + 32-bit payload `m08_launch_accept_seq_i[31:0]` (held stable by M08 from req
  assert until ack). M08 asserts req when it accepts a doorbell launch; M05
  samples the payload in clk_sys, transitions BUFFER_OWNERSHIP→DEVICE_OWNED,
  asserts ack for ≥1 clk_sys cycle; M08 deasserts req on ack.
- **completion mailbox**: 1-bit `m08_completion_req_i`/`m08_completion_ack_o` +
  multi-bit payload `{seq[31:0], done_id[31:0], code[7:0], inst_cnt_0[31:0],
  inst_cnt_1[31:0], cycle_cnt[31:0]}` (all held stable while req high). M05
  samples, writes COMPLETION_SEQUENCE/CODE/INST_CNT_0/1/CYCLE_CNT via HW
  write-enable, sets COMPLETION_VALID, transitions BUFFER_OWNERSHIP→RESULT_READY,
  acks.

**CDC contract:**
- source clock = clk_gpgpu (M08); dest clock = clk_sys (M05); asynchronous roots.
- backpressure = the req/ack handshake itself (M08 holds payload + req until ack;
  no loss, no multi-bit sampling hazard).
- reset/epoch: both mailboxes are flushed on cold-POR; on epoch change the active
  launch is invalidated and an in-flight completion_event whose launch_sequence
  no longer matches an active launch is dropped (M05 first-faults the orphan).
- NO multi-bit 2FF anywhere on this path — only the 1-bit req/ack are
  synchronizer-friendly (2FF on the req→dest and ack→src single bits), and the
  multi-bit payload is guaranteed stable by the hold-until-ack contract.
- See `arch_spec/SYS/clock_reset_crossing_matrix.yaml` CDC-08.

**HW write-enable into CSRs (RB-02 — no `hw=r`-stuck):** COMPLETION_VALID,
COMPLETION_SEQUENCE, COMPLETION_CODE, INST_CNT_0/1, CYCLE_CNT are written by M05
from the mailbox payload (`hw=w` / `hw=rw` in the RDL). BUFFER_OWNERSHIP is
written by the M05 ownership FSM (`hw=rw`). FIRST_FAULT_* by the fault sources
(`hw=w`). RESULT_BYTES is `sw=rw` host-managed (NO HW source — not fabricated).
