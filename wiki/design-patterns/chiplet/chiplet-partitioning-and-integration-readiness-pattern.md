---
title: Chiplet Partitioning and Integration Readiness Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets chiplet partitioning
source_links:
  - "local:wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md"
  - "local:wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md"
  - "local:wiki/design-patterns/source-digests/design-patterns-enterprise-source-map-2026-07-09.md"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.iso.org/standard/74393.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/partitioning"
  - "concept/integration-readiness"
  - "status/design-relevant"
confidence: high
---

# Chiplet Partitioning and Integration Readiness Pattern

## Purpose

This pattern defines how to decide whether a function belongs inside the local logic die, inside a wrapper, inside the external host/runtime, or outside Phase A. It protects the existing architecture from feature drift while still allowing enterprise-level integration planning.

## Partition Classes

| class | allowed content | Phase A policy |
|---|---|---|
| Frozen compute core | Existing GPGPU RTL and its native interfaces. | Observe and wrap only; do not modify core internals. |
| Wrapper shell | Protocol adaptation, reset/CDC, command, counters, errors and safety logic. | Primary allowed implementation zone. |
| Internal fabric | AXI/AXI4-Lite interconnect, decoders, arbitration and buffering. | Keep fixed and auditable. |
| Memory boundary | DRAM VIP wrapper and device memory aperture. | Model product intent without changing frozen VIP. |
| Management plane | lifecycle, reset, fault, telemetry, debug and register control. | Small local controller; no full embedded OS. |
| External host/runtime | model loading, cache maintenance, launch policy and high-level scheduling. | Not implemented inside chiplet. |
| Deferred product layer | coherent host memory, multi-GPU, PCIe/CXL/UCIe endpoint, firmware root of trust. | Explicitly out of Phase A. |

## Integration Readiness Checklist

| checkpoint | required evidence |
|---|---|
| Boundary owner | Which partition owns the behavior and reset state? |
| Interface contract | Local AXI/HIPI/CSR/wrapper note or proposed new contract. |
| Address/security domain | Requester identity, aperture, permissions and default response. |
| Clock/reset effect | Clock domain, reset domain, drain policy and CDC/RDC review. |
| Verification hook | Assertion, directed test, scoreboard, coverage or report check. |
| Physical implication | Width, clock, register slice, floorplan region or congestion risk. |
| Rollback/defer rule | What must be removed or disabled if evidence is insufficient? |

## Decision Matrix

| proposed feature | likely location | accept if | reject/defer if |
|---|---|---|---|
| command descriptor validation | wrapper shell | fields are local ABI-visible and testable. | it requires changing frozen core dispatch semantics. |
| host cache maintenance | external host/runtime | documented as software responsibility. | hardware snooping or page faults are implied. |
| lifecycle debug lock | management plane | reset default and unlock policy are visible. | ordinary user CSR can bypass it. |
| bulk memory reorder optimization | internal fabric | AXI ordering, ID and scoreboard behavior are proven. | it hides deadlock or changes software-visible ordering. |
| memory compression | deferred product layer | explicit requirement and model exist. | introduced as an optimization without workload evidence. |

## Pattern Rules

- A feature may not cross from wrapper into frozen core unless the user explicitly reopens the frozen-core boundary.
- Partitioning must identify both control-path and data-path ownership.
- A feature that requires firmware must have a stub state and failure state, not only a happy-path CSR.
- A feature that affects external software must update the command ABI or memory ownership pattern.
- Integration readiness is not equivalent to RTL implementation; it is the evidence needed before implementation.

## Read Next

| topic | local note |
|---|---|
| system boundary | `wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md` |
| governance | `wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md` |
| address/security boundary | `wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md` |
| physical handoff | `wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md` |
