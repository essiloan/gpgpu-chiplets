---
title: Chiplet MAS — Module Tree
design_name: chiplet
top_module: chiplet_top
parent_spec: ../../spec/ARCH/arch_doc.md
created: 2026-07-07
status: complete
---

# Module Tree — Chiplet MAS

Derived from `../spec/ARCH/arch_doc.md` §2 (block diagram) and §9 (IP list). Tree is
**leaf-first** (RTL guru consumes leaves before parents). Module IDs follow `M##[_a##]`.

```
chiplet_top  (M00, system top)
├── M01  control_plane_master        [NEW]      (boot FSM, CSR fabric, reset/clock gating, irq aggregator)
│   ├── M01a  boot_fsm               [NEW]
│   ├── M01b  csr_decoder_router     [NEW]  (AXI4-Lite slave -> per-subsystem CSR)
│   ├── M01c  reset_clock_gater      [NEW]
│   └── M01d  irq_aggregator         [NEW]
├── M02  GPU                         [FROZEN]   (Ventus GPGPU compute tile, black-box)
├── M03  memory_d2d_bridge           [NEW]      (TL-like A/D <-> AXI5, source/ID remap, width adapt)
│   ├── M03a  tl_a_d_slave           [NEW]  (decodes GPU.io_out_a_0 / drives GPU.io_out_d_0)
│   ├── M03b  source_id_table        [NEW]  (>=32 entry, 16b source <-> 8b AXI ID, C-04)
│   ├── M03c  addr_window_remap      [NEW]  (32b local <-> 48b global, C-03)
│   ├── M03d  width_adapter_1024_128 [NEW]  (1 beat 1024b <-> 8 beats 128b, C-05)
│   ├── M03e  axi_master             [NEW]  (AW/W/B/AR/R toward HIPI endpoint)
│   ├── M03f  outstanding_tracker    [NEW]  (per-ID counter, timeout)
│   ├── M03g  bridge_error_mapper    [NEW]  (TIMEOUT/DECODE/LINK/ECC/SECURITY -> sticky BRIDGE_ERROR_STATUS bit + irq + poison D beat per §5.7 bridge_error_policy; replaces R-05)
│   └── M03h  bridge_csr_block       [NEW]  (window_base/limit, table depth, timeout threshold)
├── M04  hipi_endpoint_compute       [NEW]      (HIPI PL + DL + logic-PHY, compute side)
│   ├── M04a  hipi_protocol_layer    [NEW]  (AXI5 5ch <-> Packet, P_Len=256b, CN=5b)
│   ├── M04b  hipi_link_layer        [NEW]  (Flit/CRC-9/ECC-10/ARQ replay, U0/U1/U2)
│   ├── M04c  hipi_logic_phy         [NEW]  (sideband FSM, deskew, lane repair, scramble, loopback)
│   └── M04d  hipi_csr               [NEW]  (LINK_STATE, training, loopback control)
├── M05  hipi_elec_phy_model         [NEW]      (2.5D behavioral; bumps hipi_tx/rx[71:0])
├── M06  debug_dfx_plane             [NEW]      (JTAG, trace, loopback control, error injection)
│   ├── M06a  jtag_tap               [NEW]
│   ├── M06b  trace_buffer           [NEW]  (trigger + 128b trace_dout)
│   └── M06c  err_inject_mux         [NEW]  (CRC/ECC/ARQ/mem-ECC injection sources)
├── M07  compute_tile_contract       [FUTURE]   (interface placeholder for NPU swap-in; C-06, Q3)
└── memory_chiplet_top  (M10, second top-level)
    ├── M10  memory_chiplet_top      [NEW]      (separate top — see §1.2 of arch_doc)
    ├── M11  hipi_endpoint_memory    [NEW]      (mirror of M04)
    │   ├── M11a..M11d               [NEW]  (same structure as M04a..M04d)
    ├── M12  memory_proxy_model      [NEW]      (wraps DRAM_AXI_VIP, AXI burst reshape per FEAS-01 fix)
    │   ├── M12a  axi_burst_reshape  [NEW]  (bridge 8x128b AXI5 burst <-> VIP single-beat 1024b; see mas.md §2.6.1 + mas.json modules[])
    │   ├── M12b  addr_decode_48to28 [NEW]  (48b global -> VIP 28b local, C-02)
    │   ├── M12c  read_reorder_buf   [NEW]
    │   ├── M12d  qos_throttle       [NEW]  (cfg_thermal_throttle_pct)
    │   └── M12e  proxy_csr_block    [NEW]  (latency/ECC/throttle/error counter)
    └── M13  DRAM_AXI_VIP             [FROZEN]  (behavioral memory model)
```

## Frozen / Reuse Markers

| Module | reuse field | Notes |
|--------|-------------|-------|
| M02 GPU            | `frozen-rtl` | `designs/chiplet/rtl/gpgpu/top/GPU.sv` — black-box, **MUST NOT regenerate** |
| M13 DRAM_AXI_VIP   | `frozen-rtl` | `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv` — wrapped by M12, **MUST NOT regenerate** |
| M07 compute_tile_contract | `future` | placeholder interface only; out-of-scope (C-06) |
| M01..M06, M10..M12 | `none` | new RTL written by `bba-guru-rtl` |
| CBB sync-fifo / 2ff-sync | `wiki/cbb/fifo-buffer/sync-fifo.md` | reused for all CDC crossing per `cdc_waivers` |
| CBB clock-gate | `wiki/cbb/clock-reset/clock-gate.md` | if exists; else minimal stub in M01c |
