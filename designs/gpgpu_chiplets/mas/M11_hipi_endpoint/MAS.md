---
title: "M11 hipi_endpoint — MAS (G3 closure: C-07/C-11/C-12 + A.2/A.4/A.5 + RVB/RVC Round C2 2026-07-12 + RC Round C3B 2026-07-12)"
module_id: M11
module_name: hipi_endpoint
clock_domain: clk_hipi (+ 250 MHz sideband + 4 GHz PHY blackbox)
status: complete
revision: "mas-v6-g3-round-c3b-2026-07-12-c3i-f01-system-epoch"
parent_authority: "../../arch_spec/SYS/d2d_transport_profile.md, ../../arch_spec/SYS/hipi_standard_profile_matrix.yaml, ../../mas/interfaces/hipi_external_paif_flit.yaml"
---

# M11 hipi_endpoint — MAS

HIPI AXI-only profile endpoint (GB/T 46280.1-.5-2025). Owns: 1024↔128 width converter, Packet/CN engine, PAIF logic (project Packet/Flit credit **DISABLED** per OI-HIPI-002 frozen 2026-07-11), Flit engine (**400-bit on-wire: 5b header + 384b payload field + 11b tail**; transport sequence occupies payload[383:368] — C-11 FROZEN 2026-07-11), CRC9 engine (**project-defined HIPI profile — RVB-05 FROZEN 2026-07-12**: width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over 389 bits = header[4:0]+sequence[15:0]+user_payload[367:0]; no external standard specifies these params; covers header+sequence+user_payload = 389 non-CRC bits; TX and RX CRC9 engines MUST use identical frozen params, mismatch ⇒ 100% CRC fail ⇒ FATAL), ARQ engine (bounded; replay profile FROZEN 2026-07-11; retry semantics A.4 FROZEN; **DRAIN-exit raises M11-internal `arq_drain_complete` for 1 cycle — RVC-04 FROZEN 2026-07-12; NOT a chip top-level port, it is a module-internal wire between the arq_engine and the link FSM**), **RX dedup/completion cache** (**528 entries DERIVED — RVB-02/03 FROZEN 2026-07-12; = 512 replay window + 16 ack-lag guard; supersedes the underived "≥512" minimum; keyed link_epoch+sequence** — C-12 closure), **TC scheduler** (strict-priority TC_RAS + RR below — A.5 FROZEN 2026-07-11), ctrl_adapter (to M13 AXI-Lite master), bulk AXI master (to M12 CDC, ID 0x10..0x17, ≤8 OS, INCR ≤16).

> **G3 CRITICAL ROUND A 2026-07-12**: this revision closes C-07 (FATAL arcs),
> C-11 (transport sequence on-wire), C-12 (RX dedup/completion cache), and
> the coupled HIGHs A.2 (replay indexing), A.4 (retry counter semantics),
> A.5 (TC scheduler policy). OI-HIPI-002 remains FROZEN/CLOSED; all prior
> "TBD-blocking@G4" / "BLOCKED-EscalateUser" text on replay-buffer depth and
> the dedup mechanism is SUPERSEDED.

## 1. Port table (key)

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_hipi | rst_hipi_n | M02 | |
| clk_sb_i | in | 1 | clk_hipi_sb (250 MHz SDR) | rst_hipi_n | top pad | sideband |
| hipi_2p5d_bundle_i/_o | in/out | 264 | clk_hipi + 4 GHz DDR PHY | rst_hipi_n | top pad | 4 TX + 4 RX × (32+1) IO; manifest: mas/interfaces/hipi_external_paif_flit.yaml |
| hipi_tx_fwd_clk_o[3:0], hipi_rx_fwd_clk_i[3:0] | out/in | 4+4 | 4 GHz DDR | rst_hipi_n | PHY blackbox | forwarded/recovered |
| phy_lanes_trained_i[L-1:0], phy_retrain_done_i | in | L+1 | clk_hipi | rst_hipi_n | PHY/package blackbox (OI-HIPI-001) | **RC-06 FROZEN 2026-07-12**: `retrain_success` (link-FSM input) = `&phy_lanes_trained_i` AND `phy_retrain_done_i` pulse, level-held while trained, already in clk_hipi (no synchronizer). Timeout = LINK_DOWN_RECOVERY_TIMEOUT (8192 clk_hipi). PHY interior is OI-HIPI-001 blackbox. |
| m_bulk_axi_*_o/_i | out/in | AXI4 bulk master (1024-bit, ID 0x10..0x17, ≤8 OS, INCR ≤16) | clk_hipi | rst_hipi_n | M12 | to hipi_mem_cdc_bridge; signal manifest: mas/interfaces/axi4_1024_project.yaml |
| m_ctrl_axil_*_o/_i | out/in | AXI4-Lite master (64-bit AWADDR/ARADDR, 32-bit WDATA/RDATA) | clk_hipi | rst_hipi_n | M13 | to hipi_ctrl_cdc_bridge; signal manifest: mas/interfaces/axi4_lite_32.yaml. **Round C3D H-02: the ctrl master carries genuine 64-bit system addresses (AWADDR/ARADDR[63:0]); data stays 32-bit. HIPI/M11 already transports full 64-bit system physical addresses from the remote host upstream, so no address information is lost at this hop — the upper pa[63:32] bits propagate intact toward M06, the SOLE legal narrowing boundary. Tombstone: prior "AXI-Lite master (32-bit)" truncated addr to 32 bits, which would have silently dropped pa[63:32] before M06 could check it (review H-02/L-01) — superseded.** **Round C3E H-A: M11 recovers the AXI-Lite B and R channels FROM the M13 reverse (51-bit) response mailbox — B beat (BRESP) on writes, R beat (RDATA[31:0]+RRESP) on reads. A control-plane READ (ARVALID) issued by this master now has a real RDATA return path; the master's R channel is driven by M13 from the response mailbox with 1:1 response correlation to the issued AR. The full AW/W/B/AR/R 5-channel master is transported (forward request 120b + reverse response 51b), WSTRB[3:0] preserved.** |
| link_state_o[2:0] | out | 3 | clk_hipi | rst_hipi_n | to M05 (via M13 CDC) | RESET/SIDEBAND_ALIVE/.../READY/RETRAIN/LINK_DOWN/FATAL |
| link_epoch_o[15:0] | out | 16 | clk_hipi | rst_hipi_n | to M05 (via M13 CDC) | stamped on RX Flits + part of dedup cache key (C-09/C-12 share) |
| replay_buffer_status_o[15:0] | out | 16 | clk_hipi | rst_hipi_n | to M05 | replay depth monitor |
| dedup_cache_status_o[7:0] | out | 8 | clk_hipi | rst_hipi_n | to M05 | dedup/completion cache occupancy + first-fault |
| first_fault_o | out | 1 | clk_hipi | rst_hipi_n | to M05 (local event strobe; record via `u_ff_cdc_hipi`, LEG_HIPI) | link/CRC/ARQ/dedup violation VALID (bare-bit form retained as the local event strobe; **C3G H-01.A** the first-fault *record* is now sourced through the payload bundle below; **C3H F-07** carried on the dedicated first-fault crossing, not the M13 ctrl mailbox). |
| m11_first_fault_valid_o | out | 1 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator (LEG_HIPI, via dedicated `u_ff_cdc_hipi`) | **C3G H-01.A / C3H F-07** M11 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via **LEG_HIPI** over the **DEDICATED 168-bit `u_ff_cdc_hipi` cbb_req_ack_sync (clk_hipi → clk_sys), NOT the M13 120/51 control mailbox** (arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs); NO new multi-bit 2FF; escape bounded even when M13 is busy/EPOCH_DRAIN/EPOCH_FATAL). |
| m11_first_fault_code_o[7:0] | out | 8 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator | **C3G H-01.A** M11-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map, split from the old lumped "link/CRC/ARQ/dedup"): `0x11` HIP_CRC_RETRY_SUCCESS (CRC9 error recovered by ARQ replay), `0x21` HIP_ARQ_REPLAY_EXHAUSTED (`arq_max_negotiations=3` exhausted → DRAIN→LINK_DOWN→FATAL), `0x60` HIP_LANE_TRAINING_FAIL (lane training never reaches trained), `0x61` HIP_RETRAIN_LIMIT (LINK_DOWN recovery retrain limit / `LINK_DOWN_RECOVERY_TIMEOUT` expiry). These are the exact codes review flagged as promised-but-unsourceable. |
| m11_first_fault_reqid_o[7:0] | out | 8 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): a CRC/ARQ fault tied to an in-flight bulk transaction → the offending hipi_bulk AXI ID (`0x10`–`0x17`). A non-transaction link-management fault (`0x60` lane-training, `0x61` retrain-limit, or a `0x11`/`0x21` with no bound bulk txn) → reqid `0xFB` hipi_link (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid: `0xFB hipi_link(M11 non-txn lane-training/retrain 0x60/0x61)`). |
| m11_first_fault_addr_o[63:0] | out | 64 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator | **C3G H-01.A** faulting address: for a CRC/ARQ fault bound to a bulk AXI beat, the offending bulk transaction PA; `0` for a pure link-management fault (`0x60`/`0x61`, non-address). |
| m11_first_fault_syndrome_o[31:0] | out | 32 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator | **C3G H-01.A** syndrome carries the link-event context: `{link_epoch_o[15:0], link_state_o[2:0], sequence[..], retry_count, ...}` — `link_epoch_o` feeds the syndrome so the M05 aggregator can correlate the event to the offending link epoch; `0` if none. **C3I F-01: `link_epoch_q` is a link diagnostic carried in syndrome ONLY; it is NOT the first-fault event_epoch and does NOT enter the M01 stale-event compare (the event_epoch is now stamped from the system `current_epoch_hipi_i`).** |
| m11_first_fault_event_epoch_o[15:0] | out | 16 | clk_hipi | rst_hipi_n | to M05 first_fault aggregator (LEG_HIPI) | **C3I F-01 (supersedes C3H F-03)** per-producer event epoch: M11 stamps the SYSTEM `current_epoch_hipi_i[15:0]` (M02 system current_epoch synced to the clk_hipi side) into envelope[167:152] ATOMICALLY at fault detection; the M01 aggregator compares it to the live clk_sys current_epoch and drops a stale (cross-reset-boundary) event. NOT back-filled at aggregation time. **`link_epoch_q` is NO LONGER the event_epoch source** — it is a link-local diagnostic (carried only in `m11_first_fault_syndrome_o`) and does NOT enter the M01 stale-event compare. |
| current_epoch_hipi_i[15:0] | in | 16 | clk_hipi | rst_hipi_n | M02 epoch bus (M02 `current_epoch_o` is the SINGLE system-epoch owner; its clk_sys-native value reaches the clk_hipi side via the existing domain-safe epoch-handoff/2ff path — the SAME M02 source that M12's clk_hipi side and M13 both consume; none of these source M05) | **C3I F-01 / C3K G4** SYSTEM current_epoch on the clk_hipi side; the SOLE source for m11_first_fault_event_epoch_o. |
| m11_first_fault_ack_i | in | 1 | clk_hipi | rst_hipi_n | from M05 LEG_HIPI sub-aggregator (via the dedicated `u_ff_cdc_hipi`) | **C3H F-05/F-01/F-07** hold-until-ack: M11 holds `m11_first_fault_valid_o` + the payload bundle + `m11_first_fault_event_epoch_o` stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). The ack returns over the **DEDICATED 168-bit `u_ff_cdc_hipi` cbb_req_ack_sync (clk_hipi→clk_sys), NOT the M13 120/51 control mailbox** — so the first-fault escape stays bounded even when M13 is busy/EPOCH_DRAIN/EPOCH_FATAL. |

### 1.1 Internal signals (M11-INTERNAL; NOT chip top-level ports)

| Signal | Width | Clock | Driver | Consumer | Notes |
|---|---|---|---|---|---|
| `arq_drain_complete` | 1 | clk_hipi | arq_engine (raised for exactly 1 cycle on DRAIN-exit: retry-exhaustion OR link RETRAIN/FATAL) | link FSM (READY→LINK_DOWN with priority over crc_error_threshold/ack_timeout→RETRAIN; **RC-05 FROZEN 2026-07-12**: FATAL escalation via arq_drain_complete has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases, not just the READY-sideband_lost branch) | **RVC-04 FROZEN 2026-07-12 — M11-internal wire between two M11 sub-engines; explicitly NOT a chip top-level port.** Drives `assert_m11_arq_drain_complete_drives_link_down`. |
| `link_down_recovery_count_q` | 14 | clk_hipi | link FSM (counts cycles in LINK_DOWN) | link FSM (timeout compare) | **RC-04 FROZEN 2026-07-12**: counter moved to clk_hipi (was clk_sb). **G-C3L-1 CLOSED 2026-07-14**: width widened 13→**14 bit (`[13:0]`, max 16383)** and comparator changed `==`→`>= 14'd8192`. Starts at 0 on LINK_DOWN entry, increments by 1 per clk_hipi cycle while in LINK_DOWN without recovery, and **saturates/holds at the threshold (no wrap — never rolls 16383→0)**. Prior/closed bug: the old 13-bit reg (`[12:0]`, max 8191) with `== 8192` could NEVER equal the threshold (8192 = 2^13 unrepresentable in 13 bits) → dead counter → FATAL escape never fired → LINK_DOWN hung forever. Sibling dead-counter pattern already fixed: M03 `[8:0]>=9'd256`, M07 `[8:0]>=9'd256`, M13/M16 `[5:0]>=6'd32`. Saturates at LINK_DOWN_RECOVERY_TIMEOUT=8192 clk_hipi cycles = 16.384 µs @ 500 MHz (was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, now in the FSM's own clock domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears; threshold VALUE 8192 unchanged, only WIDTH and COMPARATOR changed). The entire LINK_DOWN recovery arc (TRAINING-or-FATAL) is now in clk_hipi. |
| `link_epoch_q` | 16 | clk_hipi | link FSM (OWNER/WRITER — **RC-03 FROZEN 2026-07-12**: NOT sourced from M02; M11 link FSM is the writer) | TX Flit stamp + RX dedup cache key + `link_epoch_o` | C-09 share; RVB-06 FROZEN 2026-07-12: monotonic, never 0x0000 as live, starts 0x0001 after cold-POR. **RC-03 FROZEN 2026-07-12**: this register is OWNED BY M11 (the link FSM is the writer); it is NOT sourced from M02's `current_epoch`. M02's `current_epoch` is the SYSTEM reset epoch (cold-POR first boot increments to 0x0002); M11's `link_epoch_q` is the LINK-local epoch (starts 0x0001 after cold-POR, bumps on RETRAIN/FATAL-recovery). Different registers, different reset/increment rules — do not conflate them. **C3I F-01: `link_epoch_q` is a link diagnostic carried in syndrome ONLY; it is NOT the first-fault event_epoch and does NOT enter the M01 stale-event compare (the event_epoch is now stamped from the system `current_epoch_hipi_i`).** |

## 2. ARQ / replay / dedup profile (FROZEN 2026-07-11 + G3 round A 2026-07-12 + RVB/RVC Round C2 2026-07-12)

| Parameter | Value | Derivation / semantics |
|---|---|---|
| project Packet/Flit credit | **DISABLED** | project decision; no flow-control credit on Packet/Flit layer |
| ARQ_TIMEOUT | 500 ns | = 250 clk_hipi cycles @ 500 MHz |
| arq_max_negotiations | **3 retransmit attempts per Flit** (4 total transmissions) — A.4 FROZEN | bounded per GB/T 46280.3; on exhaustion → DRAIN (bounded) → LINK_DOWN → FATAL |
| DRAIN bound | drain-complete watchdog = `arq_timeout_cycles × 2` = 500 clk_hipi cycles | if DRAIN not empty at watchdog expiry → FATAL; DRAIN is NOT a sink state |
| replay window | **512 full-Flit (400-bit) entries** — A.2 FROZEN | 46 GB/s user-payload × 500 ns ÷ 46 B/Flit = 500 → pow2 512 |
| replay buffer indexing | by sequence[15:0]; TX inserts on TX-emit, RX-driven ACK evicts | A.2 FROZEN |
| replay buffer wraparound | seq increments mod 65536; in-flight 512 << 32768 half-space → unambiguous | A.2 FROZEN |
| replay buffer overflow | TX MUST backpressure PAIF/TC scheduler when in-flight == 512; never silently drops | A.2 FROZEN |
| project sequence width | **16 bit**, on-wire in payload[383:368] — C-11 FROZEN | transport-level, allocated by TX endpoint |
| **RX dedup/completion cache** | **528 entries (DERIVED), keyed `link_epoch[15:0] + sequence[15:0]`** — RVB-02/03 FROZEN 2026-07-12 (supersedes the underived "≥512" minimum from C-12); **RC-01 FROZEN 2026-07-12**: ack_lag_guard decomposed per-component (width_conv 8 + ack_process 4 + eviction_writeback 2 + safety 2 = 16) ⇒ depth stays 528 | derivation: replay_window (512) + ack_lag_guard (16, decomposed RC-01) = 528; enforces SYS-053 exactly-once |
| dedup cache same-cycle priority | **query/hit-before-evict** — RVB-02 FROZEN 2026-07-12; **RC-02 FROZEN 2026-07-12**: realized by 1R1W dual-port (register-file or dual-port SRAM) read-before-write. Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is later substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used; a duplicate arriving in the 1-cycle window is held by the ARQ hold-until-ack contract. | on any cycle, a lookup is resolved BEFORE any eviction eligible this cycle; a duplicate whose entry is eligible-for-eviction this cycle still HITs |
| dedup cache semantics | (i) in-flight dup (seq in active replay window, not yet completed) → suppress, no side-effect; (ii) completed dup → return cached completion, suppress; (iii) first arrival → execute side effect, store completion | C-12 FROZEN |
| dedup cache eviction | only after (ACK sent for that seq) AND (TX replay window advanced past that seq) | C-12 FROZEN; never time-based |
| **CRC9 profile (project-defined HIPI)** | **width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over 389 bits = header[4:0]+sequence[15:0]+user_payload[367:0]; 9-bit residue in tail[8:0]; no external standard specifies these params** — RVB-05 FROZEN 2026-07-12; **RC-08 FROZEN 2026-07-12: RX check = DIRECT recompute over the 389-bit field, compare to received `tail[8:0]`; the prior "no residue trick (clean-check 0x000)" claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits** | TX and RX CRC9 engines MUST use identical frozen params; mismatch ⇒ 100% CRC fail ⇒ infinite replay ⇒ FATAL. Golden vectors V1..V5 (see hipi_external_paif_flit.yaml `crc9_profile:`) are the FIELD-CRC values the RX compares against (NOT residue-after-append values). |
| **Sequence-wrap (RVB-04 FROZEN 2026-07-12)** | seq 0x0000 RESERVED ("null/sentinel"; no live data Flit carries seq==0); first live seq after (re)train or wrap = 0x0001; at seq==0xFFFF → DRAIN (500-cyc watchdog) → wait for replay buffer empty AND dedup cache empty for current link_epoch → bump link_epoch +1 → reset seq to 0x0000 (next live = 0x0001). UNIQUE wrap flow. | TX never transmits a seq value still present in any live replay-buffer or dedup-cache entry. |
| **link_epoch (RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 M11-owned)** | 16 bit; monotonic; never 0x0000 as live (0x0000 = "uninitialized/invalid"; RX rejects any Flit with link_epoch==0x0000); starts at 0x0001 after cold-POR (**RC-03**: M11 link-local epoch first live value; NOT sourced from M02); FATAL→RESET bumps by +1; if increment would produce 0x0000 (epoch-space wrap) → link-lifetime-exhausted FATAL requiring cold-POR (defined, not silent; never-in-practice). **RC-03 FROZEN 2026-07-12**: `link_epoch_q` is OWNED BY M11 (the link FSM is the writer); it is NOT sourced from M02's `current_epoch`. M02's `current_epoch` is the SYSTEM reset epoch (cold-POR first boot = 0x0002); M11's `link_epoch_q` is the LINK-local epoch (starts 0x0001, bumps on RETRAIN/FATAL-recovery). Different registers, different reset/increment rules. | stale-epoch Flit dropped at RX (soft error); epoch is part of dedup cache key |
| **arq_drain_complete (RVC-04 FROZEN 2026-07-12; RC-05 FROZEN 2026-07-12 global FATAL priority)** | M11-INTERNAL one-cycle pulse from arq_engine on DRAIN-exit; consumed by link FSM; **NOT a chip top-level port** (module-internal wire between the two M11 sub-engines) | READY→LINK_DOWN on `arq_drain_complete` has priority over crc_error_threshold/ack_timeout→RETRAIN. **RC-05 FROZEN 2026-07-12**: FATAL escalation (arq_drain_complete → FATAL branch via LINK_DOWN timeout) has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch). |
| **LINK_DOWN recovery (RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12 clk_hipi @ 8192)** | LINK_DOWN is NOT FATAL-only. On entry: start `link_down_recovery_count_q` (in clk_hipi per RC-04), attempt sideband-driven retrain. `LINK_DOWN_RECOVERY_TIMEOUT` = **8192 clk_hipi cycles = 16.384 µs @ 500 MHz** (RC-04: was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, now in the FSM's own clock domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears). clk_sb-originated events the link FSM consumes (sideband_alive, retrain triggers) cross clk_sb→clk_hipi via an EXPLICIT 2FF synchronizer (single-bit level/toggle; no multi-bit signal crosses here). sideband re-alive + retrain success within timeout → TRAINING (bump epoch, re-prime dedup); timeout expiry → FATAL (cold-POR only). The entire recovery arc is in clk_hipi. | SUPERSEDES the vacuous "transition to FATAL if not recovered" qualifier. |
| TC scheduler policy | strict-priority TC_RAS, then round-robin over (TC_CTRL/TC_WR/TC_RD) — A.5 FROZEN; **RC-16 FROZEN 2026-07-12**: order frozen across all artifacts — TC_RAS = strict-highest, TC_CTRL = round-robin BELOW TC_RAS (NOT strict-highest itself; competes equally with TC_WR/TC_RD in the RR pool). Supersedes the prior d2d_traffic_class_and_cn_mapping.md text that said "TC_CTRL highest priority". | TC_RAS provably never blocked by TC_WR/TC_RD |
| TC_CTRL / TC_RAS / TC_WR / TC_RD queues | 4 independent queues, 8 entries each | endpoint scheduler; per-queue backpressure via PAIF ready |
| replay side-effect rule | **replay re-sends Flits ONLY — MUST NOT re-execute DRAM/CSR/doorbell/GPGPU-launch side effects** (SYS-053) | enforced by dedup cache (C-12) layered above ARQ |
| link_epoch[15:0] | 16 bit; re-stamped on every RESET→READY transition + on every RETRAIN that survives to READY | C-09 share; part of dedup cache key; stale-epoch Flit dropped at RX (soft error) |

## 3. Protocol / reset-epoch behavior
- AXI-only profile; 1024-bit internal beat ↔ 8× 128-bit standard-side.
- WSTRB/WLAST/RLAST/ID/RESP + sequence preserved across width conversion.
- **C-11 (FROZEN 2026-07-11)**: the transport sequence[15:0] IS placed on-wire in payload[383:368]; user payload is the 368-bit (= 46-byte) remainder payload[367:0]. The 11-bit tail holds only 2 framing bits + the 9-bit CRC9; it does NOT hold the sequence. CRC9 (project-defined HIPI profile, RVB-05 FROZEN 2026-07-12 — width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over 389 bits; no external standard specifies these params; **RC-08 FROZEN 2026-07-12**: RX = DIRECT recompute over the 389-bit field, compare to received `tail[8:0]`; the prior clean-check 0x000 / residue-after-append claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN) covers header[4:0] + sequence[15:0] + user_payload[367:0] = 389 non-CRC bits.
- PAIF ready=1 = backpressure (legal); Packet/Flit credit is DISABLED (no flow-control credit).
- ARQ replay: never reissue DRAM write/CSR write/GPGPU launch on replay (SYS-053). Replay re-sends Flits ONLY. The dedup cache (§2) is the SOLE mechanism that makes ARQ replay safe above side-effecting transport ops.
- **Link reliability (FROZEN 2026-07-11; CRC9 profile RVB-05 FROZEN 2026-07-12; RC-08 RX-direct-recompute FROZEN 2026-07-12)**: per-Flit CRC9 (**project-defined HIPI profile** — width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, MSB-first; no external standard specifies these params) is the SOLE HIPI reliability mechanism; **ECC10/FEC DISABLED** (no forward error correction). **RC-08 FROZEN 2026-07-12**: the RX check is EXACTLY ONE rule — recompute CRC9 over the frozen 389-bit field (header[4:0]+seq[15:0]+user_payload[367:0], MSB-first) and compare to received `tail[8:0]` (DIRECT comparison; no residue-after-append property is claimed or required; the prior clean-check 0x000 claim was FALSE and is withdrawn; an RX checker written as crc9(field+crc)==0 would reject all valid Flits). Retransmit triggers: (1) RX per-Flit CRC9 failure (direct recompute != tail[8:0]) -> NACK -> TX re-emits that Flit; (2) ARQ ack-timeout (250 clk_hipi). Both retransmit from the 512-entry replay buffer (≤3 retransmit attempts — A.4). Sustained CRC-error threshold -> link RETRAIN. DRAM-TSV SECDED ECC is a separate domain.
- **Epoch (C-09 share; RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 M11-owned)**: M11 TX stamps every Flit with the current `link_epoch[15:0]` (kept in the sideband + a TX register; the epoch itself is NOT carried inside the 400-bit Flit field, only the 16-bit sequence is). M11 RX captures the RX link_epoch at link-up + on every RETRAIN-that-survives-to-READY, and uses `(link_epoch, sequence)` as the dedup cache key. A stale-epoch Flit (link_epoch mismatch at RX) is dropped as a soft error (no side-effect). The epoch bumps on every cold-POR and every surviving RETRAIN. **RVB-06 invariant**: link_epoch is monotonic, never 0x0000 as a live value (0x0000 = "uninitialized/invalid"; RX rejects any Flit with link_epoch==0x0000), starts at 0x0001 after cold-POR. **RC-03 FROZEN 2026-07-12**: `link_epoch_q` is OWNED BY M11 (the link FSM is the writer); it is NOT sourced from M02's `current_epoch`. M02's `current_epoch` is the SYSTEM reset epoch (cold-POR first boot increments to 0x0002); M11's `link_epoch_q` is the LINK-local epoch (starts 0x0001 after cold-POR, bumps on RETRAIN/FATAL-recovery). Different registers, different reset/increment rules — do not conflate them. A FATAL→RESET increment that would produce 0x0000 (epoch-space wrap) is a link-lifetime-exhausted FATAL requiring cold-POR (defined, not silent).
- HIPI link power: U0 baseline only; U1/U2 not-implemented-not-advertised.

## 4. Key parameters / dependencies
- HIPI bulk OS=8 (SYS-047); INCR ≤16 beats (HIPI_BULK_MAX_AXI_BEATS, frozen).
- Replay buffer depth: **512 full-Flit entries** (A.2 FROZEN).
- RX dedup/completion cache depth: **528 entries (DERIVED)** — RVB-02/03 FROZEN 2026-07-12 (= 512 replay window + 16 ack-lag guard; supersedes the underived "≥512" minimum from C-12); **RC-01 FROZEN 2026-07-12**: ack_lag_guard decomposed per-component (width_conv 8 + ack_process 4 + eviction_writeback 2 + safety 2 = 16) ⇒ depth stays 528.
- Dedup same-cycle priority: **query/hit-before-evict** — RVB-02 FROZEN 2026-07-12; **RC-02 FROZEN 2026-07-12**: realized by 1R1W dual-port (register-file or dual-port SRAM) read-before-write. Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used and a duplicate in the 1-cycle window is held by the ARQ hold-until-ack contract.
- Transport sequence width: **16 bit**, on-wire in payload[383:368] (C-11 FROZEN).
- User payload: **368 bit = 46 byte** per Flit (C-11 FROZEN; PPA delta reported to main agent).
- **CRC9 profile (project-defined HIPI; RVB-05 FROZEN 2026-07-12; RC-08 FROZEN 2026-07-12 RX = direct recompute)**: width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over 389 bits = header[4:0]+sequence[15:0]+user_payload[367:0]; 9-bit residue in tail[8:0]; no external standard specifies these params. TX and RX CRC9 engines MUST use identical frozen params. **RC-08**: RX check = recompute over 389-bit field and DIRECT-compare to `tail[8:0]`; the prior clean-check 0x000 / residue-after-append claim was FALSE for the direct-CRC convention and is WITHDRAWN.
- **Sequence-wrap invariant (RVB-04 FROZEN 2026-07-12)**: seq 0x0000 reserved; first live=0x0001; at 0xFFFF → DRAIN → drain-buffer-empty AND dedup-cache-empty-for-epoch → bump link_epoch → reset seq; UNIQUE flow.
- **link_epoch invariant (RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 M11-owned)**: monotonic, never 0x0000 as live, starts 0x0001 after cold-POR (M11 link-local), FATAL→RESET +1, wrap-to-0 = FATAL. **RC-03**: `link_epoch_q` is OWNED BY M11 (link FSM is the writer); NOT sourced from M02. M02's `current_epoch` (system reset epoch, cold-POR first boot 0x0002) and M11's `link_epoch_q` are DIFFERENT registers with different reset/increment rules.
- **arq_drain_complete (RVC-04 FROZEN 2026-07-12; RC-05 FROZEN 2026-07-12 global FATAL priority)**: M11-INTERNAL one-cycle pulse, arq_engine → link FSM; NOT a chip top-level port. **RC-05**: FATAL escalation via arq_drain_complete has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch).
- **LINK_DOWN_RECOVERY_TIMEOUT = 8192 clk_hipi cycles = 16.384 µs @ 500 MHz** (**RC-04 FROZEN 2026-07-12**: counter moved to clk_hipi; was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, FSM's own domain; RVC-03/06 FROZEN 2026-07-12 baseline preserved; derived = 2× worst-case SIDEBAND_ALIVE→PROFILE_CHECK→TRAINING→READY bringup). clk_sb→clk_hipi sideband signals cross via an EXPLICIT 2FF synchronizer (single-bit level/toggle; no multi-bit crossing).
- TC scheduler: strict-priority TC_RAS + RR (TC_CTRL/TC_WR/TC_RD) (A.5 FROZEN; **RC-16 FROZEN 2026-07-12**: order frozen — TC_RAS = strict-highest, TC_CTRL = round-robin BELOW TC_RAS).
- Retry semantics: `arq_max_negotiations=3` = 3 retransmit attempts per Flit (A.4 FROZEN).
- Dependencies: M02 (clk_hipi/clk_hipi_sb), M12 (bulk CDC), M13 (ctrl CDC), M05 (status).

## 4.1 RVB/RVC Round C2 closure (2026-07-12)

This subsection summarizes the 8 findings closed in Round C2 (semantic edits only; NO RTL, NO mas.json/PPA touched). Each is FROZEN in this revision and cross-references the FSM.md / datapath.md / verification.md / tasks.md / hipi_external_paif_flit.yaml / hipi_standard_profile_matrix.yaml / d2d_transport_profile.md edits.

| Finding | Class | Freeze summary | Primary evidence |
|---|---|---|---|
| **RVB-02** | dedup same-cycle priority | **query/hit-before-evict**: on any cycle a dedup-cache lookup is resolved BEFORE any eviction eligible this cycle; a duplicate whose entry is eligible-for-eviction this cycle still HITs. | FSM.md §4 header note; datapath.md §3; verification.md `assert_m11_dedup_query_before_evict`; hipi_external_paif_flit.yaml `same_cycle_priority: query_hit_before_evict`. |
| **RVB-03** | dedup depth DERIVED | **528 entries** = replay_window (512) + ack_lag_guard (16, bounds ACKed-but-eviction-not-yet-applied due to ARQ retry pipeline + PAIF elastic buffer + 8:1 width-conv ≤16). Eviction condition unchanged. Supersedes the underived "≥512" minimum. | FSM.md §4 + §7; datapath.md §3/§4 (528 × ~64b ≈ 33.8 Kbit ≈ 4.2 KiB); verification.md `assert_m11_rx_dedup_cache_depth_13` (now proven at 528); hipi_external_paif_flit.yaml `rx_dedup_depth: 528`. |
| **RVB-04** | sequence-wrap invariant | seq 0x0000 reserved; first live=0x0001; at 0xFFFF → DRAIN → wait for replay-buffer-empty AND dedup-cache-empty-for-link_epoch → bump link_epoch → reset seq. UNIQUE flow. TX never transmits a seq still present in any live replay-buffer or dedup-cache entry. | FSM.md §7; verification.md `assert_m11_seq_wrap_drains_first`; hipi_external_paif_flit.yaml `sequence_wrap:` block. |
| **RVB-05** | CRC9 profile (project-defined) | width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, no residue trick (clean-check 0x000), MSB-first over 389 bits; 9-bit residue in tail[8:0]; no external standard specifies these params. TX/RX MUST match (mismatch ⇒ 100% fail ⇒ FATAL). Golden vectors V1..V5 machine-recomputable. | FSM.md §7; datapath.md §1 CRC9 datapath line; verification.md `assert_m11_crc9_tx_rx_param_match`; tasks.md `m11_crc9_golden_vectors`; hipi_external_paif_flit.yaml `crc9_profile:`; hipi_standard_profile_matrix.yaml CRC9 row. |
| **RVB-06** | link_epoch invariant | monotonic, never 0x0000 as live, starts 0x0001 after cold-POR (M11 link-local epoch; **RC-03 FROZEN 2026-07-12**: NOT sourced from M02 — M02 `current_epoch` is a different register), FATAL→RESET +1, wrap-to-0 = link-lifetime-exhausted FATAL requiring cold-POR (defined, not silent). RX rejects any Flit with link_epoch==0x0000. | FSM.md §7; MAS.md §3 Epoch; verification.md `assert_m11_link_epoch_never_zero_live`; hipi_external_paif_flit.yaml `link_epoch_never_zero: true`; d2d_transport_profile.md FATAL→RESET epoch bump. |
| **RVC-03** | LINK_DOWN recovery bounded | LINK_DOWN is NOT FATAL-only. On entry start `link_down_recovery_count_q` (in clk_hipi per RC-04; was clk_sb), attempt sideband retrain. `LINK_DOWN_RECOVERY_TIMEOUT=8192 clk_hipi` = 16.384 µs @ 500 MHz, ~16.4 µs (RC-04 FROZEN 2026-07-12; was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, FSM's own domain; derived = 2× worst-case bringup). sideband re-alive + retrain success within timeout → TRAINING (bump epoch, re-prime dedup); timeout → FATAL (cold-POR only). SUPERSEDES the vacuous "transition to FATAL if not recovered" qualifier. | FSM.md §2 LINK_DOWN arcs; MAS.md §2 LINK_DOWN recovery row; verification.md `assert_m11_link_down_recovery_bounded`. |
| **RVC-04** | arq→link coupling (M11-INTERNAL) | arq_engine raises `arq_drain_complete` for 1 cycle on DRAIN-exit; link FSM READY→LINK_DOWN on this pulse with priority over crc_error_threshold/ack_timeout→RETRAIN. **NOT a chip top-level port** — module-internal wire between two M11 sub-engines. | FSM.md §2 + §3 + §7; MAS.md §1.1 internal signals; verification.md `assert_m11_arq_retry_semantics_9` (restated) + `assert_m11_arq_drain_complete_drives_link_down`; tasks.md `m11_arq_drain_complete_drives_link_down`. |
| **RVC-06** | LINK_DOWN timeout → FATAL | The timeout-expiry arc of the RVC-03 recovery: `link_down_recovery_count_q >= LINK_DOWN_RECOVERY_TIMEOUT` (`>= 14'd8192`; G-C3L-1 CLOSED 2026-07-14 — was `==`, dead on the old 13-bit reg) without recovery → FATAL (cold-POR only). | FSM.md §2 LINK_DOWN timeout arc; verification.md `assert_m11_link_down_recovery_bounded`; tasks.md `m11_link_down_timeout_to_fatal`. |

## 4.2 RC Round C3B closure (2026-07-12)

This subsection summarizes the 9 findings closed in Round C3B Domain B (semantic edits only; NO RTL, NO mas.json/PPA touched). Each is FROZEN in this revision and cross-references the FSM.md / datapath.md / verification.md / tasks.md / hipi_external_paif_flit.yaml / SYS profile edits.

| Finding | Class | Freeze summary | Primary evidence |
|---|---|---|---|
| **RC-08** | CRC9 RX check = DIRECT recompute | The RX check is EXACTLY ONE rule: recompute CRC9 over the frozen 389-bit field (header[4:0]+seq[15:0]+user_payload[367:0], MSB-first) and compare to received `tail[8:0]` (DIRECT comparison). The prior `clean_check / residue_after_append = 0x000` claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits. The 5 golden vectors (V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F) are canonical (old 0x03B/0x1D3/0x107/0x167 WITHDRAWN Round C3C, not reproducible from the frozen generator) — they are the field-CRC values the RX compares against (NOT residue-after-append values). Main agent recomputes/confirms. | FSM.md §7; datapath.md §1; verification.md `assert_m11_crc9_rx_direct_recompute`; hipi_external_paif_flit.yaml `crc9_profile.rx_check_rule`; hipi_standard_profile_matrix.yaml CRC9 row. |
| **RC-04** | LINK_DOWN counter → clk_hipi | `link_down_recovery_count_q` moved to **clk_hipi** (the link FSM's own clock, 500 MHz). Bound frozen at **8192 clk_hipi cycles = 16.384 µs** (was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, now in the FSM's own domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears). clk_sb-originated events the link FSM consumes (sideband_alive, retrain triggers) cross clk_sb→clk_hipi via an EXPLICIT 2FF synchronizer (single-bit level/toggle; no multi-bit crossing). The entire recovery arc (TRAINING-or-FATAL) is in clk_hipi. | MAS.md §1.1 + §4; FSM.md §2 + §7; verification.md `assert_m11_link_down_recovery_bounded` (updated); tasks.md LINK_DOWN_RECOVERY_TIMEOUT; hipi_external_paif_flit.yaml `link_down_recovery_timeout_cycles_hipi`; clock_reset_crossing_matrix.yaml CDC-11. |
| **RC-03** | link_epoch_q owned by M11 | M11's `link_epoch_q` is OWNED BY M11 (the link FSM is the writer). It is NOT sourced from M02's `current_epoch`. The two are DIFFERENT registers with different reset/increment rules: M02's `current_epoch` = SYSTEM reset epoch (cold-POR first boot increments to 0x0002); M11's `link_epoch_q` = LINK-local epoch (starts 0x0001 after cold-POR, bumps on RETRAIN/FATAL-recovery). The "M02 source" language is REMOVED from all M11 artifacts. RVB-06 invariants (monotonic, never 0x0000 live, wrap-to-0 ⇒ FATAL) preserved. | MAS.md §1.1 + §2 + §3 + §4.1; FSM.md §7; verification.md `assert_m11_link_epoch_never_zero_live` (updated); hipi_external_paif_flit.yaml `link_epoch_owner`. |
| **RC-01** | ack_lag_guard per-component decomposition | ack_lag_guard=16 decomposed per-component with explicit units + concurrency: width_converter=8 clk_hipi (FIXED 8-cycle pipeline, 8×128→1024), ack_process_pipeline=4 clk_hipi (issue→route→eligibility-register), eviction_writeback=2 clk_hipi (write-enable decode + RAM write), safety_margin=2 clk_hipi (tool-inserted buffer/PVT/scheduling slip). Sum = 8+4+2+2 = 16 ⇒ dedup depth stays **528** (no depth raise needed). The prior "ARQ retry pipeline depth + PAIF elastic buffer + 8:1 width-conv, bounded ≤16" derivation is REFINED by this per-component table. | MAS.md §2 RX dedup row + §4; datapath.md §3/§4; hipi_external_paif_flit.yaml `rx_dedup_completion_cache.ack_lag_guard_decomposition_rc01_2026_07_12`. |
| **RC-02** | dedup storage primitive | Dedup-cache storage FROZEN as **1R1W dual-port (register-file or dual-port SRAM) with read-before-write same-cycle semantics**. Single-port-SRAM-with-same-cycle-claim is PROHIBITED (the ambiguous dual-interpretation RC-02 closed). If single-port SRAM is later substituted, an EXPLICIT 2-cycle pipeline (query cycle 1, evict cycle 2) is used and a duplicate arriving in the 1-cycle window is held by the ARQ hold-until-ack contract. CHOICE FROZEN: 1R1W dual-port / register-file (default; dual-port SRAM acceptable as drop-in). | MAS.md §2 dedup same-cycle row; datapath.md §3; hipi_external_paif_flit.yaml `rx_dedup_completion_cache.storage_primitive_rc02_2026_07_12`; DFT.md §3. |
| **RC-06** | retrain_success PHY source | `retrain_success` defined precisely as a PHY-abstraction signal: source = `&phy_lanes_trained_i[L-1:0]` (all-asserted) AND `phy_retrain_done_i` pulse; clock = clk_hipi; signal kind = level (held HIGH while trained); synchronization = none (already in clk_hipi); timeout = LINK_DOWN_RECOVERY_TIMEOUT (8192 clk_hipi) — if not asserted within timeout → FATAL. Named ports added to M11 MAS §1 (`phy_lanes_trained_i`, `phy_retrain_done_i`). PHY interior is OI-HIPI-001 blackbox. | MAS.md §1 port table; FSM.md §1 + §2 RETRAIN arcs; verification.md `assert_m11_retrain_success_phy_source`; hipi_external_paif_flit.yaml `retrain_success_phy_abstraction_rc06_2026_07_12`. |
| **RC-16** | traffic-class order frozen | TC scheduler order FROZEN: **TC_RAS = strict-highest; TC_CTRL = round-robin BELOW TC_RAS** (competes equally with TC_WR/TC_RD); TC_WR/TC_RD = round-robin. The prior `d2d_traffic_class_and_cn_mapping.md` text that said "TC_CTRL highest priority" was WRONG and is corrected (revision bumped + supersede note added). | MAS.md §2 TC row + §4; FSM.md §5; verification.md `assert_m11_tc_ras_strict_priority_18` (unchanged — already correct); arch_spec/SYS/d2d_traffic_class_and_cn_mapping.md (revision bumped). |
| **RC-05** | FATAL global priority | FATAL escalation (arq_drain_complete → FATAL branch via LINK_DOWN timeout) has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch). State explicitly in MAS §1.1 + §2 + §4.2; FSM §2 + §3; verification.md `assert_m11_arq_drain_complete_drives_link_down` (updated). | MAS.md §1.1 + §2 arq_drain_complete row + §4; FSM.md §2 + §3 + §7; verification.md `assert_m11_arq_drain_complete_drives_link_down`. |
| **RC-07** | "~16 µs" → "~16.4 µs" (16.384 µs exact) | 3 occurrences updated: MAS.md §4; FSM.md §2 (×2 LINK_DOWN arc descriptions); d2d_transport_profile.md §4. RC-04's precise 16.384 µs (8192 clk_hipi @ 500 MHz) is the authoritative figure; "~16.4 µs" is the rounded form. | (per occurrence — see MAS §4, FSM §2, d2d_transport_profile.md §4). |

## 5. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M11-F01 | SYS-023 | HIPI AXI-only profile (GB/T 46280.1-.5-2025) |
| REQ-M11-F02 | SYS-051 | WSTRB/WLAST/RLAST/ID preserved across width conv |
| REQ-M11-F03 | SYS-047 | bulk master ≤8 OS, ID 0x10..0x17, INCR ≤16 |
| REQ-M11-F04 | SYS-053 | ARQ replay re-sends Flits ONLY; RX dedup/completion cache (**528 entries DERIVED — RVB-02/03 FROZEN 2026-07-12 = 512 replay window + 16 ack-lag guard; supersedes the underived "≥512" minimum**; same-cycle priority query/hit-before-evict — RVB-02; keyed link_epoch+sequence) enforces exactly-once — C-12 FROZEN 2026-07-11; depth + priority updated Round C2 2026-07-12 |
| REQ-M11-F05 | SYS-012 | data-plane saturation must not block control (separate ctrl adapter; TC scheduler strict-priority TC_RAS — A.5 FROZEN) |
| REQ-M11-F06 | SYS-015 | link RETRAIN/FATAL drains/poisons outstanding; DRAIN bounded by watchdog (A.4); 4 explicit FATAL arcs (C-07) |
| REQ-M11-F07 | SYS-053 | replay profile FROZEN 2026-07-11 + G3 round A: 512 Flit entries, 250-cycle timeout, 3 retransmit attempts, seq=16-bit on-wire, 4 TC queues × 8 entries, strict-priority TC_RAS scheduler |
| REQ-M11-F08 | SYS-065 | 4 GHz PHY blackbox interior = OI-HIPI-001 (not logic-die RTL) |
| REQ-M11-F09 | SYS-053 | transport sequence[15:0] on-wire in payload[383:368]; user payload 46 B; CRC9 covers 389 non-CRC bits — C-11 FROZEN 2026-07-11 |
| REQ-M11-F10 | SYS-015/053 | 4 explicit FATAL arcs (Flit-not-READY, profile_mismatch, sideband_lost, lane_loss); FATAL cold-POR-recoverable only — C-07 FROZEN 2026-07-12 |
| REQ-M11-F11 | SYS-015/014 | **C3G H-01.A / C3H F-03/F-07 / C3I F-01** M11 first-fault producer leg: `m11_first_fault_valid_o` + `{m11_first_fault_code_o, m11_first_fault_reqid_o, m11_first_fault_addr_o, m11_first_fault_syndrome_o}` + `m11_first_fault_event_epoch_o[15:0]` (C3I F-01, stamped from the SYSTEM `current_epoch_hipi_i` at capture — NOT `link_epoch_q`) + `m11_first_fault_ack_i`, hold-until-ack toward the M05 first_fault aggregator via **LEG_HIPI**. **C3H F-07: the crossing is a DEDICATED 168-bit `u_ff_cdc_hipi` cbb_req_ack_sync (clk_hipi→clk_sys), NOT the M13 120/51 control mailbox** — so the escape is bounded even when M13 is busy/EPOCH_DRAIN/EPOCH_FATAL. M11 owns `0x11` HIP_CRC_RETRY_SUCCESS, `0x21` HIP_ARQ_REPLAY_EXHAUSTED, `0x60` HIP_LANE_TRAINING_FAIL, `0x61` HIP_RETRAIN_LIMIT (arch_spec/ID/error_code.yaml fault_code_numeric_map). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §6. Adds `assert_m11_first_fault_escape_independent_of_ctrl_mailbox`. |

## 6. First-fault producer leg (C3G H-01.A / C3H F-07 — escape independence)

M11 presents a first-fault EVENT (valid + payload bundle + `event_epoch` + `ack`)
to the M05 fault aggregator via the **LEG_HIPI** sub-aggregator (arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs):
LEG_HIPI is the clk_hipi leg — members M11, M13, M12(hipi side)). **C3H F-07
CORRECTION**: the M11 first-fault bundle crosses clk_hipi → clk_sys over a
**DEDICATED 168-bit `cbb_req_ack_sync`, named `u_ff_cdc_hipi` in M01 (Lane B), NOT
the M13 120/51 control mailbox**. This makes the first-fault escape path
structurally INDEPENDENT of the M13 control datapath: even when M13 is busy, in
EPOCH_DRAIN, or in EPOCH_FATAL and its 120/51 ctrl mailbox is blocked, the M11
first-fault event still reaches M05 with a bounded latency. The bare `first_fault_o`
bit is retained as the local event strobe, but the first-fault *record fields* M11
owns are sourced through this bundle, stamped in clk_hipi and carried across
`u_ff_cdc_hipi` as bundled-data hold-until-ack. The aggregator merges LEG_HIPI with
the other producer legs into the single 152-bit `first_fault_evt_payload_i[151:0]`
consumed by M05 (fault_code encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

The four owned codes SPLIT the old lumped "link/CRC/ARQ/dedup violation" into the
arch_spec/ID/error_code.yaml fault_code_numeric_map codes (these are exactly the codes review flagged as
promised-but-unsourceable):

| Field | M11 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M11-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x11` HIP_CRC_RETRY_SUCCESS (per-Flit CRC9 error recovered by ARQ replay — §2/§3 link reliability), `0x21` HIP_ARQ_REPLAY_EXHAUSTED (`arq_max_negotiations=3` exhausted → DRAIN → LINK_DOWN → FATAL — §2 A.4), `0x60` HIP_LANE_TRAINING_FAIL (lane training never reaches `&phy_lanes_trained_i` — §1 RC-06), `0x61` HIP_RETRAIN_LIMIT (`LINK_DOWN_RECOVERY_TIMEOUT`=8192 clk_hipi retrain-limit expiry → FATAL — §2 RC-04). | never 0 on a real M11 fault |
| `requester_id[7:0]` | CRC/ARQ fault tied to an in-flight bulk transaction → the offending hipi_bulk AXI ID (`0x10`–`0x17`). A non-transaction link-management fault (`0x60`/`0x61`, or a `0x11`/`0x21` with no bound bulk txn) → `0xFB` hipi_link (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid). | — |
| `address[63:0]` | The offending bulk transaction PA for a CRC/ARQ fault bound to a bulk AXI beat. | `0` for pure link-management (`0x60`/`0x61`) |
| `syndrome[31:0]` | Link-event context: `{link_epoch_o[15:0], link_state_o[2:0], retry_count, sequence-context, ...}`. `link_epoch_o` feeds the syndrome so the aggregator can correlate the event to the offending link epoch. **C3I F-01: `link_epoch` is a link diagnostic carried in syndrome ONLY — it is NOT the event_epoch (which is stamped from the system `current_epoch_hipi_i`) and does NOT enter the M01 stale-event compare.** | `0` if none |
| `launch_sequence[31:0]` | M11 does not own launch sequence; the aggregator fills it (0 for a HIPI-link fault). | M11 contributes 0 |
| `reset_cause[7:0]` | M11 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M11 contributes 0 |

**Hold-until-ack toward the aggregator**: M11 holds `m11_first_fault_valid_o` high
AND holds the payload bundle + `m11_first_fault_event_epoch_o` stable from assert
until `m11_first_fault_ack_i` (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in
clk_sys). At most one un-ACKed first-fault event; a second distinct link/ARQ fault
is held off until the current one is consumed. **C3H F-03 / C3I F-01**: the full 168-bit
envelope `{event_epoch=current_epoch_hipi_i, launch_sequence=0, fault_code, requester_id,
address, syndrome, reset_cause=0}` is frozen ATOMICALLY on the fault-detection cycle
(single write-enable), NOT back-filled at aggregation time. **C3I F-01: the `event_epoch`
field is stamped from the SYSTEM `current_epoch_hipi_i` (M02 system epoch on the clk_hipi
side), NOT `link_epoch_q`** — so it aligns with the M01 aggregator's clk_sys current_epoch
compare; `link_epoch_q` appears only in `syndrome`. The bundle crosses
clk_hipi → clk_sys via the **dedicated `u_ff_cdc_hipi` req/ack path** as a
bundled-data mailbox (payload stable-while-valid) — NO free-running multi-bit 2FF of
the raw fields, and structurally independent of the M13 control mailbox (F-07).

**6.1 HIPI-link non-transaction requester_id (C3G H-01.A) — arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid allocation.**
The arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid reserved-log block allocates reqid `0xFB hipi_link` to M11
non-transaction link-management faults (`0x60` HIP_LANE_TRAINING_FAIL, `0x61`
HIP_RETRAIN_LIMIT, and the non-transaction subcase of `0x11`/`0x21`). A
transaction-tied CRC/ARQ fault carries the real bulk AXI ID `0x10`–`0x17`
unambiguously; a pure link-management fault has no bound AXI ID and therefore
carries `0xFB`. (§4: `0xFB hipi_link(M11 non-txn lane-training/retrain 0x60/0x61)`;
`0xFC`–`0xFF` remain reserved.)

**Bindable assertions (C3G H-01.A / C3H F-03/F-05/F-07)**:
- `assert_m11_first_fault_payload_hold_until_ack` — while `m11_first_fault_valid_o`
  is high, the four payload fields + `m11_first_fault_event_epoch_o` are held stable
  until `m11_first_fault_ack_i` (see verification.md).
- `assert_m11_first_fault_event_epoch_stamped_at_capture` (F-03 / **C3I F-01**) — on the
  fault-detection cycle `m11_first_fault_event_epoch_o == current_epoch_hipi_i` sampled that
  cycle (SYSTEM epoch basis, NOT `link_epoch_q`), not updated while valid is high (atomic, no back-fill).
- `assert_m11_first_fault_escape_independent_of_ctrl_mailbox` (F-07) — the M11
  first-fault event reaches M05 over `u_ff_cdc_hipi` with bounded latency even when
  the M13 120/51 control mailbox is busy / in EPOCH_DRAIN / in EPOCH_FATAL; the
  first-fault valid/ack handshake shares no backpressure with the M13 ctrl datapath.

## 6.2 HIPI shared-CBB first-fault serialization bound (C3K G6)

**Problem.** After C3I F-02 removed M13 from LEG_HIPI, the dedicated 168-bit
`u_ff_cdc_hipi` (`cbb_req_ack_sync #(DataWidth=168, SyncStages=2)`, clk_hipi→clk_sys)
is shared by exactly TWO first-fault producers: **M11** (this module) and
**M12 hipi-side** (`m12_first_fault_*_hipi_o`). Because the CBB is single-outstanding
(one four-phase hold-until-ack transfer at a time — see `cbb_req_ack_sync`
`ready_src_o = !req_level_q && !ack_level_sync`), M11's first-fault can, worst case,
queue behind an in-flight M12-hipi first-fault. The prior text only said "bounded";
this section grounds the bound in the real CBB contract and commits a NAMED constant.

**Authority.** `cbb/rtl/cdc/cbb_req_ack_sync.sv` (four-phase req/ack, `SyncStages=2`
each direction, payload held in source domain for the full handshake);
`mas/interfaces/first_fault_event.yaml` (`u_ff_cdc_hipi` DataWidth=168 SyncStages=2;
`aggregator.output_to_m05_mailbox.ack_bound_cycles: 4` = `FIRST_FAULT_ACK_MAX_CYCLES`);
`arch_spec/SYS/clock_domain_frequency_plan.yaml` (clk_hipi = **500 MHz, 2.0 ns period**;
clk_sys = 500 MHz, 2.0 ns; frozen baseline profile, all functional roots 1:1 but
**asynchronous** — so a full 2-FF settle per crossing is required, not a known phase).

**Per-transfer worst-case (one four-phase handshake, counted in clk_hipi cycles,
the slower/equal source clock; conservative rounding of each async 2-FF crossing to
`SyncStages+1 = 3` destination edges + 1 sample edge back in source):**

| Phase | Mechanism (`cbb_req_ack_sync`) | Worst-case clk_hipi cycles |
|---|---|---|
| P0 source-hold + `req_level_q` set | source registers req+data (`ready_src_o && req_src_i`) | 1 |
| P1 req 2-FF cross → clk_sys | `u_req_to_dst` (SyncStages=2) + metastability settle | 3 |
| P2 dst accept + M01-side ack + M05 mailbox ack | `req_dst_o && ack_dst_i`, incl. `FIRST_FAULT_ACK_MAX_CYCLES=4` at the M05 post-arbitration mailbox | 4 |
| P3 ack 2-FF return → clk_src | `u_ack_to_src` (SyncStages=2) + settle | 3 |
| P4 source deasserts `req_level_q`, CBB returns to `ready` | `req_level_q && ack_level_sync` → 0; one recovery edge | 1 |

Per-transfer conservative bound **T_xfer = 1+3+4+3+1 = 12 clk_hipi cycles**. (The 4
in P2 folds the clk_sys FIRST_FAULT_ACK bound into clk_hipi cycles 1:1, valid because
clk_hipi:clk_sys = 1:1 in every profile; this is conservative for any ratio where
clk_sys is not slower than clk_hipi.)

**Named design-committed constant:**

```
HIPI_FIRST_FAULT_SERIALIZATION_MAX_CYCLES
  = N_members * T_xfer + T_sync_roundtrip
  = 2 * 12       + 4
  = 28  clk_hipi cycles          (>= comparison, saturating; see boundary note)
```

where `N_members = 2` (M11 + M12-hipi share `u_ff_cdc_hipi`), `T_xfer = 12` clk_hipi
cycles/transfer (table above), and `T_sync_roundtrip = 4` is an added conservative
allowance for the loser's `ready_src_o` re-arming and re-issue (one extra 2-FF-class
settle) after the winner's transfer completes. **Wall-time at clk_hipi = 500 MHz
(2.0 ns): 28 × 2.0 ns = 56 ns worst-case first-fault serialization latency** for
M11's event when it is queued behind one in-flight M12-hipi first-fault.

**Boundary semantics.** The bound is enforced as `elapsed_cycles >= 28` ⇒ assertion
watchpoint (`>=`, NOT `==`), saturating (a counter that reaches 28 without delivery is
a bounded-latency VIOLATION, never a silent wrap). Equality at exactly 28 is INSIDE
the committed bound (delivery at cycle 28 passes).

**This is a design-committed conservative upper bound, NOT a closed-form CBB theorem.**
`cbb_req_ack_sync` is a four-phase handshake whose exact latency depends on both clock
ratios and metastability resolution; it provides single-outstanding + hold-until-ack
ordering but not a provable per-transfer cycle count. This design therefore COMMITS to
the bound above under the stated assumptions: (i) clk_hipi:clk_sys ratio bounded and
≤ 1:1 slower on the sys side (frozen 1:1 baseline profile), (ii) no metastability retry
beyond `SyncStages=2`, (iii) exactly 2 members on `u_ff_cdc_hipi` (M11 + M12-hipi; M13
is on LEG_CTRL and does NOT share this CBB — C3I F-02), (iv) FIRST_FAULT mailbox ack
within `FIRST_FAULT_ACK_MAX_CYCLES=4`. If a future profile changes the clk_hipi:clk_sys
ratio, `T_xfer` and the constant MUST be re-derived.

**Transaction model (M11-behind-M12 ordering).** At most one un-ACKed first-fault is
outstanding per producer (each holds its own bundle stable-while-valid). If M12-hipi
wins arbitration for `u_ff_cdc_hipi` first, M11 holds `m11_first_fault_valid_o` +
frozen payload asserted; the CBB reports `busy_src_o` to M11 until M12-hipi's transfer
completes (its P0–P4), then M11's transfer proceeds. No starvation: single-outstanding
FIFO-of-depth-1 semantics + hold-until-ack guarantee M11 is served in the very next
transfer slot (2 members ⇒ at most 1 ahead). M13 busy/EPOCH_DRAIN/EPOCH_FATAL cannot
extend this bound because M13's first-fault leg is LEG_CTRL (clk_sys same-domain, no
CDC) and its 120/51 ctrl DATA mailbox is a structurally separate CBB (F-07).
