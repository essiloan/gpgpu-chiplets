---
title: "JasperGold on this box: proxy-clear, nettype-normalize, and abstract behavioral memory before FPV"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-16
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: tool-recipe
stage: verification
captured_at: "2026-07-16T13:51:12.882542+00:00"
---

## Context
Re-verification of RTL-C-0009. JasperGold 2026.03 must-prove on the DRAM control FSM
(P_DRAM_INIT_PROGRESS, P_READY_STABLE over M14 dram_stack_controller + M15
dram_stack_blackbox). Three distinct JasperGold-on-this-box walls hit in sequence.

## Wall 1 — lowercase proxy env kills the session server
`FLEXnet ERROR(-5): No such feature exists` + `session_ FATAL: proxy type is invalid`.
Fix: clear http_proxy / https_proxy / all_proxy in the jg SUBPROCESS env only (never the
global shell). Uppercase variants are fine; the lowercase trio breaks the session server.

## Wall 2 — `input logic` ports under `default_nettype none` rejected (VERI-1906)
jg `-sv09`/`-sv12` reject data-type-only ports under `default_nettype none`, even though
the RTL is legal SV2012 and Verilator/slang accept it. An external `default_nettype wire`
preamble file does NOT help — the file's own internal `none` directive overrides it at
parse time. Fix: analyze a nettype-NORMALIZED copy (change ONLY the opening
`default_nettype none` → `wire`, emit a 1-line unified diff proving zero logic change;
the file must already elaborate clean under Verilator so it has no implicit-net reliance).
This is a documented verification-owned tool-portability transform; frozen RTL is untouched.

## Wall 3 — behavioral memory model state explosion (the blocker)
After walls 1+2 cleared, jg elaboration was OOM-killed (UNIX signal 9, 8.07 GB peak RSS)
building the DRAM state space, because dram_stack_blackbox is a behavioral memory model
with a large sparse storage array (`sparse_entry_t store_q[0:255]`, 1121 bit/entry, packed
struct). The storage array is IRRELEVANT to the init/refresh control-FSM properties.
Attempted `-bbox_a 64` did NOT reach it — jg's RAM extraction (VERI-2571) does not
recognize a packed-struct array as a RAM, so array-blackboxing skips it.

## Rule
To formally prove CONTROL properties on a module that embeds a large behavioral memory:
abstract the storage BEFORE elaboration — blackbox the storage sub-module
(`elaborate -bbox_m <mod>`), or override the depth PARAMETER for formal
(`-parameter SPARSE_DEPTH 4`; the control FSM is depth-independent), and set a
per-property proof time limit. A packed-struct storage array will NOT be caught by
`-bbox_a` — parameter-reduction or module-blackboxing is required.

## Disposition
When the abstraction cannot be made to fit host RAM, record the properties as not_run
with failure{class:ENV_TOOL, owner:infrastructure} — NOT as RTL falsification, NOT as
proven. Here the same DRAM init/refresh fix (A) was independently and comprehensively
verified DYNAMICALLY (WP-DRAM 5/5 obligations + WP-SYS E2E DRAM-serves-traffic), so the
formal gap is a tool-capacity limit, not a correctness gap. 7/9 must-prove DID prove
(all P-COMPUTE properties, unbounded/Infinite, 0 CEX).
