---
title: "M01 gpgpu_chiplet_top — RTL Tasks for bb-rtl-coder"
module_id: M01
status: complete
revision: "mas-v3-g3-completion-round"
---

# M01 gpgpu_chiplet_top — tasks.md

## 1. Port lists (top-level chip boundary)

See MAS.md §1 port table — implement all 2645 logical top-level pads (recomputed 2026-07-12: TSV=2342, DFT=22; prior 1630 SUPERSEDED) + the 4 internal clock roots + 4 internal resets (M02 outputs).

## 2. Param values

None (structural top).

## 3. CBB instances

None — M01 instantiates the 18 canonical modules (M02..M18), not CBBs directly.

## 4. Module instantiation list

```systemverilog
// M01 top — structural only
gpgpu_pll_wrapper u_pll_wrapper (...);        // M02 instantiates this; M01 wires ref_clk pad → M02
clock_reset_manager       u_m02_clock_reset_manager (...);
local_system_controller   u_m03_local_system_controller (...);
security_policy_agent     u_m04_security_policy_agent (...);
system_csr                u_m05_system_csr (...);
ctrl_ingress_mux          u_m06_ctrl_ingress_mux (...);
axil_ctrl_fabric_1m2s     u_m07_axil_ctrl_fabric_1m2s (...);
gpgpu_subsystem_wrapper   u_m08_gpgpu_subsystem_wrapper (...);
gpgpu_mem_cdc_bridge      u_m09_gpgpu_mem_cdc_bridge (...);
axi_mem_fabric_2m1s       u_m10_axi_mem_fabric_2m1s (...);
hipi_endpoint             u_m11_hipi_endpoint (...);
hipi_mem_cdc_bridge       u_m12_hipi_mem_cdc_bridge (...);   // Option A FROZEN 2026-07-11 (concrete, not parameterized)
hipi_ctrl_cdc_bridge      u_m13_hipi_ctrl_cdc_bridge (...);
dram_stack_controller     u_m14_dram_stack_controller (...);
dram_stack_blackbox       u_m15_dram_stack_blackbox (...);   // model-only; behavioral sim
jtag_tap_debug_gateway    u_m16_jtag_tap_debug_gateway (...);
dft_scan_mbist_controller u_m17_dft_scan_mbist_controller (...);
multidie_stack_test_wrapper u_m18_multidie_stack_test_wrapper (...);
```

> **C3L G-C3L-8 — placeholder-wiring note (integrator MUST read):** the `(...)` port
> maps above are a SPEC-STAGE SHORTHAND, NOT a signal that wiring is complete or
> optional. The RTL integrator MUST wire, per-net, every inter-module connection —
> in particular:
> - the **16 first-fault producer bundles** feeding the M01 first-fault aggregator
>   (`m01_first_fault_aggregator`, MAS §5) — each producer leg's
>   `{valid, code, reqid, addr, syndrome, event_epoch}` bundle,
> - the **5 CDC fan-in CBBs** (the 168-bit first-fault fan-in crossings, per
>   `module_tree.md` + MAS §6),
> - the **epoch bus** distributed per-net to every epoch consumer (per
>   `mas/interfaces/first_fault_event.yaml` + M01 MAS §5/§6/§8).
>
> Authoritative wiring sources: `mas/interfaces/first_fault_event.yaml`,
> `module_tree.md`, and M01 MAS §5/§6/§8. Do NOT treat `(...)` as "no connection
> needed" — leaving these unbound is an integration defect, not a spec allowance.
> (This note does NOT author the netlist; the integrator owns the concrete per-net
> port maps.)

## 5. FSM

None in M01 (stateless top).

## 6. What NOT to modify

- **rtl/gpgpu/** (frozen Ventus core, 287 modules) — read-only blackbox.
- **rtl/dram/** (DRAM model core) — read-only blackbox.
- Any CBB under `designs/gpgpu_chiplets/cbb/` — read-only shared library.
- The `gpgpu_pll_wrapper` port interface — frozen per clock_generation_and_test_clock_contract.md §2a.
- Top-level pad list / widths — frozen per top_level_interface_inventory.yaml.

## 7. Files to emit

- `rtl/top/gpgpu_chiplet_top.sv`
- update `rtl/file_list.f` (add top.sv + all 18 sub-module file lists)

## 8. Data-plane firewall enable

`data_plane_enable = m03_sys_boot_done_q && m14_dram_init_done_q && m11_link_ready_q` — single AND-gate registered output driving the M10/M14 fabric enable inputs.
