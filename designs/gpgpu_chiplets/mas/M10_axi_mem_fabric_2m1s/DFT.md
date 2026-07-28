---
title: "M10 axi_mem_fabric_2m1s — DFT"
module_id: M10
status: complete
revision: "mas-v4-g3-round-a-2026-07-12-epoch-scoreboard-synthetic-terminal"
---

# M10 axi_mem_fabric_2m1s — DFT

## 1. Controllability / observability: fabric_timeout + write_owner status + scoreboard epoch tags + fabric_fatal_o cause bitmap in M05 CSR.
## 2. Scan: clk_mem partition; arbiter + scoreboard (incl. epoch fields) + mux FFs scanned.
## 3. MBIST: none (fabric has no internal SRAM; only register-based scoreboard).
## 4. JTAG: indirect.
## 5. Blackbox: none.
## 6. Denominator: all M10 FFs counted (scoreboard 24 × 28 bits incl. epoch + state + terminal_latched; G3 Round C3B RA-01 2026-07-12 — real field sum 1+6+16+3+1+1=28; the earlier "25 bits" count is WITHDRAWN, see MAS.md `withdrawn_round_c3b_scoreboard_width_provenance`).
