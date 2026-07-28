---
title: Architecture to Verification Traceability for GPGPU Chiplet
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets architecture verification trace
source_links:
  - "https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "https://www.accellera.org/downloads/standards/uvm"
  - "https://verilator.org/guide/latest/example_cc.html"
  - "local:/home/s8/Babel/wiki/verification/testbench-patterns/cocotb-retirement-and-verilator-cpp-policy.md"
  - "local:/home/s8/Babel/wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "formal"
topic_tags: [area/verification, area/digital-ic-design, concept/traceability, concept/coverage]
confidence: high
---

# Architecture to Verification Traceability for GPGPU Chiplet

## Decision

Verification planning shall be requirement-driven. Directed tests, assertions and scoreboards should be generated from architecture risks and requirements before broad random testing.

## Trace Matrix Format

```yaml
trace:
  requirement_id:
  architecture_source:
  mas_module:
  rtl_path:
  verification_items:
    - type: directed_test
      name:
    - type: assertion
      name:
    - type: scoreboard
      name:
    - type: coverage
      name:
  pass_criteria:
  evidence_path:
```

## Verification Layers

| Layer | Purpose |
|---|---|
| Static inspection | Banned features absent, frozen core untouched, generated files consistent. |
| Lint/static | Syntax, style, obvious synthesis hazards. |
| Assertions | Ready/valid, ordering, reset, error visibility. |
| Directed tests | Architecture use cases and fault flows. |
| Scoreboards | Data and transaction correctness. |
| Coverage | Scenario and requirement coverage, plus real line/branch/toggle evidence. |
| Formal/CDC | CDC, deadlock, protocol and reset properties where feasible. |

## Required Requirement Categories

- command descriptor and completion;
- TL-like-to-AXI adapter;
- DRAM Phase A wrapper;
- address/firewall/security domain;
- reset during outstanding;
- RAS/fault visibility;
- management progress under load;
- physical-flow assumptions.

## Evidence Rules

- A requirement is `verified` only when evidence path exists.
- A waived assertion must name reason, owner and expiration.
- A passing simulation without checking output is not evidence.
- Waveform inspection alone is insufficient for recurring regression gates.
- Coverage holes on P0 requirements block handoff.
- Project TB generation must not select cocotb. Use Xcelium with SystemVerilog when IMC is available, or Verilator with a C++ harness for the current IMC-free path.

## Handoff Output

```text
designs/gpgpu_chiplets/verif/trace_matrix.yaml
designs/gpgpu_chiplets/verif/plan.md
designs/gpgpu_chiplets/reports/verification_summary.md
designs/gpgpu_chiplets/.handoff/ready-for-synthesis.md
```
