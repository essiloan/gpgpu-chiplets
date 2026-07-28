---
title: "M14 dram_stack_controller — MAS"
module_id: M14
module_name: dram_stack_controller
clock_domain: clk_mem
status: complete
revision: "mas-v5-g3-fix-round-c3f-2026-07-13-h01-first-fault-payload-leg"
parent_authority: "../../arch_spec/SYS/dram_stack_controller_contract.md, ../../arch_spec/SYS/dram_timing_refresh_ras_model.yaml"
---

# M14 dram_stack_controller — MAS

AXI4 slave (1024-bit) on clk_mem. 32-context scheduler (24R/8W). Open-row cache + refresh/scrub/repair/thermal-throttle. SECDED ECC (128-bit slices × 8 = 1024-bit). Drives the project-defined wide-TSV blackbox (M15) with a tagged write-completion handshake.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_mem | rst_mem_n | M02 | |
| current_epoch_i[15:0] | in | 16 | clk_mem | rst_mem_n | M02 epoch bus | **C3H F-03** clk_mem current_epoch source; M14 stamps this into first_fault_event_epoch_o ATOMICALLY at fault detection so the M05 aggregator can drop a stale (cross-reset-boundary) event. |
| s_axi_*_i/_o | in/out | AXI4 slave (1024-bit, from M10 fabric) | clk_mem | rst_mem_n | M10 | |
| dram_wide_tsv_*_o | out | 1228 (cmd16 + cmd_tag8 + addr48 + cmd_valid1 + wdata1024 + wmask128 + wvalid1 + rready1 + wr_rsp_ready1) | clk_mem | rst_mem_n | M15 | controller→blackbox half of the wide-TSV bundle; per-field manifest in mas/interfaces/wide_tsv.yaml |
| dram_wide_tsv_*_i | in | 1114 (cmd_ready1 + wready1 + rdata1024 + rdata_tag8 + rvalid1 + rresp2 + rpoison1 + ecc_status16 + bist_repair_status8 + thermal40 + wr_rsp_valid1 + wr_rsp_tag8 + wr_rsp_code2 + wr_rsp_poison1) | clk_mem | rst_mem_n | M15 | blackbox→controller half; per-field manifest in mas/interfaces/wide_tsv.yaml |
| dram_wide_tsv (aggregate) | — | 2342 (1228 out + 1114 in; separate unidirectional; NO time-mux) | clk_mem | rst_mem_n | M15 | |
| dram_init_done_o | out | 1 | clk_mem | rst_mem_n | to M05 (snapshot) | BISR/repair complete |
| thermal_throttle_o[1:0] | out | 2 | clk_mem | rst_mem_n | to M05 | throttle level (L1 @ 85 °C, L2 @ 95 °C); level 2 = THROTTLE_L2_ACTIVE (recoverable) — see RVC-08 split |
| thermal_fatal_o | out | 1 | clk_mem | rst_mem_n | to M05 (via CDC-05) | latched thermal fatal (THERMAL_FATAL_LATCHED); DISTINCT from thermal_throttle_o; clears on cold-POR only — RVC-08 G3 Round C2 2026-07-12 |
| first_fault_valid_o | out | 1 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3F H-01** M14 first-fault event VALID (ECC UCE / refresh fail / address-canonicality violation / write-completion timeout). Asserted with the payload bundle below; hold-until-ack toward the aggregator. Replaces the bare 1-bit `first_fault_o`. |
| first_fault_code_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3F H-01** M14-derived fault_code (encoding = M05 MAS §12). M14 owns: `0x10` ECC_SINGLE_BIT_CORRECTED (CE), `0x20` ECC_DOUBLE_BIT_POISON (UCE), `0x50`/`0x51`/`0x52` thermal (warn/critical/power-emergency), `0x63` CONTROLLER_HANG (write-completion timeout), `0x37` DRAM_ADDR_CANONICALITY (address-canonicality violation on addr[47:30]). **C3G H-01.A**: this code was `0x30` AXI_BURST_ILLEGAL — reassigned to `0x37` DRAM_ADDR_CANONICALITY per arch_spec/ID/error_code.yaml fault_code_numeric_map (0x30 is now M08-only, resolving the L-01 dual-owner). |
| first_fault_reqid_o[7:0] | out | 8 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3F H-01** requester_id (M05 MAS §13): transaction faults (ECC/canonicality on a specific AXI beat) → the offending downstream AXI ID (the AXI BID/RID of the faulting context, `0x00`–`0x17`). Non-transaction (thermal, controller_hang) → reserved log codes `0xF1` (thermal) / `0xF4` (controller_hang). |
| first_fault_addr_o[63:0] | out | 64 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3F H-01** faulting DRAM physical address (the canonical DPA `addr[29:0]` zero-extended to 64; for canonicality violations, the raw offending `addr[47:0]`). `0` for non-address faults (thermal). |
| first_fault_syndrome_o[31:0] | out | 32 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3F H-01** ECC syndrome: `{ecc_status[15:0], failing_slice_index[3:0], reserved}` — the 16-bit slice status + first-failing slice for ECC faults; `0` for non-ECC faults. |
| first_fault_event_epoch_o[15:0] | out | 16 | clk_mem | rst_mem_n | to M05 fault aggregator (via CDC-05) | **C3H F-03** per-producer event epoch: M14 stamps current_epoch_i[15:0] into envelope[167:152] ATOMICALLY at fault detection; NOT back-filled at aggregation time. |
| first_fault_ack_i | in | 1 | clk_mem | rst_mem_n | from M05 LEG_MEM sub-aggregator (via CDC-05) | **C3H F-05/F-01** hold-until-ack: M14 holds first_fault_valid_o + the payload bundle + first_fault_event_epoch_o stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). Crosses clk_mem↔clk_sys via the existing CDC-05 req/ack mailbox (no multi-bit 2FF of the raw fields). |
| perf_counters_o[31:0] | out | 32 | clk_mem | rst_mem_n | to M05 | bandwidth / row-hit / queue depth |

## 2. Protocol / reset-epoch behavior
- AXI4 slave: accepts AW/W/B/AR/R; 32-context scheduler (24R/8W) with RR + bounded FP override.
- **8W capacity contract (RVB-01 G3 Round C1 2026-07-12)**: M14's write-completion pending-tag table has depth 8 (one entry per in-flight W context). M10 may issue up to 24 concurrent AW into the same slave, but M14 accepts at most 8 concurrent AW into its W pool. **When all 8 W contexts are occupied, M14 asserts `s_axi_awready=0`** — this is legal AXI backpressure (the AXI4 spec explicitly permits AWVALID/READY backpressure at any time, including across a clock edge). M14 does NOT accept a 9th AW until at least one W context is freed by a B_EMIT retirement (gated on a matching `wr_rsp_tag`). Each accepted AW has a finite path bounded by `WR_RSP_TIMEOUT_CYCLES = 4096`, so the 8 W contexts always drain in bounded time — the `awready=0` backpressure therefore CANNOT deadlock: every occupied W context eventually frees (either by matching wr_rsp → B_EMIT, or by wr_rsp_timeout → first_fault + the AW is left outstanding but the W context is reclaimed for the timeout-fault handler). The 9th-AW stall at M14 propagates back through M10 to the GPGPU/HIPI masters as legal AXI backpressure (SYS-021/031: NOT a frozen-core modification). This contract is FROZEN per RVB-01.
- **Write completion (C-02 closure)**: M14 emits an AXI B beat for an AW ONLY after observing `wr_rsp_valid` from M15 with a `wr_rsp_tag` matching the tag assigned at cmd-issue time. AXI B resp ← `wr_rsp_code` (00 OKAY / 01 EXOKAY / 10 SLVERR / 11 DECERR). AXI B poison ← `wr_rsp_poison`. No B is ever synthesized speculatively; a write-completion timeout raises `first_fault` and leaves the AW outstanding (no fabricated B).
- **Address canonicality (M-02)**: `addr[29:0]` is the canonical DPA in 1:1 bijection with the geometry in `dram_stack_geometry_and_address_map.yaml` (64 banks / 4 layers / 32 contexts). `addr[47:30]` MUST be zero; any non-zero high-bit pattern raises `first_fault` and aborts the transaction (no address alias).
- Refresh/scrub cadence frozen (OI-MEM-005): refresh interval = 7.8 µs per bank (32 cycles @ 500 MHz per refresh command); scrub cadence = 4 ms full sweep; repair policy = post-BISR row/column remap; thermal throttle threshold = 85 °C → level 1 (QoS downshift), 95 °C → level 2 (stall new issues; persistent → `first_fault`).
- **ECC (H-03)**: SECDED 128-bit slices (8 slices per 1024-bit word). `ecc_status` is 16 bits = 8 slices × 2 bits/slice, encoding `{00 clean, 01 CE (correctable), 10 UCE (uncorrectable), 11 reserved}`. Slice `s` status occupies `ecc_status[2s+1 : 2s]`. CE: single-bit corrected + logged in ECC syndrome CSR. UCE: `rpoison` (read) / `wr_rsp_poison` (write) asserted, AXI R/B SLVERR propagated, `first_fault` raised, first-failing slice recorded.
- **Thermal (M-01; RVC-08 G3 Round C2 2026-07-12 split)**: `thermal` is 40 bits = 5 dies × 8-bit signed Celsius (die 0 = base/interface, dies 1–4 = data dies). Die `d` temperature occupies `thermal[8d+7 : 8d]`. M14 compares each die against 85 °C (warn → WARN_L1) and 95 °C. The thermal FSM splits the former overloaded `THROTTLE_L2_FATAL` into **THROTTLE_L2_ACTIVE** (>=95 °C, recoverable; observable via `thermal_throttle_o=level 2` AND `thermal_fatal_o=0`; recovers on <85 °C sustained 100k cycles → WARN_L1) and **THERMAL_FATAL_LATCHED** (persistent >=95 °C for >`THERMAL_FATAL_PERSIST_CYCLES`=10_000 cycles while in THROTTLE_L2_ACTIVE; observable via `thermal_fatal_o=1`; clears on cold-POR only). The latch is independently observable from the throttle level. See FSM.md §5.
- Reset: drain 32 contexts (or timeout-poison) before assert; BISR reload on mem_init.

## 3. Key parameters / dependencies (frozen this round per OI-MEM-005 + G3 Directed Fix A)
- CONTEXTS = 32 (24R/8W)
- REFRESH_INTERVAL_CYCLES = 3900 (7.8 µs × 500 MHz)
- SCRUB_FULL_SWEEP_CYCLES = 2_000_000 (4 ms × 500 MHz)
- THERMAL_WARN_C = 85, THERMAL_THROTTLE_C = 95, THERMAL_FATAL_PERSIST_CYCLES = 10_000 (RVC-08 split: >=95°C for >10k cyc while THROTTLE_L2_ACTIVE → THERMAL_FATAL_LATCHED)
- THERMAL_DIE_COUNT = 5 (1 base/interface + 4 data dies)
- ECC_DATA_WIDTH = 128, ECC_CHECK_BITS = 9 (per slice), ECC_SLICES = 8
- ECC_STATUS_WIDTH = 16 (8 slices × 2 bits/slice)
- THERMAL_WIDTH = 40 (5 dies × 8-bit signed Celsius)
- ADDR_WIDTH = 48, CANONICAL_DPA_BITS = addr[29:0], ADDR_HIGH_ZERO_BITS = addr[47:30]
- WR_RSP_TIMEOUT_CYCLES = 4096 (write-completion watchdog; expires → first_fault, no fabricated B)
- OPEN_ROW_CACHE_DEPTH = 64 (one per bank; 64 banks per dram_stack_geometry_and_address_map.yaml)
- **RVB-01**: W_PENDING_TABLE_DEPTH = 8 (one entry per in-flight W context; 8W cap is FROZEN). M10 may issue up to 24 concurrent AW but M14 backpressures (`s_axi_awready=0`) at 8 occupied. The 8W cap + WR_RSP_TIMEOUT_CYCLES bound together guarantee deadlock-freedom (no 9th-AW stall can hang).
- Dependencies: M02, M10, M15, M05 (status via CDC-05).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M14-F01 | SYS-024 | 1024-bit AXI4 slave + wide-TSV native (1 base + 4 data dies); 2342-bit bundle with tagged write-completion |
| REQ-M14-F02 | SYS-030 | 32-context scheduler + open-row + refresh/scrub |
| REQ-M14-F03 | SYS-062 | SECDED ECC (8 slices × 2-bit ecc_status) + CE correct-and-log + UCE poison + first-fault |
| REQ-M14-F04 | SYS-015 | drain 32 contexts or timeout-poison on reset |
| REQ-M14-F05 | SYS-064 | thermal throttle (5 dies × 8-bit; 85/95 °C thresholds) + QoS downshift |
| REQ-M14-F06 | SYS-058 | BISR reload + repair on mem_init (with explicit FAIL path) |
| REQ-M14-F07 | SYS-024 | tagged write-completion handshake gates AXI B (no speculative B); address canonicality check on addr[47:30] |
| REQ-M14-F08 | SYS-021/031/024 | RVB-01 (G3 Round C1 2026-07-12): 8W-capacity contract — write-completion pending-tag table depth=8; `s_axi_awready=0` asserted when all 8 W contexts occupied (legal AXI backpressure, NOT a 9th-AW acceptance); each accepted AW bounded by WR_RSP_TIMEOUT_CYCLES=4096 so the 8 contexts always drain (no deadlock); every accepted AW gets exactly one wr_rsp by tag (wr_rsp_tag ↔ AXI BID one-to-one) |
| REQ-M14-F09 | SYS-062/014 | **C3F H-01** M14 first-fault producer leg: `first_fault_valid_o` + `{first_fault_code_o, first_fault_reqid_o, first_fault_addr_o, first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 fault aggregator (via CDC-05). Replaces the bare 1-bit `first_fault_o`. See §5. + first_fault_event_epoch_o[15:0] (F-03, stamped from current_epoch_i) + first_fault_ack_i (F-05 hold-until-ack); 168-bit envelope frozen atomically at fault detection, held until ack. |

## 5. First-fault producer leg (C3F H-01)

M14 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator (via the existing CDC-05 crossing). It replaces the bare 1-bit
`first_fault_o`; M14 now sources the record fields it owns. The aggregator merges
this with the other producer legs into the single 152-bit
`first_fault_evt_payload_i[151:0]` consumed by M05 (M05 MAS §11.3; fault_code
encoding = M05 MAS §12; requester_id = M05 MAS §13).

| Field | M14 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M14-derived (M05 MAS §12): `0x10` CE, `0x20` UCE/poison (§2 ECC H-03), `0x50/0x51/0x52` thermal (§2 M-01 thermal split), `0x63` CONTROLLER_HANG (WR_RSP_TIMEOUT_CYCLES write-completion timeout, §2 C-02), `0x37` DRAM_ADDR_CANONICALITY (addr[47:30] canonicality violation, §2 M-02; **C3G H-01.A** reassigned from `0x30`). | never 0 on a real M14 fault |
| `requester_id[7:0]` | Transaction faults (ECC/canonicality tied to a beat) → the offending AXI BID/RID (`0x00`–`0x17`). Thermal → `0xF1`; controller_hang / write-completion timeout → `0xF4` (M05 MAS §13 reserved log block). | — |
| `address[63:0]` | Faulting DRAM PA: canonical DPA `addr[29:0]` zero-extended; for a canonicality violation, the raw offending `addr[47:0]`. | `0` for thermal (non-address) faults |
| `syndrome[31:0]` | ECC syndrome: `{failing_slice_index, ecc_status[15:0]}` (16-bit slice status + first-failing slice). | `0` for non-ECC faults |
| `launch_sequence[31:0]` | M14 does not own launch sequence; the aggregator fills it (0 for a pure-DRAM fault). | M14 contributes 0 |
| `reset_cause[7:0]` | M14 does not own reset-cause; the aggregator fills it from the M02/M04 reset leg. | M14 contributes 0 |

**Hold-until-ack toward the aggregator**: M14 holds `first_fault_valid_o` high AND
holds the payload bundle plus `first_fault_event_epoch_o` stable from assert until
the aggregator/CDC-05 mailbox acknowledges via `first_fault_ack_i`. At most one
un-ACKed first-fault event; a second distinct fault is held off until the current
one is consumed. The existing CDC-05 crossing carries this handshake (clk_mem →
clk_sys); the payload bundle is stable-while-valid so it crosses safely as a mailbox
(no multi-bit 2FF of the raw fields). The full 168-bit envelope {event_epoch[15:0],
launch_sequence=0, fault_code, requester_id, address, syndrome, reset_cause=0} is
frozen ATOMICALLY at fault detection (single write-enable), event_epoch =
current_epoch_i sampled at capture (F-03 real epoch source), not back-filled.

**Bindable assertion (C3F H-01)**: `assert_m14_first_fault_payload_hold_until_ack`
— while `first_fault_valid_o` is high, the four payload fields AND
`first_fault_event_epoch_o` are held stable until `first_fault_ack_i`.
