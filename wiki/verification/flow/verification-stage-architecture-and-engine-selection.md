---
title: Verification Stage Architecture and Engine Selection
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets verification stage
source_links:
  - "local:.claude/agents/bba-guru-verification.md"
  - "local:.claude/skills/bb-invoke-xcelium/SKILL.md"
  - "local:.claude/skills/bb-invoke-verilator/SKILL.md"
  - "local:doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "url:https://verilator.org/guide/latest/example_cc.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl, formal]
topic_tags: [area/verification, concept/simulation, concept/coverage, concept/verilator]
confidence: high
---

# Verification Stage Architecture and Engine Selection

## Decision

The verification stage owns test planning, testbench generation, simulation, coverage closure, optional formal proof and handoff to synthesis. The engine decision must be made before TB generation because it determines the TB language and coverage parser.

## Engine Policy

| engine | TB language | primary use | evidence |
|---|---|---|---|
| `xcelium` | SystemVerilog/UVM | Full SystemVerilog simulation and IMC coverage when IMC is installed. | sim log, VCD, `cov_work`, IMC text reports. |
| `verilator` | C++ | Current IMC-free path on Chiplet_Server; license-free code coverage for synthesizable RTL subset. | build log, sim log, `coverage.dat`, `verilator_coverage` report, `test_report.json`. |
| retired | Python co-simulation | Not allowed for new harness work. | No new artifacts. |

Do not generate cocotb testbenches. If a request or stale plan asks for Python co-simulation, rewrite the plan to `engine=verilator` with a C++ TB or use Xcelium SystemVerilog when full SV features are required.

## Stage Inputs

| input | required checks |
|---|---|
| `rtl_artifact.json` | SHA and file paths match current RTL; frozen core boundaries preserved. |
| `mas/mas.json` | concrete top module, ports, clocks, resets, registers, interfaces and requirements. |
| `mas/verif_plan_seed.md` | requirement-risk seeds exist for P0 wrapper, adapter, memory and fault paths. |
| local wiki | relevant protocol/CBB/interface contracts are findable before TB generation. |

## Stage Outputs

| output | minimum content |
|---|---|
| `verif/verification_plan.md` | functional points, code targets, corner cases, random or directed strategy, test list. |
| `tb/` | SystemVerilog/UVM or C++ TB, never cocotb. |
| `sim_results/` | command log, simulator log, waveform or coverage database where applicable. |
| `coverage.json` | coverage summary or engine-specific source report if retained. |
| `test_report.json` | schema-valid handoff evidence with real functional and code coverage values. |

## Gating Rules

- `functional_coverage == 100`.
- `code_coverage.line == 100`.
- `code_coverage.branch >= 95`.
- `code_coverage.toggle >= 90`.
- `code_coverage` must not be `null`.
- P0 tests must include reset, decode fault, AXI response error, command completion and management progress.

## Failure Routing

| failure | owner |
|---|---|
| TB does not compile | verification owner revises TB or escalates RTL interface mismatch. |
| Verilator unsupported construct | use Xcelium path if IMC exists; otherwise escalate with unsupported construct evidence. |
| assertion failure | RTL owner receives minimal failing trace and property name. |
| coverage hole on required function | verification owner adds directed stimulus or marks architecture inconsistency. |
| CDC/RDC unwaived violation | RTL/architecture owner adds approved CBB crossing or reset policy. |

