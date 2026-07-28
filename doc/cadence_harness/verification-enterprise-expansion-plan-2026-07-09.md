---
title: Verification Enterprise Expansion Plan 2026-07-09
type: design-note
status: reviewed
scope: Babel/cadence_harness verification wiki expansion
source_links:
  - "local:wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:retrieval_logs/2026-07-09-verification-enterprise-expansion.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, cdc]
topic_tags: [area/verification, concept/documentation-plan]
confidence: high
---

# Verification Enterprise Expansion Plan 2026-07-09

## Objective

Expand `wiki/verification/**` from a two-note pattern stub into an enterprise-grade verification knowledge surface for the GPGPU chiplet harness, while preserving the existing directed/assertion/scoreboard direction.

## Constraints

- Existing verification notes were not rewritten broadly; only cocotb-conflicting links and wording were changed.
- `wiki/verification/cocotb` is removed by policy.
- New work uses Xcelium/SystemVerilog when IMC is available, or Verilator+C++ for the current IMC-free path.
- Frozen GPGPU and DRAM cores remain verification targets only through wrapper-visible ports and legal harness boundaries.

## Added Coverage

| area | new coverage |
|---|---|
| source map | authority stack for IEEE, Accellera, Cadence, Verilator, OpenTitan and local evidence. |
| flow | engine selection, report artifacts, regression failure taxonomy. |
| testbench | cocotb retirement, directed wrapper tests, GPGPU plan contract. |
| Verilator/C++ | C++ TB contract and coverage/test-report contract. |
| SVA | property style, AXI ready/valid assertions, reset/fault/security assertions. |
| scoreboards | AXI outstanding ID and command/memory/fault scoreboards. |
| coverage | requirement-functional-code closure, negative/fault coverage, Xcelium/IMC vs Verilator matrix. |
| formal/CDC/lint/UVM | JasperGold proof, CDC/RDC waiver, Verilator readiness, UVM escalation boundary. |

## Validation Plan

1. Upload changed wiki, `.claude` policy files, plan and retrieval log.
2. Delete remote `wiki/verification/cocotb`.
3. Run wiki front matter normalization and validation.
4. Run source registry validation.
5. Rebuild the generated knowledge catalog.
6. Run targeted `search_knowledge.py` queries for Verilator+C++, cocotb retirement, AXI scoreboard, CDC/RDC waiver, coverage matrix and formal proof.

## Follow-Up

- If Xcelium IMC becomes available, add a concrete IMC report-format note with real server output.
- If `bb-generate-tb` still has executable cocotb branches beyond the policy guard, remove them in a separate code cleanup pass with tests.
- Consider archiving historical example-design cocotb artifacts separately; they were not part of this wiki request.

