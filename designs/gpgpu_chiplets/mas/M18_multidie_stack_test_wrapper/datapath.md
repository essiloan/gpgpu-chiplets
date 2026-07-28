---
title: "M18 multidie_stack_test_wrapper — Datapath"
module_id: M18
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-fpp-table-framing-error-fatal"
---

# M18 multidie_stack_test_wrapper — Datapath

## 1. Pipeline / latency
- DWR shift: 1 bit / cycle × total boundary width (6 dies).
- FPP: 16 bits / cycle parallel.
- SCM: 1 bit / cycle serial.
- **FPP framing decode (Round B):** combinational prefix decode (top 4 bits) + FRAME_END_PATTERN exact match in 1 cycle; violation → FRAMING_ERROR_FATAL on next edge.

## 2. Critical path: scan_clk ≤50 MHz; not timing-critical. FPP prefix-decode + exact-end-match adds negligible slack at scan_clk.

## 3. Queue/buffer: DWR boundary registers (6 dies) + FPP first-fault evidence latches (`fpp_fail_cause_q[2:0]`, `fpp_fail_data_q[15:0]`, Round B).

## 4. CDC FIFO params: none (test clock domain only; OCC-isolated).

## 5. CBB instances: none (project-specific IEEE 1838-like wrapper; CBBs not used for die-stack test wrappers).

## 6. Data/control/test: test plane only (die-stack DFT access; no functional data plane).

## 7. Round B datapath additions
- `frame_bit_count_q[5:0]` — counts FPP beats within a frame; reload at FRAME_RX entry; bound=FRAME_MAX_BITS=32 for overrun detection. **C3L G-C3L-7**: overrun compare is `frame_bit_count_q >= FRAME_MAX_BITS` (hardened `>=`, matching the design-wide M07/M10/M13/M16 convention), NOT `==`. 32 is representable in 6 bits (max 63) so `==` would not be dead, but `>=` is used so a skipped/overshot count still trips — no-wrap is guaranteed because the FATAL transition fires at/after the bound and the counter never advances past a fatal.
- `tx_bit_count_q[5:0]` — counts TX beats; bound=TX_MAX_BITS=32 for TX overrun detection. **C3L G-C3L-7**: TX overrun compare is `tx_bit_count_q >= TX_MAX_BITS` (hardened `>=`, same convention); 32 fits in 6 bits (max 63) so this is not a dead-compare fix, just convention alignment + no-wrap guarantee (FATAL fires at/after the bound; counter does not advance past fatal).
- `fpp_fail_cause_q[2:0]`, `fpp_fail_data_q[15:0]` — first-fault evidence; latched ONLY on first violation; cleared by cold-POR or authorized clear.
- `fpp_framing_fatal_q` — sticky FATAL; cleared by cold-POR (por_ni==0) or operator-authorized `fpp_clear_fatal_i` (when lifecycle != LOCKED, audit-logged); NOT cleared by warm/sw reset.
- In FRAMING_ERROR_FATAL: `fpp_frame_o`/`fpp_data_o` driven to idle (frame deasserted, data=0).

## First-fault leg envelope register (C3H F-01/F-03/F-05)
- A hold register carries the full **168-bit first-fault envelope** `{event_epoch[15:0], launch_sequence[31:0]=0, fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]=0}`, loaded ATOMICALLY at fault detection under a single write-enable (no field is back-filled later).
- `event_epoch[15:0]` is sampled from `current_epoch_i[15:0]` on the fault-detection cycle (F-03) and driven out as `m18_first_fault_event_epoch_o[15:0]`; it is NOT updated while `m18_first_fault_valid_o` is high.
- The register plus `m18_first_fault_valid_o` are held stable until `m18_first_fault_ack_i` (F-05 hold-until-ack; bounded-ack FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys), then may accept the next event.
- The envelope crosses `scan_clk → clk_sys` via the **LEG_DFT** req/ack bundled-data handoff (payload stable-while-valid) — NO free-running multi-bit 2FF of the raw fields.
