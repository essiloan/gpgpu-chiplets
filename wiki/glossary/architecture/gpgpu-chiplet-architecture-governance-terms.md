---
title: GPGPU Chiplet Architecture and Governance Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md"
  - "local:wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md"
  - "local:wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md"
  - "local:wiki/design-patterns/chiplet/chiplet-partitioning-and-integration-readiness-pattern.md"
  - "local:wiki/design-patterns/noc/internal-fabric-qos-deadlock-architecture.md"
  - "local:wiki/source-digests/standards/architecture-systems-engineering-standards-digest-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/architecture-governance"
  - "concept/requirements"
  - "concept/glossary"
confidence: high
---

# GPGPU Chiplet Architecture and Governance Terms

This glossary normalizes architecture and governance vocabulary used across the `gpgpu_chiplets` wiki. It routes agents to local design notes; it does not create a new architecture decision by itself.

## Architecture Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| system context | context diagram, system boundary | Description of external actors, peer systems, operating environment and boundary assumptions. | Used to keep host runtime, HIPI endpoint, GPGPU wrapper and DRAM VIP roles explicit. | RTL top module. |
| ConOps | concept of operations | Operational narrative describing how a system is used, initialized, monitored and recovered. | Provides architecture-level scenarios for command launch, reset, fault and service paths. | Test sequence. |
| use case | scenario | Traceable user/system interaction with expected outcomes and constraints. | Drives architecture requirements and verification coverage points. | Marketing feature name. |
| viewpoint | architecture viewpoint | Reusable template focused on stakeholder concerns such as reset, traffic, security or physical handoff. | Local enterprise architecture notes should state the viewpoint they serve. | A single diagram with no concern mapping. |
| architecture view | view | Actual content produced from a viewpoint. | Traffic matrix, reset architecture, security boundary and physical-aware partition notes are views. | Agent opinion. |
| architecture gate | phase gate, maturity gate | Review checkpoint requiring named evidence before moving to later design stages. | PRD, architecture spec and MAS consistency must precede RTL expansion. | Calendar milestone alone. |
| PRD | product requirements document | Requirements and constraints document describing needed behavior and qualities. | Upstream input for architecture and MAS. | RTL implementation plan. |
| MAS | microarchitecture specification | Detailed implementation-facing architecture specification. | Local MAS must align with PRD and architecture spec before wrapper/adapter RTL. | Miscellaneous design note. |
| frozen IP | immutable core, fixed RTL | Third-party or local RTL boundary that must not be internally modified. | GPGPU core and Phase A DRAM AXI VIP are treated as frozen constraints. | Unreviewed legacy code that can be refactored freely. |
| wrapper boundary | shell boundary | Integration logic around frozen IP for protocol, reset, clock, debug and register adaptation. | The allowed place for project-specific RTL around frozen core/VIP. | Editing internal core parameters or pipeline. |
| partitioning | chiplet partition, subsystem split | Allocation of functions across dies, wrappers, fabrics and memory boundaries. | Must keep HIPI external path and internal AXI fabric separation clear. | File hierarchy alone. |
| integration readiness | handoff readiness | Evidence that a block can be safely connected to the next stage or neighbor. | Includes interface contract, reset behavior, verification status, constraints and known risks. | Build success alone. |
| traffic matrix | bandwidth/latency matrix | Source-target traffic table with volume, burstiness, ordering and QoS expectations. | Used for HIPI, AXI fabric, DRAM VIP and command/event path sizing. | Connectivity matrix. |
| latency budget | response budget | Allocated timing expectation across transaction path segments. | Required before claiming command launch or memory access performance. | STA timing path. |
| bandwidth budget | throughput budget | Allocated data-rate expectation with width, frequency and efficiency assumptions. | Used to reason about GPGPU memory bottlenecks and HIPI/AXI capacity. | Peak theoretical number without workload assumptions. |
| QoS | quality of service | Arbitration or scheduling policy for priority, fairness and latency control. | Must be tied to AXI fabric, traffic class and starvation assumptions. | Correctness by itself. |
| deadlock | cyclic wait | State where participants wait indefinitely for each other to make progress. | Internal fabric and backpressure design must identify and break deadlock cycles. | Temporary congestion. |
| forward progress | liveness | Guarantee or expectation that accepted work eventually completes under assumptions. | Critical for command queue, fabric, DMA and reset-during-outstanding reviews. | Single transaction success in a smoke test. |
| architecture risk | design risk | Uncertainty that can cause failure, rework or invalid assumptions. | Tracked for protocol, reset, package, PDK, verification and signoff gaps. | Known RTL bug only. |
| claim control | evidence boundary | Rule limiting what a note or report is allowed to claim. | Prevents glossary/source-digest notes from implying compliance or signoff closure. | Lack of ambition; it is evidence discipline. |

## Project Guardrails

- "Chiplet" is a system/package boundary term; do not use it as a synonym for any RTL submodule.
- "HIPI-only external path" and "internal AXI fabric" are local architecture constraints, not generic chiplet defaults.
- A wrapper or adapter note may define local integration behavior, but it must not modify frozen GPGPU/DRAM VIP internals.
- Performance terms require workload, frequency, width, arbitration and memory assumptions before supporting an architecture decision.

## Read Next

| question | local note |
|---|---|
| What architecture viewpoints exist? | `wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md` |
| What is the system context and ConOps? | `wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md` |
| How are requirements gated? | `wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md` |
| How is chiplet partitioning evaluated? | `wiki/design-patterns/chiplet/chiplet-partitioning-and-integration-readiness-pattern.md` |
| How are QoS/deadlock terms grounded? | `wiki/design-patterns/noc/internal-fabric-qos-deadlock-architecture.md` |
