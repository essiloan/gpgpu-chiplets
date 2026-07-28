---
title: "M04 security_policy_agent — DFT"
module_id: M04
status: complete
revision: "mas-v3-g3-critical-round-a"
---

# M04 security_policy_agent — DFT

## 1. Controllability / observability: CSR-readable via M05; lifecycle + `clear_authorized_o` visible.
## 2. Scan: clk_sys partition; OCC-isolated.
## 3. MBIST: none.
## 4. JTAG: indirect via M16→M06→M07→M05.
## 5. Blackbox: none.
## 6. Denominator: all M04 FFs counted.
