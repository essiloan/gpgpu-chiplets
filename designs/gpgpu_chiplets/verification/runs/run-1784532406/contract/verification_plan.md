# GPGPU Chiplets -- Verification Plan (run-1784532406, RTL-C-0017)

- **plan_id**: `5ed4ffae3722cb0bbaaac269cc83ef4e467e4c82d921cf09fde892682411e595`
- **profile_id**: `system-gpgpu-no-uvm` (single threshold/method authority)
- **methodology**: `directed_sva_scoreboard_no_uvm` (no-UVM per ADR-009)
- **rtl_candidate_id**: RTL-C-0017 (digest `d-8c0f7e254f5765db53669a93`)
- **sole delta vs RTL-C-0016**: `rtl/dram/dram_stack_controller.sv`

## 1. Coverage targets (from profile ONLY)

| metric | target | scope |
|---|---|---|
| line | >=90 | system |
| branch | >=80 | system |
| toggle | >=70 | system |

Formal policy: required=True; must-prove sets: R-AXI-CHANNEL, R-CTRL-INGRESS, R-CMD-ATOMIC, R-HIPI-REPLAY, R-SRC-ID-REMAP, R-EXACTLY-ONCE
Denominator exclusion: `EXC-FROZEN-GPGPU-CORE` (frozen GPGPU core)

## 2. Work packages (disjoint write-sets)

| package | scope | change_authority |
|---|---|---|
| WP-DRAM | Real M14 dram_stack_controller + M15 dram_stack_blackbox; B/R FIFO stress (depth 8/24); 8 RTL-stage ... | editable |
| WP-COMPUTE | Compute-path E2E; gpgpu_subsystem_wrapper (M08) + gpgpu_tl_to_axi_adapter; first-fault 168-bit reach... | editable |
| WP-CTRL | Control-plane ingress (ctrl_ingress_mux M03 + axil_ctrl_fabric_1m2s); CSR bank; security_policy_agen... | editable |
| WP-CLK | clock_reset_manager + 4×500 MHz async domains (clk_sys/clk_gpgpu/clk_mem/clk_hipi); reset order sys→... | editable |
| WP-LINK | HIPI endpoint + CDC (M11/M12); Packet/CN/CRC9/ARQ (no ECC10/FEC); duplicate-transport cached complet... | editable |
| WP-SYS | System-level E2E coverage (SYS-001..081 mutual-exclusion); firewall default-deny + aperture overlap ... | editable |

## 3. Six E2E scenarios (preserved)

| scenario | description |
|---|---|
| E2E-COLD-BOOT | reset sequence + clock-alive + reset release + reset_epoch bump |
| E2E-MODEL-PROVISION | HIPI bulk model load + size/rev check + fence + ownership handover HOST→DEVICE |
| E2E-KERNEL-LAUNCH | doorbell launch + descriptor atomicity + exactly-one side effect + first completion |
| E2E-DECODE-EXEC | GPGPU compute warp execution + mem R/W via adapter/scoreboard + source-ID remap |
| E2E-COMPLETION-READ | result-ready + completion readback + first-fault 168-bit reachability + BID/RID |
| E2E-DRAIN-RESET | drain/cancel/reset-recovery + stale-response rejection + CDC reset epoch |

## 4. Clock/reset contract

| domain | freq | reset |
|---|---|---|
| clk_sys | 500 MHz | rst_sys_n |
| clk_gpgpu | 500 MHz | rst_gpgpu_n |
| clk_mem | 500 MHz | rst_mem_n |
| clk_hipi | 500 MHz | rst_hipi_n |

Reset release order: sys -> hipi -> mem -> gpgpu
CDC matrix: CDC-01, CDC-02, CDC-03, CDC-04, CDC-05, CDC-06, CDC-07, CDC-08, CDC-09

## 5. Requirement map summary

- in-scope total: **75**
- mapped: **75** (every in-scope requirement has an evidence owner + >=1 testpoint)
- unmapped in-scope: **0** (non-zero fails the contract gate)
- RTL dynamic closure candidates: **59**
- external-evidence-owner tagged (DFT/PPA/PKG/KPI/SEC-review): **16** -- NOT counted as RTL dynamic closure
- verified / closed: **0 / 0** -- mapped != closed (refactor plan 5.11)

## 6. WP-DRAM focus (RTL-C-0017 core change)

- B-response FIFO depth = 8 (= wr_pending cap; credit invariant b_fifo_cnt <= wr_pending <= 8)
- R-response FIFO depth = 24 (= AXI_TXN_SLOTS slot-bounded max outstanding reads)
- AXI4 stability SVAs: BVALID && !BREADY |=> $stable({BID,BRESP}); R equivalent
- Retire-by-unique-token preserved through FIFO head ownership
- Exactly-one terminal response per accepted request; no overwrite/underflow/orphan/duplicate/lost
- 8 RTL-stage negative mutations (M1..M8) wired into WP-DRAM regression manifest
- T9 (tag_wrap witness attribution) + T18 (random_stress driver) TB fixes

## 7. Threshold conflicts / blockers

None. Profile is the sole threshold authority; seed and traceability carry no competing numbers.
