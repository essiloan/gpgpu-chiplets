---
title: "M01 gpgpu_chiplet_top — Verification"
module_id: M01
status: complete
revision: "mas-v3-g3-completion-round-c3i-f05-intra-leg-arbitration"
---

# M01 gpgpu_chiplet_top — Verification

## 1. Stable assertion IDs

| ID | Assertion | Maps to REQ |
|---|---|---|
| assert_m01_top_no_combinational_io_path_1 | no top-level input pad combinationally drives a top-level output pad | REQ-M01-F02 (SYS-055) |
| assert_m01_top_clock_roots_internal_2 | clk_sys/clk_gpgpu/clk_mem/clk_hipi are sourced only from M02 outputs, never from pads | REQ-M01-F05 (SYS-071) |
| assert_m01_top_por_routes_to_m02_3 | por_n is wired only to M02.rst_n_i + M16/M17 test_reset path; never directly to functional logic | REQ-M01-F06 (SYS-073) |
| assert_m01_top_data_plane_gated_4 | data_plane_enable asserts only after sys_boot_done && dram_init_done && hipi_link_ready | REQ-M01-F02 (SYS-020) |
| assert_m01_top_no_dvfs_5 | no strap/CSR/live-mux selects a non-CLKPLAN_F0_500 profile | REQ-M01-F07 (SYS-074) |
| assert_m01_top_18_modules_instantiated_6 | exactly M02..M18 are instantiated once each (no banned topology) | REQ-M01-F01/F03 (SYS-001/020/021) |
| assert_m01_irq_common_clock_loss_clockless_7 | **M-04 Round C3D**: `M02.common_clock_loss_fatal_ref_o` propagates to the `irq` pad through a purely combinational OR (no clk_sys flop in its path) and asserts `irq` even with clk_sys held static; the term BYPASSES IRQ_MASK (irq asserts on common-mode loss regardless of mask). Note: this does NOT violate assert_1 — the OR source is an INTERNAL ref-domain sticky register (M02 output net), not a top-level INPUT pad. | REQ-M01-F09 (M-04) |
| assert_m01_pin_count_unchanged_8 | **M-04 Round C3D**: aggregate top-level pad count stays 2645 (the common-mode-loss irq reuses the existing single `irq` pad; no new pad added) | REQ-M01-F09 (M-04) |
| assert_m01_ff_intra_leg_total_order_9 | **C3I F-05**: for each multi-member leg (LEG_MEM, LEG_GPGPU, LEG_HIPI, LEG_CTRL, LEG_DFT) the frozen intra-leg member order (§5.1) is COMPLETE and NON-DUPLICATED — every member has a distinct priority rank, no rank is shared, no member is unranked. LEG_MEM=[M14>M10>M09_mem>M12_mem], LEG_GPGPU=[M08>M09_gpgpu], LEG_HIPI=[M11>M12_hipi], LEG_CTRL=[M06>M07>M16>M13], LEG_DFT=[M17>M18]. | REQ-M01-F09 (F-05) |
| assert_m01_ff_intra_leg_same_cycle_winner_unique_10 | **C3I F-05**: when ≥2 members of the SAME leg assert first-fault valid in the same cycle, EXACTLY ONE event (the highest-priority member per §5.1) is captured into that leg's 168-bit envelope — no torn/merged field set, no double-capture. | REQ-M01-F09 (F-05) |
| assert_m01_ff_intra_leg_selected_source_only_ack_11 | **C3I F-05**: only the winning (captured) member of a leg receives its `*_ack` for that capture; losing members do NOT see an ack and hold their event stable until a later cycle (or are bounded-ack-dropped per the existing bounded_progress rule). No loser is silently acked/dropped without the bounded rule. | REQ-M01-F09 (F-05) |

## 2. Coverage points (line/branch/toggle/expr/fsm) mapped to REQs

- Port-direction toggle coverage on all 2645 logical top-level pads (recomputed 2026-07-12: TSV=2342, DFT=22) → REQ-M01-F01/F02.
- Expression coverage on `data_plane_enable` AND-gate → REQ-M01-F02.
- M01 itself has no FSM (helper logic only); FSM coverage inherits from M03/M11/M04.

## 3. Directed tests

- `m01_boot_to_operational`: por_n deassert → ref_clk valid → expect data_plane_enable assertion after full boot sequence.
- `m01_banned_topology_absent`: post-synthesis module-inventory scan; reject if any banned module (Compute Chiplet 0/N, NPU, PCIe, UCIe, CXL, etc.) appears.
- `m01_por_resets_all_domains`: por_n pulse → all 4 rst_*_n assert within 1 ref_clk cycle.
- `m01_no_runtime_clock_mux`: write CSR bits targeting clock control → expect fault/DECERR (no live mux exists).
- `m01_common_clock_loss_irq_clockless` (M-04 Round C3D): drive `M02.common_clock_loss_fatal_ref_o=1` while holding clk_sys fully stopped and IRQ_MASK set to mask all normal sources → expect `irq` pad asserts (clockless, unmaskable path). Then clear via cold-POR → expect `irq` deasserts. Confirm the normal clk_sys masked path is unaffected when the common-mode term is 0. (assert_m01_irq_common_clock_loss_clockless_7).
- `m01_ff_intra_leg_arbitration` (C3I F-05): for each multi-member leg, assert first-fault valid on ≥2 members in the SAME cycle → expect the §5.1 highest-priority member's envelope captured, exactly one, and only that member acked; losers hold or bounded-ack-drop. Sweep every adjacent pair per leg (e.g. LEG_CTRL: {M06,M07},{M07,M16},{M16,M13}, and the full 4-way) to exercise the total order. (assert_m01_ff_intra_leg_total_order_9 / _same_cycle_winner_unique_10 / _selected_source_only_ack_11).

## 4. Formal targets

- Prove `data_plane_enable` cannot assert until all three pre-conditions hold (inductive proof).
- Prove no top-level combinational IO path (genus lint + JasperGold combinational-loop check).
