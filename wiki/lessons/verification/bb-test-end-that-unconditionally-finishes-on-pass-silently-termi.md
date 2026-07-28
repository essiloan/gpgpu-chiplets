---
title: bb_test_end that unconditionally finishes on PASS silently terminates the rest of the TB suite
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784833792/release/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-23
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-23T22:03:52.287155+00:00"
---

## bb_test_end() that unconditionally `$finish` on PASS silently terminates the rest of the TB's test suite

### Context
WP-DRAM test package, run-1784833792. The package compiles clean (after one surgical fix for Verilator 5.050 `$random(longint)` lowering) and T_COLD_BOOT reaches BB_TEST_END with verdict=pass — but 6 of 7 declared tests never ran. Their BB_TEST_BEGIN/CHECK/END markers never fired.

### Root cause
`designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-DRAM/src/tb_wp_dram_pkg.sv:42` — `bb_test_end()` calls `$finish` unconditionally on a PASS verdict. So the first test to pass (T_COLD_BOOT at 8us) terminates the entire simulation; the remaining 6 tests (T_WRITE_DISPATCH, T_READ_BACK, T_BID_RID_CONSERVE, T_REFRESH_NO_STARVE, T_LAT_NO_ALIAS, T_RANDOM_TRAFFIC) never get a chance to execute.

The marker protocol's `bb_test_end` is intended to *record* a per-test verdict, not to terminate the simulation. Terminating on PASS is a TB-orchestration defect: it converts a per-test marker into a global sim exit, hiding every test that follows.

### Impact
- WP-DRAM `all_declared_tests_executed` qualification fails (1/7 executed).
- WP-DRAM test_package status = blocked; the dynamic jobs for WP-DRAM are not runnable.
- This is the sole reason WP-DRAM cannot contribute to requirement closure (58/81 reqs mapped_not_executed).
- Owner = verification (TB). NOT rtl-needs-fix. RTL bytes unchanged.

### Fix
`bb_test_end` must record the verdict and return; only the top-level orchestrator (or an explicit `$finish` after the last test) may terminate the simulation. Equivalently: a PASS must advance to the next test, not exit. The fix is one-line: remove the `$finish` from the PASS branch of `bb_test_end`.

### Generalization
Any per-test marker helper that has a side effect on global simulation state (time advance, `$finish`, `$stop`, disable of a clock) is an orchestration hazard. The marker protocol contract is "record, do not steer." A helper that both records AND steers will, by construction, hide every test after the first PASS — and because the first test is usually the simplest bring-up test, the hidden tests are exactly the corner-case tests the suite exists to catch. This is the TB-side mirror of the "early-$finish hides later failures" RTL anti-pattern.

### Detection
`all_declared_tests_executed` qualification + per-test BB_TEST_BEGIN/CHECK/END marker trace must be verified by the regression stage before any package can reach pass. A package whose declared test count > observed marker count is blocked regardless of the verdict of the tests that did fire.

### Source
- designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-DRAM/package_evidence.json (finding WP-DRAM-F02, classification tb_orchestration_defect, severity high)
- designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-DRAM/src/tb_wp_dram_pkg.sv:42
