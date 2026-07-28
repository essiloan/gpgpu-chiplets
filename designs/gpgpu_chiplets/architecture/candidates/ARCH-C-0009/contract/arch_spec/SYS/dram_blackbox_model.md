---
title: "DRAM Blackbox Model (project-defined; not JEDEC HBM/Wide I/O; model-only claim)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "memory_subsystem_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §3D DRAM stack planning, §DRAM test architecture 与 claim boundary"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-024, SYS-029, SYS-030, SYS-031, SYS-063"
  - "designs/gpgpu_chiplets/idea/llm-workload-dram-ventus-fixed-profile.md §7"
owning_sys_ids: [SYS-024, SYS-029, SYS-030, SYS-031, SYS-063]
owner_role: memory_architect
verification_method:
  - "schema validation of blackbox architecture YAML"
  - "full-range layer/bank-group/bank/address tests"
  - "ECC/scrub/poison/repair fault injection"
  - "claim audit: no JEDEC HBM/Wide I/O wording"
  - "synthesis boundary scan: storage arrays excluded from ASAP7"
implementation_status: authoritative
evidence_status: model-only (no real DRAM cell/compiler/TSV/PHY)
---

# DRAM Blackbox Model

## 1. Claim boundary (SYS-024)

This is a **project-defined functional architecture** for behavioral regression. It is NOT:
- JEDEC HBM channel/pseudo-channel compliance
- JEDEC Wide I/O channel compliance
- real TSV PHY implementation
- real DRAM cell / retention / compiler / technology claim

ASAP7 provides no DRAM bitcell/compiler/TSV/PHY/package technology; the blackbox is a project-owned RTL/behavioral model.

## 2. Modification authority (SYS-029, SYS-031)

- `rtl/dram` is project-owned, fully modifiable RTL/behavioral blackbox.
- Legacy `DRAM_AXI_VIP.sv`, two-256 MiB wrapper, `DRAM_AXI_VIP_config.json`, `tb_DRAM_AXI_VIP.sv` = migration inputs only (no authority; old 256 MiB banks and 50/20-cycle values are migration inputs).
- Allowed: refactor modules, capacity organization, bank/channel/layer mapping, latency/refresh, ECC/scrub/repair, error injection, test interface.
- MUST preserve: 1 stack, 1 no-user-capacity base/interface die, 4 × 256 MiB data dies, 64 logical banks, 1 GiB total, 3D stack + TSV, logic-die-controller-vs-storage/PHY/package separation, model-only claim.

## 3. Internal hierarchy

```text
axi_mem_fabric_2m1s
  → dram_stack_controller                 # ASAP7 synthesizable on logic die
       AXI accept/order/ID + 32-context scheduler
       layer/bank-group/bank/row/column decoder
       open-row tracker + starvation bound
       refresh/scrub/ECC/poison/repair policy
       thermal throttle + counters + first-fault
       stack-test and JTAG/IJTAG instrument ports
  → wide_tsv_native_if                    # project-defined logical boundary
       cmd/tag/status
       wdata[1023:0] + wmask[127:0]
       rdata[1023:0] + ecc_status[15:0]
  → dram_base_interface_blackbox          # no user capacity
       slice fanout/reassembly, TSV loopback/repair/status
  → dram_data_die_blackbox[0:3]           # 256 MiB each
       2 bank groups x 8 slices = 16 banks/die
       storage + row state + refresh/ECC fault model
```

## 4. Backdoor discipline (SYS-029)

Backdoor preload/dump may exist ONLY in simulation/testbench namespace. MUST:
- record use event
- NOT become host ABI
- NOT be a synthesizable controller feature
- NOT be a performance path

## 5. Test architecture (SYS-014, SYS-059)

See `multidie_test_access_and_tsv_bist.md` + `dft_scan_atpg_mbist_plan.yaml`. Includes: address uniqueness, walking 1/0, checkerboard, March-C, per-layer/per-bank coverage, byte-mask, row-hit/miss, refresh collision, ECC single/double-bit injection, scrub, spare-row remap, TSV slice walking, base-die loopback, reset-with-outstanding. `STACK_BIST_CTRL/STATUS`, repair manifest digest, first-fail address, layer/bank/slice syndrome readable via lifecycle-authorized JTAG/IJTAG and management CSR.

## 6. Synthesis boundary (SYS-063)

| Component | ASAP7 synthesizable | Blackbox (excluded) |
|---|---|---|
| `dram_stack_controller` logic | yes | — |
| Digital ECC/RAS/DFT shells | yes | — |
| Storage arrays | — | yes |
| Base/interface die physical behavior | — | yes |
| Data-die physical behavior | — | yes |
| TSV/package models | — | yes |

Reports must NOT count excluded capacity as zero area or closed timing (SYS-063).

## 7. Evidence

implementation_status: authoritative (architecture frozen). evidence_status: model-only. Real DRAM technology/PHY/package claim requires product memory gate evidence (OI-MEM-001..006, OI-PKG-001..010).
