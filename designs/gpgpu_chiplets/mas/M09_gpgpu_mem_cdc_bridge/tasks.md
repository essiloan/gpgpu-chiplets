---
title: "M09 gpgpu_mem_cdc_bridge — tasks.md"
module_id: M09
status: complete
revision: "mas-v5-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
---

# M09 gpgpu_mem_cdc_bridge — tasks.md

## 1. Ports (signal-level; see MAS.md §1; NO s_axi_*/m_axi_* wildcards)
The full per-signal port list (name/dir/width/clock/required/sideband) is
`mas/interfaces/axi4_1024_project.yaml §5 signal_manifest`. M09 instantiates
that profile twice: once as the `s_axi_*` slave bundle in clk_gpgpu, once as
the `m_axi_*` master bundle in clk_mem. Each of AW/W/B/AR/R carries the
25-bit sideband (requester_tag 5 + aperture_id 3 + poison 1 + epoch 16).
**RVC-01 outputs**: the drain counter is a MODULE-INTERNAL signal
(`epoch_drain_count_q[15:0]`; saturates at 1088 on EPOCH_FATAL entry) — the
former `epoch_drain_count_o` port and `reset_epoch_o` port were TOMBSTONED C3M
(no M05 sink; not chip-top ports). Only `epoch_handoff_fatal_o`
(drain-timeout/epoch-mismatch FATAL; latched until cold POR) leaves the module,
reaching M05 via the first-fault leg (CDC-05).
**C3H F-05 DUAL-DOMAIN first-fault payload legs** (supersedes the C3G single bundle): TWO independent per-domain bundles.
- **gpgpu side** (clk_gpgpu → LEG_GPGPU, req/ack hold-until-ack clk_gpgpu→clk_sys): `m09_first_fault_valid_gpgpu_o`, `m09_first_fault_code_gpgpu_o[7:0]`=`0x35`, `m09_first_fault_reqid_gpgpu_o[7:0]`=`0xF5`, `m09_first_fault_addr_gpgpu_o[63:0]`=0, `m09_first_fault_syndrome_gpgpu_o[31:0]` (side=0), `m09_first_fault_event_epoch_gpgpu_o[15:0]`=`current_epoch_gpgpu_i` at capture, `m09_first_fault_ack_gpgpu_i`.
- **mem side** (clk_mem → LEG_MEM via CDC-05): `m09_first_fault_valid_mem_o`, `..._code_mem_o`=`0x35`, `..._reqid_mem_o`=`0xF5`, `..._addr_mem_o`=0, `..._syndrome_mem_o` (side=1), `m09_first_fault_event_epoch_mem_o[15:0]`=`current_epoch_mem_i` at capture, `m09_first_fault_ack_mem_i`.
Each side's FSM drives ONLY its own bundle; NO scalar spans two domains. 168-bit envelope frozen atomically at that side's fault detection, held until that side's ack. Bind `assert_m09_first_fault_payload_hold_until_ack_gpgpu`, `..._mem`, and `assert_m09_first_fault_no_bundle_spans_two_domains`. See MAS.md §5.

## 2. Params (per-channel; CDC-02 depth = conservative capacity 32; WIDTHS RECOMPUTED 2026-07-12 from mas/interfaces/axi4_1024_project.yaml against the 25-bit sideband)
- Depth basis: conservative pow2 capacity with margin over the 16-token bound (16 OS × 1 beat). Gray-sync latency is NOT a storage token (corrected 2026-07-12).
- **RVC-01**: `M09_DRAIN_TIMEOUT_CYCLES = 1088` (per-side; Round C3D H-03 = 1055 modeled worst case [1024 + 23 + 4 + 4; the +23 RESPONSE_EGRESS_SERIALIZATION serial B/R egress term that the withdrawn Round C3B `1032` omitted; withdrawn Round C1 32×58+4=1860 was dimensionally wrong; superseded Round C3C `1056` was a 1-cycle round-up with unpinned margin] + 33 implementation margin; see FSM.md §2.2). NOT copied from M13.

## 3. CBB instances (5 × cbb_async_fifo_gray, PascalCase params)
```systemverilog
// AW channel — 126-bit (101 AXI std + 25 sideband: requester_tag 5 + aperture_id 3 + poison 1 + epoch 16)
cbb_async_fifo_gray #(.Width(126),  .Depth(32), .SyncStages(2))
  u_cdc_aw (.clk_w_i(clk_gpgpu_i), .rst_w_ni(rst_gpgpu_ni),
            .clk_r_i(clk_mem_i),   .rst_r_ni(rst_mem_ni),
            .w_valid_i(s_axi_aw_valid), .w_ready_o(s_axi_aw_ready), .w_data_i(s_axi_aw_pack),
            .r_valid_o(m_axi_aw_valid), .r_ready_i(m_axi_aw_ready), .r_data_o(m_axi_aw_pack));
// W channel — 1178-bit (1153 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(1178), .Depth(32), .SyncStages(2)) u_cdc_w (...);
// B channel — 35-bit (10 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(35),   .Depth(32), .SyncStages(2)) u_cdc_b (...);
// AR channel — 126-bit (101 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(126),  .Depth(32), .SyncStages(2)) u_cdc_ar (...);
// R channel — 1060-bit (1035 AXI std + 25 sideband)
cbb_async_fifo_gray #(.Width(1060), .Depth(32), .SyncStages(2)) u_cdc_r (...);
// signature: cbb/rtl/gpgpu_chiplets_cbb.sv cbb_async_fifo_gray
//   #(parameter int Width=64, int Depth=4, int SyncStages=2)
//   ports: clk_w_i/rst_w_ni/w_valid_i/w_ready_o/w_data_i | clk_r_i/rst_r_ni/r_valid_o/r_ready_i/r_data_o
//   Depth invariant: power-of-2 (asserted). Gray-pointer 2-stage sync (latency only, NOT storage).
```
Each `{s,m}_axi_<ch>_pack` is the concatenation {AXI4 std fields, requester_tag, aperture_id, poison, epoch}. Pack on the source side; unpack + epoch_check on the destination side.

## 4. FSM (reset_epoch_handoff + epoch_check; see FSM.md)
- reset_epoch_handoff (RVC-01): per-side FSM with states SRC_RESET / EPOCH_OK / EPOCH_DRAIN / EPOCH_FATAL. DRAIN bounded by `M09_DRAIN_TIMEOUT_CYCLES = 1088`; timeout -> poison in-flight + stale-drop remaining + EPOCH_FATAL (cold-POR-only exit). See FSM.md §2.
- epoch_check: combinational compare of stamped epoch[15:0] in the CDC payload vs destination-side current_epoch; MISMATCH => drop + fatal + first-fault latch (distinct from drain-timeout fatal; the first-fault cause field distinguishes them).

## 5. RTL: 5 channel-pack/unpack + 5 FIFO instances + reset_epoch_handoff FSM (bounded DRAIN + FATAL arc, RVC-01) + epoch_check (drop+fatal+first-fault) + current_epoch cross-domain forward (Gray-sync 2-stage, both directions, MODULE-INTERNAL) + module-internal `epoch_drain_count_q[15:0]` drain counter (reset_epoch/drain-count are NOT top-level ports — tombstoned C3M) + `epoch_handoff_fatal_o` (the only fatal output, reaching M05 via the first-fault leg) + **C3H F-05 DUAL-DOMAIN first-fault payload legs** (gpgpu side: `m09_first_fault_{valid,code,reqid,addr,syndrome,event_epoch}_gpgpu_o` + `_ack_gpgpu_i`, clk_gpgpu→LEG_GPGPU; mem side: `..._mem_o` + `_ack_mem_i`, clk_mem→LEG_MEM/CDC-05; each side's FSM drives its own bundle, no cross-domain scalar; 168-bit envelope frozen atomically + held until per-side ack).

## 6. What NOT to modify: CBBs (FIFO is read-only; instantiate only), rtl/gpgpu, rtl/dram.

## 7. Files to emit: `rtl/cdc/gpgpu_mem_cdc_bridge.sv`; update `rtl/file_list.f`.
