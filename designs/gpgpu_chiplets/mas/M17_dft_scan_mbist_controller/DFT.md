---
title: "M17 dft_scan_mbist_controller — DFT"
module_id: M17
status: complete
revision: "mas-v3-g3-completion-round"
---

# M17 dft_scan_mbist_controller — DFT

## 1. Controllability / observability: M17 IS the DFT control plane; mbist_done_o + mbist_status_o observable via M05.
## 2. Scan: M17 itself is in partition 6 (test logic); its own FFs scanned.
## 3. MBIST: M17 owns the MBIST engine targeting M14 open-row cache + M09/M12 SRAM-backed FIFOs.
## 4. JTAG: parallel path (M16); M17 is the dedicated DFT port, separate from JTAG (project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow).
## 5. Blackbox: none.
## 6. Denominator rule: M17 FFs counted; frozen cores (M08 GPU interior, M15 storage) EXCLUDED.

## 7. Evidence-boundary qualifiers (G3 Round B 2026-07-12)

All DFT numeric targets in the M17 scope are **architecture targets, NOT measured**:

- **Stuck-at ≥99% / transition ≥90%** (SYS-058): architecture target, NOT measured — closes post-synth + ATPG under a named coverage run, OI-PPA/DFT.
- **16:1 nominal scan compression** (SYS-058): architecture target, NOT measured — actual scan compression is ATPG/Modus-output-dependent, closes at production test.
- **MBIST BIRA → BISR** (SYS-059): BIRA computes a repair signature; BISR application assumes a fuse/NVM repair-delivery mechanism that is NOT yet instantiated on this predictive ASAP7 stack — repair signature generation is modeled, silicon repair delivery is a downstream OI.
- **IEEE 1149.1-style / IEEE 1838-like** (SYS-057/SYS-060): project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive PDK flow.

Current claim scope: architecture-only. Insertion / pattern / coverage / BSDL / ICL / PDL evidence deferred to OI-DFT-001..004 at the dft_insertion_gate.
