---
title: ASAP7 Standard Cell Library Selection and Vt Policy
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 r28 standard-cell usage
source_links:
  - "local:/home/s8/PDK/asap7/README.md"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/Datasheet/text"
  - "https://doi.org/10.1109/ICCAD.2017.8203889"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [synthesis, place-route, sta, power]
topic_tags: [pdk/asap7, area/physical-design, concept/standard-cell, concept/vt]
confidence: high
---

# ASAP7 Standard Cell Library Selection and Vt Policy

## Library Choice

The default cell library for `gpgpu_chiplets` is `asap7sc7p5t_28`, the 7.5-track ASAP7 standard-cell library version 28 reported by the local README. Do not mix r27, r28, and 6-track libraries in the same run unless a controlled experiment records the reason and checks view compatibility.

## Cell Families

The r28 library is organized by functional groups and Vt variants. Live file probes show groups such as:

| Group | Role |
|---|---|
| `SIMPLE` | Basic logic cells. |
| `INVBUF` | Inverters and buffers. |
| `OA` | OR-AND / AOI-OAI style complex gates. |
| `AO` | AND-OR / complex logic cells. |
| `SEQ` | Sequential cells. |
| `SRAM` | SRAM-related cell views. |

Vt families include `SLVT`, `LVT`, `RVT`, and `SRAM`. The exact list of legal cells must come from Liberty/LEF inventory, not from hand-written assumptions.

## Default Policy

| Design region | Recommended starting policy |
|---|---|
| Control/status wrapper logic | RVT first; allow LVT only for timing closure. |
| AXI adapter and datapath boundary | RVT first; allow targeted LVT/SLVT on documented critical paths. |
| Clock/reset shell | Avoid aggressive Vt changes until CDC/RDC and timing reports are stable. |
| Debug/telemetry logic | Prefer RVT for leakage and robustness unless timing proves otherwise. |
| SRAM or macro-adjacent logic | Do not infer SRAM macro behavior from standard-cell SRAM views; record blackbox or macro assumptions separately. |

## PPA Interpretation

Because ASAP7 is predictive, cell-level timing and power should be used for relative exploration. A design report should separate:

- architecture-level performance targets;
- synthesis timing estimates;
- post-route timing estimates;
- leakage/dynamic power under the selected Liberty/PVT scenario;
- known gaps such as no silicon correlation or no production signoff.

## Vt Mix Controls

The harness should make Vt policy visible in synthesis and implementation reports:

- selected Liberty families;
- allowed Vt list;
- percentage or count of instances by Vt family where tools can report it;
- timing-critical cells that force LVT/SLVT usage;
- leakage change when moving from RVT to lower-Vt variants.

## Anti-Patterns

- Do not globally enable all low-Vt cells without recording leakage impact.
- Do not optimize the frozen GPGPU core by editing core RTL or cell constraints that change its architecture semantics.
- Do not compare r28 7.5-track PPA against another track height unless both flows use comparable constraints and collateral.
- Do not claim SRAM macro closure from standard-cell SRAM library presence alone.

## Handoff Checklist

```text
[ ] Library root is asap7sc7p5t_28.
[ ] Liberty, LEF, GDS and Verilog views are from the same r28 family.
[ ] Vt policy is recorded.
[ ] Low-Vt use is tied to critical-path evidence.
[ ] PPA claims include predictive-PDK caveat.
```

