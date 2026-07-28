---
title: "Physical Flow Contract (ASAP7 / no-tapeout / Cadence toolchain)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §2.1, §7"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Architecture and evidence cadence"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-025, SYS-045, SYS-063"
owning_sys_ids: [SYS-025, SYS-045, SYS-063]
owner_role: physical_design_owner
verification_method:
  - "flow/SDC/MMMC review"
  - "selected-plan timing/report"
  - "rejected-option status check"
  - "file-list/blackbox audit"
  - "Genus/Innovus hierarchy report"
  - "claim reconciliation"
implementation_status: authoritative
evidence_status: target-not-demonstrated (no P&R closure yet)
---

# Physical Flow Contract

## 1. PDK / flow (SYS-025)

- PDK: ASAP7 7nm open PDK. Standard cell lib: `asap7sc7p5t_28`.
- Flow: Cadence — Genus (synthesis), Xcelium (sim), Innovus (P&R + integrated timing + QRC + rail-analysis + verify_drc + verifyConnectivity), Conformal LEC, JasperGold (formal/CDC/RDC).
- NO tapeout. Deliverables extend through synthesis/P&R/DRC-LVS/GDSII/timing-area-power reports.

## 2. Selected clock plan (SYS-025, SYS-072)

`CLKPLAN_F0_500 = {500/500/500/500 MHz}` in sys/GPGPU/memory/HIPI order. Sole authoritative functional plan. `CLKPLAN_F1_1000` and `CLKPLAN_F2_2000` remain evaluated-not-selected; they do NOT enter baseline SDC/MMMC/capability/regression matrix.

Ancillary: ref_clk 25 MHz; sideband 250 MHz SDR; HIPI PHY 4 GHz DDR (8 Gbit/s/IO); JTAG TCK 25 nom / 50 max MHz; scan shift 50 MHz max.

## 3. Synthesis boundary (SYS-063)

Included in ASAP7 synthesis/P&R:
- `gpgpu_subsystem_wrapper` + adapters + source/ID scoreboard (NOT modifying frozen `rtl/gpgpu/**` core internals)
- `axi_mem_fabric_2m1s`, `axil_ctrl_fabric_1m2s`, `ctrl_ingress_mux`
- `hipi_endpoint` digital logic
- `dram_stack_controller` + digital ECC/RAS/DFT shells
- CSR/management/security/RAS/DFT shells
- `clock_reset_manager` digital logic
- CDC bridges

Excluded (blackbox, zero area NOT allowed):
- Frozen GPGPU core internals (treated as embedded hard IP; wrapped)
- DRAM storage arrays + base/data-die physical behavior
- TSV/package models
- HIPI electrical PHY (behavioral)

Reports MUST NOT count excluded capacity as zero area or closed timing (SYS-063).

## 4. PPA envelope (SYS-045)

- Hard: 80 mm² / 20 W.
- Implementation target: ≤72 mm² / ≤18 W (≥10% margin).
- Closure claim requires synthesis/P&R/power reports under named corner + activity. OI-PPA-001..003 = corner/voltage/activity TBD-blocking.

## 5. MMMC mode matrix

See `multiclock_mmmc_scenarios.yaml`. Modes: functional setup/hold, reset recovery, clock-gated, sideband 250 MHz, PHY blackbox 4 GHz DDR boundary, scan shift 50 MHz, OCC at-speed capture.

## 6. CDC/RDC waiver discipline

Every CDC/RDC waiver carries: structural evidence + functional assumption + owner + fixed clock profile + corner. "Simulation passed" alone does NOT close a CDC waiver.

## 7. Toolchain mapping (Cadence harness)

| Purpose | Tool |
|---|---|
| RTL synthesis (PLE, multi-V_T) | Genus |
| Functional sim + coverage | Xcelium (xrun) |
| P&R (floorplan/place/CTS/route/extract/streamOut) | Innovus |
| STA/MMMC | Innovus integrated timing (Tempus upgrade path) |
| IR/power/current-density | Innovus rail-analysis (Voltus upgrade path) |
| QRC parasitic | Quantus QRC via Innovus `extractRC` |
| LEC | Conformal |
| Formal CDC/RDC, SVA, lint | JasperGold |
| License-free coverage fallback | Verilator 5.050 + verilator_coverage |

## 8. Evidence status

target-not-demonstrated. No Genus/Innovus run yet. All closure claims gated on named corner + activity + reproducible reports.
