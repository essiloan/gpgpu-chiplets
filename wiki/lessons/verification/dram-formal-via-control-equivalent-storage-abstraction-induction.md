---
title: DRAM formal via control-equivalent storage abstraction + induction steering
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/verif_formal_report.json"
source_quality: internal-derived
last_verified: 2026-07-17
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/verification]
confidence: high
design: gpgpu_chiplets
kind: tool-recipe
stage: verification
captured_at: "2026-07-17T03:40:19.932959+00:00"
---

## Context
gpgpu_chiplets RTL-C-0009 DRAM formal (P_DRAM_INIT_PROGRESS, P_READY_STABLE) would not
converge on the unmodified full-storage M15 (1h07min / 583GB / no verdict on a 1510GiB host)
because the 256×1096-bit behavioral storage array explodes the state space.

## Lesson (reusable)
When a must-prove property is control-plane only, close it with a **validated
control-equivalent storage-data abstraction**, not brute force:
1. Prove via cone-of-influence (from RTL text) that the storage DATA content is outside the
   property's COI (here: only back-edge was store.check→ecc_ue→ue_count, handled by a
   conservative symbolic cutpoint = over-approximation).
2. Build a verification-owned abstract module cutting ONLY data content to free symbolic
   inputs; keep FSM/timers/counters/handshake/address-bookkeeping bit-identical.
3. Discharge soundness with an original-vs-abstract **control-projection miter** at reduced
   depth (SPARSE_DEPTH=4), proving the COI-critical registers equivalent (0 CEX).
4. **Induction steering is the key lever**: `set_engine_mode {Hp N Tri}` proves inductive
   safety properties in <1s that bounded BMC spins on forever due to a deep INIT counter
   (4094 cyc). The properties never need to reach that depth.
5. Prove teeth with negative mutations (each caught by exactly its target property).
6. evidence_grade = "formal-proven" + qualifier
   "formal-proven-on-validated-control-equivalent-storage-abstraction" — never claim the
   full behavioral array itself was proven unabstracted.

Result: 9/9 must-prove PROVEN, 0 CEX, non-vacuous, both mutations caught.
