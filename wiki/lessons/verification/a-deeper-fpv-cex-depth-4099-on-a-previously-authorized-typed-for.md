---
title: A deeper FPV CEX (depth 4099) on a previously-authorized typed-formal-debt property supersedes the prior shallow-depth authorization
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
captured_at: "2026-07-23T22:03:55.132668+00:00"
---

## A deeper FPV CEX (depth 4099) on a previously-authorized typed-formal-debt property supersedes the prior shallow authorization

### Context
Formal stage, run-1784833792, candidate RTL-C-0030 (RTL bytes unchanged from prior rounds). The canonical must_prove partition set is 13 properties (FIREWALL, LAUNCH_GATE, FIRST_FAULT, M11_FAIL_CLOSED, WCMR1, ...). Result: 0/13 proven, 13/13 not_run, 0 falsified at the canonical-partition layer.

Separately, the formal worker's sub-aspect CEX layer reported 4 worker-subaspect counterexamples, ALL routed verification-owned (ghost-harness / ghost-SVA, not RTL):
- G_BIND (general binding lemma) — CEX at depth ~4099
- P_ALLOC_SINGLE_ARM — verification-owned ghost-harness CEX
- P_SCHED_SINGLE_EMIT — verification-owned ghost-harness CEX
- M13 P1 (hipi cross-domain) — verification-owned ghost-harness CEX, a recurring artifact

### Root cause / mechanism
G_BIND was previously authorized as typed-formal-debt on the basis of "0 CEX to depth ~85." The current round's worker ran the same property to depth ~4099 and produced a CEX. A deeper CEX supersedes a shallower "clean-to-depth" authorization: the prior typed-debt was predicated on a bounded search that did not reach the counterexample. The new CEX may still be a ghost-harness artifact (binding too weak, missing assume), but it MUST be re-adjudicated before any release — you cannot carry a "0 CEX to depth ~85" authorization forward once a depth-4099 CEX exists on the same property.

This is NOT a confirmed RTL defect (RTL bytes unchanged; the formal report's `change_request.rtl_needs_fix = false`). It IS a FORMAL_HARNESS_REAUTHORIZATION_REQUIRED blocker: the typed-debt ledger entry for G_BIND must be re-authorized or the property re-proven/withdrawn before the formal lane can fan-in as valid.

### The three other CEX
P_ALLOC_SINGLE_ARM, P_SCHED_SINGLE_EMIT, and M13 P1 are all classified verification-owned ghost-harness CEX (worker-subaspect, not canonical must_prove). They require re-adjudication of the harness/SVA, not RTL. The M13 P1 hipi cross-domain CEX is a recurring artifact (appeared in prior rounds, re-classified verification-owned each time) — it should be either fixed in the harness or formally retired with a documented reason, not re-discovered every round.

### Impact
- formal must_prove 0/13 proven → formal_quality dimension cannot pass on canonical partitions (this round the spine read formal as not-required-by-profile due to a candidate-binding gap; substantively the formal lane is blocked).
- FORMAL_PARTITION_MISSING: FIREWALL, LAUNCH_GATE, FIRST_FAULT, M11_FAIL_CLOSED not run.
- WCMR1 not_run (worker flagged `rerun_wcmr1_with_external_watchdog: true` — prior WCMR1 hit the JasperGold per-property time-limit wall; needs an external wall-clock watchdog, not a re-spawn).
- 4 worker-subaspect CEX all need harness re-adjudication.

### Generalization
Typed-formal-debt authorization is DEPTH-BOUNDED. A "proven to depth N" or "0 CEX to depth N" authorization is invalidated by any subsequent run that reaches a CEX at depth > N on the same property. The debt ledger MUST record the depth bound alongside the authorization; a re-run that exceeds the bound automatically re-opens the property for adjudication regardless of whether the new CEX is a ghost. Carrying a shallow-depth authorization forward into a deeper run without re-adjudication is the formal equivalent of trusting a producer's self-report.

Concretely: when a formal worker reports a CEX on a property that has a live typed-debt authorization, the release worker MUST check (a) the authorized depth bound, (b) the CEX depth, and (c) re-open the property if CEX-depth > authorized-depth. The authorization is not a durable pass; it is a bounded deferral.

### Detection
The formal report's `change_request.escalate_user_for_typed_debt_reauthorization` list is the authoritative signal: any property named there has a live CEX that collides with a prior authorization and must be re-adjudicated (user gate) before the formal lane can fan-in. A release audit that ignores this list and promotes on the prior authorization is fail-open.

### Source
- designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/verif_formal_report.json (metrics.must_prove_total=13, must_prove_proven=0, must_prove_not_run=13; change_request.escalate_user_for_typed_debt_reauthorization=[G_BIND, P_ALLOC_SINGLE_ARM, P_SCHED_SINGLE_EMIT]; run_missing_canonical_partitions=[FIREWALL, LAUNCH_GATE, FIRST_FAULT, M11_FAIL_CLOSED]; rtl_needs_fix=false)
- designs/gpgpu_chiplets/verification/runs/run-1784833792/debt_reconciliation.json
