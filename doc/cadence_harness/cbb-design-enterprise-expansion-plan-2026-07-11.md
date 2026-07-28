---
title: "GPGPU Chiplets CBB Design Enterprise Expansion Plan 2026-07-11"
type: design-note
status: reviewed
source_links:
  - "local:designs/gpgpu_chiplets/cbb/README.md"
  - "local:designs/gpgpu_chiplets/cbb/docs/architecture-and-scope.md"
  - "local:wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md"
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "url:https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://verilator.org/guide/latest/example_cc.html"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/cbb, concept/agent-workflow]
confidence: high
created: 2026-07-11
updated: 2026-07-11
---

# GPGPU Chiplets CBB Design Enterprise Expansion Plan

## Objective

Expand `designs/gpgpu_chiplets/cbb` from an eight-file starter package into an
enterprise-style reusable RTL library with explicit architecture, per-family
implementation files, machine-readable contracts, executable Verilator+C++
verification, provenance, constraints and fail-closed release evidence.

## Baseline Audit

The 2026-07-09 baseline contained ten modules in one RTL file, four generic SVA
modules, one bind deck, a manifest, one formal target inventory and a README.
The baseline had these material gaps:

| gap | impact |
|---|---|
| wiki contracts not implemented | req/ack CDC, reset sequencing, routing, AXI-Lite, SRAM and ECC remained documentation-only |
| no C++ unit regression | module behavior and boundary cases were not executable evidence |
| broken CDC manifest path | `cbb_cdc_rdc_intent.yaml` was absent on the server and baseline validation failed |
| shallow manifest schema | implementation files, maturity, limitations, tests and quality gates were not machine-readable |
| no design-local architecture/provenance | future agents could overgeneralize CBB scope or copy upstream behavior without source boundaries |
| no coverage report | no real line/branch/toggle values or fail-closed synthesis-readiness status |

## Delivered Architecture

| area | delivered assets |
|---|---|
| architecture | six design-local documents covering scope, modules, integration, verification, provenance and release gates |
| RTL | eight new modules across CDC/reset, stream/AXI-Lite and memory/integrity families; v1 modules preserved |
| machine contract | v2 manifest with 18 modules, deferred items, quality gates and evidence paths |
| verification | domain SVA, ten C++ targets, 59 functional points, official coverage merge and hashed input report |
| constraints | CDC/RDC intent, exact-path constraint template, expiring lint waiver ledger |
| integration | linted management-plane example and recursive RTL/SVA/example file lists |
| automation | v2 validator and richer MAS reuse-manifest renderer |

## Key Design Decisions

- Keep the ten v1 public module interfaces unchanged.
- Put every new v2 module in a primary file matching the module family.
- Implement AXI4-Lite as a conservative one-read/one-write write-join slice.
- Keep reset released during drain and assert only after idle or timeout.
- Separate SRAM storage, parity/SECDED codec and future scrub controller concerns.
- Defer technology-specific ICG and SRAM macro mapping.
- Use Verilator+C++ only for the IMC-free unit path; do not introduce cocotb.
- Preserve `ready_for_synth=false` until coverage, CDC/RDC, formal and synthesis gates close.

## Verification Result

Staged on Chiplet_Server with Verilator 5.050:

- RTL lint: pass;
- bind-deck lint: pass;
- integration-example lint: planned in final server run;
- tests: 10/10 pass;
- functional points: 59/59 pass;
- official coverage summary: line 91.9%, branch 90.2%, toggle 46.3%;
- synthesis-readiness coverage gate: fail as intended.

The first staged run found and corrected a reset-controller defect where
`StateDrain` incorrectly asserted reset before the domain reached idle or timed
out. This demonstrates that the regression is behavioral evidence rather than
an artifact-count exercise.

## Non-Goals

- no edit or reparameterization of frozen GPGPU/DRAM RTL;
- no full AXI4/HIPI bridge or compliance claim;
- no background scrubber without a concrete protected-memory architecture;
- no formal proof claim from target YAML;
- no SRAM macro, ASAP7 timing, P&R or signoff claim;
- no replacement of project verification policy with unit tests.

## Remaining Gates

1. Close or explicitly review code-coverage gaps against project thresholds.
2. Run structural CDC/RDC with exact MAS-derived hierarchy and clocks.
3. Execute formal targets and archive proof/assumption evidence.
4. Run Cadence lint/Genus synthesis smoke on selected module configurations.
5. Integrate only CBBs referenced by accepted MAS records.
6. Close project-level AXI/HIPI/reset behavior before integration qualification.
