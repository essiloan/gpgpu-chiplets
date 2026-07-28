---
title: "M13 hipi_ctrl_cdc_bridge — DFT"
module_id: M13
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc"
---

# M13 hipi_ctrl_cdc_bridge — DFT

## 1. Controllability / observability: busy status + AW/W-join FSM state + epoch_handoff FSM state + `epoch_handoff_fatal_o` via M05 CSR. (L-B: the legacy 2-bit `reset_epoch_o` is removed; the 16-bit epoch handoff state + `epoch_handoff_fatal_o` are the observability points.)
## 2. Scan: both cbb_req_ack_sync FFs scanned in their respective partitions — request mailbox src FFs in clk_hipi, response mailbox src FFs in clk_sys (and each dst side in the opposite domain); AW/W latches + issue FSM in clk_hipi.
## 3. MBIST: none.
## 4. JTAG: indirect.
## 5. Blackbox: none.
## 6. Denominator: all M13 FFs counted (both mailboxes + AW/W-join FSM + epoch FSMs).
