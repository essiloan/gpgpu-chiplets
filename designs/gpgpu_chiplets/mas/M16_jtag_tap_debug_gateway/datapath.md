---
title: "M16 jtag_tap_debug_gateway — Datapath"
module_id: M16
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
---

# M16 jtag_tap_debug_gateway — Datapath

## 1. Pipeline / latency
- TAP shift: 1 cycle per DR bit (TCK rate, 25/50 MHz).
- CDC-06 mailbox round-trip: ~4-6 clk_sys cycles (cbb_async_fifo_gray sync 2c each way + AXI-Lite 1-2c).
- 20x frequency ratio (TCK 25 MHz vs clk_sys 500 MHz) -> no saturation.
- C-06 epoch handoff: epoch stamp at REQ (0 cycle); epoch compare on RESP (1 cycle); DRAIN_ABORT adds up to JtagEpochHandoffDrainTimeoutCycles=32 clk_sys cycles worst case (only on reset boundary during txn).

## 2. Critical path
- IR/DR shift mux + TDO output reg at TCK. <10 ns at 25/50 MHz (not timing-critical).
- 16-bit epoch compare on clk_sys side: <0.2 ns.

## 3. Queue/buffer ownership
- CDC-06 mailbox: cbb_async_fifo_gray (Width=32, Depth=4).
- entry.epoch_q[15:0] + drain_abort_count_q[5:0] for C-06 reset_epoch_handoff. The counter is 6-bit (holds 0..63) so the threshold 32 is representable; the FATAL compare is `>=` (see FSM.md §3.1 / §6).

## 4. CDC FIFO params
- Module: cbb_async_fifo_gray @ cbb/rtl/gpgpu_chiplets_cbb.sv
- Params: Width=32, Depth=4, SyncStages=2.
- Used for TCK->clk_sys command mailbox + clk_sys->TCK response mailbox.

## 5. CBB instances
- cbb_async_fifo_gray x 1 (command direction; response shares or uses a second instance)
- cbb_sync_2ff (TAP reset sync into clk_sys side for status only)
- cbb_sync_2ff for current_epoch_i (16-bit, clk_sys side — same domain as M02 so trivially registered)

## 6. Data/control/test: debug control plane only (+ epoch handoff + illegal-IR + TRST arcs).

## First-fault leg envelope register (C3H F-01/F-03/F-05)
A single envelope hold register carries the full 168-bit first-fault envelope
`{event_epoch[15:0], launch_sequence[31:0]=0, fault_code[7:0], requester_id[7:0],
address[63:0], syndrome[31:0], reset_cause[7:0]=0}` for the LEG_CTRL producer leg.
It is loaded ATOMICALLY at fault detection under a single write-enable (F-01), so all
fields — including `event_epoch` sampled from `current_epoch_i[15:0]` at capture (F-03,
not back-filled) — freeze on the same cycle. The register (and `m16_first_fault_valid_o`)
is held stable until `m16_first_fault_ack_i` from the M05 LEG_CTRL sub-aggregator (F-05,
bounded-ack FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_CTRL is same-domain (clk_sys) — a plain
register handshake, no CDC, no multi-bit 2FF. The aggregator compares the stamped
`event_epoch` to the live clk_sys `current_epoch` and drops a stale event.
