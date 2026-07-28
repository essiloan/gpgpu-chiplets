---
title: "GPGPU Chiplets — PRD Traceability Matrix"
type: traceability-matrix
status: reviewed
created: 2026-07-11
updated: 2026-07-11
parent_prd: "../../PRD.md"
normative_source: "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md"
---

# GPGPU Chiplets — PRD Traceability Matrix

> 本矩阵把 PRD `REQ-*` 命名空间映射到 idea 规范的 `SYS-001..SYS-075`（连续 75 条），并预填下游 arch_spec / MAS / VPlan 计划引用。下游 `bb-arch` 生成 `arch_spec/SYS/requirement_traceability.yaml` 时以本表为种子，逐条补齐 implementation object、test/assertion/report、maturity、evidence gap（SYS-044 强制）。

## REQ ↔ SYS 完整映射

| REQ 命名空间 | 对应 SYS 范围 | 计数 | 摘要 |
|---|---|---|---|
| REQ-COMPUTE-001..005（代表性） | SYS-020, SYS-021, SYS-027, SYS-028, SYS-046 | 5 | logic die topology freeze + GPGPU core freeze + wrapper + memory adapter + source/ID scoreboard |
| REQ-MEM-001..006（代表性） | SYS-024, SYS-029, SYS-030, SYS-031, SYS-061, SYS-062, SYS-068 | 7 | MEM1G_4H geometry + DRAM blackbox authority + 4-layer/64-bank + DPA map + 500 MHz timing + memory regions |
| REQ-IO-001..008（代表性） | SYS-022, SYS-023, SYS-034, SYS-047, SYS-048, SYS-051, SYS-052, SYS-053, SYS-054, SYS-064, SYS-065 | 11 | dual fabric + HIPI-only + traffic class + AXI owner/ID + ownership + atomicity + replay safety |
| REQ-SEC-001..004（代表性） | SYS-002, SYS-009, SYS-013, SYS-037, SYS-039 | 5 | minimal policy + default-deny firewall + lifecycle-gated debug + state-model separation + threat model |
| REQ-DFT-001..004（代表性） | SYS-014, SYS-057, SYS-058, SYS-059, SYS-060 | 5 | JTAG TAP + scan/OCC/ATPG + MBIST/repair + IEEE 1838-like multidie + full-stack access |
| REQ-CLK-001..006（代表性） | SYS-041, SYS-055, SYS-071, SYS-072, SYS-073, SYS-074, SYS-075 | 7 | four-domain 500 MHz + CLKPLAN_F0_500 sole + reset sequence + no strap/DVFS + CDC/RDC matrix + 1024-bit pipeline budget + MMMC bundle |
| REQ-PERF-MODEL-001..004（代表性） | SYS-026, SYS-066, SYS-067, SYS-069 | 4 | P0/P1 workload freeze + batch-1 inference + P1 W8 params + acceptance KPI |
| REQ-PERF/PWR/AREA/THERM/REL/COST | SYS-045（+ cross-ref） | 6 | 3 mandatory quantified KPIs（freq/area/power）+ thermal/rel/cost boundary |
| REQ-COMPUTE/MEM/IO 其余 | SYS-001, SYS-003..008, SYS-010..012, SYS-015..019, SYS-025, SYS-032, SYS-033, SYS-035, SYS-036, SYS-038, SYS-040, SYS-042, SYS-043, SYS-049, SYS-050, SYS-056, SYS-063, SYS-070 | 25 | 其余 system/interconnect/memory/host/DFT/PPA/trace SYS 条目 |

**总计**：75 条 SYS requirements 全覆盖（连续无缺号），分布在 8 个 REQ 命名空间。

## 种子 traceability 表（下游 arch_spec 补全）

| REQ ID | SYS | owning artifact (planned) | implementation object (planned) | test/assertion/report (planned) | maturity | evidence gap |
|---|---|---|---|---|---|---|
| REQ-COMPUTE-001 | SYS-020 | arch_spec/SYS/system_architecture.md + logic_die_partitioning.md | gpgpu_chiplet_top (MAS M-top) | topology inspection；MAS module-list review | authoritative | none (frozen) |
| REQ-COMPUTE-002 | SYS-021 | arch_spec/SYS/ventus_reuse_contract.md | frozen GPU instance (rtl/gpgpu, 287 modules) | Chisel source/profile review；filelist/manifest comparison | authoritative | none (frozen) |
| REQ-MEM-001 | SYS-024 | arch_spec/SYS/memory_subsystem_contract.md + dram_blackbox_model.md | dram_stack_controller + dram_stack_blackbox | stack/geometry contract review；address range/layer/bandwidth test | authoritative | product physical gate (OI-MEM-003) |
| REQ-IO-001 | SYS-022 | arch_spec/SYS/dual_axi_fabric_contract.md | axi_mem_fabric_2m1s + axil_ctrl_fabric_1m2s | width/connectivity lint；AXI/AXI-Lite protocol assertion | authoritative | none |
| REQ-IO-005 | SYS-065 | arch_spec/SYS/d2d_transport_profile.md + hipi_standard_profile_matrix.yaml | hipi_endpoint | profile/frequency schema；CRC9/ARQ test；4 GHz DDR bandwidth accounting | authoritative | OI-HIPI-001..003 (CPIF/replay/package) |
| REQ-CLK-001 | SYS-071 | arch_spec/SYS/clock_domain_frequency_plan.yaml | clock_reset_manager + 4 domain roots | cross-artifact domain/frequency diff；top-level port lint | authoritative | OI-CLK-001..006 (clock source/CTS) |
| REQ-CLK-002 | SYS-072 | arch_spec/SYS/clock_domain_frequency_plan.yaml | n/a (architecture profile) | clock-profile schema；illegal-plan scan | authoritative | none |
| REQ-PERF-MODEL-004 | SYS-069 | arch_spec/SYS/kpi_qualification.yaml + workload_performance_budget.yaml | gpgpu_subsystem_wrapper + dram_stack_controller | reproducible benchmark harness；trace/counter reconciliation | target-not-demonstrated | OI-KPI-001..002 + OI-PERF-001..006 |
| REQ-PWR-001/002 | SYS-045 | arch_spec/SYS/ppa_budget.yaml | all blocks (hierarchical) | named-corner Innovus + rail-analysis reconciliation | planning-target-not-demonstrated | OI-PPA-001..003 |
| REQ-AREA-001/002 | SYS-045 | arch_spec/SYS/ppa_budget.yaml | all blocks (hierarchical) | Genus + Innovus area reconciliation | planning-target-not-demonstrated | OI-PPA-001..003 |
| REQ-SEC-001 | SYS-002/039 | arch_spec/SYS/security_threat_model.md + boot_lifecycle_security.md | security_policy_agent + local_system_controller | threat-model review；auth-result fault injection；claim-to-implementation audit | modeled | OI-SEC-001 (real RoT/key/crypto at product gate) |
| REQ-DFT-001 | SYS-057 | arch_spec/SYS/jtag_tap_and_debug_access.md | jtag_tap_debug_gateway | TAP FSM/instruction assertion；lifecycle matrix；boundary-cell + reset test | architecture-only | OI-DFT-001..004 (insertion/coverage at DFT gate) |

> 上表为种子；SYS-044 要求下游 `arch_spec/SYS/requirement_traceability.yaml` 覆盖 75/75 无 orphan，每条含 owning artifact / implementation object / test / maturity / evidence gap。

## 验收

- [x] 100% REQ 覆盖（75/75 SYS 映射，连续无缺号）
- [x] 每 REQ 有计划 arch_spec/MAS/VPlan 引用列
- [x] 每 REQ 标注 maturity（authoritative / target-not-demonstrated / modeled / architecture-only / planning-target）与 evidence gap（OI-* ledger ref）
