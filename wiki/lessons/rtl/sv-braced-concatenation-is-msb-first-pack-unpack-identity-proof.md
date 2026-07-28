---
title: "SV braced concatenation is MSB-first: pack/unpack identity proof over ALL fields is the discriminating test"
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-24
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-24T13:48:27.898074+00:00"
correlation_id: dd52838f7d6e293ab021223268e1bbcbdc2d4dee11881aa1bf224da38338c85b
---

# SystemVerilog `{a,b,c}` concatenation is MSB-first — pack/unpack identity proof is the discriminating test

## Context
RTL-C-0031 fixed a 349-bit concatenation-order vs extraction-range mismatch in
`designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv` (the M08 launch doorbell bundle).
The C30 packing listed `db_wg_id` FIRST in `{...}`, which under SystemVerilog MSB-first
concatenation semantics placed it at bits [348:317]. But the unpacker read
`gpu_wg_id = db[31:0]`, so EVERY kernel launch returned a permuted wg_id
(observed `0x20000001` instead of `0xA005`).

## Lesson
1. **SystemVerilog `{a, b, c}` concatenation places the FIRST-listed element at the MSB end
   and the LAST-listed element at bit `[width(last)-1 : 0]`.** A common bug is to write the
   packing concat in "natural reading order" while the field-extraction wires assume the
   opposite mental model. The fix is to reverse the concat list so the LAST-listed field is
   the one the unpacker reads from the lowest bits — OR change the extraction ranges to
   MSB-first. Either is correct; pick one and make packing+unpacking byte-consistent.

2. **The discriminating test is a SYMBOLIC pack/unpack identity proof over ALL fields, not
   just a single field check.** Single-field checks (e.g. only wg_id) can be fooled by
   accidental bit-overlaps when widths happen to align. The identity proof must:
   - parse the concat block from source (do not hardcode),
   - compute each field's actual bit-range per SV MSB-first semantics,
   - compare against the extraction wire's range,
   - verify total width and each field's declared width,
   - cover ALL 19 (or N) fields, not a sample.

3. **Six isolated negative mutations form a minimum discriminating regression suite for any
   field-packing RTL:**
   1. restore-original-buggy-order (reproduces the defect; must be caught)
   2. swap-two-equal-width fields (catches order bugs that single-field checks miss)
   3. swap-two-different-width fields (catches width-ordering interactions)
   4. offset-extract-by-one-bit (catches off-by-one extraction bugs)
   5. truncate-or-misplace-one-field (catches width-range bugs)
   6. corrupt-one-mailbox-captured-field (catches transport-layer corruption)
   Canonical bytes MUST pass; every applicable mutation MUST be caught. An uncaught
   applicable mutation blocks sealing.

4. **The verification smoking gun was `wg_at_accept=0x20000001` expected `0xA005`.** When
   you see a permuted/shifted value at a host_req handshake, suspect pack/unpack mismatch
   BEFORE blaming the TB or the CDC mailbox. The CDC mailbox is byte-faithful; it does not
   permute bits.

5. **Cross-domain CDC mailboxes carrying packed bundles must have a pack/unpack identity
   proof as a release gate,** not just a lint pass. Lint (slang/Verilator) does NOT catch
   this class of bug because both ends are syntactically valid SystemVerilog.
