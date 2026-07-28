---
title: "M09 gpgpu_mem_cdc_bridge — Datapath"
module_id: M09
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M09 gpgpu_mem_cdc_bridge — Datapath

## 1. Pipeline / latency
- Per-channel Gray-pointer CDC latency: 2 cycles (SyncStages=2) each direction. This is a LATENCY budget only — the Gray synchronizer does NOT consume FIFO storage tokens (corrected 2026-07-12).
- Total AW→W→B round-trip across CDC: ~6-8 cycles.
- Residency peak: 58-cycle DRAM stall window (timing-closure budget, NOT depth dimension).
- **RVC-01 bounded drain**: on epoch change / reset with in-flight traffic, the per-side reset_epoch_handoff FSM enters EPOCH_DRAIN and drains the 5 FIFOs + retires outstanding B/R. Worst-case drain duration = `M09_DRAIN_TIMEOUT_CYCLES = 1088` (Round C3D H-03: 1055 modeled worst case [1024+23+4+4; see FSM §2.2; +23 serial B/R egress term; withdrawn FIFO_DEPTH×58, withdrawn 1032, superseded 1056] + 33 implementation margin; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare). Normal drain completes faster (proportional to actual in-flight count, not the depth). On timeout -> poison + stale-drop + EPOCH_FATAL (cold-POR-only exit).

## 2. Critical path
- 1024-bit W/R data through the cbb_async_fifo_gray memory array. mem_q read mux.
- Closed at 500 MHz under WPB-02 (cross-domain; subsumed by async clock-group false_path).

## 3. Queue/buffer ownership
- 5 × cbb_async_fifo_gray (one per AXI channel). Per-channel Width/Depth/SyncStages (WIDTHS RECOMPUTED 2026-07-12 from mas/interfaces/axi4_1024_project.yaml against the 25-bit sideband):
  - AW: Width=126, Depth=32, SyncStages=2
  - W:  Width=1178, Depth=32, SyncStages=2
  - B:  Width=35, Depth=32, SyncStages=2
  - AR: Width=126, Depth=32, SyncStages=2
  - R:  Width=1060, Depth=32, SyncStages=2

## 4. CDC FIFO params (CLOSED CDC-02; depth basis conservative capacity)
- Module: cbb_async_fifo_gray
- File: designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv
- Real signature: `#(parameter int Width=64, int Depth=4, int SyncStages=2)` — PascalCase params.
- Depth invariant: power-of-2 (asserted in CBB).
- Gray-sync: 2-stage (SyncStages=2, SYS-073). Gray-sync latency is a TIMING budget, NOT a storage token (corrected 2026-07-12).
- Depth 32 = conservative pow2 capacity with margin over the 16-token bound (NOT a "+2 Gray-skew = 18 → pow2 32" lower bound; that derivation was withdrawn).

## 5. Data/control/test summary
- Data: clk_gpgpu → FIFO → clk_mem (AW/W forward, B backward; AR forward, R backward).
- Each CDC payload carries the 25-bit sideband: requester_tag[4:0] + aperture_id[2:0] + poison + epoch[15:0]. The request/source side stamps epoch; the response/destination side checks epoch against its own current_epoch — on mismatch the beat is dropped + fatal raised + first-fault recorded (mismatched response never delivered to the master).
- current_epoch forwarded between the two clock domains (Gray-sync, 2-stage): current_epoch_gpgpu_o (into clk_mem), current_epoch_mem_o (into clk_gpgpu).
- Control: none (M09 is purely CDC, modulo the epoch-check + reset_epoch_handoff).
- Test: FIFOs scanned in their respective clock partitions (clk_gpgpu write side, clk_mem read side); OCC-isolated.

## First-fault leg envelope registers — dual-domain (C3H F-01/F-03/F-05)
M09 carries TWO independent first-fault envelope hold registers, one per clock domain (no cross-domain scalar):
- `m09_first_fault_env_gpgpu_q` (clk_gpgpu) — 168-bit envelope `{event_epoch[15:0]=current_epoch_gpgpu_i, launch_sequence=0, fault_code=0x35, requester_id=0xF5, address=0, syndrome(side=0), reset_cause=0}`. Loaded ATOMICALLY on the gpgpu-side DRAIN→FATAL cycle (single write-enable); driven out on the `..._gpgpu_o` ports; held until `m09_first_fault_ack_gpgpu_i`. Crosses to clk_sys via the LEG_GPGPU req/ack hold-until-ack mailbox.
- `m09_first_fault_env_mem_q` (clk_mem) — analogous, `event_epoch=current_epoch_mem_i`, `syndrome(side=1)`; loaded atomically on the mem-side DRAIN→FATAL cycle; driven on `..._mem_o`; held until `m09_first_fault_ack_mem_i`; crosses via CDC-05.
Neither `event_epoch` is back-filled from live state at aggregation time; each is the stamped current_epoch of its own domain sampled at capture (F-03).
