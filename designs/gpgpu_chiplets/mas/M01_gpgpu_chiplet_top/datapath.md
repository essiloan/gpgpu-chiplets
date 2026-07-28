---
title: "M01 gpgpu_chiplet_top — Datapath"
module_id: M01
status: complete
revision: "mas-v3-g3-completion-round"
---

# M01 gpgpu_chiplet_top — Datapath

M01 datapath is structural wiring of the 4 data/control/test paths. No pipeline stages owned by M01 itself (every 1024-bit boundary has its register-slice/FIFO at the owning module per wide_datapath_pipeline_budget.yaml WPB-01..WPB-06).

## 1. Pipeline-stage / latency budget (M01-owned: none)

All latency budgets are owned by M02..M18; M01 is pure interconnect.

## 2. Critical path (top-level)
- Compute path: GPU(M08) → M09 CDC → M10 fabric → M14 controller → M15 DRAM blackbox. Critical path is the clk_mem 1024-bit fabric segment (closed by M10/M14 timing budgets).
- Host bulk path: M11 → M12 CDC → M10 → M14.
- Control path: M11 → M13 CDC → M06 → M07 → M05/M08.

## 3. Queue/buffer ownership
- All FIFOs/skid-buffers are owned by M02..M18; M01 has no storage.

## 4. Data/control/test path summary
- **Data plane**: 1024-bit AXI4 2M×1S (M08+M11 masters → M10 fabric → M14 slave → M15 blackbox).
- **Control plane**: AXI4-Lite 1M×2S. **H-02 Round C3D**: the control path carries a genuine 64-bit system PA from HIPI/M11 through M13 (64-bit-addr CDC) and JTAG/M16 (32-bit addr zero-extended to 64) into M06, which is the SOLE 64→32 narrowing boundary; M06 → M07 fabric → M05 + M08 cmd_csr are 32-bit (below the narrowing boundary). Data is 32-bit throughout.
- **Test plane**: dedicated JTAG(M16) + scan/MBIST(M17) + multidie(M18) — isolated by OCC; not in functional datapath.
- **Common-mode clock-loss irq (M-04 Round C3D)**: `M02.common_clock_loss_fatal_ref_o` (ref_clk_i-domain sticky) is combinationally OR'd into the `irq` pad at the M01 boundary (bypassing IRQ_MASK, no clk_sys flop in its path), so common-mode PLL/clk_sys loss is externally observable with clk_sys stopped. No new pad.
