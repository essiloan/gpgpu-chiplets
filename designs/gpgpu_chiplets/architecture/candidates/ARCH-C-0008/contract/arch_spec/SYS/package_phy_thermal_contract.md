---
title: "Package / PHY / Thermal Contract (model-only boundary; no signoff)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/05-clock-reset-power-and-physical-closure.md §3D package co-design closure contract, §Thermal and power planning"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-040"
owning_sys_ids: [SYS-040]
owner_role: package_architect
verification_method:
  - "schema validation of package_stack_budget.yaml"
  - "RTL/SVG/package-net naming consistency"
  - "explicit no-signoff check for absent evidence"
  - "TSV continuity/loopback model tests"
implementation_status: authoritative (model-level boundary planning)
evidence_status: model-only (no package technology, no signoff)
---

# Package / PHY / Thermal Contract

## 1. Claim boundary (SYS-040)

Even no-tapeout requires a machine-readable package contract. Die stack, package/substrate, bump/TSV planning, inter-die timing, power/thermal analysis, and physical verification MUST share the same naming, coordinate, and evidence-status source. NO package/TSV/SI/PI/thermal signoff claim without selected technology + analyses.

## 2. Vertical stack order (bottom to top)

1. ASAP7 logic die
2. base/interface die (no user capacity)
3. DRAM data die 0 (256 MiB)
4. DRAM data die 1 (256 MiB)
5. DRAM data die 2 (256 MiB)
6. DRAM data die 3 (256 MiB)

Total concept silicon dies = 6. Memory stack dies excluding logic = 5. Data dies = 4.

## 3. Required package fields (SYS-040)

stack order + orientation, coordinate origin, die outline, bump/TSV classes, keepouts, inter-die timing, SI/PI, thermal boundary conditions, mechanical assumptions. All tracked in `package_stack_budget.yaml` with explicit TBD-blocking OI-PKG-001..010.

## 4. Thermal planning

- GPGPU hot spots + 3D DRAM adjacency → floorplan adjacency review.
- Memory bandwidth target includes thermal throttle model.
- Power delivery includes package-level PDN, decap, simultaneous switching noise, D2D IO activity.
- Emergency shutdown + fast throttle = architecture-level sideband.
- Thermal sensors / observation points: GPGPU hot spots, local fabric/controller, 3D DRAM adjacency, HIPI lane macro area.
- Power/thermal report MUST tag CLKPLAN_F0_500, four 500 MHz roots, 250 MHz sideband, 4 GHz PHY blackbox, voltage, activity, clock-tree model, blackbox boundary. NO linear extrapolation to 1/2 GHz.

## 5. Die/package/RTL naming source

Die, package, RTL ports share one coordinate/net naming source. NO hand-maintained divergence across SVG, top-level port, bump map, package database.

## 6. Open items (OI-PKG-001..010)

orientation, die outline, coordinate origin, physical bump/TSV map, keepout regions, inter-die timing budget, SI budget, PI budget, thermal boundary, mechanical reliability. All TBD-blocking at product_physical_profile_gate; none may be auto-filled by RTL/MAS/PRD generation.

## 7. Prohibited

- 3D package/TSV/SI/PI/thermal signoff claim without selected technology.
- Inferring "model-level boundary planning" as "package signed off".
- Real TSV PHY electrical/timing claim.
