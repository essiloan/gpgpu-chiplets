---
title: "M06 ctrl_ingress_mux — MAS"
module_id: M06
module_name: ctrl_ingress_mux
clock_domain: clk_sys
status: complete
revision: "mas-v4-g3-round-c3f-2026-07-13-owner-o-bitfield-table-l01"
parent_authority: "../../arch_spec/SYS/system_architecture.md §4"
---

# M06 ctrl_ingress_mux — MAS

Single-active-owner quiescent switch between HIPI control master (via M13 CDC) and JTAG debug gateway (M16). Enforces one owner at a time; switch only at quiescent point (no outstanding AXI-Lite transactions).

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | |
| current_epoch_i[15:0] | in | 16 | clk_sys | rst_sys_n | M02 epoch bus | **C3H F-03** clk_sys current_epoch (same domain as the aggregator; no sync). M06 stamps this into `m06_first_fault_event_epoch_o` at fault detection for the aggregator's stale-epoch drop. |
| hipi_axil_m_*_i/_o | in/out | AXI4-Lite master bundle (**64-bit AWADDR/ARADDR**, 32-bit data) | clk_sys | rst_sys_n | M13 (CDC-04) | HIPI control master; carries genuine 64-bit system PA |
| jtag_axil_m_*_i/_o | in/out | AXI4-Lite master bundle (**64-bit AWADDR/ARADDR**, 32-bit data) | clk_sys | rst_sys_n | M16 (CDC-06) | JTAG debug master; addr zero-extended `{32'h0, addr[31:0]}` at M16 egress (pa[63:32] always 0) |
| fabric_axil_s_*_o/_i | out/in | AXI4-Lite slave bundle (**32-bit addr** — M06 egress, post-narrowing), 32-bit data | clk_sys | rst_sys_n | M07 master port | to control fabric; only qualified low-32 PA forwarded |
| pa_hi_violation_o | out | 1 | clk_sys | rst_sys_n | to M05 first-fault | **H-02 Round C3C** — ingress high-address qualifier: asserts when an inbound AW/AR PA has `pa[63:32]!=0` (or falls outside the CSR aperture range); M06 returns DECERR + first-fault and does NOT forward the low-32 PA to M07 |
| switch_req_i | in | 1 | clk_sys | rst_sys_n | M05 CSR | operator-initiated switch |
| quiescent_busy_o | out | 1 | clk_sys | rst_sys_n | to M05 | busy during drain |
| fatal_drain_stuck_o | out | 1 | clk_sys | rst_sys_n | to M05 first-fault | **Round B** — FATAL/terminal flag; cold-POR-only clear; M05 records as first-fault cause `M06_DRAIN_TIMEOUT` |
| owner_o[2:0] | out | 3 | clk_sys | rst_sys_n | to M05 status | single 3-bit owner status (M-02 Round C3C: the duplicate 2-bit `owner_o[1:0]` row is REMOVED — this is the sole owner_o port). See the packed bit-field table below — `[1:0]` is the owner id, `[2]` is the `fatal_drain_stuck_o` mirror; `[2]` is NOT a third owner-id bit. |
| m06_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M05 first_fault aggregator (LEG_CTRL, same-domain) | **C3G H-01.A** M06 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via LEG_CTRL (clk_sys, no CDC). Supersedes the two bare 1-bit flags `pa_hi_violation_o` / `fatal_drain_stuck_o` as the *first-fault source* — those two remain as the local DECERR/terminal control flags, but the record fields M06 owns are now sourced through this bundle. |
| m06_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** M06-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x36` CTRL_PA_HI_VIOLATION (a `pa_hi_violation_o` event — inbound PA with `pa[63:32]!=0` or out-of-aperture); `0x66` CTRL_DRAIN_STUCK (a `fatal_drain_stuck_o` event — DRAIN_FOR_SWITCH timeout terminal). |
| m06_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): a PA-high violation tied to a specific inbound AW/AR → the offending AXI ID (`0x00`–`0x17`) if the faulting context carries a transaction ID, else `0xF7` ctrl_drain (reserved log block); a `fatal_drain_stuck_o` event → `0xF7` (non-transaction). |
| m06_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** faulting address: the offending inbound 64-bit system PA for a `0x36` CTRL_PA_HI_VIOLATION; `0` for a `0x66` CTRL_DRAIN_STUCK (non-address availability fault). |
| m06_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** syndrome: for `0x36` the guard evidence `{pa_hi_nonzero, aperture_mismatch, owner_o[1:0], ...}`; for `0x66` the drain evidence `{drain_count_at_timeout, target_owner_q, ...}`; `0` if none. |
| m06_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3H F-03** per-producer event epoch: M06 stamps `current_epoch_i[15:0]` into this field ATOMICALLY at fault detection (envelope[167:152]); the aggregator compares it to the live clk_sys current_epoch and drops a stale event. NOT back-filled at aggregation time. |
| m06_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M05 LEG_CTRL sub-aggregator | **C3H F-05/F-01** hold-until-ack: M06 holds `m06_first_fault_valid_o` + the payload bundle + `m06_first_fault_event_epoch_o` stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_CTRL is same-domain (clk_sys), a plain register handshake, no CDC. |

### 1.1 `owner_o[2:0]` packed bit-field encoding (L-01 Round C3F)

`owner_o[2:0]` is a **packed field**, NOT a 3-bit owner-id integer. An RTL generator MUST decode it as two independent sub-fields — reading `owner_o[2]` as a high owner-id bit is a defect (it would misread e.g. owner_o=3'b101 as owner-id 5 instead of "hipi + drain-stuck").

| Bits | Sub-field | Encoding | Meaning |
|---|---|---|---|
| `[1:0]` | owner id | `2'b00` = none / `2'b01` = hipi / `2'b10` = jtag / `2'b11` = reserved (illegal — never driven) | which master currently owns the control fabric |
| `[2]` | `fatal_drain_stuck_o` mirror | `1'b0` = not stuck / `1'b1` = FATAL_DRAIN_STUCK terminal reached | mirror of the `fatal_drain_stuck_o` port (Round B drain-timeout terminal); lets M05 read owner + drain-stuck fatal in one status word |

- Width: `owner_o[1:0]` (owner id) ‖ `owner_o[2]` (drain-stuck fatal). Total 3 bits.
- `[2]` and `[1:0]` are independent: e.g. `3'b110` = jtag owner + drain-stuck fatal; `3'b101` = hipi owner + drain-stuck fatal; `3'b000` = none + not-stuck.
- Consumers MUST mask: owner-id = `owner_o[1:0]`; drain-stuck = `owner_o[2]`. Do NOT interpret `owner_o[2:0]` as a single 0–7 owner enumeration.

## 2. Protocol / reset-epoch behavior
- Default owner = HIPI after boot; JTAG can request switch at quiescent point.
- Quiescent point: no outstanding AW+W, no outstanding AR, all B/R consumed.
- Switch is atomic: complete the in-flight transaction, then swap owner.
- LOCKED lifecycle forces owner=none (M04 enforces).
- **Full-duplex response return (Round C3E H-A)**: M06's HIPI-master port (`hipi_axil_m_*`) is a full
  5-channel AXI-Lite master bundle — it forwards AW/W/AR to M07 and returns **B (BRESP) and R
  (RDATA[31:0]+RRESP)** back toward the M13 CDC bridge. The read/write response produced by M07 →
  M05/M08 (RDATA/BRESP/RRESP) is routed by M06 to whichever master currently owns the fabric; on the
  HIPI path that response is what M13 packs into its 51-bit reverse response mailbox
  (`{epoch, is_read, resp=RRESP|BRESP, rdata=RDATA}`) to drive the M11 ctrl master's R/B channels.
  M06 does NOT drop or reorder responses; every accepted AW+W/AR produces exactly one B/R that M06
  returns to the owning master (single-outstanding on the HIPI path via M13). This makes the CDC-04
  `response_correlation` + `read_data_return` guarantees realizable end-to-end (closes H-A).
- **Drain is bounded (Round B)**: DRAIN_FOR_SWITCH may not wait indefinitely. If quiescence is not reached within `DRAIN_TIMEOUT_CYCLES=64` clk_sys cycles, M06 enters FATAL_DRAIN_STUCK (terminal; cold-POR-only exit). Ingress is hard-gated to DECERR on any AW/AR; `fatal_drain_stuck_o` raised to M05 as a first-fault source.
- **Ingress high-address qualification (H-02 Round C3C, port widths pinned Round C3D)**: M06 is the ingress point from HIPI-control (via M13) and JTAG (via M16), and is the **SOLE legal narrowing boundary** in the control plane. Its ingress ports (`hipi_axil_m_*`, `jtag_axil_m_*`) are **64-bit addr** (matching M13's genuine 64-bit ctrl path and M16's zero-extended addr); its egress port (`fabric_axil_s_*` to M07) is **32-bit addr**. Before forwarding any AW/AR to M07, M06 qualifies the inbound 64-bit system PA:
  - the system PA is 64-bit; M06 checks `pa[63:32] == 0`. If `pa[63:32] != 0`, M06 returns **DECERR (2'b11)** + first-fault (`pa_hi_violation_o`) and does NOT forward the low-32 PA — no silent 32-bit truncation, no transaction reaches M07.
  - M06 also range-qualifies against the CSR aperture (`addr[31:16]==0x4000`); an out-of-aperture PA is DECERR'd + first-fault at ingress. (M07 performs a DEFENSIVE re-check of the same prefix — see M07 MAS §2.1.)
  - Only a qualified transaction (`pa[63:32]==0` AND `pa[31:16]==16'h4000`) has its low-32 `addr[31:0]` forwarded to M07. The 64→32 narrowing happens HERE and ONLY here.
  - Assertion `assert_m06_pa_hi_zero_qualified`: for any inbound AW/AR with `pa[63:32]!=0`, `pa_hi_violation_o` asserts, the fabric response is DECERR (2'b11), first-fault is raised, and NO transaction is forwarded to M07 (no low-32 PA leaks downstream). (Recorded in verification.md §1.)

## 3. Key parameters / dependencies
- DRAIN_TIMEOUT_CYCLES = 64 (clk_sys). Rationale: 4× the worst-case single-outstanding AXI-Lite B-latency (16 cyc) for 2× margin; non-recoverable beyond this.
- `SYS_PA_WIDTH = 64`; `APERTURE_PREFIX = 16'h4000` (H-02 Round C3C) — ingress ports are 64-bit addr; PA-high guard checks `pa[63:32]==0` and range-qualifies `addr[31:16]==APERTURE_PREFIX` before forwarding the narrowed low-32 `addr[31:0]` to M07 (32-bit egress). M06 is the SOLE 64→32 narrowing boundary; M07/M05/M08 below it are 32-bit and never see pa[63:32].
- Dependencies: M02 (clock), M13 (HIPI control), M16 (JTAG), M07 (fabric), M05 (status + first-fault + `pa_hi_violation_o`), M03 (C-04 watchdog observes fatal_drain_stuck_o).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M06-F01 | SYS-022 | single active owner quiescent switch |
| REQ-M06-F02 | SYS-022 | independent control fabric usable under DRAM saturation (delegated to M07) |
| REQ-M06-F06 | SYS-014 | **Round B** — bounded drain budget (`DRAIN_TIMEOUT_CYCLES=64`); timeout → FATAL_DRAIN_STUCK terminal (cold-POR-only exit); first-fault to M05; LOCKED cannot enter drain |
| REQ-M06-F07 | SYS-008 | **H-02 Round C3C** — ingress high-address qualification: `pa[63:32]==0` guard + `addr[31:16]==0x4000` aperture-range qualify before forwarding low-32 PA to M07; violation → DECERR + first-fault (`pa_hi_violation_o`), no silent truncation, no downstream leak |
| REQ-M06-F08 | SYS-022 | **Round C3E H-A** — full-duplex response return: M06's HIPI/JTAG master ports return B (BRESP) and R (RDATA[31:0]+RRESP) from M07/M05/M08 to the owning master; exactly one B/R per accepted AW+W/AR, none dropped/reordered; this is what M13 packs into the 51-bit reverse response mailbox to drive M11's B/R (realizes CDC-04 response_correlation + read_data_return) |
| REQ-M06-F09 | SYS-014 | **C3G H-01.A** M06 first-fault producer leg: `m06_first_fault_valid_o` + `{m06_first_fault_code_o, m06_first_fault_reqid_o, m06_first_fault_addr_o, m06_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 first_fault aggregator via **LEG_CTRL** (clk_sys same-domain, no CDC; leg members M06/M07/M16/M13 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs), M13 joined LEG_CTRL per C3I). M06 owns `0x36` CTRL_PA_HI_VIOLATION (§3, from `pa_hi_violation_o`) and `0x66` CTRL_DRAIN_STUCK (§3, from `fatal_drain_stuck_o`). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. |

## 5. First-fault producer leg (C3G H-01.A)

M06 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator via the **LEG_CTRL** sub-aggregator (clk_sys same-domain; leg members
M06/M07/M16/M13 per arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs) — no CDC; M13 joined LEG_CTRL per C3I). It supersedes the *first-fault source*
role of the two bare 1-bit flags (`pa_hi_violation_o`, `fatal_drain_stuck_o`),
which remain as the local DECERR / terminal control flags; M06 now sources the
record fields it owns through this bundle. The aggregator merges LEG_CTRL with the
other producer legs into the single 152-bit `first_fault_evt_payload_i[151:0]`
consumed by M05 (fault_code encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M06 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M06-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x36` CTRL_PA_HI_VIOLATION (a `pa_hi_violation_o` event — inbound `pa[63:32]!=0` or out-of-aperture), `0x66` CTRL_DRAIN_STUCK (a `fatal_drain_stuck_o` event — DRAIN_FOR_SWITCH timeout terminal). | never 0 on a real M06 fault |
| `requester_id[7:0]` | `0x36` PA-high violation tied to an inbound AW/AR carrying a transaction ID → the offending AXI ID (`0x00`–`0x17`); otherwise (`0x36` with no txn context, or `0x66` drain-stuck) → `0xF7` ctrl_drain (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid reserved log block). | — |
| `address[63:0]` | The offending inbound 64-bit system PA for `0x36` CTRL_PA_HI_VIOLATION. | `0` for `0x66` CTRL_DRAIN_STUCK (non-address availability fault) |
| `syndrome[31:0]` | `0x36`: `{pa_hi_nonzero, aperture_mismatch, owner_o[1:0], ...}`; `0x66`: `{drain_count_at_timeout, target_owner_q, ...}`. | `0` if none |
| `launch_sequence[31:0]` | M06 does not own launch sequence; the aggregator fills it (0 for a ctrl-plane fault). | M06 contributes 0 |
| `reset_cause[7:0]` | M06 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M06 contributes 0 |

**Hold-until-ack toward the aggregator**: M06 holds `m06_first_fault_valid_o` high
AND holds the payload bundle + `m06_first_fault_event_epoch_o[15:0]` stable from
assert until the LEG_CTRL sub-aggregator asserts `m06_first_fault_ack_i`
(bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). At most one un-ACKed
first-fault event; a second distinct fault (e.g. a drain-stuck after a PA-high) is
held off until the current one is consumed. LEG_CTRL is same-domain (clk_sys), so
the bundle is a plain hold-until-ack register handoff — no CDC, no multi-bit 2FF.

**Atomic envelope freeze (C3H F-03)**: on the fault-detection cycle M06 latches the
full 168-bit envelope `{event_epoch[15:0]=current_epoch_i, launch_sequence=0,
fault_code, requester_id, address, syndrome, reset_cause=0}` in ONE cycle; the
event_epoch is the real per-producer epoch source (`current_epoch_i`) sampled at
capture, NOT back-filled from live clk_sys state at aggregation time.

**Bindable assertion (C3G H-01.A / C3H)**: `assert_m06_first_fault_payload_hold_until_ack`
— while `m06_first_fault_valid_o` is high, the four payload fields AND
`m06_first_fault_event_epoch_o` are held stable until `m06_first_fault_ack_i`
(see verification.md §1).
