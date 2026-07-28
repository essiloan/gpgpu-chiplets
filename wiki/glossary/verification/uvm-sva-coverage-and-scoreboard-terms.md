---
title: UVM SVA Coverage and Scoreboard Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://opentitan.org/earlgrey_1.0.0/book/doc/contributing/dv/methodology/index.html"
  - "local:wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "local:wiki/verification/testbench-patterns/architecture-to-verification-traceability.md"
  - "local:wiki/codingstyle/systemverilog/dv-uvm-systemverilog-style-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, rtl]
topic_tags:
  - "area/verification"
  - "area/digital-ic-design"
  - "concept/uvm"
  - "concept/assertions"
  - "concept/coverage"
  - "concept/glossary"
confidence: high
---

# UVM SVA Coverage and Scoreboard Terms

This glossary defines verification vocabulary used by the harness. Accellera/IEEE terms provide source vocabulary; local verification notes define Phase A expectations.

## Verification Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| testbench | TB | Verification environment driving and observing the DUT. | Phase A may use directed SV testbenches before full UVM. | DUT wrapper. |
| DUT | design under test | Hardware block being verified. | Could be a CBB, wrapper, fabric or top-level subsystem. | Testbench model. |
| UVM | Universal Verification Methodology | Standard verification methodology/class library based on SystemVerilog. | Long-term reusable DV target, not mandatory for every Phase A smoke test. | Any SystemVerilog testbench. |
| sequence | UVM sequence | Transaction generator in UVM-style verification. | Useful for future reusable stimulus libraries. | AXI transaction itself. |
| sequencer | UVM sequencer | Component coordinating sequence item flow to a driver. | UVM-specific term. | Hardware scheduler. |
| driver | BFM driver | Testbench component that converts transactions to pin/protocol activity. | Required for bus/channel stimulus. | RTL driver strength. |
| monitor | passive observer | Testbench component observing interface activity and producing transactions/events. | Feeds scoreboards and coverage. | Hardware performance counter. |
| scoreboard | reference checker | Verification component comparing observed behavior to expected behavior. | Central for AXI, CBB and command queue correctness. | RTL outstanding scoreboard unless explicitly hardware. |
| reference model | golden model | Independent model of expected behavior. | Should be simpler and source-traceable. | Copy of DUT RTL. |
| assertion | SVA property/checker | Temporal or immediate condition checked during simulation or formal. | Required for CBB contracts and protocol invariants. | Test scenario. |
| cover property | temporal cover | Assertion-language coverage point for reaching a sequence/condition. | Useful for proving stimulus reaches interesting states. | Functional coverage bin. |
| functional coverage | covergroup coverage | User-defined coverage of scenarios, values and cross-products. | Maps architecture requirements to observed verification cases. | Code coverage. |
| code coverage | line/toggle/branch/FSM | Tool-measured structural execution of RTL/testbench code. | Helpful but not enough for requirement closure. | Functional correctness. |
| constrained random | CRV | Randomized stimulus constrained to legal/interesting spaces. | Later-stage expansion after directed smoke and CBB assertions. | Unconstrained random toggling. |
| formal property verification | FPV | Exhaustive or bounded proof of properties under assumptions. | Recommended for small CBBs, FIFOs, arbiters and invariants. | Simulation regression. |
| assumption | formal/testbench assumption | Constraint placed on environment behavior. | Must be visible when claiming a property passes. | Design requirement. |
| waiver | lint/CDC/assertion waiver | Reviewed exception to a tool finding. | Must include rationale, scope and owner. | Ignoring a failure. |

## Project Guardrails

- A passing regression without assertions or scoreboards is not enough evidence for protocol correctness.
- A formal proof is only as strong as its assumptions and bounded scope.
- Coverage closure must connect to architecture or verification requirements, not just numeric percentages.
- UVM terminology should not be used to imply a full UVM environment when the implementation is a directed SV testbench.

## Read Next

| topic | local note |
|---|---|
| Phase A verification plan | `wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md` |
| architecture-to-verification trace | `wiki/verification/testbench-patterns/architecture-to-verification-traceability.md` |
| DV/UVM style | `wiki/codingstyle/systemverilog/dv-uvm-systemverilog-style-contract.md` |
| CBB assertion harness | `wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md` |
