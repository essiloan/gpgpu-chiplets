# Verification Plan — gpgpu_chiplets

- run_tag: run-1784175968
- profile: system-gpgpu-no-uvm
- plan_id: 46267e2935e1342f095c2cf1cd9c722ac0ba57b619e8f1a2ea97ecdf8d1fcf92
- rtl_candidate_id: RTL-C-0008

## Coverage Goals (frozen-core-excluded denominator)

| Metric | Target |
|--------|--------|
| line | 90% |
| branch | 80% |
| toggle | 70% |

## Work Packages (disjoint write-sets: True)

### WP-CLK
- scope: 4x500MHz clocks, reset order, async FIFO CDC, drain/stale-response, CDC-01..09
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-CLK/**
### WP-CTRL
- scope: Boot/config/error registers, JTAG TAP, DFT test-mode, fault reporting, M16/M17 lifecycle gating
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-CTRL/**
### WP-COMPUTE
- scope: Frozen GPGPU wrapper M08, enqueue/dispatch/completion/exception, source/ID remap scoreboard
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-COMPUTE/**
### WP-DRAM
- scope: MEM1G_4H 4x256MiB, bank/row/column/layer bijection, TSV, ECC/repair/refresh, sustained BW
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-DRAM/**
### WP-LINK
- scope: AXI4 channel ownership/IDs/burst, HIPI packet/flit/CRC9/ARQ, AXI-HIPI bridge, M11 9-state FSM, fail-closed
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-LINK/**
### WP-SYS
- scope: 6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET
- change_authority: editable
  - write: designs/gpgpu_chiplets/verification/runs/run-1784175968/work/WP-SYS/**

## E2E Scenarios (6)

- **E2E-COLD-BOOT**: Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive
- **E2E-MODEL-PROVISION**: Model provisioning: HIPI load, fence, HOST->DEVICE, capacity
- **E2E-KERNEL-LAUNCH**: Kernel launch: doorbell, descriptor atomicity, exactly-once, dispatch
- **E2E-DECODE-EXEC**: Decode execution: GPGPU mem R/W, DRAM bank/layer, scoreboard, perf counter
- **E2E-COMPLETION-READBACK**: Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback
- **E2E-DRAIN-CANCEL-RESET**: Drain/cancel/reset recovery: epoch bump, stale=fatal, drain-before-assert

## Requirements (75 total, 0 verified, 0 closed — mapping != closure)

verification-eligible (dynamic+formal+coverage): 53 | architecture-external: 16

| Req ID | Domain | Owner |
|--------|--------|-------|
| SYS-001 | SYS | dynamic |
| SYS-002 | SEC | review |
| SYS-003 | IO | dynamic |
| SYS-004 | IO | dynamic |
| SYS-005 | IO | dynamic |
| SYS-006 | MEM | dynamic |
| SYS-007 | MEM | dynamic |
| SYS-008 | MEM | dynamic |
| SYS-009 | SEC | review |
| SYS-010 | MEM | dynamic |
| SYS-011 | IO | dynamic |
| SYS-012 | IO | dynamic |
| SYS-013 | SEC | review |
| SYS-014 | DFT | architecture |
| SYS-015 | CLK | dynamic |
| SYS-016 | PERF | architecture |
| SYS-017 | PERF | architecture |
| SYS-018 | IO | dynamic |
| SYS-019 | SEC | review |
| SYS-020 | COMPUTE | dynamic |
| SYS-021 | COMPUTE | dynamic |
| SYS-022 | IO | dynamic |
| SYS-023 | IO | dynamic |
| SYS-024 | MEM | dynamic |
| SYS-025 | CLK | dynamic |
| SYS-026 | PERF-MODEL | architecture |
| SYS-027 | COMPUTE | dynamic |
| SYS-028 | COMPUTE | dynamic |
| SYS-029 | MEM | dynamic |
| SYS-030 | MEM | dynamic |
| SYS-031 | COMPUTE | dynamic |
| SYS-032 | MEM | dynamic |
| SYS-033 | IO | dynamic |
| SYS-034 | IO | dynamic |
| SYS-035 | SYS | dynamic |
| SYS-036 | IO | dynamic |
| SYS-037 | SEC | review |
| SYS-038 | SYS | dynamic |
| SYS-039 | SEC | review |
| SYS-040 | PKG | architecture |
| SYS-041 | CLK | dynamic |
| SYS-042 | PERF-MODEL | architecture |
| SYS-043 | DFT | architecture |
| SYS-044 | SYS | coverage |
| SYS-045 | PPA | architecture |
| SYS-046 | COMPUTE | formal |
| SYS-047 | IO | dynamic |
| SYS-048 | IO | formal |
| SYS-049 | IO | dynamic |
| SYS-050 | PPA | architecture |
| SYS-051 | IO | formal |
| SYS-052 | IO | formal |
| SYS-053 | IO | formal |
| SYS-054 | IO | dynamic |
| SYS-055 | CLK | dynamic |
| SYS-056 | SYS | dynamic |
| SYS-057 | DFT | architecture |
| SYS-058 | DFT | architecture |
| SYS-059 | DFT | architecture |
| SYS-060 | DFT | architecture |
| SYS-061 | MEM | dynamic |
| SYS-062 | MEM | dynamic |
| SYS-063 | MEM | dynamic |
| SYS-064 | IO | dynamic |
| SYS-065 | IO | dynamic |
| SYS-066 | PERF-MODEL | architecture |
| SYS-067 | PERF-MODEL | architecture |
| SYS-068 | MEM | dynamic |
| SYS-069 | PERF-MODEL | architecture |
| SYS-070 | COMPUTE | dynamic |
| SYS-071 | CLK | dynamic |
| SYS-072 | CLK | dynamic |
| SYS-073 | CLK | dynamic |
| SYS-074 | CLK | dynamic |
| SYS-075 | CLK | dynamic |
