---
title: "M12 hipi_mem_cdc_bridge — MAS (Option A FROZEN 2026-07-11; basis corrected 2026-07-12; drain bounded RVC-02 2026-07-12)"
module_id: M12
module_name: hipi_mem_cdc_bridge
clock_domain: clk_hipi ↔ clk_mem (CDC-03)
status: complete
revision: "mas-v6-g3-fix-round-c1-2026-07-12-drain-bounded-fatal"
parent_authority: "../../arch_spec/SYS/clock_reset_crossing_matrix.yaml CDC-03 (option_A_frozen, basis corrected 2026-07-12, drain bounded 2026-07-12), ../../mas/interfaces/axi4_1024_project.yaml"
---

# M12 hipi_mem_cdc_bridge — MAS

Channel-complete AXI CDC bridge between clk_hipi (M11 bulk master) and clk_mem (M10 fabric). 5 independent cbb_async_fifo_gray instances, one per AXI channel. **Option A FROZEN 2026-07-11** (depth-basis corrected 2026-07-12, VALUES unchanged): per-channel DEPTH {AW/B/AR=16, W/R=128}, SyncStages=2, NO admission-credit shaper. M11↔M12 uses standard AXI VALID/READY backpressure only.

> **REVISED 2026-07-12 (G3 Directed Fix Round A)**:
> (1) **C-01 sideband widen**: the project sideband is widened from 8 bits
>     (source_tag 4 + aperture_id 3 + poison 1) to the FROZEN 25-bit set
>     (requester_tag 5 + aperture_id 3 + poison 1 + epoch 16). Per-channel packed
>     WIDTHS recomputed: prior {AW/AR=109, W=1161, B=18, R=1043} (8b sideband)
>     SUPERSEDED by {AW/AR=126, W=1178, B=35, R=1060} (25b sideband).
>     `requester_tag` rides ALONGSIDE the standard AXI ID for attribution; it does
>     NOT replace AXI ID routing.
> (2) **CDC depth correction (H-01)**: Option A depth VALUES unchanged
>     (W/R=128, AW/B/AR=16), but the derivation basis is corrected. W/R depth 128
>     = exactly the worst-case live beat count (8 OS × 16 beats); the prior
>     "8×16+2 Gray-skew = 130 → pow2 128" derivation is WITHDRAWN as incoherent
>     (ceil_pow2(130)=256, not 128; Gray-sync latency is not a storage token).
>     AW/B/AR depth 16 = conservative pow2 capacity with margin over the 8-token
>     context-channel bound.
> (3) **Epoch on CDC payloads (C-09 share)**: `epoch[15:0]` carried in both
>     directions of every CDC FIFO payload; mismatch => drop + fatal + first-fault.
> (4) **Wildcard purge (H-02 share)**: port-table wildcards `s_axi_*` / `m_axi_*`
>     replaced with signal-level references to `mas/interfaces/axi4_1024_project.yaml`.
> (5) CDC-03 escalate-user remains CLOSED (Option A); Option B remains WITHDRAWN.

## 1. Port table (signal-level; NO wildcards)

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_hipi_i, rst_hipi_ni | in | 1+1 | clk_hipi | rst_hipi_n | M02 | src side |
| clk_mem_i, rst_mem_ni | in | 1+1 | clk_mem | rst_mem_n | M02 | dst side |
| s_axi_awid/awaddr/awlen/awsize/awburst/awlock/awcache/awprot/awqos/awregion | in | 8/64/8/3/2/1/4/3/4/4 | clk_hipi | rst_hipi_n | M11 | AW channel AXI4 std fields (see mas/interfaces/axi4_1024_project.yaml §5 AW) |
| s_axi_awvalid/awready | in/out | 1/1 | clk_hipi | rst_hipi_n | M11 | AW handshake (fifo_packed: false) |
| s_axi_aw_requester_tag/aw_aperture_id/aw_poison/aw_epoch | in | 5/3/1/16 | clk_hipi | rst_hipi_n | M11 | AW 25-bit sideband (requester_tag pool for HIPI bulk = 0x10..0x17) |
| s_axi_wdata/wstrb/wlast | in | 1024/128/1 | clk_hipi | rst_hipi_n | M11 | W channel AXI4 std |
| s_axi_wvalid/wready | in/out | 1/1 | clk_hipi | rst_hipi_n | M11 | W handshake |
| s_axi_w_requester_tag/w_aperture_id/w_poison/w_epoch | in | 5/3/1/16 | clk_hipi | rst_hipi_n | M11 | W 25-bit sideband |
| s_axi_bid/bresp; bvalid/bready | out/in | 8/2; 1/1 | clk_hipi | rst_hipi_n | M10 (return) | B channel AXI4 std + handshake |
| s_axi_b_requester_tag/b_aperture_id/b_poison/b_epoch | out | 5/3/1/16 | clk_hipi | rst_hipi_n | M10 (return) | B 25-bit sideband (slave→master dir) |
| s_axi_arid/araddr/arlen/arsize/arburst/arlock/arcache/arprot/arqos/arregion | in | 8/64/8/3/2/1/4/3/4/4 | clk_hipi | rst_hipi_n | M11 | AR channel AXI4 std |
| s_axi_arvalid/arready | in/out | 1/1 | clk_hipi | rst_hipi_n | M11 | AR handshake |
| s_axi_ar_requester_tag/ar_aperture_id/ar_poison/ar_epoch | in | 5/3/1/16 | clk_hipi | rst_hipi_n | M11 | AR 25-bit sideband |
| s_axi_rdata/rid/rresp/rlast; rvalid/rready | out/in | 1024/8/2/1; 1/1 | clk_hipi | rst_hipi_n | M10 (return) | R channel AXI4 std + handshake |
| s_axi_r_requester_tag/r_aperture_id/r_poison/r_epoch | out | 5/3/1/16 | clk_hipi | rst_hipi_n | M10 (return) | R 25-bit sideband (slave→master dir) |
| m_axi (master bundle, clk_mem side) | out/in | per manifest | clk_mem | rst_mem_n | M10 | master-side mirror of the slave port: one concrete signal per AXI4 std field + 25-bit sideband field per channel (AW/W/B/AR/R). The authoritative per-signal list = mas/interfaces/axi4_1024_project.yaml §5 signal_manifest, bound to clk_mem/rst_mem_n on this side. NO wildcard ports — every signal is declared individually in RTL. |
| current_epoch_hipi_i | in | 16 | clk_hipi | rst_hipi_n | M02 | **C3K G4** current_epoch on the clk_hipi side (M02 owns the single `current_epoch_o`, distributed to the clk_hipi side via the existing 2ff epoch path — NOT M05) |
| current_epoch_mem_i | in | 16 | clk_mem | rst_mem_n | M02 | **C3K G4** current_epoch on the clk_mem side (M02-sourced, 2ff-synced into clk_mem — NOT M05) |
| current_epoch_hipi_o | out | 16 | clk_mem | rst_mem_n | MODULE-INTERNAL (clk_a→clk_b Gray-sync forward; NOT a chip-top port — used only by this bridge's own destination-side epoch_check) | clk_hipi current_epoch forwarded INTO clk_mem domain (Gray-sync) |
| current_epoch_mem_o | out | 16 | clk_hipi | rst_hipi_n | MODULE-INTERNAL (clk_a→clk_b Gray-sync forward; NOT a chip-top port — used only by this bridge's own destination-side epoch_check) | clk_mem current_epoch forwarded INTO clk_hipi domain (Gray-sync) |
| ~~reset_epoch_o[1:0]~~ | out | 2 | per-domain | per-domain | — (removed; was dangling "to M05") | **[TOMBSTONED C3M — no M05 sink; not a chip-top port]** per-side reset epoch (retired like M13's legacy reset_epoch_o, L-B; row kept for provenance) |
| ~~epoch_drain_count_o[15:0]~~ | out | 16 | per-domain | per-domain | — (removed; was dangling "to M05") | **[TOMBSTONED C3M — no M05 sink; not a chip-top port]** was the per-side drain-counter value; the drain count is now a MODULE-INTERNAL signal (`epoch_drain_count_q`), NOT a top-level port (row kept for provenance) |
| **epoch_handoff_fatal_o** | **out** | **1** | **per-domain** | **per-domain** | **to M05 (via first-fault payload leg, §6)** | **RVC-02: drain-timeout FATAL (poison + stale-drop fired). Latched until cold POR. C3G H-01.A: this is now the VALID of the first-fault payload leg below — the fault is presented as a full {code,reqid,addr,syndrome} bundle, hold-until-ack, NOT a bare pulse M05 must interrogate.** |
| **m12_first_fault_valid_hipi_o** | out | 1 | clk_hipi | rst_hipi_n | to M05 fault aggregator (**hipi side → LEG_HIPI**, via the dedicated first-fault clk_hipi→clk_sys req/ack crossing `u_ff_cdc_hipi`, NOT the M13 data mailbox) | **C3H F-05 DUAL-DOMAIN SPLIT** — the clk_hipi-side first-fault VALID (== the hipi-side `epoch_handoff_fatal`). Asserted with the hipi-side payload bundle below; hold-until-ack via `m12_first_fault_ack_hipi_i`. Driven by the hipi-side FSM ONLY. |
| m12_first_fault_code_hipi_o[7:0] | out | 8 | clk_hipi | rst_hipi_n | to M05 (LEG_HIPI) | **C3H F-05** fault_code = `0x35` EPOCH_HANDOFF_STALE (multi-producer; disambiguated by requester_id + syndrome). |
| m12_first_fault_reqid_hipi_o[7:0] | out | 8 | clk_hipi | rst_hipi_n | to M05 (LEG_HIPI) | **C3H F-05** requester_id = `0xF5` epoch_handoff (non-transaction). |
| m12_first_fault_addr_hipi_o[63:0] | out | 64 | clk_hipi | rst_hipi_n | to M05 (LEG_HIPI) | **C3H F-05** `0` — epoch-handoff drain-timeout not tied to a single AXI address. |
| m12_first_fault_syndrome_hipi_o[31:0] | out | 32 | clk_hipi | rst_hipi_n | to M05 (LEG_HIPI) | **C3H F-05** packed `{reserved[3:0], side=hipi(0), leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}`. |
| m12_first_fault_event_epoch_hipi_o[15:0] | out | 16 | clk_hipi | rst_hipi_n | to M05 (LEG_HIPI) | **C3H F-03** hipi-side event epoch: M12 stamps `current_epoch_hipi_i[15:0]` into envelope[167:152] ATOMICALLY at hipi-side fault detection; NOT back-filled. |
| m12_first_fault_ack_hipi_i | in | 1 | clk_hipi | rst_hipi_n | from M05 LEG_HIPI sub-aggregator | **C3H F-05/F-01** hold-until-ack for the hipi-side bundle (bounded-ack ≤4 clk_sys). clk_hipi→clk_sys via the dedicated `u_ff_cdc_hipi` req/ack mailbox; no multi-bit 2FF. |
| **m12_first_fault_valid_mem_o** | out | 1 | clk_mem | rst_mem_n | to M05 fault aggregator (**mem side → LEG_MEM**, via CDC-05 req/ack clk_mem→clk_sys) | **C3H F-05 DUAL-DOMAIN SPLIT** — the clk_mem-side first-fault VALID (== the mem-side `epoch_handoff_fatal`). Asserted with the mem-side payload bundle below; hold-until-ack via `m12_first_fault_ack_mem_i`. Driven by the mem-side FSM ONLY. |
| m12_first_fault_code_mem_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** fault_code = `0x35` EPOCH_HANDOFF_STALE. |
| m12_first_fault_reqid_mem_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** requester_id = `0xF5` epoch_handoff. |
| m12_first_fault_addr_mem_o[63:0] | out | 64 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** `0`. |
| m12_first_fault_syndrome_mem_o[31:0] | out | 32 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-05** packed `{reserved[3:0], side=mem(1), leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}`. |
| m12_first_fault_event_epoch_mem_o[15:0] | out | 16 | clk_mem | rst_mem_n | to M05 (LEG_MEM, CDC-05) | **C3H F-03** mem-side event epoch: M12 stamps `current_epoch_mem_i[15:0]` into envelope[167:152] ATOMICALLY at mem-side fault detection; NOT back-filled. |
| m12_first_fault_ack_mem_i | in | 1 | clk_mem | rst_mem_n | from M05 LEG_MEM sub-aggregator (via CDC-05) | **C3H F-05/F-01** hold-until-ack for the mem-side bundle (bounded-ack ≤4 clk_sys). clk_mem→clk_sys via the CDC-05 req/ack mailbox; no multi-bit 2FF. |

> The master-side (`m_axi_*`) port list is the signal-level mirror of the slave
> side, in the `clk_mem` domain. Rather than enumerate all 5 channels × ~15 fields
> twice, the authoritative per-signal list is `mas/interfaces/axi4_1024_project.yaml
> §5 signal_manifest` — that manifest IS the port table for both the `s_axi_*` and
> `m_axi_*` bundles; M12 binds clock/reset per side. No `s_axi_*` / `m_axi_*`
> wildcards are used in the actual RTL port declaration (H-02 wildcard purge).

## 2. The FROZEN Option A decision (CDC-03 closed 2026-07-11; basis corrected 2026-07-12)

idea/arch_spec freeze:
- HIPI bulk OS ≤ 8 (SYS-047)
- HIPI bulk burst = INCR ≤ 16 beats, ≤ 2 KiB (SYS-230, frozen)

Worst-case in-flight token count on the W and R data channels = 8 × 16 = 128 beats.

**FROZEN Option A** (user decision 2026-07-11; depth-basis corrected 2026-07-12, VALUES unchanged):

| Channel | Width (recomputed 2026-07-12, 25b sideband) | Depth | SyncStages |
|---|---|---|---|
| AW | 126 | 16 | 2 |
| W | 1178 | **128** | 2 |
| B | 35 | 16 | 2 |
| AR | 126 | 16 | 2 |
| R | 1060 | **128** | 2 |

- W/R depth=128 = exactly the worst-case live beat count (8 OS × 16 beats). The prior "8×16 + 2 Gray-skew = 130 → pow2 128" derivation is WITHDRAWN 2026-07-12 as incoherent (ceil_pow2(130)=256, not 128; Gray-sync latency is NOT a storage token).
- AW/B/AR depth=16 = conservative pow2 capacity with margin over the 8-token context-channel bound. The prior "8×1 + 2 Gray-skew = 10 → pow2 16" derivation is WITHDRAWN 2026-07-12 (Gray-sync latency is not a storage token).
- NO admission-credit shaper (Option B WITHDRAWN).
- Adds ~2× W/R FIFO storage vs the prior withdrawn depth=64; order-of-magnitude +0.36 mm² / +180 mW at ASAP7 (the 2026-07-12 width widen from 8b→25b sideband adds ~+2.2% on W/R FIFO storage on top).

## 3. Protocol / reset-epoch / epoch behavior
- Channel-complete CDC: AW/W/B/AR/R via independent cbb_async_fifo_gray.
- Reset relation: async assert / per-domain sync release (SYS-073); reset_epoch bumped on reset.
- AXI VALID/READY backpressure is LEGAL protocol behavior (not a frozen-core modification).
- Drain-before-reset; outstanding drained or timeout-poisoned.
- AW owner lock through WLAST (intra-master); cross-master interleave enforced at M10.
- **RVC-02 bounded drain (G3 Round C1 2026-07-12; dimensionally re-derived Round C3B RA-07/08, re-frozen Round C3C H-03, then margin-frozen Round C3D H-03 2026-07-12)**: the prior unbounded SRC_RESET/DRAIN/SYNC_EPOCH/RUN shape is REPLACED by an EPOCH_OK/EPOCH_DRAIN/EPOCH_FATAL FSM (mirrors M13 reference). Every DRAIN entry terminates finitely: normal drain (all 5 FIFOs empty AND no outstanding B/R) -> EPOCH_OK; OR timeout at `M12_DRAIN_TIMEOUT_CYCLES = 1088` (= 1055 modeled worst case [1024 + 23 + 4 + 4 — the depth-128 W/R FIFOs do NOT dominate because the M10 scoreboard caps outstanding at 24 transactions draining in parallel; the +23 RESPONSE_EGRESS_SERIALIZATION term is the serial B/R egress backlog that Round C3B's `1032` omitted; the withdrawn Round C1 `7428` = `128 × 58 + 4` was dimensionally wrong] + 33 implementation margin for the drain-empty observation register stage and compare-edge; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare) -> **poison in-flight beats + stale-drop remaining FIFO contents (incl. deep W/R) + EPOCH_FATAL**. EPOCH_FATAL is terminal until cold POR (warm sw/fault reset do NOT clear it). For mid-burst W/R traffic, the entire outstanding burst is quiesced. The drain counter is a MODULE-INTERNAL signal (`epoch_drain_count_q`, NOT a top-level port — the former `epoch_drain_count_o` was tombstoned C3M as there is no M05 sink); only the fatal condition reaches M05, via `epoch_handoff_fatal_o` → the first-fault leg (CDC-05). See FSM.md §2.2.
- **Epoch on CDC payloads (C-09 share)**: every CDC FIFO payload carries `epoch[15:0]` in BOTH directions (part of the 25-bit sideband). The request/source side stamps the payload with its current_epoch; the response/destination side checks the stamped epoch against its own current_epoch before delivering the beat. On epoch mismatch: **drop the beat + raise fatal + record first-fault** — a mismatched response is NEVER delivered to the master. `current_epoch` is monotonic within a reset epoch and wraps ONLY on cold POR (not on warm/fault reset). M12 also forwards `current_epoch` between its two clock domains (Gray-sync, 2-stage) via `current_epoch_hipi_o` (into clk_mem) and `current_epoch_mem_o` (into clk_hipi) so each side can compute the expected stamp.

## 4. Key parameters / dependencies
- HIPI bulk OS=8, INCR ≤16 (frozen).
- Per-channel packed widths (same 1024-bit project profile + 25-bit sideband as M09): AW 126, W 1178, B 35, AR 126, R 1060.
- Per-channel depths (Option A, basis corrected 2026-07-12): AW 16, W 128, B 16, AR 16, R 128.
- SyncStages=2.
- **RVC-02 + Round C3D H-03**: M12_DRAIN_TIMEOUT_CYCLES = **1088** (per-side; dimensionally re-derived 2026-07-12, re-frozen Round C3C H-03, margin-frozen Round C3D H-03). Formula: `(M10_MAX_SINGLE_SLOT_LIFETIME 1024) + (RESPONSE_EGRESS_SERIALIZATION 23) + (CHANNEL_CONTENTION_AT_M10 4) + (CDC_2STAGE_MARGIN 4) = 1055` modeled worst case, `+ 33` implementation margin (for the drain-empty observation register stage and compare-edge) `= 1088` — IDENTICAL to M09 because both bridges drain into the same M10 scoreboard (the M10 single-slot lifetime 1024c + shared serial-egress 23c dominate; the bridge FIFO depth does NOT appear because the M10 scoreboard caps outstanding at 24 draining in parallel). Semantics PINNED: counter-from-0, drain_empty-evaluated-before-compare, `>=` compare. See FSM.md §2.2 for the full dimensional breakdown. NOT copied from M09 or M13 — the dimensional derivation yields the same constant as M09 because the M10 scoreboard is the shared bottleneck. The withdrawn Round C1 `7428` (= `128 × 58 + 4`) was dimensionally wrong (conflated FIFO beats with transactions, assumed serial drain); the withdrawn Round C3B `1032` (= `1024 + 4 + 4`) omitted the +23 serial B/R egress term; the superseded Round C3C `1056` was a 1-cycle round-up with unpinned margin.
- CBB: cbb_async_fifo_gray @ cbb/rtl/gpgpu_chiplets_cbb.sv (PascalCase params).
- Dependencies: M02 (clocks/resets + current_epoch source), M11, M10, M05 (fatal/drain telemetry sink).

## 5. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M12-F01 | SYS-055 | channel-complete AXI async CDC (5 independent FIFOs) |
| REQ-M12-F02 | SYS-047 | W/R depth = exactly the worst-case live beat count (8 OS × ≤16 beats = 128); AW/B/AR depth = conservative pow2 capacity with margin over the 8-token bound; FROZEN Option A 2026-07-11 (basis corrected 2026-07-12) |
| REQ-M12-F03 | SYS-073 | epoch[15:0] carried in both directions of every CDC payload; mismatch => drop + fatal + first-fault; current_epoch forwarded cross-domain; monotonic, wraps only on cold POR |
| REQ-M12-F04 | SYS-015 | RVC-02 + Round C3D H-03 (2026-07-12): bounded reset-epoch drain FSM — every DRAIN terminates finitely (normal -> EPOCH_OK, OR M12_DRAIN_TIMEOUT_CYCLES=1088 -> poison in-flight + stale-drop + EPOCH_FATAL); EPOCH_FATAL terminal until cold POR (warm sw/fault reset do NOT clear); the drain count is a MODULE-INTERNAL signal (`epoch_drain_count_q`, no top-level port / no M05 CSR), only `epoch_handoff_fatal_o` reaches M05 (via the first-fault leg / CDC-05); formula = 1055 modeled worst case (1024 + 23 + 4 + 4; M10 single-slot lifetime 1024c parallel + serial B/R egress 23c + channel-contention 4c + CDC margin 4c) + 33 implementation margin = 1088 (per-side; counter-from-0, drain_empty-evaluated-before-compare, `>=` compare; the depth-128 W/R FIFOs do NOT dominate because the M10 scoreboard caps outstanding at 24 draining in parallel; the withdrawn Round C1 `7428` = `128 × 58 + 4` was dimensionally wrong; the withdrawn Round C3B `1032` omitted the +23 serial B/R egress term; the superseded Round C3C `1056` was a 1-cycle round-up with unpinned margin) |
| REQ-M12-F05 | SYS-062/014 | **C3G H-01.A / C3H F-03/F-05 DUAL-DOMAIN SPLIT** M12 first-fault producer legs: TWO independent per-domain bundles — hipi side `m12_first_fault_{valid,code,reqid,addr,syndrome,event_epoch}_hipi_o` + `m12_first_fault_ack_hipi_i` (clk_hipi → LEG_HIPI via the dedicated `u_ff_cdc_hipi`, NOT the M13 data mailbox) and mem side `..._mem_o` + `m12_first_fault_ack_mem_i` (clk_mem → LEG_MEM via CDC-05). Each side's FSM drives its OWN bundle; NO scalar bundle spans two domains. event_epoch stamped from that side's `current_epoch_<side>_i` at capture; 168-bit envelope frozen atomically, held until that side's ack. `code=0x35`, `reqid=0xF5`, `addr=0`, syndrome carries side/leg/epoch context. See §6. |

## 6. First-fault producer legs — DUAL-DOMAIN SPLIT (C3H F-05 / C3G H-01.A)

M12 straddles clk_hipi ↔ clk_mem, and each side can independently reach
EPOCH_FATAL. **C3H F-05 replaces the former single scalar `m12_first_fault_*_o`
bundle (which illegally spanned two domains) with TWO fully independent per-domain
bundles**, each with its own valid / payload / event_epoch / ack, each driven by
its OWN side's FSM. NO scalar signal spans a clock-domain boundary; a simultaneous
both-sides fatal presents TWO distinct events (one per leg) and neither is lost.

| Side | VALID | payload | event_epoch (F-03) | ack (F-05) | aggregator leg | crossing |
|---|---|---|---|---|---|---|
| **hipi** (clk_hipi) | `m12_first_fault_valid_hipi_o` | `{code,reqid,addr,syndrome}_hipi_o` | `m12_first_fault_event_epoch_hipi_o` = `current_epoch_hipi_i` | `m12_first_fault_ack_hipi_i` | **LEG_HIPI** | **dedicated `u_ff_cdc_hipi` clk_hipi→clk_sys req/ack mailbox (F-07: NOT the M13 data mailbox)** |
| **mem** (clk_mem) | `m12_first_fault_valid_mem_o` | `{code,reqid,addr,syndrome}_mem_o` | `m12_first_fault_event_epoch_mem_o` = `current_epoch_mem_i` | `m12_first_fault_ack_mem_i` | **LEG_MEM** | CDC-05 clk_mem→clk_sys req/ack hold-until-ack mailbox |

> **F-05/F-07 correction**: the hipi side crosses over the DEDICATED first-fault
> `u_ff_cdc_hipi` req/ack (Lane B names it in M01), independent of the M13
> 120/51 control mailbox, so a busy/EPOCH_DRAIN/EPOCH_FATAL M13 cannot block the
> M12 hipi-side first-fault escape. `LEG_HIPI = M11,M12(hipi side)` (M13 left LEG_HIPI for LEG_CTRL per C3I);
> `LEG_MEM = M14,M10,M09(mem side),M12(mem side)`.

Per-side field values (identical shape, `side` bit distinguishes them):

| Field | Value | Note |
|---|---|---|
| `fault_code[7:0]` | `0x35` EPOCH_HANDOFF_STALE | multi-producer; disambiguated by requester_id + syndrome |
| `requester_id[7:0]` | `0xF5` epoch_handoff | non-transaction |
| `address[63:0]` | `0` | drain-timeout not tied to a single AXI address |
| `syndrome[31:0]` | `{reserved[3:0], side, leg_id[2:0], stuck_epoch[7:0], new_epoch[7:0], old_epoch[7:0]}` | `side`=0 hipi / `side`=1 mem; epochs are LOW 8 bits |
| `launch_sequence[31:0]` | aggregator-filled | M12 contributes 0 |
| `reset_cause[7:0]` | aggregator-filled | M12 contributes 0 |
| `event_epoch[15:0]` | producer-stamped | that side's `current_epoch_<side>_i` sampled ATOMICALLY at capture (F-03), NOT the stale epoch (which is in `stuck_epoch`) |

**Atomic freeze + hold-until-ack (per side)**: on the side's fault-detection cycle
M12 latches that side's full 168-bit envelope in ONE cycle (single write-enable);
`m12_first_fault_valid_<side>_o` + the envelope + `m12_first_fault_event_epoch_<side>_o`
are held bit-stable until `m12_first_fault_ack_<side>_i`. Because
`epoch_handoff_fatal` is latched until cold POR, each leg naturally holds until
consumed. Each payload crosses to clk_sys as a bundled-data hold-until-ack mailbox
(stable-while-valid) — NO free-running multi-bit 2FF.

**Bindable assertions (C3H F-05)**:
- `assert_m12_first_fault_payload_hold_until_ack_hipi` — while
  `m12_first_fault_valid_hipi_o` high, `{code,reqid,addr,syndrome}_hipi` AND
  `m12_first_fault_event_epoch_hipi_o` held stable until `m12_first_fault_ack_hipi_i`;
  `code==0x35`, `reqid==0xF5`, `addr==0`, `syndrome.side==0`.
- `assert_m12_first_fault_payload_hold_until_ack_mem` — the analogous mem-side
  property with `syndrome.side==1`, held until `m12_first_fault_ack_mem_i`.
- `assert_m12_first_fault_no_bundle_spans_two_domains` — each per-side bundle is
  driven only in its own clock domain; no scalar first-fault signal is shared across
  clk_hipi/clk_mem.
- `assert_m12_first_fault_hipi_escape_independent_of_m13_mailbox` (F-07) — the
  hipi-side first-fault crossing is `u_ff_cdc_hipi`, bounded even when the M13 ctrl
  data mailbox is busy/EPOCH_DRAIN/EPOCH_FATAL.
