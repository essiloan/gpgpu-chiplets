---
title: Do not waive a 2x toggle deficit or an UNEVALUABLE build-failed WP at verification release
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
captured_at: "2026-07-21T14:00:31.680539+00:00"
---

## Symptom
E2E integration coverage for gpgpu_chiplets sat at line 77.87% / branch 77.38% / toggle 30.30%
against profile targets 90 / 80 / 70 (system-gpgpu-no-uvm). 14 coverage holes; WP-SYS scope
UNEVALUABLE because its 6 E2E scenarios failed to build (CL-SYS-BUILDFAIL).

## Root cause pattern
Toggle coverage is the dominant gap (30% vs 70) and per-WP toggle is uniformly low
(WP-DRAM 19.5%, WP-LINK 27.8%, WP-COMPUTE 33%, WP-CTRL 42%). This is a genuine stimulus gap, not a
measurement artifact — the frozen-GPU core is already excluded from the denominator
(`EXC-FROZEN-GPGPU-CORE`, ARCH-owned), so the low numbers reflect real unexercised wrapper/
integration logic. A build-failed WP (WP-SYS) makes its whole scope UNEVALUABLE, which silently
caps the achievable aggregate.

## Rule
Coverage closure cannot be waived at release when (a) toggle is >2x below target and (b) a whole WP
is UNEVALUABLE from a build failure. Fix the E2E build first (so WP-SYS becomes measurable), then
target toggle stimulus. Never let a build-fail masquerade as "coverage almost met."

## Do NOT
Do not open a coverage waiver to cross a >2x toggle deficit, and do not treat an UNEVALUABLE scope
as 0%/100% — it is neither; it is a fail-closed hole.
