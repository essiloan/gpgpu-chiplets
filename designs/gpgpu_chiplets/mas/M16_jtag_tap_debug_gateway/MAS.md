---
title: "M16 jtag_tap_debug_gateway — MAS"
module_id: M16
module_name: jtag_tap_debug_gateway
clock_domain: TCK (25 nom / 50 max MHz) + clk_sys (CDC-06)
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
parent_authority: "../../arch_spec/SYS/jtag_tap_and_debug_access.md, ../../arch_spec/SYS/dfx_test_access.md"
---

# M16 jtag_tap_debug_gateway — MAS

IEEE 1149.1-style TAP controller + AXI-Lite gateway into clk_sys (CDC-06 via cbb_async_fifo_gray mailbox). Lifecycle-gated (TEST/DEV only; LOCKED fail-closed). TRST_n async active-low input scoped to TAP only. Adds a `reset_epoch_handoff` FSM on the clk_sys side (C-06, G3 Round A 2026-07-12): gate RESP on epoch match; an outstanding JTAG txn detected across reset via epoch mismatch -> drain/abort -> FATAL.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| tck_i | in | 1 | TCK | async | top pad | 25 nom / 50 max MHz |
| tms_i, tdi_i | in | 1+1 | TCK | async | top pad | TAP control + data in |
| tdo_o | out | 1 | TCK | async | top pad | TAP data out |
| trst_n_i | in | 1 | async | async | top pad | async active-low TAP-only reset (does NOT release functional logic); C-06 TRST arc in FSM.md §5 |
| clk_sys_i, rst_sys_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | CDC-06 dst side |
| m_axil_*_o/_i | out/in | AXI4-Lite master (32-bit addr natively, **zero-extended to 64-bit AWADDR/ARADDR at the M16→M06 ingress boundary**, 32-bit data) | clk_sys | rst_sys_n | M06 ingress mux | 1 outstanding (when authorized) |
| lifecycle_i[1:0] | in | 2 | clk_sys | rst_sys_n | M04 | TEST/DEV/LOCKED gate |
| **current_epoch_i[15:0]** | **in** | **16** | **clk_sys** | **rst_sys_n** | **M02 epoch bus** | **C-06: sys-side current_epoch; stamped on every AXI-Lite req + checked on RESP** |
| authorized_o | out | 1 | clk_sys | rst_sys_n | to M05 | debug access authorized flag |
| **illegal_ir_o** | **out** | **1** | **clk_sys** | **rst_sys_n** | **to M05** | **C-06: illegal IR detected (sticky first-fault); TAP forced to BYPASS.** **C3G H-01.A**: retained as the local sticky control flag; the first-fault *record* is now sourced through the payload bundle below (`0x45` DEBUG_ILLEGAL_IR). |
| **epoch_handoff_fatal_o** | **out** | **1** | **clk_sys** | **rst_sys_n** | **to M05** | **C-06: epoch-mismatch on outstanding JTAG txn / drain-timeout FATAL.** **C3G H-01.A**: retained as the local FATAL control flag; the first-fault *record* is now sourced through the payload bundle below (`0x35` EPOCH_HANDOFF_STALE). |
| m16_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M05 first_fault aggregator (LEG_CTRL, same-domain) | **C3G H-01.A** M16 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via **LEG_CTRL** (clk_sys, no CDC; leg members M06/M07/M16/M13 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs), M13 joined LEG_CTRL per C3I). |
| m16_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** M16-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x45` DEBUG_ILLEGAL_IR (an `illegal_ir_o` event — undecoded IR), `0x35` EPOCH_HANDOFF_STALE (an `epoch_handoff_fatal_o` event — JTAG-txn epoch mismatch / drain-timeout; multi-producer M09/M12/M13/M16). |
| m16_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): `0x45` DEBUG_ILLEGAL_IR → `0xF9` debug_jtag; `0x35` EPOCH_HANDOFF_STALE → `0xF5` epoch_handoff (the machine-decidable source disambiguator for `0x35` is the syndrome `leg_id`). |
| m16_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** the offending outstanding JTAG-txn address at an epoch handoff (`0x35`), if any; `0` for `0x45` DEBUG_ILLEGAL_IR (non-address) and for a pure epoch-drain-timeout. |
| m16_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** syndrome: for `0x45` the offending IR value `{ir_value, ...}`; for `0x35` the disambiguation set `{side, old_epoch, new_epoch, stuck_epoch, leg_id}` (leg_id identifies M16 among the `0x35` producers). |
| m16_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3H F-03** per-producer event epoch: M16 stamps current_epoch_i[15:0] (its clk_sys domain current_epoch) into envelope[167:152] ATOMICALLY at fault detection; the aggregator compares it to the live clk_sys current_epoch and drops a stale event. NOT back-filled at aggregation time. |
| m16_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M05 LEG_CTRL sub-aggregator | **C3H F-05/F-01** hold-until-ack: M16 holds m16_first_fault_valid_o + the payload bundle + m16_first_fault_event_epoch_o stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_CTRL is same-domain (clk_sys), a plain register handshake, no CDC. |

## 2. Protocol / reset-epoch behavior
- TAP FSM: TLR/RTI/SelectDR/CaptureDR/ShiftDR/Exit1DR/PauseDR/Exit2DR/UpdateDR + IR equivalents.
- IR: mandatory EXTEST/SAMPLE/PRELOAD/BYPASS; private DEBUG_ACCESS for AXI-Lite gateway. **Illegal IR (any undecoded value) -> assert illegal_ir_o, force TAP IR<-BYPASS for the remainder of the DR scan, raise first-fault to M05** (C-06 G3 Round A 2026-07-12). See FSM.md §4.
- AXI-Lite gateway: 1 outstanding; issued into M06 ingress mux only when (lifecycle_i != LOCKED) && M06 owner==JTAG.
- **64-bit ingress zero-extension (Round C3D H-02)**: the JTAG debug master generates addresses natively 32-bit (the DR scan chain shifts a 32-bit address). At the M16→M06 ingress boundary the address is explicitly zero-extended to 64 bits: `AWADDR/ARADDR[63:0] = {32'h0, addr[31:0]}`. The M06 ingress port is therefore uniformly 64-bit across both masters (M13 and M16). By construction JTAG can NEVER set pa[63:32] ≠ 0 (the upper 32 bits are always zero), so a JTAG transaction ALWAYS passes the M06 upper-PA guard `pa[63:32]==0`; only the M06 aperture check `pa[31:16]==16'h4000` can reject it. WDATA/RDATA stay 32-bit.
- CDC-06: TCK->clk_sys via cbb_async_fifo_gray (Width=32, Depth=4); 20x frequency ratio guarantees no saturation.
- TRST_n is async-assert / TAP-only; never releases functional logic. **TRST arc (C-06, G3 Round A 2026-07-12)**: asserting TRST_n asynchronously forces the TAP FSM into TLR; any in-flight clk_sys-side AXI-Lite is left to drain via its own timeout; see FSM.md §5.
- **C-06 reset_epoch_handoff (G3 Round A 2026-07-12)**: every AXI-Lite req issued by the gateway is stamped with `current_epoch_i[15:0]`. The RESP is gated on epoch match: if a RESP arrives with a different epoch (meaning the chip crossed a reset boundary while a JTAG txn was outstanding), the gateway drains/aborts the txn and raises FATAL via `epoch_handoff_fatal_o`. See FSM.md §6.

## 3. Key parameters / dependencies
- CBB: cbb_async_fifo_gray @ cbb/rtl/gpgpu_chiplets_cbb.sv (Width=32, Depth=4, SyncStages=2).
- CBB: cbb_sync_2ff @ cbb/rtl/gpgpu_chiplets_cbb.sv (TAP reset sync).
- JtagEpochHandoffDrainTimeoutCycles = 32 (clk_sys cycles to abort a stale-epoch JTAG txn). The value 32 is unchanged; the drain counter `drain_abort_count_q` is `[5:0]` (6-bit, so 32 is representable, no wrap before threshold) and the FATAL compare is `>=` 6'd32, while the continue-arc guard is `< 6'd32` (a clean 0-outstanding abort on the same cycle wins over the timeout — see FSM.md §3.1/§6).
- Dependencies: top pads (TCK/TMS/TDI/TDO/TRST_n), M02 (clk_sys + current_epoch), M06 (ingress), M04 (lifecycle).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M16-F01 | SYS-066 | IEEE 1149.1-style TAP + mandatory IR (EXTEST/SAMPLE/PRELOAD/BYPASS) |
| REQ-M16-F02 | SYS-068 | AXI-Lite debug gateway (1 outstanding) into M06 when authorized |
| REQ-M16-F03 | SYS-014 | lifecycle gate: TEST/DEV only; LOCKED fail-closed |
| REQ-M16-F04 | SYS-073 | TRST_n async TAP-only reset; never releases functional logic |
| REQ-M16-F05 | SYS-066 | C-06 illegal-IR arc: undecoded IR -> illegal_ir_o + force BYPASS + first-fault |
| REQ-M16-F06 | SYS-014 | C-06 reset_epoch_handoff FSM: stamp/check epoch on JTAG txn, drain/abort on mismatch -> FATAL |
| REQ-M16-F07 | SYS-073 | C-06 TRST_n arc: TRST async-assert -> TAP->TLR; clk_sys AXI-Lite left to drain via its own timeout; TRST never releases clk_sys logic |
| REQ-M16-F08 | SYS-014 | **C3G H-01.A** M16 first-fault producer leg: `m16_first_fault_valid_o` + `{m16_first_fault_code_o, m16_first_fault_reqid_o, m16_first_fault_addr_o, m16_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 first_fault aggregator via **LEG_CTRL** (clk_sys same-domain, no CDC; leg members M06/M07/M16/M13 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs), M13 joined LEG_CTRL per C3I). M16 owns `0x45` DEBUG_ILLEGAL_IR (§3, from `illegal_ir_o`, reqid `0xF9`) and `0x35` EPOCH_HANDOFF_STALE (§3, from `epoch_handoff_fatal_o`, reqid `0xF5`; multi-producer M09/M12/M13/M16, disambiguated by syndrome `leg_id`). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. + m16_first_fault_event_epoch_o[15:0] (F-03, stamped from current_epoch_i) + m16_first_fault_ack_i (F-05 hold-until-ack); 168-bit envelope frozen atomically at fault detection, held until ack. |

## 5. First-fault producer leg (C3G H-01.A)

M16 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator via the **LEG_CTRL** sub-aggregator (clk_sys same-domain; leg members
M06/M07/M16/M13 per arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs) — no CDC; M13 joined LEG_CTRL per C3I; both M16 fault sources are already in
clk_sys). The `illegal_ir_o` (sticky) and `epoch_handoff_fatal_o` (FATAL) bits are
retained as local control flags; M16 now sources the record fields it owns through
this bundle. The aggregator merges LEG_CTRL with the other producer legs into the
single 152-bit `first_fault_evt_payload_i[151:0]` consumed by M05 (fault_code
encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M16 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M16-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x45` DEBUG_ILLEGAL_IR (an `illegal_ir_o` event — any undecoded IR value; §2), `0x35` EPOCH_HANDOFF_STALE (an `epoch_handoff_fatal_o` event — JTAG-txn epoch mismatch / drain-timeout via the C3F-frozen `drain_abort_count_q[5:0]` `>= 6'd32` compare, which is UNCHANGED). `0x35` is multi-producer (M09/M12/M13/M16). | never 0 on a real M16 fault |
| `requester_id[7:0]` | `0x45` → `0xF9` debug_jtag; `0x35` → `0xF5` epoch_handoff (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid; the `0x35` source disambiguator is the syndrome `leg_id`). | — |
| `address[63:0]` | The offending outstanding JTAG-txn address at an epoch handoff (`0x35`), if any. | `0` for `0x45` DEBUG_ILLEGAL_IR and for a pure epoch-drain-timeout |
| `syndrome[31:0]` | `0x45`: `{ir_value, ...}` (the offending IR); `0x35`: `{side, old_epoch, new_epoch, stuck_epoch, leg_id}` (leg_id = M16's identity among the `0x35` producers). | `0` if none |
| `launch_sequence[31:0]` | M16 does not own launch sequence; the aggregator fills it (0 for a debug/CDC fault). | M16 contributes 0 |
| `reset_cause[7:0]` | M16 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M16 contributes 0 |

**Hold-until-ack toward the aggregator**: M16 holds `m16_first_fault_valid_o` high
AND holds the payload bundle stable from assert until the LEG_CTRL sub-aggregator
acknowledges via `m16_first_fault_ack_i` (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). At most one un-ACKed
first-fault event; a second distinct fault (e.g. an epoch-handoff after an
illegal-IR) is held off until the current one is consumed. LEG_CTRL is same-domain
(clk_sys), so the bundle is a plain hold-until-ack register handoff — no CDC, no
multi-bit 2FF. The full 168-bit envelope `{event_epoch[15:0]=current_epoch_i, launch_sequence=0, fault_code, requester_id, address, syndrome, reset_cause=0}` is frozen ATOMICALLY at fault detection (single write-enable); `event_epoch` is sampled from `current_epoch_i` at capture (F-03), not back-filled at aggregation time.

> **Do NOT alter the C3F-closed drain-counter logic.** The
> `JtagEpochHandoffDrainTimeoutCycles = 32` counter `drain_abort_count_q` remains
> `[5:0]` (6-bit) with the FATAL compare `>= 6'd32` and continue-arc guard `< 6'd32`
> (§3, FSM.md §3.1/§6). This first-fault leg only adds the payload bundle sourcing;
> it does not touch the counter width or compare.

**Bindable assertion (C3G H-01.A / C3H F-03/F-05)**: `assert_m16_first_fault_payload_hold_until_ack`
— while `m16_first_fault_valid_o` is high, the four payload fields and
`m16_first_fault_event_epoch_o[15:0]` are held stable until the LEG_CTRL aggregator
ack `m16_first_fault_ack_i` (see verification.md).
