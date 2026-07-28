# Verification Plan — gpgpu_chiplets RTL-C-0012

> Generated deterministically from `compile_plan.py` exit-0 run.
> plan_id: `c0b6722527a3a9c869dd9b75ee8f318d2494a3a0667f055165681c97b1fc3710`
> Bound to: RTL-C-0012 / run-1784311272 / flow VERIF-gpgpu_chiplets-1784311272
> Profile: system-gpgpu-no-uvm (methodology: directed_sva_scoreboard_no_uvm)
> This is a READ-ONLY contract document — do not edit manually.

## Coverage Targets (from profile)

| Metric | Target | Scope | Denominator |
|--------|--------|-------|-------------|
| line | 90% | system | EXC-FROZEN-GPGPU-CORE |
| branch | 80% | system | EXC-FROZEN-GPGPU-CORE |
| toggle | 70% | system | EXC-FROZEN-GPGPU-CORE |

## Clock / Reset Contract

**Clocks:**
- `clk_sys` @ 500 MHz
- `clk_gpgpu` @ 500 MHz
- `clk_mem` @ 500 MHz
- `clk_hipi` @ 500 MHz

**Resets:**
- `rst_sys_n` (clk_sys, async_assert_sync_release)
- `rst_gpgpu_n` (clk_gpgpu, async_assert_sync_release)
- `rst_mem_n` (clk_mem, async_assert_sync_release)
- `rst_hipi_n` (clk_hipi, async_assert_sync_release)

**CDC Crossings:** CDC-01, CDC-02, CDC-03, CDC-04, CDC-05, CDC-06, CDC-07, CDC-08, CDC-09

## Work Packages (6)

All write-sets are disjoint (verified).

### WP-CLK
- **Scope:** 4x500MHz clocks, reset order, async FIFO CDC, drain/stale-response, CDC-01..09
- **Change authority:** editable
- **Interfaces:** clk_sys, clk_gpgpu, clk_mem, clk_hipi, rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-CLK/**`

### WP-CTRL
- **Scope:** Boot/config/error registers, JTAG TAP, DFT test-mode, fault reporting, M16/M17 lifecycle gating; RTL-C-0009 fix-D AXI source-ID remap (AWID/ARID round-trip BID/RID assertion)
- **Change authority:** editable
- **Interfaces:** axi_lite, jtag_tck, test_mode, scan_en
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-CTRL/**`

### WP-COMPUTE
- **Scope:** Frozen GPGPU wrapper M08, enqueue/dispatch/completion/exception, source/ID remap scoreboard; RTL-C-0009 fix-B (doorbell exactly-once) + fix-C (busy CDC 2-FF sync); SYS-078 provisioning fence; SYS-079 aux-port io_cycle_cnt/io_icache_invalidate/io_host_rsp; RTL-C-0012 D-002 first-fault reachability: 14 producers x 7 legs x 168-bit envelope coverage obligation
- **Change authority:** editable
- **Interfaces:** axi4_1024_gpgpu, doorbell_csr, completion_csr
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-COMPUTE/**`

### WP-DRAM
- **Scope:** MEM1G_4H 4x256MiB, bank/row/column/layer bijection, TSV, ECC/repair/refresh, sustained BW; RTL-C-0009 fix-A DRAM init deadlock (M14 REFRESH_DEADLINE gating in ST_INIT, M15 refresh_block_q asymmetry RV-C009-001/002); RTL-C-0012 D-001 txn_id/txn_len slot-alloc writes (capture_on_accept/stability_during_occupied/retire_on_completion/no_overwrite_full_slot); RTL-C-0012 8W backpressure (eight_w_bound/same_cycle_collision); RTL-C-0012 NBA collision decomposed (id_length_conservation)
- **Change authority:** editable
- **Interfaces:** axi4_1024_mem, dram_tsv_1024b, ecc_status
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-DRAM/**`

### WP-LINK
- **Scope:** AXI4 channel ownership/IDs/burst, HIPI packet/flit/CRC9/ARQ, AXI-HIPI bridge, M11 9-state FSM fail-closed (ARCH-R-0002 partial: lifecycle/CRC9/replay/768b-PAIF/fail-closed; NOT Flit/ARQ/PHY; no OPERATIONAL traffic); SYS-076 M11/M01 provenance chain
- **Change authority:** editable
- **Interfaces:** axi4_1024_hipi, hipi_d2d_264b, axi_lite_ctrl
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-LINK/**`

### WP-SYS
- **Scope:** 6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET; SYS-081 scenario matrix coverage; SYS-080 downstream-evidence tag (SYNTH-owned); RTL-C-0012 D-002 first-fault reachability: per-cell coverage points WP-SYS integration
- **Change authority:** editable
- **Interfaces:** gpgpu_chiplet_top
- **Write scope:** `designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-SYS/**`

## E2E Scenarios (6 — stable IDs, not prose)

### E2E-COLD-BOOT
Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive
- Requirements: SYS-001, SYS-015, SYS-025, SYS-037, SYS-071, SYS-073

### E2E-MODEL-PROVISION
Model provisioning: HIPI load, fence, HOST->DEVICE, capacity; SYS-078 provision fence
- Requirements: SYS-007, SYS-023, SYS-034, SYS-054, SYS-064, SYS-068, SYS-078

### E2E-KERNEL-LAUNCH
Kernel launch: doorbell exactly-once (fix-B), descriptor atomicity, exactly-once, dispatch; aux-port contract (SYS-079)
- Requirements: SYS-027, SYS-028, SYS-046, SYS-048, SYS-051, SYS-052, SYS-053, SYS-079

### E2E-DECODE-EXEC
Decode execution: GPGPU mem R/W, DRAM bank/layer, scoreboard, perf counter; DRAM init fix-A (SYS-062)
- Requirements: SYS-024, SYS-029, SYS-030, SYS-061, SYS-062, SYS-069

### E2E-COMPLETION-READBACK
Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback; SYS-081 scenario matrix
- Requirements: SYS-007, SYS-008, SYS-018, SYS-033, SYS-036, SYS-038, SYS-081

### E2E-DRAIN-CANCEL-RESET
Drain/cancel/reset recovery: epoch bump, stale=fatal, drain-before-assert; SYS-076 provenance audit
- Requirements: SYS-015, SYS-037, SYS-041, SYS-055, SYS-073, SYS-075, SYS-076

## Requirements Map Summary

- Total requirements: 81
- In-scope mapped: 63
- Downstream evidence (DFT/PPA/PKG/KPI external owner): 17
- Blocked by authority: 1
- Verified: 0 (verification begins at bba-guru-verification execution stage)
- Closed: 0

## Requirements (81)

| Req | Domain | Owner | WP | Disposition |
|-----|--------|-------|----|-------------|
| SYS-001 | SYS | dynamic | WP-SYS | in-scope-mapped |
| SYS-002 | SEC | review | WP-SYS | in-scope-mapped |
| SYS-003 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-004 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-005 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-006 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-007 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-008 | MEM | dynamic | WP-CTRL | in-scope-mapped |
| SYS-009 | SEC | review | WP-SYS | in-scope-mapped |
| SYS-010 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-011 | IO | dynamic | WP-DRAM | in-scope-mapped |
| SYS-012 | IO | dynamic | WP-DRAM | in-scope-mapped |
| SYS-013 | SEC | review | WP-CTRL | in-scope-mapped |
| SYS-014 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-015 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-016 | PERF | architecture | WP-SYS | downstream-evidence |
| SYS-017 | PERF | architecture | WP-SYS | downstream-evidence |
| SYS-018 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-019 | SEC | review | WP-CTRL | in-scope-mapped |
| SYS-020 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-021 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-022 | IO | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-023 | IO | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-024 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-025 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-026 | PERF-MODEL | architecture | WP-SYS | downstream-evidence |
| SYS-027 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-028 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-029 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-030 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-031 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-032 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-033 | IO | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-034 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-035 | SYS | dynamic | WP-CTRL | in-scope-mapped |
| SYS-036 | IO | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-037 | SEC | review | WP-CTRL | in-scope-mapped |
| SYS-038 | SYS | dynamic | WP-SYS | in-scope-mapped |
| SYS-039 | SEC | review | WP-CTRL | in-scope-mapped |
| SYS-040 | PKG | architecture | WP-SYS | downstream-evidence |
| SYS-041 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-042 | PERF-MODEL | architecture | WP-SYS | downstream-evidence |
| SYS-043 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-044 | SYS | coverage | WP-SYS | in-scope-mapped |
| SYS-045 | PPA | architecture | WP-SYS | downstream-evidence |
| SYS-046 | COMPUTE | formal | WP-COMPUTE | in-scope-mapped |
| SYS-047 | IO | dynamic | WP-CTRL | in-scope-mapped |
| SYS-048 | IO | formal | WP-CTRL | in-scope-mapped |
| SYS-049 | IO | dynamic | WP-CTRL | in-scope-mapped |
| SYS-050 | PPA | architecture | WP-SYS | downstream-evidence |
| SYS-051 | IO | formal | WP-COMPUTE | in-scope-mapped |
| SYS-052 | IO | formal | WP-COMPUTE | in-scope-mapped |
| SYS-053 | IO | formal | WP-COMPUTE | in-scope-mapped |
| SYS-054 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-055 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-056 | SYS | dynamic | WP-CTRL | in-scope-mapped |
| SYS-057 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-058 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-059 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-060 | DFT | architecture | WP-CTRL | downstream-evidence |
| SYS-061 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-062 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-063 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-064 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-065 | IO | dynamic | WP-LINK | in-scope-mapped |
| SYS-066 | PERF-MODEL | architecture | WP-SYS | downstream-evidence |
| SYS-067 | PERF-MODEL | architecture | WP-SYS | downstream-evidence |
| SYS-068 | MEM | dynamic | WP-DRAM | in-scope-mapped |
| SYS-069 | PERF-MODEL | architecture | WP-SYS | downstream-evidence |
| SYS-070 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-071 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-072 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-073 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-074 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-075 | CLK | dynamic | WP-CLK | in-scope-mapped |
| SYS-076 | SYS | dynamic | WP-LINK | in-scope-mapped |
| SYS-077 | SW | architecture | WP-SYS | blocked-by-authority |
| SYS-078 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-079 | COMPUTE | dynamic | WP-COMPUTE | in-scope-mapped |
| SYS-080 | PWR | architecture | WP-SYS | downstream-evidence |
| SYS-081 | SYS | dynamic | WP-SYS | in-scope-mapped |

## RTL-C-0012 New Must-Prove Properties (WP-DRAM)

**D-001 Slot-Allocation Integrity:**
- `capture_on_accept`: txn_id_q[slot]/txn_len_q[slot] written at AW/AR accept, same cycle
- `stability_during_occupied`: metadata stable while slot is occupied (no mid-flight overwrite)
- `retire_on_completion`: metadata cleared after B/R completion matching the slot ID
- `no_overwrite_full_slot`: no new write accepted to a slot already occupied

**8W Backpressure:**
- `eight_w_bound`: wr_pending_count_q reaches 8 => axi_awready deasserts (9th blocked)
- `same_cycle_collision`: simultaneous AW-accept + B-complete correctly holds count

**NBA Decomposition:**
- `id_length_conservation`: BID/RID exactly matches the accepted AWID/ARID and length

## D-002 First-Fault Reachability Coverage Obligation (WP-COMPUTE + WP-SYS)

- 14 producers x 7 legs x 168-bit envelope — per-cell coverage points
- Per-producer event_epoch tracking
- M09/M12 dual-domain split (M09 dropped from LEG_HIPI)
- Dedicated M11 HIPI CDC leg

## Formal Policy (from profile)

Must-prove property sets when SVA present (JasperGold FPV, per-property status=proven):
- R-AXI-CHANNEL, R-CTRL-INGRESS, R-CMD-ATOMIC, R-HIPI-REPLAY, R-SRC-ID-REMAP, R-EXACTLY-ONCE

---
_Auto-generated by compile_plan.py. Do not edit. Re-run compiler to regenerate._