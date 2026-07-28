---
title: m12-hipi-mem-cdc-bridge-first-fault-envelope-field-offset-deviation
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-LINK/src/tb_hipi_mem_cdc_bridge.sv"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-21T21:33:07.554655+00:00"
correlation_id: run-1784662084
---

## Symptom (observed 2026-07-22, RTL-C-0021 round)

The 168-bit first-fault envelope layout in mas/interfaces/first_fault_event.yaml specifies these bit-field offsets:

- event_epoch:      bits 167:152 (16-bit)
- launch_sequence:  bits 151:120  (32-bit)
- fault_code:       bits 119:112  (8-bit, canonical position)
- requester_id:     bits 111:104  (8-bit)
- address:          bits 103:40   (64-bit)
- syndrome:         bits 39:8     (32-bit)
- reset_cause:      bits 7:0      (8-bit)

M13 hipi_ctrl_cdc_bridge.sv complies (canonical field order; code at 119:112).
M12 hipi_mem_cdc_bridge.sv lines 261-262 deviates: writes the event_code value at bit offset 151:144 (the low byte of launch_sequence), leaving the canonical fault_code field at 119:112 at 0x00.

## Adjudication

- Authority: mas/interfaces/first_fault_event.yaml (single implementation authority per C3H F-01..F-14).
- M12 RTL driver: io-domain clk_hipi producer-side fault for M12 drain_fault (code 0x05) and fifo_overflow (code 0x06).
- Aggregator consequence: M01 samples the 168-bit payload opaquely; M05 CSR read uses the canonical field map. M12 events therefore appear at M05 with fault_code=0x00 and launch_sequence low byte = 0x05 or 0x06.

## Status

Pre-existing latent defect. Byte-identical in RTL-C-0020 and RTL-C-0021 (sha256 146c2cb3...). NOT introduced by RTL-C-0021 (sole delta is M13).

Route: arch-needs-fix candidate for RTL-C-0022 or earlier. The verification round did NOT open rtl-needs-fix because:

1. The deviation is in unchanged M12 code (not an RTL-C-0021 regression).
2. M12 first-fault path is exercised (events DO reach M01); the symptom is mis-categorized fault_code at the CSR read-back, observable at M05 but not affecting RTL-C-0021 M13 defect-set closure.

## TB consequence

WP-LINK TB T-LINK-103 check reads bits 151:144 = 0x05 (matches M12 RTL actual emit). An earlier TB version expected bits 119:112 = 0x05 (canonical) and FAILED. Future TB authors must not flip the offset check to canonical without first adjudicating whether the RTL or the contract is the source of truth.

## Fix

In M12 RTL, the bit-offset target for the event-code assignment must move from 151:144 to 119:112 to align with the canonical envelope layout. This is an RTL edit; must go through rtl-needs-fix or a new candidate.
