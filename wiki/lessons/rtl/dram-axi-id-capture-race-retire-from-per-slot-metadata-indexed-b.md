---
title: "DRAM AXI-ID capture race: retire from per-slot metadata indexed by latency-tag, not a global latched ID"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-18
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-18T05:02:41.601252+00:00"
---

# DRAM AXI-ID capture race — retire from per-slot metadata indexed by latency-tag

## Symptom
Independent verification of `RTL-C-0012` (DRAM slot-metadata fix) uncovered a deeper
race: `dram_stack_controller` line 831 returned the **live global** `aw_id_q`/`ar_id_q`
as the AXI response ID on TSV dispatch retire. Because `aw_id_q` is re-latched on every
AXI accept, and a single per-direction latched register is also unsafe (24 back-to-back
slot allocations can each overwrite it long before the prior dispatch fires), the retire
path could return the wrong ID → AXI interleaving contract violation → test_package
hang (RTL-C-0013).

## Root cause
The retire path was sourcing its ID from a value that is **mutable after the request
that it is supposed to identify**. Any "one global latched ID per direction" approach
is fundamentally unsafe on a 24-slot allocator.

## Race-free fix
Carry the originating **slot index** alongside the latency tag (`lat_slot_q[tsv_rtag]`),
and at retire read the **per-slot** `txn_id_q[lat_slot_q[tsv_rtag]]` metadata.
The slot is held `txn_valid_q[s] = 1` from alloc → retire, so `txn_id_q[s]` cannot
drift between dispatch and retire. Same-cycle alloc + dispatch NBAs all commit at
end-of-cycle; retire reads the committed value many cycles later.

## Evidence
- `designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv:252` — `lat_slot_q` declaration
- `designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv:869` and `:904` — TSV dispatch
  captures `free_slot` into `lat_slot_q[tsv_wtag]` / `lat_slot_q[tsv_rtag]`
- `designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv:556` and `:566` — B/R retire
  reads `txn_id_q[lat_slot_q[tsv_rtag]]`

## General rule
For any TSV/AXI bridge with a slot-based allocator: **the retire path must source its
response ID (and any per-request metadata) from a per-slot array indexed by the latency
tag's slot field, never from a global register that can be re-latched while outstanding
dispatches are still in flight.** A "one latched ID per direction" register is *only*
safe when the FIFO depth is 1.

## Pitfall to remember
Independent re-verification of a "closed" RTL fix (here: RTL-C-0012) can surface a deeper
race that the original fix missed. Always re-probe shared mutable state on the retire path
of a multi-slot dispatcher, even after the slot-allocation fix has shipped.
