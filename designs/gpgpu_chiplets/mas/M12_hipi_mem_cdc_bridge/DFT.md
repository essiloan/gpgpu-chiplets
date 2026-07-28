---
title: "M12 hipi_mem_cdc_bridge — DFT (Option A FROZEN; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M12 hipi_mem_cdc_bridge — DFT

## 1. Controllability / observability
- FIFO depth/empty observable via M05 CSR snapshot.
- reset_epoch: MODULE-INTERNAL (scan-observable only; NO M05 CSR — the former `reset_epoch_o` port was tombstoned C3M, no M05 sink).
- epoch_check first-fault latch observable via M05 CSR (requester_tag + aperture_id + channel + stamped epoch + expected epoch); readable + clearable.
- **RVC-02**: the drain-progress counter is a MODULE-INTERNAL signal (`epoch_drain_count_q[15:0]`; saturates at 1088 on EPOCH_FATAL entry, dominated by the M10 scoreboard single-slot lifetime + serial B/R egress, NOT the depth-128 W/R FIFOs) — scan-observable only, NOT an M05 CSR (the former `epoch_drain_count_o` port was tombstoned C3M). Only `epoch_handoff_fatal_o` (drain-timeout/epoch-mismatch FATAL, latched until cold POR) reaches M05, via the first-fault leg (CDC-05).

## 2. Scan partition + OCC
- Write side (clk_hipi) and read side (clk_mem) of each FIFO scanned in respective partitions.
- OCC at both clk_hipi and clk_mem roots.
- Cross-domain scan ordering enforced (RDC clean per JasperGold).

## 3. MBIST
- Large W/R FIFOs (Option A: 128 entries × 1178/1060-bit at the 25-bit-sideband widths) may use cbb_sram_1p backing (MemImpl=sram); MBIST via M17.

## 4. JTAG access
- Indirect via M05 CSR snapshot.

## 5. Blackbox-boundary: none (M12 is fully synthesizable; Option A has no credit-shaper block).

## 6. Denominator rule
- All M12 FFs + FIFO storage + epoch_check first-fault latch counted.
