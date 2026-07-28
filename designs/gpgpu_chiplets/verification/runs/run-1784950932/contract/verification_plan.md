# Verification Plan — gpgpu_chiplets

- **RTL candidate**: `RTL-C-0031` (digest `d-463c2bdeef690e42ff2d7719`)
- **Verif candidate**: `VER-c31-run-1784907886`  ·  **run_tag**: `run-1784907886`
- **profile**: `system-gpgpu-no-uvm`  ·  **methodology**: `directed_sva_scoreboard_no_uvm` (ADR-009 no-UVM honored)
- **primary backend**: `verilator`  ·  **secondary**: `xcelium`
- **plan_id**: `22159967831297b76ca2c948b7355607cb765fb3e77608aeb110b1a5c95d0063`
- **coverage targets (frozen-core-excluded)**: line ≥ 90 · branch ≥ 80 · toggle ≥ 70
- **frozen-core exclusion**: `EXC-FROZEN-GPGPU-CORE` (applied)

## Clock / reset contract (4 × 500 MHz asynchronous domains)
- `clk_sys` — 500 MHz, async_group `clk_sys`, reset `rst_sys_n` (active_low)
- `clk_gpgpu` — 500 MHz, async_group `clk_gpgpu`, reset `rst_gpgpu_n` (active_low)
- `clk_mem` — 500 MHz, async_group `clk_mem`, reset `rst_mem_n` (active_low)
- `clk_hipi` — 500 MHz, async_group `clk_hipi`, reset `rst_hipi_n` (active_low)

## Work packages (disjoint write-sets)
### WP-CLK
- **scope**: 4x500MHz clocks, reset order, async FIFO CDC, drain/stale-response, CDC-01..09
- **change_authority**: editable
- **interfaces**: clk_sys, clk_gpgpu, clk_mem, clk_hipi, rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-CLK/**

### WP-COMPUTE
- **scope**: Frozen GPGPU wrapper M08, enqueue/dispatch/completion/exception, source/ID remap scoreboard; RTL-C-0009 fix-B (doorbell exactly-once) + fix-C (busy CDC 2-FF sync); SYS-078 provisioning fence; SYS-079 aux-port io_cycle_cnt/io_icache_invalidate/io_host_rsp
- **change_authority**: editable
- **interfaces**: axi4_1024_gpgpu, doorbell_csr, completion_csr
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-COMPUTE/**

### WP-CTRL
- **scope**: Boot/config/error registers, JTAG TAP, DFT test-mode, fault reporting, M16/M17 lifecycle gating; RTL-C-0009 fix-D AXI source-ID remap (AWID/ARID round-trip BID/RID assertion)
- **change_authority**: editable
- **interfaces**: axi_lite, jtag_tck, test_mode, scan_en
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-CTRL/**

### WP-DRAM
- **scope**: MEM1G_4H 4x256MiB, bank/row/column/layer bijection, TSV, ECC/repair/refresh, sustained BW; RTL-C-0009 fix-A DRAM init deadlock (M14 REFRESH_DEADLINE gating in ST_INIT, M15 refresh_block_q asymmetry RV-C009-001/002)
- **change_authority**: editable
- **interfaces**: axi4_1024_mem, dram_tsv_1024b, ecc_status
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-DRAM/**

### WP-LINK
- **scope**: AXI4 channel ownership/IDs/burst, HIPI packet/flit/CRC9/ARQ, AXI-HIPI bridge, M11 9-state FSM fail-closed (ARCH-R-0002 partial: lifecycle/CRC9/replay/768b-PAIF/fail-closed; NOT Flit/ARQ/PHY; no OPERATIONAL traffic); SYS-076 M11/M01 provenance chain
- **change_authority**: editable
- **interfaces**: axi4_1024_hipi, hipi_d2d_264b, axi_lite_ctrl
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-LINK/**

### WP-SYS
- **scope**: 6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET; SYS-081 scenario matrix coverage; SYS-080 downstream-evidence tag (SYNTH-owned)
- **change_authority**: editable
- **interfaces**: gpgpu_chiplet_top
- **write_scope**: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/work/WP-SYS/**

## End-to-end scenarios (six stable IDs)
- `E2E-COLD-BOOT` — Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive
  - reqs: SYS-001, SYS-015, SYS-025, SYS-037, SYS-071, SYS-073
- `E2E-COMPLETION-READBACK` — Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback; SYS-081 scenario matrix
  - reqs: SYS-007, SYS-008, SYS-018, SYS-033, SYS-036, SYS-038, SYS-081
- `E2E-DECODE-EXEC` — Decode execution: GPGPU mem R/W, DRAM bank/layer, scoreboard, perf counter; DRAM init fix-A (SYS-062)
  - reqs: SYS-024, SYS-029, SYS-030, SYS-061, SYS-062, SYS-069
- `E2E-DRAIN-CANCEL-RESET` — Drain/cancel/reset recovery: epoch bump, stale=fatal, drain-before-assert; SYS-076 provenance audit
  - reqs: SYS-015, SYS-037, SYS-041, SYS-055, SYS-073, SYS-075, SYS-076
- `E2E-KERNEL-LAUNCH` — Kernel launch: doorbell exactly-once (fix-B), descriptor atomicity, exactly-once, dispatch; aux-port contract (SYS-079)
  - reqs: SYS-027, SYS-028, SYS-046, SYS-048, SYS-051, SYS-052, SYS-053, SYS-079
- `E2E-MODEL-PROVISION` — Model provisioning: HIPI load, fence, HOST->DEVICE, capacity; SYS-078 provision fence
  - reqs: SYS-007, SYS-023, SYS-034, SYS-054, SYS-064, SYS-068, SYS-078

## Requirement map — 81 requirements, all mapped (status=unverified until dynamic/formal/coverage)

| req_id | evidence_owner | domain | tracepoints |
|--------|----------------|--------|-------------|
| SYS-001 | dynamic |  | MAS authority_key=module_contract_M01; method=formal+simulation; gate=G3_RTL; owners=['M01 |
| SYS-002 | review |  | MAS authority_key=module_contract_M01; method=formal+simulation; gate=G3_RTL; owners=['M01 |
| SYS-003 | dynamic |  | MAS authority_key=module_contract_M01; method=formal+simulation; gate=G3_RTL; owners=['M01 |
| SYS-004 | dynamic |  | MAS authority_key=interconnect_contract; method=analysis; gate=G4_READY_FOR_RTL; owners=[' |
| SYS-005 | dynamic |  | MAS authority_key=module_contract_M02; method=formal+simulation; gate=G3_RTL; owners=['M02 |
| SYS-006 | dynamic |  | MAS authority_key=module_contract_M02; method=formal+simulation; gate=G3_RTL; owners=['M02 |
| SYS-007 | dynamic |  | MAS authority_key=module_contract_M03; method=formal+simulation; gate=G3_RTL; owners=['M03 |
| SYS-008 | dynamic |  | MAS authority_key=module_contract_M03; method=formal+simulation; gate=G3_RTL; owners=['M03 |
| SYS-009 | review |  | MAS authority_key=module_contract_M03; method=formal+simulation; gate=G3_RTL; owners=['M03 |
| SYS-010 | dynamic |  | MAS authority_key=module_contract_M04; method=formal+simulation; gate=G3_RTL; owners=['M04 |
| SYS-011 | dynamic |  | MAS authority_key=module_contract_M04; method=formal+simulation; gate=G3_RTL; owners=['M04 |
| SYS-012 | dynamic |  | MAS authority_key=module_contract_M04; method=formal+simulation; gate=G3_RTL; owners=['M04 |
| ... | ... | ... | (69 more in requirement_verification_map.json) |

## Formal must-prove property sets
- `R-AXI-CHANNEL`
- `R-CTRL-INGRESS`
- `R-CMD-ATOMIC`
- `R-HIPI-REPLAY`
- `R-SRC-ID-REMAP`
- `R-EXACTLY-ONCE`

## Carried verification debt (encoded, NOT closed)
- Formal canonical must-prove denominator = 13 properties (FIREWALL set, LAUNCH_GATE, FIRST_FAULT, M11_FAIL_CLOSED, WCMR1, WCOMPLETION/G_BIND, plus SYS-079 wg_id packing regression guard for C31).
- Carried typed_deferred architecture obligations: M02-005 epoch policy, M01-004 lifecycle_strap, M01-011 stale-epoch clear, GAP-07 audit-log ingress, GAP-09 die-chain topology, M12 dual-domain first-fault split, M05 first-fault mailbox legacy interface.
- Coverage target thresholds 90/80/70 (frozen-core-excluded).
- SYS-079 T5 wg_id packing regression (REV-007): 19 distinct asymmetric legal doorbell fields, real host_req VALID&&READY handshake, 349-bit payload stability, wg_id==0x0000A005 exact, second launch after full mailbox re-arm.

