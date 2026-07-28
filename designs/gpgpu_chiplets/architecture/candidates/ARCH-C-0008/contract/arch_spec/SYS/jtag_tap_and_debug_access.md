---
title: "JTAG TAP & Debug Access (IEEE 1149.1-style; lifecycle-gated)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "dfx_test_access.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §Test access architecture, §Logic-die scan"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-057"
owning_sys_ids: [SYS-057]
owner_role: dft_debug_owner
verification_method:
  - "TAP FSM/instruction assertions"
  - "lifecycle matrix enforcement"
  - "boundary-cell test"
  - "TCK CDC test (TCK → clk_sys single-outstanding)"
  - "LOCKED safe-status-allowlist-only negative test"
implementation_status: authoritative (architecture-style)
evidence_status: architecture-target (no BSDL/pattern yet)
---

# JTAG TAP & Debug Access (M16)

> **Evidence-boundary qualifier (2026-07-12 G3 Round B)**: "IEEE 1149.1-style" throughout this file denotes a **project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow**. Subsequent occurrences of "IEEE 1149.1-style" in this file reference this qualifier.

## 1. Interface (frozen; see top_level_interface_inventory.yaml)

| Signal | Direction | Width | Clock | Notes |
|---|---|---|---|---|
| TCK | input | 1 | self (25 MHz nominal, 50 MHz max) | async to all functional domains |
| TMS | input | 1 | TCK | TAP FSM control |
| TDI | input | 1 | TCK | serial data in |
| TDO | output | 1 | TCK | serial data out |
| TRST_n | input | 1 | async (TAP reset) | async active-low TAP reset; DOES NOT release functional logic; optional per IEEE 1149.1 — project freezes it as a top-level pad |

## 2. TAP controller

- IEEE 1149.1-style FSM (TestLogicReset → RunTestIdle → SelectDr → CaptureDr → ShiftDr → Exit1Dr → PauseDr → Exit2Dr → UpdateDr → SelectIr → ... and IR counterparts).
- Instruction register + data-register mux.
- Boundary-scan register.

## 3. Instruction map

| Instruction | Lifecycle | Effect |
|---|---|---|
| BYPASS | all | safe; 1-bit bypass register |
| IDCODE | all | safe; reads IDCODE |
| SAMPLE_PRELOAD | TEST only | sample boundary cells without EXTEST |
| EXTEST | TEST only | external interconnect test |
| HIGHZ | TEST only | 3-state outputs |
| DBG_ACCESS | DEV explicit auth; LOCKED safe-status allowlist only | TCK→clk_sys async command bridge, 1 outstanding AXI-Lite |
| DFT_CTRL | TEST only | arming audit event |
| MBIST_ACCESS | TEST only | arming audit event |
| STACK_TEST_ACCESS | TEST only | arming audit event |
| HIPI_TEST_ACCESS | TEST only | arming audit event |

## 4. Debug gateway (SYS-052)

- TCK → clk_sys asynchronous command/response FIFO.
- At most one outstanding AXI-Lite transaction at a time.
- Obeys `ctrl_ingress_mux` quiescent ownership handover.
- LOCKED exposes only safe-status allowlist; cannot bypass HIPI policy or static firewall.

## 5. Reset scope separation

- TAP reset (TRST_n or TMS=1 for ≥5 TCK cycles) = TAP controller only.
- System reset (rst_sys_n via clock_reset_manager) = functional logic die.
- DFT test reset (test_reset_n) = DFT network only.
- TAP reset MUST NOT release GPGPU, DRAM, or clear first-fault.

## 6. Cross-trigger / observability

D2D error, memory poison, watchdog, security alert → cross-trigger to trace capture. Trace windows read out via host HIPI or testbench dump (never host ABI backdoor).

## 7. Claim boundary

Architecture-style only. No IEEE 1149.1 compliance claim until BSDL/pattern evidence exists (OI-DFT-001..004). Project-defined boundary-scan structure, NOT a foundry compliance certificate; full IEEE compliance is out of scope for this predictive ASAP7 flow.
