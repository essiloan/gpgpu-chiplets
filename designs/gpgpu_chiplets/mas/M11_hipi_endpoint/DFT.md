---
title: "M11 hipi_endpoint — DFT (G3 closure: C-07/C-11/C-12 + RC Round C3B 2026-07-12)"
module_id: M11
status: complete
revision: "mas-v6-g3-round-c3b-2026-07-12"
---

# M11 hipi_endpoint — DFT

## 1. Controllability / observability
- `link_state_o` + `link_epoch_o[15:0]` + `replay_buffer_status_o[15:0]` + `dedup_cache_status_o[7:0]` + `first_fault_o` readable via M05 (via M13 CDC).
- PAIF/Flit/CRC error counters + retry_count + dedup-cache first-fault in M05 CSR.
- C-07 first-fault source latched: which of the 4 FATAL arcs fired (Flit-not-READY / profile_mismatch / sideband_lost / lane_loss).

## 2. Scan partition + OCC
- M11 logic-die RTL in clk_hipi partition; OCC at clk_hipi root.
- 4 GHz PHY blackbox interior NOT scanned (CDC-07 inside PHY/package blackbox).

## 3. MBIST
- Replay buffer (if implemented as SRAM) covered by M17 MBIST.
- **RX dedup/completion cache (C-12; RVB-02/03 G3 Round C2 2026-07-12 depth freeze; RC-01/RC-02 G3 Round C3B 2026-07-12)**: storage primitive FROZEN as **1R1W dual-port (register-file default, or dual-port SRAM drop-in) with read-before-write same-cycle semantics** (RC-02 FROZEN 2026-07-12). Single-port-SRAM-with-same-cycle-claim is PROHIBITED. If single-port SRAM is later substituted, an explicit 2-cycle pipeline (query cycle 1, evict cycle 2) is used; a duplicate arriving in the 1-cycle window is held by the ARQ hold-until-ack contract. Depth = **528 entries** (DERIVED: 512 replay window + 16 ack-lag guard; **RC-01 ack_lag decomposed**: width_conv 8 + ack_process 4 + evict_writeback 2 + safety 2 = 16; supersedes the underived "≥512"). If implemented as dual-port SRAM, covered by M17 MBIST; BIST-selectable per way. The 32-bit composite key (link_epoch[15:0] + sequence[15:0]) and cached completion payload both observable via M05 CSR indirect read.

## 4. JTAG access
- Indirect via M13/M05 status CSRs.

## 5. Blackbox-boundary
- 4 GHz PHY/package blackbox = OI-HIPI-001 (CDC-07); interior NOT synthesized, NOT scanned.
- M11 logic-die RTL is synthesizable + scanned.

## 6. Denominator rule
- M11 logic-die RTL counted (including the replay buffer + dedup cache + TC scheduler).
- PHY/package blackbox interior EXCLUDED (frozen blackbox per SYS-065).
