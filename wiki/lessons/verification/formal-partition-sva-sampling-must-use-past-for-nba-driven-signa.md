---
title: Formal partition SVA sampling must use $past() for NBA-driven signals
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784956044/release/release_decision.json"
source_quality: internal-derived
last_verified: 2026-07-25
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-25T06:00:35.758940+00:00"
---

# Formal partition SVA sampling must use $past() for NBA-driven signals

## Context
Verification round run-1784956044 (RTL-C-0031): LAUNCH_GATE partition returned 2 CEX at b=3 on
properties that sampled `db_fire_sys` (a non-blocking-assignment-driven signal) with a cycle-N+1
SVA implication. The RTL was confirmed correct (M13 P_gate_admission_req_mailbox_ready PROVEN),
so the CEX was a TB-SVA sampling artifact, not an RTL defect.

## Lesson
When an SVA property references a signal driven by NBA (`<=` in a clocked always block), the
property must sample the prior-cycle value via `$past(sig)` or use an explicit `@(posedge clk)`
pre-condition — never a raw same-cycle implication. The NBA value is only observable one cycle
later, so a same-cycle `A |-> B` where B reads an NBA-driven signal produces spurious CEX at
shallow bound. This applies to JasperGold FPV and to any SVA used as a checker.

Pitfall: cross-domain `until <signal>` properties can also give a spurious persistent CEX — use a
pure-clk form for the gate lemma (the M13 P_GATE pattern from RTL-C-0020).

## Trigger
- bba-guru-verification formal worker authoring LAUNCH_GATE / FIREWALL / CDC SVA properties
- bb-invoke-jaspergold when a partition returns shallow-bound CEX on NBA-driven signals

## Source
designs/gpgpu_chiplets/verification/runs/run-1784956044/release/release_decision.json (VB-002, RTL-C-0031)
