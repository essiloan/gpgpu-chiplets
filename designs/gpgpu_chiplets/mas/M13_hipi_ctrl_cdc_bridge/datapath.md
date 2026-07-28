---
title: "M13 hipi_ctrl_cdc_bridge — Datapath"
module_id: M13
status: complete
revision: "mas-v5-g3-round-c3e-2026-07-12-full-bidirectional-axil-cdc"
---

# M13 hipi_ctrl_cdc_bridge — Datapath

## 1. Pipeline / latency
- Full transaction = forward request + reverse response, each a 4-phase handshake:
  - request mailbox: req_level sync (2 cycles) + dst AXI-Lite issue → M06 round-trip + ack_level sync (2 cycles).
  - response mailbox: clk_sys packs RDATA/BRESP/RRESP, req_level sync (2 cycles) + clk_hipi drives B/R + ack_level sync (2 cycles).
- Total ~14-18 cycles per AXI-Lite transaction (request + downstream + response), dominated by the two 4-phase crossings. Suitable for control traffic (doorbell / link-state polling / CSR readback) — NOT bandwidth-sensitive.
- C-05 epoch handoff: stamp at request allocation (0 cycle); check at dst on request-mailbox `req_dst_o` (1 cycle compare) and again at clk_hipi on response-mailbox delivery (1 cycle compare); drain path adds up to EpochHandoffDrainTimeoutCycles=32 cycles worst case (only on epoch change mid-flight; covers BOTH mailboxes).

## 2. Critical path
- data_hold_q read + AXI-Lite pack/unpack mux + 16-bit epoch compare (both mailboxes). <0.5 ns.

## 3. Queue/buffer ownership
- 1-entry data_hold_q in the REQUEST cbb_req_ack_sync (120-bit, src=clk_hipi).
- 1-entry data_hold_q in the RESPONSE cbb_req_ack_sync (51-bit, src=clk_sys).
- clk_hipi-side AW/W latches (`aw_latched_q`, `w_latched_q`) for the AW/W-join (single-outstanding).
- 2 × per-side epoch handoff registers (local_epoch_q[15:0], epoch_drain_count_q[5:0]) for C-05. Counter is 6-bit (holds 0..63) so the threshold 32 is representable; compare is `>=` (see FSM.md §2).

## 4. CDC FIFO params
- CBB: cbb_req_ack_sync @ cbb/rtl/cdc/cbb_req_ack_sync.sv — TWO instances.
- Real signature: `#(parameter int unsigned DataWidth=32, int unsigned SyncStages=2)`
- Ports: clk_src_i/rst_src_ni/req_src_i/data_src_i/ready_src_o/busy_src_o/ack_src_o | clk_dst_i/rst_dst_ni/req_dst_o/data_dst_o/ack_dst_i
- **REQUEST mailbox (Round C3E): DataWidth = 120**, decomposition `epoch[15:0] + is_write[0] + addr[63:0] + prot[2:0] + wdata[31:0] + wstrb[3:0]`, machine sum 16+1+64+3+32+4 = 120. clk_src_i=clk_hipi_i, clk_dst_i=clk_sys_i. WSTRB[3:0] preserved bit-for-bit (M-A). `is_write`=1 write / 0 read.
- **RESPONSE mailbox (Round C3E): DataWidth = 51**, decomposition `epoch[15:0] + is_read[0] + resp[1:0] + rdata[31:0]`, machine sum 16+1+2+32 = 51. clk_src_i=clk_sys_i, clk_dst_i=clk_hipi_i. Write response `resp=BRESP, rdata=0, is_read=0`; read response `rdata=RDATA[31:0], resp=RRESP, is_read=1`.
  > **Tombstone (Round C3E)**: the withdrawn single-mailbox `DataWidth = 107` (`AWADDR[63:0] + AWPROT[2:0] + WDATA[31:0] + WR[0] + rsv[6:0]`, sum 107) with a 1-bit-ack / 8-bit-status return is SUPERSEDED. It dropped WSTRB[3:0] (M-A) and had no RDATA[31:0] return path (H-A). Any prior `73`/`75`/`103`/`107` and the "status return 8-bit" / "no return-data path" wording are tombstones — see mas/interfaces/axi4_lite_32.yaml `_withdrawn_single_packed_word_provenance`.
- SyncStages=2 (SYS-073 >=2) for both mailboxes.
- C-05 epoch: the 16-bit epoch is carried INSIDE both payloads (request `epoch[15:0]`, response `epoch[15:0]`) and compared at the receiving side. It is NO LONGER a separate sidecar (the payloads have room; end-to-end correlation is cleaner). No raw multi-bit 2FF is used for any payload — everything goes through the CBB bundled-data hold register.

## 5. Data/control/test: control plane only (full-duplex AXI-Lite request/response + sticky events + epoch handoff).
