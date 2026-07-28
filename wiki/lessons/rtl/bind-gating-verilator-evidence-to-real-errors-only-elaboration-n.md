---
title: Bind gating Verilator evidence to real-errors-only elaboration not the Wall warning pass
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-23
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: tool-recipe
stage: rtl
captured_at: "2026-07-23T17:55:49.514711+00:00"
correlation_id: RTL-C-0030
---

## Context
RTL-C-0030 (gpgpu_chiplets) release fan-in. The RTL profile is compile-only;
verilator top elaboration is the gating static evidence.

## Pitfall
verilator under `-Wall` exits `rc=1` on cosmetic warnings
("Exiting due to N warning(s)"). If that `-Wall` run is recorded as the GATING
`tool_evidence` with `expect_rc=0`, `assemble_rtl_report.py`'s HV-MIRROR-01
`tool_verdict_ok` predicate forces `lint_clean=false` — even though the top
elaborates with 0 REAL errors (MULTIDRIVEN=0, no PORTSHORT).

## Fix
Bind the GATING verilator evidence to the real-errors-only clean elaboration:
`--lint-only` with `-Wno-<cosmetic classes>`, `expect_rc=0`. Keep the `-Wall`
pass as an ADVISORY entry with `expect_rc=1` so cosmetic warnings are still
visible but never gate `lint_clean`.

## Companion rule
slang used-before-declaration under `default_nettype none` is a FATAL error
that two-pass verilator masks. slang is the authoritative license-free gate for
that class — run the slang 0-err check as a peer to the verilator elaboration,
do not rely on verilator alone.
