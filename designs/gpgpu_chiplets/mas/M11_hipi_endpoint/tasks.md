---
title: "M11 hipi_endpoint — tasks.md (G3 closure: C-07/C-11/C-12 + A.2/A.4/A.5 + RVB/RVC Round C2 2026-07-12 + RC Round C3B 2026-07-12)"
module_id: M11
status: complete
revision: "mas-v6-g3-round-c3b-2026-07-12"
---

# M11 hipi_endpoint — tasks.md

## 1. Ports (see MAS.md §1)
- New in this round: `link_epoch_o[15:0]`, `dedup_cache_status_o[7:0]` (both to M05 via M13 CDC).
- **Round C2 2026-07-12 (RVB/RVC)**: NO new chip top-level ports. `arq_drain_complete` and `link_down_recovery_count_q` are M11-INTERNAL signals (module-internal wires between the arq_engine and the link FSM); they are explicitly NOT observable at any chip top-level port (see MAS.md §1.1). RVC-04 FROZEN: `arq_drain_complete` is internal-only.

## 2. Params (FROZEN 2026-07-11 + G3 round A 2026-07-12)
- HIPI_BULK_MAX_AXI_BEATS = 16 (frozen, SYS-230)
- HIPI_BULK_OS = 8 (SYS-047)
- REPLAY_DEPTH = **512 full-Flit (400-bit) entries** (A.2 FROZEN; indexed by sequence[15:0]; TX inserts on emit, RX-driven ACK evicts; wraparound safe)
- REPLAY_BUFFER_OVERFLOW_POLICY = TX MUST backpressure PAIF/TC scheduler when in-flight == 512 (A.2)
- ARQ_TIMEOUT_CYCLES = 250 (500 ns @ clk_hipi 500 MHz)
- ARQ_MAX_NEGOTIATIONS = 3 (A.4: **3 RETRANSMIT ATTEMPTS per Flit** after the first TX; on exhaustion → DRAIN → LINK_DOWN → FATAL)
- ARQ_DRAIN_WATCHDOG_CYCLES = 500 (= ARQ_TIMEOUT_CYCLES × 2; DRAIN not a sink)
- PROJECT_SEQUENCE_WIDTH = 16 (C-11: on-wire in payload[383:368])
- FLIT_USER_PAYLOAD_BITS = 368 (= 46 byte; payload[367:0]) (C-11)
- CRC9_POLY = 0x119 (numeric register XOR mask = **x^9+x^8+x^4+x^3+1**, taps at 8,4,3,0, full generator 0x319; the numeric mask 0x119 is authoritative over any prose gloss); CRC9_COVERS = "header[4:0] + sequence[15:0] + user_payload[367:0] = 389 non-CRC bits" (C-11). **generator: arch_spec/SYS/hipi_crc9_reference_generator.md (authoritative)**.
- **CRC9_PROFILE (project-defined HIPI; RVB-05 FROZEN 2026-07-12; RC-08 FROZEN 2026-07-12 RX = DIRECT recompute; H-01 FROZEN 2026-07-12 Round C3C poly-notation + golden vectors regenerated)**: width=9, poly numeric mask=0x119 (= x^9+x^8+x^4+x^3+1, full generator 0x319; numeric mask authoritative), init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over 389 bits, 9-bit CRC value in tail[8:0]. **RC-08**: RX check = recompute over the 389-bit field and DIRECT-compare to `tail[8:0]`; the prior clean-check 0x000 / residue-after-append claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits. No residue-after-append property is claimed or required. No external standard specifies these params. TX and RX CRC9 engines MUST use identical frozen params (mismatch ⇒ 100% fail ⇒ FATAL) and MUST cite the SAME generator (arch_spec/SYS/hipi_crc9_reference_generator.md) with the SAME vectors. Golden vectors (field-CRC values RX compares against, NOT residue-after-append values; produced by two independent implementations — bitwise LFSR + polynomial long division — that agree): V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F. (Old ~~0x03B/0x1D3/0x107/0x167~~ WITHDRAWN Round C3C — not reproducible from the frozen generator; see the generator doc §6.)
- RX_DEDUP_CACHE_DEPTH = **528 (DERIVED; RVB-02/03 FROZEN 2026-07-12; RC-01 FROZEN 2026-07-12 ack_lag decomposed; supersedes the underived RX_DEDUP_CACHE_DEPTH_MIN=512 from C-12)**. Derivation: replay_window (512) + ack_lag_guard (16) = 528. **RC-01 per-component ack_lag_guard decomposition**: width_converter (8 clk_hipi, FIXED 8-cycle pipeline 8×128→1024) + ack_process_pipeline (4 clk_hipi) + eviction_writeback (2 clk_hipi) + safety_margin (2 clk_hipi) = 16. Sum ≤ 16 ⇒ depth stays 528.
- RX_DEDUP_CACHE_SAME_CYCLE_PRIORITY = **query_hit_before_evict (RVB-02 FROZEN 2026-07-12)**
- RX_DEDUP_CACHE_STORAGE_PRIMITIVE = **1R1W dual-port (register-file or dual-port SRAM) read-before-write (RC-02 FROZEN 2026-07-12)**. Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used; a duplicate in the 1-cycle window is held by the ARQ hold-until-ack contract.
- RX_DEDUP_CACHE_KEY = "link_epoch[15:0] + sequence[15:0]" (32-bit composite) (C-12)
- RX_DEDUP_EVICTION = "only after (ACK sent for seq) AND (TX replay window advanced past seq); never time-based" (C-12)
- LINK_EPOCH_WIDTH = 16 (C-09 share; re-stamped on RESET→READY + every surviving RETRAIN)
- **LINK_EPOCH_INVARIANT (RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 M11-owned)**: monotonic; never 0x0000 as live (0x0000 = invalid); starts 0x0001 after cold-POR (M11 link-local epoch first live value); FATAL→RESET +1; wrap-to-0 (epoch-space) = link-lifetime-exhausted FATAL requiring cold-POR (defined, not silent). **RC-03**: `link_epoch_q` is OWNED BY M11 (link FSM is the writer); NOT sourced from M02. M02's `current_epoch` (system reset epoch, cold-POR first boot 0x0002) and M11's `link_epoch_q` are DIFFERENT registers with different reset/increment rules.
- **SEQUENCE_WRAP_INVARIANT (RVB-04 FROZEN 2026-07-12)**: seq 0x0000 reserved; first live seq after (re)train or wrap = 0x0001; at 0xFFFF → DRAIN (500-cyc watchdog) → wait for (replay buffer empty AND dedup cache empty for current link_epoch) → bump link_epoch +1 → reset seq to 0x0000. UNIQUE wrap flow.
- **ARQ_DRAIN_COMPLETE (RVC-04 FROZEN 2026-07-12; RC-05 FROZEN 2026-07-12 global FATAL priority)**: M11-INTERNAL one-cycle pulse from arq_engine on DRAIN-exit; consumed by link FSM; NOT a chip top-level port. READY→LINK_DOWN on this pulse has priority over crc_error_threshold/ack_timeout→RETRAIN. **RC-05**: FATAL escalation (arq_drain_complete → FATAL branch via LINK_DOWN timeout) has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch).
- **RETRAIN_SUCCESS_SOURCE (RC-06 FROZEN 2026-07-12)**: `retrain_success` = `&phy_lanes_trained_i[L-1:0]` (all-asserted) AND `phy_retrain_done_i` pulse; clk_hipi; level (held HIGH while trained); no synchronizer (already in clk_hipi); source = PHY/package blackbox OI-HIPI-001. Timeout = LINK_DOWN_RECOVERY_TIMEOUT (8192 clk_hipi) — if not asserted within timeout → FATAL. Ports `phy_lanes_trained_i[L-1:0]`, `phy_retrain_done_i` added to M11 MAS §1.
- **LINK_DOWN_RECOVERY_TIMEOUT = 8192 clk_hipi cycles = 16.384 µs @ 500 MHz** (**RC-04 FROZEN 2026-07-12**: counter moved to clk_hipi, was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, FSM's own domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears; RVC-03/06 FROZEN 2026-07-12 baseline preserved; derived = 2× worst-case SIDEBAND_ALIVE→PROFILE_CHECK→TRAINING→READY bringup). LINK_DOWN recovery: sideband re-alive + retrain success within timeout → TRAINING; timeout → FATAL (cold-POR only). The entire recovery arc is in clk_hipi. clk_sb→clk_hipi sideband signals (sideband_alive, retrain triggers — single-bit level/toggle) cross via an EXPLICIT 2FF synchronizer (CDC matrix ref: CDC-11); no multi-bit crossing.
- **TC_SCHEDULER_ORDER (A.5 FROZEN 2026-07-11; RC-16 FROZEN 2026-07-12)**: TC_RAS = strict-highest; TC_CTRL = round-robin BELOW TC_RAS (competes equally with TC_WR/TC_RD; NOT strict-highest itself); TC_WR/TC_RD = round-robin. Supersedes the prior d2d_traffic_class_and_cn_mapping.md text that said "TC_CTRL highest priority" (that text was WRONG and is corrected).
- TC_QUEUE_DEPTH = 8 (× 4 queues: TC_CTRL / TC_RAS / TC_WR / TC_RD)
- FATAL_ARCS = 4 (C-07: Flit-not-READY / profile_mismatch / sideband_lost / lane_loss; cold-POR-recoverable only)
- PROJECT_PACKET_FLIT_CREDIT = disabled

## 3. CBB instances: none (HIPI endpoint body is project-owned)
## 4. FSM (see FSM.md — 6 FSMs: link, link_power, arq, rx_dedup cache controller, tc_scheduler, width_conv)
## 5. RTL structure
```systemverilog
hipi_endpoint u_m11 (
  .clk_i(clk_hipi), .rst_ni(rst_hipi_n), .clk_sb_i,
  .hipi_2p5d_bundle_*, .hipi_tx_fwd_clk_*, .hipi_rx_fwd_clk_*,
  .phy_lanes_trained_i[L-1:0], .phy_retrain_done_i,   // RC-06: PHY blackbox OI-HIPI-001 source; retrain_success = &trained && done_pulse; clk_hipi; level
  .m_bulk_axi_*_o/_i /* to M12 */,
  .m_ctrl_axil_*_o/_i /* to M13 */,
  .link_state_o, .link_epoch_o[15:0], .replay_buffer_status_o, .dedup_cache_status_o[7:0],
  .current_epoch_hipi_i(current_epoch_hipi_i[15:0]),  // C3I F-01: SYSTEM current_epoch on clk_hipi side (M02 bus, same source M12 hipi-side/M13)
  .first_fault_o,                                    // bare local event strobe (retained)
  // C3G H-01.A / C3H F-03/F-07: first-fault producer leg (LEG_HIPI, clk_hipi -> clk_sys
  // via the DEDICATED u_ff_cdc_hipi cbb_req_ack_sync, NOT the M13 120/51 ctrl mailbox)
  .m11_first_fault_valid_o,
  .m11_first_fault_code_o(m11_first_fault_code_o[7:0]),      // 0x11/0x21/0x60/0x61 (arch_spec/ID/error_code.yaml fault_code_numeric_map)
  .m11_first_fault_reqid_o(m11_first_fault_reqid_o[7:0]),    // bulk AXI ID 0x10-0x17 (txn) / 0xFB hipi_link (§4)
  .m11_first_fault_addr_o(m11_first_fault_addr_o[63:0]),
  .m11_first_fault_syndrome_o(m11_first_fault_syndrome_o[31:0]),  // {link_epoch_o[15:0], link_state_o[2:0], ...}
  .m11_first_fault_event_epoch_o(m11_first_fault_event_epoch_o[15:0]),  // C3I F-01: SYSTEM current_epoch_hipi_i stamped at capture (NOT link_epoch_q)
  .m11_first_fault_ack_i(m11_first_fault_ack_i)             // C3H F-05/F-07: hold-until-ack via u_ff_cdc_hipi
);
// internal: width_converter_1024_to_128 + packet_cn_engine + paif_logic +
//   flit_engine (TX: inserts sequence into payload[383:368], computes CRC9 over
//                 389 bits = header+seq+user_payload; poly numeric mask 0x119 = x^9+x^8+x^4+x^3+1;
//                 tail = framing(2)+CRC9(9); generator: arch_spec/SYS/hipi_crc9_reference_generator.md
//                 (authoritative), golden vectors V1..V5 therein)
//                (RX: RC-08 — DIRECT recompute CRC9 over 389-bit field (SAME generator + SAME
//                 vectors as TX: arch_spec/SYS/hipi_crc9_reference_generator.md) and compare to
//                 tail[8:0]; NO clean-check / residue-after-append path; extracts sequence + compares
//                 link_epoch; feeds dedup lookup)
//   arq_engine: replay_buffer[511:0] (512-entry FROZEN, indexed by seq[15:0]),
//               retry_count[1:0] (limit 3 RETRANSMIT ATTEMPTS — A.4),
//               ack_timeout counter (250 cycles), drain_watchdog (500 cycles),
//               seq_num[15:0], arq_deadline per entry,
//               arq_drain_complete (1-bit M11-INTERNAL pulse, 1 cycle on DRAIN-exit;
//                 RVC-04 FROZEN 2026-07-12; RC-05: FATAL escalation has global priority over
//                 RETRAIN/recovery in ALL DRAIN-exit cases; drives link FSM READY->LINK_DOWN;
//                 NOT a top-level port)
//   rx_dedup_engine: dedup_completion_cache[527:0] (528-entry DERIVED — RVB-02/03 FROZEN 2026-07-12;
//                 = 512 replay window + 16 ack_lag guard (RC-01 per-component:
//                 width_conv 8 + ack_process 4 + evict_writeback 2 + safety 2);
//                 supersedes the underived >=512 minimum),
//               keyed {link_epoch[15:0], sequence[15:0]} (32 bit); PRIME/ACTIVE/INVALIDATE_ALL;
//               same-cycle priority: query/hit-before-evict (RVB-02);
//               storage primitive: 1R1W dual-port read-before-write (RC-02; single-port-SRAM-
//               with-same-cycle-claim PROHIBITED; 2-cycle pipeline acceptable alternative)
//   link FSM internal: link_down_recovery_count_q[13:0] (RC-04: in clk_hipi, was clk_sb;
//                 G-C3L-1 CLOSED 2026-07-14: widened 13->14 bit [13:0], comparator ==->>=14'd8192;
//                 old 13-bit [12:0] ==8192 was a dead counter (8192=2^13 unrepresentable);
//                 starts 0 on LINK_DOWN entry, +1 per clk_hipi cycle, saturates/holds at
//                 LINK_DOWN_RECOVERY_TIMEOUT=8192 clk_hipi = 16.384us (no wrap, never 16383->0);
//                 clk_sb->clk_hipi sideband signals cross via 2FF synchronizer CDC-11),
//               link_epoch_q[15:0] (RVB-06: monotonic, never 0x0000 live, starts 0x0001 after cold-POR;
//                 RC-03: OWNED BY M11 link FSM, NOT sourced from M02 current_epoch)
//   tc_scheduler: 4 independent queues × 8 entries (NO Packet/Flit flow credit);
//               strict-priority TC_RAS + RR (TC_CTRL/TC_WR/TC_RD) — A.5; RC-16: order frozen
//               (TC_CTRL is round-robin BELOW TC_RAS, NOT strict-highest itself)
//   ctrl_adapter_to_axilite
```
## 6. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram, PHY/package blackbox interior.
## 7. Files to emit: `rtl/hipi/hipi_endpoint.sv` + sub-files per helper; update `rtl/file_list.f`.
## 8. Status: G3 CRITICAL round A 2026-07-12 — C-07, C-11, C-12 RESOLVED; A.2, A.4, A.5, A.6 RESOLVED; C.2/C.3/C.4 mechanism-proof assertions in place. OI-HIPI-002 remains FROZEN/CLOSED. **G3 Round C2 2026-07-12 — RVB-02/03/04/05/06, RVC-03/04/06 RESOLVED (semantic edits only; NO RTL, NO mas.json/PPA).** **G3 Round C3B 2026-07-12 — RC-01/02/03/04/05/06/07/08/16 RESOLVED (semantic edits only; NO RTL, NO mas.json/PPA).** **G3 Round C3G H-01.A 2026-07-12 — first-fault producer leg added (LEG_HIPI); the old lumped "link/CRC/ARQ/dedup" first_fault is SPLIT into arch_spec/ID/error_code.yaml fault_code_numeric_map codes 0x11/0x21/0x60/0x61 sourced through a `{valid,code,reqid,addr,syndrome}` hold-until-ack bundle (semantic edits only; NO RTL, NO mas.json/PPA). Non-transaction HIPI link faults (0x60/0x61, non-txn 0x11/0x21) carry reqid `0xFB` hipi_link per arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid; transaction-tied CRC/ARQ faults keep bulk AXI ID 0x10–0x17.** Directed tests below.

## 9. Directed tests (G3 Round C2 2026-07-12 + G3 Round C3B 2026-07-12)

| Test | Finding | What it proves |
|---|---|---|
| `m11_dedup_query_beats_evict` | RVB-02 | same-cycle priority query/hit-before-evict: a duplicate whose entry is eligible-for-eviction this cycle still HITs before the eviction applies |
| `m11_seq_wrap_drains_then_bumps_epoch` | RVB-04 | the UNIQUE wrap flow: at seq 0xFFFF → DRAIN → wait for replay-buffer-empty AND dedup-cache-empty-for-link_epoch → bump link_epoch +1 → reset seq; seq 0x0000 never transmitted as live data |
| `m11_link_down_recovers_to_training` | RVC-03/06; **RC-04** | LINK_DOWN is NOT FATAL-only: sideband re-alive + retrain success within `LINK_DOWN_RECOVERY_TIMEOUT`=**8192 clk_hipi** (was 4096 clk_sb; counter moved to clk_hipi per RC-04) → TRAINING (bump epoch, re-prime dedup); clk_sb sideband signals cross via the 2FF synchronizer (CDC-11) |
| `m11_link_down_timeout_to_fatal` | RVC-03/06; **RC-04** | LINK_DOWN timeout (`link_down_recovery_count_q` in clk_hipi `>= 14'd8192` clk_hipi, no recovery) → FATAL (cold-POR only). **G-C3L-1 CLOSED 2026-07-14**: counter widened 13→14 bit `[13:0]`, comparator `==`→`>=`; old 13-bit `==8192` was a dead counter. |
| `m11_arq_drain_complete_drives_link_down` | RVC-04; **RC-05** | arq_engine raises M11-INTERNAL `arq_drain_complete` for 1 cycle on DRAIN-exit; link FSM READY→LINK_DOWN within 1 cycle with PRIORITY over crc_error_threshold/ack_timeout→RETRAIN; **RC-05**: FATAL escalation has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases; NOT observable at any chip top-level port |
| `m11_crc9_golden_vectors` | RVB-05; **RC-08** | CRC9 regression over V1..V5 against a shift-register reference (poly=0x119/init=0x000/RefIn=False/RefOut=False/XorOut=0x000/MSB-first over 389 bits): V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F (old 0x03B/0x1D3/0x107/0x167 WITHDRAWN Round C3C — not reproducible from the frozen generator arch_spec/SYS/hipi_crc9_reference_generator.md); **RC-08**: RX = DIRECT recompute over 389-bit field and compare to `tail[8:0]` (NO clean-check / residue-after-append path in RTL; the prior clean-check=0x000 claim was FALSE and is withdrawn); RX accepts a Flit whose recomputed CRC9 equals `tail[8:0]`, rejects any single-bit-flip variant |
| `m11_link_epoch_never_zero_live` | RVB-06; **RC-03** | link_epoch monotonic, never 0x0000 live, starts 0x0001 after cold-POR, FATAL→RESET +1, epoch-space wrap-to-0 ⇒ FATAL (defined, not silent); RX rejects any Flit with link_epoch==0x0000; **RC-03**: `link_epoch_q` is OWNED BY M11 (link FSM writer), NOT sourced from M02 `current_epoch` |
| `m11_crc9_tx_rx_param_match` | RVB-05 | TX and RX CRC9 param registers identical at every cycle (mismatch ⇒ 100% fail ⇒ FATAL) |
| `m11_crc9_rx_direct_recompute_no_clean_check` | **RC-08** | confirms NO RTL path computes `crc9(field||crc)` for RX comparison (withdrawn clean-check formulation absent); RX check is EXACTLY `recompute(field) == tail[8:0]`; accept on match, NACK on mismatch |
| `m11_link_down_counter_in_clk_hipi` | **RC-04** | `link_down_recovery_count_q` is clocked by clk_hipi (not clk_sb); timeout = 8192 clk_hipi = 16.384 µs; clk_sb→clk_hipi sideband signals cross via 2FF synchronizer (CDC-11); no multi-bit crossing without handshake |
| `m11_link_epoch_q_m11_owned_not_m02_sourced` | **RC-03** | NO combinational/registered path from M02 `current_epoch` to M11 `link_epoch_q`; M11 link FSM is sole writer; `link_epoch_q`=0x0001 vs M02 `current_epoch`=0x0002 after the same cold-POR (observably distinct) |
| `m11_dedup_storage_1r1w_dual_port` | **RC-02** | dedup-cache storage is 1R1W dual-port (read-before-write); query HITs before same-cycle eviction write; NO single-port-SRAM-with-same-cycle-claim path exists |
| `m11_ack_lag_guard_decomposition` | **RC-01** | worst-case per-component occupancy (width_conv 8 + ack_process 4 + evict_writeback 2 + safety 2) driven simultaneously; dedup cache at depth=528 does not overflow; each component bound individually respected |
| `m11_retrain_success_phy_source` | **RC-06** | `retrain_success` = `&phy_lanes_trained_i` AND `phy_retrain_done_i`; clk_hipi; level; no synchronizer; timeout 8192 clk_hipi from RETRAIN/LINK_DOWN entry without retrain_success ⇒ FATAL |
| `m11_tc_order_ras_strict_then_ctrl_wr_rd_rr` | **RC-16** | TC_RAS strict-preempt wins within 1 cycle over saturated TC_CTRL/TC_WR/TC_RD (TC_CTRL is NOT strict-highest; it is round-robin BELOW TC_RAS); under no TC_RAS, TC_CTRL/TC_WR/TC_RD get equal RR service |
| `m11_fatal_global_priority_over_retrain` | **RC-05** | from each DRAIN-exit case, simultaneous RETRAIN/recovery trigger at the same cycle as a FATAL-eligible condition → FATAL path wins (next state FATAL/LINK_DOWN, not RETRAIN) |
