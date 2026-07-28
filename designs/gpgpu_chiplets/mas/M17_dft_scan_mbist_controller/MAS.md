---
title: "M17 dft_scan_mbist_controller — MAS"
module_id: M17
module_name: dft_scan_mbist_controller
clock_domain: scan_clk (≤50 MHz shift) + functional (at-speed capture via OCC)
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-scan-abort-vs-mbist-fail-split"
parent_authority: "../../arch_spec/SYS/dft_scan_atpg_mbist_plan.yaml, ../../arch_spec/SYS/dfx_test_access.md"
---

# M17 dft_scan_mbist_controller — MAS

Owns the dedicated DFT test port: 8-bit compressed scan + scan_clk + scan_enable + OCC capture + MBIST March-C. 6 scan partitions (one per functional clock domain / major block). OCC isolates functional clocks during shift; at-speed capture on functional clk_sys/clk_gpgpu/clk_mem/clk_hipi.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| test_mode_i | in | 1 | scan_clk | test_reset_n | top pad | DFT mode select |
| scan_clk_i | in | 1 | scan_clk | async | top pad | ≤50 MHz shift |
| scan_enable_i | in | 1 | scan_clk | test_reset_n | top pad | shift/capture select |
| scan_in_i[7:0] | in | 8 | scan_clk | test_reset_n | top pad | 8-bit compressed scan in |
| scan_out_o[7:0] | out | 8 | scan_clk | test_reset_n | top pad | 8-bit compressed scan out |
| occ_capture_i | in | 1 | scan_clk | test_reset_n | top pad | at-speed capture trigger |
| mbist_start_i | in | 1 | scan_clk | test_reset_n | top pad | MBIST March-C launch |
| test_reset_ni | in | 1 | async | async | top pad | DFT-network-only reset |
| functional_clk_*_i | in | 4 | functional | functional | M02 | for OCC at-speed capture |
| current_epoch_i[15:0] | in | 16 | functional | functional | M02 epoch bus | **C3H F-03** current_epoch source in M17's functional domain; M17 stamps this into m17_first_fault_event_epoch_o ATOMICALLY at fault detection so the M05 aggregator can drop a stale (cross-reset-boundary) event. |
| scan_chains_*_io | inout | per partition | scan_clk + functional | per-domain | M02..M14 internal FFs | scan chain interface |
| mbist_done_o, mbist_status_o[7:0] | out | 1+8 | functional | functional | to M05 | MBIST result (bit[0]=PASS, bit[1]=FAIL latched; Round B) |
| mbist_fail_addr_o[19:0] | out | 20 | functional | functional | to M05 first-fault | **Round B** — first mismatching SRAM word address (first-fault) |
| mbist_fail_fatal_o | out | 1 | functional | functional | to M05 first-fault | **Round B** — MBIST_FAIL_FATAL terminal flag; cold-POR-only clear. **C3G H-01.A**: retained as the local terminal control flag; the first-fault *record* is now sourced through the payload bundle below (`0x68` DFT_MBIST_FAIL). |
| m17_first_fault_valid_o | out | 1 | functional | functional | to M05 first_fault aggregator (LEG_DFT, via req/ack CDC) | **C3G H-01.A** M17 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via **LEG_DFT** (functional → clk_sys req/ack hold-until-ack — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs); leg members M17/M18; NO free-running multi-bit 2FF). |
| m17_first_fault_code_o[7:0] | out | 8 | functional | functional | to M05 first_fault aggregator | **C3G H-01.A** M17-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x68` DFT_MBIST_FAIL (a `mbist_fail_fatal_o` event — March-C MBIST mismatch terminal). |
| m17_first_fault_reqid_o[7:0] | out | 8 | functional | functional | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): `0xF8` dft (the reserved-log code shared by the DFT legs M17/M18). MBIST failure is a non-transaction test-plane fault. |
| m17_first_fault_addr_o[63:0] | out | 64 | functional | functional | to M05 first_fault aggregator | **C3G H-01.A** the first mismatching SRAM word address = `mbist_fail_addr_o[19:0]` zero-extended to 64 (`{44'h0, mbist_fail_addr_o[19:0]}`). |
| m17_first_fault_syndrome_o[31:0] | out | 32 | functional | functional | to M05 first_fault aggregator | **C3G H-01.A** syndrome: `{mbist_status_o[7:0], failing_partition, march_phase, ...}` — the MBIST result context; `0` if none. |
| m17_first_fault_event_epoch_o[15:0] | out | 16 | functional | functional | to M05 first_fault aggregator | **C3H F-03** per-producer event epoch: M17 stamps current_epoch_i[15:0] into envelope[167:152] ATOMICALLY at fault detection; NOT back-filled at aggregation time. |
| m17_first_fault_ack_i | in | 1 | functional | functional | from M05 LEG_DFT sub-aggregator | **C3H F-05/F-01** hold-until-ack: M17 holds m17_first_fault_valid_o + the payload bundle + m17_first_fault_event_epoch_o stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). Crosses functional→clk_sys via the LEG_DFT req/ack handoff (no multi-bit 2FF of the raw fields). |
| scan_abort_i | in | 1 | scan_clk | test_reset_n | top pad | **Round B** — operator/test-initiated scan abort (clean exit; NOT a fault) |
| scan_status_o[3:0] | out | 4 | scan_clk | test_reset_n | to M05 status | **Round B** — bit[0]=shift_active, bit[1]=abort_recorded (status only, not FAIL), bit[2]=occ_capturing, bit[3]=reserved |
| por_ni | in | 1 | async | async | top pad | **Round B** — cold-POR reference for MBIST_FAIL_FATAL clear |

## 2. Protocol / reset-epoch behavior
- Scan: shift at scan_clk ≤50 MHz; capture at functional clk at-speed (OCC).
- 6 partitions: (1) clk_sys management (M01/M03/M04/M05/M06/M07), (2) clk_gpgpu (M08 wrapper + frozen core boundary), (3) clk_mem fabric + M14 controller, (4) clk_hipi (M11 logic-die + M12 CDC + M13 CDC), (5) clk_mem M09/M15 model interface, (6) M16/M17/M18 test logic.
- MBIST: March-C algorithm; targets SRAM-backed FIFOs (M09/M12 when MemImpl=sram) + M14 open-row cache.
- test_reset_n is scoped to the DFT network ONLY; never releases functional logic.
- **Round B — scan-abort vs MBIST-FAIL disjoint (REQ-M17-F06/F07):** scan-abort (`scan_abort_i`) is the operator clean-exit path (→ ABORT_EXIT → IDLE, no FAIL, no fault). MBIST-FAIL is the March-C mismatch path (COMPARE → MBIST_FAIL_FATAL terminal; latched FAIL + first-fault addr to M05; cold-POR or operator `mbist_start_i` re-arm only). The two paths share no state, signal, or transition.

## 3. Key parameters / dependencies
- SCAN_COMPRESSION_WIDTH = 8 (8-bit compressed in/out).
- SCAN_PARTITIONS = 6.
- MBIST_ALGORITHM = March-C.
- **ABORT_DRAIN_CYCLES = 4** (Round B) — scan_clk cycles to reach byte boundary on scan-abort.
- **MBIST_FAIL_ADDR_WIDTH = 20** (Round B) — covers the largest M09/M12 SRAM + M14 cache word-address space.
- Dependencies: top pads + M02 functional clocks + M14 SRAM (MBIST target).

## 3. Key parameters / dependencies
- SCAN_COMPRESSION_WIDTH = 8 (8-bit compressed in/out).
- SCAN_PARTITIONS = 6.
- MBIST_ALGORITHM = March-C.
- Dependencies: top pads + M02 functional clocks + M14 SRAM (MBIST target).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M17-F01 | SYS-067 | dedicated DFT test port (test_mode/scan_clk/scan_enable/scan_in/out/occ_capture/mbist_start/test_reset_n) |
| REQ-M17-F02 | SYS-058 | 8-bit compressed scan + 6 partitions + OCC at-speed capture |
| REQ-M17-F03 | SYS-058 | MBIST March-C on SRAM-backed storage |
| REQ-M17-F04 | SYS-073 | test_reset_n scoped to DFT network only |
| REQ-M17-F05 | SYS-058 | frozen-core exclusion: M08 GPU interior + M15 storage not scanned |
| REQ-M17-F06 | SYS-067 | **Round B** — scan-abort path (`scan_abort_i`): clean exit SHIFT\|CAPTURE → ABORT_EXIT → IDLE; bounded by ABORT_DRAIN_CYCLES=4; does NOT set FAIL/fault |
| REQ-M17-F07 | SYS-058 | **Round B** — MBIST-FAIL path: March-C mismatch → MBIST_FAIL_FATAL terminal; latched FAIL + first-fault addr to M05; cold-POR or operator `mbist_start_i` re-arm only; disjoint from scan-abort |
| REQ-M17-F08 | SYS-058/014 | **C3G H-01.A** M17 first-fault producer leg: `m17_first_fault_valid_o` + `{m17_first_fault_code_o, m17_first_fault_reqid_o, m17_first_fault_addr_o, m17_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 first_fault aggregator via **LEG_DFT** (functional → clk_sys req/ack; leg members M17/M18 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs)). M17 owns `0x68` DFT_MBIST_FAIL (§3, from `mbist_fail_fatal_o`; reqid `0xF8`, addr = `mbist_fail_addr_o` zero-extended). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. + m17_first_fault_event_epoch_o[15:0] (F-03, stamped from current_epoch_i) + m17_first_fault_ack_i (F-05 hold-until-ack); 168-bit envelope frozen atomically, held until ack. |

## 5. First-fault producer leg (C3G H-01.A)

M17 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator via the **LEG_DFT** sub-aggregator (arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs): LEG_DFT members
M17/M18, functional → clk_sys crossing via a req/ack hold-until-ack handoff — NO
free-running multi-bit 2FF of the raw fields). The `mbist_fail_fatal_o` bit is
retained as the local terminal control flag; M17 now sources the record fields it
owns through this bundle. The aggregator merges LEG_DFT with the other producer
legs into the single 152-bit `first_fault_evt_payload_i[151:0]` consumed by M05
(fault_code encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M17 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M17-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x68` DFT_MBIST_FAIL (a `mbist_fail_fatal_o` event — March-C MBIST mismatch terminal, §2). | never 0 on a real M17 fault |
| `requester_id[7:0]` | `0xF8` dft (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid reserved-log code shared by the DFT legs M17/M18). MBIST failure is a non-transaction test-plane fault. | — |
| `address[63:0]` | The first mismatching SRAM word address = `mbist_fail_addr_o[19:0]` zero-extended to 64 (`{44'h0, mbist_fail_addr_o[19:0]}`). | — |
| `syndrome[31:0]` | `{mbist_status_o[7:0], failing_partition, march_phase, ...}` — the MBIST result context. | `0` if none |
| `launch_sequence[31:0]` | M17 does not own launch sequence; the aggregator fills it (0 for a DFT fault). | M17 contributes 0 |
| `reset_cause[7:0]` | M17 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M17 contributes 0 |

**Hold-until-ack toward the aggregator**: M17 holds `m17_first_fault_valid_o` high
AND holds the payload bundle AND `m17_first_fault_event_epoch_o` stable from assert
until the LEG_DFT sub-aggregator acknowledges via `m17_first_fault_ack_i`
(bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). At most one un-ACKed
first-fault event. The full 168-bit envelope `{event_epoch[15:0]=current_epoch_i,
launch_sequence=0, fault_code, requester_id, address, syndrome, reset_cause=0}` is
frozen ATOMICALLY at fault detection (single write-enable), with `event_epoch`
sampled from `current_epoch_i` at capture (F-03) — NOT back-filled at aggregation
time. The record fields are stamped in the functional domain and cross to clk_sys
via the LEG_DFT req/ack handoff as a bundled-data mailbox (payload
stable-while-valid) — NO free-running multi-bit 2FF of the raw fields.

**Bindable assertion (C3G H-01.A)**: `assert_m17_first_fault_payload_hold_until_ack`
— while `m17_first_fault_valid_o` is high, the four payload fields AND
`m17_first_fault_event_epoch_o` are held stable until the LEG_DFT aggregator ack
(see verification.md).
