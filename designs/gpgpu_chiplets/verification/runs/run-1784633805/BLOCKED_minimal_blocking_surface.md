# RTL-C-0020 verification — BLOCKED (minimal blocking surface)

run-1784633805, rtl_candidate_id=RTL-C-0020 (M14=abbb8ad6, M15=b6e64603). Independent,
fail-closed, no RTL-stage / RTL-C-0019 PASS inherited. All lanes terminal. Verdict:
**BLOCKED → no accepted verification candidate, no test_report.json, no ready-for-synth,
no synthesis.**

## Passed gates (positive — does NOT unblock)
- Entry identity: RTL-C-0020 d-2d80003b, M14 abbb8ad6, M15 b6e64603, sole delta vs
  RTL-C-0019 = dram_stack_controller.sv, 285 frozen GPU + ARCH/PRD/MAS + .claude zero-drift.
- Mutation-hook audit: VW/VB/VR ifdef'd, inactive in clean build (clean lint 0 errors).
- Parser-normalization gate: 1-line `default_nettype none→wire` diff saved
  (`formal/parser_normalize.diff`); slang/Verilator clean on exact product RTL ⇒ no
  implicit net introduced/masked.
- **VERI-1216 = 0 on exact RTL-C-0020** (Jasper parse, rc=0, elab_ok).
- Dynamic core (WP-DRAM): smoke/S14/S16/S17/S18/S21/S22/S23 PASS; S18 ledger
  `became_due=82 ret_pulses=82 dropped=0 leaked_lat=0` (host vs autonomous, 0 cross-class).
- Formal WCOMPLETION core: P5_NO_DUE_LOST + P6_NO_DOUBLE_ENQUEUE PROVEN (multi-index).

## Minimal blocking surface
1. **Coverage BLOCKED (no clean DB)** — WP-DRAM build is functional-only (no `--coverage-*`
   flags); WP-LINK/COMPUTE/CTRL/SYS absent. line/branch/toggle null; gate 9 (90/80/70)
   unevaluable. (Lane C, fail-closed.)
2. **SYS-001..081 closure BLOCKED** — no RTL-C-0020 records; verified=0, blocked=81
   (authority = 81; 75-item derived denominator rejected); M11/M17/M18 deferred.
3. **Formal re-bind INCOMPLETE** — formal lane stopped before parse_jasper aggregation; its
   orphaned WCOMPLETION jg_console was harvested + killed at the INIT-depth wall.
   - PROVEN on RTL-C-0020 (multi-index): P5_NO_DUE_LOST, P2_TSVRVALID_NO_WRITE_CLEAR,
     P6_NO_DOUBLE_ENQUEUE, P7_DECR, P7_SAT, P_META_STABLE_SLOT, P_META_STABLE_ID,
     P1_WRITE_COMPLETION_SOURCE, P3_COMMIT_BOUNDARY, P_SCHED_NO_DROP_SOLO. VERI-1216=0.
   - **2 "cex" adjudicated NON-defects**: both at 4099 cycles (INIT-depth wall ~4097),
     reached via the incidental P1_WRITE_COMPLETION_SOURCE:precondition1 trace —
     (a) g_gbind[0].GBIND_LEMMA_0 = the OPEN G_BIND per-index lemma; (b) P_ALLOC_SINGLE_ARM
     = allocator precondition needing >4097 setup cycles. Neither is a functional
     counterexample; dynamic S18/S21 independently prove the allocator (0-leak). **No
     rtl-needs-fix; RTL-C-0020 stays accepted.**
   - NOT finalized: must-prove aggregation, C0019→C0020 FIFO sequential equivalence, MR1
     machine ruling, G_BIND closure — carry to next round.
4. **Formal debt OPEN** — G_BIND/P4_CREDIT/A_NO_MW2/A_NO_MW4 (gate 8); not machine-closed.
5. **MR1 UNDETERMINED** — gate 7 ruling not completed; stays PENDING / non-equivalent-not-caught
   (NOT benign; not removed from the mutation denominator).
6. **WP-{LINK,COMPUTE,CTRL,SYS} TB-compile debt** (pre-existing) — blocks full 6-WP+E2E
   dynamic + coverage collection.

## Flow
verif_flow_state: FAILED_TECHNICAL; dynamic/formal/coverage/release = blocked.
events.jsonl seq 10 COVERAGE_BLOCKED + seq 11 RELEASE_BLOCKED.

## Next (verification-owned, before re-running /bba-guru-verification)
Build coverage-instrumented DBs for all 6 WP + E2E on RTL-C-0020 (add `--coverage-*` +
`verilator_coverage` to WP-DRAM; clear WP-LINK/COMPUTE/CTRL/SYS TB-compile debt); emit
`contract/{verification_plan.json, requirement_verification_map.json}` binding SYS-001..081
to RTL-C-0020; complete the formal re-bind (must-prove suite + FIFO equivalence + MR1
ruling + G_BIND per-index). No rtl-needs-fix from RTL-C-0020 DRAM.
