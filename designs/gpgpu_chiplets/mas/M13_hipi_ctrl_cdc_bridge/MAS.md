---
title: "M13 hipi_ctrl_cdc_bridge — MAS"
module_id: M13
module_name: hipi_ctrl_cdc_bridge
clock_domain: clk_hipi <-> clk_sys (CDC-04)
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc-c3i-f02-leg-ctrl-samedomain"
parent_authority: "../../arch_spec/SYS/clock_reset_crossing_matrix.yaml CDC-04"
---

# M13 hipi_ctrl_cdc_bridge — MAS

FULL BIDIRECTIONAL single-outstanding AXI4-Lite async CDC bridge between clk_hipi (M11 ctrl master) and clk_sys (M06 ingress mux). Uses TWO independent `cbb_req_ack_sync` bundled-data 4-phase handshake instances (payload held in source domain): a **request mailbox** (clk_hipi→clk_sys, DataWidth=120) and a **response mailbox** (clk_sys→clk_hipi, DataWidth=51). Adds a `reset_epoch_handoff` FSM (C-05, G3 Round A 2026-07-12) mirroring the M09/M12 pattern; the epoch is now carried IN the request/response payloads (16-bit) and correlated end-to-end.

> **G3 Directed Fix Round C3E (2026-07-12)** — M13 is rebuilt as a full-duplex AXI4-Lite CDC
> bridge, closing the post-C3D review's H-A/M-A/L-A/L-B:
> - **H-A (was HIGH)**: the withdrawn single-mailbox design packed a FORWARD request word and returned
>   only a 1-bit ack, so control-plane READs had NO path to return RDATA[31:0] to the requesting
>   HIPI/JTAG master. FIXED: a dedicated 51-bit response mailbox (clk_sys→clk_hipi) transports
>   RDATA[31:0]+RRESP (read) / BRESP (write) back and drives the M11 ctrl master's B and R channels.
> - **M-A**: the withdrawn 107-bit word replaced WSTRB[3:0] with an opaque WR+rsv[6:0] filler,
>   destroying byte-lane info. FIXED: the 120-bit request word carries WSTRB[3:0] bit-for-bit, so
>   M05's "sub-word write to status CSR → DECERR" rule is enforceable on HIPI/JTAG control accesses.
> - **L-A**: CDC-04 `area_delta_vs_prior` updated (was stale "none").
> - **L-B**: the legacy 2-bit `reset_epoch_o` port is REMOVED entirely; only the 16-bit epoch remains.
> All prior `73/75/103/107`, "status return 8-bit", "no return-data path", and the legacy 2-bit
> `reset_epoch_o` are tombstoned (see §3 + mas/interfaces/axi4_lite_32.yaml `_withdrawn_*`).

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_hipi_i, rst_hipi_ni | in | 1+1 | clk_hipi | rst_hipi_n | M02 | src side (request), dst side (response) |
| clk_sys_i, rst_sys_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | dst side (request), src side (response) |
| s_axil_*_i/_o | in/out | AXI4-Lite slave (64-bit AWADDR/ARADDR, 32-bit WDATA/**RDATA**, WSTRB[3:0]) | clk_hipi | rst_hipi_n | M11 ctrl master | full 5-channel slave (AW/W/B/AR/R); 1 outstanding |
| m_axil_*_o/_i | out/in | AXI4-Lite master (64-bit AWADDR/ARADDR, 32-bit WDATA/**RDATA**, WSTRB[3:0]) | clk_sys | rst_sys_n | M06 ingress mux | full 5-channel master (AW/W/B/AR/R); 1 outstanding |
| sticky_event_i, sticky_event_o | in/out | 1 | per-domain | per-domain | M11->M05 | event no-loss CDC (toggle handshake) |
| **current_epoch_hipi_i[15:0]** | **in** | **16** | **clk_hipi** | **rst_hipi_n** | **M02 epoch bus** | **C-05: HIPI-side current_epoch (2ff-synced in clk_hipi); stamped onto the request payload at allocation** |
| **current_epoch_sys_i[15:0]** | **in** | **16** | **clk_sys** | **rst_sys_n** | **M02 epoch bus** | **C-05: sys-side current_epoch (same clk_sys as M02, no extra sync); stamped onto the response payload** |
| **epoch_handoff_fatal_o** | **out** | **1** | **per-domain** | **per-domain** | **to M05** | **C-05: epoch-mismatch/drain-timeout FATAL (first-fault tagged with both-side epochs).** **C3G H-01.A**: retained as the local FATAL control flag; the first-fault *record* is now sourced through the payload bundle below (`0x35` EPOCH_HANDOFF_STALE). |
| m13_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M01 first_fault aggregator (LEG_CTRL) | **C3G H-01.A / C3I F-02** M13 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M01 aggregator via **LEG_CTRL** (clk_sys same-domain; arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs)). The record fields are presented in clk_sys — the sys-side `reset_epoch_handoff` FSM is where the mismatch/drain-timeout is detected — so this is a plain same-domain register handshake that does NOT traverse a CDC (NO `u_ff_cdc_hipi`). C3I F-02: this first-fault leg moved LEG_HIPI→LEG_CTRL because the event is clk_sys-native. |
| m13_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** M13-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x35` EPOCH_HANDOFF_STALE (an `epoch_handoff_fatal_o` event — request/response epoch mismatch or `reset_epoch_handoff` drain timeout). `0x35` is a multi-producer protocol code (M09/M12/M13/M16), disambiguated by requester_id `0xF5` + the syndrome fields. |
| m13_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): `0xF5` epoch_handoff (the reserved-log code shared by all `0x35` producers M09/M12/M13/M16; the machine-decidable source disambiguator is the syndrome `leg_id`). |
| m13_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** the offending outstanding transaction's address at the epoch handoff, if any; `0` for a pure epoch-drain-timeout (non-address). |
| m13_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** the `0x35` disambiguation syndrome (arch_spec/ID/error_code.yaml fault_code_numeric_map): `{side, old_epoch, new_epoch, stuck_epoch, leg_id}` — `side` = request(clk_hipi)/response(clk_sys) side; `old_epoch`/`new_epoch` = the mismatched stamped-vs-local epochs; `stuck_epoch` = the epoch that failed to drain; `leg_id` identifies M13 among the `0x35` producers. |
| m13_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M01 first_fault aggregator (LEG_CTRL) | **C3H F-03** per-producer event epoch: M13 stamps `current_epoch_sys_i[15:0]` (its clk_sys-side current_epoch, same domain as the M01 aggregator) into envelope[167:152] ATOMICALLY at fault detection; the aggregator ages/drops a stale (cross-reset-boundary) event. NOT back-filled at aggregation time. |
| m13_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M01 LEG_CTRL sub-aggregator | **C3H F-05/F-01 / C3I F-02** hold-until-ack: M13 holds `m13_first_fault_valid_o` + the payload bundle + `m13_first_fault_event_epoch_o` stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). The record fields are already in clk_sys (same domain as M01), so this is a plain same-domain register handshake — the M13 first-fault leg is **LEG_CTRL**, does NOT traverse a CDC (no `u_ff_cdc_hipi`), and does NOT traverse the M13 120/51 data mailboxes (F-07: escape independent of the ctrl datapath). |

> **L-B Round C3E — legacy `reset_epoch_o[1:0]` REMOVED.** The former 2-bit per-side
> `reset_epoch_o` port is deleted entirely (it was "back-compat telemetry" only and a reader could
> mis-wire it into epoch logic). A grep confirmed NO active consumer routes M13 `reset_epoch_o` into
> logic (M05 consumes the 16-bit `current_epoch_*` / `epoch_handoff_fatal_o`, not a 2-bit M13 port).
> ONLY the 16-bit current/request/response epoch remains for the handoff; observability of the epoch
> handoff state is via `epoch_handoff_fatal_o` + the FSM state (DFT §1).

## 2. Protocol / reset-epoch behavior

### 2.1 Full-duplex single-outstanding mailbox pair (H-A closure)
- **Source (clk_hipi) side latches AW and W SEPARATELY** (either order). A **write command** is
  assembled ONLY when BOTH AW and W have been latched. An **AR** assembles a **read command**
  independently. The bridge is STRICTLY single-outstanding: while a transaction is pending (request
  issued into the request mailbox, response not yet returned via the response mailbox) M13 does NOT
  accept a second transaction (write or read) — `s_axil_awready/wready/arready` deassert while busy.
- **Request mailbox** (`cbb_req_ack_sync` DataWidth=120, clk_hipi→clk_sys): payload
  `{ epoch[15:0], is_write[0], addr[63:0], prot[2:0], wdata[31:0], wstrb[3:0] }`. Held in the source
  (clk_hipi) domain via the CBB's bundled-data hold register from req assertion until ack. WSTRB[3:0]
  is preserved bit-for-bit (M-A). `is_write=1` ⇒ write (AW+W), `is_write=0` ⇒ read (AR); read leaves
  wdata/wstrb as don't-care (transported but ignored by the dst).
- **Response mailbox** (`cbb_req_ack_sync` DataWidth=51, clk_sys→clk_hipi): payload
  `{ epoch[15:0], is_read[0], resp[1:0], rdata[31:0] }`. After the clk_sys side runs the AXI-Lite
  master transaction (m_axil_* → M06 → M07 → M05/M08) and collects **RDATA/BRESP/RRESP**, M13 packs
  the 51-bit response and hands it back. Write response: `resp=BRESP, rdata=0, is_read=0`. Read
  response: `rdata=RDATA[31:0], resp=RRESP, is_read=1`.
- **clk_hipi side unpacks** the response mailbox and **drives the M11 ctrl master's B and R channels**:
  `is_read=1` → drive R (RDATA=rdata, RRESP=resp, RVALID); `is_read=0` → drive B (BRESP=resp, BVALID).
- **Response correlation (1:1)**: exactly ONE response is produced per accepted request; a response is
  never dropped, and two responses are never emitted for one request. Single-outstanding makes the
  correlation trivial (the single pending request is the only outstanding context). The epoch carried
  in the response MUST equal the epoch stamped on the pending request (see §2.2).
- **Forbidden by contract** (bindable, verification.md): multi-bit 2FF for either payload (payload MUST
  go through the CBB bundled-data hold register, never raw 2FF); overwriting a pending payload;
  dropping a response; emitting two responses for one request.

### 2.2 Epoch + reset (unified 16-bit; L-B closure)
- The epoch is stamped on the request at allocation from `current_epoch_hipi_i[15:0]` and carried IN
  the 120-bit request payload. The clk_sys side compares it against `current_epoch_sys_i[15:0]`; the
  response returns the SAME epoch (carried in the 51-bit response payload).
- **On epoch mismatch** (request stamped_epoch != local epoch at the receiving side, OR a returning
  response whose epoch != the pending request's stamped epoch): drop the stale request/response, raise
  first-fault, and produce the single terminal per the existing frozen EPOCH_FATAL policy. A
  mismatched response is NEVER delivered to M11 (no stale B/R beat reaches the ctrl master).
- **cbb_req_ack_sync holds bundled data in source domain**; req level crosses via 2-stage sync; ack
  level returns via 2-stage sync. This holds for BOTH mailboxes (request src=clk_hipi, response
  src=clk_sys).
- **Sticky-event no-loss**: events from clk_hipi (link state changes) cross via a req/ack toggle
  handshake (cbb_pulse_toggle_sync equivalent), independent of the AXI-Lite mailboxes.
- Reset: both-side drain (bounded; trivial for the 1-OS mailbox pair) + epoch handling per the
  `reset_epoch_handoff` FSM (FSM.md §2), which now handles BOTH mailboxes (request AND response).
- **C-05 reset_epoch_handoff (G3 Round A, extended Round C3E)**: per-side FSM mirrors M09/M12. Every
  request is stamped with `current_epoch_hipi_i`; the receiving (clk_sys) side checks it against
  `current_epoch_sys_i`; on mismatch the transaction is drained and not forwarded; the response path
  likewise validates the returned epoch before driving M11. On drain timeout → FATAL via
  `epoch_handoff_fatal_o`. See FSM.md §2.

## 3. Key parameters / dependencies
- **RequestDataWidth = 120** (packed: `epoch[15:0] + is_write[0] + addr[63:0] + prot[2:0] +
  wdata[31:0] + wstrb[3:0]`; sum 16+1+64+3+32+4 = 120). clk_hipi→clk_sys.
- **ResponseDataWidth = 51** (packed: `epoch[15:0] + is_read[0] + resp[1:0] + rdata[31:0]`; sum
  16+1+2+32 = 51). clk_sys→clk_hipi.
  > **Tombstone (Round C3E)**: the withdrawn single-mailbox `DataWidth=107` (AWADDR[63:0]+AWPROT[2:0]+
  > WDATA[31:0]+WR[0]+rsv[6:0]) with an 8-bit / 1-bit-ack status return is SUPERSEDED. It dropped
  > WSTRB[3:0] (M-A) and had no RDATA[31:0] return path (H-A). Any prior `73`/`75`/`103`/`107`,
  > "status return 8-bit (bresp/rresp)", "no return-data path", and the "sized at the WIDER
  > direction / single cbb_req_ack_sync" scheme are ALL tombstones — see
  > mas/interfaces/axi4_lite_32.yaml `_withdrawn_single_packed_word_provenance`.
- WSTRB[3:0] is transported bit-for-bit in the request payload (NEVER a WR+rsv scheme) — M-A.
- Epoch (16-bit) is carried IN both payloads (request + response) and correlated end-to-end; the
  legacy 2-bit `reset_epoch_o` port is removed (L-B).
- SyncStages = 2 (each mailbox).
- EpochHandoffDrainTimeoutCycles = 32 (per-side; bounds the 1-OS mailbox-pair drain on epoch change). The value 32 is unchanged; the drain counter `epoch_drain_count_q` is `[5:0]` (6-bit, so 32 is representable, no wrap before threshold) and the FATAL compare is `>=` 6'd32 (a clean drain that empties the mailbox on the same cycle wins over the timeout — see FSM.md §2).
- CBB: `cbb_req_ack_sync` @ cbb/rtl/cdc/cbb_req_ack_sync.sv (PascalCase params) — TWO instances
  (request 120, response 51).
- Dependencies: M02 (clock/reset + current_epoch), M11 (ctrl master B/R recovery), M06 (ingress mux).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M13-F01 | SYS-022 | 1-OS full-duplex AXI-Lite async CDC (request 120b + response 51b mailboxes; read-data return + response-correlation) + sticky-event no-loss (CDC-04) — H-A/M-A closed Round C3E |
| REQ-M13-F02 | SYS-015 | C-05: reset_epoch_handoff FSM over BOTH mailboxes — stamp/check 16-bit epoch on request + response, drain on epoch change, timeout -> FATAL; legacy 2-bit reset_epoch_o removed (L-B) |
| REQ-M13-F03 | SYS-015/014 | **C3G H-01.A / C3H F-03/F-07 / C3I F-02** M13 first-fault producer leg: `m13_first_fault_valid_o` + `{m13_first_fault_code_o, m13_first_fault_reqid_o, m13_first_fault_addr_o, m13_first_fault_syndrome_o}` + `m13_first_fault_event_epoch_o[15:0]` (F-03, stamped `current_epoch_sys_i` at capture) + `m13_first_fault_ack_i`, hold-until-ack toward the M01 first_fault aggregator via **LEG_CTRL** (C3I F-02: clk_sys-native event → clk_sys same-domain control leg; record fields in clk_sys — plain same-domain register handshake, NO CDC, NO `u_ff_cdc_hipi`; **F-07: escape independent of the 120/51 ctrl data mailboxes**). Within LEG_CTRL the member order is M06 > M07 > M16 > M13 (M13 lowest). M13 owns `0x35` EPOCH_HANDOFF_STALE (§3, from `epoch_handoff_fatal_o`; multi-producer M09/M12/M13/M16, disambiguated by requester_id `0xF5` + syndrome `{side,old_epoch,new_epoch,stuck_epoch,leg_id}`) — the code is UNCHANGED; only its aggregator leg moved LEG_HIPI→LEG_CTRL. Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. |

## 5. First-fault producer leg (C3G H-01.A / C3I F-02 — LEG_CTRL, same-domain)

M13 presents a first-fault EVENT (valid + payload bundle) to the M01 fault
aggregator via the **LEG_CTRL** sub-aggregator (clk_sys same-domain; frozen
matrix §2). The record fields are presented in **clk_sys** — the sys-side
`reset_epoch_handoff` FSM is where the epoch mismatch / drain-timeout is
detected — so this bundle is a plain same-domain register handshake that does
**NOT** traverse a CDC (**NO `u_ff_cdc_hipi`** for the M13 first-fault leg). **C3I
F-02**: the leg moved LEG_HIPI→LEG_CTRL because the M13 first-fault event is
clk_sys-native. Within LEG_CTRL the member order is **M06 > M07 > M16 > M13**
(M13 is the lowest-priority member). The `epoch_handoff_fatal_o` bit is retained
as the local FATAL control flag; M13 now sources the record fields it owns
through this bundle. The M01 aggregator merges LEG_CTRL with the other producer
legs into the single 152-bit `first_fault_evt_payload_i[151:0]` consumed by M05
(fault_code encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M13 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M13-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x35` EPOCH_HANDOFF_STALE (an `epoch_handoff_fatal_o` event — request/response epoch mismatch, OR `reset_epoch_handoff` drain-timeout via the C3F-frozen `epoch_drain_count_q[5:0]` `>= 6'd32` compare, which is UNCHANGED). `0x35` is multi-producer (M09/M12/M13/M16). | never 0 on a real M13 fault |
| `requester_id[7:0]` | `0xF5` epoch_handoff (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid reserved-log code shared by all `0x35` producers; the machine-decidable source disambiguator is the syndrome `leg_id`). | — |
| `address[63:0]` | The offending outstanding transaction's address at the epoch handoff, if any. | `0` for a pure epoch-drain-timeout (non-address) |
| `syndrome[31:0]` | The `0x35` disambiguation set (arch_spec/ID/error_code.yaml fault_code_numeric_map): `{side, old_epoch, new_epoch, stuck_epoch, leg_id}` — `side` = request(clk_hipi)/response(clk_sys); `old_epoch`/`new_epoch` = mismatched stamped-vs-local epochs; `stuck_epoch` = the epoch that failed to drain; `leg_id` = M13's identity among the `0x35` producers. | `0` if none |
| `launch_sequence[31:0]` | M13 does not own launch sequence; the aggregator fills it (0 for a CDC-bridge fault). | M13 contributes 0 |
| `reset_cause[7:0]` | M13 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M13 contributes 0 |

**Hold-until-ack toward the aggregator**: M13 holds `m13_first_fault_valid_o` high
AND holds the payload bundle + `m13_first_fault_event_epoch_o` stable from assert
until `m13_first_fault_ack_i` (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). At most
one un-ACKed first-fault event outstanding. **C3H F-03**: the full 168-bit envelope
`{event_epoch=current_epoch_sys_i, launch_sequence=0, fault_code=0x35, requester_id=
0xF5, address, syndrome, reset_cause=0}` is frozen ATOMICALLY on the fault-detection
cycle (single write-enable), NOT back-filled at aggregation time. The record fields
are in clk_sys (the sys-side handoff FSM's own domain, same as the M01 aggregator),
so the first-fault leg is a plain same-domain register handshake and introduces no
additional multi-bit 2FF. **C3H F-07 / C3I F-02**: the first-fault leg is a
clk_sys-native LEG_CTRL event, independent of the M13 120/51 data mailboxes — it
does NOT ride the control datapath, so a busy / EPOCH_DRAIN / EPOCH_FATAL data
mailbox cannot block the first-fault escape, and it does NOT traverse `u_ff_cdc_hipi`
(the M13 first-fault record is detected and presented in clk_sys; there is no
clk_hipi-side first-fault leg for M13).

> **Do NOT alter the C3F-closed drain-counter logic.** The
> `EpochHandoffDrainTimeoutCycles = 32` drain counter `epoch_drain_count_q` remains
> `[5:0]` (6-bit) with the FATAL compare `>= 6'd32` (a clean same-cycle drain wins
> over the timeout — §3, FSM.md §2). This first-fault leg only adds the payload
> bundle sourcing; it does not touch the counter width or compare.

**Bindable assertions (C3G H-01.A / C3H F-03/F-07)**:
- `assert_m13_first_fault_payload_hold_until_ack` — while `m13_first_fault_valid_o`
  is high, the four payload fields + `m13_first_fault_event_epoch_o` are held stable
  until `m13_first_fault_ack_i` (see verification.md).
- `assert_m13_first_fault_event_epoch_stamped_at_capture` (F-03) — on the
  fault-detection cycle `m13_first_fault_event_epoch_o == current_epoch_sys_i`
  sampled that cycle, not updated while valid is high (atomic, no back-fill).
- `assert_m13_first_fault_escape_independent_of_data_mailbox` (F-07) — the
  first-fault valid/ack handshake shares no backpressure with the 120/51 data
  mailboxes; a busy / EPOCH_DRAIN / EPOCH_FATAL data mailbox does not delay the
  first-fault event beyond its bounded same-domain ack.
