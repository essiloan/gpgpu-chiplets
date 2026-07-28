---
title: "lint-clean+elaborate-clean RTL still shipped 3 functional bugs: DRAM deadlock, doorbell non-atomicity, STATUS CDC"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-16
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-16T07:58:36.949141+00:00"
---

# Pitfall: lint-clean + elaborate-clean RTL still shipped 3 functional bugs

## Summary
RTL-C-0008 passed the full RTL-stage lint gauntlet (slang 0-error, JasperGold
check_superlint structural, xrun elaborate 0-error) and the RTL gate (bb-gate domain=rtl PASS).
Yet simulation and formal verification found 3 functional defects, one CRITICAL:

1. F-WP-DRAM-INIT-DEADLOCK (CRITICAL): REFRESH_DEADLINE(3900) < init threshold(4094).
   The refresh_overdue counter saturates before the DRAM controller reaches READY, causing
   immediate BS_FAILED / ST_FAILED. OP_REFRESH is unreachable from INIT. DRAM never serves
   traffic. Reproduced: job-dram-sim rc=1, M15_NOT_FAILED=FAIL at ~cycle 4094.

2. F-COMPUTE-DUP-FIRE-NO-REJECT (HIGH): Duplicate DOORBELL_FIRE returns OKAY not SLVERR.
   Violates R-CMD-ATOMIC and R-EXACTLY-ONCE. Confirmed by JasperGold formal
   counterexample P_FIRE_RESP_OKAY (depth=1).

3. F-COMPUTE-STATUS-CDC (HIGH): gpu_busy STATUS[0] reads 0 while GPU is active (REV-F-003
   regression). Also BID != AWID and RID != ARID (R-SRC-ID-REMAP violation).
   Confirmed by JasperGold formal counterexamples P_STATUS_BUSY_READS / P_RSP_NONZERO_WHEN_ACTIVE
   / P_BID_MATCHES_AWID / P_RID_MATCHES_ARID (depth=1).

## Rule
**Static gates (lint / elaborate / structural lint) cannot substitute for dynamic simulation
and formal verification.** A design can be structurally correct (no port mismatches, no
multi-drive, no syntax errors) and functionally broken:
- Threshold constants are not type-checked or range-compared by lint
- CDC paths (gpu_busy across clock domains) are invisible to lint
- Response-code semantics (OKAY vs SLVERR) are invisible to lint
- AXI ID passthrough correctness is invisible to lint

## Reinforces
- Memory rule: rtl-gate-does-not-elaborate-top
- Memory rule: dont-dismiss-failing-assertions-as-tb-timing

## Evidence
- designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/verif_dynamic_report.json
- designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/verif_formal_report.json
- rtl_candidate_id: RTL-C-0008 / verif_candidate_id: VER-C-7B25057F1306

## Recommendation
The RTL gate domain=rtl PASSes on isolated per-module lint. Every sub-agent
checklist must include: (a) dynamic sim with assertion checking enabled, (b) formal
must-prove properties for each RTL requirement, and (c) the counter bug class audit
(see threshold-vs-reachability pattern lesson).
