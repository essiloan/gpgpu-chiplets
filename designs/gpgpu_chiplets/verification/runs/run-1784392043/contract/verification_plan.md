# Verification Plan gpgpu_chiplets RTL-C-0016 (run-1784392043)

> Deterministic render of `verification_plan.json` (plan_id `f4a3154558ae1a88ed7aabce17c664663ecdc33d85197edb71eec60cce7ca29a`).
> The JSON is authoritative; this Markdown is a human-facing view. Do NOT edit by hand.

**Profile (sole threshold/method authority):** `system-gpgpu-no-uvm`
- Methodology: `directed_sva_scoreboard_no_uvm` (no-UVM, ADR-009)
- Primary dynamic backend: `verilator`; secondary: `xcelium`
- Coverage targets (frozen-core-EXCLUDED denominator): **line >= 90% / branch >= 80% / toggle >= 70%**
- Formal required: `True`; must-prove sets: `R-AXI-CHANNEL`, `R-CTRL-INGRESS`, `R-CMD-ATOMIC`, `R-HIPI-REPLAY`, `R-SRC-ID-REMAP`, `R-EXACTLY-ONCE`
- Required evidence: `coverage_db`, `formal_report`, `requirement_closure`
- Coverage-scope exclusions: `EXC-FROZEN-GPGPU-CORE`

**Candidate binding:** `rtl_candidate_id=RTL-C-0016`, `candidate_digest=d-070a3065a8fccfb39d46339d`, `mas_set_id=mas-fa77ab3aa8878954ccf5555c`, `run_tag=run-1784392043`.
Prior RTL-C-0012/0013/0014/0015 DRAM-cone evidence is **INVALIDATED**; this is a fresh independent verification.

## 1. Work packages (6, disjoint write-sets)

### `WP-CLK`  (`editable`)
**Scope:** 4x500MHz clocks (clk_sys/clk_gpgpu/clk_mem/clk_hipi), async-assert/sync-release resets, reset order sys->hipi->mem->gpgpu, reset_epoch bump, async FIFO CDC (M09/M12/M13), drain/stale-response tests, CDC-01..09; CDC formal proof obligations cdc01_*..cdc09_*
**Interfaces:** clk_sys, clk_gpgpu, clk_mem, clk_hipi, rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-CLK/**

### `WP-CTRL`  (`editable`)
**Scope:** Boot/config/error registers (M01/M04/M05), JTAG TAP + lifecycle matrix (M16), DFT test-mode + OCC (M16/M17/M18), security policy agent + firewall default-deny (M04/M01), first-fault RAS aggregator (M01), fault reporting; AXI source-ID remap AWID/ARID round-trip BID/RID
**Interfaces:** axi_lite, jtag_tck, test_mode, scan_en
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-CTRL/**

### `WP-COMPUTE`  (`editable`)
**Scope:** Frozen GPGPU wrapper M08 (read-only core excluded from denominator), enqueue/dispatch/completion/exception, source/ID remap 16-entry scoreboard, doorbell exactly-once, busy CDC 2-FF sync, SYS-078 provisioning fence, SYS-079 aux-port contract (io_cycle_cnt/io_icache_invalidate/io_host_rsp)
**Interfaces:** axi4_1024_gpgpu, doorbell_csr, completion_csr
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-COMPUTE/**

### `WP-DRAM`  (`editable`)
**Scope:** MEM1G_4H 4x256MiB 3D-stack + TSV, bank/row/column/layer 30-bit DPA bijection, ECC/repair/refresh/scrub, sustained BW (>=38.4 GB/s); M14 dram_stack_controller + M15 behavioral blackbox integration. RTL-C-0016 CRITICAL closure: (1) WRITE-DISPATCH -- per-slot write ownership, 8-deep AW-order W-FIFO, dispatch INDEPENDENT of aw_pend_q (the RTL-C-0015 root cause), AW-before-W / W-before-AW / back-to-back AW/W / 8-deep full-empty / WLAST / WSTRB+data conservation / bounded write->TSV->M15-accept; (2) AUTONOMOUS RESPONSE ISOLATION -- refresh/scrub/thermal autonomous traffic MUST NOT produce host-visible B or R responses; every host B == one accepted write, every host R == one accepted read, response tag type must match tag-recorded txn type (contract §2 C-02); (3) TAG UNIQUENESS -- tag_q advances at dispatch, no reuse-before-retire, stale/reset-epoch responses cannot clear new slots; cover consecutive dispatch, read/write interleaving, tag-space fill, wrap-around, response backpressure, simultaneous allocate/dispatch/retire. Coverage exercises REAL M14+M15 integration; the synthetic tagged-completion model in rtl/dram/tb/tb_rtlc0016_write_conservation.cpp is legitimate ONLY at unit level.
**Interfaces:** axi4_1024_mem, dram_tsv_1024b, ecc_status
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-DRAM/**

### `WP-LINK`  (`editable`)
**Scope:** AXI4 1024-bit channel ownership/IDs/burst, AW/W owner lock until WLAST, BID/RID via live context, orphan W consumed + single DECERR, dual-master skew/backpressure; HIPI packet/flit/CRC9/ARQ, AXI-HIPI bridge, M11 9-state FSM fail-closed (ARCH-R-0002 partial: lifecycle/CRC9/replay/768b-PAIF/fail-closed; NOT Flit/ARQ/PHY; no OPERATIONAL traffic); SYS-076 M11/M01 provenance chain. NOTE: WP-LINK exercises AXI front-end + HIPI; DRAM-side write/dispatch/tag closure lives in WP-DRAM.
**Interfaces:** axi4_1024_hipi, hipi_d2d_264b, axi_lite_ctrl
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-LINK/**

### `WP-SYS`  (`editable`)
**Scope:** 6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET; SYS-081 scenario matrix coverage; SYS-080 downstream-evidence tag (synthesis/PD-owned). E2E packages MUST exercise REAL M14+M15 integration (no synthetic tagged-completion model at system level).
**Interfaces:** gpgpu_chiplet_top
**Write scope:** designs/gpgpu_chiplets/verification/runs/run-1784392043/work/WP-SYS/**

## 2. Requirements (81 total; 0 verified, 0 closed -- mapped != closed, section 5.11)

| Domain | Count | Req IDs | Owner breakdown |
|---|---|---|---|
| CLK | 9 | SYS-015, SYS-025, SYS-041, SYS-055, SYS-071, SYS-072, SYS-073, SYS-074, SYS-075 | dynamic=9 |
| COMPUTE | 9 | SYS-020, SYS-021, SYS-027, SYS-028, SYS-031, SYS-046, SYS-070, SYS-078, SYS-079 | dynamic=8, formal=1 |
| DFT | 6 | SYS-014, SYS-043, SYS-057, SYS-058, SYS-059, SYS-060 | architecture=6 |
| IO | 20 | SYS-003, SYS-004, SYS-005, SYS-011, SYS-012, SYS-018, SYS-022, SYS-023, SYS-033, SYS-034, SYS-036, SYS-047, SYS-048, SYS-049, SYS-051, SYS-052, SYS-053, SYS-054, SYS-064, SYS-065 | dynamic=16, formal=4 |
| MEM | 12 | SYS-006, SYS-007, SYS-008, SYS-010, SYS-024, SYS-029, SYS-030, SYS-032, SYS-061, SYS-062, SYS-063, SYS-068 | dynamic=12 |
| PERF | 2 | SYS-016, SYS-017 | architecture=2 |
| PERF-MODEL | 5 | SYS-026, SYS-042, SYS-066, SYS-067, SYS-069 | architecture=5 |
| PKG | 1 | SYS-040 | architecture=1 |
| PPA | 2 | SYS-045, SYS-050 | architecture=2 |
| PWR | 1 | SYS-080 | architecture=1 |
| SEC | 6 | SYS-002, SYS-009, SYS-013, SYS-019, SYS-037, SYS-039 | review=6 |
| SW | 1 | SYS-077 | architecture=1 |
| SYS | 7 | SYS-001, SYS-035, SYS-038, SYS-044, SYS-056, SYS-076, SYS-081 | coverage=1, dynamic=6 |

**External-evidence-owner count (NOT RTL dynamic closure):** 16 (PKG/PPA/DFT/PERF-MODEL/SW/PWR).
**In-scope-mapped:** 65.  **Blocked-by-authority:** 0.

## 3. RTL-C-0016 three CRITICAL closure areas (DRAM control cone of `dram_stack_controller.sv`)

Sole product delta vs RTL-C-0015: `rtl/dram/dram_stack_controller.sv` (sha `794085c1...`).
**System/E2E packages MUST exercise REAL M14+M15 integration** -- the synthetic tagged-completion
model used in RTL-stage unit TB `rtl/dram/tb/tb_rtlc0016_write_conservation.cpp` is legitimate ONLY at unit level.

### WRITE_DISPATCH
- **Work package:** `WP-DRAM` (system/E2E mirror: `WP-SYS`)
- **Bound requirements:** `SYS-030`, `SYS-036`, `SYS-061`, `SYS-062`, `SYS-068`
- **Bound tests:** `SMOKE-004`, `E2E-MODEL-PROVISION`, `E2E-DECODE-EXEC`
- **Must-prove (formal):** `write_dispatch_independent_of_aw_pend_q`, `aw_w_owner_lock_per_slot`, `w_fifo_8deep_aw_order`, `wstrb_data_conservation`
- **Coverage scenarios:** AW-before-W, W-before-AW, back-to-back AW/W, 8-deep queue full/empty, burst/WLAST, WSTRB/data conservation, bounded write->TSV command->M15 accept
- **Real integration required:** M14+M15 (no synthetic completion model at system/E2E level)

### AUTONOMOUS_RESPONSE_ISOLATION
- **Work package:** `WP-DRAM` (system/E2E mirror: `WP-SYS`)
- **Bound requirements:** `SYS-036`, `SYS-038`, `SYS-039`, `SYS-062`, `SYS-081`
- **Bound tests:** `SMOKE-006`, `E2E-COMPLETION-READBACK`, `E2E-DRAIN-CANCEL-RESET`
- **Must-prove (formal):** `autonomous_traffic_no_host_B`, `autonomous_traffic_no_host_R`, `host_B_implies_one_accepted_write`, `host_R_implies_one_accepted_read`, `response_type_matches_tag_recorded_type`
- **Contract ref:** semantic contract §2 C-02 (M13 packet response sum 51 / request sum 120); refresh/scrub/thermal autonomous responses must not surface on host B/R channels
- **Real integration required:** M14+M15 with autonomous refresh/scrub traffic enabled

### TAG_UNIQUENESS
- **Work package:** `WP-DRAM` (system/E2E mirror: `WP-SYS`)
- **Bound requirements:** `SYS-036`, `SYS-041`, `SYS-055`, `SYS-062`
- **Bound tests:** `SMOKE-004`, `E2E-DECODE-EXEC`, `E2E-DRAIN-CANCEL-RESET`
- **Must-prove (formal):** `tag_q_advances_at_dispatch`, `no_tag_reuse_before_retire`, `stale_or_reset_epoch_response_cannot_clear_new_slot`
- **Coverage scenarios:** consecutive dispatch, read/write interleaving, tag space fill, wrap-around, response backpressure, simultaneous allocate/dispatch/retire
- **Real integration required:** M14+M15 retire path (no synthetic retire-CLEAR surrogate of RTL-C-0013)

## 4. Six E2E scenarios (SYS-081 matrix; all 6 retained)

- **`E2E-COLD-BOOT`** -- Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive; CDC-09 reset order  *(reqs: SYS-001, SYS-015, SYS-025, SYS-037, SYS-071, SYS-073)*
- **`E2E-MODEL-PROVISION`** -- Model provisioning: HIPI load, fence, HOST->DEVICE ownership, capacity; SYS-078 provision fence; exercises REAL M14 write-dispatch + tag uniqueness (RTL-C-0016 CRITICAL)  *(reqs: SYS-007, SYS-023, SYS-034, SYS-054, SYS-064, SYS-068, SYS-078)*
- **`E2E-KERNEL-LAUNCH`** -- Kernel launch: doorbell exactly-once, descriptor atomicity, exactly-once, dispatch; aux-port contract (SYS-079)  *(reqs: SYS-027, SYS-028, SYS-046, SYS-048, SYS-051, SYS-052, SYS-053, SYS-079)*
- **`E2E-DECODE-EXEC`** -- Decode execution: GPGPU mem R/W through REAL M14+M15, DRAM bank/layer interleave, scoreboard, perf counter; DRAM autonomous-response isolation + tag uniqueness (RTL-C-0016 CRITICAL)  *(reqs: SYS-024, SYS-029, SYS-030, SYS-061, SYS-062, SYS-069)*
- **`E2E-COMPLETION-READBACK`** -- Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback; autonomous refresh/scrub MUST NOT inject host-visible B/R; SYS-081 scenario matrix  *(reqs: SYS-007, SYS-008, SYS-018, SYS-033, SYS-036, SYS-038, SYS-081)*
- **`E2E-DRAIN-CANCEL-RESET`** -- Drain/cancel/reset recovery: epoch bump invalidates stale responses (tag_q cannot be cleared by stale/reset-epoch responses), drain-before-assert; SYS-076 provenance audit  *(reqs: SYS-015, SYS-037, SYS-041, SYS-055, SYS-073, SYS-075, SYS-076)*

## 5. Clock/reset contract (CDC-01..09)

**Clocks (4x 500 MHz, all asynchronous):** clk_sys, clk_gpgpu, clk_mem, clk_hipi
**Resets:** rst_sys_n (clk_sys, async_assert_sync_release), rst_gpgpu_n (clk_gpgpu, async_assert_sync_release), rst_mem_n (clk_mem, async_assert_sync_release), rst_hipi_n (clk_hipi, async_assert_sync_release)
**CDC crossings:** CDC-01, CDC-02, CDC-03, CDC-04, CDC-05, CDC-06, CDC-07, CDC-08, CDC-09

## 6. Coverage goals (profile-only)

| Metric | Target | Scope |
|---|---|---|
| line | >= 90% | system |
| branch | >= 80% | system |
| toggle | >= 70% | system |

Frozen GPGPU core internals EXCLUDED from denominator (`EXC-FROZEN-GPGPU-CORE`).
