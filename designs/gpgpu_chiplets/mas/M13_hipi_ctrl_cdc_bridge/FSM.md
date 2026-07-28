---
title: "M13 hipi_ctrl_cdc_bridge — FSM"
module_id: M13
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc"
---

# M13 hipi_ctrl_cdc_bridge — FSM

M13 uses TWO `cbb_req_ack_sync` (4-phase handshake) instances — a **request mailbox** (clk_hipi→clk_sys, DataWidth=120) and a **response mailbox** (clk_sys→clk_hipi, DataWidth=51). Each CBB owns its req/ack level FSM internally. On top of the CBBs, M13 owns (a) a clk_hipi-side **AW/W-join + transaction-issue FSM** that enforces single-outstanding and drives the M11 B/R channels from the response mailbox, and (b) a `reset_epoch_handoff` FSM (C-05, G3 Round A 2026-07-12, extended Round C3E to cover BOTH mailboxes) mirroring M09/M12.

## 0. Transaction-issue / AW-W-join FSM (clk_hipi side; Round C3E; REQ-M13-F01)

Enforces the single-outstanding invariant and the read-data return path. `aw_latched_q` / `w_latched_q` latch the AW and W beats SEPARATELY (either order); a write is issued only when BOTH are present. An AR issues a read independently.

### 0.1 State encoding (3-bit)

| State | Meaning |
|---|---|
| ACCEPT | idle; accept AW and/or W and/or AR. awready/wready/arready asserted (subject to the AW/W-join rule). No transaction pending. |
| REQ_ISSUE | a full command (write = AW+W both latched, or read = AR) is assembled; drive the request mailbox `req_src_i` with the 120-bit payload; assert epoch stamp. |
| WAIT_RESP | request mailbox ack seen (dst accepted); waiting for the response mailbox to deliver the 51-bit response. STRICTLY single-outstanding: no new AW/W/AR accepted (awready/wready/arready=0). |
| DRIVE_RESP | response mailbox delivered; unpack; drive M11 B (is_read=0) or R (is_read=1); wait for BREADY/RREADY. |

### 0.2 Transition table

| Current | Event | Next | Action |
|---|---|---|---|
| ACCEPT | AWVALID (write, W not yet latched) | ACCEPT | latch `aw_latched_q` + AW fields; assert awready 1 beat |
| ACCEPT | WVALID (write, AW not yet latched) | ACCEPT | latch `w_latched_q` + WDATA/WSTRB; assert wready 1 beat |
| ACCEPT | AW and W BOTH latched | REQ_ISSUE | assemble write command: `{epoch, is_write=1, addr, prot, wdata, wstrb}` |
| ACCEPT | ARVALID | REQ_ISSUE | assemble read command: `{epoch, is_write=0, addr, prot, wdata=X, wstrb=X}`; assert arready 1 beat |
| REQ_ISSUE | request mailbox `ready_src_o` high | WAIT_RESP | assert `req_src_i` with the 120-bit payload; clear aw/w latches; deassert awready/wready/arready (single-outstanding) |
| WAIT_RESP | response mailbox `req_dst_o` high (51-bit response arrived) | DRIVE_RESP | unpack `{epoch, is_read, resp, rdata}`; validate epoch (§2); ack the response mailbox |
| DRIVE_RESP | is_read=0 AND BREADY | ACCEPT | drive BRESP=resp, BVALID; on handshake return to ACCEPT (ready to accept next txn) |
| DRIVE_RESP | is_read=1 AND RREADY | ACCEPT | drive RDATA=rdata, RRESP=resp, RVALID; on handshake return to ACCEPT |

### 0.3 Invariants (bindable)
- **Single-outstanding**: at most one transaction is live between REQ_ISSUE and the B/R handshake; awready/wready/arready are all 0 in WAIT_RESP/DRIVE_RESP.
- **AW/W-join**: a write command is issued ONLY when both `aw_latched_q` and `w_latched_q` are set; order-independent.
- **Response correlation (1:1)**: exactly one DRIVE_RESP per REQ_ISSUE; the response mailbox is never read twice for one request and never skipped.
- **Read-data return**: a read (is_read=1) drives the M11 R channel with rdata=RDATA[31:0]; a write (is_read=0) drives the B channel with resp=BRESP.

## 1. CBB-internal state (each cbb_req_ack_sync; request AND response)

| State | Meaning |
|---|---|
| IDLE | ready_src_o=1; waiting for req_src_i |
| REQ_ASSERTED | req_level_q=1; waiting for req to sync to dst |
| ACK_WAIT | dst accepted; waiting for ack to sync back |
| ACK_DEASSERT | ack received; req_level_q clearing |

## 1.1 CBB-internal transition table (abstracted; applies to each mailbox)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | req_src_i (request: full AW+W or AR command; response: packed B/R) | REQ_ASSERTED | latch data_hold_q (120b request / 51b response); assert req_level_q |
| REQ_ASSERTED | req_level_sync dst (after 2 cycles) | ACK_WAIT | dst emits req_dst_o + data_dst_o; consumer reads payload |
| ACK_WAIT | ack_dst_i (dst consumed) + ack_level_sync src | IDLE | emit ack_src_o pulse; clear req_level_q |

> The clk_sys side, on request-mailbox `req_dst_o`, runs the AXI-Lite master transaction toward M06
> (m_axil_*), collects RDATA/BRESP/RRESP, packs the 51-bit response, and drives the RESPONSE mailbox
> `req_src_i` (clk_sys is the source domain for the response mailbox). The clk_hipi side is the
> response mailbox destination and drives M11's B/R.

## 2. reset_epoch_handoff FSM (C-05; REQ-M13-F02; Round C3E covers BOTH mailboxes)

Per-side instance (one FSM on the clk_hipi side, one on the clk_sys side; identical structure). Each FSM owns an epoch register `local_epoch_q[15:0]` that tracks `current_epoch_<side>_i` and a drain counter `epoch_drain_count_q[5:0]` (6-bit: holds 0..63, so the threshold 32 is representable and the counter does not wrap before threshold). **Round C3E**: the epoch is carried IN the request payload (`epoch[15:0]`, stamped from `current_epoch_hipi_i` at allocation) AND in the response payload (`epoch[15:0]`, echoed back from the pending request). The FSM validates BOTH mailboxes: a request with a stale stamped epoch is drained before forwarding to M06; a response whose epoch != the pending request's stamped epoch is dropped before driving M11's B/R.

### 2.1 State encoding (per side; 2-bit)

| State | Encoding | Meaning |
|---|---|---|
| EPOCH_OK | 2'b00 | local_epoch_q matches current_epoch_<side>_i; mailbox active |
| EPOCH_DRAIN | 2'b01 | epoch changed mid-flight; 1-OS mailbox being drained |
| EPOCH_FATAL | 2'b10 | drain timed out OR a req with stale stamped epoch arrived and could not drain; FATAL |
| (reserved) | 2'b11 | illegal; defensive -> EPOCH_FATAL |

### 2.2 Transition table (per side; abstracted — "the other side" is the remote clock domain)

| Current | Event | Next | Action |
|---|---|---|---|
| EPOCH_OK | req crossing accepted AND req.stamped_epoch == local_epoch_q | EPOCH_OK | forward normally (CBB path) |
| EPOCH_OK | req crossing accepted AND req.stamped_epoch != local_epoch_q (epoch changed mid-flight) | EPOCH_DRAIN | drop the in-flight req (do NOT forward to M06); start epoch_drain_count_q; first-fault tagged {side, stamped_epoch, local_epoch_q} |
| EPOCH_OK | current_epoch_<side>_i changed (no in-flight req) | EPOCH_OK | update local_epoch_q <= current_epoch_<side>_i (silent epoch rollover while idle) |
| EPOCH_DRAIN | cbb_req_ack_sync returns to IDLE (1-OS mailbox drained) AND local_epoch_q updated | EPOCH_OK | local_epoch_q <= current_epoch_<side>_i; clear epoch_drain_count_q. **PRIORITY: this clean-drain row is evaluated BEFORE the timeout row below — if the mailbox returns to IDLE on the same cycle epoch_drain_count_q would reach the threshold, the clean exit to EPOCH_OK wins (no false FATAL).** |
| EPOCH_DRAIN | epoch_drain_count_q >= EpochHandoffDrainTimeoutCycles (6'd32) AND mailbox NOT drained this cycle | EPOCH_FATAL | epoch_handoff_fatal_o pulse; first-fault tagged {cause=drain_timeout, side, stuck_epoch} |
| EPOCH_FATAL | any non-POR event | EPOCH_FATAL (hold) | stay fatal; raise first-fault on every blocked req attempt |
| EPOCH_FATAL | cold POR (por_n_i==0) | EPOCH_OK | clear fatal; local_epoch_q reset; resume |

### 2.3 Entry / exit / timeout / rollback per state

- **EPOCH_OK**: entry action = `local_epoch_q <= current_epoch_<side>_i` (only when transitioning out of DRAIN/FATAL or on cold POR). Exit action = none. Timeout = none.
- **EPOCH_DRAIN**: entry action = drop in-flight req AND/OR pending response; start epoch_drain_count_q. Exit action = update local_epoch_q. Timeout = `EpochHandoffDrainTimeoutCycles = 32` cycles (bounds the drain of BOTH mailboxes: request 120b + response 51b, each 1-OS). Rollback = the dropped req is NOT retried by M13 (the upstream M11 ctrl master will see ready_src_o=0 throughout DRAIN and must itself back-pressure / retry once the new epoch is latched; if M11 retries a stale-epoch req, M13 drops it again). A dropped response is never delivered to M11 (no stale B/R beat).
- **EPOCH_FATAL**: entry action = `epoch_handoff_fatal_o` pulse; raise first-fault to M05 tagged with both-side epochs. Exit = ONLY cold POR (`por_n_i==0`). Timeout = none (terminal). Rollback = none; M03 LOCKED_FAIL_STOP escalation via M05 first-fault is the system-level response.

### 2.4 Cross-reset pending-request AND pending-response behavior (Round C3E)

On an epoch change (or reset) while a transaction is mid-flight, BOTH mailboxes are drained in a bounded window (`EpochHandoffDrainTimeoutCycles = 32`):
- **Pending request** (issued into the request mailbox, not yet consumed by clk_sys): the request-mailbox 1-OS entry drains; the stale request is NOT forwarded to M06.
- **Pending response** (produced by clk_sys, in the response mailbox, not yet driven to M11): the response-mailbox 1-OS entry drains; the stale response is NOT driven onto M11's B/R (no stale beat reaches the ctrl master).
- Because the bridge is strictly single-outstanding, at most ONE request-mailbox entry and ONE response-mailbox entry can be in flight at reset; the bounded 32-cycle drain covers both. If either fails to drain within the window → EPOCH_FATAL (cold-POR-only exit).

### 2.5 Bindable assertion IDs (C-05; Round C3E)

- `assert_m13_epoch_handoff_stamp_on_req_6` — every request has a `stamped_epoch` captured (from `current_epoch_hipi_i`) at req allocation and carried in the 120-bit payload.
- `assert_m13_epoch_handoff_mismatch_drains_7` — request stamped_epoch != local_epoch_q -> FSM enters EPOCH_DRAIN within 1 cycle; the in-flight req is NOT forwarded to M06.
- `assert_m13_epoch_handoff_drain_timeout_fatal_8` — EPOCH_DRAIN + epoch_drain_count_q>=6'd32 (and mailbox not drained this cycle) -> EPOCH_FATAL + epoch_handoff_fatal_o pulse + first-fault.
- `assert_m13_epoch_handoff_fatal_only_cold_por_exit_9` — EPOCH_FATAL cannot exit to EPOCH_OK without `por_n_i==0`.
- `assert_m13_epoch_returned_on_response` — the response payload's `epoch[15:0]` equals the pending request's stamped epoch (end-to-end epoch correlation).
- `assert_m13_stale_response_dropped` — a response whose epoch != the pending request's stamped epoch is dropped (EPOCH_DRAIN/FATAL) and is NEVER driven onto M11's B/R.

## 3. Invariants
- **Single outstanding** (§0.3): at most one transaction between REQ_ISSUE and the B/R handshake; awready/wready/arready=0 while busy.
- **AW/W-join** (§0.3): write issued only when both AW and W latched (either order).
- **Response correlation (1:1)**: exactly one response per accepted request; never dropped, never doubled.
- **Read-data return**: read response drives M11 R (rdata=RDATA[31:0], resp=RRESP); write response drives M11 B (resp=BRESP).
- Payload held in source domain (data_hold_q inside each CBB) for the full 4-phase handshake — request src=clk_hipi (120b), response src=clk_sys (51b). NO raw multi-bit 2FF for either payload.
- WSTRB[3:0] preserved bit-for-bit in the request payload (M-A).
- Sticky-event toggle handshake never drops an event.
- 20x frequency margin (clk_hipi 500 MHz vs clk_sys 500 MHz nominal, low burst rate) — no saturation.
- **C-05**: no req with a stale stamped_epoch is forwarded across the CDC, and no response with a mismatched epoch is delivered to M11. Either the epoch matches (forwarded/delivered) or the FSM drains/drops it. Drain is bounded at 32 cycles (both mailboxes); timeout -> FATAL (only cold POR exits).
