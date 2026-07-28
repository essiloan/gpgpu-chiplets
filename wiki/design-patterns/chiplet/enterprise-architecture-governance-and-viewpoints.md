---
title: Enterprise Architecture Governance and Viewpoints for GPGPU Chiplet
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets architecture governance
source_links:
  - "https://www.iso.org/standard/50508.html"
  - "https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [idea, architecture, mas]
topic_tags: [area/chiplet, area/digital-ic-design, concept/architecture-governance, status/design-relevant]
confidence: high
---

# Enterprise Architecture Governance and Viewpoints for GPGPU Chiplet

## Purpose

Architecture governance prevents the harness from turning a clean single-GPGPU accelerator into an uncontrolled platform. This note defines the viewpoints and decision process that `bba-architect` should use before creating PRD, ARCH and MAS artifacts.

## Source Basis

ISO/IEC/IEEE 42010 frames architecture descriptions around stakeholders, concerns, viewpoints and views. NASA systems engineering material emphasizes lifecycle, requirements, V&V and decision evidence. In this project, those disciplines are adapted to a lightweight local wiki workflow.

## Stakeholders and Concerns

| Stakeholder | Concern | Required architecture view |
|---|---|---|
| System architect | Scope, non-goals, requirements, trade-offs. | Context, capability, phase plan, decision log. |
| RTL owner | Frozen core boundary and wrapper-only change scope. | Module, interface, clock/reset, generated artifact view. |
| Verification owner | Requirements-to-test mapping and risk-driven regression. | Verification strategy, coverage, assertions, scoreboard. |
| Physical design owner | ASAP7 feasibility, hierarchy, floorplan, timing and power. | Physical implementation and constraints view. |
| Software/runtime owner | Host ABI, command queue, memory ownership, fault handling. | Software contract and register/address view. |
| Security/RAS owner | Debug policy, lifecycle, fault containment. | Security, RAS and lifecycle view. |

## Required Viewpoints

| Viewpoint | Must answer | Artifact examples |
|---|---|---|
| Context | What is inside/outside the chiplet? | system context, ConOps, non-goals. |
| Functional | What functions exist and which are banned? | PRD, module list, feature envelope. |
| Interface | How blocks communicate? | AXI/HIPI/CSR/wrapper contracts. |
| Information | What addresses, IDs, registers and errors exist? | address map, requester map, register source. |
| Performance | What throughput, latency and capacity are required? | workload model, roofline, traffic matrix. |
| Dependability | What fails, how is it detected and contained? | RAS, watchdog, poison, first-fault log. |
| Security | What attack surfaces and trust boundaries exist? | lifecycle, debug policy, firewall, threat model. |
| Physical | Can it close in ASAP7 no-tapeout flow? | floorplan, clock, reset, timing, power, PDN. |
| Verification | How is every architecture claim checked? | requirement trace, directed tests, assertions. |

## Governance Rules

- Every new feature must name its viewpoint, requirement ID, phase, verification method and rollback/defer rule.
- A feature is not accepted because it is common in enterprise GPUs; it must serve TinyStories 15M, single GPGPU, HIPI-only, ASAP7 no-tapeout closure.
- External sources provide vocabulary and review discipline; local project documents provide binding scope.
- Architecture changes that alter GPGPU or DRAM core parameters are rejected unless the user explicitly reopens the project boundary.
- Any proposed non-HIPI D2D, on-chip host CPU, NPU, second compute chiplet or coherent host memory is a banned feature unless the idea authority is rewritten.

## Architecture Decision Record Template

```yaml
decision:
  id: ADR-ARCH-###
  title:
  status: proposed | accepted | rejected | superseded
  viewpoint:
  requirement_ids:
  options:
  chosen_option:
  evidence:
    - local file / source / report
  consequences:
  verification:
  rollback_or_reopen_condition:
```

## Handoff Gate

Before MAS generation, the architecture package should include:

- explicit non-goals and banned feature checklist;
- frozen RTL boundary statement;
- views listed above or a documented reason for omission;
- requirements table with verification methods;
- open risks with owner and close condition;
- source map and retrieval log for non-local evidence.

