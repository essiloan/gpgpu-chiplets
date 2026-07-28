---
title: Verilator Cpp Formal Lint and Coverage Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/verification/verilator-cpp/verilator-cpp-testbench-contract.md"
  - "local:wiki/verification/verilator-cpp/verilator-coverage-and-test-report-contract.md"
  - "local:wiki/verification/testbench-patterns/cocotb-retirement-and-verilator-cpp-policy.md"
  - "local:wiki/verification/formal/jaspergold-formal-proof-contract.md"
  - "local:wiki/verification/lint/lint-synthesizable-subset-and-verilator-readiness-gate.md"
  - "local:wiki/source-digests/open-source-eda/verilator-cpp-verification-source-digest-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, formal]
topic_tags:
  - "area/verification"
  - "area/rtl"
  - "concept/verilator"
  - "concept/formal-verification"
  - "concept/glossary"
confidence: high
---

# Verilator Cpp Formal Lint and Coverage Terms

This glossary covers the non-cocotb verification vocabulary now used by the harness: Verilator plus C++ for IMC-free testing, and JasperGold/SVA/lint where appropriate.

## Verification Engine Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| Verilator | verilated simulator | Open-source SystemVerilog-to-C++/SystemC simulation and lint-oriented tool. | Primary open IMC-free path for C++ testbenches and fast checks. | Xcelium simulator. |
| C++ testbench | cpp TB | Test harness written in C++ around Verilated RTL model. | Required replacement path for cocotb-style new work. | SystemVerilog UVM environment. |
| verilated model | generated model | C++ model generated from RTL by Verilator. | Must be built with recorded flags and filelist. | Golden reference model. |
| harness main | `main.cpp` | C++ entry controlling clocks, reset, stimulus and checks. | Must bind ports deterministically and emit a test report. | RTL top module. |
| cycle model | cycle-accurate model | Model evaluated on clock cycles rather than event scheduling with full simulator semantics. | Useful for fast directed and regression checks. | Timing-annotated gate simulation. |
| VCD/FST trace | waveform dump | Signal trace file emitted by simulation. | Debug artifact, not pass/fail evidence by itself. | Coverage database. |
| test report | `test_report.json` | Structured verification result containing status, checks, coverage and failures. | Required by Verilator coverage/report contract. | Raw console log. |
| IMC-free | no IMC dependency | Verification/reporting path that does not require Cadence IMC. | Verilator+C++ flow should produce machine-readable reports without IMC. | No coverage at all. |
| cocotb retirement | cocotb not used | Local policy removing cocotb from new verification flow. | New verification work should use Verilator+C++ or Xcelium/SV/UVM as appropriate. | Ban on Python for unrelated scripting. |
| lint readiness | lint gate | Static checks needed before or alongside simulation. | Verilator readiness gate complements style/lint notes. | Functional correctness proof. |
| waiver review | waiver discipline | Review of lint/formal/CDC exceptions with scope and rationale. | Required before findings are suppressed. | Ignoring warnings. |
| formal target | proof target | Small design property or invariant suitable for formal verification. | FIFOs, arbiters, handshakes and scoreboards are good candidates. | Full-chip exhaustive proof by default. |
| assumption | environment constraint | Constraint limiting formal/testbench input behavior. | Must be visible when interpreting a proof or randomized test. | Design guarantee. |
| bounded proof | depth-limited proof | Formal proof constrained to finite state depth or bound. | Must state depth and coverage when reported. | Unbounded proof. |
| cover trace | witness trace | Formal or simulation trace showing reachability of a condition. | Useful for proving stimuli/properties are not vacuous. | Functional coverage closure. |
| negative test | fault/illegal test | Test intentionally injecting illegal or error behavior. | Required for fault, protocol and reset coverage. | Random broken stimulus. |
| scoreboard oracle | expected-behavior checker | C++/SV checker comparing observed behavior to expected model. | Needed for command, AXI and memory/fault verification. | Printf log review. |

## Project Guardrails

- Do not reintroduce cocotb directories or new cocotb-based verification for this harness.
- Verilator pass does not imply Xcelium, UVM, STA, LEC or signoff pass.
- C++ testbenches must record reset sequencing, clocking, stimulus and expected checks.
- Formal results must include assumptions, bound/tool context and whether the property is proved, covered or falsified.

## Read Next

| question | local note |
|---|---|
| What is the C++ testbench contract? | `wiki/verification/verilator-cpp/verilator-cpp-testbench-contract.md` |
| What fields are required in reports? | `wiki/verification/verilator-cpp/verilator-coverage-and-test-report-contract.md` |
| Why is cocotb retired? | `wiki/verification/testbench-patterns/cocotb-retirement-and-verilator-cpp-policy.md` |
| How are formal proofs recorded? | `wiki/verification/formal/jaspergold-formal-proof-contract.md` |
| What is the lint/readiness gate? | `wiki/verification/lint/lint-synthesizable-subset-and-verilator-readiness-gate.md` |
