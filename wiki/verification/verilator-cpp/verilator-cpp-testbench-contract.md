---
title: Verilator C++ Testbench Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness Verilator C++ testbench
source_links:
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:.claude/skills/bb-generate-tb/SKILL.md"
  - "url:https://verilator.org/guide/latest/example_cc.html"
  - "url:https://verilator.org/guide/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, concept/verilator, concept/testbench]
confidence: high
---

# Verilator C++ Testbench Contract

## Purpose

This contract defines the minimum C++ TB shape required when `engine=verilator`. It is designed for synthesizable wrapper, adapter, register, CBB and protocol modules where deterministic cycle-level stimulus is enough to close Phase A evidence.

## Mandatory Structure

| item | requirement |
|---|---|
| include | `V<top>.h`, `verilated.h`, `verilated_cov.h`. |
| DUT instance | allocate exactly one `V<top>` model unless the test intentionally instantiates a small reference model. |
| clocking | provide a `tick()` function or lambda that drives low/eval and high/eval for the real clock port. |
| reset | assert and release reset according to MAS polarity; do not assume active-low without checking. |
| stimulus | implement plan-derived directed cases first; randomization is secondary. |
| verdict | print `TEST PASS` or `TEST FAIL`; smoke-only runs must not claim pass. |
| functional coverage | print `Coverage: NN %` from explicit covered point accounting. |
| code coverage | call `dut->final()` and `VerilatedCov::write("coverage.dat")`. |

## Port Binding Rules

- Generated C++ uses `dut-><port>`; MAS port names must match elaborated RTL names.
- Wide inputs must be driven intentionally, not left at default zero unless the test says so.
- Outputs are sampled only after `eval()` at defined cycle boundaries.
- Ready/valid stimulus must avoid same-cycle race assumptions that only hold in one simulator.
- Tri-state, force/release, DPI and class-based SV TB constructs are out of scope for Verilator+C++.

## Coverage Accounting

Functional coverage is a TB-owned score:

```text
covered_points / planned_points * 100
```

It must be traceable to `verification_plan.md` FTP IDs. Do not set `Coverage: 100 %` unless every required FTP and required negative case has a passing checker.

## Good Fit

| target | reason |
|---|---|
| AXI-lite/register wrappers | cycle-level transactions, clear scoreboard model. |
| valid-ready adapters | simple backpressure sweeps and assertions. |
| FIFOs, arbiters, source-ID scoreboards | deterministic directed and bounded random tests. |
| reset/fault shells | small state spaces and explicit fault injection. |

## Poor Fit

| target | required action |
|---|---|
| class-heavy UVM environment | use Xcelium when IMC is available. |
| non-synthesizable SV TB constructs | rewrite into C++ or SV/UVM path. |
| frozen third-party RTL rejected by Verilator | document the failing construct and choose Xcelium or a TB-side blackbox only if policy permits. |

