---
title: "M18 multidie_stack_test_wrapper — DFT"
module_id: M18
status: complete
revision: "mas-v3-g3-completion-round"
---

# M18 multidie_stack_test_wrapper — DFT

## 1. Controllability / observability: M18 IS the die-stack DFT control plane.
## 2. Scan: M18 itself in partition 6 (test logic, with M17).
## 3. MBIST: coordinates TSV-BIST with M14/M15 (separate from M17 MBIST).
## 4. JTAG: parallel path (M16); M18 is dedicated die-stack test (project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow).
## 5. Blackbox: none (wrapper itself is synthesizable; the 5 DRAM dies are model-only blackboxes).
## 6. Denominator rule: M18 wrapper FFs counted; DRAM die interiors (model-only) EXCLUDED.

## 7. Evidence-boundary qualifiers (G3 Round B 2026-07-12)

All DFT numeric/standard targets in the M18 scope are **architecture targets, NOT measured**:

- **Stuck-at ≥99% / transition ≥90%** (SYS-058): architecture target, NOT measured — closes post-synth + ATPG under a named coverage run, OI-PPA/DFT.
- **16:1 nominal scan compression** (SYS-058): architecture target, NOT measured — actual scan compression is ATPG/Modus-output-dependent, closes at production test.
- **MBIST/TSV-BIST BIRA → BISR** (SYS-059): BIRA computes a repair signature; BISR application assumes a fuse/NVM repair-delivery mechanism that is NOT yet instantiated on this predictive ASAP7 stack — repair signature generation is modeled, silicon repair delivery is a downstream OI.
- **IEEE 1838-like die-stack wrapper** (SYS-060): project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive PDK flow.

Current claim scope: architecture-only. Insertion / pattern / coverage / DWR / SCM / FPP / ICL / PDL evidence deferred to OI-DFT-001..004 at the dft_insertion_gate.
