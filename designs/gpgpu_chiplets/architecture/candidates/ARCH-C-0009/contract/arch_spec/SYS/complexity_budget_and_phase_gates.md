---
title: "Complexity Budget & Phase Gates (A/B/C optimization rule; banned-feature list)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/08-optimization-and-change-control.md §Optimization and complexity-reduction backlog, §明确删除/推迟的复杂功能"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-035, SYS-020"
owning_sys_ids: [SYS-020, SYS-035]
owner_role: system_architect
verification_method:
  - "banned-feature scan in MAS/RTL/capability CSR"
  - "core checksum / parameter-override scan"
  - "max outstanding / queue / CSR budget check"
  - "promotion evidence review for deferred features"
  - "phase gate review"
implementation_status: authoritative
evidence_status: architecture-target
---

# Complexity Budget & Phase Gates

## 1. Optimization grade rule (idea/08)

| Grade | Condition | Handling |
|---|---|---|
| A: adopt now | No GPGPU core change; DRAM change preserves stack contract; reduces FSM/verification space; raises RTL integration determinism | Written into this artifact; PRD/arch_spec/MAS gate |
| B: conditional | Requires perf trace / timing report / assertion fail / capacity test evidence | Keep hook/counter only; no full HW until evidence |
| C: defer/delete | Multi-compute/coherency/full IOMMU/real PHY/complex firmware/protocol alternative/core param change | Banned in baseline; re-opening requires new project + approval |

Adoption criteria (all must hold):
- No `rtl/gpgpu/**` core change (DRAM blackbox may change within MEM1G_4H contract).
- No non-HIPI D2D; no PCIe/CXL/UCIe host attach.
- No second compute/NPU/cache/SRAM chiplet.
- Testable via small directed test / assertion / static review.
- Direct benefit to P0/P1 / 500 MHz baseline / ancillary clock / HIPI-only / no-tapeout closure.

## 2. Banned-feature list (SYS-020; must NOT enter MAS/RTL/capability CSR)

- Second GPGPU / Compute Chiplet N / NPU / peer compute path / independent SRAM-cache/memory-IO chiplet
- UCIe / BoW / AIB / CHI-C2C / CXL / PCIe as D2D or host attach
- Coherent shared memory / snoop / directory / shared page table / full IOMMU / PASID / SVM / coherent atomics
- Runtime DVFS / live clock switching / software frequency register / clock-plan strap / ordinary-logic clock mux / 1/2 GHz baseline build
- Real 3D TSV PHY / JEDEC HBM PHY / Wide I/O compliance claim
- Training / fine-tuning / backward / optimizer / dynamic batching / PagedAttention / multi-request serving / preemptive scheduling
- On-die host CPU / on-die OS/runtime
- Full public-key secure boot crypto / product RMA lifecycle
- Full UVM environment
- DRAM backdoor task as product ABI
- Edits to GPGPU core hierarchy / ports / parameters / microarchitecture
- DRAM blackbox change violating 4-data-die + base/interface + 1 GiB + 64 bank + model-only
- Destructive JTAG/DFT outside TEST / authorized DEV
- Placeholder port as JTAG/IEEE 1838/ATPG coverage/KGD compliance claim

## 3. Complexity budget per block

| Block | Max FSMs (indicative) | Max queues | Outstanding cap | CSR order |
|---|---|---|---|---|
| gpgpu_subsystem_wrapper | 3 (cmd/csr, source scoreboard, watchdog/drain) | 1 (source scoreboard) | 16 | ~32 |
| axi_mem_fabric_2m1s | 2 (AR arb, AW arb+owner) | 2 | total 24 | minimal |
| axil_ctrl_fabric_1m2s | 1 (decode) | 0 | 1 | minimal |
| dram_stack_controller | 4 (sched, refresh, ecc, repair) | 32 contexts (24R/8W) | 32 | ~64 |
| hipi_endpoint | 7 (link state) + class sched | 4 TC queues | 8 bulk | ~64 |
| system_csr (M05) | 1 | 0 | n/a | ~128 |
| clock_reset_manager | 1 (release sequencer) | 0 | n/a | minimal |

Final counts adjusted by MAS evidence; any increase requires trace/timing/coverage justification.

## 4. Phase gates (idea/07)

| Gate | Required outcome | Failure |
|---|---|---|
| G0_ENTRY | idea set + JSON + SVG + profile + counts consistent | topology/model/quantization/region/ID/state/KPI/PPA/HIPI/DRAM/clock/reset/DFT/open-item inconsistency |
| G1_PRD | scope/non-goals/KPI/claim boundary frozen | restoring banned scope |
| G2_ARCH | 63 SYS/ID/REG artifacts; interface/owner/CDC/DFT/package/PPA contracts | wildcard interface / bare TBD / address-ID overlap / clock owner missing / standard-profile confusion |
| G3_MAS | concrete modules/interfaces/FSM/datapath/verif/DFT seed; zero HIGH+ spec-review | module/port/clock/CDC/width/stack drift vs arch_spec |
| G4_READY_FOR_RTL | PRD/arch_spec/MAS schema-valid + consistent + traceable handoff | GPGPU core drift / DRAM contract drift / orphan SYS / claim越证据 |

## 5. Evidence-driven promotion (SYS-035)

Deferred features (B-grade) may be promoted only when trace/benchmark/timing/area/power/verification evidence shows the minimal architecture cannot meet the target. Promotion = new architecture decision record + new profile ID if scope changes.
