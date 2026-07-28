---
title: UVM Reference Boundary and Escalation Criteria
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness UVM boundary
source_links:
  - "url:https://standards.ieee.org/ieee/1800.2/7101/"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "local:wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "local:wiki/verification/testbench-patterns/cocotb-retirement-and-verilator-cpp-policy.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/uvm, concept/testbench]
confidence: high
---

# UVM Reference Boundary and Escalation Criteria

## Decision

UVM is retained as a standards-based reference and future reusable DV path. It is not required for every Phase A wrapper test. The default implementation path remains directed tests, assertions and scoreboards, using Verilator+C++ when IMC is absent.

## Use UVM When

| condition | rationale |
|---|---|
| many transaction types share agents | reusable agents reduce duplication. |
| constrained random adds measurable value | broad legal state space is hard to enumerate. |
| coverage model needs SV covergroups/classes | full SV simulator path is justified. |
| sequence reuse across blocks is expected | maintenance benefit exceeds setup cost. |

## Do Not Use UVM When

- the target is a small CBB or adapter with narrow legal behavior;
- deterministic directed tests will close P0 requirements faster;
- IMC is unavailable and code coverage must close today;
- the TB would only wrap a smoke run without scoreboards.

## Tool Boundary

| topic | policy |
|---|---|
| Xcelium | UVM-capable full SV simulator path. |
| Verilator | C++ TB path; not SV/UVM class environment. |
| cocotb | retired; not an escalation path. |

## Escalation Checklist

Before moving from directed TBs to UVM:

- list directed tests that are stable;
- list new coverage value UVM adds;
- confirm Xcelium+IMC availability or coverage collection plan;
- define agents, sequencers, monitors and scoreboards;
- keep requirement trace IDs unchanged.

