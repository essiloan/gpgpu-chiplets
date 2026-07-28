---
title: Synthesis Stage Gates and Iteration Policy
type: design-note
status: reviewed
scope: Babel/cadence_harness synthesis stage gate policy
source_links:
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/.claude/schemas/synth_report.schema.json"
  - "local:/home/s8/Babel/doc/cadence_harness/p2_flow_fix_record_2026-07-09.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, synthesis, physical-design]
topic_tags: [area/eda-tools, area/verification, concept/synthesis, concept/gate]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Synthesis Stage Gates and Iteration Policy

## Decision

The synthesis stage may start only after verification opens `ready-for-synth`, and may hand off only after producing machine-checkable synthesis evidence. Empty timing corners, waived CDC/RDC, waived LEC, or missing netlist artifacts are fail-closed conditions.

## Entry Gate

| input | required condition |
|---|---|
| `test_report.json` | functional coverage 100%, line 100%, branch >= 95%, toggle >= 90%. |
| `rtl_artifact.json` | current outputs and hashes match the tested RTL. |
| `mas/mas.json` | top, clocks, IO timing, path exceptions and module list are present. |
| RTL file list | excludes TB-only files and stale generated files. |
| issue label | `ready-for-synth`, not a manual bypass. |

## Stage Sequence

1. Generate SDC from MAS.
2. Validate SDC syntax with the configured Cadence path.
3. Run CDC/RDC and reject unwaived violations.
4. Run Genus synthesis and parse QoR.
5. Run LEC against RTL and post-synth netlist.
6. Run post-synth timing where available.
7. Aggregate `synth_report.json`.
8. Validate schema and open `ready-for-pd`.

## Iteration Budget

| loop | max | allowed levers | disallowed levers |
|---|---:|---|---|
| timing/QoR | 6 | Genus effort, local wrapper pipeline review, hierarchy, constrained retiming where approved. | Modifying frozen core internals or relaxing target without architecture approval. |
| global flow | 10 | route issue back to RTL/verification/synthesis/PD owner. | creating waiver-only success. |
| SDC syntax | 1 retry | fix MAS/SCD renderer or exact command legality. | adding unconstrained clocks by hand. |

## Handoff Gate

`ready-for-pd` requires:

- `synth/netlist.v` exists and is the canonical artifact;
- `cell_count > 0`;
- `area_um2 > 0`;
- `corners[]` is non-empty;
- `wns_ns >= 0` for the required reported stage/corner set, or explicitly fail/blocked;
- `cdc_clean == true`;
- `lec_match == true`;
- `inputs[]` and `outputs[]` include SHA-256 provenance;
- known environment caveats are recorded.

## Fail-Closed Rules

| condition | result |
|---|---|
| empty `corners[]` | synthesis gate fails. |
| missing CDC/RDC report | synthesis gate fails. |
| Conformal unavailable or non-equivalent | no `ready-for-pd` unless formally escalated as blocked. |
| Innovus/ADN license wall blocks timing | record as environment blocker; do not claim all-corner timing closure. |
| parser cannot extract area/cell count | fail or partial; do not synthesize fake metrics. |

## Triage Routing

| finding | owner |
|---|---|
| unsynthesizable RTL, latches, unresolved modules | RTL owner. |
| missing clock/reset/IO timing source | architecture/MAS owner. |
| CDC/RDC violation | RTL/architecture boundary owner. |
| LEC mismatch after legal synthesis | RTL/synthesis joint debug. |
| QoR miss in wrapper only | synthesis owner. |
| PD license/tool startup failure | environment or PD owner, not RTL. |

## Project-Specific Notes

The current `gpgpu_chiplets` architecture uses 500 MHz as a target and ASAP7 as a no-tapeout research PDK. Synthesis success is therefore an implementation-readiness signal, not a claim of product timing, package, power, or silicon signoff.

