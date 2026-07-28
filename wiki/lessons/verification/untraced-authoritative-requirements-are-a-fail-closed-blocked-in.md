---
title: Untraced authoritative requirements are a fail-closed BLOCKED_INPUT never a shrunk denominator
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pattern, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: pattern
stage: verification
captured_at: "2026-07-21T14:00:31.792457+00:00"
---

## Symptom
The release fan-in blocked on requirement closure because the authoritative requirement set is
SYS-001..081 (81 items, PRD.md B), but `requirement_traceability` carries only SYS-001..075 (75
rows). SYS-076..081 (6 new-required items from idea/07) have NO owning_artifact /
implementation_object / test row.

## Root cause pattern
A late idea revision added 6 authoritative requirements upstream (architecture/PRD), but the
traceability YAML was never extended. The verification contract stage correctly refused to either
(a) silently drop the denominator to 75, or (b) self-map the 6 to a test/property/coverpoint —
either would be fabrication. It classified them as BLOCKED_INPUT / TRACEABILITY_DEBT with
owner=architecture, route=arch-needs-fix.

## Rule
Authoritative-requirement count is owned upstream (PRD/architecture). When the traceability source
row-count < authoritative total, the missing rows are a fail-closed BLOCKED_INPUT to be routed to
the owning stage — NEVER absorbed by shrinking the denominator or auto-mapping. The release
conservation must still sum to the authoritative total (81), with the untraced items counted as
`blocked`, not dropped.

## Do NOT
Do not "round down" the requirement denominator to the mapped count to make coverage math look
closable. The 6 untraced requirements stay in the 81-item conservation as `blocked`.
