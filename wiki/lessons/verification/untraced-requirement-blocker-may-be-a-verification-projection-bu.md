---
title: untraced-requirement blocker may be a verification projection bug not an arch gap
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-21T15:01:41.152486+00:00"
---

# An "untraced requirement" blocker may be a verification-side projection bug, not an architecture gap

## Context
gpgpu_chiplets RTL-C-0020, verification run-1784633805, Lane C adjudication. A prior release pass
routed SYS-076..081 as an arch-needs-fix (6 authoritative requirements with "no traceability rows").

## What actually happened
The sealed authority (`mas.json` `requirement_traceability.items` + `PRD.md` §B) carried ALL 81
requirements (SYS-001..081), and each of SYS-076..081 was COMPLETE (owner + method + gate). There was
no architecture owner/method/gate gap at all. The blocker was fabricated downstream:
- the staged `traceability.json` projected only a stale 75-row yaml, and
- `emit_derived.py` hard-coded a `TRACEABILITY_DEBT_SYS_076_081` block and never read `mas.json`.

Recompiling via the authoritative `compile_plan.py` yielded 81/81 mapped, `unmapped_debt=0`,
contract status=passed. The arch-needs-fix was RETRACTED as a misjudgment.

## Rule
Before routing a "missing/untraced requirement" to arch-needs-fix, RE-READ the sealed authority
(mas.json + PRD), not just the staged/projected derived view. A derived projection that reads a stale
source (or hard-codes a debt list) will manufacture a phantom architecture gap. Fail-closed on a
projection you can re-derive is a verification-owned bug, not an upstream authority gap. Recompute from
the authoritative source before escalating across a stage boundary.

## Detection
Diff the projected traceability row-count against the sealed mas.json item count; if the projector has
a hard-coded DEBT_IDS list, treat it as suspect and make it data-driven.
