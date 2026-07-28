---
title: "M12 hipi_mem_cdc_bridge — tasks.md (Option A FROZEN 2026-07-11; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
status: complete
revision: "mas-v6-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M12 hipi_mem_cdc_bridge — tasks.md

## 1. Ports (signal-level; see MAS.md §1; NO s_axi_*/m_axi_* wildcards)
The full per-signal port list (name/dir/width/clock/required/sideband) is
`mas/interfaces/axi4_1024_project.yaml §5 signal_manifest`. M12 instantiates
that profile twice: once as the `s_axi_*` slave bundle in clk_hipi, once as
the `m_axi_*` master bundle in clk_mem. Each of AW/W/B/AR/R carries the
25-bit sideband (requester_tag 5 + aperture_id 3 + poison 1 + epoch 16).
HIPI bulk requester_tag pool = 0x10..0x17.
**RVC-02 outputs**: the drain counter is a MODULE-INTERNAL signal
(`epoch_drain_count_q[15:0]`; saturates at 1088 on EPOCH_FATAL entry) — the
former `epoch_drain_count_o` port and `reset_epoch_o` port were TOMBSTONED C3M
(no M05 sink; not chip-top ports). Only `epoch_handoff_fatal_o`
(drain-timeout/epoch-mismatch FATAL; latched until cold POR) leaves the module,
reaching M05 via the first-fault leg (CDC-05).
**C3H F-05 DUAL-DOMAIN first-fault payload legs** (supersedes the C3G single bundle): TWO independent per-domain bundles.
- **hipi side** (clk_hipi → LEG_HIPI via the dedicated `u_ff_cdc_hipi` req/ack, NOT the M13 data mailbox): `m12_first_fault_valid_hipi_o`, `m12_first_fault_code_hipi_o[7:0]`=`0x35`, `m12_first_fault_reqid_hipi_o[7:0]`=`0xF5`, `m12_first_fault_addr_hipi_o[63:0]`=0, `m12_first_fault_syndrome_hipi_o[31:0]` (side=0), `m12_first_fault_event_epoch_hipi_o[15:0]`=`current_epoch_hipi_i` at capture, `m12_first_fault_ack_hipi_i`.
- **mem side** (clk_mem → LEG_MEM via CDC-05): `m12_first_fault_valid_mem_o`, `..._code_mem_o`=`0x35`, `..._reqid_mem_o`=`0xF5`, `..._addr_mem_o`=0, `..._syndrome_mem_o` (side=1), `m12_first_fault_event_epoch_mem_o[15:0]`=`current_epoch_mem_i` at capture, `m12_first_fault_ack_mem_i`.
Each side's FSM drives ONLY its own bundle; NO scalar spans two domains. 168-bit envelope frozen atomically at that side's fault detection, held until that side's ack. Bind `assert_m12_first_fault_payload_hold_until_ack_hipi`, `..._mem`, `assert_m12_first_fault_no_bundle_spans_two_domains`, and `assert_m12_first_fault_hipi_escape_independent_of_m13_mailbox` (F-07). See MAS.md §6.

## 2. Params (Option A FROZEN; WIDTHS recomputed 2026-07-12 from mas/interfaces/axi4_1024_project.yaml against the 25-bit sideband; depth basis corrected 2026-07-12, values unchanged; drain timeout RVC-02 2026-07-12)
- HIPI_BULK_OS = 8 (SYS-047)
- HIPI_BULK_MAX_AXI_BEATS = 16 (SYS-230)
- Per-channel Width/Depth: AW 126/16, W 1178/128, B 35/16, AR 126/16, R 1060/128
- SyncStages = 2
- NO admission_credit_shaper (Option B WITHDRAWN)
- Depth basis: W/R 128 = exactly the worst-case live beat count (8 OS × 16); AW/B/AR 16 = conservative pow2 capacity with margin over the 8-token bound. Gray-sync latency is NOT a storage token (corrected 2026-07-12).
- **RVC-02**: `M12_DRAIN_TIMEOUT_CYCLES = 1088` (per-side; Round C3D H-03 = 1055 modeled worst case [1024 + 23 + 4 + 4; see FSM.md §2.2; the +23 RESPONSE_EGRESS_SERIALIZATION serial B/R egress term that the withdrawn Round C3B `1032` omitted; withdrawn Round C1 128×58+4=7428 was dimensionally wrong; superseded Round C3C `1056` was a 1-cycle round-up; M12=M09, both drain into the same M10 scoreboard] + 33 implementation margin, the depth-128 W/R FIFOs do NOT dominate because the M10 scoreboard caps outstanding at 24 draining in parallel; see FSM.md §2.2). NOT copied from M09 or M13 (32).

## 3. CBB instances (Option A — FROZEN; widths recomputed 2026-07-12 against the 25-bit sideband)
```systemverilog
// AW channel — 126-bit (101 AXI std + 25 sideband: requester_tag 5 + aperture_id 3 + poison 1 + epoch 16)
cbb_async_fifo_gray #(.Width(126),  .Depth(16),  .SyncStages(2)) u_cdc_aw (...);
// W channel — 1178-bit (1153 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(1178), .Depth(128), .SyncStages(2)) u_cdc_w  (...);
// B channel — 35-bit (10 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(35),   .Depth(16),  .SyncStages(2)) u_cdc_b  (...);
// AR channel — 126-bit (101 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(126),  .Depth(16),  .SyncStages(2)) u_cdc_ar (...);
// R channel — 1060-bit (1035 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(1060), .Depth(128), .SyncStages(2)) u_cdc_r  (...);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_async_fifo_gray
//   #(parameter int Width=64, int Depth=4, int SyncStages=2)
//   ports: clk_w_i/rst_w_ni/w_valid_i/w_ready_o/w_data_i | clk_r_i/rst_r_ni/r_valid_o/r_ready_i/r_data_o
//   Depth invariant: power-of-2 (asserted). Gray-pointer 2-stage sync (latency only, NOT storage).
```
Each `{s,m}_axi_<ch>_pack` is the concatenation {AXI4 std fields, requester_tag, aperture_id, poison, epoch}. Pack on the source side; unpack + epoch_check on the destination side.

## 4. FSM (reset_epoch_handoff + epoch_check; see FSM.md)
- reset_epoch_handoff (RVC-02): per-side FSM with states SRC_RESET / EPOCH_OK / EPOCH_DRAIN / EPOCH_FATAL. DRAIN bounded by `M12_DRAIN_TIMEOUT_CYCLES = 1088` (the M10 scoreboard single-slot lifetime + serial B/R egress dominate, NOT the depth-128 W/R FIFOs); timeout -> poison in-flight + stale-drop remaining + EPOCH_FATAL (cold-POR-only exit). See FSM.md §2.
- epoch_check: combinational compare of stamped epoch[15:0] in the CDC payload vs destination-side current_epoch; MISMATCH => drop + fatal + first-fault latch (distinct from drain-timeout fatal; the first-fault cause field distinguishes them).

## 5. RTL: 5 channel-pack/unpack + 5 FIFO instances + reset_epoch_handoff FSM (bounded DRAIN + FATAL arc, RVC-02) + epoch_check (drop+fatal+first-fault) + current_epoch cross-domain forward (Gray-sync 2-stage, both directions, MODULE-INTERNAL) + module-internal `epoch_drain_count_q[15:0]` drain counter (reset_epoch/drain-count are NOT top-level ports — tombstoned C3M) + `epoch_handoff_fatal_o` (the only fatal output, reaching M05 via the first-fault leg) + **C3H F-05 DUAL-DOMAIN first-fault payload legs** (hipi side: `m12_first_fault_{valid,code,reqid,addr,syndrome,event_epoch}_hipi_o` + `_ack_hipi_i`, clk_hipi→LEG_HIPI via dedicated `u_ff_cdc_hipi` [F-07: NOT the M13 data mailbox]; mem side: `..._mem_o` + `_ack_mem_i`, clk_mem→LEG_MEM/CDC-05; each side's FSM drives its own bundle, no cross-domain scalar; 168-bit envelope frozen atomically + held until per-side ack). NO credit shaper.

## 6. bb-rtl-coder policy for M12
- Option A is FROZEN. Emit concrete RTL (not parameterized) with the 5 instances above. No `ifdef OPTION_B`.

## 7. What NOT to modify: CBBs, rtl/gpgpu, rtl/dram.

## 8. Files to emit: `rtl/cdc/hipi_mem_cdc_bridge.sv`; update `rtl/file_list.f`.

## 9. Status
M12 CDC FIFO depth is FROZEN Option A 2026-07-11 (CDC-03 closed; depth-basis corrected 2026-07-12 G3 Directed Fix Round A — VALUES unchanged; drain timeout bounded 2026-07-12 G3 Round C1 RVC-02). See arch_spec/SYS/clock_reset_crossing_matrix.yaml CDC-03.escalate_user_resolution + OI-CLK-003.frozen_decision_2026_07_11 + OI-HIPI-002.frozen_profile_2026_07_11. NO LONGER BLOCKED.
