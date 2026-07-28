---
title: First-fault aggregator leg fed by UNDRIVEN per-field nets while producer drives only a packed payload -> rand-reset garbage validity loses priority arbitration (lint-clean, functional bug)
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-23
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-23T06:01:28.453661+00:00"
correlation_id: d-e2188f595beedab7e52292ea
---

## Summary
M01 first-fault aggregator's LEG_SEC consumed per-field nets
(`m04_ff_valid` / `m04_ff_code` / `m04_ff_reqid` / `m04_ff_addr` /
`m04_ff_syndrome` / `m04_ff_event_epoch`) that were DECLARED but NEVER driven,
because the M04 producer (`security_policy_agent`) exposes ONLY a packed
168-bit `first_fault_evt_payload_o`. Undriven nets pass slang/lint, but
Verilator rand-resets them to garbage, so `ff_valid_sec` was spuriously `1`
and `ff_code_sec` was garbage. A genuinely valid SEC leg (top priority)
therefore lost first-fault arbitration to GPGPU
(`FF_ARB_SEC_PRIORITY` x924 in WP-SYS cold-boot).

## Rule / Fix
When a producer exposes a single packed payload port, source the aggregator
leg DIRECTLY from that payload, exactly like the sibling leg:

- valid = `payload[epoch_field] != 0`
- env   = `payload`

e.g. M03: `m03_ff_valid = (m03_ff_payload[167:152] != 0)`, `env = m03_ff_payload`.

Never wire an aggregator leg from separately-declared per-field nets that
have no driver.

## Detection
This defect class is invisible to per-module lint AND to integrated
elaboration (no MULTIDRIVEN / PORTSHORT). It surfaces only as a functional
priority / conservation checker failure, and only once upstream
(reset / epoch) lets first-fault traffic actually reach the arbiter.

Also: a "SEC-priority passes" verdict can be VACUOUS if the TB never presents
a valid high-priority leg concurrent with a competitor (`multi_prod=0`). A
directed positive-control is required to make the mutation catchable.
