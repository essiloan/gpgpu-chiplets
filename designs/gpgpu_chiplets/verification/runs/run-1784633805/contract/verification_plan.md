# Verification Plan -- gpgpu_chiplets

- run_tag: run-1784633805
- profile: system-gpgpu-no-uvm
- plan_id: b48f82adc4a3b9c23aae19c25e0f443010eaf89be36bbc615988ab94904d075b
- rtl_candidate_id: RTL-C-0020 (candidate_digest d-2d80003b1a9af4c6eb99645a)
- authoritative requirement set: PRD.md B (SYS-001..081, 81)
- contract status: BLOCKED_INPUT (SYS-076..081 traceability debt)

## Coverage Goals (profile-only authority, frozen-core-excluded denominator)

| Metric | Target |
|--------|--------|
| line | 90% |
| branch | 80% |
| toggle | 70% |

## Work Packages (disjoint write-sets: True)

### WP-CLK (editable)
- scope: 4x500 MHz async clock domains (clk_sys/clk_gpgpu/clk_mem/clk_hipi), reset release order sys->hipi->mem->gpgpu, async FIFO CDC, drain/stale-response, reset_epoch invalidation, CDC-01..09 (M09/M12/M13 CDC bridges); post-route setup/hold routed to OI-CLK.
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-CLK/**
### WP-CTRL (editable)
- scope: Boot/config/error registers (M03/M05/M07), JTAG TAP FSM + instruction decode + lifecycle (M16), DFT scan/OCC/MBIST (M17), IEEE 1838 wrapper/SCM (M18), M04 security policy/firewall, first-fault aggregator (M01) + 14-producer/7-leg/168-bit RAS reachability; AXI source-ID remap BID/RID consistency assertion (carried RTL-C-0009 fix-D).
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-CTRL/**
### WP-COMPUTE (editable)
- scope: Frozen GPGPU wrapper M08 (frozen-core-excluded denominator), enqueue/dispatch/completion/exception, source/ID remap scoreboard; doorbell exactly-once + busy CDC 2-FF sync (RTL-C-0009 fix-B/C carried); SYS-078 provisioning fence; SYS-079 aux-port io_cycle_cnt/io_icache_invalidate/io_host_rsp.
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/**
### WP-DRAM (editable)
- scope: MEM1G_4H 4x256MiB (DRAM editable per project authority; M15 dram_stack_blackbox FROZEN per SYS-021/031/058 + project policy; honors 3D-stack+TSV+frozen capacity/geometry); bank/row/column/layer bijection, TSV continuity, ECC/repair/refresh/scrub, sustained BW. RTL-C-0020 delta vs RTL-C-0019 = dram_stack_controller.sv (2443ba09->abbb8ad6): read-path/scrub-timer/M15 completion-scheduler resolution under re-verification; M15 blackbox UNCHANGED (b6e64603). MUST re-prove P-DRAM + control-equivalent abstraction miter; formal debt (P4/MW2/MW4/G_BIND) carried open. Carry-forward read-path T9 tag-wrap slot-leak (S18) adjudication: if confirmed real, route separate rtl-needs-fix (do NOT conflate with write-completion).
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-DRAM/**
### WP-LINK (editable)
- scope: AXI4 channel ownership/IDs/burst (R-AXI-CHANNEL), HIPI packet/flit/CRC9/ARQ (R-HIPI-REPLAY), AXI-HIPI bridge M11 9-state FSM fail-closed (partial boundary: lifecycle/CRC9/replay/768b-PAIF/fail-closed; NOT Flit/ARQ/PHY; no OPERATIONAL traffic), R-CTRL-INGRESS quiescent handover, R-CMD-ATOMIC descriptor atomicity, R-SRC-ID-REMAP, R-EXACTLY-ONCE scoreboard side-effect monitor; SYS-076 M11/M01 provenance chain.
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-LINK/**
### WP-SYS (editable)
- scope: 6 E2E scenarios (stable IDs): E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET; SYS-081 scenario matrix coverage; SYS-001..081 mutual-exclusion conservation; F-04 MEM-SUSTAINED<->P1-WARM-PERF budget check; SYS-080 downstream-evidence tag (SYNTH-owned G7_SYNTH).
  - write: designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-SYS/**

## E2E Scenarios (6)

- **E2E-COLD-BOOT**: reset sequence + clock-alive + reset release + reset_epoch bump
- **E2E-MODEL-PROVISION**: HIPI bulk model load + size/rev check + fence + ownership handover HOST→DEVICE
- **E2E-KERNEL-LAUNCH**: doorbell launch + descriptor atomicity + exactly-one side effect + first completion
- **E2E-DECODE-EXEC**: GPGPU compute warp execution + mem R/W via adapter/scoreboard + source-ID remap
- **E2E-COMPLETION-READ**: result-ready + completion readback + first-fault 168-bit reachability + BID/RID
- **E2E-DRAIN-RESET**: drain/cancel/reset-recovery + stale-response rejection + CDC reset epoch

## Requirements (81 mapped via traceability; 0 verified; 0 closed -- mapping != closure)

verification-eligible: 62 | review-owned: 19 | architecture-external: 0

### UNMAPPED traceability debt (BLOCKED_INPUT): 

