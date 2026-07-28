---
title: "M07 axil_ctrl_fabric_1m2s — tasks.md"
module_id: M07
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06"
---

# M07 axil_ctrl_fabric_1m2s — tasks.md

> **Round C3A (2026-07-12, RB-01)**: decode is `addr[15:12]`.
> > The prior §5 task text "addr decode (addr[31:24])" is WITHDRAWN; the new
> > decode is `addr[15:12]` per MAS §2.1.

> **Round C3C (2026-07-12, H-02)**: decode is now full — `addr[31:16]==0x4000`
> prefix + `addr[15:12]` window + `pa[63:32]==0` guard.
> > The Round C3A pure-`addr[15:12]` decode was under-decoded; aliased across
> > 64 KiB strides and out-of-aperture — H-02 Round C3C. Superseded by the
> > full-decode contract in MAS §2.1.

## 1. Ports (see MAS.md §1)
## 2. Params: AddrWidth=32, DataWidth=32, WATCHDOG_TIMEOUT=9'd256 cycles (per-slave counter `watchdog_count_q[8:0]` 9-bit, compare `>=`, saturating no-wrap — F-06 Round C3H), APERTURE_PREFIX=16'h4000, DecodeKey = `addr[31:16]==0x4000` prefix + `addr[15:12]` window (4-bit), PA_HI guard = `pa[63:32]==0` (qualified at M06 ingress; defensive at M07)
## 3. CBB instances
```systemverilog
cbb_axi_lite_register_slice #(.AddrWidth(32), .DataWidth(32))
  u_slice_s0 (.clk_i(clk_sys), .rst_ni(rst_sys_n), /* ... AXI-Lite to M08 launch_shadow_window (slave 0) */);
cbb_axi_lite_register_slice #(.AddrWidth(32), .DataWidth(32))
  u_slice_s1 (.clk_i(clk_sys), .rst_ni(rst_sys_n), /* ... AXI-Lite to M05 system_csr (slave 1) */);
// signature: cbb/rtl/interconnect/cbb_axi_lite_register_slice.sv
//   #(AddrWidth=32, DataWidth=32) — full AW/W/B/AR/R + decouple_i/idle_o/err_decoupled_o.
// Optional: cbb_skid_buffer #(.Width(/* AXI-Lite packed AW/W or B/R beat width */)) per slave for additional pipeline decoupling (F-14: real instance param stated).
```
## 4. FSM (per-slave watchdog + unmapped-DECERR combinational path; see FSM.md)
## 5. RTL: full addr decode (`prefix_ok = addr[31:16]==16'h4000` qualifier ANDed into every select; then `addr[15:12]`: 0x1→s0, {0x0,0x2,0x3,0x4}→s1, {0x5..0xF}→M07-local DECERR; prefix-mismatch OR pa[63:32]!=0 → M07-local DECERR with no slave-select; AW latched + independent-W correlated) + per-slave watchdog (`watchdog_count_q[8:0]` 9-bit up-counter, fire on `>= WATCHDOG_TIMEOUT (9'd256)`, saturating no-wrap — F-06 Round C3H) + master response mux.
## 6. What NOT to modify: CBBs (slice is read-only; instantiate only), rtl/gpgpu, rtl/dram. Do NOT re-introduce `addr[31:24]`-only decode (withdrawn, RB-01) NOR the pure-`addr[15:12]`-only decode (withdrawn, H-02 Round C3C — must be prefix-qualified). Do NOT generate BRESP for a routed DOORBELL — that BRESP belongs to M08 (RB-01 single owner).
## 7. Files to emit: `rtl/control/axil_ctrl_fabric_1m2s.sv`; update `rtl/file_list.f`.

## 8. C3G H-01.A deltas (do NOT revert prior content)
- New first-fault producer leg bundle to M05 via **LEG_CTRL** (clk_sys same-domain):
  `m07_first_fault_valid_o` + `{code[7:0], reqid[7:0], addr[63:0], syndrome[31:0]}`,
  hold-until-ack. Instantiation:
```systemverilog
  // C3G H-01.A: first-fault producer leg (LEG_CTRL, clk_sys same-domain)
  .m07_first_fault_valid_o,
  .m07_first_fault_code_o(m07_first_fault_code_o[7:0]),      // 0x67 CTRL_FABRIC_WATCHDOG
  .m07_first_fault_reqid_o(m07_first_fault_reqid_o[7:0]),    // 0xF7 (or timed-out AXI ID)
  .m07_first_fault_addr_o(m07_first_fault_addr_o[63:0]),
  .m07_first_fault_syndrome_o(m07_first_fault_syndrome_o[31:0])   // {slave_id, watchdog_timeout_o[1:0], ...}
```
- Code owned: `0x67` CTRL_FABRIC_WATCHDOG (from `watchdog_timeout_o`; distinct from
  M08 launch watchdog `0x62`). Non-txn reqid `0xF7` ctrl_drain; syndrome carries the
  offending slave id.
- `watchdog_timeout_o[1:0]` remains as the local per-slave timeout indication; the
  first-fault *record fields* now flow through the bundle.
- New assertion `assert_m07_first_fault_payload_hold_until_ack` (verification.md §1).

## 9. C3H F-06 deltas (per-slave watchdog width/compare/no-wrap — do NOT revert prior content)
- The per-slave AXI-Lite response watchdog counter is `watchdog_count_q[8:0]` —
  **9-bit, declared width** (was implicitly an undeclared/natural width with a
  `watchdog_count==256` compare — a dead escape, since an 8-bit `[7:0]` counter
  maxes at 255 and can never equal the power-of-two threshold 256).
- Timeout compare is `watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256)` (`>=`, NOT
  `==`), saturating/no-wrap. This is the same `count[N:0] >= THRESHOLD` hardening
  applied to M10 (`>=1024`) and M13/M16 (`[5:0]`/`>=6'd32`).
- New assertions `assert_m07_watchdog_no_wrap` + `assert_m07_watchdog_fires_at_256`
  (verification.md §1 / FSM.md §4). The old bounded assertion
  `assert_m07_watchdog_bounded_3` is retained.
- No new port, no new fault_code (still `0x67 CTRL_FABRIC_WATCHDOG`), no interface
  change — width/compare hardening only.

## 10. C3I F-03 deltas (event_epoch input port — do NOT revert prior content)
- ADD input port `current_epoch_i[15:0]` (clk_sys, rst_sys_n, from the M02 epoch bus;
  MAS.md §1). This is the REAL source M07 stamps into `m07_first_fault_event_epoch_o`
  at fault detection — the prior text referenced `current_epoch_i[15:0]` but the port
  table had no such input row (F-03/F-06 defect). Instantiation:
```systemverilog
  .current_epoch_i(current_epoch_i[15:0]),                    // C3I F-03: clk_sys system current_epoch (M02 bus)
  .m07_first_fault_event_epoch_o(m07_first_fault_event_epoch_o[15:0]),  // stamped from current_epoch_i at capture
  .m07_first_fault_ack_i(m07_first_fault_ack_i)               // LEG_CTRL same-domain hold-until-ack
```
- `m07_first_fault_event_epoch_o` stamps `current_epoch_i` ATOMICALLY at the
  fault-detection cycle; held stable until `m07_first_fault_ack_i` (no back-fill).
- New assertion `assert_m07_first_fault_event_epoch_stamped_at_capture` (verification.md §1).
