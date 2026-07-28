---
title: "M16 jtag_tap_debug_gateway — FSM"
module_id: M16
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
---

# M16 jtag_tap_debug_gateway — FSM

## 1. TAP FSM (IEEE 1149.1 standard; 4-bit state encoding)

Standard TAP states: TEST_LOGIC_RESET (TLR), RUN_TEST_IDLE (RTI), SELECT_DR_SCAN, CAPTURE_DR, SHIFT_DR, EXIT1_DR, PAUSE_DR, EXIT2_DR, UPDATE_DR, SELECT_IR_SCAN, CAPTURE_IR, SHIFT_IR, EXIT1_IR, PAUSE_IR, EXIT2_IR, UPDATE_IR.

## 2. TAP transition table (key transitions)

| Current | tms_i | Next |
|---|---|---|
| TLR | 1 | TLR |
| TLR | 0 | RTI |
| RTI | 0 | RTI |
| RTI | 1 | SELECT_DR_SCAN |
| SELECT_DR_SCAN | 0 | CAPTURE_DR |
| SELECT_DR_SCAN | 1 | SELECT_IR_SCAN |
| CAPTURE_DR | 0 | SHIFT_DR |
| SHIFT_DR | 0 | SHIFT_DR (shift DR on tck edge) |
| SHIFT_DR | 1 | EXIT1_DR |
| EXIT1_DR | 0 | PAUSE_DR |
| EXIT1_DR | 1 | UPDATE_DR |
| UPDATE_DR | 0 | RTI |
| UPDATE_DR | 1 | SELECT_DR_SCAN |
| (IR path mirrors DR) | | |

## 3. AXI-Lite gateway FSM (clk_sys side)

| State | Encoding | Meaning |
|---|---|---|
| IDLE | 3'b000 | no AXI-Lite outstanding |
| REQ | 3'b001 | mailbox received req; issue AXI-Lite to M06; stamp epoch at issue |
| RESP | 3'b010 | AXI-Lite response received AND epoch matches entry.epoch; write back to mailbox |
| DENY | 3'b011 | lifecycle==LOCKED -> deny + return DECERR to mailbox |
| DRAIN_ABORT | 3'b100 | C-06: RESP epoch mismatched entry.epoch OR TRST asserted mid-txn; drain/abort |
| FATAL | 3'b101 | C-06: drain/abort timed out; epoch_handoff_fatal_o pulse; only cold POR exits |

### 3.1 AXI-Lite gateway transition table (with C-06 arcs)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | mailbox command received AND lifecycle!=LOCKED | REQ | issue AXI-Lite to M06; stamp entry.epoch = current_epoch_i |
| IDLE | mailbox command received AND lifecycle==LOCKED | DENY | return DECERR to mailbox; authorized_o unaffected |
| REQ | AXI-Lite response received AND response_epoch == entry.epoch | RESP | forward response to mailbox |
| REQ | AXI-Lite response received AND response_epoch != entry.epoch | DRAIN_ABORT | C-06: drop response; start drain_abort_count_q; first-fault tagged {stamped_epoch, response_epoch} |
| REQ | TRST_n_i assert (TAP->TLR) mid-txn | DRAIN_ABORT | C-06: outstanding txn at moment of TAP reset; drain/abort; first-fault tagged {cause=trst_during_txn} |
| RESP | mailbox accepts response | IDLE | clear entry.epoch |
| DENY | mailbox accepts DECERR | IDLE | clear |
| DRAIN_ABORT | drain_abort_count_q < 6'd32 (JtagEpochHandoffDrainTimeoutCycles) AND AXI-Lite response of any epoch arrives | DRAIN_ABORT (continue) | drop further responses; count continues until either clean abort or timeout |
| DRAIN_ABORT | drain_abort_count_q >= 6'd32 (JtagEpochHandoffDrainTimeoutCycles) AND NOT clean-abort this cycle | FATAL | epoch_handoff_fatal_o pulse; first-fault tagged {cause=drain_timeout, stamped_epoch} |
| DRAIN_ABORT | clean abort: M06 confirms no further response (e.g. AXI-Lite 0-outstanding observed) within window | IDLE | clear entry.epoch; drain_abort_count_q=0. **PRIORITY: this clean-abort row is evaluated BEFORE the timeout row above — if a clean abort (0-outstanding) is observed on the same cycle drain_abort_count_q would reach the threshold, the exit to IDLE wins (no false FATAL).** |
| FATAL | any non-POR event | FATAL (hold) | stay fatal; raise first-fault on every blocked attempt |
| FATAL | cold POR (por_n_i==0) | IDLE | clear fatal; resume |

## 4. Illegal-IR arc (C-06 / REQ-M16-F05)

At UPDATE_IR (IR update edge), the captured IR is decoded against the mandatory set + DEBUG_ACCESS:
- `EXTEST, SAMPLE, PRELOAD, BYPASS, DEBUG_ACCESS` (and any project-private IRs) decode normally.
- Any undecoded value -> **illegal IR**:
  1. `illegal_ir_o` pulses (sticky first-fault to M05).
  2. The IR register is force-overwritten with BYPASS for the remainder of this DR scan.
  3. TAP FSM continues normally (does NOT go to TLR; TRST_n is the dedicated async-reset path).
  4. A second offending UPDATE_IR within the same cold-POR epoch escalates the first-fault but does NOT force M03 LOCKED_FAIL_STOP (illegal IR is a debug-quality fault, not a security fault).

Bindable: `assert_m16_illegal_ir_forces_bypass_7` — UPDATE_IR with undecoded value -> `illegal_ir_o` pulse within 1 cycle AND IR<=BYPASS within 1 cycle AND TAP does NOT transition to TLR.

## 5. TRST_n arcs (C-06 / REQ-M16-F07)

| Event | TAP-side action | clk_sys-side action |
|---|---|---|
| TRST_n_i assert (falling edge) | async force TAP FSM -> TLR; IR <- EXTEST (per IEEE 1149.1 reset value); DR regs held (do not corrupt) | none directly; the clk_sys logic is NOT released. If a mailbox command was in flight, the gateway FSM observes the TAP->TLR via a status sync and transitions REQ -> DRAIN_ABORT (C-06) |
| TRST_n_i deassert (rising edge) | TAP resumes from TLR per standard tms_i sequencing | none |
| TRST_n_i pulse shorter than async-filter window | filtered; no TLR transition | none |

Bindable assertions:
- `assert_m16_trst_n_tap_only_5` (carried, refined): TRST_n_i assert -> TAP->TLR within 1 TCK cycle; clk_sys logic (gateway FSM in IDLE/REQ/RESP without an in-flight txn) is NOT reset.
- `assert_m16_trst_n_during_txn_drains_8`: TRST_n_i assert during REQ -> gateway FSM transitions to DRAIN_ABORT within 1 clk_sys cycle of the status sync arriving.

## 6. reset_epoch_handoff FSM (C-06 / REQ-M16-F06) — embedded in gateway FSM

The C-06 epoch handoff is realized as the {REQ, RESP, DRAIN_ABORT, FATAL} subset of the gateway FSM in §3.1. Per-transaction state: `entry.epoch[15:0]` captured at REQ entry from `current_epoch_i`.

Entry/exit/timeout/rollback:
- **REQ**: entry action = stamp entry.epoch = current_epoch_i. Exit = either RESP (epoch match), DRAIN_ABORT (mismatch or TRST), or DENY (lifecycle). Timeout = bounded by M06 response (and C-10's 1024-cycle fabric timeout, observed at the gateway as a hung REQ -> would itself trigger DRAIN_ABORT after a local 1024-cycle guard).
- **RESP**: entry = forward to mailbox. Exit = mailbox accept -> IDLE. Timeout = none (mailbox accept bounded).
- **DRAIN_ABORT**: entry = drop response + start drain_abort_count_q (6-bit `[5:0]`, from 0). Timeout = JtagEpochHandoffDrainTimeoutCycles = 32 clk_sys cycles, compared `>=` 6'd32 (representable in 6 bits, no wrap before threshold). Rollback = the outstanding txn is NOT retried by M16 (the TAP originator has likely moved on; mailbox is marked empty so a new command requires a fresh DEBUG_ACCESS shift). Exit = clean-abort -> IDLE (evaluated with PRIORITY over the timeout compare, so a clean 0-outstanding abort on the same cycle the counter would hit 32 wins — no false FATAL) OR timeout -> FATAL.
- **FATAL**: entry = epoch_handoff_fatal_o pulse + first-fault. Exit = ONLY cold POR. Timeout = terminal.

Bindable assertions:
- `assert_m16_epoch_handoff_stamp_on_req_9` — every AXI-Lite req issued by the gateway stamps entry.epoch = current_epoch_i at REQ entry.
- `assert_m16_epoch_handoff_resp_gated_on_match_10` — RESP only reached when response_epoch == entry.epoch; mismatch -> DRAIN_ABORT.
- `assert_m16_epoch_handoff_drain_timeout_fatal_11` — DRAIN_ABORT + drain_abort_count_q>=6'd32 (and NOT clean-abort this cycle) -> FATAL + epoch_handoff_fatal_o pulse + first-fault.
- `assert_m16_epoch_handoff_fatal_only_cold_por_exit_12` — FATAL cannot exit to IDLE without por_n_i==0.

## 7. Invariants
- DEBUG_ACCESS IR only issued when lifecycle != LOCKED.
- 1 outstanding AXI-Lite max.
- TRST_n async-assert puts TAP in TLR; never affects clk_sys logic except via the C-06 DRAIN_ABORT arc when a txn was in flight.
- Illegal IR is contained: forces BYPASS, does NOT corrupt DR, does NOT release functional logic.
- A JTAG txn outstanding across a reset boundary (epoch mismatch on RESP) is detected and drained/aborted; bounded; timeout -> FATAL (only cold POR exits).
