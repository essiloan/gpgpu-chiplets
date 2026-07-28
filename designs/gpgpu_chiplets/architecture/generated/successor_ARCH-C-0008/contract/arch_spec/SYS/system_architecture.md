---
title: "System Architecture (single logic die + MEM1G_4H stack + HIPI-only D2D)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "../../PRD.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §3, §4, §5"
  - "designs/gpgpu_chiplets/idea/00-system-architecture-overview.md"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Logic die partitioning"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-001, SYS-020, SYS-022, SYS-023, SYS-024"
owning_sys_ids: [SYS-001, SYS-020, SYS-022, SYS-023, SYS-024]
owner_role: system_architect
verification_method:
  - "MAS/interface review: confirm 18 canonical modules instantiated under gpgpu_chiplet_top"
  - "topology inspection: no second compute/NPU/SRAM-cache/memory-IO chiplet in module list"
  - "assertion: HIPI endpoint is inside logic die; GPGPU↔DRAM never traverses HIPI"
  - "assertion: 1024-bit AXI4 2M×1S data fabric + 32-bit AXI-Lite 1M×2S control fabric are separate physical fabrics"
implementation_status: authoritative
evidence_status: architecture-model-ready (no silicon, no tapeout)
---

# System Architecture

> Authoritative idea sources, in priority order (idea/gpgpu-chiplets.md §1.1):
> SYS-001..SYS-075 + G0..G4 gates > main doc frozen decisions > 00..07 domain docs > parameter annex > parsed_idea.json > SVG > informative.
> This artifact is a projection of those sources; where a prior arch_doc.md projection conflicts, idea wins.

## 1. Executive contract

`gpgpu_chiplets` is a single ASAP7 logic die hosting one frozen Ventus 2-SM GPGPU (`GPU`, 287 modules, `rtl/gpgpu/**`), wrapped by `gpgpu_subsystem_wrapper`. The logic die also contains the HIPI endpoint (only external D2D), a 1024-bit AXI4 `2M×1S` data fabric, an independent 32-bit AXI4-Lite `1M×2S` control fabric, a `dram_stack_controller`, CSR/management/security/RAS/DFT shells, and a clock/reset manager producing four independent asynchronous-by-default 500 MHz functional roots. A 1 GiB 3D DRAM stack (`MEM1G_4H`: 1 base/interface die + 4 × 256 MiB data dies, 64 banks) is stacked above the logic die and reached through a project-defined 1024-bit wide-TSV boundary. The only external host/data path is HIPI (GB/T 46280.1-.5-2025 series, AXI-only profile, 2.5D physical part). The deliverable boundary is no-tapeout: synthesis/P&R/DRC-LVS/GDSII/timing-area-power reports only.

## 2. Topology freeze (SYS-020, SYS-023, SYS-024)

| Element | Frozen value | Source |
|---|---|---|
| Logic die count | 1 (ASAP7 7nm open PDK) | SYS-020 |
| Compute subsystem | 1 frozen GPGPU = `gpgpu_subsystem_wrapper { GPU }`, 2 SM, 1 cluster, 8 warps/SM, 32 threads/warp | SYS-021 |
| Memory stack | 1 stack = 1 base/interface + 4 × 256 MiB data dies = 1 GiB `MEM1G_4H`, 64 banks, 1024-bit wide-TSV | SYS-024, SYS-030 |
| External D2D | HIPI only (GB/T 46280.1-.5-2025; AXI-only profile; .5 2.5D PHY) | SYS-023 |
| On-die host CPU | none | SYS-023, SYS-006 |
| Vertical assembly | bottom = ASAP7 logic die, then base/interface die, then DRAM data dies 0..3 | SYS-024 |

### 2.1 Banned topologies (SYS-020, banned_baseline_scope)

None of the following may appear in MAS/RTL/capability CSRs:
- `Compute Chiplet 0/N` abstraction, second compute subsystem, peer compute path, compute-to-compute mesh
- NPU / Tensor tile / replaceable compute tile
- Independent SRAM / cache chiplet
- Independent memory/IO hub chiplet
- PCIe / UCIe / CXL / BoW / AIB / CHI-C2C as D2D or host attach
- Real 3D TSV PHY or JEDEC HBM / Wide I/O compliance claim

## 3. Canonical hierarchy (18 modules; MAS target; SYS-001, SYS-022, SYS-071)

These 18 module IDs are the canonical MAS target. They are 1:1 with `mas/mas.json::modules[]` and must not be renumbered or split this round. M05 canonical name = **`system_csr`** (prior projection `system_csr_debug_status` is a legacy alias; see §5 below and the MAS-round follow-up block).

```text
gpgpu_chiplet_top                       (clk_sys domain root)
├── M02 clock_reset_manager             (clk_sys; produces 4 internal 500 MHz roots; no plan selector)
├── M03 local_system_controller         (clk_sys; boot sequencer, telemetry)
├── M04 security_policy_agent           (clk_sys; modeled policy/auth-result; NOT a RoT)
├── M05 system_csr                      (clk_sys; status/identity/capability/fault) [alias: system_csr_debug_status]
├── M06 ctrl_ingress_mux                (clk_sys; single HIPI-or-JTAG owner, quiescent switch)
├── M07 axil_ctrl_fabric_1m2s           (clk_sys; 32-bit AXI4-Lite, 1M × 2S)
│   ├── slave 0: gpgpu_cmd_csr_adapter
│   └── slave 1: system_csr
├── M08 gpgpu_subsystem_wrapper         (clk_gpgpu)
│   ├── gpgpu_cmd_csr_adapter           (AXI4-Lite ↔ GPU.io_host_req/rsp)
│   ├── gpgpu_tl_to_axi_mem_adapter     (GPU.io_out_a/d_0 ↔ AXI4, 1024-bit)
│   ├── gpgpu_status_perf_adapter       (inst_cnt / cycle_cnt / icache_inv / watchdog)
│   ├── source_id_remap_scoreboard      (16-entry, 16-bit raw source preservation)
│   └── GPU                             (frozen, 287 modules, rtl/gpgpu/**)
├── M09 gpgpu_mem_cdc_bridge            (clk_gpgpu ↔ clk_mem; dual-clock protocol FIFO)
├── M10 axi_mem_fabric_2m1s             (clk_mem; 1024-bit AXI4, 2M × 1S, RR + bounded FP)
│   ├── master 0: gpgpu_memory_adapter  (IDs 0x00..0x0F, ≤16 outstanding)
│   └── master 1: hipi_bulk_adapter     (IDs 0x10..0x17, ≤8  outstanding)
├── M11 hipi_endpoint                   (clk_hipi; AXI-only profile + 2.5D logic PHY behavioral)
├── M12 hipi_mem_cdc_bridge             (clk_hipi ↔ clk_mem; channel-complete AXI async)
├── M13 hipi_ctrl_cdc_bridge            (clk_hipi ↔ clk_sys; 1-outstanding AXI-Lite async)
├── M14 dram_stack_controller           (clk_mem; ASAP7 synthesizable; 32-context scheduler)
├── M15 dram_stack_blackbox             (model-only; 1 base/interface + 4 data dies)
├── M16 jtag_tap_debug_gateway          (TCK ↔ clk_sys CDC; lifecycle-gated)
├── M17 dft_scan_mbist_controller       (dedicated scan port + OCC + MBIST)
└── M18 multidie_stack_test_wrapper     (IEEE 1838-like; 6-die chain; 16-bit FPP)
```

## 4. Data / control / test paths (SYS-022)

| Path | Ordered route | Invariant |
|---|---|---|
| Kernel memory | `GPU A/D → memory adapter → AXI CDC → data fabric → DRAM controller → wide TSV` | source/ID/order/backpressure preserved; no combinational input→output path |
| Model provisioning/readback | `host → HIPI bulk → AXI CDC → data fabric → DRAM` | static aperture firewall + buffer ownership + fence |
| Launch/status | `host → HIPI control → AXI-Lite CDC → control fabric → command CSR → GPU host_req/rsp` | shadow descriptor + atomic doorbell + one active launch |
| Debug | `JTAG TCK → async command bridge → ctrl_ingress_mux → authorized CSR/debug` | one outstanding; TEST/DEV authorization; LOCKED fail-closed |
| Scan/stack test | dedicated test pins/TAP → scan/OCC/MBIST/DWR/SCM/FPP | test clocks/resets isolated from functional enable |

`GPU source[15:0]` is remapped through a 16-entry scoreboard to AXI IDs `0x00..0x0F`; HIPI bulk uses `0x10..0x17` (≤8 outstanding). IDs are not reused/truncated/aliased before terminal response. AXI AW acceptance locks write_owner through WLAST; cross-master W interleaving forbidden; denied write must absorb full W burst then return exactly one deterministic DECERR.

## 5. M05 canonical name decision (defect reconciliation)

- **Canonical M05 name in arch_spec = `system_csr`** (this artifact + data_flow + workflow + requirement_traceability + datapath + mas.md).
- Legacy alias `system_csr_debug_status` appears in: `mas/mas.json::modules[4]`, `arch_spec/ID/address_map.yaml` slave name, `arch_spec/ID/chiplet_id_map.yaml`, and embedded in arch_doc/data_flow prose. These are **legacy projections**; idea authority does not mandate either name (parsed_idea.json §topology.interconnect.control_fabric.slaves lists `"system_csr_debug_status"` at line 547, but this is a machine-readable projection that the main doc SYS-001..075 normative text does not freeze by literal string).
- **Decision**: arch_spec is internally consistent with `system_csr`. mas-side sync required because this round may not edit mas/ — see the "MAS-round follow-up block" in the final report. The alias mapping `system_csr ≡ system_csr_debug_status` must be carried into the MAS round as a single rename, atomically applied to mas.json + address_map.yaml + chiplet_id_map.yaml.

## 6. Clock-ownership model (defect reconciliation; SYS-071, SYS-073)

Two coexisting descriptions appeared in the prior arch_doc; this artifact freezes ONE model and propagates it:

- **Model = "internal root generators"**. The four 500 MHz functional clocks (`clk_sys`, `clk_gpgpu`, `clk_mem`, `clk_hipi`) are **generated inside the chip** by M02 `clock_reset_manager` from the 25 MHz `ref_clk` reference input. They are therefore **internal signals**, NOT top-level chip input pads.
- Top-level chip clock/reference inputs are only: `ref_clk` (25 MHz, the sole external reference), `jtag_tck` (JTAG test clock, 25 nom / 50 max MHz, async package TAP), `scan_clk` (≤50 MHz dedicated DFT shift), and the HIPI PHY forwarded/recovered clocks (4 GHz DDR, inside the PHY/package blackbox, not ASAP7 standard-cell CTS).
- The `top_level_interface_inventory.yaml` entry shape "functional_clock_root / direction: input / clock: self" is a **legacy projection**; the corrected entry shape is "functional_clock_root / direction: internal / source: clock_reset_manager (M02)".
- M02 `clock_reset_manager` owns four root generators + four reset synchronizers + the reset-release sequencer. There is **no plan selector, strap, CSR, runtime DVFS or live clock mux** (SYS-074). The PLL/VCO/mux macro itself is an OI-CLK-001..006 blackbox; M02 instantiates a single project-defined clock-source blackbox macro wrapper named `gpgpu_pll_wrapper` (one shared PLL/VCO + four independent /N dividers all producing 500 MHz), whose frozen port interface + behavioral sim model + synthesis blackbox boundary are defined in `clock_generation_and_test_clock_contract.md §2a`. M02 MUST NOT derive 500 MHz from 25 MHz via synthesizable logic (hard rule). The four roots exist as internal nets.
- Reset model: `por_n` (async active-low, top-level input) asserts all four functional resets asynchronously; each releases synchronously in its local clock domain (≥2 stages); fixed release order: `ref_clk valid → clk_sys alive + rst_sys_n release → profile/identity lock → clk_hipi_sb alive → clk_hipi alive + rst_hipi_n release → sideband training → clk_mem alive + rst_mem_n release → DRAM repair/BIST/init → clk_gpgpu alive + rst_gpgpu_n release → data-plane enable` (SYS-073).
- **Implication for top-level ports**: `rst_sys_n`, `rst_gpgpu_n`, `rst_mem_n`, `rst_hipi_n` are **internal signals** (M02 outputs), not top-level chip pads. mas.json `io_ring[side=W]` currently lists `rst_sys_n_out` etc. as pads — that is a **legacy projection** and is listed in the MAS-round follow-up block for correction.

## 7. Cross-artifact consistency contract (SYS-044/049/071)

This artifact is the system-level single source for topology, the 18-module canonical hierarchy, the clock-ownership model and the M05 name. Downstream artifacts (`data_flow.md`, `workflow.md`, all SYS/ID/REG files, `requirement_traceability.yaml`) MUST use `system_csr` and the "internal root generators" clock model. Any artifact still using the alias or the "clock as top-level input" projection is stale and must be reconciled this round or carried into the MAS-round follow-up block.

## 8. Status & verification

- implementation_status: authoritative (frozen architecture)
- evidence_status: architecture-model-ready; not RTL-complete, not performance-achieved, not DFT-inserted, not security-verified, not package-signed-off, not silicon-ready
- Verification: see `verification_method` frontmatter; full closure in `SYS/requirement_traceability.yaml` (SYS-044 mandates 75/75 coverage, no orphan)
