---
title: "M17 dft_scan_mbist_controller — Datapath"
module_id: M17
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-scan-abort-vs-mbist-fail-split"
---

# M17 dft_scan_mbist_controller — Datapath

## 1. Pipeline / latency
- Scan shift: 1 bit / cycle / partition @ scan_clk ≤50 MHz.
- At-speed capture: 1 functional cycle (OCC launches + captures).
- MBIST: March-C sweep latency = O(depth) per target SRAM.
- **Scan-abort (Round B)**: ABORT_EXIT ≤ ABORT_DRAIN_CYCLES=4 scan_clk cycles to reach byte boundary.
- **MBIST-FAIL (Round B)**: latched in 1 cycle on mismatch in COMPARE; held in MBIST_FAIL_FATAL until cold-POR or operator re-arm.

## 2. Critical path
- Scan chain mux + scan_out_o mux; not timing-critical (≤50 MHz).
- MBIST address-capture into mbist_fail_addr_o on first mismatch — wide but not timing-critical (functional clk).

## 3. Queue/buffer: scan chain shift registers (6 partitions) + 20-bit first-fault addr latch (`mbist_fail_addr_q`, Round B).

## 4. CDC FIFO params: none (OCC + test-clock mux; not a dual-clock data FIFO; CDC-08).

## 5. CBB instances: none (project-specific DFT controller; CBBs not used for DFT controllers per governance).

## 6. Data/control/test: test plane only.

## 7. Round B datapath additions
- `abort_drain_count_q[2:0]` — reload=ABORT_DRAIN_CYCLES(4); decrement-on-stay in ABORT_EXIT.
- `mbist_fail_addr_q[19:0]` — first-fault address; latched ONLY on first mismatch in a March-C run; cleared on cold-POR or on MARCH_C entry via operator `mbist_start_i`.
- `mbist_fail_latched_q` — sticky FAIL; cleared only by cold-POR or operator re-arm (NOT warm/sw reset).
- `abort_recorded_q` — status-only bit (NOT a fault); cleared at ABORT_EXIT → IDLE.

## First-fault leg envelope register (C3H F-01/F-03/F-05)
- `first_fault_envelope_q[167:0]` — a single hold register carrying the full 168-bit first-fault envelope `{event_epoch[15:0], launch_sequence[31:0]=0, fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]=0}`, loaded ATOMICALLY at fault detection under one write-enable (single-cycle freeze; no field is written on a later cycle).
- `event_epoch[15:0]` is sampled from `current_epoch_i[15:0]` on the fault-detection cycle (F-03) and driven out on `m17_first_fault_event_epoch_o[15:0]` — NOT back-filled at aggregation time.
- The envelope + `m17_first_fault_valid_o` are held stable until `m17_first_fault_ack_i` (F-05 hold-until-ack; bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys); at most one un-ACKed event.
- The register lives in the functional domain and crosses functional→clk_sys via the LEG_DFT req/ack bundled-data handoff (payload stable-while-valid) — NO free-running multi-bit 2FF of the raw fields.
