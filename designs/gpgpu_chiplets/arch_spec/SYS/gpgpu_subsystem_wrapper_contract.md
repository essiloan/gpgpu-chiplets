---
title: "gpgpu_subsystem_wrapper Contract (M08; frozen GPU + adapter shell)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §GPGPU subsystem 规范, §GPGPU RTL reuse and wrapper contract, §Baseline source/ID 与 transaction invariant"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-021, SYS-027, SYS-028, SYS-046, SYS-070"
owning_sys_ids: [SYS-021, SYS-027, SYS-028, SYS-046, SYS-070]
owner_role: gpgpu_integration_owner
verification_method:
  - "CSR/field-packing assertions: doorbell → io_host_req fields match"
  - "host command smoke tests: SUBMIT_ONE_KERNEL / POLL_COMPLETION / READ_FAULT / RESET_OR_DRAIN / ICACHE_INVALIDATE"
  - "random source/backpressure test on memory adapter"
  - "reset-with-outstanding test: stale response detection"
implementation_status: authoritative
evidence_status: architecture-target
---

# gpgpu_subsystem_wrapper Contract (M08)

## 1. Role and instance

`gpgpu_subsystem_wrapper` (M08) is the sole compute integration module. It instantiates the frozen `GPU` (287 modules, `rtl/gpgpu/**`) as an inner instance and exposes AXI4-Lite (control side) + AXI4 (memory side) + status/perf/debug to the rest of the logic die. `GPU` is NEVER promoted to system top and NEVER renamed.

## 2. Internal composition

```text
gpgpu_subsystem_wrapper (clk_gpgpu)
  ├── gpgpu_cmd_csr_adapter        AXI4-Lite slave → GPU.io_host_req/rsp (field packer)
  ├── gpgpu_tl_to_axi_mem_adapter  GPU.io_out_a_0/io_out_d_0 ↔ AXI4 master (1024-bit)
  ├── gpgpu_status_perf_adapter    io_inst_cnt_0/1, io_cycle_cnt, io_icache_invalidate, halt/drain/watchdog
  ├── source_id_remap_scoreboard   16-entry; 16-bit raw source preservation; AXI ID 0x00..0x0F
  └── GPU                          frozen inner instance
```

## 3. Command/CSR adapter (SYS-027)

- Slave interface: AXI4-Lite 32-bit data, 64-bit address (slave of `axil_ctrl_fabric_1m2s`).
- Maps versioned shadow launch descriptor + atomic doorbell + completion/first-fault record to `GPU.io_host_req` field packing.
- `kernel_asid`/`asid` fixed to single static context tag = 0; no translation.
- Minimal command set: `SUBMIT_ONE_KERNEL`, `POLL_COMPLETION`, `READ_FAULT`, `RESET_OR_DRAIN`, `ICACHE_INVALIDATE`.
- Host_req fields packed: wg_id, num_wf, wf_size, start_pc, kernel_asid(=0), kernel_size_3d_0/1/2, csr_knl, vgpr/sgpr/lds/pds/gds sizes and base addresses.

## 4. TL→AXI memory adapter (SYS-028, SYS-046)

| Item | Value |
|---|---|
| AXI shape | DATA_WIDTH=1024, ADDR_WIDTH=64, ID_WIDTH=8 |
| Outstanding budget | MAX_GPGPU_OUTSTANDING=16 (wrapper architecture parameter; does not modify GPU core) |
| AXI IDs | `0x00..0x0F` only |
| Address mapping | 32-bit GPU DPA via static `gpgpu_mem_window_base[63:32]` extension to 64-bit system PA |
| Transfer policy | one 128-byte AXI beat per accepted raw request; ARLEN/AWLEN=0; WLAST=1 |
| Strobe mapping | raw 128-bit mask → WSTRB directly |
| Error mapping | unsupported opcode/size/alignment, decode error, AXI SLVERR/DECERR → deterministic raw error/poison + first-fault |
| Source preservation | full 16-bit raw source held in scoreboard until terminal R-last/B; no truncation, alias, or reuse |

## 5. Outstanding budget and ordering

- 16-entry scoreboard; full → backpressure (stop accepting new raw request via ready).
- Per-allocated AXI ID: at most one transaction in flight; ID not reused before terminal `RVALID/RLAST` or `BVALID`.
- No cross-ID reorder; ordering domain = per-allocated-ID.

## 6. Status/perf adapter

Exposes `io_inst_cnt_0[31:0]`, `io_inst_cnt_1[31:0]`, `io_cycle_cnt[19:0]` (input to wrapper), `io_icache_invalidate` (input to wrapper), halt/drain/watchdog hooks. Aggregates to system CSR + perf counters (M05).

## 7. Reset/recovery (SYS-015)

- Before reset: stop new allocation; drain in-flight; on timeout cancel/poison all valid entries; clear table; only then re-open data plane.
- Late responses after reset must be flagged stale/fatal (reset_epoch mismatch).
- `rst_gpgpu_n` must not clear DRAM/host-owned data; only the GPGPU wrapper/core domain.

## 8. Prohibited

- Promoting `GPU` to system top.
- Renaming `GPU` and regenerating core hierarchy.
- Cross-ID aggressive reordering, write-combine, read-modify-write, burst aggregation (evidence-gated optimization only).
- Modifying any file under `rtl/gpgpu/**` core internals (SYS-031).
