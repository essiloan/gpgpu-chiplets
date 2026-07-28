# HANDOFF — chiplet → bba-guru-rtl

> One-page brief. Read this first, then `ready-for-rtl.md` for the full contract.

**Stage**: architect → rtl (ready-for-rtl opened — Iter3+Iter4 revision cycle)
**Date**: 2026-07-07 (Beijing)
**Spec review**: Pass 5 PASS — 0 critical / 0 high / 2 medium / 1 low

## What was built

A 2.5D chiplet AI inference acceleration system. Two physical chiplets in a
package, connected by a 72-lane HIPI die-to-die link:

- **Compute chiplet** (`chiplet_top`): hosts a frozen Ventus GPGPU (M02), a
  memory_d2d_bridge (M03) that converts the GPU's TileLink-like host interface
  to AXI5 and forwards it through a HIPI endpoint (M04) and electrical PHY
  (M05) to the memory chiplet.
- **Memory chiplet** (`memory_chiplet_top`): hosts a HIPI endpoint (M11), a
  memory_proxy_model (M12) wrapping the frozen DRAM_AXI_VIP (M13, 256 MB,
  1024-bit AXI4). M12 contains a new `axi_burst_reshape` (M12a) that converts
  the bridge's 8×128b AXI5 burst into the VIP's native 1×1024b single beat.

Architectural highlights:
- **Compute fabric**: Ventus GPGPU @ 1 GHz core_clk (frozen black-box), 1024-bit
  TileLink-like A/D channels, 16-bit source IDs compressed to 8-bit AXI IDs via
  a 32-entry source_id_table (M03b) with 2-stage F2a/F2b pipeline (FEAS-02 fix).
- **Memory hierarchy**: GPU → bridge → HIPI link → memory_proxy → 256 MB
  DRAM_AXI_VIP. 48-bit global address space, 28-bit local VIP address (256 MB).
- **IO ring** (4 sides): N = host (JTAG, CSR, host_req/rsp, IRQs), S = HIPI
  (72-lane TX/RX p/n, sideband, hipi_clk), E = clocks/test (PLL ref, scan, BIST),
  W = power/spare.
- **Clock domains**: 6 — core_clk 1 GHz, hipi_logic_clk 2 GHz (R-06 risk,
  parameterized fallback), hipi_sb_clk 100 MHz always-on, mem_clk 1 GHz,
  csr_clk 500 MHz, host_clk 500 MHz.
- **Target PDK**: ASAP7 7nm.
- **KPIs**: 1 GHz core, 2 GHz HIPI logic-PHY, 128 GB/s local mem peak BW,
  ≥60% bridge utilization (10k-cycle windowed microbench), BER ≤ 1e-15 (analytic).
- **Area / Power**: 20 mm² / 30 W budgets.

## What's NEW in this revision cycle (Iter3 + Iter4)

User ordered 7 architectural fixes before re-handoff; Iter3 closed all 7 plus
Iter4 closed 7 mechanical regressions found in Pass 4 review:

1. **`bridge_error_policy`** (top-level JSON object, 5 categories: BRIDGE_DECODE,
   BRIDGE_TIMEOUT, HIPI_LINK_ERROR, MEM_ECC_FATAL, SECURITY_FAULT). Sticky
   host-visible `BRIDGE_ERROR_STATUS` (5-bit, W1C), per-category irq, fatal
   blocks new `tl_a` within 4 cycles. D beats with `tl_d_param[0]=1` are
   poison/completion-only — the frozen GPU does NOT decode this as error
   (COV-05 closed). Replaces un-testable R-05 "param[0] means error".
2. **`register_blocks[]`** (4 blocks / 19 registers machine-readable CSR contract):
   hipi_csr, bridge_csr, proxy_csr, debug_dfx. Each register has offset, name,
   width, access, reset, clock, side_effects, description; block-level base,
   owner_module.
3. **`interface.bundles[]`** (27 bundles across 10 new-IP modules): each has
   name, protocol, role, channels, data_width, addr_width, id_width, clock,
   reset, direction_note. Removes wildcard-elided ambiguity (AMB-04 closed).
4. **R-06 timing fallback** parameterized on BOTH endpoints: `PAIF_PIPE_STAGES=4`,
   `HIPI_LINK_FREQ_MHZ=2000/1000`, `HIPI_LANE_COUNT=72/144`, `CRC_PIPE_STAGES=2`.
   `risk_register[0].parameters_enabling_fallback` lists them.
5. **Debug trace window** owner = `debug_dfx_plane` (CON-05 closed). Window at
   `0xFD00_0000_0000`, 4 KB trace FIFO, reachable via `dfx_csr_*` port.
6. **`irq_security_fault`** driver = `memory_d2d_bridge` window-decode violation
   (CON-06 closed). Sets `BRIDGE_ERROR_STATUS[4]=1`.
7. **`link_down_policy`**: 1-cycle source_id freeze, 4-cycle `tl_a_ready`
   deassertion (was 16 — FEAS-05 closed), per-category disposition (DECODE/
   SECURITY→fatal-halt+poison-D; TIMEOUT→retry MAX_RETRY=2 then fatal; LINK_ERROR
   →drain or wait link_recovery_timeout=1024; MEM_ECC→fatal-halt), timeout
   formula `2*(HIPI_RTT+MEM_LAT+ARQ_DEPTH*ARQ_RTT)*1.25 ≥ 165`.

## The 5 frozen modules (READ-ONLY)

| Path | Module |
|------|--------|
| `designs/chiplet/rtl/gpgpu/top/GPU.sv` | M02 GPU |
| `designs/chiplet/rtl/gpgpu/top/SM_wrapper.sv` | GPU internal |
| `designs/chiplet/rtl/gpgpu/L2cache/Scheduler.sv` | GPU internal |
| `designs/chiplet/rtl/gpgpu/L2cache/SourceA.sv` | GPU internal |
| `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv` | M13 DRAM_AXI_VIP |

**DO NOT regenerate, rename, or resize these.** Instantiate as black box.

## Freshness check (recompute before reading MAS)

```
mas.md   sha256 = c8e6d07e0af1f4b9fb163ff5a490af43b978498e74134a4ef996b1d18671f4aa
mas.json sha256 = e0e2579363fcd66e2586d018a54eb6350ded472c1df2e05198506ba0e32dead7
                 (Nix-style self-blank convention — see ready-for-rtl.md §11)
```

If either drifts, STOP and reopen `arch-needs-fix`.

## Read order for RTL guru

1. `designs/chiplet/.handoff/ready-for-rtl.md` — full handoff (this is the contract)
2. `designs/chiplet/mas/mas.md` — canonical microarchitecture (human-readable)
3. `designs/chiplet/mas/mas.json` — port/parameter/CDC/CSR/bundle/error-policy contract (machine-readable)
4. `designs/chiplet/mas/module_tree.md` — module hierarchy
5. `designs/chiplet/mas/fsm/*.md` — 5 FSMs (boot, hipi_link, bridge_outstanding, source_id_alloc, hipi_elec_phy_training)
6. `designs/chiplet/mas/datapath/{read_path,write_path,csr_control_plane}.md`
7. `designs/chiplet/mas/spec_review.md` §8 carry-forward list (~11 residuals at MEDIUM/LOW)

## Top caveats from spec review (read §8 of spec_review.md for full list)

1. **`bridge_error_policy` is binding** (`mas.json bridge_error_policy`, mirrored
   in `mas.md §5.7`): 5 sticky bits in `BRIDGE_ERROR_STATUS`, per-category irq,
   fatal blocks new `tl_a` within 4 cycles. D beats with `tl_d_param[0]=1` are
   poison/completion-only — frozen GPU does NOT decode this as error.
2. **`link_down_policy` is binding** (`mas.json link_down_policy`, mirrored in
   `mas.md §5.8`): 1-cycle source_id freeze, 4-cycle `tl_a_ready` deassertion,
   per-category disposition. Timeout formula `≥ 165` cyc; current default 4096
   is conservative.
3. **`register_blocks[]` is the CSR contract** (`mas.json register_blocks[4]`):
   4 blocks / 19 registers. Each has the required 9 fields; `block`/`owner_module`/`base`
   are block-level.
4. **`interface.bundles[]` is the wildcard-bundle contract** (27 bundles across
   10 modules). Use these to expand `axi_*`, `csr_*`, `paif_*`, `bumps_*` etc.
5. **R-06 timing risk** (`mas.json risk_register[0]`): keep `PAIF_PIPE_STAGES`,
   `HIPI_LINK_FREQ_MHZ`, `HIPI_LANE_COUNT`, `CRC_PIPE_STAGES` as top-level
   parameters so synthesis can fall back without RTL rewrite.
6. **Bridge utilization test (AMB-01)**: PRD's "≥60%" KPI is precisely defined
   in `mas.json kpi_targets.bridge_utilization_definition` — follow it literally.

## Binding directives (verbatim from mas.json `directive_to_rtl_guru[]`)

See `ready-for-rtl.md` §4 for the 12 binding directives plus the 3 new top-level
JSON objects (`bridge_error_policy`, `link_down_policy`, `register_blocks[]`).
Honor literally.

## Residual findings (carry-forward, ~11 items at MEDIUM/LOW)

All non-blocking. See `ready-for-rtl.md` §8 for the full list with `owner_stage`
and `must_close_before` gate. Highlights: CON-07 (path_exceptions cleanup),
FEAS-06 (TIMEOUT_CYCLES counter gating), COV-03 (MBIST scope), COV-04 (link-loss
recovery latency), AMB-02 (BER Phase 2 HIL), AMB-05 (boot_fsm 4-bit encoding),
AMB-06 (cross-chiplet reset sequencing), CON-08 (host vs local CSR offset).

## Next agent invocation

```
/bba-guru-rtl
```

The RTL guru consumes `mas.md` + `mas.json` + `module_tree.md` + `fsm/` +
`datapath/` and produces `designs/chiplet/rtl/<new-ip>/**` SystemVerilog plus
`file_list.f` and `rtl_artifact.json`. Verification (`/bba-guru-verification`)
sits between RTL and synthesis in the pipeline.
