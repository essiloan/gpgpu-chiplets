---
title: "M09 gpgpu_mem_cdc_bridge — MAS"
module_id: M09
module_name: gpgpu_mem_cdc_bridge
clock_domain: clk_gpgpu ↔ clk_mem (CDC-02)
status: complete
revision: "mas-v6-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
parent_authority: "../../arch_spec/SYS/clock_reset_crossing_matrix.yaml CDC-02, ../../mas/interfaces/axi4_1024_project.yaml"
---

# M09 gpgpu_mem_cdc_bridge — MAS

Channel-complete dual-clock AXI CDC bridge between clk_gpgpu (M08 master) and clk_mem (M10 fabric). 5 independent cbb_async_fifo_gray instances, one per AXI channel. Depth=32 per channel — a **conservative capacity choice** (pow2 with margin over the 16-token bound); the prior "16×1+2 Gray-skew = 18 → pow2 32" hard-lower-bound derivation was WITHDRAWN 2026-07-12 (Gray-sync latency is not a storage token).

> **REVISED 2026-07-12 (G3 Directed Fix Round A)**:
> (1) **C-01 sideband widen**: the project sideband is widened from 8 bits
>     (source_tag 4 + aperture_id 3 + poison 1) to the FROZEN 25-bit set
>     (requester_tag 5 + aperture_id 3 + poison 1 + epoch 16). Per-channel packed
>     WIDTHS recomputed: prior {AW/AR=109, W=1161, B=18, R=1043} (8b sideband)
>     SUPERSEDED by {AW/AR=126, W=1178, B=35, R=1060} (25b sideband).
>     `requester_tag` rides ALONGSIDE the standard AXI ID for attribution; it does
>     NOT replace AXI ID routing.
> (2) **CDC depth correction (H-01)**: depth 32 restated as conservative capacity,
>     not a hard "+2 Gray-skew" lower bound.
> (3) **Epoch on CDC payloads (C-09 share)**: `epoch[15:0]` carried in both
>     directions of every CDC FIFO payload; mismatch => drop + fatal + first-fault.
> (4) **Wildcard purge (H-02 share)**: port-table wildcards `s_axi_*` / `m_axi_*`
>     replaced with signal-level references to `mas/interfaces/axi4_1024_project.yaml`.

## 1. Port table (signal-level; NO wildcards)

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_gpgpu_i, rst_gpgpu_ni | in | 1+1 | clk_gpgpu | rst_gpgpu_n | M02 | src side |
| clk_mem_i, rst_mem_ni | in | 1+1 | clk_mem | rst_mem_n | M02 | dst side |
| s_axi_awid/awaddr/awlen/awsize/awburst/awlock/awcache/awprot/awqos/awregion | in | 8/64/8/3/2/1/4/3/4/4 | clk_gpgpu | rst_gpgpu_n | M08 | AW channel AXI4 std fields (see mas/interfaces/axi4_1024_project.yaml §5 AW) |
| s_axi_awvalid/awready | in/out | 1/1 | clk_gpgpu | rst_gpgpu_n | M08 | AW handshake (fifo_packed: false) |
| s_axi_aw_requester_tag/aw_aperture_id/aw_poison/aw_epoch | in | 5/3/1/16 | clk_gpgpu | rst_gpgpu_n | M08 | AW 25-bit sideband (see manifest §5 AW) |
| s_axi_wdata/wstrb/wlast | in | 1024/128/1 | clk_gpgpu | rst_gpgpu_n | M08 | W channel AXI4 std |
| s_axi_wvalid/wready | in/out | 1/1 | clk_gpgpu | rst_gpgpu_n | M08 | W handshake |
| s_axi_w_requester_tag/w_aperture_id/w_poison/w_epoch | in | 5/3/1/16 | clk_gpgpu | rst_gpgpu_n | M08 | W 25-bit sideband |
| s_axi_bid/bresp; bvalid/bready | out/in | 8/2; 1/1 | clk_gpgpu | rst_gpgpu_n | M10 (return) | B channel AXI4 std + handshake |
| s_axi_b_requester_tag/b_aperture_id/b_poison/b_epoch | out | 5/3/1/16 | clk_gpgpu | rst_gpgpu_n | M10 (return) | B 25-bit sideband (slave→master dir) |
| s_axi_arid/araddr/arlen/arsize/arburst/arlock/arcache/arprot/arqos/arregion | in | 8/64/8/3/2/1/4/3/4/4 | clk_gpgpu | rst_gpgpu_n | M08 | AR channel AXI4 std |
| s_axi_arvalid/arready | in/out | 1/1 | clk_gpgpu | rst_gpgpu_n | M08 | AR handshake |
| s_axi_ar_requester_tag/ar_aperture_id/ar_poison/ar_epoch | in | 5/3/1/16 | clk_gpgpu | rst_gpgpu_n | M08 | AR 25-bit sideband |
| s_axi_rdata/rid/rresp/rlast; rvalid/rready | out/in | 1024/8/2/1; 1/1 | clk_gpgpu | rst_gpgpu_n | M10 (return) | R channel AXI4 std + handshake |
| s_axi_r_requester_tag/r_aperture_id/r_poison/r_epoch | out | 5/3/1/16 | clk_gpgpu | rst_gpgpu_n | M10 (return) | R 25-bit sideband (slave→master dir) |
| m_axi (master bundle, clk_mem side) | out/in | per manifest | clk_mem | rst_mem_n | M10 | master-side mirror of the slave port: one concrete signal per AXI4 std field + 25-bit sideband field per channel (AW/W/B/AR/R). The authoritative per-signal list = mas/interfaces/axi4_1024_project.yaml §5 signal_manifest, bound to clk_mem/rst_mem_n on this side. NO wildcard ports — every signal is declared individually in RTL. |
| current_epoch_gpgpu_i | in | 16 | clk_gpgpu | rst_gpgpu_n | M02 | **C3K G4** current_epoch on the clk_gpgpu side (M02 owns the single `current_epoch_o`, distributed to the clk_gpgpu side via the existing 2ff epoch path — NOT M05) |
| current_epoch_mem_i | in | 16 | clk_mem | rst_mem_n | M02 | **C3K G4** current_epoch on the clk_mem side (M02-sourced, 2ff-synced into clk_mem — NOT M05) |
| current_epoch_gpgpu_o | out | 16 | clk_mem | rst_mem_n | MODULE-INTERNAL (clk_a→clk_b Gray-sync forward; NOT a chip-top port — used only by this bridge's own destination-side epoch_check) | clk_gpgpu current_epoch forwarded INTO clk_mem domain (Gray-sync) |
| current_epoch_mem_o | out | 16 | clk_gpgpu | rst_gpgpu_n | MODULE-INTERNAL (clk_a→clk_b Gray-sync forward; NOT a chip-top port — used only by this bridge's own destination-side epoch_check) | clk_mem current_epoch forwarded INTO clk_gpgpu domain (Gray-sync) |
| ~~reset_epoch_o[1:0]~~ | out | 2 | per-domain | per-domain | — (removed; was dangling "to M05") | **[TOMBSTONED C3M — no M05 sink; not a chip-top port]** per-side reset epoch (retired like M13's legacy reset_epoch_o, L-B; row kept for provenance) |
| ~~epoch_drain_count_o[15:0]~~ | out | 16 | per-domain | per-domain | — (removed; was dangling "to M05") | **[TOMBSTONED C3M — no M05 sink; not a chip-top port]** was the per-side drain-counter value; the drain count is now a MODULE-INTERNAL signal (`epoch_drain_count_q`), NOT a top-level port (row kept for provenance) |
| **epoch_handoff_fatal_o** | **out** | **1** | **per-domain** | **per-domain** | **to M05 (via first-fault payload legs, §5)** | **RVC-01: drain-timeout FATAL (poison + stale-drop fired). Latched until cold POR. C3G H-01.A / C3H F-05: each side's `epoch_handoff_fatal_o` is the VALID of that side's DEDICATED first-fault payload bundle below — the gpgpu-side FSM drives `m09_first_fault_valid_gpgpu_o`, the mem-side FSM drives `m09_first_fault_valid_mem_o`. NO scalar bundle spans two domains.** |
| current_epoch_gpgpu_i (reused) | in | 16 | clk_gpgpu | rst_gpgpu_n | M02 | **C3H F-03 / C3K G4** also the event-epoch source for the gpgpu-side first-fault leg (already declared above as the M02-sourced clk_gpgpu current_epoch). |
| current_epoch_mem_i (reused) | in | 16 | clk_mem | rst_mem_n | M02 | **C3H F-03 / C3K G4** also the event-epoch source for the mem-side first-fault leg (already declared above as the M02-sourced clk_mem current_epoch). |
| **m09_first_fault_valid_gpgpu_o** | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator (**gpgpu side → LEG_GPGPU**, via req/ack hold-until-ack clk_gpgpu→clk_sys) | **C3H F-05 DUAL-DOMAIN SPLIT** — the clk_gpgpu-side first-fault VALID (== the gpgpu-side `epoch_handoff_fatal`). Asserted with the gpgpu-side payload bundle below; hold-until-ack via `m09_first_fault_ack_gpgpu_i`. Driven by the gpgpu-side FSM ONLY. |
| m09_first_fault_code_gpgpu_o[7:0] | out | 8 | clk_gpgpu | rst_gpgpu_n | to M05 (LEG_GPGPU) | **C3H F-05** fault_code = `0x35` EPOCH_HANDOFF_STALE (multi-producer; disambiguated by requester_id + syndrome `leg_id`/`side`). |
| m09_first_fault_reqid_gpgpu_o[7:0] | out | 8 | clk_gpgpu | rst_gpgpu_n | to M05 (LEG_GPGPU) | **C3H F-05** requester_id = `0xF5` epoch_handoff (non-transaction). |
| m09_first_fault_addr_gpgpu_o[63:0] | out | 64 | clk_gpgpu | rst_gpgpu_n | to M05 (LEG_GPGPU) | **C3H F-05** `0` — epoch-handoff drain-timeout not tied to a single AXI address. |
| m09_first_fault_syndrome_gpgpu_o[31:0] | out | 32 | clk_gpgpu | rst_gpgpu_n | to M05 (LEG_GPGPU) | **C3H F-05** packed `{reserved[3:0], side=gpgpu(0), leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}`. |
| m09_first_fault_event_epoch_gpgpu_o[15:0] | out | 16 | clk_gpgpu | rst_gpgpu_n | to M05 (LEG_GPGPU) | **C3H F-03** gpgpu-side event epoch: M09 stamps `current_epoch_gpgpu_i[15:0]` into envelope[167:152] ATOMICALLY at gpgpu-side fault detection; NOT back-filled. |
| m09_first_fault_ack_gpgpu_i | in | 1 | clk_gpgpu | rst_gpgpu_n | from M05 LEG_GPGPU sub-aggregator | **C3H F-05/F-01** hold-until-ack for the gpgpu-side bundle (bounded-ack ≤4 clk_sys). clk_gpgpu→clk_sys via the LEG_GPGPU req/ack mailbox; no multi-bit 2FF. |
| **m09_first_fault_valid_mem_o** | out | 1 | clk_mem | rst_mem_n | to M05 fault aggregator (**mem side → LEG_MEM**, via CDC-05 req/ack clk_mem→clk_sys) | **C3H F-05 DUAL-DOMAIN SPLIT** — the clk_mem-side first-fault VALID (== the mem-side `epoch_handoff_fatal`). Asserted with the mem-side payload bundle below; hold-until-ack via `m09_first_fault_ack_mem_i`. Driven by the mem-side FSM ONLY. |
| m09_first_fault_code_mem_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** fault_code = `0x35` EPOCH_HANDOFF_STALE. |
| m09_first_fault_reqid_mem_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** requester_id = `0xF5` epoch_handoff. |
| m09_first_fault_addr_mem_o[63:0] | out | 64 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** `0`. |
| m09_first_fault_syndrome_mem_o[31:0] | out | 32 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** packed `{reserved[3:0], side=mem(1), leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}`. |
| m09_first_fault_event_epoch_mem_o[15:0] | out | 16 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-03** mem-side event epoch: M09 stamps `current_epoch_mem_i[15:0]` into envelope[167:152] ATOMICALLY at mem-side fault detection; NOT back-filled. |
| m09_first_fault_ack_mem_i | in | 1 | clk_mem | rst_mem_n | from M05 LEG_MEM sub-aggregator (via CDC-05) | **C3H F-05/F-01** hold-until-ack for the mem-side bundle (bounded-ack ≤4 clk_sys). clk_mem→clk_sys via the CDC-05 req/ack mailbox; no multi-bit 2FF. |

> The master-side (`m_axi_*`) port list is the signal-level mirror of the slave
> side, in the `clk_mem` domain. Rather than enumerate all 5 channels × ~15 fields
> twice, the authoritative per-signal list (name / dir / width / clock / required /
> sideband flag) is `mas/interfaces/axi4_1024_project.yaml §5 signal_manifest` —
> that manifest IS the port table for both the `s_axi_*` and `m_axi_*` bundles;
> M09 binds clock/reset per side. No `s_axi_*` / `m_axi_*` wildcards are used in
> the actual RTL port declaration (H-02 wildcard purge).

## 2. Protocol / reset-epoch / epoch behavior
- AXI4 channel-complete CDC: AW/W/B/AR/R each cross via independent cbb_async_fifo_gray.
- Reset relation: async assert / per-domain sync release (SYS-073); reset_epoch bumped on each reset.
- AXI VALID/READY backpressure across the bridge is LEGAL protocol behavior; backpressure into M08 (clk_gpgpu) under DRAM contention is NOT a frozen-core modification.
- Drain-before-reset: outstanding transactions drained (or timeout-poisoned) on reset.
- **RVC-01 bounded drain (G3 Round C1 2026-07-12; dimensionally re-derived Round C3B RA-07/08, re-frozen Round C3C H-03, then margin-frozen Round C3D H-03 2026-07-12)**: the prior unbounded SRC_RESET/DRAIN/SYNC_EPOCH/RUN shape is REPLACED by an EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL FSM (mirrors M13 reference). Every DRAIN entry terminates finitely: normal drain (all 5 FIFOs empty AND no outstanding B/R) -> EPOCH_OK; OR timeout at `M09_DRAIN_TIMEOUT_CYCLES = 1088` (= 1055 modeled worst case [1024 + 23 + 4 + 4; the +23 RESPONSE_EGRESS_SERIALIZATION term is the serial B/R egress backlog that Round C3B's `1032` omitted] + 33 implementation margin for the drain-empty observation register stage and compare-edge; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare) -> **poison in-flight beats + stale-drop remaining FIFO contents + EPOCH_FATAL**. EPOCH_FATAL is terminal until cold POR (warm sw/fault reset do NOT clear it). The drain counter is a MODULE-INTERNAL signal (`epoch_drain_count_q`, NOT a top-level port — the former `epoch_drain_count_o` was tombstoned C3M as there is no M05 sink); only the fatal condition reaches M05, via `epoch_handoff_fatal_o` → the first-fault leg (CDC-05). See FSM.md §2.2.
- **Epoch on CDC payloads (C-09 share)**: every CDC FIFO payload carries `epoch[15:0]` in BOTH directions (part of the 25-bit sideband). The request/source side stamps the payload with its current_epoch; the response/destination side checks the stamped epoch against its own current_epoch before delivering the beat. On epoch mismatch: **drop the beat + raise fatal + record first-fault** — a mismatched response is NEVER delivered to the master. `current_epoch` is monotonic within a reset epoch and wraps ONLY on cold POR (not on warm/fault reset). M09 also forwards `current_epoch` between its two clock domains (Gray-sync, 2-stage) via `current_epoch_gpgpu_o` (into clk_mem) and `current_epoch_mem_o` (into clk_gpgpu) so each side can compute the expected stamp.

## 3. Key parameters / dependencies (depth = conservative capacity; WIDTHS recomputed 2026-07-12 against the 25-bit sideband)
- Per-channel packed widths (separate FIFO per channel; field manifest: mas/interfaces/axi4_1024_project.yaml):
  - AW: **126-bit** (AWADDR 64 + AWID 8 + AWLEN 8 + AWSIZE 3 + AWBURST 2 + AWLOCK 1 + AWCACHE 4 + AWPROT 3 + AWQOS 4 + AWREGION 4 = 101 AXI std; + requester_tag 5 + aperture_id 3 + poison 1 + epoch 16 = 25 sideband; total 126)
  - W:  **1178-bit** (WDATA 1024 + WSTRB 128 + WLAST 1 = 1153 AXI std; + 25 sideband = 1178)
  - B:  **35-bit** (BID 8 + BRESP 2 = 10 AXI std; + 25 sideband = 35)
  - AR: **126-bit** (same shape as AW)
  - R:  **1060-bit** (RDATA 1024 + RID 8 + RRESP 2 + RLAST 1 = 1035 AXI std; + 25 sideband = 1060)
- **Per-channel Depth = 32** each — conservative pow2 capacity with margin over the worst-case live token count (16 outstanding × 1 beat = 16). The 2-stage Gray-code synchronizer adds pointer-observation LATENCY but does NOT consume FIFO storage tokens (storage capacity is set by the wptr/rptr counter range). The prior "16 × 1 + 2 Gray-skew = 18 → pow2 32" lower-bound derivation is WITHDRAWN 2026-07-12 as incoherent.
- SyncStages = 2 (SYS-073 ≥2).
- **RVC-01 + Round C3D H-03**: M09_DRAIN_TIMEOUT_CYCLES = **1088** (per-side; dimensionally re-derived 2026-07-12, re-frozen Round C3C H-03, margin-frozen Round C3D H-03). Formula: `(M10_MAX_SINGLE_SLOT_LIFETIME 1024) + (RESPONSE_EGRESS_SERIALIZATION 23) + (CHANNEL_CONTENTION_AT_M10 4) + (CDC_2STAGE_MARGIN 4) = 1055` modeled worst case, `+ 33` implementation margin (for the drain-empty observation register stage and compare-edge) `= 1088`. Semantics PINNED: counter-from-0, drain_empty-evaluated-before-compare, `>=` compare. The drain is bounded by the M10 per-slot service-timeout (1024c, parallel drain of ≤24 outstanding transactions — NOT serial FIFO_depth×anything) + the serial B/R egress backlog (OS_BUDGET−1 = 23c, the busiest single response channel retiring ≤1 terminal/cycle) + channel-contention serialization at the M10 RR arbiter (≤4c) + the 2-stage Gray synchronizer round-trip (4c) + 33c implementation margin. See FSM.md §2.2 for the full dimensional breakdown. NOT copied from M13 (M13's 32 bounds a 1-OS AXI-Lite mailbox; M09 bounds a 5-channel AXI4 CDC bridge draining into M10 under saturation). The withdrawn Round C1 `1860` (= `32 × 58 + 4`) was dimensionally wrong (it conflated FIFO entries with transactions and assumed serial drain); the withdrawn Round C3B `1032` (= `1024 + 4 + 4`) omitted the +23 serial B/R egress term; the superseded Round C3C `1056` was a 1-cycle round-up with unpinned margin.
- CBB: cbb_async_fifo_gray @ cbb/rtl/gpgpu_chiplets_cbb.sv; signature `#(Width, Depth, SyncStages)`.
- Dependencies: M02 (clocks/resets + current_epoch source), M08 (src), M10 (dst), M05 (fatal/drain telemetry sink).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M09-F01 | SYS-055 | dual-clock protocol FIFO with channel-complete CDC + Gray sync |
| REQ-M09-F02 | SYS-041 | every crossing registered in clock_reset_crossing_matrix.yaml CDC-02 |
| REQ-M09-F03 | SYS-046 | depth = conservative pow2 capacity (32) with margin over the 16-token bound (token-count, not stall-window; Gray-sync latency is not a storage token) |
| REQ-M09-F04 | SYS-073 | epoch[15:0] carried in both directions of every CDC payload; mismatch => drop + fatal + first-fault; current_epoch forwarded cross-domain; monotonic, wraps only on cold POR |
| REQ-M09-F05 | SYS-015 | RVC-01 + Round C3D H-03 (2026-07-12): bounded reset-epoch drain FSM — every DRAIN terminates finitely (normal -> EPOCH_OK, OR M09_DRAIN_TIMEOUT_CYCLES=1088 -> poison in-flight + stale-drop + EPOCH_FATAL); EPOCH_FATAL terminal until cold POR (warm sw/fault reset do NOT clear); the drain count is a MODULE-INTERNAL signal (`epoch_drain_count_q`, no top-level port / no M05 CSR), only `epoch_handoff_fatal_o` reaches M05 (via the first-fault leg / CDC-05); formula = 1055 modeled worst case (1024 + 23 + 4 + 4; M10 single-slot lifetime 1024c parallel + serial B/R egress 23c + channel-contention 4c + CDC margin 4c) + 33 implementation margin = 1088 (per-side; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare; NOT copied from M13; the withdrawn Round C1 `1860` = `32 × 58 + 4` was dimensionally wrong; the withdrawn Round C3B `1032` omitted the +23 serial B/R egress term; the superseded Round C3C `1056` was a 1-cycle round-up with unpinned margin) |
| REQ-M09-F06 | SYS-062/014 | **C3G H-01.A / C3H F-03/F-05 DUAL-DOMAIN SPLIT** M09 first-fault producer legs: TWO independent per-domain bundles — gpgpu side `m09_first_fault_{valid,code,reqid,addr,syndrome,event_epoch}_gpgpu_o` + `m09_first_fault_ack_gpgpu_i` (clk_gpgpu → LEG_GPGPU) and mem side `..._mem_o` + `m09_first_fault_ack_mem_i` (clk_mem → LEG_MEM via CDC-05). Each side's FSM drives its OWN bundle; NO scalar bundle spans two domains. event_epoch stamped from that side's `current_epoch_<side>_i` at capture; 168-bit envelope frozen atomically, held until that side's ack. `code=0x35`, `reqid=0xF5`, `addr=0`, syndrome carries side/leg/epoch context. See §5. |

## 5. First-fault producer legs — DUAL-DOMAIN SPLIT (C3H F-05 / C3G H-01.A)

M09 straddles two clock domains (clk_gpgpu ↔ clk_mem), and each side can
independently reach EPOCH_FATAL. **C3H F-05 replaces the former single scalar
`m09_first_fault_*_o` bundle (which illegally spanned two domains) with TWO fully
independent per-domain bundles**, each with its own valid / payload / event_epoch /
ack, each driven by its OWN side's FSM. NO scalar signal spans a clock-domain
boundary; a simultaneous both-sides fatal presents TWO distinct events (one per
leg) and neither is lost.

| Side | VALID | payload | event_epoch (F-03) | ack (F-05) | aggregator leg | crossing |
|---|---|---|---|---|---|---|
| **gpgpu** (clk_gpgpu) | `m09_first_fault_valid_gpgpu_o` | `{code,reqid,addr,syndrome}_gpgpu_o` | `m09_first_fault_event_epoch_gpgpu_o` = `current_epoch_gpgpu_i` | `m09_first_fault_ack_gpgpu_i` | **LEG_GPGPU** | clk_gpgpu→clk_sys req/ack hold-until-ack mailbox |
| **mem** (clk_mem) | `m09_first_fault_valid_mem_o` | `{code,reqid,addr,syndrome}_mem_o` | `m09_first_fault_event_epoch_mem_o` = `current_epoch_mem_i` | `m09_first_fault_ack_mem_i` | **LEG_MEM** | CDC-05 clk_mem→clk_sys req/ack hold-until-ack mailbox |

> **F-05 correction**: the gpgpu side routes to **LEG_GPGPU** (its real clk_gpgpu
> domain leg), NOT LEG_HIPI — M09 has no clk_hipi port, so the prior "gpgpu side →
> LEG_HIPI" routing was a clock-domain impossibility. Lane B's `first_fault_event.yaml`
> lists M09 under both LEG_MEM (mem side) and LEG_GPGPU (gpgpu side) accordingly.

Per-side field values (identical shape, `side` bit distinguishes them):

| Field | Value | Note |
|---|---|---|
| `fault_code[7:0]` | `0x35` EPOCH_HANDOFF_STALE | multi-producer M09/M12/M13/M16; disambiguated by requester_id + syndrome |
| `requester_id[7:0]` | `0xF5` epoch_handoff | non-transaction |
| `address[63:0]` | `0` | drain-timeout not tied to a single AXI address |
| `syndrome[31:0]` | `{reserved[3:0], side, leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}` | `side`=0 gpgpu / `side`=1 mem; epochs are LOW 8 bits (full 16-bit internally on `current_epoch_*` and `epoch_drain_count_q`) |
| `launch_sequence[31:0]` | aggregator-filled | M09 contributes 0 |
| `reset_cause[7:0]` | aggregator-filled | M09 contributes 0 |
| `event_epoch[15:0]` | producer-stamped | that side's `current_epoch_<side>_i` sampled ATOMICALLY at capture (F-03), NOT the stale epoch (which is in `stuck_epoch`) |

**Atomic freeze + hold-until-ack (per side)**: on the side's fault-detection cycle
M09 latches that side's full 168-bit envelope in ONE cycle (single write-enable);
`m09_first_fault_valid_<side>_o` + the envelope + `m09_first_fault_event_epoch_<side>_o`
are held bit-stable until `m09_first_fault_ack_<side>_i`. Because
`epoch_handoff_fatal` is latched until cold POR, each leg naturally holds until
consumed. Each payload crosses to clk_sys as a bundled-data hold-until-ack mailbox
(stable-while-valid) — NO free-running multi-bit 2FF.

**Bindable assertions (C3H F-05)**:
- `assert_m09_first_fault_payload_hold_until_ack_gpgpu` — while
  `m09_first_fault_valid_gpgpu_o` high, `{code,reqid,addr,syndrome}_gpgpu` AND
  `m09_first_fault_event_epoch_gpgpu_o` held stable until `m09_first_fault_ack_gpgpu_i`;
  `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`.
- `assert_m09_first_fault_payload_hold_until_ack_mem` — the analogous mem-side
  property with `syndrome.side==1`, held until `m09_first_fault_ack_mem_i`.
- `assert_m09_first_fault_no_bundle_spans_two_domains` — each per-side bundle is
  driven only in its own clock domain; no scalar first-fault signal is shared across
  clk_gpgpu/clk_mem.
