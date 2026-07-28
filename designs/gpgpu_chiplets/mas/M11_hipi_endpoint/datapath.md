---
title: "M11 hipi_endpoint — Datapath (G3 closure: C-07/C-11/C-12 + A.2/A.4/A.5 + RVB/RVC Round C2 2026-07-12 + RC Round C3B 2026-07-12)"
module_id: M11
status: complete
revision: "mas-v6-g3-round-c3b-2026-07-12"
---

# M11 hipi_endpoint — Datapath

## 1. Pipeline / latency
- Width conversion 1024→128 (or 128→1024): 8 cycles per 1024-bit beat (sequential 128-bit units).
- Packet/CN + Flit + CRC9: ~2-3 cycles. **C-11**: the TX Flit engine writes sequence[15:0] into payload[383:368] before CRC9 is computed; CRC9 (poly numeric mask 0x119 = x^9+x^8+x^4+x^3+1, full generator 0x319) covers header[4:0] + sequence[15:0] + user_payload[367:0] = 389 non-CRC bits. **generator: arch_spec/SYS/hipi_crc9_reference_generator.md (authoritative)**.
- **CRC9 datapath — RVB-05 FROZEN 2026-07-12 (project-defined HIPI profile; no external standard specifies these params); RC-08 FROZEN 2026-07-12 (RX = DIRECT recompute, clean-check claim WITHDRAWN); H-01 FROZEN 2026-07-12 Round C3C (poly-notation corrected + golden vectors regenerated)**: width=9, poly numeric mask=0x119 (= x^9+x^8+x^4+x^3+1, taps at 8,4,3,0, full generator 0x319; numeric mask authoritative over any prose gloss), init=0x000, RefIn=False, RefOut=False, XorOut=0x000, input MSB-first over the 389-bit field = header[4:0] ++ sequence[15:0] ++ user_payload[367:0]. The 9-bit CRC value lives in tail[8:0] (the 11b tail = CRC9[8:0] + 2 reserved/check bits). The register-update equation, the polynomial-long-division statement, and the V1..V5 golden vectors are all defined in **arch_spec/SYS/hipi_crc9_reference_generator.md (authoritative)**. **RC-08 RX check rule (FROZEN 2026-07-12)**: the RX CRC9 checker recomputes CRC9 over the frozen 389-bit field and DIRECT-compares to received `tail[8:0]`. The prior "no residue trick (clean-check = 0x000)" claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits. No residue-after-append property is claimed or required. **The TX CRC9 engine and the RX CRC9 checker MUST use identical frozen params AND cite the SAME generator doc + SAME vectors.** Any param mismatch (poly / init / RefIn / RefOut / XorOut / bit-order) ⇒ 100% CRC fail at RX ⇒ infinite ARQ replay ⇒ FATAL — this is the RVB-05 rationale for pinning the full 6-parameter profile, not just the polynomial. Golden vectors V1..V5 (defined in arch_spec/SYS/hipi_crc9_reference_generator.md; also listed in FSM.md §7 / hipi_external_paif_flit.yaml `crc9_profile:`) are the FIELD-CRC values the RX compares against (NOT residue-after-append values); they are produced by two independent implementations (bitwise LFSR + polynomial long division) that agree, are machine-recomputable, and are the regression reference.
- ARQ: store-on-TX (indexed by sequence[15:0] in the 512-entry replay buffer), free-on-ACK (RX-driven); replay latency = replay depth scan + retry (bounded by A.4).
- **C-12 RX path**: RX Flit engine extracts sequence[15:0] + RX link_epoch[15:0] → composite key → dedup/completion cache lookup. Hit-on-in-flight → suppress. Hit-on-completed → return cached completion, suppress. Miss → execute side effect via M12/M13, store completion.
- **A.5 TC scheduler**: 4 TC queues feed a 2-stage arbiter (stage 1 = strict-priority TC_RAS; stage 2 = round-robin over TC_CTRL/TC_WR/TC_RD).

## 2. Critical path
- 1024-bit AXI bulk master ↔ width converter ↔ Packet/CN ↔ Flit/CRC9 (with sequence insert at TX / extract at RX) ↔ PAIF ↔ PHY.
- RX-side dedup cache sits between the Flit RX engine and the M12/M13 downstream bridges; it is on the RX critical path and is sized **528 entries** (RVB-02/03 FROZEN 2026-07-12; derived: 512 replay window + 16 ack-lag guard; RC-01 per-component decomposition: 8+4+2+2; RC-02 storage: 1R1W dual-port; supersedes the underived "≥512" minimum) to cover one full replay window plus the ACK-pipeline lag.
- 4 GHz PHY boundary is a blackbox; logic-die side is clk_hipi 500 MHz.

## 3. Queue/buffer ownership (FROZEN 2026-07-11 + G3 round A 2026-07-12)
- **Replay buffer (A.2 FROZEN)**: 512 full-Flit (400-bit) entries; indexed by sequence[15:0]; TX inserts on emit; RX-driven ACK evicts; wraparound safe (512 << 32768 half-space); TX MUST backpressure PAIF/TC scheduler when in-flight == 512. Derivation: 46 GB/s × 500 ns ÷ 46 B/Flit = 500 → pow2 512.
- **RX dedup/completion cache (C-12 FROZEN; RVB-02/03 depth update Round C2 2026-07-12; RC-01 ack_lag decomposition + RC-02 storage primitive FROZEN 2026-07-12)**: **528 entries (DERIVED)**, keyed `link_epoch[15:0] + sequence[15:0]` (32-bit composite key). Depth derivation: worst-case live occupancy = replay_window (512, max in-flight TX seqs the other side could re-send) + ack_lag_guard (16, **RC-01 per-component decomposition**: width_converter=8 clk_hipi + ack_process_pipeline=4 clk_hipi + eviction_writeback=2 clk_hipi + safety_margin=2 clk_hipi = 16). 512 + 16 = 528. This supersedes the prior underived "≥512" minimum. Eviction only after (a) ACK sent for seq AND (b) TX replay window advanced past seq; never time-based. **Same-cycle priority (RVB-02 FROZEN 2026-07-12): query/hit-before-evict** — on any cycle a lookup is resolved before any eviction eligible this cycle, so a duplicate whose entry is eligible-for-eviction this cycle still HITs. **Storage primitive (RC-02 FROZEN 2026-07-12)**: 1R1W dual-port (register-file or dual-port SRAM) with read-before-write same-cycle semantics realizes the same-cycle priority. Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is later substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used; a duplicate in the 1-cycle window is held by the ARQ hold-until-ack contract.
- PAIF elastic buffer: project Packet/Flit credit is DISABLED (no flow-control credit); PAIF ready=backpressure only.
- 4 independent TC queues (TC_CTRL / TC_RAS / TC_WR / TC_RD), 8 entries each (32 total). A.5 FROZEN scheduler = strict-priority TC_RAS + round-robin (TC_CTRL/TC_WR/TC_RD).
- width_conv fill/emit buffer (1024-bit ↔ 8×128-bit).

## 4. PPA storage accounting (FROZEN 2026-07-11 + G3 round A 2026-07-12)
- Replay buffer (A.2): 512 entries × 400 bit Flit = 205 Kbit ≈ 25.6 KiB (carries full Flit + retry_count[1:0] + arq_deadline per entry; the overhead bits are small and booked at the same order-of-magnitude).
- **RX dedup cache (C-12; RVB-02/03 depth update Round C2 2026-07-12; RC-01/RC-02 update 2026-07-12)**: 528 entries × ~64 bit (32-bit composite key `link_epoch[15:0]+sequence[15:0]` + cached-completion payload width: transaction status + completion data ref) ≈ **33.8 Kbit ≈ 4.2 KiB**. Was previously "≥512 × ~64b ≈ 32 Kbit ≈ 4 KiB minimum" (underived lower bound). The 528 figure is DERIVED: replay_window (512) + ack_lag_guard (16, RC-01 per-component: 8+4+2+2) = 528 (see §3). The +16 entries (+1.0 Kbit ≈ +0.13 KiB) are the cost of the bounded ACK-pipeline lag. **RC-02 storage primitive**: 1R1W dual-port (register-file default, or dual-port SRAM drop-in) — no PPA delta vs the Round C2 figure (same depth, same width). Final width depends on completion encoding (M12/M13-owned status word); not booked as hard PPA budget — re-anchor post-synth under OI-PPA-001.
- TC queues: 32 entries × control-word width (small).
- width_conv buffer: 1024-bit × 2 (FILL/EMIT) ≈ 2 Kbit.
- PAIF elastic buffer: 768-bit × small depth (project-defined).
- Notes: NOT booked as hard PPA budget; re-anchor post-synth under OI-PPA-001.

### PPA bookkeeping change reported (C-11) — main agent owns the PPA file
- **Effective user payload** per Flit is now **46 B (368 bit)**, not 48 B. The 48 B Flit payload field carries 2 B transport seq + 46 B user payload.
- **Effective sustained user payload bandwidth at the PAIF**: `48 GB/s × 46/48 = 46 GB/s` (was previously treated as 48 GB/s). The PAIF ideal over the full 48 B Flit payload field remains 48 GB/s; the effective user figure is 46 GB/s.
- **KPI delta to record in mas.json/ppa_budget**: `paif_effective_user_payload_gbyte_per_s = 46` (new KPI), `flit_user_payload_bytes = 46`, `flit_transport_sequence_bits = 16` (located at payload[383:368]).
- No frequency/area-budget change introduced by C-11/C-12 themselves; the dedup cache (C-12) adds the only new storage of order ~4 KiB minimum (already noted above for re-anchor post-synth).

## 5. CDC FIFO params
- None directly inside M11 (CDC to clk_mem is M12; CDC to clk_sys is M13).
- CDC-07 elastic buffer is inside the PHY/package blackbox (not logic-die RTL).

## 6. Data/control/test summary
- Bulk data TX: PAIF ↔ Flit (TX inserts sequence into payload[383:368]) ↔ Packet ↔ width_conv ↔ AXI4 bulk master → M12.
- Bulk data RX: PAIF ↔ Flit (RX extracts sequence + link_epoch) → dedup/completion cache (C-12) → M12/M13 side-effect execution (exactly-once).
- Control: sideband ↔ ctrl_adapter → AXI-Lite master (64-bit AWADDR/ARADDR, 32-bit WDATA; H-02 Round C3D — HIPI carries full 64-bit system PA upstream, so the ctrl master forwards genuine 64-bit addresses toward M13→M06 with no truncation) → M13.
- Test: M11 logic-die RTL scanned in clk_hipi partition; PHY blackbox interior NOT scanned.
