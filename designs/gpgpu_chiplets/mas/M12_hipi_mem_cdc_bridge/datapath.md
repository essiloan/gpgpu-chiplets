---
title: "M12 hipi_mem_cdc_bridge — Datapath (Option A FROZEN; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
status: complete
revision: "mas-v6-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M12 hipi_mem_cdc_bridge — Datapath

## 1. Pipeline / latency
- Per-channel Gray-pointer CDC latency: 2 cycles (SyncStages=2) each direction. This is a LATENCY budget only — the Gray synchronizer does NOT consume FIFO storage tokens (corrected 2026-07-12).
- Total AW→W→B round-trip across CDC: ~6-8 cycles (single-beat) up to ~24-32 cycles (16-beat INCR).
- Residency peak: 58-cycle DRAM stall window (timing-closure, NOT depth dimension).
- **RVC-02 bounded drain**: on epoch change / reset with in-flight traffic, the per-side reset_epoch_handoff FSM enters EPOCH_DRAIN and drains the 5 FIFOs + retires outstanding B/R. Worst-case drain duration = `M12_DRAIN_TIMEOUT_CYCLES = 1088` (Round C3D H-03: 1055 modeled worst case [1024+23+4+4; see FSM §2.2; +23 serial B/R egress term; withdrawn 128×58, withdrawn 1032, superseded 1056; M12=M09, M10 scoreboard dominates not FIFO depth] + 33 implementation margin; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare). Normal drain completes faster (proportional to actual in-flight count). On timeout -> poison + stale-drop (incl. up to 128 W/R beats) + EPOCH_FATAL (cold-POR-only exit).

## 2. Critical path
- 1024-bit W/R data through cbb_async_fifo_gray memory array.
- Closed at 500 MHz under WPB-04 (cross-domain; subsumed by async clock-group false_path).

## 3. Queue/buffer ownership (Option A FROZEN — WIDTHS recomputed 2026-07-12 against the 25-bit sideband; depth basis corrected 2026-07-12, VALUES unchanged)

| Channel | Width | Depth | SyncStages |
|---|---|---|---|
| AW | 126 | 16 | 2 |
| W | 1178 | 128 | 2 |
| B | 35 | 16 | 2 |
| AR | 126 | 16 | 2 |
| R | 1060 | 128 | 2 |

NO admission_credit_shaper (Option B WITHDRAWN). Standard AXI VALID/READY backpressure only.

## 4. CDC FIFO params
- Module: cbb_async_fifo_gray @ designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv
- Real signature: `#(parameter int Width=64, int Depth=4, int SyncStages=2)` (PascalCase).
- Depth invariant: power-of-2.
- Gray-sync: 2-stage. Gray-sync latency is a TIMING budget, NOT a storage token (corrected 2026-07-12).
- Depth 128 (W/R) = exactly the worst-case live beat count (8 OS × 16). Depth 16 (AW/B/AR) = conservative pow2 capacity with margin over the 8-token context-channel bound.

## 5. Data/control/test summary
- Data: clk_hipi → FIFO → clk_mem (AW/W forward, B backward; AR forward, R backward).
- Each CDC payload carries the 25-bit sideband: requester_tag[4:0] + aperture_id[2:0] + poison + epoch[15:0]. The request/source side stamps epoch; the response/destination side checks epoch against its own current_epoch — on mismatch the beat is dropped + fatal raised + first-fault recorded (mismatched response never delivered to the master).
- current_epoch forwarded between the two clock domains (Gray-sync, 2-stage): current_epoch_hipi_o (into clk_mem), current_epoch_mem_o (into clk_hipi).
- Test: FIFOs scanned in respective partitions; OCC-isolated.

## First-fault leg envelope registers — dual-domain (C3H F-01/F-03/F-05/F-07)
M12 carries TWO independent first-fault envelope hold registers, one per clock domain (no cross-domain scalar):
- `m12_first_fault_env_hipi_q` (clk_hipi) — 168-bit envelope `{event_epoch[15:0]=current_epoch_hipi_i, launch_sequence=0, fault_code=0x35, requester_id=0xF5, address=0, syndrome(side=0), reset_cause=0}`. Loaded ATOMICALLY on the hipi-side DRAIN→FATAL cycle (single write-enable); driven out on the `..._hipi_o` ports; held until `m12_first_fault_ack_hipi_i`. Crosses to clk_sys via the DEDICATED `u_ff_cdc_hipi` req/ack hold-until-ack mailbox (F-07: independent of the M13 120/51 control mailbox, so an M13 busy/EPOCH_DRAIN/EPOCH_FATAL cannot block this escape).
- `m12_first_fault_env_mem_q` (clk_mem) — analogous, `event_epoch=current_epoch_mem_i`, `syndrome(side=1)`; loaded atomically on the mem-side DRAIN→FATAL cycle; driven on `..._mem_o`; held until `m12_first_fault_ack_mem_i`; crosses via CDC-05.
Neither `event_epoch` is back-filled from live state at aggregation time; each is the stamped current_epoch of its own domain sampled at capture (F-03).
