---
title: Continuous-posedge SVA sampling vs discrete driver-loop scoreboard sampling causes spurious-sticky-FF false positives
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-24
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-24T17:19:55.423020+00:00"
---

# Continuous-posedge SVA sampling vs discrete driver-loop scoreboard sampling causes spurious-sticky-FF false positives

## Context
- Stage: verification (RTL-C-0031 release audit, run-1784907886)
- Design: gpgpu_chiplets
- Source artifact: designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json

## What happened
WP-LINK SVA `SVA_NO_SPURIOUS_FF_0X35` fired during `legal_phase` against the M13
hipi_ctrl_cdc_bridge. The SVA samples continuously on every `posedge clk_hipi`,
treating any cycle where a sticky first-fault payload register holds a non-zero
value as a violation. The directed TB's scoreboard samples the same field only on
discrete driver-loop iterations (when the driver actually issues a transaction).
So the same byte sequence looks like a spurious-FF when sampled continuously but
like a clean transaction when sampled discretely. The package self-classified
the verdict as `rtl_needs_fix` on the basis of the continuous SVA, but the
formal P_gate_admission_req_mailbox_ready was PROVEN on the canonical C31 bytes
and the M13 bytes are byte-identical C30↔C31.

## Why it matters
- The same artifact (sticky register + driver-loop update pattern) produces two
  opposite verdicts depending on sampling granularity. A blind trust of the SVA
  fire would have escalated an rtl-needs-fix that the formal proof contradicts.
- A blind trust of the formal proof would have masked a potential TB-SVA-scope
  escape. The correct resolution is a **contract-valid CEX replay** against the
  canonical MAS assumptions — not a verdict flip from a single source.

## The rule
When a directed-TB SVA fires on a sticky register whose update semantics are
"hold until next driver-loop iteration", and a formal property on the same
module is PROVEN, **do not** classify the verdict on the SVA fire alone.
Either:
1. Sample the scoreboard continuously (so the SVA and scoreboard see the same
   thing) — typically by moving the check out of the driver loop and into a
   continuous `always @(posedge clk)` monitor; OR
2. Scope the SVA's `disable iff` to driver-loop-confirmed phases only, so the
   SVA cannot fire between driver iterations when the sticky register is
   legitimately holding a value.

Then run a contract-valid CEX replay against the canonical MAS assumptions. If
the CEX reproduces against the canonical assumptions, escalate rtl-needs-fix.
If it does not, the verdict is verification-owned (TB-SVA scope).

## Reproduction / detection
- For any SVA of the form `a_no_spurious_*` that targets a sticky register
  (a register whose next-state depends on its own current state holding),
  inspect the driver loop: does the driver issue a transaction every cycle, or
  only on discrete iterations? If the latter, the SVA will fire on every
  between-iteration cycle and produce a false positive.
- A formal PROOF of an equivalent admission/liveness property on the same
  module is strong evidence the SVA is over-scoped.

## Minimum-fix surface (for the harness / TB author)
- bb-generate-tb should emit a default `disable iff (!driver_loop_active)` for
  any SVA targeting a sticky register, with an explicit `// STICKY_SCOPE`
  comment so the scope is auditable.
- bb-invoke-xcelium should report the sampling granularity (continuous vs
  discrete) per SVA so the release audit can flag the mismatch.

## Source
- designs/gpgpu_chiplets/verification/runs/run-1784907886/release/verification_release_report.json
- designs/gpgpu_chiplets/verification/runs/run-1784907886/release/release_decision.json (VB-004)
