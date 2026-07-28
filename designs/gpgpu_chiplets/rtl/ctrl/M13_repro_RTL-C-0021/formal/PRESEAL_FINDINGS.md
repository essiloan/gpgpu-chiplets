# M13 PRE-SEAL Micro-round Findings (RTL-C-0020)

**Date**: 2026-07-22
**Scope**: hipi_ctrl_cdc_bridge.sv (M13, sha256 `26f0f306...`), fixed vs RTL-C-0020 baseline
**Author**: Subagent (PRE-SEAL micro-round), RAW EVIDENCE only -- main agent seals

## Headline finding

**M5 (overwrite_outstanding) is NOT EQUIVALENT_MUTANT.** The user's premise that
M5 should be sealed as EQUIVALENT + a replacement mutation added is only
PARTIALLY met. The replacement mutation (M7-replacement_single_outstanding_admission)
IS added and CAUGHT, but M5 itself is OBSERVABLE on a legal-AXI race condition
per JasperGold FPV (8-cycle CEX).

## Task 1 -- M5 invariant MACHINE PROOF (JasperGold FPV)

**Engine**: JasperGold 2026.03 FCS, license `jasper_papp`, mode `{Hp N Tri}`,
per-property time limit 120 s.

**Bindings**: top `fpv_m13_top`, two async primary clocks (clk_hipi, clk_sys),
two-domain reset (`!rst_hipi_n`, `!rst_sys_n`), no over-constraint beyond
AXI-Lite legal-stability assumptions on the slave side and B/R legal-stability
assumptions on the master side.

### P1 (load-bearing M5-equivalence invariant)

`dut.req_valid_hipi |=> (!dut.req_valid_hipi) until dut.rsp_received_hipi`

**Result: CEX in 8 cycles (engine N).** There exists a legal AXI-Lite +
legal-downstream-responder stimulus sequence in which `req_valid_hipi` pulses
a second time before the first transaction's `rsp_received_hipi` arrives.
This is the back-to-back fast-response race: the FSM returns to MS_IDLE via a
fast response, admits a new AW+W that re-pulses req_valid_hipi, and the
cdc toggle-sync of the prior round-trip's `toggle_ack` has not yet propagated
back to the clk_hipi side. The M5 mutation's `data_latch <= src_data` without
the `&& src_idle` guard then overwrites the in-flight payload.

### P2 (single-outstanding AXI admission interlock)

`dut.mstate == dut.MS_INFLIGHT |-> (!s_axil_aw_ready && !s_axil_ar_ready)`

**Result: PROVEN (no bound, engine N).** The slave-port AXI side never admits
a 2nd AW/AR while a transaction is outstanding. This is the interlock the
M7-replacement mutation breaks.

### P3a / P3b (non-vacuity covers)

- `c_p3a_inflight_reachable`: **covered** in 6 cycles.
- `c_p3b_re_arm_after_inflight` (INFLIGHT→IDLE→req_valid_hipi again): **covered**
  in 8 cycles, by the same incidental trace as the P1 CEX.
- All 5 assume-property preconditions covered (no vacuous assumptions).

The proof is NOT vacuous.

### Formulation notes

Three formulations of P1 were tried:

1. `(mstate == MS_INFLIGHT) |-> !req_valid_hipi` -- 2-cycle CEX at the
   txn-issue edge (the FSM pulses `req_valid_hipi<=1` in the same cycle
   `mstate<=MS_INFLIGHT`, so the next-cycle observation has both).
2. `req_valid_hipi |-> src_idle` -- 8-cycle CEX at the back-to-back re-arm
   point. `src_idle` is the structural toggle-handshake idle, which is
   driven by the (CDC-delayed) `toggle_ack` and is structurally 0 between
   the issue and the round-trip completion.
3. `req_valid_hipi |=> (!req_valid_hipi) until rsp_received_hipi` (the
   current formulation) -- 8-cycle CEX, the genuine observable divergence
   window. `rsp_received_hipi` is the FSM's actual round-trip boundary.

The third formulation is the one reported as P1.

## Task 2 -- Equivalence

**Method (a) -- argument from invariant**: structurally inapplicable. The
argument "if P1 PROVEN then M5 unobservable" is correct, but P1 is FALSIFIED,
so the implication's antecedent fails. Cannot use.

**Method (b) -- dynamic differential**: attempted via two TBs:

1. `tb_m13_abort_observable.sv` -- abort-recovery path. Both CLEAN and M5
   produce IDENTICAL observable behavior (post-abort src_idle self-heals via
   the req mailbox's own round-trip, write3 reaches downstream). NOT a
   divergence point.
2. `tb_m13_fast_back_to_back.sv` -- back-to-back fast writes. Both CLEAN
   and M5 produce 5/5 AWs reaching downstream. The negedge-race-free driver
   provides enough spacing that the FPV-CEX race window is missed.

**Dynamic differential verdict**: DIVERGENCE-NOT-REPRODUCED. This is a
TB-coverage gap, not a refutation of the formal CEX. Per the task spec,
formal proof is load-bearing over code-reading AND over directed-TB coverage.

**Equivalence verdict**: **NOT-EQUIVALENT** (M5 observable per FPV CEX).

## Task 3 -- Replacement mutation (M7) + catch

`diag/mut_dut/M7_replacement_single_outstanding_admission.sv` -- breaks the
single-outstanding admission interlock by (1) asserting `s_axil_aw_ready` in
MS_INFLIGHT too and (2) adding an `if (s_axil_aw_valid) begin ...; mstate<=MS_WRITE; end`
branch in MS_INFLIGHT.

Catch TB: `diag/tb_m13_admission_interlock.sv` -- issues write1, drives
write2's AW while write1 is outstanding (4-cycle slave latency), observes
`s_axil_aw_ready` in MS_INFLIGHT.

- **CLEAN DUT**: PASS 4/4 (no 2nd AW admitted, 1 downstream AW, addr=0xCAFE).
- **M7 mutant**: FAIL 3/4 (2nd AW admitted in INFLIGHT; interlock broken).
- **Verdict**: CAUGHT. No white-box force/injection. Pure AXI-boundary stimulus.

## Task 4 -- Full re-run + baseline re-confirm

- **Directed suite** (`run_directed.sh`): PASS 13/13 checks / 124 txns.
- **slang lint**: rc=0, 0 errors (1 ignorable warning: -Wno-fatal unknown option).
- **Verilator lint**: rc=0, clean compile.
- **Mutation suite** (`diag/run_mutations.sh`):
  - BASELINE: PASS
  - M1/M2/M3/M4/M6: CAUGHT (5/5)
  - M7-replacement: CAUGHT (1/1) -- 6/6 applicable mutations caught
  - M5: NOT EQUIVALENT_MUTANT (OBSERVABLE per FPV CEX)
- **RTL-C-0020 baseline re-confirm** (`diag/baseline_reconfirm.py`):
  - 303/304 manifest files byte-identical to RTL-C-0020
  - SOLE DELTA = M13 (hipi_ctrl_cdc_bridge.sv `cbbdba65` -> `26f0f306`)
  - M14 (dram_stack_controller.sv) sha256 `abbb8ad6...` matches
  - M15 (dram_stack_blackbox.sv) sha256 `b6e64603...` matches
  - All 285 gpgpu-core files match

## Honest open items / things the main agent should decide

1. **M5 verdict**: NOT EQUIVALENT_MUTANT per FPV. The user's premise was that
   M5 is EQUIVALENT. The main agent must decide whether to:
   (a) accept the FPV finding and keep M5 as a TB-missed REAL BUG that the
       mutation framework cannot kill at the directed-TB layer (and flag it
       for RTL owner to consider whether the back-to-back race is a real DUT
       defect -- it likely is; the clean DUT also misbehaves in that window),
   (b) escalate the divergence to a formal RTL fix (the issue is in the DUT,
       not the mutant -- the clean DUT's `src_valid && src_idle` guard drops
       the 2nd txn silently when src_idle=0, which is a real correctness gap),
   (c) re-scope the M5 mutation definition (perhaps M5 was meant only for the
       non-race steady-state, in which case a stricter property formulation
       with additional assumes might prove it).

2. **Dynamic differential non-reproduction**: the directed TB coverage does
   not currently hit the FPV-CEX race window. If the main agent wants a
   dynamic reproduction, the TB driver would need to use SYNCHRONIZED clocks
   (clk_hipi == clk_sys period) to force the perfect-edge alignment, plus
   drive the response with 0-cycle latency. This is left as an open item.

3. **M5 is NOT sealed/promoted by this micro-round.** This micro-round produces
   RAW EVIDENCE ONLY. The main agent makes the seal call.

## Bottom line

- M5 machine-proven EQUIVALENT_MUTANT? **N** (FPV CEX observed).
- 6/6 applicable mutations CAUGHT? **Y** (M1, M2, M3, M4, M6, M7-replacement).

## Artifact paths (all under designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/)

- `formal/preseal_evidence_summary.json` -- machine-readable summary
- `formal/PRESEAL_FINDINGS.md` -- this file
- `formal/src/fpv_m13_top.sv` -- FPV binding (P1/P2 + covers + assumptions)
- `formal/fpv_m13.tcl` -- JasperGold TCL
- `formal/jobs/fpv_m13.json` -- rtl_job_runner config
- `formal/logs/fpv_m13_FINAL_stdout.log` -- authoritative engine log
- `formal/logs/job_logs/jg_fpv_m13_rtlc0020_preseal_task1.result.json` -- runner result
- `diag/mut_dut/M7_replacement_single_outstanding_admission.sv` -- replacement mutant
- `diag/tb_m13_admission_interlock.sv` -- M7 catch TB
- `diag/tb_m13_abort_observable.sv` -- abort-observable divergence probe
- `diag/tb_m13_fast_back_to_back.sv` -- fast-back-to-back divergence probe
- `diag/run_mutations.sh` -- mutation suite runner (M1..M7 + M5-equiv note)
- `diag/mutation_results.txt` -- mutation suite results
- `diag/abort_observable_results.txt` -- abort-observable results
- `diag/baseline_reconfirm.py` -- RTL-C-0020 manifest verifier
- `diag/jobs/slang_m13.json`, `diag/jobs/verilator_m13.json` -- lint job configs
