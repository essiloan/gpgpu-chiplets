---
title: "M01 gpgpu_chiplet_top — DFT"
module_id: M01
status: complete
revision: "mas-v3-g3-completion-round"
---

# M01 gpgpu_chiplet_top — DFT

## 1. Controllability / observability
- All top-level functional pads are observable from chip boundary.
- DFT controllability enters through the dedicated test pads (test_mode, scan_clk, scan_enable, scan_in[7:0], scan_out[7:0], occ_capture, mbist_start, test_reset_n) owned by M17.
- JTAG controllability through TCK/TMS/TDI/TDO/TRST_n owned by M16.

## 2. Scan partition + OCC
- M01 itself has no functional flip-flops to scan (structural top); scan partitions are inside M02..M18.
- OCC isolation is per-clock-domain, owned by M17 at each functional root (clk_sys/clk_gpgpu/clk_mem/clk_hipi).

## 3. MBIST
- M01 has no internal SRAM; MBIST targets M14 row-cache + M15 model + M02 register-DSL storage, owned by M17.

## 4. JTAG access
- TAP owned by M16; M01 routes TCK/TMS/TDI/TDO/TRST_n pads to M16 only.

## 5. Blackbox-boundary exclusion
- M08 frozen GPGPU core (rtl/gpgpu/**, 287 modules) and M15 DRAM storage array / TSV PHY are **excluded from the coverage denominator** per SYS-058 (frozen-core exclusion rule).
- M01 instantiation coverage counts the 18 canonical modules; internals of frozen cores are not counted.

## 6. Denominator rule (frozen-core exclusion)
- Coverage denominator = (synthesizable logic in M01..M14, M16..M18 helpers + non-frozen CBBs) − (rtl/gpgpu/** + rtl/dram/** + dram_stack_blackbox storage).
- Reported separately for each gate (rtl/test/synth/pd).
