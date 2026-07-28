---
title: "M05 system_csr — MAS"
module_id: M05
module_name: system_csr
clock_domain: clk_sys
status: complete
revision: "mas-v4-g3-round-c3f-2026-07-13-h01-first-fault-payload-mailbox"
parent_authority: "../../arch_spec/SYS/system_architecture.md §5 (canonical name)"
note: "Canonical name `system_csr`. Legacy alias `system_csr_debug_status` unified 2026-07-11. Round C3A (2026-07-12) closes RB-02 (completion/IRQ datapath via the M08->M05 req/ack mailbox + unified CSR-name IRQ equation), RB-03 (BUFFER_OWNERSHIP writer = M05 ownership FSM), RB-05 (M08->M05 CDC: req/ack mailbox, NO multi-bit 2FF), RB-08 (set-dominates-clear on FIRST_FAULT clear), and RB-09 (BRESP feedback: doorbell now M08-internal, M05 BRESP owns only its own slave window). The C2 M05 output `doorbell_commit_req_o` is REMOVED (doorbell pulse is now M08-INTERNAL as `doorbell_commit_pulse`); the M08 input `doorbell_commit_req_i` is likewise removed by Domain A. Round C2 §10.1 (doorbell_commit_req_o) is WITHDRAWN; §10.2 (first_fault_clear_req_o) is retained (still M05-internal write-decode). Round A §2 (authorized-clear), Round B §7/§8 (SLVERR + W1C atomicity), and Round C2 RVD-04 (RESP encoding) are carried forward. **Round C3F (2026-07-13) closes H-01: M05 is now the SOLE first-fault sticky-record owner with a REAL 152-bit payload input mailbox (`first_fault_evt_req_i`/`first_fault_evt_ack_o`/`first_fault_evt_payload_i[151:0]`). The inadequate 1-bit scheme (`m08_first_fault_valid_i`, `m05_first_fault_local_i`) is retired; the 64-bit `m05_first_fault_log_o` is redefined as a narrow lossy debug summary (full record is read from the CSR FIRST_FAULT_* window over AXI-Lite). Authoritative fault_code[7:0] + requester_id[7:0] encoding tables added (§12/§13). See §1 mailbox + §11.3."
---

# M05 system_csr — MAS

AXI4-Lite slave (slave 1 of M07 fabric). Holds identity/capability/status/fault CSRs. **Round C3F (H-01): M05 is the SOLE first-fault sticky-record owner. Round C3H (F-01/F-02/F-03): the first-fault AGGREGATOR lives in M01 (`m01_first_fault_aggregator`, M01 MAS §5), NOT M05.** M05 receives the SINGLE post-arbitration 152-bit payload event mailbox (`first_fault_evt_req_i`/`ack_o`/`payload_i[151:0]`, §1 + §11.3) driven by the M01 aggregator — it does NOT carry the 14 raw producer inputs. The M01 aggregator fans in all 14 producer legs across the 7 aggregator legs (LEG_SEC/LEG_CTRL/LEG_GPGPU/LEG_MEM/LEG_HIPI/LEG_CLK/LEG_DFT — see `mas/interfaces/first_fault_event.yaml`), does the clk_sys priority-select + event_epoch drop + 168→152 strip, and presents ONE 152-bit payload. M05 latches the six FIRST_FAULT_* CSR fields from the payload slices (first-wins-sticky, no overwrite until authorized clear), exposes telemetry from M03, owns the authorized first-fault clear path (C-14) and the IRQ driver equation (B.4). The payload mailbox REPLACES the pre-C3F 1-bit `m08_first_fault_valid_i` / `m05_first_fault_local_i` scheme, which could not source the 152-bit record and left the FIRST_FAULT_* CSRs tied to 0 (dead RAS telemetry).

## 1. Port table (AXI4-Lite slave, 32-bit)

> **Round C3D H-02**: M05 sits BELOW the M06 64→32 narrowing boundary (its AXI-Lite slave
> is fed by M07, which is fed by M06). It receives only the qualified low-32 `addr[31:0]`
> and never sees pa[63:32]. M05 stays 32-bit — not widened.

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | |
| s_aw_valid_i, s_aw_ready_o, s_aw_addr_i[31:0], s_aw_prot_i[2:0] | in/out | AXI-Lite AW | clk_sys | rst_sys_n | M07 slave 1 | |
| s_w_valid_i, s_w_ready_o, s_w_data_i[31:0], s_w_strb_i[3:0] | in/out | AXI-Lite W | clk_sys | rst_sys_n | M07 | |
| s_b_valid_o, s_b_ready_i, s_b_resp_o[1:0] | out/in | AXI-Lite B | clk_sys | rst_sys_n | M07 | |
| s_ar_valid_i, s_ar_ready_o, s_ar_addr_i[31:0], s_ar_prot_i[2:0] | in/out | AXI-Lite AR | clk_sys | rst_sys_n | M07 | |
| s_r_valid_o, s_r_ready_i, s_r_data_o[31:0], s_r_resp_o[1:0] | out/in | AXI-Lite R | clk_sys | rst_sys_n | M07 | |
| m02_status_i[31:0] | in | 32 | clk_sys | rst_sys_n | M02 | reset_status + alive + busy packed |
| m03_activity_state_i[2:0] | in | 3 | clk_sys | rst_sys_n | M03 | |
| m03_telemetry_i[63:0] | in | 64 | clk_sys | rst_sys_n | M03 | cycle/event counters |
| m04_lifecycle_i[1:0] | in | 2 | clk_sys | rst_sys_n | M04 | |
| m04_clear_authorized_i | in | 1 | clk_sys | rst_sys_n | M04 | **C-14** authorized-clear qualifier |
| m04_aperture_policy_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M04 | CSR-driven policy bitmap |
| m04_lifecycle_unlock_o | out | 1 | clk_sys | rst_sys_n | to M04 | CSR unlock |
| first_fault_evt_req_i | in | 1 | clk_sys | rst_sys_n | M01 aggregator (`m01_first_fault_aggregator`, all 7 legs) | **C3F H-01 / C3H F-01** a first-fault event is presented to M05 by the M01 aggregator. Hold-until-ack: M01 holds `req` high AND holds `first_fault_evt_payload_i` STABLE until M05 asserts `first_fault_evt_ack_o`. Replaces the retired 1-bit `m08_first_fault_valid_i` / `m05_first_fault_local_i` scheme. |
| first_fault_evt_ack_o | out | 1 | clk_sys | rst_sys_n | to M01 aggregator | **C3F H-01** M05 has captured/arbitrated this event; the M01 aggregator deasserts `req`. Bounded-ack: M05 acks every `req` within a bounded window EVEN AFTER the record is full (so the aggregator mailbox drains) — but a full record is NOT overwritten (see §11.3). |
| first_fault_evt_payload_i[151:0] | in | 152 | clk_sys (stable-while-req) | rst_sys_n | M01 aggregator | **C3F H-01 / C3H F-03** first-fault payload (the 152-bit CSR record; the 168-bit envelope's `event_epoch[167:152]` is checked + stripped in the M01 aggregator, §M01.5), held stable while `req` high. Bit-mapping (§11.3): `[151:120]`=launch_sequence[31:0], `[119:112]`=fault_code[7:0], `[111:104]`=requester_id[7:0], `[103:40]`=address[63:0], `[39:8]`=syndrome[31:0], `[7:0]`=reset_cause[7:0]. Sum = 32+8+8+64+32+8 = **152**. FIRST_FAULT_VALID is a SEPARATE/independent sticky bit set by M05 on capture (NOT part of the 152-bit payload). Slices latch into FIRST_FAULT_SEQ/CODE/REQID/ADDR_LO+ADDR_HI/SYNDROME/RESET_CAUSE. |
| m08_ras_alert_pending_i | in | 1 | clk_sys | rst_sys_n | ras_perf_window | **B.4** any RAS alert source (into ALERT_CAUSE / RAS perf window) |
| ~~`m05_first_fault_local_i`~~ | — | — | — | — | — | **RETIRED (C3F H-01)**. Was a 1-bit legacy aggregated first-fault input from M04/M14. Superseded by the 152-bit `first_fault_evt_*` payload mailbox above — those producer sources now present full payload contributions to the **M01 aggregator** (C3H: M04 lifecycle/security faults via LEG_SEC; M14 ECC/DRAM faults via LEG_MEM). REMOVED from M05's port surface. |
| m05_first_fault_log_o[35:0] | out | 36 | clk_sys | rst_sys_n | to M16 (debug) | **C3F H-01 REDEFINED — lossy debug SUMMARY, NOT the full record.** 64<152 so this port CANNOT export the full first-fault record; it is now a NARROW packed subset for M16 debug visibility only: `{fault_code[7:0], requester_id[7:0], reset_cause[7:0], launch_sequence[11:0]}` (8+8+8+12 = 36 bits; launch_sequence truncated to its low 12 bits). **The FULL first-fault record (all six 152-bit fields + VALID) is read from the CSR FIRST_FAULT_* window over AXI-Lite** (`@0x020..0x044`), NOT from this port. M16 retains debug visibility of the fault class/requester/cause at a glance; anything needing the full address/syndrome/sequence reads the CSRs. |
| first_fault_clear_req_o | out | 1 | clk_sys | rst_sys_n | to M04 (AND-gate) | **Round C2 (RVD-02)** 1-cycle pulse: write-decode strobe on accepted FIRST_FAULT_CLEAR.clear=1 AND `m04_clear_authorized_i==1`. Gates the actual first-fault clear. NOT an RDL output. RETAINED in C3A (M05 still owns FIRST_FAULT_CLEAR write-decode). |
| **M08->M05 event interfaces (RB-02 / RB-05; C3C M-03 clock split): launch_accept = clk_sys same-domain event; completion = clk_gpgpu -> clk_sys req/ack mailbox (NO multi-bit 2FF). ONLY the completion event crosses CDC.** | | | | | | |
| m08_launch_accept_req_i | in | 1 | clk_sys (same-domain) | rst_sys_n | M08 | **C3C M-03**: launch_accept is a clk_sys SAME-DOMAIN M08->M05 event — NO 2FF sync. M08's launch acceptance is decoded on M07's clk_sys AXI-Lite slave path (the doorbell/launch decode lives in clk_sys), so this event is observed by M05 in clk_sys with no clock crossing. Pulse-stretch handshake: M08 holds req high + payload stable until M05 asserts ack. |
| m08_launch_accept_ack_o | out | 1 | clk_sys (same-domain) | rst_sys_n | to M08 | mailbox ack: M05 has consumed the launch_accept_event payload (see §11). Deasserts the M08 req. Same-domain (no CDC). |
| m08_launch_accept_seq_i[31:0] | in | 32 | clk_sys (same-domain, stable-while-req) | rst_sys_n | M08 | launch_accept_event payload: `{launch_sequence[31:0]}` (M08 dupdb FSM active launch). Same-domain; held stable by M08 from req assert until ack. |
| m08_completion_req_i | in | 1 | clk_sys (sync'd from clk_gpgpu) | rst_sys_n | M08 | **C3C M-03**: completion event ORIGINATES in clk_gpgpu (from the GPU retire) and is the ONLY M08->M05 event that crosses CDC (clk_gpgpu -> clk_sys req/ack mailbox). Pulse-stretch handshake (same shape as launch_accept). |
| m08_completion_ack_o | out | 1 | clk_sys | rst_sys_n | to M08 | mailbox ack: M05 has consumed the completion_event payload. Deasserts the M08 req. Crosses back clk_sys -> clk_gpgpu in the mailbox. |
| m08_completion_seq_i[31:0] | in | 32 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: `{launch_sequence[31:0]}` (correlates to the active launch). Stable-while-req. |
| m08_completion_done_id_i[31:0] | in | 32 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: `{completion_sequence[31:0]}` (= GPU `io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id`, frozen 32b GPU.sv output). Written into COMPLETION_SEQUENCE. |
| m08_completion_code_i[7:0] | in | 8 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: `{completion_code[7:0]}`. **M08-DERIVED status** (the frozen GPU produces no code): 0x00=normal retire, 0x01=M08 watchdog timeout, 0x02=launch aborted/rejected post-accept. Written into COMPLETION_CODE. |
| m08_completion_inst_cnt_0_i[31:0] | in | 32 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: GPU `io_inst_cnt_0[31:0]` snapshot at completion. Written into INST_CNT_0. |
| m08_completion_inst_cnt_1_i[31:0] | in | 32 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: GPU `io_inst_cnt_1[31:0]` snapshot at completion. Written into INST_CNT_1. |
| m08_completion_cycle_cnt_i[31:0] | in | 32 | clk_sys (stable-while-req) | rst_sys_n | M08 | completion_event payload: M08 free-running cycle counter (the same counter that drives `io_cycle_cnt[19:0]` INTO the GPU), zero-extended 20->32, snapshot at completion. Written into CYCLE_CNT. |
| irq_o | out | 1 | clk_sys | rst_sys_n | top pad | **B.4** level, CSR-maskable, generatable equation in §3 |

## 2. Authorized first-fault clear (C-14)

The first-fault clear is gated by the M04 `clear_authorized` qualifier. **Round C2 (RVD-02)**: the 1-cycle `first_fault_clear_req` strobe is NOT generated by RDL; it is produced by the M05 write-decode path (see §10) on an accepted write to `completion_fault_window.FIRST_FAULT_CLEAR.clear`. M05 AND-gates that strobe with `m04_clear_authorized_i` before asserting `first_fault_clear_req_o` and before performing the actual clear:

```
accept_clear = first_fault_clear_req_internal AND m04_clear_authorized_i;
// On accept_clear:
//   - clear FIRST_FAULT_VALID, FIRST_FAULT_SEQ/CODE/REQID/ADDR_LO/ADDR_HI/SYNDROME/RESET_CAUSE (C3F: all 6 payload fields + VALID)
//   - emit audit event to RAS window
//   - return BRESP=OKAY
// On first_fault_clear_req_internal AND NOT m04_clear_authorized_i (e.g., LOCKED):
//   - DO NOT clear any sticky state
//   - return BRESP=SLVERR (2'b10 per §7 table)
//   - emit first-fault audit "clear_denied"
//   - DO NOT assert first_fault_clear_req_o (it is gated by clear_authorized)
```

`m04_clear_authorized_i` is asserted ONLY when `lifecycle_o != LOCKED AND csr_debug_policy_grant_i` (see M04 MAS §2). In LOCKED state every clear attempt returns SLVERR.

## 3. IRQ driver equation (B.4 — generatable, NOT comment-only; RB-02 unified naming)

**Round C3A (RB-02 — unified CSR naming):** the IRQ is generated ONLY from
LATCHED CSR STATE inside M05. There is no separate `m08_completion_pending_i`
alias feeding the IRQ directly; the M08->M05 completion mailbox (§11) is the
WRITE PATH into `COMPLETION_VALID` / `BUFFER_OWNERSHIP` / etc. — it is not an
IRQ source wire. The IRQ equation references the CSRs directly:

```
// The three OR-terms below are all DRIVEN BY WIRED SOURCES (no dead terms).
// completion_source + FIRST_FAULT_VALID are LATCHED M05 CSR state; the RAS/alert
// term is the ALREADY-WIRED 1-bit m08_ras_alert_pending_i input (§1, B.4). The
// M08->M05 mailbox is the write-enable path into COMPLETION_VALID / INST_CNT /
// CYCLE_CNT / BUFFER_OWNERSHIP etc.
completion_source =
    (COMPLETION_VALID == 1'b1)
    AND (BUFFER_OWNERSHIP[1:0] == 2'b10);   // RESULT_READY gate (RVD-03 carried)

irq_pending =
      completion_source
    OR (FIRST_FAULT_VALID == 1'b1)
    OR (m08_ras_alert_pending_i == 1'b1);   // RAS/alert term (§1 wired input; B.4)

assign irq_o = IRQ_MASK[0] AND irq_pending;
```

> **Round C3L (G-C3L-2 — "Defer + correct IRQ") — unsourced-register removal:**
> The pre-C3L IRQ equation OR'd in `ECC_STATUS[31:0]!=0`, `ALERT_CAUSE[31:0]!=0`,
> and `POISON_GENERATED_CNT[31:0]!=0`. **M05 has NO input port that sources any of
> those three registers** (its only RAS-related ingress is the 1-bit
> `m08_ras_alert_pending_i`, §1). In RTL those three registers would tie to 0, so
> the three OR-terms were provably DEAD. Per the user "Defer + correct IRQ"
> decision, NO new hardware port is added: the RAS/alert IRQ contribution is now
> carried by the wired `m08_ras_alert_pending_i` input plus the first-fault path
> (`FIRST_FAULT_VALID`), and `completion_source` is unchanged.
>
> The `ECC_STATUS` / `ALERT_CAUSE` / `POISON_GENERATED_CNT` status/counter
> registers — and the broader `status_window` / `ras_perf_window` hw-write set —
> are **NOT YET SOURCED by an M05 input port in this spec revision**. Their full
> hardware-write plumbing is a **DEFERRED open item — see
> `arch_spec/SYS/open_item_ledger.yaml` OI-CSR-SRC-01**. Until sourced they MUST be
> treated as read-as-0 / not-IRQ-contributing; the RAS interrupt is carried by
> `m08_ras_alert_pending_i` + the first-fault path. This is a deferral, NOT a
> closure — no closure evidence is claimed.

CSR-name to signal mapping (the RTL may use local aliases but the IRQ equation
references the CSR names; there is no separate `m08_completion_pending_i` IRQ
input):

| CSR name (IRQ term) | Field encoding | HW writer | Deassert path |
|---|---|---|---|
| `COMPLETION_VALID` | 1b, `sw=r; hw=rw` latched-1 | M05 FSM on completion_event (§11) | host ACK -> BUFFER_OWNERSHIP -> HOST_OWNED clears COMPLETION_VALID |
| `BUFFER_OWNERSHIP[1:0]` | 2b, `sw=r; hw=rw`; M05 ownership FSM is the SOLE HW writer (RB-03, §11.3) | M05 ownership FSM | host ACK transitions RESULT_READY -> HOST_OWNED |
| `FIRST_FAULT_VALID` | 1b sticky | **C3F H-01**: M05 first-fault capture FSM (§11.3) on an accepted `first_fault_evt_req_i`/`ack_o` payload event — VALID sets and the six FIRST_FAULT_* fields latch from `first_fault_evt_payload_i[151:0]` slices. NOT a vague "aggregator" — the payload-capture path is the sole HW writer. | authorized FIRST_FAULT_CLEAR.clear (§2) |
| `ECC_STATUS` | 32b status bitmap | **DEFERRED — see open_item_ledger OI-CSR-SRC-01 (no M05 ingress in this revision)**; intended ECC scrubber / DRAM path — reads-as-0 until sourced; NOT an IRQ term (see §3 G-C3L-2) | per-bit W1C (authorized by aperture policy) |
| `ALERT_CAUSE` | 32b alert bitmap | **DEFERRED — see open_item_ledger OI-CSR-SRC-01 (no M05 ingress in this revision)**; intended RAS alert aggregator — reads-as-0 until sourced; RAS IRQ carried by `m08_ras_alert_pending_i` instead (§3 G-C3L-2) | per-bit W1C |
| `POISON_GENERATED_CNT` | 32b counter | **DEFERRED — see open_item_ledger OI-CSR-SRC-01 (no M05 ingress in this revision)**; intended poison-injection path — reads-as-0 until sourced; NOT an IRQ term (§3 G-C3L-2) | saturating; clears only on cold POR epoch |
| `IRQ_MASK[0]` | 1b RW | host | host write |

Semantics:
- `irq_o` is **level-active** and held high as long as `irq_pending` is asserted and `IRQ_MASK[0]==1`.
- `IRQ_MASK[0]` is `status_window.IRQ_MASK[0]` (default 0 = polling).
- It does NOT self-deassert. It only deasserts when the host takes the action that clears the underlying source (e.g., an authorized first-fault clear, OR the host ACK at COMPLETION_ACK.commit that transitions BUFFER_OWNERSHIP RESULT_READY -> HOST_OWNED and clears COMPLETION_VALID).
- The completion source fires ONLY at `BUFFER_OWNERSHIP==RESULT_READY` — it cannot fire in HOST_OWNED or DEVICE_OWNED (RVD-03 gate-direction carried forward).
- The RDL encodes the same equation in `IRQ_STATUS` (see `arch_spec/REG/system_registers.rdl`, owned by Domain B).
- **RB-02 assertion (bindable)**: `assert_m05_completion_source_fires_only_at_result_ready` — if `completion_source==1` then `BUFFER_OWNERSHIP[1:0]==2'b10`.
- **RB-02 assertion (bindable)**: `assert_m05_host_ack_deasserts_completion_irq` — on an accepted host write to COMPLETION_ACK.commit while `BUFFER_OWNERSHIP==RESULT_READY`, the next-cycle `completion_source` is 0 (BUFFER_OWNERSHIP -> HOST_OWNED + COMPLETION_VALID cleared).

## 4. Protocol / reset-epoch behavior
- AXI4-Lite slave; single outstanding per W and R channel.
- Write strobe respected; sub-word writes to status CSRs are read-only (DECERR). **Round C3E M-A: this rule is now ENFORCEABLE on HIPI/JTAG-originated control writes because WSTRB[3:0] is transported end-to-end.** M13's request mailbox carries `wstrb[3:0]` bit-for-bit (mas/interfaces/axi4_lite_32.yaml `request_mailbox`, DataWidth=120); previously the withdrawn 107-bit packed word dropped WSTRB (replaced by WR+rsv[6:0]), so M05 had to assume all four byte-lanes valid on HIPI/JTAG accesses and could not distinguish a sub-word write — the DECERR protection was dead for those masters. With WSTRB preserved through M13→M06→M07, M05 sees the true byte-lane mask and applies `sub-word write to a status (RO/full-word-only) CSR → DECERR` for HIPI/JTAG masters exactly as for any other. (M05 itself is unchanged 32-bit and did NOT consume the removed legacy 2-bit `reset_epoch_o` port — it aggregates the 16-bit epoch / `epoch_handoff_fatal_o`; L-B removal does not affect M05.)
- First-fault registers are sticky; cleared ONLY via the authorized-clear path in §2.
- IRQ driven by §3 (level-held).

## 5. Key parameters / dependencies
- Address map defined in arch_spec/ID/address_map.yaml (system_csr aperture) AND `arch_spec/REG/system_registers.rdl` (sole generatable source).
- Dependencies: M02 (status), M03 (telemetry), M04 (policy+lifecycle+clear_authorized), M08 (completion+ras_alert), M14 (dram status). **C3F H-01 / C3H F-01/F-02/F-03**: first-fault producer legs no longer wire directly into M05 — they feed the **M01 aggregator** (`m01_first_fault_aggregator`, all 7 legs LEG_SEC/LEG_CTRL/LEG_GPGPU/LEG_MEM/LEG_HIPI/LEG_CLK/LEG_DFT), which drives the SINGLE 152-bit `first_fault_evt_*` payload mailbox into M05. M05 is the sole CSR sticky-record owner; the aggregation/CDC/priority-select lives in M01 (see mas/interfaces/first_fault_event.yaml).

## 6. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M05-F01 | SYS-005 | identity/capability CSRs (chiplet_id, silicon_rev, profile) |
| REQ-M05-F02 | SYS-009 | status CSRs (clock alive, link, dram_init, fw_health) |
| REQ-M05-F03 | SYS-014 | first-fault log + irq + W1C semantics |
| REQ-M05-F04 | SYS-014 | **C-14** authorized first-fault clear (SLVERR in LOCKED; clear_authorized from M04) |
| REQ-M05-F05 | SYS-014 | **B.4** IRQ driven by generatable equation; level-held, maskable, no self-deassert |
| REQ-M05-F06 | SYS-014 | **Round B (M-03)** — SLVERR response consistency: ANY W1C write that cannot be honored (LOCKED clear-denied per §2, OR write to a read-only field, OR W1C write-1 to a bit that is access-denied at the current lifecycle) returns BRESP=SLVERR with the target register UNCHANGED. SLVERR is the canonical "write refused" response; DECERR is reserved for decode-fail (no such register). |
| REQ-M05-F07 | SYS-014 | **Round B (M-03)** — W1C first-fault retention / per-register atomicity: a failed (SLVERR) write to ONE register does NOT corrupt the W1C state of ANY OTHER register. Each register is its own W1C atomicity domain. First-fault sticky bits survive SLVERR/DECERR responses issued for other registers. |
| REQ-M05-F08 | SYS-014 | **Round C2 (RVD-04)** — AXI-Lite RESP encoding frozen: OKAY=2'b00, EXOKAY=2'b01, SLVERR=2'b10, DECERR=2'b11. Matches AXI4-Lite BRESP/RRESP. All prior conflicting `SLVERR==2'b11` text is withdrawn (see §7 withdrawal note). |
| REQ-M05-F09 | SYS-014 | **Round C2 (RVD-02) + Round C3A (RB-01)** — M05 write-decode produces ONE 1-cycle pulse output `first_fault_clear_req_o` (RDL defines ONLY write-pulse FIELDS; no `output` declarations). The C2 `doorbell_commit_req_o` is WITHDRAWN in C3A — the doorbell is M08-internal (`doorbell_commit_pulse`); M05 is not in the doorbell path. See §10. |
| REQ-M05-F10 | SYS-014 | **Round C2 (RVD-03)** — IRQ completion source gated by `BUFFER_OWNERSHIP==RESULT_READY (2'b10)`; host ack transitions to HOST_OWNED and deasserts. See §3. Bindable assertion `assert_m05_irq_completion_gated_by_result_ready`. |
| REQ-M05-F11 | SYS-014 | **Round C3F (H-01)** — M05 is the SOLE first-fault sticky-record owner with a REAL 152-bit payload input mailbox (`first_fault_evt_req_i`/`ack_o`/`payload_i[151:0]`). The six FIRST_FAULT_* CSR fields latch from the payload slices on an accepted event (§11.3); FIRST_FAULT_VALID (separate/independent) sets on capture. Retires the pre-C3F 1-bit scheme that left the record all-zero. Authoritative fault_code (§12) + requester_id (§13) encodings. Bindable assertions `assert_m05_first_fault_payload_captured`, `assert_m05_first_fault_no_overwrite`, `assert_m05_first_fault_evt_bounded_ack`. |

## 7. SLVERR response consistency (Round B — REQ-M05-F06; Round C2 RVD-04 encoding freeze)

**Round C2 (RVD-04) — frozen AXI-Lite RESP encoding (this is the ONLY encoding
used throughout M05; all prior conflicting 2'b11-for-SLVERR text is withdrawn):**

| Name | Encoding | Meaning |
|---|---|---|
| OKAY | 2'b00 | normal access success |
| EXOKAY | 2'b01 | exclusive access success (not used by M05; reserved) |
| SLVERR | 2'b10 | slave error — "write refused" / "register exists but access denied" |
| DECERR | 2'b11 | decode error — no such register at the AW address |

This matches the AXI4-Lite BRESP/RRESP definition. SLVERR and DECERR have
DISTINCT encodings — there is no overlap. Every `2'b11` appearing in the Round A
or Round B text previously as a SLVERR code is SUPERSEDED by `2'b10`; the
withdrawal notes are recorded inline below.

The Round A §2 path returns SLVERR specifically on a LOCKED-denied `FIRST_FAULT_CLEAR`. Round B generalizes the rule to ALL W1C writes:

```
// On any W-channel write, write-decode produces one of:
//   accept        -> apply W1C / RW semantics to the addressed register; BRESP=OKAY (2'b00)
//   denied (D)    -> BRESP=SLVERR (2'b10); addressed register UNCHANGED (no bit touched)
//   decode_fail   -> BRESP=DECERR (2'b11); DIFFERENT code, different m05_status cause
```

> RVD-04 (2026-07-12) withdrawal note: the Round A §3 `bresp <= 2'b11` for the
> SLVERR-denied path and the Round B §7 text `BRESP=SLVERR (2'b11)` / `BRESP=DECERR (2'b11)`
> ("same encoding") are SUPERSEDED. SLVERR=2'b10; DECERR=2'b11 (distinct). The
> earlier text confused SLVERR and DECERR encodings. The FSM §3 code stub and
> FSM §5 code stub are updated the same way.

Where `denied` is raised by ANY of the following (the OR of these conditions):

| # | Denied condition | Source |
|---|---|---|
| D1 | `FIRST_FAULT_CLEAR` write AND `m04_clear_authorized_i==0` (e.g., LOCKED) | Round A §2 (unchanged) |
| D2 | Write to a read-only (RO) field of any register | §4 (extended) |
| D3 | W1C write-1 to a sticky first-fault bit whose clear is lifecycle-gated and lifecycle==LOCKED | §2 generalization |
| D4 | Write to a register whose aperture is not granted by the current `m04_aperture_policy_o` bitmap | M04 firewall interface |

On `denied`:
- BRESP = SLVERR (2'b10) — single canonical "write refused" response.
- The addressed register is UNCHANGED — no bit in that register is cleared/set, even partially. The write is rejected atomically.
- A first-fault audit record is emitted ("slverr_denied") tagged with the register offset + denied-condition code (D1..D4).
- `m05_status.SLVERR_LAST[D]` latches the D-code of the most recent SLVERR (read-only status; first-fault-style — only the FIRST D-code per cold-POR epoch is kept).

On `decode_fail`:
- BRESP = DECERR (2'b11) — DISTINCT encoding from SLVERR (the prior "same encoding" language is withdrawn above).
- Used ONLY when the AW address does not decode to any register in the M05 aperture (no such register).
- The SLVERR path is NEVER used for decode_fail (this avoids ambiguity between "register exists but write refused" and "no such register").

**Note on encoding**: AXI4-Lite defines SLVERR=2'b10 and DECERR=2'b11 at the channel level (OKAY=2'b00, EXOKAY=2'b01). M05 uses this EXACT encoding; BRESP/RRESP values track the RDL/wire encoding in `arch_spec/REG/system_registers.rdl`. The functional distinction (D1..D4 SLVERR vs decode-fail DECERR) is captured in `m05_status` cause bits in ADDITION to the distinct RESP value.

## 8. W1C first-fault retention / per-register atomicity (Round B — REQ-M05-F07)

Each register in the M05 CSR bank is its OWN W1C atomicity domain. A failed (SLVERR or DECERR) write to one register MUST NOT alter the sticky W1C state of any other register.

| Register class | W1C atomicity domain | Behavior on SLVERR/DECERR to OTHER registers |
|---|---|---|
| `first_fault_window` (FIRST_FAULT_VALID/SEQ/CODE/REQID/ADDR_LO/ADDR_HI/SYNDROME/RESET_CAUSE) | the entire first-fault record — VALID + the six 152-bit payload fields (cleared ONLY via §2 authorized clear) | UNCHANGED on any other register's SLVERR/DECERR |
| `status_window` (clock_alive, link, dram_init, fw_health, IRQ_MASK) | per 32-bit register | UNCHANGED on any other register's SLVERR/DECERR |
| `reset_status_window` | per 32-bit register | UNCHANGED on any other register's SLVERR/DECERR |
| `ras_perf_window` | per 32-bit register | UNCHANGED on any other register's SLVERR/DECERR |
| `completion_fault_window` | per 32-bit register (incl. FIRST_FAULT_CLEAR) | UNCHANGED on any other register's SLVERR/DECERR |
| Identity / capability (chiplet_id, silicon_rev, profile) | read-only — no W1C | UNCHANGED (read-only by construction) |

**Invariants (REQ-M05-F07):**
- A W-channel transaction targets EXACTLY ONE register per AXI-Lite beat (no broadcast/multicast). The write-decode resolves a unique register offset; there is no path that touches two registers on one beat.
- The write-decode for register R reads `R_w1c_q`, applies the W1C mask from `s_w_data_i`, and writes back `R_w1c_q` — ALL combinationally within the same W_DATA→W_RESP transition. There is no intermediate state visible to other registers.
- On a `denied` (D1..D4) write to register R: the writeback to `R_w1c_q` is suppressed (the registered value holds). NO other register `R'`'s writeback is even *considered* — the write-decode only resolved R.
- On a `decode_fail`: NO register's writeback is considered (the address did not decode).
- **First-fault retention:** once a sticky bit is set in any register, it survives ALL subsequent SLVERR/DECERR responses on any register (including its own — a denied clear leaves it set, per Round A §2). The only path to clear a sticky bit is the authorized clear of §2 for `first_fault_window`, or the register's defined W1C clear path (RW1C bits cleared by an accepted write of 1 to that bit).

**Implementation note (informative — not a contract on RTL layout):** this is satisfied naturally by a per-register read-modify-writeback CSR file where each register has its own `_q` flop and the W-channel write-decode produces a one-hot register-select. There is no shared W1C state across registers.

## 9. Cross-references (Round B + Round C2)
- §2 (Round A, with RVD-02 C2 clarification): authorized first-fault clear path — produces SLVERR on LOCKED-denied. This is condition D1 in §7.
- §3 (Round A, with RVD-03 C2 gate fix): IRQ driver equation — completion source gated by BUFFER_OWNERSHIP==RESULT_READY.
- §7/§8 (Round B): general SLVERR consistency + per-register W1C atomicity. §7 RESP encoding frozen in Round C2 (RVD-04).
- §10 (Round C2 RVD-02 + Round C3A RB-01): M05 write-decode produces ONE pulse output `first_fault_clear_req_o` (NOT by RDL). The C2 `doorbell_commit_req_o` is WITHDRAWN in C3A (doorbell is now M08-internal; M05 is not in the doorbell path).

## 10. Pulse-decode outputs (RVD-02, Round C2 2026-07-12)

M05 produces ONE custom 1-cycle pulse output (`first_fault_clear_req_o`) by
write-decode. RDL defines ONLY the write-pulse FIELDS (`DOORBELL.commit`,
`FIRST_FAULT_CLEAR.clear`, `COMPLETION_ACK.commit`); the strobe below is derived
from the accepted-write strobe that M07 `axil_ctrl_fabric` produces when an
AXI-Lite W-beat is accepted at M05's slave port.

> **Round C3A (2026-07-12) withdrawal — `doorbell_commit_req_o`:** the C2 §10.1
> M05 output `doorbell_commit_req_o` is **WITHDRAWN**. The doorbell is now
> **M08-internal** (`doorbell_commit_pulse`, derived from M08's own write-decode
> of `DOORBELL.commit` on M08's launch_shadow slave port — see RB-01 / M08 MAS §2).
> M05 no longer accepts the DOORBELL write, no longer generates a doorbell pulse,
> and no longer returns its BRESP. The §10.1 equation and
> `assert_m05_doorbell_commit_req_one_cycle` are retained ONLY in this `>`-quoted
> provenance block; they are NOT live. The `doorbell_commit_req_i` M08 input is
> likewise removed (Domain A). This closes RB-01 (single BRESP owner = M08) and
> RB-09 (M05 BRESP owns only its own slave window).

### 10.2 `first_fault_clear_req_o` (1-cycle, M05-internal clear strobe)

```
first_fault_clear_req_o =
    (accepted_write_strobe
     AND (s_aw_addr_i == COMPLETION_FIRST_FAULT_CLEAR_OFFSET)
     AND s_w_data_i[0]
     AND m04_clear_authorized_i)       // AND-gated with the M04 qualifier
    // 1-cycle pulse, registered; gated by clear_authorized so the pulse
    // is NEVER emitted in LOCKED state (where it would be spurious).
```

`first_fault_clear_req_o` feeds back into the §2 clear path (it is the signal
that performs the actual sticky-state clear). The gating by
`m04_clear_authorized_i` happens at strobe generation, so an unauthorized
clear attempt produces NO `first_fault_clear_req_o` pulse and the §2 path
returns SLVERR (2'b10). On a same-cycle new-fault-vs-clear, **set-dominates-clear**
(RB-08): the new fault's set wins and is captured as the fresh FIRST_FAULT record
the same cycle; the OLD record is retired as authorized; BRESP stays OKAY.

### 10.3 Bindable assertions (REQ-M05-F09)

| Assertion ID | Property |
|---|---|
| `assert_m05_first_fault_clear_req_gated_by_authorized` | `first_fault_clear_req_o` implies `m04_clear_authorized_i==1` (the pulse is NEVER emitted when clear_authorized is low — e.g., LOCKED). And the pulse is exactly 1 cycle wide. |

(The withdrawn `assert_m05_doorbell_commit_req_one_cycle` is retained only in
the §10.1 provenance block above; it is NOT a live assertion in C3A.)

## 11. M08->M05 event mailboxes — clock split + second-event contract (RB-02/RB-05; C3C M-03)

M05 consumes TWO M08->M05 event classes. They differ in clock domain:

| Event class | Origin domain | Crosses CDC? | Sync | Payload |
|---|---|---|---|---|
| `launch_accept` | clk_sys | **NO** (same-domain) | none — M08's launch acceptance is decoded on M07's clk_sys AXI-Lite slave path; the event is born in clk_sys and observed by M05 in clk_sys | `{launch_sequence[31:0]}` |
| `completion` | clk_gpgpu | **YES** (the ONLY class that crosses) | clk_gpgpu -> clk_sys req/ack pulse-stretch mailbox (NO multi-bit 2FF) | `{launch_sequence, completion_sequence, completion_code, inst_cnt_0/1, cycle_cnt}` |

**C3C M-03 rationale:** the launch doorbell/launch decode lives on M07's clk_sys
AXI-Lite slave, and M08's `launch_accept` is surfaced in clk_sys. Therefore the
`m08_launch_accept_*` trio is a clk_sys SAME-DOMAIN handshake — it needs no 2FF
synchronizer. Only the `completion` event genuinely originates in clk_gpgpu (the
GPU retire) and thus uses the clk_gpgpu->clk_sys req/ack mailbox. The prior text
that treated launch_accept as a synchronized (CDC) mailbox is superseded.

### 11.1 Second-event / hold-until-ack / no-overwrite invariant (both classes)

For BOTH event classes the following contract holds:

- **At most ONE un-ACKed event per class.** The producer (M08) MUST NOT assert a
  second `*_req` with new payload until the prior `*_ack` has been observed.
- **Hold-until-ack.** M08 holds `*_req` high AND holds the payload stable from
  req-assert until M05 asserts `*_ack`. The payload is never mutated while req is
  high.
- **No overwrite of a busy mailbox.** A busy mailbox (req still pending its ack)
  MUST NOT have its pending payload overwritten; a new event is held off at M08
  until the current one is consumed.
- **Enforced by the BUFFER_OWNERSHIP single-launch-in-flight invariant** (§3 / FSM
  §8): only one launch is in flight at a time (HOST_OWNED -> DEVICE_OWNED ->
  RESULT_READY -> HOST_OWNED), so at most one launch_accept and one completion can
  be pending per launch. M08's dupdb FSM (M08 MAS §5) guarantees a single active
  launch, which is the producer-side of this same invariant.

### 11.2 Bindable assertions (C3C M-03)

| Assertion ID | Property |
|---|---|
| `assert_m05_mailbox_no_second_req_before_ack` | (per class) once `*_req` is high, no NEW payload / no second distinct `*_req` event is presented until `*_ack` is asserted. |
| `assert_m05_mailbox_payload_hold_until_ack` | (per class) while `*_req` is high, the payload (`*_seq_i` / completion bundle) is held STABLE (unchanged) until `*_ack`. |
| `assert_m08_single_launch_in_flight` | at most one launch is in flight (BUFFER_OWNERSHIP + M08 dupdb FSM) — the producer never emits a second launch_accept/completion for a new launch while a prior one is un-ACKed. Cross-referenced in M08 verification. |

## 11.3 First-fault sticky-record capture (C3F H-01 — M05 is the SOLE record owner)

M05 owns a SINGLE first-fault sticky record populated from the `first_fault_evt_*`
payload mailbox (§1). This closes H-01: the pre-C3F 1-bit scheme carried no
payload, so the generated FIRST_FAULT_* CSR next-value inputs were unconnectable
and RTL tied them to 0 (dead RAS telemetry). Now the 152-bit payload is the real
data source. **C3H F-01/F-02/F-03: the arbitration/aggregation that produces this
single payload lives in the M01 aggregator (`m01_first_fault_aggregator`, M01 MAS §5),
not in M05.** M05 sees ONE already-arbitrated 152-bit payload per accepted event and
latches it first-wins-sticky; it does not merge multiple raw producer legs itself.

### 11.3.1 Payload bit-mapping (`first_fault_evt_payload_i[151:0]` → CSR fields)

| Payload bits | Width | CSR field(s) | Notes |
|---|---|---|---|
| `[151:120]` | 32 | FIRST_FAULT_SEQ (launch_sequence) | offending launch sequence (0 if non-launch fault) |
| `[119:112]` | 8 | FIRST_FAULT_CODE (fault_code) | encoding in §12 (derived view of `arch_spec/ID/error_code.yaml`, the authority); 0x00 = reserved/no-fault (never a real captured code) |
| `[111:104]` | 8 | FIRST_FAULT_REQID (requester_id) | encoding in §13 (derived view of `arch_spec/ID/requester_id_map.yaml`, the authority) |
| `[103:40]` | 64 | FIRST_FAULT_ADDR_LO (`[71:40]`=addr[31:0]) + FIRST_FAULT_ADDR_HI (`[103:72]`=addr[63:32]) | faulting address; 0 if the fault has no address |
| `[39:8]` | 32 | FIRST_FAULT_SYNDROME (syndrome) | fault-class-specific syndrome (e.g. ECC syndrome); 0 if none |
| `[7:0]` | 8 | FIRST_FAULT_RESET_CAUSE (reset_cause) | reset-cause held sticky first-wins from capture (distinct from LIVE status_window.RESET_CAUSE). **C3H F-09: best-effort live-at-aggregation, NOT producer-fault-atomic** — filled from M02's value when M01 aggregates the event, may differ from fault-instant for a CDC-latent cross-domain fault; read event_epoch for the fault-instant epoch. |

Sum = 32 + 8 + 8 + 64 + 32 + 8 = **152**. FIRST_FAULT_VALID is a SEPARATE 1-bit
sticky field, NOT carried in the 152-bit payload; M05 sets it on capture.

Address sub-mapping (the 64-bit address slice `[103:40]` splits across the two RDL
32-bit ADDR registers, which are read over AXI-Lite at `@0x030`/`@0x034`):
`address[31:0]` = payload `[71:40]` → FIRST_FAULT_ADDR_LO; `address[63:32]` =
payload `[103:72]` → FIRST_FAULT_ADDR_HI.

### 11.3.2 Sole-owner sticky semantics

1. **FIRST observed+accepted event wins (sticky).** On the first accepted
   `first_fault_evt_req_i` (with FIRST_FAULT_VALID currently 0), M05 latches all
   six FIRST_FAULT_* fields from the payload slices in the SAME cycle it asserts
   `first_fault_evt_ack_o`, and sets FIRST_FAULT_VALID=1.
2. **Same-cycle multi-source conflict → FROZEN deterministic priority.** If the
   M01 aggregator observes more than one candidate in the same cycle,
   the winning fault_code category is chosen by this FROZEN priority (highest
   first), matching the `error_code.yaml` categories:

   `security > uncorrectable_data > protocol > availability > thermal_power > correctable_data`

   The M01 aggregator performs this arbitration and presents a SINGLE 152-bit payload
   to M05; M05 additionally enforces the same order if two events race at its
   mailbox. **Ties within a category are broken by the FROZEN 7-way leg order (C3H F-08):
   `LEG_SEC > LEG_MEM > LEG_GPGPU > LEG_HIPI > LEG_CTRL > LEG_CLK > LEG_DFT`**
   (identical to `first_fault_event.yaml` aggregator.arbitration.leg_tiebreak). This
   REPLACES the retired 4-leg `M04 > M14 > M08 > M02` producer-order text — the
   aggregator now fans in all 14 producers across the 7 legs, so the tiebreak is a
   7-way leg order, not a 4-producer order.
3. **set-dominates-clear (cross-ref RB-08, §10.2).** On a same-cycle new-fault-set
   vs authorized-clear, the new fault's set WINS and is captured as the fresh
   record that cycle; the old record is retired as authorized. BRESP stays OKAY.
4. **Bounded-ack after full (no overwrite).** Once FIRST_FAULT_VALID==1, M05 STILL
   asserts `first_fault_evt_ack_o` for every subsequent `first_fault_evt_req_i`
   within the bounded ack window (so the producer/aggregator mailbox drains and
   never wedges) — but it MUST NOT overwrite any of the six latched fields or
   VALID until an authorized clear (§2) retires the record. The ack on a full
   record is a "drop-acknowledge" (event seen, not recorded).

### 11.3.3 Bindable assertions (REQ-M05-F11)

| Assertion ID | Property |
|---|---|
| `assert_m05_first_fault_payload_captured` | On an accepted event (`first_fault_evt_req_i && first_fault_evt_ack_o` while FIRST_FAULT_VALID was 0), the six FIRST_FAULT_* fields equal the corresponding `first_fault_evt_payload_i` slices (per §11.3.1) and FIRST_FAULT_VALID sets to 1 the same/next cycle. |
| `assert_m05_first_fault_no_overwrite` | Once FIRST_FAULT_VALID==1, later accepted events do NOT change any of the six FIRST_FAULT_* fields nor VALID until an authorized FIRST_FAULT_CLEAR (§2) — with the sole exception of the RB-08 set-dominates-clear same-cycle new-fault (§11.3.2 #3). |
| `assert_m05_first_fault_evt_bounded_ack` | Every `first_fault_evt_req_i` is answered by `first_fault_evt_ack_o` within `FIRST_FAULT_ACK_MAX_CYCLES` (bounded), EVEN when the record is full (drop-acknowledge) — the mailbox never wedges. |

`FIRST_FAULT_ACK_MAX_CYCLES` = 4 (generatable param; M05 clk_sys same-domain
mailbox, so a small bound is sufficient).

## 12. fault_code[7:0] encoding — DERIVED VIEW (C3K G2)

> **INFORMATIVE / DETERMINISTIC DERIVED VIEW.** This table is NOT an authority.
> It is generated-from `arch_spec/ID/error_code.yaml` (`fault_code_numeric_map`
> ∪ `fault_code_withdrawn`). **`arch_spec/ID/error_code.yaml` is the SOLE machine
> authority for fault codes; on any discrepancy error_code.yaml wins.** Worker-C
> gate check C21 enforces set-equality between this table and
> `error_code.yaml.fault_code_partition`.
>
> `generated-from: arch_spec/ID/error_code.yaml` (fault_code_numeric_map ∪ fault_code_withdrawn)

NON-ZERO, NO-DUPLICATE 8-bit encoding for the `arch_spec/ID/error_code.yaml`
categories. `0x00` = "no fault / reserved" and is NEVER a real captured code.
The high nibble selects the category; the low nibble selects the specific error.

### 12.1 Live decode (capturable) — mirrors `error_code.yaml.fault_code_numeric_map`

| fault_code | Category | Named error (error_code.yaml) | Owner module(s) |
|---|---|---|---|
| `0x00` | — | reserved / no-fault (never captured) | — |
| `0x10` | correctable_data | ECC_SINGLE_BIT_CORRECTED | M14 |
| `0x11` | correctable_data | HIP_CRC_RETRY_SUCCESS | M11 |
| `0x20` | uncorrectable_data | ECC_DOUBLE_BIT_POISON | M14 |
| `0x21` | uncorrectable_data | HIP_ARQ_REPLAY_EXHAUSTED | M11 |
| `0x22` | uncorrectable_data | PACKET_DECODE_ILLEGAL | M08 |
| `0x30` | protocol | AXI_BURST_ILLEGAL | M08 |
| `0x31` | protocol | AXI_ID_REUSE_BEFORE_TERMINAL | M08 |
| `0x32` | protocol | AXI_ORDERING_VIOLATION | M10 |
| `0x33` | protocol | AXI_UNEXPECTED_RESPONSE | M08 |
| `0x35` | protocol | EPOCH_HANDOFF_STALE | M09, M12, M13, M16 |
| `0x36` | protocol | CTRL_PA_HI_VIOLATION | M06 |
| `0x37` | protocol | DRAM_ADDR_CANONICALITY | M14 |
| `0x40` | security | FIREWALL_APERTURE_DENY | M04, M10 |
| `0x41` | security | LIFECYCLE_ILLEGAL_TRANSITION | M04 |
| `0x42` | security | DEBUG_UNLOCK_FAILURE | M04 |
| `0x43` | security | DESCRIPTOR_VERSION_MISMATCH | M04 |
| `0x44` | security | PROFILE_MISMATCH | M04 |
| `0x45` | security | DEBUG_ILLEGAL_IR | M16 |
| `0x50` | thermal_power | THERMAL_WARN_THROTTLE | M14 |
| `0x51` | thermal_power | THERMAL_CRITICAL_DRAIN | M14 |
| `0x52` | thermal_power | POWER_EMERGENCY_SHUTDOWN | M14 |
| `0x60` | availability | HIP_LANE_TRAINING_FAIL | M11 |
| `0x61` | availability | HIP_RETRAIN_LIMIT | M11 |
| `0x62` | availability | WATCHDOG_TIMEOUT | M08 |
| `0x63` | availability | CONTROLLER_HANG | M14 |
| `0x64` | availability | CLOCK_LOSS (M02 common-mode clock/heartbeat loss) | M02 |
| `0x65` | availability | PLL_NEVER_LOCK (M02 cold-boot lock-by-deadline timeout) | M02 |
| `0x66` | availability | CTRL_DRAIN_STUCK | M06 |
| `0x67` | availability | CTRL_FABRIC_WATCHDOG | M07 |
| `0x68` | availability | DFT_MBIST_FAIL | M17 |
| `0x69` | availability | DFT_FPP_FRAMING | M18 |
| `0x6A` | availability | FABRIC_SERVICE_TIMEOUT | M10 |
| `0x6B` | availability | RESET_SEQ_ORDER_BLOCKED | M02 |

### 12.2 Withdrawn / provenance-only (NEVER captured, NOT in the live decode)

Mirrors `error_code.yaml.fault_code_withdrawn`. These codes MUST NOT appear in
the live decode list above and are never sourced by any producer leg.

| fault_code | Named error | Status | Reason |
|---|---|---|---|
| `0x34` | AXI_ORPHAN_W_BEAT | withdrawn (C3G, provenance_only) | M10 Decision-2 withdrew the orphan-W terminal path; no producer leg sources it — never captured |

The §11.3.2 same-cycle priority operates on the HIGH nibble category order:
`0x4x (security) > 0x2x (uncorrectable) > 0x3x (protocol) > 0x6x (availability) > 0x5x (thermal) > 0x1x (correctable)`.

M08-derived and M14-derived fault_code assignments (producer legs) reference this
table by name (see M08 MAS §12, M14 MAS §5).

## 13. requester_id[7:0] reservation — DERIVED VIEW (C3K G2)

> **INFORMATIVE / DETERMINISTIC DERIVED VIEW.** This table is NOT an authority.
> It is generated-from `arch_spec/ID/requester_id_map.yaml` — the SOLE machine
> authority for the requester_id namespace: transaction AXI IDs (`requesters`,
> 0x00-0x17) and non-transaction log-only reqids (`non_transaction_log_only_reqid`,
> 0xF0-0xFB). **On any discrepancy `requester_id_map.yaml` wins.**
>
> `generated-from: arch_spec/ID/requester_id_map.yaml` (requesters + non_transaction_log_only_reqid)

Two disjoint blocks:

**Transaction faults → REAL downstream AXI ID** (the ID actually on the bus):

| requester_id range | Requester | Source |
|---|---|---|
| `0x00`–`0x0F` | gpgpu_memory_adapter | 16-entry AXI ID pool (requester_id_map.yaml) |
| `0x10`–`0x17` | hipi_bulk_adapter | 8-entry AXI ID pool |

**Non-transaction faults → RESERVED log-only block `0xF0`–`0xFB`** (explicitly NOT
an AXI ID; NEVER appears on the AXI bus — a log-only tag so the record can name a
non-bus fault source). `0xF5`–`0xFB` are allocated (C3G non-transaction sources);
`0xFC`–`0xFF` remain reserved for future non-transaction sources:

| requester_id | Non-transaction fault source |
|---|---|
| `0xF0` | clock_loss (clock alive/PLL-lock loss, M02) |
| `0xF1` | thermal (thermal warn/critical/fatal, M14) |
| `0xF2` | lifecycle_violation (M04 illegal lifecycle transition / firewall) |
| `0xF3` | watchdog (M08 launch-watchdog timeout) |
| `0xF4` | controller_hang (M14 controller hang / write-completion timeout) |
| `0xF5` | epoch_handoff (M09/M12/M13/M16 epoch-drain/mismatch fatal) |
| `0xF6` | fabric (M10 non-transaction fabric fatal) |
| `0xF7` | ctrl_drain (M06 ctrl-ingress drain-stuck / pa_hi non-txn) |
| `0xF8` | dft (M17/M18 MBIST/FPP test faults) |
| `0xF9` | debug_jtag (M16 illegal-IR) |
| `0xFA` | reset_sequencer (M02 release-seq order-blocked) |
| `0xFB` | hipi_link (M11 non-txn lane-training/retrain) |
| `0xFC`–`0xFF` | reserved (future non-transaction sources) |

The `0x18`–`0xEF` gap is `unused_axi_ids` per requester_id_map.yaml
(`illegal_in_baseline; decoder fault + first-fault_record`) — a first-fault whose
requester_id decodes into that gap is itself a protocol fault (AXI_ID_REUSE /
illegal ID). requester_id = `0x00` is a VALID AXI ID (gpgpu_memory_adapter entry
0), so it is only meaningful together with a non-zero fault_code; a captured
record always has fault_code != 0x00.
