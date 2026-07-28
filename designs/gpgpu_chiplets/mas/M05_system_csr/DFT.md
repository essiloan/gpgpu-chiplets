---
title: "M05 system_csr — DFT"
module_id: M05
status: complete
revision: "mas-v3-g3-completion-round"
---

# M05 system_csr — DFT

## 1. Controllability / observability: CSR surface IS the DFT observability path; fully read/writable via AXI-Lite.
## 2. Scan: clk_sys partition; CSR flip-flops scanned.
## 3. MBIST: none.
## 4. JTAG: indirect M16→M06→M07→M05.
## 5. Blackbox: none.
## 6. Denominator: all M05 FFs counted.
