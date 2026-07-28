---
title: "M01 gpgpu_chiplet_top — Microarchitecture Spec"
module_id: M01
module_name: gpgpu_chiplet_top
clock_domain: clk_sys (root)
status: complete
revision: "mas-v3-g3-completion-round-c3i-f02-f05-f10-aggregator-arbitration"
parent_authority: "../../arch_spec/SYS/system_architecture.md §3"
---

# M01 gpgpu_chiplet_top — MAS

Top integration. Exampleizes M02..M18; wires 4 functional clock roots + resets; enables data-plane firewall post-boot; aggregates top-level chip pads (por_n, ref_clk, clk_hipi_sb, HIPI 2.5D bundle, JTAG, scan, dram_wide_tsv, irq). No synthesizable clock divider — 4 roots come from M02/gpgpu_pll_wrapper (hard rule per clock_generation_and_test_clock_contract.md §2a). **C3H F-01/F-02/F-03: M01 is the HOME of the first-fault aggregator (`m01_first_fault_aggregator`, §8)** — it fans in every producer's first-fault bundle (M01 already instantiates every module), synchronizes cross-domain legs through 5 named 168-bit CDC CBBs, does the clk_sys priority-select + event_epoch check + 168→152 strip, and drives M05's single post-arbitration mailbox. M05 remains the CSR sticky-record owner; the aggregator no longer lives in M05.

## 1. Port table (top-level chip boundary)

| Signal | Dir | Width (bits) | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| por_n | in | 1 | async | n/a | n/a | only top-level async functional POR input |
| ref_clk | in | 1 | self (25 MHz) | n/a | n/a | sole external reference for gpgpu_pll_wrapper |
| clk_hipi_sb | inout | 1 | self (250 MHz SDR) | n/a | M11 | HIPI sideband |
| hipi_2p5d_external_bundle | inout | 264 | clk_hipi + 4 GHz DDR PHY | rst_hipi_n | M11 | 4 TX + 4 RX × (32+1) IO |
| hipi_tx_fwd_clk[3:0] | out | 4 | self 4 GHz DDR | rst_hipi_n | M11 | PHY forwarded; blackbox |
| hipi_rx_fwd_clk[3:0] | in | 4 | self 4 GHz DDR recovered | rst_hipi_n | M11 | PHY recovered; per-lane |
| TCK/TMS/TDI/TRST_n | in | 4 | TCK 25 nom/50 max | async TRST_n | M16 | IEEE 1149.1-style INPUTS (manifest: mas/interfaces/jtag.yaml) |
| TDO | out | 1 | TCK 25 nom/50 max | async TRST_n | M16 | IEEE 1149.1-style OUTPUT |
| test_mode/scan_clk/scan_enable | in | 3 | scan_clk ≤50 MHz | test_reset_n | M17 | DFT shift |
| scan_in[7:0] / scan_out[7:0] | in/out | 16 | scan_clk | test_reset_n | M17 | 8-bit compressed scan |
| occ_capture / mbist_start / test_reset_n | in | 3 | scan_clk + functional | test_reset_n | M17 | OCC + MBIST + DFT reset; dedicated DFT port total = 22 bits (manifest: mas/interfaces/dedicated_dft.yaml) |
| dram_wide_tsv_logical_bundle | out/in | 2342 | clk_mem | rst_mem_n | M14, M15 | controller→blackbox 1228 (cmd16+cmd_tag8+addr48+cmd_valid+wdata1024+wmask128+wvalid+rready+wr_rsp_ready) + blackbox→controller 1114 (cmd_ready+wready+rdata1024+rdata_tag8+rvalid+rresp2+rpoison+ecc_status16+bist_repair_status8+thermal40+wr_rsp_valid+wr_rsp_tag8+wr_rsp_code2+wr_rsp_poison); separate unidirectional + tagged write-completion; NO time-mux; manifest: mas/interfaces/wide_tsv.yaml |
| irq | out | 1 | clk_sys (normal path) + **clockless OR term (M-04 Round C3D + M-03 Round C3F)** | rst_sys_n | M05 + **M02 common_clock_loss_fatal_ref_o + M02 pll_lock_timeout_fatal_ref_o** | level active-high. The normal contributor is the M05 CSR-maskable interrupt (clk_sys domain, unchanged). **M-04 Round C3D**: `M02.common_clock_loss_fatal_ref_o` (ref_clk_i domain sticky) ORs into this SAME pad COMBINATIONALLY / clocklessly at the M01 pad boundary, BYPASSING IRQ_MASK, so common-mode clock loss is externally observable even when clk_sys is fully stopped. **M-03 Round C3F**: `M02.pll_lock_timeout_fatal_ref_o` (ref_clk_i domain sticky, cold-boot never-lock) ORs into the SAME clockless term — so a PLL that is dead from cold boot (never locks, clk_sys never toggles) is ALSO externally observable. NO new pad — single `irq` pad retained; `aggregate_top_level_pin_count` stays 2645. |

**Internal (not pads)**: clk_sys, clk_gpgpu, clk_mem, clk_hipi (M02 outputs, 500 MHz); rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n (M02 outputs, async assert / per-domain sync release).

## 2. Protocol ordering / backpressure / error / reset-epoch
- **Reset epoch**: global on por_n; per-domain epoch monotonic per SYS-073.
- **Boot order**: por_n → ref_clk valid → M02 lock → rst_sys_n release → M03 policy_start → M04 LC_DECODE → M06 ctrl_ready → M11 sideband → clk_mem → DRAM init → clk_gpgpu → data-plane enable.
- **Error**: first-fault captured by M05; irq raised if unmasked.
- **Common-mode clock-loss irq (M-04 Round C3D + M-03 Round C3F)**: the `irq` pad is driven by `irq = irq_masked_clk_sys | common_clock_loss_fatal_ref | pll_lock_timeout_fatal_ref` where the two ref-domain terms are a purely combinational OR at the pad boundary (no clk_sys flop in their path) sourced from `M02.common_clock_loss_fatal_ref_o` (runtime common-mode loss AFTER a good lock) and `M02.pll_lock_timeout_fatal_ref_o` (cold-boot never-lock, arms at POR). Both terms are UNMASKABLE (bypass IRQ_MASK) and do NOT depend on clk_sys toggling, so a total shared-PLL / clk_sys loss — whether it happens at runtime OR the PLL is dead from boot — is still observable on `irq`. The normal clk_sys-domain masked path is unchanged. On recovery, M02 also syncs the sticky bits back into clk_sys for M05 first-fault/status; the pad assertion does NOT depend on that sync. This adds NO top-level pad (`aggregate_top_level_pin_count` = 2645 unchanged).
- **Backpressure**: top-level does NOT terminate AXI itself — each fabric (M07/M10) handles backpressure internally.

## 3. Key parameters / dependencies
- No module-level params (top is structural).
- Dependencies: instantiates M02..M18 (1 each).

## 4. REQ mapping (SYS→REQ-M01-F##) + acceptance evidence

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M01-F01 | SYS-001 | Top integrates the 18-module canonical hierarchy (system_architecture.md §3) |
| REQ-M01-F02 | SYS-020 | Topology freeze honored: 1 logic die + 1 DRAM stack + HIPI only (no banned topology) |
| REQ-M01-F03 | SYS-021 | frozen GPU (rtl/gpgpu/**) wrapped under M08, not modified |
| REQ-M01-F04 | SYS-024 | dram_wide_tsv_logical_bundle (2342-bit, separate unidirectional wdata+rdata + tagged write-completion; manifest: mas/interfaces/wide_tsv.yaml) wired to M14/M15 |
| REQ-M01-F05 | SYS-071 | 4 functional roots sourced internally from M02 (not pads) |
| REQ-M01-F06 | SYS-073 | Reset sequence delegated to M02 release sequencer |
| REQ-M01-F07 | SYS-074 | No runtime DVFS / strap / live clock mux in top |
| REQ-M01-F08 | SYS-044 | Requirement coverage inherits 75/75 from requirement_traceability.yaml |

## 5. First-fault aggregator home (C3H F-01/F-02/F-03 — `m01_first_fault_aggregator`)

The first-fault aggregator lives in M01 (top integration), NOT M05. This is the natural
home: M01 already instantiates every module (M02..M18), so it has REAL, in-scope input
ports for every producer's first-fault bundle and drives M05's single post-arbitration
mailbox. M05 stays the CSR sticky-record owner. Machine contract:
`mas/interfaces/first_fault_event.yaml` (impl authority) cross-checked against
`arch_spec/ID/error_code.yaml` capture_producers/capture_legs (expected authority).

The aggregator contains four stages:

1. **Per-source-domain N→1 priority-merge sub-aggregators.** One per leg's source
   domain: LEG_SEC(M04), LEG_CTRL(M06/M07/M16/M13), LEG_GPGPU(M08 + M09 gpgpu-side),
   LEG_MEM(M14/M10/M09 mem-side/M12 mem-side), LEG_HIPI(M11/M12 hipi-side),
   LEG_CLK(M02), LEG_DFT(M17/M18). **C3I F-02**: M13's first-fault event is
   clk_sys-native, so it merges in LEG_CTRL (clk_sys same-domain), NOT LEG_HIPI.
   Each sub-aggregator collapses its members to a single 168-bit envelope using the
   frozen **intra-leg member order** below (the third arbitration tier).
2. **Named CDC fan-in CBB instances** (cross-domain legs only) — see §6.
3. **clk_sys combinational priority-select** across the 7 synced leg mailboxes:
   category `security > uncorrectable_data > protocol > availability > thermal_power >
   correctable_data`; ties broken by fixed 7-way leg order
   `LEG_SEC > LEG_MEM > LEG_GPGPU > LEG_HIPI > LEG_CTRL > LEG_CLK > LEG_DFT`;
   first-observed-wins-sticky; set-dominates-clear (RB-08); bounded-ack
   (`FIRST_FAULT_ACK_MAX_CYCLES`=4, drop-ack when the record is full).
4. **event_epoch check + 168→152 strip.** Each producer stamps ITS OWN domain
   `current_epoch` into `event_epoch[167:152]` at event time. Before the strip the
   aggregator compares `event_epoch[15:0]` against the live clk_sys `current_epoch`;
   on mismatch the event is bounded-acked and DROPPED (no stale cross-reset-boundary
   pollution). Only after the epoch check passes does it drop `event_epoch[167:152]`,
   yielding the 152-bit CSR payload driven into M05's mailbox
   (`first_fault_evt_req_i` / `first_fault_evt_ack_o` / `first_fault_evt_payload_i[151:0]`).

Every producer output has a REAL sink port on M01 (§8) — zero dangling.

### 5.1 Frozen intra-leg member order (C3I F-05 — third arbitration tier)

Arbitration is a **3-tier** precedence: (1) **category** priority
(`security > uncorrectable_data > protocol > availability > thermal_power >
correctable_data`), then (2) **cross-leg leg_tiebreak** (the fixed 7-way leg order
`LEG_SEC > LEG_MEM > LEG_GPGPU > LEG_HIPI > LEG_CTRL > LEG_CLK > LEG_DFT`), then
(3) **intra-leg member order** — the frozen per-leg member priority below, applied
inside each stage-1 sub-aggregator when two members of the SAME leg fault the same
cycle. The former undefined "leg-order" term is replaced by this explicit table.

| Leg | Frozen member order (highest → lowest) |
|---|---|
| LEG_SEC | M04 |
| LEG_MEM | M14 > M10 > M09_mem > M12_mem |
| LEG_GPGPU | M08 > M09_gpgpu |
| LEG_HIPI | M11 > M12_hipi  *(M13 REMOVED — now in LEG_CTRL, C3I F-02)* |
| LEG_CTRL | M06 > M07 > M16 > M13  *(M13 added, lowest — C3I F-02)* |
| LEG_CLK | M02 |
| LEG_DFT | M17 > M18 |

The order is complete and non-duplicated within each leg; the highest-priority
member that faults in a given cycle is the one captured into that leg's 168-bit
envelope (same-cycle-winner uniqueness). Losing members hold their event until a
later cycle or are bounded-ack-dropped per the existing bounded_progress rule.
Verification: see verification.md `assert_m01_ff_intra_leg_*`.

## 6. Named 168-bit CDC CBB instances (C3H F-14)

Every CROSS-DOMAIN leg instantiates a named `cbb_req_ack_sync #(DataWidth=168, SyncStages=2)`
inside M01 (hold-until-ack; NO multi-bit free-running 2FF). Same-domain legs (LEG_SEC,
LEG_CTRL — both clk_sys) need no CBB.

| Instance | CBB | DataWidth | SyncStages | From → To | Leg | Note |
|---|---|---|---|---|---|---|
| `u_ff_cdc_gpgpu` | cbb_req_ack_sync | 168 | 2 | clk_gpgpu → clk_sys | LEG_GPGPU | |
| `u_ff_cdc_mem` | cbb_req_ack_sync | 168 | 2 | clk_mem → clk_sys | LEG_MEM | CDC-05 |
| `u_ff_cdc_hipi` | cbb_req_ack_sync | 168 | 2 | clk_hipi → clk_sys | LEG_HIPI | Carries the LEG_HIPI members M11/M12_hipi. **C3I F-02**: M13's first-fault leg is NO LONGER on this CDC — it moved to LEG_CTRL (clk_sys same-domain). This instance is a dedicated first-fault CDC, NOT the M13 120/51 ctrl data mailbox. |
| `u_ff_cdc_dft` | cbb_req_ack_sync | 168 | 2 | scan/functional → clk_sys | LEG_DFT | |
| `u_ff_sync_clk` | cbb_req_ack_sync | 168 | 2 | ref_clk_i → clk_sys | LEG_CLK | M02 ref→sys 2ff-on-recovery; fatal also clockless-OR to irq at M01 pad |

These 5 instances are recorded in the `cbb_req_ack_sync` row of the reused-CBB inventory
(module_tree.md §4, F-14).

## 7. 168-bit envelope layout

`{ event_epoch[167:152], launch_sequence[151:120], fault_code[119:112], requester_id[111:104], address[103:40], syndrome[39:8], reset_cause[7:0] }`
= 16 + 32 + 8 + 8 + 64 + 32 + 8 = **168**. The payload `[151:0]` = the 152-bit CSR record
(unchanged, M05 §11.3). `event_epoch[167:152]` is consumed/checked in the aggregator and
stripped before the M05 mailbox.

## 8. Producer → M01 first-fault input ports (zero dangling)

Each producer presents `{valid, code[7:0], reqid[7:0], addr[63:0], syndrome[31:0], event_epoch[15:0]}`
toward M01 with hold-until-ack, and M01 drives a per-bundle ack back. F-05 dual-domain
split: M09 and M12 each expose TWO independent bundles/acks. (launch_sequence + reset_cause
are filled per `first_fault_event.yaml` fill_ownership: M08 owns launch_sequence, M02 owns
reset_cause.)

**C3I F-10 — named aggregator fill inputs for `[151:120]`/`[7:0]`.** The two
aggregator-filled envelope fields have REAL, named clk_sys-stable source ports (no
dangling fill):
- `launch_sequence[31:0]` → the aggregator reads **M08's `m08_launch_sequence_snapshot_o[31:0]`**
  (M08 MAS §7/§10, clk_sys-stable active LAUNCH_SEQUENCE snapshot; value `0` when no
  launch is in flight). M08's launch decode lives on M07's clk_sys AXI-Lite slave path,
  so this snapshot is already clk_sys-stable and does NOT need a raw multibit CDC (it is
  the same value M08 hands to M05 via the same-domain `m08_launch_accept_seq_i` mailbox).
  The aggregator writes it into envelope `[151:120]` LIVE at aggregation (`fault_atomic:false`).
- `reset_cause[7:0]` → the aggregator reads **M02's `m02_reset_cause_o[7:0]`** (already a
  real M02 port, LEG_CLK domain), written into envelope `[7:0]`.

| Producer bundle | Leg | Source clock | Ack-back port | CDC instance |
|---|---|---|---|---|
| M02 `m02_first_fault_*_o` | LEG_CLK | ref_clk_i/clk_sys | `m02_first_fault_ack_i` | u_ff_sync_clk |
| M04 `m04_first_fault_*_o` | LEG_SEC | clk_sys | `m04_first_fault_ack_i` | none (same-domain) |
| M06 `m06_first_fault_*_o` | LEG_CTRL | clk_sys | `m06_first_fault_ack_i` | none (same-domain) |
| M07 `m07_first_fault_*_o` | LEG_CTRL | clk_sys | `m07_first_fault_ack_i` | none (same-domain) |
| M08 `first_fault_*_o` (GPU wrapper) | LEG_GPGPU | clk_gpgpu | `m08_first_fault_ack_i` | u_ff_cdc_gpgpu |
| M09 `m09_first_fault_*_gpgpu_o` | LEG_GPGPU | clk_gpgpu | `m09_first_fault_ack_gpgpu_i` | u_ff_cdc_gpgpu |
| M09 `m09_first_fault_*_mem_o` | LEG_MEM | clk_mem | `m09_first_fault_ack_mem_i` | u_ff_cdc_mem |
| M10 `m10_first_fault_*_o` | LEG_MEM | clk_mem | `m10_first_fault_ack_i` | u_ff_cdc_mem |
| M11 `m11_first_fault_*_o` | LEG_HIPI | clk_hipi | `m11_first_fault_ack_i` | u_ff_cdc_hipi *(C3I: M11 now stamps the SYSTEM epoch as its event_epoch basis; the clk_hipi→clk_sys crossing via u_ff_cdc_hipi is unchanged)* |
| M12 `m12_first_fault_*_hipi_o` | LEG_HIPI | clk_hipi | `m12_first_fault_ack_hipi_i` | u_ff_cdc_hipi |
| M12 `m12_first_fault_*_mem_o` | LEG_MEM | clk_mem | `m12_first_fault_ack_mem_i` | u_ff_cdc_mem |
| M13 `m13_first_fault_*_o` | LEG_CTRL | clk_sys | `m13_first_fault_ack_i` | none (clk_sys same-domain) |
| M14 `first_fault_*_o` | LEG_MEM | clk_mem | `m14_first_fault_ack_i` | u_ff_cdc_mem |
| M16 `m16_first_fault_*_o` | LEG_CTRL | clk_sys | `m16_first_fault_ack_i` | none (same-domain) |
| M17 `m17_first_fault_*_o` | LEG_DFT | scan/functional | `m17_first_fault_ack_i` | u_ff_cdc_dft |
| M18 `m18_first_fault_*_o` | LEG_DFT | scan/functional | `m18_first_fault_ack_i` | u_ff_cdc_dft |

M01 output toward M05: `first_fault_evt_req_o` → M05 `first_fault_evt_req_i`;
M05 `first_fault_evt_ack_o` → M01 `first_fault_evt_ack_i`;
`first_fault_evt_payload_o[151:0]` → M05 `first_fault_evt_payload_i[151:0]`.

## 9. REQ mapping addendum (C3H)

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M01-F09 | SYS (RAS) | M01 hosts `m01_first_fault_aggregator`: real producer input ports for all 14 producers (§8), 5 named 168-bit CDC CBBs (§6), clk_sys priority-select + event_epoch drop + 168→152 strip (§5), single mailbox to M05. Machine contract: mas/interfaces/first_fault_event.yaml. |
