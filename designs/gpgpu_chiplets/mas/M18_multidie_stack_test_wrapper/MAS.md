---
title: "M18 multidie_stack_test_wrapper — MAS"
module_id: M18
module_name: multidie_stack_test_wrapper
clock_domain: scan_clk + functional
status: complete
revision: "mas-v4-g3-fix-round-c3b-2026-07-12-fpp-clear-fatal-source-pinned-rc14-frame-end-reserved-zero-rc15"
parent_authority: "../../arch_spec/SYS/multidie_test_access_and_tsv_bist.md"
---

# M18 multidie_stack_test_wrapper — MAS

IEEE 1838-like Die-Wrapper-Register (DWR) + Serial Control Mode (SCM) + 16-bit project Fine-Pitch Pin (FPP) test access for the 6-die stack (logic die + base/interface + 4 data dies). Provides die-stack chain ordering + TSV-BIST coordination.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| test_mode_i, scan_clk_i, scan_enable_i | in | 3 | scan_clk | test_reset_n | M17 shared | DFT mode |
| current_epoch_i[15:0] | in | 16 | scan_clk | test_reset_n | M02 epoch bus | **C3H F-03** current_epoch source in M18's scan_clk domain; M18 stamps this into m18_first_fault_event_epoch_o ATOMICALLY at fault detection so the M05 aggregator can drop a stale (cross-reset-boundary) event. |
| fpp_data_i[15:0] / fpp_data_o[15:0] | in/out | 16+16 | scan_clk | test_reset_n | top pad | 16-bit project FPP |
| fpp_frame_i, fpp_frame_o | in/out | 1+1 | scan_clk | test_reset_n | top pad | frame sync |
| dwr_chain_in_i, dwr_chain_out_o | in/out | 1+1 | scan_clk | test_reset_n | M17/M15 | DWR chain across 6 dies |
| scm_chain_in_i, scm_chain_out_o | in/out | 1+1 | scan_clk | test_reset_n | M17 | SCM serial control chain |
| tsv_bist_start_o, tsv_bist_done_i, tsv_bist_status_i[7:0] | out/in | 1+1+8 | scan_clk | test_reset_n | M15 / M14 | TSV BIST coordination |
| six_die_chain_order_o[5:0] | out | 6 | scan_clk | test_reset_n | to M05 | fixed die-order bitmap |
| fpp_framing_fatal_o | out | 1 | scan_clk | test_reset_n | to M05 first-fault | **Round B** — FPP framing-error FATAL flag; cold-POR or authorized-clear only. **C3G H-01.A**: retained as the local FATAL control flag; the first-fault *record* is now sourced through the payload bundle below (`0x69` DFT_FPP_FRAMING). |
| m18_first_fault_valid_o | out | 1 | scan_clk | test_reset_n | to M05 first_fault aggregator (LEG_DFT, via req/ack CDC) | **C3G H-01.A** M18 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via **LEG_DFT** (scan_clk → clk_sys req/ack hold-until-ack — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs); leg members M17/M18; NO free-running multi-bit 2FF). |
| m18_first_fault_code_o[7:0] | out | 8 | scan_clk | test_reset_n | to M05 first_fault aggregator | **C3G H-01.A** M18-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x69` DFT_FPP_FRAMING (a `fpp_framing_fatal_o` event — FPP framing-error terminal). |
| m18_first_fault_reqid_o[7:0] | out | 8 | scan_clk | test_reset_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): `0xF8` dft (the reserved-log code shared by the DFT legs M17/M18). FPP framing error is a non-transaction test-plane fault. |
| m18_first_fault_addr_o[63:0] | out | 64 | scan_clk | test_reset_n | to M05 first_fault aggregator | **C3G H-01.A** FPP framing is not an addressed access → `0` (non-address test-plane fault). |
| m18_first_fault_syndrome_o[31:0] | out | 32 | scan_clk | test_reset_n | to M05 first_fault aggregator | **C3G H-01.A** syndrome: `{fpp_fail_cause_o[2:0], fpp_fail_data_o[15:0], ...}` — the encoded framing cause + the offending `fpp_data_i` beat (the Round B first-fault evidence). |
| m18_first_fault_event_epoch_o[15:0] | out | 16 | scan_clk | test_reset_n | to M05 first_fault aggregator | **C3H F-03** per-producer event epoch: M18 stamps current_epoch_i[15:0] into envelope[167:152] ATOMICALLY at fault detection; NOT back-filled at aggregation time. |
| m18_first_fault_ack_i | in | 1 | scan_clk | test_reset_n | from M05 LEG_DFT sub-aggregator | **C3H F-05/F-01** hold-until-ack: M18 holds m18_first_fault_valid_o + the payload bundle + m18_first_fault_event_epoch_o stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). Crosses scan_clk→clk_sys via the LEG_DFT req/ack handoff (no multi-bit 2FF of the raw fields). |
| fpp_fail_cause_o[2:0] | out | 3 | scan_clk | test_reset_n | to M05 first-fault | **Round B** — encoded cause: 0=BAD_SYNC, 1=SYNC_LOST, 2=RUNT_OR_OVERRUN, 3=BAD_END, 4=TX_OVERRUN, 5..7=reserved |
| fpp_fail_data_o[15:0] | out | 16 | scan_clk | test_reset_n | to M05 first-fault | **Round B** — first-fault evidence (offending fpp_data_i beat) |
| fpp_clear_fatal_i | in | 1 | scan_clk | test_reset_n | **M05 (sourced from M05 dft_clear_authorized path; gated by lifecycle != LOCKED at M05)** | **Round B** — operator-authorized FATAL clear; honored only when lifecycle != LOCKED. **Round C3B (RC-14): the source is pinned explicitly — `fpp_clear_fatal_i` is sourced from M05's `dft_clear_authorized` CSR pulse, which M05 already AND-gates with `lifecycle_q != LOCKED` before exporting. The bit is only asserted when M05's authorized-clear path is valid (operator-authorized, not LOCKED, audit-logged). M18 consumes it as a qualified strobe; M18 does NOT re-check lifecycle (M05 owns that gate).** |
| por_ni | in | 1 | async | async | top pad | **Round B** — cold-POR reference for FRAMING_ERROR_FATAL clear |

## 2. Protocol / reset-epoch behavior
- DWR wraps each die's boundary registers; chain order = logic die → base/interface → data die 0 → 1 → 2 → 3 (fixed).
- SCM provides serial control across the stack (separate from functional scan).
- FPP 16-bit provides parallel test data transfer at the package boundary.
- TSV-BIST coordinated between M18 + M14/M15 (via the wide-TSV bundle).
- Chain order is fixed (cannot reorder at runtime).
- **FPP framing is strict (Round B, REQ-M18-F04):** the 16-bit `fpp_data_i` is decoded against the frame-pulse-pattern table in FSM.md §5. Only FRAME_SYNC_PATTERN (prefix 0001) opens a frame; only FRAME_END_PATTERN (exact 16'b0100_000000000000) closes one; DATA_PATTERN_PREFIX (0010) is the only mid-frame beat. Any other prefix, any mid-frame sync loss, any overrun past FRAME_MAX_BITS=32 beats, any TX overrun, OR any non-zero low-12 on a FRAME_END_PATTERN prefix (RC-15) → FRAMING_ERROR_FATAL (terminal; cold-POR or authorized-clear only).

## 3. Key parameters / dependencies
- DWR_DIE_COUNT = 6 (1 logic + 1 base/interface + 4 data).
- FPP_WIDTH = 16.
- CHAIN_ORDER = [logic, base_interface, data0, data1, data2, data3] (fixed).
- **FRAME_MAX_BITS = 32** (Round B) — bound on framing-violation detection window (runt/overrun).
- **TX_MAX_BITS = 32** (Round B) — bound on TX overrun detection.
- **FPP frame-pattern prefixes (Round B):** FRAME_SYNC_PATTERN=4'b0001, DATA_PATTERN_PREFIX=4'b0010, FRAME_END_PATTERN=4'b0100 (with low-12 == 0, exact match); all other prefixes (incl. 4'b1000 reserved) → framing violation.
- **Round C3B (RC-15):** FRAME_END_PATTERN's reserved low-12 bits (`fpp_data_i[11:0]`) MUST be 0. Any non-zero value in the low-12 bits with prefix 0100 → `M18_FPP_BAD_END` → FRAMING_ERROR_FATAL. The exact-match contract is `fpp_data_i == 16'b0100_000000000000`; ANY deviation in the low-12 (even a single bit) is treated as a BAD_END violation, NOT a clean close. (See FSM.md §5 pattern table + `assert_m18_frame_end_reserved_zero_18`.)
- Dependencies: M14 (TSV BIST), M15 (DWR on blackbox boundary), M17 (DFT control), M04 (lifecycle gate for authorized FATAL clear), M05 (first-fault + status).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M18-F01 | SYS-069 | IEEE 1838-like DWR + SCM across 6-die stack |
| REQ-M18-F02 | SYS-069 | 16-bit project FPP test access |
| REQ-M18-F03 | SYS-058 | fixed 6-die chain order; TSV-BIST coordination |
| REQ-M18-F04 | SYS-069 | **Round B** — complete 16-bit FPP frame-pulse-pattern table (prefix dictionary: FRAME_SYNC/DATA/FRAME_END + undefined → violation); framing-error detection (BAD_SYNC/SYNC_LOST/RUNT_OR_OVERRUN/BAD_END/TX_OVERRUN) → FRAMING_ERROR_FATAL terminal (cold-POR or authorized-clear only); first-fault cause + evidence to M05 |
| REQ-M18-F05 | SYS-069/014 | **C3G H-01.A** M18 first-fault producer leg: `m18_first_fault_valid_o` + `{m18_first_fault_code_o, m18_first_fault_reqid_o, m18_first_fault_addr_o, m18_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 first_fault aggregator via **LEG_DFT** (scan_clk → clk_sys req/ack; leg members M17/M18 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs)). M18 owns `0x69` DFT_FPP_FRAMING (§3, from `fpp_framing_fatal_o`; reqid `0xF8`, syndrome = `{fpp_fail_cause_o, fpp_fail_data_o}`). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. + m18_first_fault_event_epoch_o[15:0] (F-03, stamped from current_epoch_i) + m18_first_fault_ack_i (F-05 hold-until-ack); 168-bit envelope frozen atomically, held until ack. |

## 5. First-fault producer leg (C3G H-01.A)

M18 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator via the **LEG_DFT** sub-aggregator (arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs): LEG_DFT members
M17/M18, scan_clk → clk_sys crossing via a req/ack hold-until-ack handoff — NO
free-running multi-bit 2FF of the raw fields). The `fpp_framing_fatal_o` bit is
retained as the local FATAL control flag; M18 now sources the record fields it owns
through this bundle. The aggregator merges LEG_DFT with the other producer legs
into the single 152-bit `first_fault_evt_payload_i[151:0]` consumed by M05
(fault_code encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M18 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M18-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x69` DFT_FPP_FRAMING (a `fpp_framing_fatal_o` event — FPP framing-error terminal: BAD_SYNC/SYNC_LOST/RUNT_OR_OVERRUN/BAD_END/TX_OVERRUN, §2). | never 0 on a real M18 fault |
| `requester_id[7:0]` | `0xF8` dft (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid reserved-log code shared by the DFT legs M17/M18). FPP framing error is a non-transaction test-plane fault. | — |
| `address[63:0]` | FPP framing is not an addressed access → `0`. | always `0` (non-address test-plane fault) |
| `syndrome[31:0]` | `{fpp_fail_cause_o[2:0], fpp_fail_data_o[15:0], ...}` — the encoded framing cause (0=BAD_SYNC … 4=TX_OVERRUN) + the offending `fpp_data_i` beat (Round B first-fault evidence). | `0` if none |
| `launch_sequence[31:0]` | M18 does not own launch sequence; the aggregator fills it (0 for a DFT fault). | M18 contributes 0 |
| `reset_cause[7:0]` | M18 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M18 contributes 0 |

**Hold-until-ack toward the aggregator**: M18 holds `m18_first_fault_valid_o` high
AND holds the payload bundle plus `m18_first_fault_event_epoch_o` stable from assert
until the LEG_DFT sub-aggregator acknowledges via `m18_first_fault_ack_i`
(bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). At most one un-ACKed
first-fault event. The full 168-bit envelope `{event_epoch[15:0]=current_epoch_i,
launch_sequence=0, fault_code, requester_id, address, syndrome, reset_cause=0}` is
frozen ATOMICALLY at fault detection (single write-enable); `event_epoch` is sampled
from `current_epoch_i` at capture (F-03), NOT back-filled at aggregation time. The
record fields are stamped in scan_clk and cross to clk_sys via the LEG_DFT req/ack
handoff as a bundled-data mailbox (payload stable-while-valid held until
`m18_first_fault_ack_i`) — NO free-running multi-bit 2FF of the raw fields.

**Bindable assertion (C3G H-01.A)**: `assert_m18_first_fault_payload_hold_until_ack`
— while `m18_first_fault_valid_o` is high, the four payload fields and
`m18_first_fault_event_epoch_o` are held stable until the LEG_DFT aggregator ack
(see verification.md).
