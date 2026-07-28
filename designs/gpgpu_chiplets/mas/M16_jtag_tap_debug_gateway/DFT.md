---
title: "M16 jtag_tap_debug_gateway — DFT"
module_id: M16
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-handoff-illegal-ir-trst"
---

# M16 jtag_tap_debug_gateway — DFT

## 1. Controllability / observability: M16 IS the JTAG DFT path; AXI-Lite gateway provides CSR observability when authorized. C-06 illegal_ir_o + epoch_handoff_fatal_o + gateway FSM state observable via M05 CSR.
## 2. Scan: TAP controller in TCK domain; AXI-Lite gateway in clk_sys partition. Separate scan chains.
## 3. MBIST: none.
## 4. JTAG access: M16 IS the JTAG entry point.
## 5. Blackbox: none.
## 6. Denominator: all M16 FFs counted (TAP + gateway sides + entry.epoch_q + drain_abort_count_q).
