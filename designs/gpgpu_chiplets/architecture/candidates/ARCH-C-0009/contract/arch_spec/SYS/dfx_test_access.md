---
title: "DFx Test Access Architecture (JTAG + dedicated scan + MBIST + multidie wrapper)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §DFT, debug and post-silicon readiness"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-014, SYS-043, SYS-057..SYS-060"
owning_sys_ids: [SYS-014, SYS-043, SYS-057, SYS-058, SYS-059, SYS-060]
owner_role: dft_owner
verification_method:
  - "DFT architecture review"
  - "collateral/report presence check"
  - "test-mode simulation"
  - "lifecycle authorization matrix enforcement"
implementation_status: authoritative (architecture)
evidence_status: architecture-target (insertion/pattern/coverage evidence deferred)
---

# DFx Test Access Architecture

JTAG ≠ DFT. The two share lifecycle/test-mode policy and instrument inventory but have distinct responsibilities. JTAG = low-bandwidth standardized control/debug. Dedicated scan = large-scale ATPG. 3D stack test = die wrapper/SCM/FPP. Memory BIST = local.

> **Evidence-boundary qualifier (2026-07-12 G3 Round B)**: every "IEEE 1149.1-style" / "IEEE 1838-like" occurrence in this file denotes a **project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow**. The 99% stuck-at / 90% transition coverage targets (§3) and the 16:1 nominal scan compression are **architecture targets, NOT measured** — they close post-synth + ATPG under a named coverage run (OI-PPA/DFT) and actual scan compression is ATPG/Modus-output-dependent, closing at production test. BIRA computes a repair signature; BISR application assumes a fuse/NVM repair-delivery mechanism that is NOT yet instantiated on this predictive ASAP7 stack — repair signature generation is modeled, silicon repair delivery is a downstream OI.

## 1. Entry/network matrix

| Entry/network | Interface | Role | NOT |
|---|---|---|---|
| Package JTAG (IEEE 1149.1-style) | TCK/TMS/TDI/TDO + TRST_n | TAP controller, instruction register, data-reg mux, boundary-scan register, lifecycle-gated debug gateway | NOT equivalent to full DFT/IEEE 1149.1 compliance without BSDL/pattern |
| Dedicated DFT port | test_mode, scan_clk, scan_enable, scan_in[7:0], scan_out[7:0], occ_capture, mbist_start, test_reset_n | compressed scan, ATPG load/unload, at-speed capture | NOT forcing all production data through JTAG |
| Embedded instrument network | JTAG data register access → scan ctrl / MBIST / stack BIST / HIPI PRBS / TSV test / fault snapshot | segment enable + access permission table | NOT mapping instruments as user CSR; NOT hidden backdoor |
| 3D stack test network | per-die IEEE 1838-like DWR + bypass + SCM + 16-bit project FPP; partial/full stack | pre/partial/full stack test | NOT compliance claim without full collateral |

## 2. JTAG instruction set (SYS-057)

Minimum set: BYPASS, IDCODE, SAMPLE_PRELOAD, EXTEST, HIGHZ, DBG_ACCESS, DFT_CTRL, MBIST_ACCESS, STACK_TEST_ACCESS, HIPI_TEST_ACCESS.

| Instruction | Lifecycle | Safe-read |
|---|---|---|
| BYPASS, IDCODE | all | always |
| SAMPLE_PRELOAD, EXTEST, HIGHZ | TEST only | no |
| DBG_ACCESS | DEV explicit auth-result; LOCKED safe-status allowlist only | partial |
| DFT_CTRL, MBIST_ACCESS, STACK_TEST_ACCESS, HIPI_TEST_ACCESS | TEST only; reset-default-disabled; audit event on arming | no |

TAP reset / system reset / DFT test reset have separate scope. TAP reset MUST NOT release GPGPU or clear first-fault.

## 3. Coverage targets (SYS-058, project target not standard guarantee)

| Metric | Target |
|---|---|
| Stuck-at (included digital logic) | ≥99% (architecture target, NOT measured — closes post-synth + ATPG under a named coverage run, OI-PPA/DFT) |
| Transition | ≥90% (architecture target, NOT measured — closes at-speed ATPG under a named coverage run, OI-PPA/DFT) |

Report MUST list untestable / blackbox / X-source / clock-reset exclusion in denominator. Frozen GPGPU core as embedded core: if no internal scan protocol/collateral, only wrapper boundary testable; core internals explicitly excluded.

## 4. Bring-up access matrix

See `system_activity_interface_matrix.yaml` early_visibility_registers.

## 5. DFT hierarchy vs compliance claim boundary

| Level | Object | Claim |
|---|---|---|
| Embedded core | frozen GPGPU, HIPI buffers, controller SRAM/FIFO | architecture target; coverage excludes unavailable core collateral |
| Logic die | 6 scan partitions, compression (16:1 nominal = architecture target, NOT measured — actual scan compression is ATPG/Modus-output-dependent, closes at production test), OCC, MBIST, test clock/reset mux | architecture target until insertion/pattern evidence |
| 3D stack/inter-die | logic/base/4-data-die wrappers, SCM/FPP, TSV data/clock/status/repair | IEEE 1838-like architecture; no compliance claim without full collateral (project-defined structure, not IEEE compliance) |
| Package/board | IEEE 1149.1-style TAP, boundary-scan cells, dedicated scan port | no IEEE 1149.1 compliance claim until implementation/BSDL/pattern evidence (project-defined structure, not IEEE compliance) |

## 6. Detailed plans

- Scan/ATPG/MBIST: `dft_scan_atpg_mbist_plan.yaml`
- Multidie/TSV: `multidie_test_access_and_tsv_bist.md`
- Test ports: `test_access_port_inventory.yaml`
- JTAG/debug: `jtag_tap_and_debug_access.md`
