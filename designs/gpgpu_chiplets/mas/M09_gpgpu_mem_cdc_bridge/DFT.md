---
title: "M09 gpgpu_mem_cdc_bridge — DFT"
module_id: M09
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M09 gpgpu_mem_cdc_bridge — DFT

## 1. Controllability / observability
- FIFO depth/empty observable via M05 CSR (snapshot).
- reset_epoch: MODULE-INTERNAL (scan-observable only; NO M05 CSR — the former `reset_epoch_o` port was tombstoned C3M, no M05 sink).
- epoch_check first-fault latch observable via M05 CSR (requester_tag + aperture_id + channel + stamped epoch + expected epoch); readable + clearable.
- **RVC-01**: the drain-progress counter is a MODULE-INTERNAL signal (`epoch_drain_count_q[15:0]`; saturates at 1088 on EPOCH_FATAL entry) — scan-observable only, NOT an M05 CSR (the former `epoch_drain_count_o` port was tombstoned C3M). Only `epoch_handoff_fatal_o` (drain-timeout/epoch-mismatch FATAL, latched until cold POR) reaches M05, via the first-fault leg (CDC-05).

## 2. Scan partition + OCC
- Write side of each FIFO scanned in clk_gpgpu partition; read side in clk_mem partition.
- OCC at both clk_gpgpu and clk_mem roots for at-speed capture.
- Cross-domain scan ordering enforced (RDC clean per JasperGold).

## 3. MBIST
- FIFO storage can use cbb_sram_1p backing for large widths (MemImpl=sram optional); MBIST via M17.

## 4. JTAG access
- Indirect via M05 CSR snapshot.

## 5. Blackbox-boundary: none (M09 is synthesizable).

## 6. Denominator rule
- All M09 FFs + FIFO storage + epoch_check first-fault latch counted in coverage denominator.
