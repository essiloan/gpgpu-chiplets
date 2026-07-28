---
title: cocotb Retirement and Verilator C++ Policy
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness verification tool policy
source_links:
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:.claude/skills/bb-generate-tb/SKILL.md"
  - "local:doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "url:https://verilator.org/guide/latest/example_cc.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification]
topic_tags: [area/verification, concept/testbench, concept/verilator, status/design-relevant]
confidence: high
---

# cocotb Retirement and Verilator C++ Policy

## Policy

cocotb is retired for new Babel `cadence_harness` verification work. Do not create `wiki/verification/cocotb`, do not generate Python co-simulation TBs, and do not route new regression evidence through cocotb.

The replacement for the current IMC-free path is:

```text
Verilator 5.050 + generated C++ testbench + VerilatedCov::write("coverage.dat") + verilator_coverage + test_report.json
```

## Rationale

| issue | project treatment |
|---|---|
| Current Chiplet_Server lacks IMC. | Xcelium cov_work cannot close code coverage alone. |
| Local evidence shows Verilator coverage is available. | Use it to produce real line/branch/toggle values. |
| Python co-simulation adds another runtime stack. | Retired to keep the harness deterministic and simpler to gate. |
| Full SV/UVM may still be valuable. | Keep Xcelium SystemVerilog/UVM as the full-SV path when IMC is available. |

## Required Rewrites

When a stale plan says `tb_style=cocotb`:

1. If the DUT is synthesizable and has simple cycle-level IO, change to `engine=verilator` and generate `tb/tb_<top>.cpp`.
2. If the DUT requires full SystemVerilog class/UVM constructs, change to `engine=xcelium` with SystemVerilog/UVM and require IMC or an explicit escalation.
3. If historical cocotb artifacts exist in legacy example designs, treat them as historical evidence only. Do not copy them into `gpgpu_chiplets`.

## Acceptance Checks

- `wiki/verification/cocotb` does not exist.
- `maintain_knowledge_architecture.py` no longer recreates that directory.
- `bb-generate-tb` rejects `tb_style=cocotb`.
- New verification notes link to Verilator+C++ or Xcelium/SV, not to cocotb docs.
- Final reports name the actual engine used.

## Exception Process

An exception would require a new decision record with:

- why Xcelium/SV and Verilator/C++ are insufficient;
- what extra runtime dependency is introduced;
- how coverage, reproducibility and CI evidence remain deterministic;
- owner and expiration date.

No exception is accepted by this note.

