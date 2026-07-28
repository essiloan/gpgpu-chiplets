# Verification Plan - gpgpu_chiplets RTL-C-0009

run_tag: run-1784200774  rtl_candidate_id: RTL-C-0009
plan_id: ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918
profile_id: system-gpgpu-no-uvm

## Coverage Goals

| Metric | Target | Scope |
|--------|--------|-------|
| line | 90% | system |
| branch | 80% | system |
| toggle | 70% | system |

Total SYS requirements: 81 (SYS-001..081)
In-scope mapped: 63
Downstream-evidence: 17
Blocked-by-authority: 1
Frozen GPGPU: EXC-FROZEN-GPGPU-CORE

## Work Packages (6)

| Package | Authority | Scope |
|---------|-----------|-------|
| WP-CLK | editable | 4x500MHz clocks, reset order, async FIFO CDC, drain/stale-response, CD... |
| WP-CTRL | editable | Boot/config/error registers, JTAG TAP, DFT test-mode, fault reporting,... |
| WP-COMPUTE | editable | Frozen GPGPU wrapper M08, enqueue/dispatch/completion/exception, sourc... |
| WP-DRAM | editable | MEM1G_4H 4x256MiB, bank/row/column/layer bijection, TSV, ECC/repair/re... |
| WP-LINK | editable | AXI4 channel ownership/IDs/burst, HIPI packet/flit/CRC9/ARQ, AXI-HIPI ... |
| WP-SYS | editable | 6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECO... |

## E2E Scenarios (6)

### E2E-COLD-BOOT
Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive
Reqs: SYS-001,SYS-015,SYS-025,SYS-037,SYS-071,SYS-073

### E2E-MODEL-PROVISION
Model provisioning: HIPI load, fence, HOST->DEVICE, capacity; SYS-078 provision fence
Reqs: SYS-007,SYS-023,SYS-034,SYS-054,SYS-064,SYS-068,SYS-078

### E2E-KERNEL-LAUNCH
Kernel launch: doorbell exactly-once (fix-B), descriptor atomicity, exactly-once, dispatch; aux-port contract (SYS-079)
Reqs: SYS-027,SYS-028,SYS-046,SYS-048,SYS-051,SYS-052,SYS-053,SYS-079

### E2E-DECODE-EXEC
Decode execution: GPGPU mem R/W, DRAM bank/layer, scoreboard, perf counter; DRAM init fix-A (SYS-062)
Reqs: SYS-024,SYS-029,SYS-030,SYS-061,SYS-062,SYS-069

### E2E-COMPLETION-READBACK
Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback; SYS-081 scenario matrix
Reqs: SYS-007,SYS-008,SYS-018,SYS-033,SYS-036,SYS-038,SYS-081

### E2E-DRAIN-CANCEL-RESET
Drain/cancel/reset recovery: epoch bump, stale=fatal, drain-before-assert; SYS-076 provenance audit
Reqs: SYS-015,SYS-037,SYS-041,SYS-055,SYS-073,SYS-075,SYS-076

## Honest Boundaries

M11: PARTIAL-FAIL-CLOSED 9-state-FSM/CRC9/replay/768b-PAIF/fail-closed; NOT Flit/ARQ/PHY (ARCH-R-0002)
M17/M18: PARAMETERIZED-EVIDENCE-PENDING DFT_PROFILE_EVIDENCE_VALID=0
SYS-077: blocked-by-authority SW external
SYS-080: downstream-evidence G7_SYNTH

## RTL-C-0009 Fixes

| Fix | WP | Must-prove |
|-----|-----|-----------|
| A DRAM-init M14/M15 | WP-DRAM | No deadlock; RV-C009-001/002 |
| B doorbell-once M08 | WP-COMPUTE | !gpu_busy_sync guard |
| C busy-CDC M08 | WP-COMPUTE | 2-FF sync |
| D AXI-src-ID M08 | WP-CTRL | BID==AWID RID==ARID round-trip |

Generated from plan_id=ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918