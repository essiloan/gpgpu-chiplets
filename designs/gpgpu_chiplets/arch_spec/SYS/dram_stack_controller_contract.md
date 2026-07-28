---
title: "dram_stack_controller Contract (M14; AXI slave + scheduler + RAS + DFT shell)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-fix-round-c1-2026-07-12-8w-capacity-contract"
parent_authority: "memory_subsystem_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §Controller、base die 与 data-die 职责, §Behavioral timing"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-024, SYS-029, SYS-030, SYS-061, SYS-062, SYS-063"
owning_sys_ids: [SYS-024, SYS-029, SYS-030, SYS-061, SYS-062, SYS-063]
owner_role: memory_architect
verification_method:
  - "AXI slave protocol assertions"
  - "32-context scheduler stress + starvation bound test"
  - "layer/bank/row/column decode bijection test"
  - "refresh collision + ECC injection + scrub + spare-row remap regression"
  - "thermal throttle + emergency drain test"
  - "reset-with-outstanding test"
  - "8W-capacity backpressure + 9th-AW stall + no-completion-lost test (RVB-01)"
implementation_status: authoritative
evidence_status: architecture-target
---

# dram_stack_controller Contract (M14)

## 1. Role

M14 `dram_stack_controller` is the ASAP7-synthesizable logic-die protocol owner. It is the sole AXI slave of `axi_mem_fabric_2m1s` and the sole initiator of the project-defined wide-TSV native interface to the DRAM stack blackbox. Blackbox never directly sees host/HIPI/AXI/GPGPU commands.

## 2. AXI slave interface

| Property | Value |
|---|---|
| Protocol | AXI4 |
| Data width | 1024 bit |
| Address width | 64 bit (system PA; subtract DRAM_BASE, out-of-range → DECERR + first-fault) |
| ID width | 8 bit |
| Outstanding (contexts) | 32 total / 24 read / 8 write |
| Max burst | 16 beats (2 KiB); INCR only; no cross 4 KiB / aperture / ownership boundary |
| Strobe | WSTRB[127:0] (128-byte mask) |
| Error response | SLVERR on poison/uncorrectable; DECERR on decode violation |
| **AW backpressure (RVB-01)** | **At 8 occupied W contexts, `s_axi_awready=0` is asserted (legal AXI backpressure; M10's up-to-24-concurrent-AW cap is clamped at the M14 boundary to the 8W-pending-tag-table depth). No 9th-AW acceptance until a W context frees on the next B_EMIT. Bounded by WR_RSP_TIMEOUT_CYCLES=4096 per context → deadlock-free.** |

## 3. Internal composition

- AXI accept/order/ID + 32-context scheduler (24 read / 8 write).
- Layer/bank-group/bank/row/column decoder per `dram_stack_geometry_and_address_map.yaml`.
- Open-row tracker + bounded starvation override (age counter).
- Refresh scheduler (per-layer staggered; refresh overdue/forced/collision injectable).
- ECC engine: SECDED per 128-bit slice; 9 check bits/slice; correctable counter + uncorrectable poison.
- Scrub: idle-priority background; shared first-fault taxonomy.
- Spare-row repair: 2/bank; BIRA→BISR load at init; modeled only.
- Thermal policy: temp_warn → issue-rate throttle; temp_crit → stop new allocation + drain/poison; management/JTAG stay readable.
- Stack-test and JTAG/IJTAG instrument ports.
- First-fault record + counters readable via CSR.

## 4. Wide-TSV native master interface (to M15 blackbox)

```text
cmd/tag/status (per-beat context)
wdata[1023:0]
wmask[127:0]
rdata[1023:0]
ecc_status[15:0]   # per-slice ECC status
```

Project-defined logical boundary. Physical lane realization is package-gated (OI-PKG-001..010).

## 5. Behavioral timing (500 MHz model; SYS-062)

| Item | Cycles | Modeled ns |
|---|---|---|
| read row hit | 24 | 48 |
| read row miss | 48 | 96 |
| write commit | 20 | 40 |
| R/W turnaround | 4 | 8 |
| refresh interval/layer | 3900 | 7800 |
| refresh block | 32 | 64 |
| idle scrub interval | 4096 | 8192 |

NOT product DRAM timing (no tRCD/tCL/retention claim).

## 6. RAS / repair (SYS-010, SYS-059)

See `memory_subsystem_contract.md §6` and `dram_timing_refresh_ras_model.yaml`.

## 7. Reset/recovery (SYS-015)

- Stop new allocation → drain → timeout cancel/poison → clear context table.
- Late responses after reset_epoch increment = stale/fatal.
- `rst_mem_n` assertion must isolate GPGPU/HIPI memory masters (they see DECERR/backpressure, not hung bus).

## 8. Synthesis boundary (SYS-063)

Only the logic-die controller + digital ECC/RAS/DFT shells enter ASAP7 synthesis. Storage/TSV/package = blackbox.

## 9. Blackbox access (SYS-029)

The controller is the ONLY synthesizable path to the blackbox. Backdoor preload/dump is testbench-only and never a host ABI or synthesizable feature.

## 10. 8W-capacity contract (RVB-01 G3 Round C1 2026-07-12)

The M14 write-completion pending-tag table has depth 8 (one entry per in-flight W context). M10 (axi_mem_fabric_2m1s) may issue up to 24 concurrent AW into the same slave, but M14 accepts at most 8 concurrent AW into its W pool.

**FROZEN contract:**
- When `w_pending_count == 8` (all 8 W contexts occupied), M14 asserts `s_axi_awready = 0`. This is legal AXI4 backpressure (AWVALID/READY may be deasserted at any time per the AXI spec). M14 does NOT accept a 9th AW.
- Each accepted AW has a finite path bounded by `WR_RSP_TIMEOUT_CYCLES = 4096` (write-completion watchdog; §5). Therefore every occupied W context eventually frees (either by matching `wr_rsp` → B_EMIT, or by wr_rsp_timeout → first_fault + W-context reclamation), so the 8W-full backpressure is bounded and CANNOT deadlock.
- The 9th-AW stall at M14 propagates back through M10 to the GPGPU/HIPI memory masters as legal AXI backpressure. Per SYS-021/031, backpressuring the masters is NOT a frozen-core modification (the cores are not rearchitected — they simply wait on AWREADY).
- Every accepted AW gets exactly one `wr_rsp` by tag (wr_rsp_tag ↔ AXI BID one-to-one). No completion is lost, duplicated, or synthesized speculatively.

**REQ / evidence:**
- REQ-M14-F08 (SYS-021/031/024) — 8W-capacity contract.
- Assertions: `assert_m14_awready_low_at_8w_full_20`, `assert_m14_no_completion_lost_21`, `assert_m14_tag_b_one_to_one_22`, `assert_m14_8w_backpressure_deadlock_free_23`.
- Directed test: `m14_8w_full_backpressure_and_9th_aw_stall` (drive 8 concurrent AW+W bursts; verify awready=0 held; drive 9th AW → stalls; let one complete → awready re-asserts; verify exactly 9 B beats one-to-one by tag).
- Formal: prove `w_pending_count ≤ 8`; prove `s_axi_awready==0` at `w_pending_count==8`; prove bounded liveness (w_pending_count returns below 8 within `8 × WR_RSP_TIMEOUT_CYCLES`); prove tag one-to-one.
- Telemetry (CSR via CDC-05): `w_pending_count[3:0]`, `s_axi_awready_stall_at_8w` status bit, per-tag wr_rsp pending bit-vector.
