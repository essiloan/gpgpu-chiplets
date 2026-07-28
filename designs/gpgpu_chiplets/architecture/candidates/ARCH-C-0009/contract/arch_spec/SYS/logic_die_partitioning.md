---
title: "Logic Die Partitioning (single ASAP7 logic die, 6 internal partitions)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Logic die partitioning, §GPGPU subsystem 规范"
  - "designs/gpgpu_chiplets/idea/00-system-architecture-overview.md §推荐的总体架构结论"
owning_sys_ids: [SYS-020, SYS-021, SYS-022, SYS-024]
owner_role: system_architect
verification_method:
  - "MAS module-list review: every module maps to exactly one partition"
  - "elaboration check: top module = gpgpu_chiplet_top; GPU remains inner instance of gpgpu_subsystem_wrapper"
  - "frozen-core diff: rtl/gpgpu/** filelist digest unchanged from frozen baseline"
implementation_status: authoritative
evidence_status: architecture-model-ready
---

# Logic Die Partitioning

## 1. Partition freeze (single logic die, six internal partitions)

| Partition | Physical/process home | Contents | Architectural reason |
|---|---|---|---|
| Logic die | ASAP7 7nm open PDK (sole synthesis/P&R target) | Ventus GPGPU, 1024-bit AXI4 data fabric, 32-bit AXI-Lite control fabric, HIPI endpoint, DRAM controller, CSR/debug, clock/reset/power, DFT complex | Backend verification target; Babel generates integration glue only |
| Compute block (inside logic die) | reused IP, frozen | `rtl/gpgpu/**` 287 modules, top `GPU`, wrapped by `gpgpu_subsystem_wrapper` | Only compute module; SM/CTA/L1/L2/pipeline/FPU/TensorCore frozen |
| Internal interconnect (inside logic die) | new design | `axi_mem_fabric_2m1s` (1024-bit AXI4) + `axil_ctrl_fabric_1m2s` (32-bit AXI-Lite) | Separate bulk data from control/status so DRAM saturation cannot block recovery |
| D2D endpoint (inside logic die) | new design | HIPI protocol layer + data-link layer + logic PHY; electrical PHY = behavioral model | Sole external data/control/debug channel; follows GB/T 46280.1-.5-2025 |
| DRAM subsystem (split) | logic-die controller (synthesizable) + 3D stack blackbox (model-only) | `dram_stack_controller` (AXI slave + scheduler + RAS) + project-defined wide-TSV boundary + `dram_stack_blackbox` (1 base/interface + 4 data dies) | Storage/TSV/package excluded from ASAP7; controller + digital shells included |
| Management/security subsystem (inside logic die) | new design | `local_system_controller`, `security_policy_agent`, `system_csr`, JTAG/DFT access | Not a separate chiplet; serves bring-up, backend verification, debug, security boundary |

## 2. Canonical module-to-partition mapping (18 modules; SYS-020)

| Partition | Modules |
|---|---|
| Top + clock/reset + management + security + control fabric | M01 `gpgpu_chiplet_top`, M02 `clock_reset_manager`, M03 `local_system_controller`, M04 `security_policy_agent`, M05 `system_csr`, M06 `ctrl_ingress_mux`, M07 `axil_ctrl_fabric_1m2s` |
| Compute (frozen reuse + wrapper) | M08 `gpgpu_subsystem_wrapper` (incl. frozen `GPU`) |
| Compute↔memory CDC | M09 `gpgpu_mem_cdc_bridge` |
| Data fabric | M10 `axi_mem_fabric_2m1s` |
| D2D + D2D↔memory/sys CDC | M11 `hipi_endpoint`, M12 `hipi_mem_cdc_bridge`, M13 `hipi_ctrl_cdc_bridge` |
| DRAM | M14 `dram_stack_controller` (synthesizable), M15 `dram_stack_blackbox` (model-only) |
| DFT/debug/test | M16 `jtag_tap_debug_gateway`, M17 `dft_scan_mbist_controller`, M18 `multidie_stack_test_wrapper` |

## 3. GPGPU reuse boundary (SYS-021, SYS-031)

- Frozen reuse: `rtl/gpgpu/filelist.f` (287 unique SystemVerilog files, 287 source-level module declarations, top = `GPU` at `rtl/gpgpu/top/GPU.sv`).
- `GPU` host command = decoupled `io_host_req_valid/ready/bits` ↔ `io_host_rsp_valid/ready/bits`; baseline freezes `kernel_asid`/`asid` to a single static context tag of 0 with no address translation semantics.
- `GPU` memory request/response = TL-like A/D style: `io_out_a_0_*` (opcode/size/source[15:0]/address[31:0]/mask[127:0]/data[1023:0]/param) and `io_out_d_0_*` (opcode/size/source[15:0]/data[1023:0]/param).
- Allowed changes (wrapper/adapter layer only): `gpgpu_subsystem_wrapper`, command/CSR field packer, AXI4-Lite/CSR register shell, TL-like→AXI4 adapter, source/ID scoreboard, reset/clock-gating shell, status/perf/debug exposure, top-level instance naming, filelist binding.
- Prohibited changes: SM, CTA scheduler, warp/pipeline, L1/L2/shared memory, FPU/TensorCore, 1024-bit TL-like A/D beat, source/address field widths, host_req/rsp field semantics, core parameters.

## 4. DRAM blackbox modification authority (SYS-029, SYS-031)

- `rtl/dram` is project-owned, fully modifiable RTL/behavioral blackbox. Legacy `DRAM_AXI_VIP.sv`, two-bank wrapper, `DRAM_AXI_VIP_config.json`, `tb_DRAM_AXI_VIP.sv` are migration inputs only (no authority).
- Allowed: refactor modules, capacity organization, bank/channel/layer mapping, latency/refresh, ECC/scrub/repair, error injection, test interface.
- Must preserve: one stack, one no-user-capacity base/interface die, four 256 MiB data dies, 64 logical banks, 1 GiB total, 3D stack + TSV, logic-die-controller-vs-storage/PHY/package separation, model-only claim boundary.

## 5. Evidence status

implementation_status: authoritative (architecture frozen). evidence_status: architecture-model-ready (no RTL closure, no PPA closure, no silicon). Verification closure in `requirement_traceability.yaml`.
