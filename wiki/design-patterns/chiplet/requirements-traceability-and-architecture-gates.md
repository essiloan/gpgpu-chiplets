---
title: Requirements Traceability and Architecture Gates for GPGPU Chiplet
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets requirements traceability
source_links:
  - "https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
  - "https://www.iso.org/standard/50508.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/digital-ic-design, concept/requirements, concept/traceability]
confidence: high
---

# Requirements Traceability and Architecture Gates for GPGPU Chiplet

## Decision

Every architecture requirement shall trace to source evidence, implementation scope and verification evidence. A requirement without a verification method is not ready for MAS. A feature without a requirement is not allowed into RTL.

## Requirement Record

```yaml
requirement:
  id: SYS-###
  statement: "The system shall ..."
  source: "idea section, wiki note, external source, or local RTL fact"
  rationale:
  phase: A | B | C | deferred
  owner_viewpoint: context | interface | performance | security | physical | verification
  implementation_scope:
  verification_method: inspection | assertion | directed_test | scoreboard | formal | report_check
  evidence_artifact:
  status: proposed | accepted | implemented | verified | rejected
```

## Traceability Matrix

| Trace link | Required before |
|---|---|
| Idea constraint -> PRD requirement | PRD freeze |
| Requirement -> architecture view | ARCH freeze |
| Architecture view -> MAS module/interface | MAS freeze |
| MAS interface -> RTL wrapper or generated artifact | RTL task generation |
| Requirement -> verification method | verification plan |
| Requirement -> PD/timing/power evidence | synthesis/PD handoff |

## Architecture Gates

| Gate | Exit criteria |
|---|---|
| G0 source readiness | Local idea, existing RTL facts, source map and retrieval log reviewed. |
| G1 product scope | Single GPGPU, HIPI-only, external host, non-coherent Phase A and banned features locked. |
| G2 interface contract | AXI, CSR, command, DRAM wrapper, address/security domain and reset contracts named. |
| G3 performance envelope | Workload, capacity, bandwidth, latency, traffic and counters defined. |
| G4 verification readiness | Directed tests, assertions, scoreboard and fault injection mapped to requirements. |
| G5 physical readiness | Clock/reset, hierarchy, blackbox policy, SDC, timing and physical non-goals recorded. |

## Enterprise-Grade Review Questions

- Does every "shall" have source, owner and verification?
- Does every interface have width, clock, reset, ordering and error semantics?
- Does every timeout/fault have a visible status path?
- Does every optional feature have promotion evidence?
- Does every external-source claim remain within its applicability boundary?
- Are all generated artifacts derived from a declared single source?
- Are all physical assumptions reproducible through local harness reports?

## Banned Requirement Patterns

- "Support future coherent attach" without reopening architecture scope.
- "Use UCIe/CXL/PCIe" as fallback or future D2D option.
- "Modify GPGPU core parameter" as a local integration convenience.
- "Assume HBM/TSV controller exists" without artifact and physical flow evidence.
- "Verified by inspection" for transaction ordering, reset during outstanding, security access control or fault propagation.

